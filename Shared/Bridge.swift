import Foundation

enum Bridge {
    static let port: UInt16 = 18077
    static let kind = "SunsynkStats"

    static func fetch() async throws -> Snapshot {
        let url = URL(string: "http://127.0.0.1:\(port)/stats")!
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 3)
        let (data, _) = try await URLSession.shared.data(for: request)
        let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
        guard let timestamp = snapshot.updated else { return snapshot }
        return (-65...0).contains(timestamp.timeIntervalSinceNow) ? snapshot : snapshot.stale()
    }
}
