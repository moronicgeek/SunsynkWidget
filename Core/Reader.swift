import Foundation

struct Reader {
    var request: (String, Block) async throws -> [Int: Int] = Logger.read

    func probe(_ host: String) async throws {
        try await Task.sleep(for: .milliseconds(450))
        _ = try await request(host, .type)
    }

    func sample(_ host: String, verify: Bool) async throws -> Snapshot {
        if verify { try await probe(host) }
        try await Task.sleep(for: .milliseconds(450))
        var live = try await request(host, .live)
        let date = Date()
        let start = ContinuousClock.now
        try await Task.sleep(for: .milliseconds(450))
        let bms = try await request(host, .bms)
        live.merge(bms) { first, _ in first }
        let elapsed = start.duration(to: .now).components
        return try Logger.decode(live, skew: Double(elapsed.seconds) + Double(elapsed.attoseconds)/1e18, at: date)
    }

    static func candidates(saved: String, neighbours: [String]) -> [String] {
        var result: [String] = []
        for host in [saved] + neighbours where Logger.valid(host) && !result.contains(host) {
            result.append(host)
        }
        return Array(result.prefix(8))
    }

    // Match the observed E-Linter vendor prefix in the local IPv4 neighbour cache.
    static func parse(_ table: String) -> [String] {
        table.lowercased().components(separatedBy: .newlines).compactMap { line in
            guard line.contains(" at ec:da:3b:"), let start = line.firstIndex(of: "("),
                  let end = line.firstIndex(of: ")"), start < end else { return nil }
            return String(line[line.index(after: start)..<end])
        }
    }

    static func neighbours() -> [String] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/sbin/arp")
        task.arguments = ["-an"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        do { try task.run() } catch { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        return parse(String(decoding: data, as: UTF8.self))
    }
}
