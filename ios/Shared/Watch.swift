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

struct NightWindow: Equatable {
    var day: String
    var midnight: Date
    var start: Date
    var end: Date

    static func current(dayStart: DayStart, now: Date, calendar: Calendar = .current) -> NightWindow? {
        guard dayStart.spansMidnight else { return nil }
        let day = dayStart.dayKey(for: now, calendar: calendar)
        let logicalDate = now.addingTimeInterval(-dayStart.secondsFromMidnight)
        guard let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: logicalDate)) else { return nil }
        let midnight = calendar.startOfDay(for: next)
        guard let dayEnd = calendar.date(bySettingHour: dayStart.hour, minute: dayStart.minute, second: 0, of: midnight) else { return nil }
        let start = max(midnight, now)
        let end = max(dayEnd, start.addingTimeInterval(Policy.minimumInterval)).addingTimeInterval(-1)
        return NightWindow(day: day, midnight: midnight, start: start, end: end)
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

    static func remaining(limit: Int, used: Int) -> Int {
        max(1, limit - used)
    }

    static func arm(_ group: LimitGroup, rules: Rules, center: DeviceActivityCenter = DeviceActivityCenter(), now: Date = Date()) {
        let name = activityName(group.id)
        guard !group.isEmpty, let window = NightWindow.current(dayStart: rules.dayStart, now: now) else {
            center.stopMonitoring([name])
            SharedStorage.setNight(nil, for: group.id)
            return
        }
        let used = SharedStorage.usage(for: group.id, day: window.day)
        let remaining = remaining(limit: group.minutes, used: used)
        let reminders = SharedStorage.reminderSettings
        let fp = "\(window.day)|\(remaining)|\(reminders.fingerprint)|\(Engine.selectionFingerprint(group))"
        if center.activities.contains(name), SharedStorage.night(group.id)?.fingerprint == fp { return }

        var plan = LimitGroup.thresholdPlan(remaining: remaining)
        plan.merge(Reminder.plan(limit: group.minutes, settings: reminders, alreadyUsed: used)) { first, _ in first }
        let events = group.events(plan)
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let calendar = Calendar.current
        center.stopMonitoring([name])
        for start in window.start > window.midnight ? [window.midnight, window.start] : [window.start] {
            let schedule = DeviceActivitySchedule(
                intervalStart: calendar.dateComponents(parts, from: start),
                intervalEnd: calendar.dateComponents(parts, from: window.end),
                repeats: false
            )
            do {
                try center.startMonitoring(name, during: schedule, events: events)
                SharedStorage.setNight(NightRecord(day: window.day, fingerprint: fp), for: group.id)
                return
            } catch {
                NSLog("TimeKeeper startMonitoring night \(group.name): \(error)")
            }
        }
    }
}

struct NightRecord: Codable, Equatable {
    var day: String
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
