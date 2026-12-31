import Foundation

enum ReadError: String, Error {
    case invalid = "Invalid reply"
    case checksum = "CRC error"
    case busy = "Logger busy"
    case model = "Wrong inverter type"
    case address = "Enter a private IPv4 address"
    case offline = "No response"
}

enum Block: UInt16, CaseIterable {
    case type = 0, live = 150, bms = 312

    var count: Int {
        switch self {
        case .type: 1
        case .live: 45
        case .bms: 8
        }
    }

    static func crc(_ bytes: some Sequence<UInt8>) -> [UInt8] {
        var crc = UInt16.max
        for b in bytes {
            crc ^= UInt16(b)
            for _ in 0..<8 {
                crc = (crc >> 1) ^ (crc & 1 == 1 ? 0xa001 : 0)
            }
        }
        return [UInt8(truncatingIfNeeded: crc), UInt8(crc >> 8)]
    }

    var frame: String {
        let bytes: [UInt8] = [1, 3, UInt8(rawValue >> 8), UInt8(truncatingIfNeeded: rawValue), 0, UInt8(count)]
        return (bytes + Self.crc(bytes)).map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    func decode(_ body: Data) throws -> [Int: Int] {
        struct Response: Decodable { let data: String }
        guard body.count <= 2048, let text = try? JSONDecoder().decode(Response.self, from: body).data
        else { throw ReadError.invalid }
        let bytes = try text.split(whereSeparator: \.isWhitespace).map { part -> UInt8 in
            guard part.count == 2, part.allSatisfy(\.isHexDigit), let b = UInt8(part, radix: 16)
            else { throw ReadError.invalid }
            return b
        }
        guard bytes.count >= 5, bytes.first == 1 else { throw ReadError.invalid }
        guard bytes.suffix(2).elementsEqual(Self.crc(bytes.dropLast(2))) else { throw ReadError.checksum }
        if bytes.count == 5, bytes[1] == 0x83, bytes[2] == 6 { throw ReadError.busy }
        guard bytes.count == 5 + 2 * count, bytes[1] == 3, bytes[2] == count * 2 else { throw ReadError.invalid }
        var registers = [Int: Int]()
        for i in 0..<count {
            registers[Int(rawValue) + i] = Int(bytes[3 + i*2]) * 256 + Int(bytes[4 + i*2])
        }
        if self == .type, registers[0] != 3 { throw ReadError.model }
        return registers
    }
}

final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

enum Logger {
    static func valid(_ host: String) -> Bool {
        let parts = host.components(separatedBy: ".")
        let octets = parts.compactMap { UInt8($0) }
        guard octets.count == 4, octets.map({ String($0) }) == parts else { return false }
        return octets[0] == 10 || (octets[0] == 172 && (16...31).contains(octets[1]))
            || (octets[0] == 192 && octets[1] == 168)
    }

    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 5
        config.timeoutIntervalForResource = 7
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
    }()

    static func read(_ host: String, _ block: Block) async throws -> [Int: Int] {
        guard valid(host), let url = URL(string: "http://\(host)/fdbg.cgi") else { throw ReadError.address }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("close", forHTTPHeaderField: "Connection")
        request.httpBody = try JSONEncoder().encode(["data": block.frame])
        let (body, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode
        if status == 503 || status == 429 { throw ReadError.busy }
        guard status == 200 else { throw ReadError.offline }
        return try block.decode(body)
    }

    static func decode(_ registers: [Int: Int], skew: TimeInterval, at date: Date) throws -> Snapshot {
        func raw(_ i: Int) throws -> Double {
            guard let value = registers[i], (0...65535).contains(value) else { throw ReadError.invalid }
            return Double(value)
        }
        func signed(_ i: Int) throws -> Double {
            let n = try raw(i)
            return n < 32768 ? n : n - 65536
        }
        let voltage = try raw(183) / 100, amps = try signed(191) / 100
        let watts = try signed(190), bms = try -signed(318), bmsV = try raw(317) / 100
        guard try raw(184) <= 100, try raw(316) <= 100, voltage > 0, voltage < 100,
              bmsV > 0, bmsV < 100 else { throw ReadError.invalid }
        var values: [String: Double] = try [
            "soc": raw(184), "battery": watts, "solar": raw(186) + raw(187) + raw(188),
            "house": signed(178), "grid": signed(169), "volts": voltage, "amps": amps,
            "temperature": raw(182)/10 - 100, "gridV": raw(150)/10, "frequency": raw(192)/100,
            "bmsSoc": raw(316), "bmsAmps": bms, "bmsVolts": bmsV
        ]
        // Positive discharge on both sensors. Reject small differences and inconsistent pairs.
        let difference = amps - bms
        if (0...3).contains(skew), abs(difference) >= 2, abs(voltage - bmsV) <= 1,
           abs(amps * voltage - watts) <= max(150, abs(watts) * 0.15) {
            values["lemoen"] = difference * voltage
        }
        return Snapshot(values: values, updated: date)
    }
}
