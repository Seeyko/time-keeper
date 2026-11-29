import Foundation
import DeviceActivity

enum LimitSignal: Equatable {
    case limit
    case used(Int)
    case reminder(Reminder)

    init?(_ name: DeviceActivityEvent.Name) {
        let raw = name.rawValue
        if raw == LimitGroup.eventName.rawValue || raw.hasPrefix(LimitGroup.limitPrefix + ".") {
            self = .limit
        } else if raw.hasPrefix(LimitGroup.checkpointPrefix), let minutes = Int(raw.dropFirst(LimitGroup.checkpointPrefix.count)) {
            self = .used(minutes)
        } else if let reminder = Reminder(rawValue: raw) {
            self = .reminder(reminder)
        } else {
            return nil
        }
    }
}

enum Night {
    static let prefix = "night."

    static func activityName(_ id: UUID) -> DeviceActivityName { DeviceActivityName(rawValue: prefix + id.uuidString) }

    static func groupID(from activity: DeviceActivityName) -> UUID? {
        let raw = activity.rawValue
        guard raw.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(raw.dropFirst(prefix.count)))
    }

    static func minutes(dayStart: DayStart) -> Int {
        Int(dayStart.secondsFromMidnight / 60)
    }

    static func isMonitored(dayStart: DayStart) -> Bool {
        dayStart.secondsFromMidnight >= Policy.minimumInterval
    }

    static func intervalEnd(dayStart: DayStart) -> DateComponents {
        let end = Int(dayStart.secondsFromMidnight) - 1
        return DateComponents(hour: end / 3600, minute: (end % 3600) / 60, second: end % 60)
    }

    static func remaining(limit: Int, used: Int) -> Int {
        max(1, limit - used)
    }

    static func arm(_ group: LimitGroup, rules: Rules, center: DeviceActivityCenter = DeviceActivityCenter(), now: Date = Date()) {
        let name = activityName(group.id)
        guard !group.isEmpty, isMonitored(dayStart: rules.dayStart) else {
            center.stopMonitoring([name])
            SharedStorage.setNight(nil, for: group.id)
            return
        }
        let day = rules.dayStart.dayKey(for: now)
        let used = SharedStorage.usage(for: group.id, day: day)
        let remaining = remaining(limit: group.minutes, used: used)
        let reminders = SharedStorage.reminderSettings
        let fp = "v3|\(day)|\(remaining)|\(reminders.fingerprint)|\(rules.dayStart.label)|\(Engine.selectionFingerprint(group))"
        if center.activities.contains(name), SharedStorage.night(group.id)?.fingerprint == fp { return }

        var plan = LimitGroup.thresholdPlan(remaining: remaining)
        plan.merge(Reminder.plan(limit: group.minutes, settings: reminders, alreadyUsed: used)) { first, _ in first }
        let schedule = DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0, second: 0),
            intervalEnd: intervalEnd(dayStart: rules.dayStart),
            repeats: true
        )
        SharedStorage.setNight(NightRecord(fingerprint: fp), for: group.id)
        do {
            try center.startMonitoring(name, during: schedule, events: group.events(LimitGroup.fitting(plan, within: minutes(dayStart: rules.dayStart))))
        } catch {
            SharedStorage.setNight(nil, for: group.id)
            NSLog("TimeKeeper startMonitoring night \(group.name): \(error)")
        }
    }
}

struct NightRecord: Codable, Equatable {
    var fingerprint: String
}

struct ShieldHold: Codable, Equatable {
    var boot: String
    var until: TimeInterval

    static func make(now: Date, dayStart: DayStart, boot: String, uptime: TimeInterval, calendar: Calendar = .current) -> ShieldHold {
        let next = dayStart.nextStart(after: now, calendar: calendar)
        return ShieldHold(boot: boot, until: uptime + next.timeIntervalSince(now))
    }

    func holds(boot current: String?, uptime: TimeInterval) -> Bool {
        guard let current, current == boot else { return false }
        return uptime + Policy.clockTolerance < until
    }
}

enum DeviceClock {
    static var uptime: TimeInterval {
        TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
    }

    static var bootSession: String? {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else { return nil }
        let value = String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return value.isEmpty ? nil : value
    }
}
