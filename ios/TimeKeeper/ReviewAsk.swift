import Foundation

struct ReviewAsk {
    static let neededDays = 3

    var heldDays: Set<String>
    var askedVersion: String?

    mutating func record(day: String, blocked: Bool) {
        if blocked { heldDays.insert(day) }
    }

    func shouldAsk(version: String, blockedNow: Bool) -> Bool {
        heldDays.count >= Self.neededDays && askedVersion != version && !blockedNow
    }
}

extension ReviewAsk {
    private static let daysKey = "review.days.v1"
    private static let versionKey = "review.version.v1"

    static func load(_ defaults: UserDefaults = .standard) -> ReviewAsk {
        ReviewAsk(
            heldDays: Set(defaults.stringArray(forKey: daysKey) ?? []),
            askedVersion: defaults.string(forKey: versionKey)
        )
    }

    func save(_ defaults: UserDefaults = .standard) {
        defaults.set(Array(heldDays), forKey: Self.daysKey)
        defaults.set(askedVersion, forKey: Self.versionKey)
    }
}
