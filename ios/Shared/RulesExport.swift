import Foundation

struct RulesExport: Codable, Equatable, Sendable {
    var version = 1
    var sites: [String]
    var dayStart: DayStart
    var lock: Bool

    init(_ rules: Rules) {
        sites = rules.blockedDomains
        dayStart = rules.dayStart
        lock = rules.denyAppRemoval
    }

    func merged(into rules: Rules) -> Rules {
        var merged = rules
        for site in sites.compactMap(Rules.normalizeDomain) where !merged.blockedDomains.contains(site) {
            guard merged.blockedDomains.count < Policy.maxFilteredDomains else { break }
            merged.blockedDomains.append(site)
        }
        merged.dayStart = dayStart.clamped
        merged.denyAppRemoval = rules.denyAppRemoval || lock
        return merged
    }
}
