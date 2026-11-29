import Foundation

enum SharedStorage {
    static let groupID: String = (Bundle.main.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? ""

    static var defaults: UserDefaults {
        UserDefaults(suiteName: groupID) ?? .standard
    }

    private static let stateKey = "state.v1"
    private static let knownGroupsKey = "knownGroups.v1"

    static func load() -> TimeKeeperState {
        guard let data = defaults.data(forKey: stateKey),
              let state = try? JSONDecoder().decode(TimeKeeperState.self, from: data) else {
            return TimeKeeperState()
        }
        return state
    }

    static func save(_ state: TimeKeeperState) {
        if let data = try? JSONEncoder().encode(state) {
            defaults.set(data, forKey: stateKey)
        }
    }

    static func todayKey(_ date: Date = Date()) -> String {
        load().active.dayStart.dayKey(for: date)
    }

    static func markShieldedToday(_ id: UUID, now: Date = Date()) {
        let dayStart = load().active.dayStart
        defaults.set(dayStart.dayKey(for: now), forKey: "shieldDay." + id.uuidString)
        if let boot = DeviceClock.bootSession {
            let hold = ShieldHold.make(now: now, dayStart: dayStart, boot: boot, uptime: DeviceClock.uptime)
            defaults.set(try? JSONEncoder().encode(hold), forKey: "shieldHold." + id.uuidString)
        }
    }

    static func isShieldedToday(_ id: UUID) -> Bool {
        if defaults.string(forKey: "shieldDay." + id.uuidString) == todayKey() { return true }
        guard let hold = defaults.data(forKey: "shieldHold." + id.uuidString).flatMap({ try? JSONDecoder().decode(ShieldHold.self, from: $0) }) else { return false }
        return hold.holds(boot: DeviceClock.bootSession, uptime: DeviceClock.uptime)
    }

    static func recordUsage(_ minutes: Int, for id: UUID, day: String) {
        guard minutes > usage(for: id, day: day) else { return }
        defaults.set("\(day)|\(minutes)", forKey: "usage." + id.uuidString)
    }

    static func usage(for id: UUID, day: String) -> Int {
        let parts = (defaults.string(forKey: "usage." + id.uuidString) ?? "").split(separator: "|")
        guard parts.count == 2, parts[0] == day, let minutes = Int(parts[1]) else { return 0 }
        return minutes
    }

    static func night(_ id: UUID) -> NightRecord? {
        defaults.data(forKey: "night." + id.uuidString).flatMap { try? JSONDecoder().decode(NightRecord.self, from: $0) }
    }

    static func setNight(_ record: NightRecord?, for id: UUID) {
        defaults.set(record.flatMap { try? JSONEncoder().encode($0) }, forKey: "night." + id.uuidString)
    }

    static var reminderSettings: ReminderSettings {
        get { defaults.data(forKey: "reminders.v1").flatMap { try? JSONDecoder().decode(ReminderSettings.self, from: $0) } ?? ReminderSettings() }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: "reminders.v1") }
    }

    static func claimReminderToday(_ name: String, for id: UUID) -> Bool {
        let key = "reminder.\(name).\(id.uuidString)"
        let today = todayKey()
        guard defaults.string(forKey: key) != today else { return false }
        defaults.set(today, forKey: key)
        return true
    }

    static func fingerprint(_ id: UUID) -> String? {
        defaults.string(forKey: "fingerprint." + id.uuidString)
    }

    static func setFingerprint(_ value: String?, for id: UUID) {
        defaults.set(value, forKey: "fingerprint." + id.uuidString)
    }

    static var suspended: Bool {
        get { defaults.bool(forKey: "suspended.v1") }
        set { defaults.set(newValue, forKey: "suspended.v1") }
    }

    static var activePass: ActivePass? {
        get { defaults.data(forKey: "pass.active.v1").flatMap { try? JSONDecoder().decode(ActivePass.self, from: $0) } }
        set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: "pass.active.v1") }
    }

    static var passReminder: PassReminder {
        get { defaults.string(forKey: "pass.reminder.v1").flatMap(PassReminder.init(rawValue:)) ?? .minuteBefore }
        set { defaults.set(newValue.rawValue, forKey: "pass.reminder.v1") }
    }

    static var knownGroupIDs: Set<UUID> {
        get { Set((defaults.stringArray(forKey: knownGroupsKey) ?? []).compactMap(UUID.init(uuidString:))) }
        set { defaults.set(newValue.map(\.uuidString), forKey: knownGroupsKey) }
    }

    static func forget(_ id: UUID) {
        defaults.removeObject(forKey: "shieldDay." + id.uuidString)
        defaults.removeObject(forKey: "shieldHold." + id.uuidString)
        defaults.removeObject(forKey: "usage." + id.uuidString)
        defaults.removeObject(forKey: "night." + id.uuidString)
        defaults.removeObject(forKey: "fingerprint." + id.uuidString)
        defaults.removeObject(forKey: "tally." + id.uuidString)
        for reminder in Reminder.allCases.map(\.rawValue) {
            defaults.removeObject(forKey: "reminder.\(reminder).\(id.uuidString)")
        }
    }
}
