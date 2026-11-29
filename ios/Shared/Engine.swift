import Foundation
import FamilyControls
import ManagedSettings
import DeviceActivity

enum SaveOutcome: Equatable {
    case immediate
    case delayed(until: Date)
}

enum Shield {
    static func apply(_ group: LimitGroup) {
        let store = ManagedSettingsStore(named: group.storeName)
        let sel = group.selection
        store.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        store.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        store.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        store.shield.webDomainCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
    }

    static func clear(_ id: UUID) {
        ManagedSettingsStore(named: LimitGroup.storeName(for: id)).clearAllSettings()
    }
}

enum Engine {
    @discardableResult
    static func save(draft: Rules, now: Date = Date()) -> SaveOutcome {
        var state = SharedStorage.load()
        state = plan(state, draft: draft, now: now)
        SharedStorage.save(state)
        sync(state.active)
        if let date = state.pendingEffective, state.pending != nil { return .delayed(until: date) }
        return .immediate
    }

    static func plan(_ current: TimeKeeperState, draft: Rules, now: Date) -> TimeKeeperState {
        var state = current
        state.active = state.active.isUnrestricted && state.pending == nil ? draft : Rules.strictest(state.active, draft)
        if draft == state.active {
            state.pending = nil
            state.pendingEffective = nil
        } else {
            let keepTimer = state.pending.map { draft.isAtLeastAsStrict(as: $0) } ?? false
            if !keepTimer || state.pendingEffective == nil {
                state.pendingEffective = now.addingTimeInterval(Policy.loosenDelay)
            }
            state.pending = draft
        }
        return state
    }

    static func promote(_ current: TimeKeeperState, now: Date) -> TimeKeeperState {
        var state = current
        if let pending = state.pending, let date = state.pendingEffective, date <= now {
            state.active = pending
            state.pending = nil
            state.pendingEffective = nil
        }
        return state
    }

    static func applyPendingIfDue(now: Date = Date()) {
        let state = promote(SharedStorage.load(), now: now)
        SharedStorage.save(state)
        sync(state.active)
    }

    static func sync(_ rules: Rules) {
        closePassIfDue()
        let center = DeviceActivityCenter()
        if SharedStorage.suspended {
            suspend(center)
            return
        }

        let currentIDs = Set(rules.groups.map(\.id))
        let monitored = Set(rules.groups.filter { !$0.isEmpty }.map(\.activityName))
        for activity in center.activities where LimitGroup.id(from: activity) != nil && !monitored.contains(activity) {
            center.stopMonitoring([activity])
        }
        for activity in center.activities {
            if let id = Night.groupID(from: activity), !currentIDs.contains(id) { center.stopMonitoring([activity]) }
        }
        for id in SharedStorage.knownGroupIDs where !currentIDs.contains(id) {
            Shield.clear(id)
            SharedStorage.forget(id)
        }
        SharedStorage.knownGroupIDs = currentIDs
        if let pass = SharedStorage.activePass, !currentIDs.contains(pass.groupID) {
            PassReminder.cancel()
            closePass()
        }
        let openID = SharedStorage.activePass?.groupID

        for group in rules.groups {
            if SharedStorage.isShieldedToday(group.id) {
                if group.id != openID { Shield.apply(group) }
            } else {
                Shield.clear(group.id)
            }
            arm(group, rules: rules, center: center, daily: true)
        }

        let domains = ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "domains"))
        let filtered = filteredDomains(rules.blockedDomains)
        domains.webContent.blockedByFilter = filtered.isEmpty ? nil : .specific(filtered)

        let global = ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "global"))
        global.application.denyAppRemoval = rules.denyAppRemoval ? true : nil
    }

    private static func suspend(_ center: DeviceActivityCenter) {
        center.stopMonitoring(center.activities.filter { LimitGroup.id(from: $0) != nil || Night.groupID(from: $0) != nil || ActivePass.groupID(from: $0) != nil })
        if SharedStorage.activePass != nil {
            SharedStorage.activePass = nil
            PassReminder.cancel()
        }
        for id in SharedStorage.knownGroupIDs {
            Shield.clear(id)
            SharedStorage.setFingerprint(nil, for: id)
            SharedStorage.setNight(nil, for: id)
        }
        ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "domains")).clearAllSettings()
        ManagedSettingsStore(named: ManagedSettingsStore.Name(rawValue: "global")).clearAllSettings()
    }

    @discardableResult
    static func openPass(for group: LimitGroup, now: Date = Date()) throws -> ActivePass {
        closePassIfDue(now: now)
        let rules = SharedStorage.load().active
        let zone = TimeZone.current
        var calendar = Calendar.current
        calendar.timeZone = zone
        guard let ledger = PassStore.load(now: now, timeZone: zone) else { throw PassError.storage }
        let target = rules.groups.first { $0.id == group.id }
        let verdict = Pass.availability(
            ledger,
            now: now,
            timeZone: zone,
            calendar: calendar,
            dayStart: rules.dayStart,
            hasBlockedGroup: target != nil && SharedStorage.isShieldedToday(group.id),
            suspended: SharedStorage.suspended,
            passActive: SharedStorage.activePass
        )
        guard verdict == .available, let target else { throw PassError.refused(verdict) }

        let pass = ActivePass(groupID: target.id, opened: now, until: now.addingTimeInterval(Policy.passDuration))
        let center = DeviceActivityCenter()
        let stale = center.activities.filter { ActivePass.groupID(from: $0) != nil }
        if !stale.isEmpty { center.stopMonitoring(stale) }
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        let schedule = DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(parts, from: now),
            intervalEnd: calendar.dateComponents(parts, from: now.addingTimeInterval(Policy.passMonitorWindow)),
            repeats: false,
            warningTime: DateComponents(minute: Int((Policy.passMonitorWindow - Policy.passDuration) / 60))
        )
        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        if !target.isEmpty {
            events[ActivePass.eventName] = DeviceActivityEvent(
                applications: target.selection.applicationTokens,
                categories: target.selection.categoryTokens,
                webDomains: target.selection.webDomainTokens,
                threshold: DateComponents(minute: Int(Policy.passDuration / 60)),
                includesPastActivity: false
            )
        }
        do {
            try center.startMonitoring(pass.activityName, during: schedule, events: events)
        } catch {
            NSLog("TimeKeeper startMonitoring pass: \(error)")
            throw PassError.monitoring
        }
        let spent = Pass.spend(ledger, now: now, timeZone: zone, calendar: calendar, dayStart: rules.dayStart)
        guard PassStore.save(spent) else {
            center.stopMonitoring([pass.activityName])
            throw PassError.storage
        }
        SharedStorage.activePass = pass
        Shield.clear(target.id)
        return pass
    }

    static func closePassIfDue(now: Date = Date()) {
        guard let pass = SharedStorage.activePass, pass.isOver(at: now) else { return }
        closePass()
    }

    static func closePass(of id: UUID? = nil) {
        if let pass = SharedStorage.activePass, id == nil || id == pass.groupID {
            if !SharedStorage.suspended, SharedStorage.isShieldedToday(pass.groupID),
               let group = SharedStorage.load().active.groups.first(where: { $0.id == pass.groupID }) {
                Shield.apply(group)
            }
            SharedStorage.activePass = nil
        }
        let open = SharedStorage.activePass?.activityName
        let center = DeviceActivityCenter()
        let stale = center.activities.filter { ActivePass.groupID(from: $0) != nil && $0 != open }
        if !stale.isEmpty { center.stopMonitoring(stale) }
    }

    static func filteredDomainNames(_ base: [String]) -> [String] {
        var names = base
        for d in base { names += ["www." + d, "m." + d] }
        var seen = Set<String>()
        return Array(names.filter { seen.insert($0).inserted }.prefix(Policy.maxFilteredDomains))
    }

    static func filteredDomains(_ base: [String]) -> Set<WebDomain> {
        Set(filteredDomainNames(base).map { WebDomain(domain: $0) })
    }

    static func arm(_ group: LimitGroup, rules: Rules, center: DeviceActivityCenter = DeviceActivityCenter(), daily: Bool = false, now: Date = Date()) {
        guard !group.isEmpty else {
            center.stopMonitoring([group.activityName])
            SharedStorage.setFingerprint(nil, for: group.id)
            Night.arm(group, rules: rules, center: center, now: now)
            return
        }
        let reminders = SharedStorage.reminderSettings
        let base = "v3|\(reminders.fingerprint)|\(rules.dayStart.label)|\(group.minutes)|\(selectionFingerprint(group))"
        let day = rules.dayStart.dayKey(for: now)
        let fp = base + "|" + day
        let stored = SharedStorage.fingerprint(group.id)
        let stale = stored.map { !$0.hasPrefix(base + "|") } ?? true
        let rearm = daily && stored != fp && Engine.isSafeToRearm(dayStart: rules.dayStart, now: now)
        if !center.activities.contains(group.activityName) || stale || rearm {
            let schedule = DeviceActivitySchedule(
                intervalStart: rules.dayStart.intervalStart,
                intervalEnd: rules.dayStart.intervalEnd,
                repeats: true
            )
            var plan = LimitGroup.thresholdPlan(remaining: group.minutes)
            if rules.dayStart.spansMidnight { plan.merge(LimitGroup.checkpointPlan(minutes: group.minutes)) { first, _ in first } }
            plan.merge(Reminder.plan(limit: group.minutes, settings: reminders)) { first, _ in first }
            SharedStorage.setFingerprint(fp, for: group.id)
            center.stopMonitoring([group.activityName])
            do {
                try center.startMonitoring(group.activityName, during: schedule, events: group.events(LimitGroup.fitting(plan, within: rules.dayStart.dayMinutes)))
            } catch {
                SharedStorage.setFingerprint(nil, for: group.id)
                NSLog("TimeKeeper startMonitoring \(group.name): \(error)")
            }
        }
        Night.arm(group, rules: rules, center: center, now: now)
    }

    static func isSafeToRearm(dayStart: DayStart, now: Date, calendar: Calendar = .current) -> Bool {
        let seconds = now.timeIntervalSince(calendar.startOfDay(for: now))
        return seconds >= dayStart.secondsFromMidnight + Policy.rearmMargin && seconds <= 86_400 - Policy.rearmMargin
    }

    static func selectionFingerprint(_ group: LimitGroup) -> String {
        ((try? JSONEncoder().encode(group.selection)) ?? Data()).base64EncodedString()
    }
}
