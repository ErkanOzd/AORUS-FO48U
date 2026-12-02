import Foundation
import IOKit

// Private Apple-API (Apple Silicon): DDC/CI über DisplayPort-AUX. Siehe docs/PROTOKOLL.md.
private typealias AVService = CFTypeRef
@_silgen_name("IOAVServiceCreateWithService")
private func IOAVServiceCreateWithService(_ allocator: CFAllocator?, _ service: io_service_t) -> Unmanaged<AVService>?
@_silgen_name("IOAVServiceWriteI2C")
private func IOAVServiceWriteI2C(_ s: AVService, _ chip: UInt32, _ off: UInt32, _ buf: UnsafeMutableRawPointer, _ len: UInt32) -> IOReturn
@_silgen_name("IOAVServiceReadI2C")
private func IOAVServiceReadI2C(_ s: AVService, _ chip: UInt32, _ off: UInt32, _ buf: UnsafeMutableRawPointer, _ len: UInt32) -> IOReturn

/// Deutsch bei deutscher Systemsprache, sonst Englisch.
public let isGerman = Locale.preferredLanguages.first?.hasPrefix("de") ?? false
public func tr(_ de: String, _ en: String) -> String { isGerman ? de : en }

/// Ein steuerbarer Wert: Standard-VCP oder herstellerspezifisch (`0xE0` + Sub-ID).
public struct Control: Hashable, Sendable {
    public let name: String
    public let code: UInt8
    public let vendor: Bool
    init(_ name: String, _ code: UInt8, vendor: Bool = true) {
        self.name = name; self.code = code; self.vendor = vendor
    }

    public static let brightness = Control(tr("Helligkeit", "Brightness"), 0x10, vendor: false)
    public static let contrast = Control(tr("Kontrast", "Contrast"), 0x12, vendor: false)
    public static let volume = Control(tr("Lautstärke", "Volume"), 0x62, vendor: false)
    public static let sharpness = Control(tr("Schärfe", "Sharpness"), 0x87, vendor: false)
    public static let pictureMode = Control(tr("Bildmodus", "Picture Mode"), 0x2C)
    public static let input = Control(tr("Eingang", "Input"), 0x2D)
    public static let overDrive = Control("OverDrive", 0x09)
    public static let gamma = Control("Gamma", 0x07)
    public static let blackEQ = Control("Black eQualizer", 0x02)
    public static let colorTemp = Control(tr("Farbtemperatur", "Color Temperature"), 0x03)
    public static let freeSync = Control("FreeSync", 0x0C)
    public static let aimStabilizer = Control("Aim Stabilizer", 0x0A)
    public static let crosshair = Control(tr("Fadenkreuz", "Crosshair"), 0x37)
    public static let refreshOSD = Control(tr("Refresh-Anzeige", "Refresh Rate OSD"), 0x22)
    public static let eagleEye = Control("Eagle Eye", 0x39)
    public static let nightVision = Control("Night Vision", 0x49)
    public static let pipPbp = Control("PIP/PBP", 0x0E)
    public static let osdSize = Control(tr("OSD-Größe", "OSD Size"), 0x3A)
    public static let dashboardOn = Control("Dashboard", 0x18)
}

/// Dashboard-Felder des Monitors (Sub-IDs von `0xE0`): Wert senden unter `value`, Anzeige-Schalter unter `title`.
public enum DashField: UInt8, CaseIterable, Sendable {
    case cpuTemp = 0x1A, cpuFreq = 0x1B, cpuFan = 0x1C, cpuLoad = 0x1D
    case gpuTemp = 0x1E, gpuFreq = 0x1F, gpuFan = 0x20, gpuLoad = 0x21

    /// Anzeige-Schalter („Title“): `0x41`…`0x48` in derselben Reihenfolge.
    public var title: UInt8 { 0x41 + (rawValue - 0x1A) }
    /// Maus-DPI (`0x4A`/`0x40`) hat auf dem Mac keine Quelle und bleibt aus.
    public static let mouseDPITitle: UInt8 = 0x40
}

public struct Reading: Equatable, Sendable { public let max: Int; public let current: Int }

/// Ergebnis von `Monitor.set`. `before` ist der vor dem Schreiben gelesene Ist-Wert.
public enum SetResult: Equatable, Sendable {
    /// Der Monitor hat `value` zurückgemeldet (oder er stand schon darauf).
    case confirmed(before: Reading, value: Int)
    /// Gesendet, aber nichts zurücklesbar (z. B. nach Eingangswechsel).
    case unconfirmed(before: Reading, value: Int)
    /// Nicht angenommen; `actual` ist der zuletzt zurückgelesene Wert, `restored`, ob der Ist-Wert bestätigt wiederhergestellt ist.
    case rejected(before: Reading, actual: Int?, restored: Bool)
    /// Ist-Wert nicht lesbar: nichts gesendet.
    case unreadable

    /// Paket ging raus und wurde nicht widerlegt.
    public var sent: Bool {
        switch self { case .confirmed, .unconfirmed: return true; case .rejected, .unreadable: return false }
    }
}

public final class Monitor: @unchecked Sendable {
    private var service: AVService
    /// IOService-Pfad des gewählten Dienstes: Neu-Suche akzeptiert nur denselben Anschluss.
    private let path: String

    /// Alle extern angeschlossenen DDC-Dienste samt Registry-Pfad.
    private static func externalServices() -> [(AVService, String)] {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var found: [(AVService, String)] = []
        var entry = IOIteratorNext(it)
        while entry != 0 {
            defer { IOObjectRelease(entry); entry = IOIteratorNext(it) }
            let loc = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
            guard loc == "External", let s = IOAVServiceCreateWithService(kCFAllocatorDefault, entry) else { continue }
            let buf = UnsafeMutablePointer<CChar>.allocate(capacity: 512)
            defer { buf.deallocate() }
            buf[0] = 0
            _ = IORegistryEntryGetPath(entry, kIOServicePlane, buf)
            found.append((s.takeRetainedValue(), String(cString: buf)))
        }
        return found
    }

    /// Ein Dienst gilt als Zielmonitor, wenn Helligkeit, Eingang und Bildmodus beantwortet werden
    /// (die Herstellerregister `0xE0/0x2D` und `0xE0/0x2C` kennt nicht jeder Monitor).
    private static func isTarget(_ s: AVService) -> Bool {
        [Control.brightness, .input, .pictureMode].allSatisfy { transact(s, $0) != nil }
    }

    /// Erster extern angeschlossener Zielmonitor (`nil`, wenn keiner da ist).
    public init?() {
        guard let (s, p) = Self.externalServices().first(where: { Self.isTarget($0.0) }) else { return nil }
        service = s
        path = p
    }

    /// Mindestabstand zwischen zwei Nachrichten (DDC/CI verlangt Pausen; Wert empirisch, nicht aus der Spezifikation belegt).
    private static let gap: UInt64 = 40_000_000
    private static let paceLock = NSLock()
    nonisolated(unsafe) private static var lastBus: UInt64 = 0

    private static func pace() {
        paceLock.lock(); defer { paceLock.unlock() }
        let now = DispatchTime.now().uptimeNanoseconds
        if lastBus != 0, now < lastBus + gap { usleep(UInt32((lastBus + gap - now) / 1000)) }
        lastBus = DispatchTime.now().uptimeNanoseconds
    }

    private static func write(_ s: AVService, _ payload: [UInt8]) -> Bool {
        pace()
        var pkt: [UInt8] = [UInt8(0x80 | payload.count)] + payload
        var chk: UInt8 = 0x6E ^ 0x51
        for b in pkt { chk ^= b }
        pkt.append(chk)
        return IOAVServiceWriteI2C(s, 0x37, 0x51, &pkt, UInt32(pkt.count)) == KERN_SUCCESS
    }

    private static func request(_ c: Control) -> [UInt8] { c.vendor ? [0x01, 0xE0, c.code] : [0x01, c.code] }

    /// Liest und prüft die Antwort auf `request(c)`: Länge, Ergebniscode, angefragter Code, Prüfsumme.
    private static func receive(_ s: AVService, _ c: Control) -> Reading? {
        var rx = [UInt8](repeating: 0, count: 12)
        guard IOAVServiceReadI2C(s, 0x37, 0x51, &rx, 12) == KERN_SUCCESS,
              rx[0] == 0x6E, rx[1] == 0x88, rx[2] == 0x02, rx[3] == 0x00,
              rx[4] == (c.vendor ? 0xE0 : c.code), !c.vendor || rx[5] == c.code,
              rx[10] == rx[0..<10].reduce(0x50, ^) else { return nil }
        return Reading(max: Int(rx[6]) << 8 | Int(rx[7]), current: Int(rx[8]) << 8 | Int(rx[9]))
    }

    private static func transact(_ s: AVService, _ c: Control) -> Reading? {
        guard write(s, request(c)) else { return nil }
        usleep(60_000)
        return receive(s, c)
    }

    private func send(_ payload: [UInt8]) -> Bool {
        if Self.write(service, payload) { return true }
        // Nach Eingangswechsel/Neuverbindung ist der Dienst veraltet: neu suchen, aber nur am selben Anschluss.
        guard let (s, _) = Self.externalServices().first(where: { $0.1 == path }) else { return false }
        service = s
        return Self.write(service, payload)
    }

    public func read(_ c: Control) -> Reading? {
        guard send(Self.request(c)) else { return nil }
        usleep(60_000)
        return Self.receive(service, c)
    }

    private enum WriteResult { case confirmed, unconfirmed, rejected(actual: Int?) }

    /// Schreibt und liest zurück; bis zu 3 Versuche. Nur über `set` (Ist-Wert vorher gelesen) oder `rescueToUSBC`.
    private func write(_ c: Control, _ value: Int) -> WriteResult {
        let v = UInt8(clamping: value)
        let payload: [UInt8] = c.vendor ? [0x03, 0xE0, c.code, 0x00, v] : [0x03, c.code, 0x00, v]
        var actual: Int?
        for attempt in 0..<3 {
            if attempt > 0 { usleep(150_000) }
            guard send(payload) else { continue }
            usleep(100_000)
            guard let r = read(c) else { return .unconfirmed }
            if r.current == Int(v) { return .confirmed }
            actual = r.current
        }
        return .rejected(actual: actual)
    }

    /// Einziger Schreibweg (Projektregel): Ist-Wert lesen, ohne Ist-Wert nichts senden; Ziel aus dem Ist-Wert berechnen
    /// und auf 0…max begrenzen; schreiben mit Rücklesen; bei Ablehnung den Ist-Wert wiederherstellen.
    public func set(_ c: Control, _ target: (Reading) -> Int) -> SetResult {
        guard let before = read(c) else { return .unreadable }
        let v = min(max(target(before), 0), before.max)
        if v == before.current { return .confirmed(before: before, value: v) }
        switch write(c, v) {
        case .confirmed: return .confirmed(before: before, value: v)
        case .unconfirmed: return .unconfirmed(before: before, value: v)
        case .rejected(let actual):
            let restored = actual == before.current || {
                if case .confirmed = write(c, before.current) { return true }
                return false
            }()
            return .rejected(before: before, actual: actual, restored: restored)
        }
    }

    /// Fester Zielwert; siehe `set(_:_:)`.
    @discardableResult
    public func set(_ c: Control, _ value: Int) -> SetResult { set(c) { _ in value } }

    /// Notweg ohne vorheriges Lesen, nur für den Rückweg auf USB-C (`E0/2D = 3`, der Eingang des Macs):
    /// nach einem Wechsel weg von USB-C ist nicht belegt, dass der Monitor Leseanfragen noch beantwortet.
    public func rescueToUSBC() -> Bool {
        if case .rejected = write(.input, 3) { return false }
        return true
    }

    /// Abstand nach jedem Dashboard-Paket; der Sidekick wartet ebenso 150 ms, ohne Pause erscheint nur das erste Feld [gemessen].
    private static let dashGap: UInt32 = 150_000

    /// Sendet einen ganzzahligen Wert (Betrag bis 255 999) an ein Dashboard-Feld; kein Rücklesen möglich.
    @discardableResult
    public func sendDashboard(_ field: DashField, _ value: Int) -> Bool {
        let v = min(abs(value), 255_999)
        let ok = send([0x03, 0xE0, field.rawValue, UInt8(v / 10000), UInt8(v % 10000 / 100), UInt8(v % 100), value < 0 ? 1 : 0])
        usleep(Self.dashGap)
        return ok
    }

    /// Schaltet die Anzeige eines Dashboard-Feldes am Monitor an/aus (Format `03 E0 <Sub> 00 01|00` aus `SetXTitleON/OFF` [Dekompilat]; Zustand nicht lesbar).
    @discardableResult
    public func setDashboardTitle(_ sub: UInt8, on: Bool) -> Bool {
        let ok = send([0x03, 0xE0, sub, 0x00, on ? 1 : 0])
        usleep(Self.dashGap)
        return ok
    }
}
