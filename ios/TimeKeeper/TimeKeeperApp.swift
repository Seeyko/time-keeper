import SwiftUI
import WidgetKit
import FamilyControls
import UserNotifications
import StoreKit

@main
struct TimeKeeperApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel(
        demo: ProcessInfo.processInfo.arguments.contains("-demo"),
        demoOnboarding: ProcessInfo.processInfo.arguments.contains("-onboarding")
    )
    @StateObject private var store = Store(
        demo: ["-demo", "-onboarding", "-paywall"].contains(where: ProcessInfo.processInfo.arguments.contains),
        paywall: ProcessInfo.processInfo.arguments.contains("-paywall")
    )

    @StateObject private var pass = PassModel(
        demo: ["-demo", "-onboarding"].contains(where: ProcessInfo.processInfo.arguments.contains)
    )

    init() {
        Analytics.start()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(pass)
                .environmentObject(store)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var pass: PassModel
    @ObservedObject private var auth = AuthorizationCenter.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.requestReview) private var requestReview

    var body: some View {
        Group {
            if !model.hasOnboarded {
                OnboardingFlow()
            } else if store.access != .granted {
                PaywallView()
            } else if model.demo || auth.authorizationStatus == .approved {
                MainView()
            } else {
                AccessView()
            }
        }
        .animation(.smooth, value: model.hasOnboarded)
        .animation(.smooth, value: store.access)
        .tint(Theme.accent)
        .onAppear {
            model.refresh()
            pass.refresh()
            stageCapture()
        }
        .task { await store.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Analytics.capture("app_opened", person: RulesStats.person(model.active))
                model.refresh()
                pass.refresh()
                Task { await store.refresh() }
                askForReview()
            } else if phase == .background {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}

extension RootView {
    private func askForReview() {
        guard !model.demo, model.hasOnboarded, store.access == .granted else { return }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let blocked = model.active.groups.contains { model.isBlockedToday($0.id) }
        var ask = ReviewAsk.load()
        ask.record(day: SharedStorage.todayKey(), blocked: blocked)
        if ask.shouldAsk(version: version, blockedNow: blocked) {
            ask.askedVersion = version
            requestReview()
        }
        ask.save()
    }

    private func stageCapture() {
        let arguments = ProcessInfo.processInfo.arguments
        guard pass.demo, let group = model.active.groups.first else { return }
        let dayStart = model.active.dayStart
        if arguments.contains("-pass-open") {
            _ = try? pass.open(group, blocked: true, dayStart: dayStart)
        } else if arguments.contains("-pass-vide") {
            _ = try? pass.open(group, blocked: true, dayStart: dayStart, now: pass.now.addingTimeInterval(-2 * Policy.passDuration))
            pass.refresh()
        }
    }
}

@MainActor
final class AppModel: ObservableObject {
    let demo: Bool
    @Published private(set) var state: TimeKeeperState
    @Published private(set) var hasOnboarded: Bool
    @Published private(set) var reminders: ReminderSettings
    @Published private(set) var notificationsDenied = false

    private static let onboardedKey = "onboarded.v1"

    init(demo: Bool, demoOnboarding: Bool = false) {
        self.demo = demo || demoOnboarding
        let loaded = demoOnboarding ? TimeKeeperState() : demo ? AppModel.demoState : SharedStorage.load()
        state = loaded
        reminders = demo || demoOnboarding ? ReminderSettings() : SharedStorage.reminderSettings
        hasOnboarded = demoOnboarding ? false : demo || UserDefaults.standard.bool(forKey: AppModel.onboardedKey) || !loaded.active.isUnrestricted
    }

    func applyOnboarding(_ rules: Rules) {
        save(rules, source: "onboarding")
    }

    func finishOnboarding() {
        Analytics.capture("onboarding_completed", person: ["onboarding_termine": true])
        if !demo {
            UserDefaults.standard.set(true, forKey: AppModel.onboardedKey)
        }
        hasOnboarded = true
    }

    var draft: Rules { state.draft }
    var active: Rules { state.active }

    func refresh() {
        if demo { return }
        guard AuthorizationCenter.shared.authorizationStatus == .approved else { return }
        Engine.applyPendingIfDue()
        state = SharedStorage.load()
        Daily.roll(state.active)
        Analytics.flush()
        if !state.active.groups.isEmpty { Reminder.requestPermission() }
        refreshNotificationStatus()
    }

    private func refreshNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let denied = settings.authorizationStatus == .denied
            let allowed = settings.authorizationStatus == .authorized && settings.timeSensitiveSetting != .disabled
            Task { @MainActor in
                self.notificationsDenied = denied
                AppModel.trackNotifications(allowed)
            }
        }
    }

    private static func trackNotifications(_ allowed: Bool) {
        let key = "analytics.notifications.v1"
        guard UserDefaults.standard.object(forKey: key) as? Bool != allowed else { return }
        UserDefaults.standard.set(allowed, forKey: key)
        Analytics.capture("$set", person: ["notifications": allowed])
    }

    func setReminders(_ settings: ReminderSettings) {
        reminders = settings
        if demo { return }
        SharedStorage.reminderSettings = settings
        Engine.sync(state.active)
        let person: [String: Any] = ["rappel_moitie": settings.atHalf, "rappel_avant_min": settings.minutesBefore]
        Analytics.capture("reminder_settings_changed", ["at_half": settings.atHalf, "minutes_before": settings.minutesBefore], person: person)
    }

    @discardableResult
    func save(_ rules: Rules, source: String? = "app") -> SaveOutcome {
        if demo {
            state = Engine.plan(state, draft: rules, now: Date())
            if let date = state.pendingEffective, state.pending != nil { return .delayed(until: date) }
            return .immediate
        }
        let before = state.draft
        let outcome = Engine.save(draft: rules)
        state = SharedStorage.load()
        if let source { track(from: before, to: state.draft, outcome: outcome, source: source) }
        return outcome
    }

    private func track(from old: Rules, to new: Rules, outcome: SaveOutcome, source: String) {
        let delayed = outcome != .immediate
        for change in RulesStats.changes(from: old, to: new) {
            var props = change.properties
            props["delayed"] = delayed
            props["source"] = source
            Analytics.capture(change.event, props, person: RulesStats.person(state.active))
        }
    }

    func upsert(_ group: LimitGroup) -> SaveOutcome {
        var rules = draft
        if let i = rules.groups.firstIndex(where: { $0.id == group.id }) {
            rules.groups[i] = group
        } else {
            rules.groups.append(group)
        }
        return save(rules)
    }

    func deleteGroup(_ id: UUID) -> SaveOutcome {
        var rules = draft
        rules.groups.removeAll { $0.id == id }
        return save(rules)
    }

    func addDomain(_ domain: String) -> SaveOutcome {
        var rules = draft
        if !rules.blockedDomains.contains(domain) { rules.blockedDomains.append(domain) }
        return save(rules)
    }

    func removeDomain(_ domain: String) -> SaveOutcome {
        var rules = draft
        rules.blockedDomains.removeAll { $0 == domain }
        return save(rules)
    }

    func setDenyAppRemoval(_ on: Bool) -> SaveOutcome {
        var rules = draft
        rules.denyAppRemoval = on
        return save(rules)
    }

    func setDayStart(_ dayStart: DayStart) -> SaveOutcome {
        var rules = draft
        rules.dayStart = dayStart.clamped
        return save(rules)
    }

    func cancelPending() {
        guard state.pending != nil else { return }
        save(active, source: nil)
        Analytics.capture("change_cancelled")
    }

    func isBlockedToday(_ id: UUID) -> Bool {
        if demo { return state.active.groups.prefix(2).contains { $0.id == id } }
        return SharedStorage.isShieldedToday(id)
    }

    func hasPendingChange(_ id: UUID) -> Bool {
        guard state.pending != nil else { return false }
        return draft.groups.first(where: { $0.id == id }) != active.groups.first(where: { $0.id == id })
    }

    func isDomainPendingRemoval(_ domain: String) -> Bool {
        state.pending != nil && active.blockedDomains.contains(domain) && !draft.blockedDomains.contains(domain)
    }

    private static var demoState: TimeKeeperState {
        var rules = Rules()
        rules.groups = [
            LimitGroup(name: String(localized: "Réseaux sociaux"), minutes: 30),
            LimitGroup(name: String(localized: "Vidéo"), minutes: 45),
            LimitGroup(name: String(localized: "Jeux"), minutes: 20),
        ]
        rules.blockedDomains = ["youtube.com", "instagram.com", "tiktok.com"]
        rules.denyAppRemoval = true
        rules.dayStart = DayStart(hour: 4, minute: 0)
        return TimeKeeperState(active: rules)
    }
}
