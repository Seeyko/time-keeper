import AppIntents

struct BlockSiteIntent: AppIntent {
    static let title: LocalizedStringResource = "Bloquer un site"

    @Parameter(title: "Site")
    var site: String

    static var parameterSummary: some ParameterSummary {
        Summary("Bloquer \(\.$site)")
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let domain = Rules.normalizeDomain(site) else {
            throw $site.needsValueError("Écris-le comme ça : youtube.com")
        }
        var rules = SharedStorage.load().draft
        if !rules.blockedDomains.contains(domain) { rules.blockedDomains.append(domain) }
        Engine.save(draft: rules)
        return .result(dialog: "\(domain) est bloqué.")
    }
}

struct NewLimitIntent: AppIntent {
    static let title: LocalizedStringResource = "Nouvelle limite"
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.destination = .newLimit
        return .result()
    }
}

struct BlockLimitsFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "Bloquer mes limites"

    @Parameter(title: "Bloquer mes limites", default: false)
    var blockAll: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: blockAll ? "Limites bloquées jusqu'au matin" : "Rien de plus")
    }

    func perform() async throws -> some IntentResult {
        if blockAll { FocusBlock.apply() }
        return .result()
    }
}

struct TimeKeeperShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: BlockSiteIntent(),
            phrases: ["Bloque un site avec \(.applicationName)", "Bloquer un site dans \(.applicationName)"],
            shortTitle: "Bloquer un site",
            systemImageName: "globe"
        )
        AppShortcut(
            intent: NewLimitIntent(),
            phrases: ["Nouvelle limite dans \(.applicationName)", "Ajoute une limite avec \(.applicationName)"],
            shortTitle: "Nouvelle limite",
            systemImageName: "clock"
        )
    }
}
