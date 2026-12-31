import SwiftUI
import WidgetKit

@MainActor
final class Monitor: ObservableObject {
    @Published var host = UserDefaults.standard.string(forKey: "logger") ?? ""
    @Published var cadence = UserDefaults.standard.integer(forKey: "interval") {
        didSet { UserDefaults.standard.set(cadence, forKey: "interval") }
    }
    @Published private(set) var snapshot = Snapshot(error: "Connecting…")
    @Published private(set) var busy = false
    @Published private(set) var notice = ""
    @Published private(set) var ready = false

    private let cache = CacheServer()
    private let reader = Reader()
    private var current = UserDefaults.standard.string(forKey: "logger") ?? ""
    private var failures = 0
    private var nextPoll = Date.distantPast
    private var lastReload = Date.distantPast
    private var started = false

    func start() {
        guard !started else { return }
        started = true
        if !(15...30).contains(cadence) { cadence = 20 }
        do {
            try cache.start { [weak self] success in
                guard let self else { return }
                ready = success
                if success {
                    Task { await self.run() }
                } else {
                    notice = "Widget service unavailable. Check for another running copy."
                }
            }
        } catch { notice = "Couldn’t open the local widget service." }
    }

    private func run() async {
        if current.isEmpty { await check(scan: true) }
        while !Task.isCancelled {
            if !busy, !current.isEmpty, nextPoll <= Date() {
                await check(scan: false, automatic: true)
            }
            try? await Task.sleep(for: .seconds(1))
        }
    }

    func check(scan: Bool, automatic: Bool = false) async {
        guard !busy, ready else { return }
        busy = true
        defer { busy = false }
        if !automatic { notice = "" }
        let input = automatic ? current : host.trimmingCharacters(in: .whitespacesAndNewlines)
        let nearby = scan ? await Task.detached { Reader.neighbours() }.value : []
        let hosts = Reader.candidates(saved: input, neighbours: nearby)
        var failure = scan ? "No logger found. Enter its local IP." : ReadError.address.rawValue
        for candidate in hosts {
            do {
                let sample = try await reader.sample(candidate, verify: !automatic || failures > 0 || snapshot.updated == nil)
                let changed = candidate != current || snapshot.error != nil
                current = candidate
                if !automatic {
                    host = candidate
                    UserDefaults.standard.set(candidate, forKey: "logger")
                }
                failures = 0
                nextPoll = Date().addingTimeInterval(Double(cadence))
                publish(sample, force: changed || !automatic)
                return
            } catch {
                failure = (error as? ReadError)?.rawValue ?? ReadError.offline.rawValue
            }
        }
        if !automatic { notice = failure }
        if hosts.contains(current) || current.isEmpty {
            failures += 1
            nextPoll = Date().addingTimeInterval(min(300, Double(cadence * (1 << min(failures - 1, 4)))))
            var failed = snapshot.stale()
            failed.error = current.isEmpty ? "Set up Sunsynk" : failure
            publish(failed, force: snapshot.error != failed.error)
        }
    }

    private func publish(_ reading: Snapshot, force: Bool) {
        snapshot = reading
        cache.snapshot = reading
        if force || Date().timeIntervalSince(lastReload) >= 300 {
            WidgetCenter.shared.reloadTimelines(ofKind: Bridge.kind)
            lastReload = Date()
        }
    }
}
