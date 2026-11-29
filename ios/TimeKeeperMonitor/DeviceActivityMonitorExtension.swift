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
        guard let id = LimitGroup.id(from: activity) ?? Night.groupID(from: activity) else { return }
        let rules = SharedStorage.load().active
        guard let group = rules.groups.first(where: { $0.id == id }) else { return }
        let today = SharedStorage.todayKey()

        switch signal {
        case .reminder(let reminder):
            let settings = SharedStorage.reminderSettings
            if reminder.minutesUsed(of: group.minutes, settings: settings) != nil && !SharedStorage.isShieldedToday(id) && SharedStorage.claimReminderToday(reminder.rawValue, for: id) {
                reminder.post(for: group, settings: settings)
            }
        case .used(let minutes):
            SharedStorage.recordUsage(minutes, for: id, day: today)
            Night.arm(group, rules: rules)
        case .limit:
            SharedStorage.markShieldedToday(id)
            if SharedStorage.activePass?.groupID != id { Shield.apply(group) }
        }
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
