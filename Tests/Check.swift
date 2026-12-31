import Foundation

@main struct Check {
    static func main() async throws {
        if CommandLine.arguments.contains("--live") {
            let table = Reader.neighbours()
            let candidates = Reader.candidates(saved: CommandLine.arguments.dropFirst(2).first ?? "", neighbours: table)
            guard let host = candidates.first else { print("No matching neighbour"); exit(1) }
            print("Candidates", candidates.count)
            let value: Snapshot
            do { value = try await Reader().sample(host, verify: true) } catch {print("Failed:", error); exit(1)}
            print("Found compatible inverter", value.values)
            return
        }
        func check(_ condition: @autoclosure () throws -> Bool, line: Int = #line) throws {
            if try !condition() { fatalError("Check failed at line \(line)") }
        }
        func body(_ prefix: [UInt8], corrupt: Bool = false) -> Data {
            let crc = corrupt ? [UInt8(0), 0] : Block.crc(prefix)
            let hex = (prefix + crc).map { String(format: "%02X", $0) }.joined(separator: " ")
            return Data("{\"data\":\"\(hex)\"}".utf8)
        }
        try check(Block.type.frame == "01 03 00 00 00 01 84 0A")
        try check(Block.type.decode(body([1,3,2,0,3]))[0] == 3)
        for (bytes, expected) in [([UInt8(1),131,6],ReadError.busy), ([2,3,2,0,3],.invalid),
                                  ([1,4,2,0,3],.invalid), ([1,3,4,0,3],.invalid), ([1,3,2,0],.invalid),
                                  ([1,3,2,0,4],.model), ([1,3,2,0,3],.checksum)] {
            do {
                _ = try Block.type.decode(body(bytes, corrupt: expected == .checksum))
                fatalError("Bad frame accepted")
            } catch { try check(error as? ReadError == expected) }
        }
        let entries = "? (192.168.3.45) at ec:da:3b:11:22:33 on en0\n? (192.168.3.67) at 00:01:02:11:22:33 on en0"
        try check(Reader.parse(entries) == ["192.168.3.45"])
        let table = ["192.168.3.45", "8.8.8.8", "192.168.3.45"]
        try check(Reader.candidates(saved: "10.0.0.5", neighbours: table) == ["10.0.0.5","192.168.3.45"])
        for host in ["localhost", "1.2.3.4", "192.168.1.8/path", "10.0.0.1:123", "172.32.1.1", "10.0.0.01"] {
            try check(!Logger.valid(host))
        }
        var sample = [150:2310,169:65526,178:2500,182:1260,183:5200,184:72,186:350,187:200,188:150,
                      190:2600,191:5000,192:4995,316:73,317:5198,318:65506]
        let s = try Logger.decode(sample, skew: 1, at: .now)
        try check(s.values["lemoen"] == 1040 && s.values["bmsAmps"] == 30 && s.values["temperature"] == 26)
        try check(s.values["solar"] == 700 && s.values["grid"] == -10 && s.stale().values["lemoen"] == nil)
        try check(Logger.decode(sample, skew: 4, at: .now).values["lemoen"] == nil)
        sample[190] = 65536-2600
        sample[191] = 65536-5000
        sample[318] = 30
        try check(Logger.decode(sample, skew: 1, at: .now).values["lemoen"] == -1040)
        var calls: [Block] = []
        let reader = Reader { _, block in
            calls.append(block)
            if block == .bms { throw URLError(.timedOut) }
            return [:]
        }
        do {
            _ = try await reader.sample("10.0.0.1", verify: true)
            fatalError("Partial sample accepted")
        } catch let error as URLError { try check(error.code == .timedOut) }
        try check(calls == [.type,.live,.bms])
        print("Protocol, discovery, conversion and timeout checks passed")
    }
}
