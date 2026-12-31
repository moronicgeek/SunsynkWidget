import Foundation

struct Snapshot: Codable, Equatable {
    var values: [String: Double] = [:]
    var updated: Date?
    var error: String?

    func stale() -> Self {
        var result = self
        result.values["lemoen"] = nil
        result.error = error ?? "Out of date"
        return result
    }
}
