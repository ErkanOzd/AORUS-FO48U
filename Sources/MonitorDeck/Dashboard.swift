import Foundation
import FO48UKit

/// Schickt Mac-Werte (Last, Temperatur) an das Dashboard des Monitors. Nicht lesbare Felder (und Maus-DPI) werden nicht gesendet,
/// ihre Anzeige am Monitor wird ausgeschaltet. Alle Anzeige-Schalter (`0x40`–`0x48`) gehen wieder an beim Ausschalten des Schalters,
/// beim Beenden (`restoreOnQuit`) und nach einem Absturz beim nächsten Start (`restoreAfterCrash`, persistentes Flag).
/// Vorzustand ist nicht lesbar; angenommen wird, dass vorher alle an waren (Werkszustand, ungeprüft).
@MainActor
final class Feeder: ObservableObject {
    static let shared = Feeder()
    private static let key = "dashboardEnabled"
    /// Gesetzt, bevor ein Anzeige-Schalter ausgeht; gelöscht erst, wenn alle wieder bestätigt an sind.
    private nonisolated static let changedKey = "dashboardTitlesChanged"
    private static var titlesChanged: Bool { UserDefaults.standard.bool(forKey: changedKey) }
    /// Alle Anzeige-Schalter des Monitors, Maus-DPI eingeschlossen.
    private nonisolated static let allTitles: [UInt8] = [DashField.mouseDPITitle] + DashField.allCases.map(\.title)
    private static let interval: Duration = .seconds(2)

    @Published private(set) var enabled = UserDefaults.standard.bool(forKey: Feeder.key)
    @Published private(set) var note: String?
    private var loop: Task<Void, Never>?
    private let stats = SystemStats()

    func start() {
        guard loop == nil else { return }
        enabled = true
        UserDefaults.standard.set(true, forKey: Self.key)
        loop = Task { [weak self] in
            var configured = false
            while !Task.isCancelled {
                guard let self else { return }
                configured = await self.tick(configured)
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    func stop() {
        loop?.cancel(); loop = nil
        enabled = false; note = nil
        UserDefaults.standard.set(false, forKey: Self.key)
        ddcWorker.run { m in
            guard let m else { return }
            for f in SystemStats.available { m.sendDashboard(f, 0) }
            Self.restoreTitles(m)
        }
    }

    /// Schaltet alle Anzeige-Schalter ein; das Flag fällt nur, wenn jedes Paket rausging. Nur auf der DDC-Queue.
    @discardableResult
    private nonisolated static func restoreTitles(_ m: Monitor) -> Bool {
        let ok = allTitles.map { m.setDashboardTitle($0, on: true) }.allSatisfy { $0 }
        if ok { UserDefaults.standard.set(false, forKey: changedKey) }
        return ok
    }

    /// Beim Beenden: Takt anhalten und, falls Schalter verändert wurden, synchron zurückstellen (Frist 3 s).
    func restoreOnQuit() {
        loop?.cancel(); loop = nil
        guard Self.titlesChanged else { return }
        _ = ddcWorker.runSync(timeout: .seconds(3)) { m in
            guard let m else { return }
            for f in SystemStats.available { m.sendDashboard(f, 0) }
            Self.restoreTitles(m)
        }
    }

    /// Beim Start: blieb das Flag nach einem Absturz oder Abbruch stehen und ist das Dashboard aus, Schalter zurückstellen.
    /// Bei eingeschaltetem Dashboard setzt der erste Takt die Schalter ohnehin neu. Bis zu 5 Versuche im Abstand von 2 s:
    /// Ein Neustart direkt nach einem `kill -9` blieb einmal ohne Rückstellung [gemessen 2026-12-03, Ursache nicht nachgestellt].
    func restoreAfterCrash() {
        Task {
            for attempt in 0..<5 {
                if attempt > 0 { try? await Task.sleep(for: Self.interval) }
                guard Self.titlesChanged, !enabled else { return }
                let done = await withCheckedContinuation { cont in
                    ddcWorker.run { m in
                        guard let m else { cont.resume(returning: false); return }
                        cont.resume(returning: Self.restoreTitles(m))
                    }
                }
                if done { return }
                ddcWorker.reset()
            }
        }
    }

    /// Ein Takt auf der DDC-Queue; liefert, ob die Anzeige-Schalter gesetzt sind.
    private func tick(_ configured: Bool) async -> Bool {
        let stats = stats
        return await withCheckedContinuation { cont in
            ddcWorker.run { m in
                var ok = configured
                var message: String?
                if let m {
                    if m.read(.dashboardOn)?.current == 1 {
                        if !ok {
                            UserDefaults.standard.set(true, forKey: Self.changedKey)
                            let sent = [m.setDashboardTitle(DashField.mouseDPITitle, on: false)]
                                + DashField.allCases.map { m.setDashboardTitle($0.title, on: SystemStats.available.contains($0)) }
                            // Nur wenn jedes Paket rausging, gilt die Anzeige als eingerichtet; sonst nächster Takt erneut.
                            ok = sent.allSatisfy { $0 }
                        }
                        for f in SystemStats.available { if let v = stats.value(f) { m.sendDashboard(f, v) } }
                    } else {
                        message = tr("Dashboard am Monitor ist aus (im OSD einschalten).", "Dashboard is off on the monitor (switch it on in the OSD).")
                        ok = false
                    }
                } else {
                    message = tr("Kein Monitor", "No monitor")
                }
                Task { @MainActor in self.note = message }
                cont.resume(returning: ok)
            }
        }
    }
}
