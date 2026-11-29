import Foundation
import DeviceActivity
import os

enum Telemetry {
    static let projectKey = "phc_qQ63EzFg4vBkdGSepYQcqxKSAAnMawqKZK6vz7XHqE59"
    static let endpoint = URL(string: "https://eu.i.posthog.com/i/v0/e/")!
    static let batchEndpoint = URL(string: "https://eu.i.posthog.com/batch/")!
    static let outboxLimit = 300

    private static let enabledKey = "analytics.enabled.v1"
    private static let idKey = "analytics.id.v1"
    private static let channelKey = "analytics.canal.v1"
    private static let outboxKey = "analytics.outbox.v1"
    private static let readyKey = "analytics.ready.v1"

    private static var defaults: UserDefaults { SharedStorage.defaults }
    private static let busy = OSAllocatedUnfairLock(initialState: false)

    static func adopt(_ legacy: UserDefaults) {
        guard !defaults.bool(forKey: readyKey) else { return }
        if let on = legacy.object(forKey: enabledKey) as? Bool { defaults.set(on, forKey: enabledKey) }
        if let id = legacy.string(forKey: idKey) { defaults.set(id, forKey: idKey) }
        defaults.set(true, forKey: readyKey)
    }

    static var ready: Bool { defaults.bool(forKey: readyKey) }

    static var enabled: Bool {
        get { defaults.object(forKey: enabledKey) as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: enabledKey)
            guard !newValue else { return }
            defaults.removeObject(forKey: idKey)
            defaults.removeObject(forKey: outboxKey)
        }
    }

    static var id: String {
        if let id = defaults.string(forKey: idKey) { return id }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: idKey)
        return id
    }

    static var channel: String {
        get { defaults.string(forKey: channelKey) ?? "?" }
        set { defaults.set(newValue, forKey: channelKey) }
    }

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
    }

    static var osVersion: String {
        let v = ProcessInfo.processInfo.operatingSystemVersion
        return v.patchVersion > 0 ? "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)" : "\(v.majorVersion).\(v.minorVersion)"
    }

    static func payload(_ event: String, _ properties: [String: Any], person: [String: Any], distinctID: String, at date: Date) -> [String: Any] {
        var props = properties
        props["canal"] = channel
        props["version_app"] = version
        props["$os"] = "iOS"
        props["$os_version"] = osVersion
        props["$lib"] = "time-keeper"
        props["$process_person_profile"] = true
        props["distinct_id"] = distinctID
        if !person.isEmpty { props["$set"] = person }
        return [
            "event": event,
            "distinct_id": distinctID,
            "uuid": UUID().uuidString.lowercased(),
            "timestamp": ISO8601DateFormatter().string(from: date),
            "properties": props,
        ]
    }

    static func record(_ event: String, _ properties: [String: Any] = [:], person: [String: Any] = [:], at date: Date = Date()) {
        guard ready, enabled else { return }
        let item = payload(event, properties, person: person, distinctID: id, at: date)
        guard let data = try? JSONSerialization.data(withJSONObject: item) else { return }
        var box = outbox
        box.append(data)
        defaults.set(Array(box.suffix(outboxLimit)), forKey: outboxKey)
    }

    static var outbox: [Data] {
        defaults.array(forKey: outboxKey) as? [Data] ?? []
    }

    static func uuid(of item: Data) -> String? {
        (try? JSONSerialization.jsonObject(with: item) as? [String: Any])?["uuid"] as? String
    }

    static func flush(wait: TimeInterval? = nil) {
        guard ready, enabled else { return }
        let items = outbox
        guard !items.isEmpty, busy.withLock({ taken in
            defer { taken = true }
            return !taken
        }) else { return }
        let batch = items.compactMap { try? JSONSerialization.jsonObject(with: $0) }
        let body: [String: Any] = ["api_key": projectKey, "batch": batch]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else {
            busy.withLock { $0 = false }
            return
        }
        var request = URLRequest(url: batchEndpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = data
        let sent = Set(items.compactMap(uuid(of:)))
        let done = DispatchSemaphore(value: 0)
        URLSession(configuration: .ephemeral).dataTask(with: request) { _, response, _ in
            if let code = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(code) { drop(sent) }
            busy.withLock { $0 = false }
            done.signal()
        }.resume()
        if let wait { _ = done.wait(timeout: .now() + wait) }
    }

    private static func drop(_ sent: Set<String>) {
        let kept = outbox.filter { uuid(of: $0).map { !sent.contains($0) } ?? false }
        defaults.set(kept, forKey: outboxKey)
    }
}

enum LimitKind {
    static func of(_ group: LimitGroup) -> String {
        switch group.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "réseaux sociaux": "social"
        case "vidéos", "vidéo": "video"
        case "jeux": "games"
        default: "perso"
        }
    }
}

enum RulesStats {
    static func describe(_ group: LimitGroup) -> [String: Any] {
        [
            "limit_minutes": group.minutes,
            "limit_type": LimitKind.of(group),
            "apps": group.selection.applicationTokens.count,
            "categories": group.selection.categoryTokens.count,
            "sites_in_limit": group.selection.webDomainTokens.count,
        ]
    }

    static func person(_ rules: Rules) -> [String: Any] {
        let groups = rules.groups.filter { !$0.isEmpty }
        return [
            "nb_limites": groups.count,
            "limites_minutes": groups.map(\.minutes).sorted(),
            "limites_types": Array(Set(groups.map(LimitKind.of))).sorted(),
            "minutes_limites_total": groups.map(\.minutes).reduce(0, +),
            "nb_apps_limitees": groups.map { $0.selection.applicationTokens.count }.reduce(0, +),
            "nb_categories_limitees": groups.map { $0.selection.categoryTokens.count }.reduce(0, +),
            "nb_sites_bloques": rules.blockedDomains.count,
            "verrou": rules.denyAppRemoval,
            "debut_journee": rules.dayStart.label,
        ]
    }

    static func changes(from old: Rules, to new: Rules) -> [(event: String, properties: [String: Any])] {
        var out: [(event: String, properties: [String: Any])] = []
        for group in new.groups where !group.isEmpty {
            guard let before = old.groups.first(where: { $0.id == group.id }), !before.isEmpty else {
                out.append(("limit_created", describe(group)))
                continue
            }
            guard before != group else { continue }
            var props = describe(group)
            props["previous_minutes"] = before.minutes
            props["previous_apps"] = before.selection.applicationTokens.count
            props["previous_categories"] = before.selection.categoryTokens.count
            props["looser"] = !Rules(groups: [group]).isAtLeastAsStrict(as: Rules(groups: [before]))
            out.append(("limit_edited", props))
        }
        for group in old.groups where !group.isEmpty && !new.groups.contains(where: { $0.id == group.id && !$0.isEmpty }) {
            out.append(("limit_deleted", describe(group)))
        }
        let added = new.blockedDomains.filter { !old.blockedDomains.contains($0) }.count
        let removed = old.blockedDomains.filter { !new.blockedDomains.contains($0) }.count
        if added > 0 { out.append(("site_blocked", ["added": added, "sites_total": new.blockedDomains.count])) }
        if removed > 0 { out.append(("site_unblocked", ["removed": removed, "sites_total": new.blockedDomains.count])) }
        if old.denyAppRemoval != new.denyAppRemoval { out.append(("lock_changed", ["on": new.denyAppRemoval])) }
        if old.dayStart != new.dayStart { out.append(("day_start_changed", ["day_start": new.dayStart.label, "previous": old.dayStart.label])) }
        return out
    }
}

struct DayTally: Codable, Equatable, Sendable {
    var day: String
    var limit: Int
    var used = 0
    var reachedAt: Date?
    var reminders = 0
    var overrun = 0
    var passes = 0

    func summary(for group: LimitGroup?, dayStart: DayStart, suspended: Bool, calendar: Calendar = .current) -> [String: Any] {
        var props: [String: Any] = [
            "day": day,
            "limit_minutes": limit,
            "used_minutes_min": used,
            "reached": reachedAt != nil,
            "reminders_sent": reminders,
            "overrun_minutes": overrun,
            "passes_opened": passes,
            "suspect": overrun >= Policy.overrunAlert,
            "fine_measure": dayStart.spansMidnight,
            "suspended": suspended,
        ]
        if let reachedAt { props["reached_hour"] = calendar.component(.hour, from: reachedAt) }
        if let group {
            props["limit_type"] = LimitKind.of(group)
            props["apps"] = group.selection.applicationTokens.count
            props["categories"] = group.selection.categoryTokens.count
            props["sites_in_limit"] = group.selection.webDomainTokens.count
        }
        return props
    }
}

enum Daily {
    private static func key(_ id: UUID) -> String { "tally." + id.uuidString }

    static func tally(_ id: UUID) -> DayTally? {
        SharedStorage.defaults.data(forKey: key(id)).flatMap { try? JSONDecoder().decode(DayTally.self, from: $0) }
    }

    static func setTally(_ tally: DayTally?, for id: UUID) {
        SharedStorage.defaults.set(tally.flatMap { try? JSONEncoder().encode($0) }, forKey: key(id))
    }

    @discardableResult
    static func note(_ group: LimitGroup, rules: Rules, now: Date = Date(), _ change: (inout DayTally) -> Void) -> (before: DayTally, after: DayTally) {
        let day = rules.dayStart.dayKey(for: now)
        var current = tally(group.id) ?? DayTally(day: day, limit: group.minutes)
        if current.day != day {
            close(current, group: group, rules: rules)
            current = DayTally(day: day, limit: group.minutes)
        }
        let before = current
        current.limit = group.minutes
        change(&current)
        setTally(current, for: group.id)
        return (before, current)
    }

    static func roll(_ rules: Rules, now: Date = Date()) {
        for group in rules.groups where !group.isEmpty {
            note(group, rules: rules, now: now) { _ in }
        }
    }

    private static func close(_ tally: DayTally, group: LimitGroup, rules: Rules) {
        let props = tally.summary(for: group, dayStart: rules.dayStart, suspended: SharedStorage.suspended)
        Telemetry.record("day_summary", props, at: Date())
    }

    static func minutes(for signal: LimitSignal, event: DeviceActivityEvent.Name, group: LimitGroup, settings: ReminderSettings) -> Int? {
        switch signal {
        case .used(let minutes): minutes
        case .limit: group.minutes + LimitGroup.limitExtra(event)
        case .reminder(let reminder): reminder.minutesUsed(of: group.minutes, settings: settings)
        }
    }
}
