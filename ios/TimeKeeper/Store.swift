import Foundation
import StoreKit
import UserNotifications

enum Plan: String, CaseIterable, Identifiable, Sendable {
    case yearly = "com.seeyko.timekeeper.annuel"
    case lifetime = "com.seeyko.timekeeper.vie"

    static let trialDays = 7
    static let trialReminderDay = 5

    var id: String { rawValue }

    var name: String {
        switch self {
        case .yearly: String(localized: "1 an")
        case .lifetime: String(localized: "À vie")
        }
    }

    var euroCents: Int {
        switch self {
        case .yearly: 1999
        case .lifetime: 3999
        }
    }

    func cta(trial: Bool) -> String {
        self == .yearly && trial ? String(localized: "Essayer \(Plan.trialDays) jours gratuits") : String(localized: "Continuer")
    }

    func terms(price: String, trial: Bool) -> String {
        switch self {
        case .yearly: trial ? String(localized: "Puis \(price) par an. Annulable à tout moment.") : String(localized: "\(price) par an. Annulable à tout moment.")
        case .lifetime: String(localized: "\(price) une seule fois. Aucun abonnement.")
        }
    }
}

enum AccessDecision {
    static func decide(entitled: Bool, previouslyGranted: Bool, sandbox: Bool, lapsed: Bool) -> Store.Access {
        if entitled { return .granted }
        if previouslyGranted && (sandbox || !lapsed) { return .granted }
        return .none
    }
}

extension Product.PurchaseResult {
    var outcome: String {
        switch self {
        case .pending: "purchase_pending"
        case .userCancelled: "purchase_cancelled"
        default: "purchase_unverified"
        }
    }
}

@MainActor
final class Store: ObservableObject {
    enum Access: Equatable {
        case unknown, granted, none
    }

    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacy = URL(string: "https://github.com/Seeyko/time-keeper/blob/main/PRIVACY.md")!

    @Published private(set) var access: Access
    @Published private(set) var products: [Plan: Product] = [:]
    @Published private(set) var trialEligible = true
    @Published private(set) var purchasing: Plan?
    @Published private(set) var testFlightInEuros = false

    private let demo: Bool
    private var updates: Task<Void, Never>?
    private static let grantedKey = "access.granted.v1"
    private static let euroStorefronts: Set<String> = [
        "AUT", "BEL", "BGR", "CYP", "DEU", "ESP", "EST", "FIN", "FRA", "GRC", "HRV",
        "IRL", "ITA", "LTU", "LUX", "LVA", "MLT", "NLD", "PRT", "SVK", "SVN",
    ]

    init(demo: Bool, paywall: Bool) {
        self.demo = demo
        if demo {
            access = paywall ? .none : .granted
        } else {
            access = UserDefaults.standard.bool(forKey: Store.grantedKey) ? .granted : .unknown
        }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
    }

    func price(_ plan: Plan) -> String? {
        guard let product = products[plan] else { return nil }
        guard testFlightInEuros, product.priceFormatStyle.currencyCode != "EUR" else { return product.displayPrice }
        return (Decimal(plan.euroCents) / 100).formatted(.currency(code: "EUR"))
    }

    func refresh() async {
        if !demo, !testFlightInEuros {
            testFlightInEuros = await Store.isTestFlightInEuros()
        }
        if products.count < Plan.allCases.count,
           let loaded = try? await Product.products(for: Plan.allCases.map(\.rawValue)) {
            products = Dictionary(uniqueKeysWithValues: loaded.compactMap { product in
                Plan(rawValue: product.id).map { ($0, product) }
            })
        }
        if let subscription = products[.yearly]?.subscription {
            trialEligible = await subscription.isEligibleForIntroOffer
        }
        var entitled = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, Plan(rawValue: transaction.productID) != nil, transaction.revocationDate == nil {
                entitled = true
            }
        }
        if demo {
            if entitled { setAccess(.granted) }
            return
        }
        let previouslyGranted = UserDefaults.standard.bool(forKey: Store.grantedKey)
        let sandbox = previouslyGranted && !entitled ? await Store.isSandbox() : false
        let lapsed = previouslyGranted && !entitled && !sandbox ? await Store.hasLapsed() : false
        setAccess(AccessDecision.decide(entitled: entitled, previouslyGranted: previouslyGranted, sandbox: sandbox, lapsed: lapsed))
    }

    private static func isSandbox() async -> Bool {
        guard case .verified(let app)? = try? await AppTransaction.shared else { return false }
        return app.environment == .sandbox || app.environment == .xcode
    }

    private static func hasLapsed(now: Date = Date()) async -> Bool {
        var found = false
        for plan in Plan.allCases {
            guard case .verified(let transaction)? = await Transaction.latest(for: plan.rawValue) else { continue }
            found = true
            let expired = transaction.expirationDate.map { $0 <= now } ?? false
            if transaction.revocationDate == nil && !expired { return false }
        }
        return found
    }

    func purchase(_ plan: Plan) async {
        guard let product = products[plan], purchasing == nil else { return }
        purchasing = plan
        defer { purchasing = nil }
        Analytics.capture("purchase_started", ["product_id": plan.rawValue])
        let result: Product.PurchaseResult
        do {
            result = try await product.purchase()
        } catch {
            Analytics.capture("purchase_failed", ["product_id": plan.rawValue, "error": String(describing: error)])
            return
        }
        guard case .success(.verified(let transaction)) = result else {
            Analytics.capture(result.outcome, ["product_id": plan.rawValue])
            return
        }
        let trial = transaction.offer?.type == .introductory
        if trial {
            scheduleTrialReminder(from: transaction.purchaseDate)
        }
        Analytics.capture(trial ? "trial_started" : "purchase_completed", [
            "product_id": plan.rawValue,
            "revenue": trial ? 0 : NSDecimalNumber(decimal: product.price).doubleValue,
            "currency": product.priceFormatStyle.currencyCode,
        ], person: ["plan": plan.rawValue])
        await transaction.finish()
        await refresh()
    }

    func restore() async {
        try? await AppStore.sync()
        await refresh()
        Analytics.capture("purchase_restored", ["found": access == .granted])
    }

    private static func isTestFlightInEuros() async -> Bool {
        guard case .verified(let app)? = try? await AppTransaction.shared, app.environment == .sandbox else { return false }
        if let country = await Storefront.current?.countryCode, country != "USA" {
            return euroStorefronts.contains(country)
        }
        return Locale.current.currency?.identifier == "EUR"
    }

    private func setAccess(_ value: Access) {
        if access != value, value != .unknown {
            Analytics.capture("access_changed", ["access": value == .granted ? "granted" : "none"], person: ["acces": value == .granted])
        }
        access = value
        if demo { return }
        UserDefaults.standard.set(value == .granted, forKey: Store.grantedKey)
        let suspended = value == .none
        guard SharedStorage.suspended != suspended else { return }
        SharedStorage.suspended = suspended
        Engine.sync(SharedStorage.load().active)
    }

    private func scheduleTrialReminder(from start: Date) {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Ton essai finit dans \(Plan.trialDays - Plan.trialReminderDay) jours")
        content.body = String(localized: "Rien à faire pour continuer. Pour arrêter, annule dans les Réglages.")
        let fire = start.addingTimeInterval(TimeInterval(Plan.trialReminderDay * 86_400))
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, fire.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "trial.end", content: content, trigger: trigger))
    }
}
