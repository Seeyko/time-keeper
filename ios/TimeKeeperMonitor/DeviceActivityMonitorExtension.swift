import DeviceActivity
import ManagedSettings
import Foundation

final class DeviceActivityMonitorExtension: DeviceActivityMonitor {

    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        Engine.closePassIfDue()
        if let id = Night.groupID(from: activity) {
            if !SharedStorage.isShieldedToday(id), nightLimitReachable(id) {
                breakSession(id)
                Shield.clear(id)
            }
            return
        }
        guard let id = LimitGroup.id(from: activity) else { return }
        defer { roll() }
        if SharedStorage.isShieldedToday(id) {
            reapply(id)
        } else {
            if SharedStorage.activePass?.groupID == id {
                PassReminder.cancel()
                Engine.closePass(of: id)
            }
            if !SharedStorage.load().active.dayStart.spansMidnight { breakSession(id) }
            Shield.clear(id)
        }
        armNight(id)
    }

    override func intervalWillEndWarning(for activity: DeviceActivityName) {
        super.intervalWillEndWarning(for: activity)
        closePass(for: activity)
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        closePass(for: activity)
        guard !SharedStorage.suspended, let id = LimitGroup.id(from: activity) else { return }
        let rules = SharedStorage.load().active
        guard let group = rules.groups.first(where: { $0.id == id }) else { return }
        Engine.arm(group, rules: rules)
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        if closePass(for: activity) { return }
        guard !SharedStorage.suspended, let signal = LimitSignal(event) else { return }
        let night = Night.groupID(from: activity)
        guard let id = LimitGroup.id(from: activity) ?? night else { return }
        let rules = SharedStorage.load().active
        guard let group = rules.groups.first(where: { $0.id == id }) else { return }
        let today = SharedStorage.todayKey()

        switch signal {
        case .reminder(let reminder):
            let settings = SharedStorage.reminderSettings
            if reminder.minutesUsed(of: group.minutes, settings: settings) != nil && !SharedStorage.isShieldedToday(id) && SharedStorage.claimReminderToday(reminder.rawValue, for: id) {
                reminder.post(for: group, settings: settings)
                track(signal, event: event, group: group, rules: rules, night: night != nil, posted: reminder)
                return
            }
        case .used(let minutes):
            SharedStorage.recordUsage(minutes, for: id, day: today)
            Night.arm(group, rules: rules)
        case .limit:
            SharedStorage.markShieldedToday(id)
            if SharedStorage.activePass?.groupID != id { Shield.apply(group) }
        }
        track(signal, event: event, group: group, rules: rules, night: night != nil, posted: nil)
    }

    private func track(_ signal: LimitSignal, event: DeviceActivityEvent.Name, group: LimitGroup, rules: Rules, night: Bool, posted: Reminder?) {
        let settings = SharedStorage.reminderSettings
        let used = Daily.minutes(for: signal, event: event, group: group, settings: settings) ?? 0
        let extra = signal == .limit ? LimitGroup.limitExtra(event) : 0
        let passOpen = SharedStorage.activePass?.groupID == group.id
        let (before, after) = Daily.note(group, rules: rules) { tally in
            tally.used = max(tally.used, used)
            if posted != nil { tally.reminders += 1 }
            if signal == .limit {
                if tally.reachedAt == nil { tally.reachedAt = Date() }
                tally.overrun = max(tally.overrun, extra)
            }
        }
        var props = RulesStats.describe(group)
        props["night"] = night
        props["hour"] = Calendar.current.component(.hour, from: Date())
        if let posted {
            props["kind"] = posted.rawValue
            props["minutes_left"] = group.minutes - used
            Telemetry.record("limit_reminder_sent", props)
        }
        if signal == .limit, before.reachedAt == nil {
            props["used_before"] = before.used
            props["pass_open"] = passOpen
            Telemetry.record("limit_reached", props, person: ["deja_bloque": true])
        }
        if signal == .limit, extra >= Policy.overrunAlert, after.overrun > before.overrun {
            props["overrun_minutes"] = extra
            props["pass_open"] = passOpen
            props["passes_today"] = after.passes
            props["shielded"] = SharedStorage.isShieldedToday(group.id)
            Telemetry.record("limit_overrun", props)
        }
        Telemetry.flush(wait: 5)
    }

    private func roll() {
        Daily.roll(SharedStorage.load().active)
        Telemetry.flush(wait: 5)
    }

    private func reapply(_ id: UUID) {
        guard !SharedStorage.suspended, SharedStorage.activePass?.groupID != id,
              let group = SharedStorage.load().active.groups.first(where: { $0.id == id }) else { return }
        Shield.apply(group)
    }

    private func nightLimitReachable(_ id: UUID) -> Bool {
        let rules = SharedStorage.load().active
        guard let group = rules.groups.first(where: { $0.id == id }) else { return false }
        let used = SharedStorage.usage(for: id, day: SharedStorage.todayKey())
        return Night.remaining(limit: group.minutes, used: used) <= Night.minutes(dayStart: rules.dayStart)
    }

    private func breakSession(_ id: UUID) {
        guard !SharedStorage.suspended, SharedStorage.activePass?.groupID != id,
              let group = SharedStorage.load().active.groups.first(where: { $0.id == id }) else { return }
        Shield.apply(group)
        Thread.sleep(forTimeInterval: Policy.sessionBreak)
    }

    private func armNight(_ id: UUID) {
        guard !SharedStorage.suspended else { return }
        let rules = SharedStorage.load().active
        guard let group = rules.groups.first(where: { $0.id == id }) else { return }
        Night.arm(group, rules: rules)
    }

    @discardableResult
    private func closePass(for activity: DeviceActivityName) -> Bool {
        guard let id = ActivePass.groupID(from: activity) else {
            Engine.closePassIfDue()
            return false
        }
        Engine.closePass(of: id)
        return true
    }
}
