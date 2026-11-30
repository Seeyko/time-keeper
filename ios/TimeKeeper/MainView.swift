import SwiftUI
import FamilyControls

struct MainView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pass: PassModel
    @State private var newGroup: LimitGroup?
    @State private var passSheet = ["-pass", "-pass-sas", "-pass-open", "-pass-vide", "-pass-film"].contains(where: ProcessInfo.processInfo.arguments.contains)
    @State private var settings = ProcessInfo.processInfo.arguments.contains("-settings")
    @State private var sites = ProcessInfo.processInfo.arguments.contains("-sites")
    @Environment(\.dynamicTypeSize) private var typeSize
    @ObservedObject private var router = AppRouter.shared
    @State private var delayedUntil: Date?

    private var pendingIcon: some View {
        Image(systemName: "clock")
            .font(.title3)
            .foregroundStyle(Theme.pending)
            .accessibilityHidden(true)
    }

    private func pendingText(_ date: Date) -> some View {
        Text("Changement prévu le \(date.formatted(date: .abbreviated, time: .shortened))")
            .font(.headline)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var cancelPendingButton: some View {
        Button("Annuler") { model.cancelPending() }
            .buttonStyle(.borderless)
            .font(.callout.weight(.semibold))
            .foregroundStyle(Theme.pending)
            .frame(minHeight: 44)
            .accessibilityLabel("Annuler ce changement")
    }

    private var passVerdict: PassAvailability {
        pass.availability(
            blocked: model.active.groups.contains { model.isBlockedToday($0.id) },
            dayStart: model.active.dayStart
        )
    }

    private func passValue(_ verdict: PassAvailability) -> String {
        switch verdict {
        case .open(let until): String(localized: "Ouvert jusqu'à \(until.passTime)")
        case .empty(let next): String(localized: "Prochaine le \(next.passDay)")
        default: String(localized: "\(pass.stock) sur \(Policy.passMaxStock)")
        }
    }

    private func isEmpty(_ verdict: PassAvailability) -> Bool {
        if case .empty = verdict { return true }
        return false
    }

    var body: some View {
        let verdict = passVerdict
        NavigationStack {
            List {
                Group {
                    if let date = model.state.pendingEffective, model.state.pending != nil {
                        Section {
                            Group {
                                if typeSize.isAccessibilitySize {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                                            pendingIcon
                                            pendingText(date)
                                        }
                                        cancelPendingButton
                                    }
                                } else {
                                    HStack(spacing: 12) {
                                        pendingIcon
                                        pendingText(date)
                                        Spacer(minLength: 8)
                                        cancelPendingButton
                                    }
                                }
                            }
                            .padding(.vertical, 6)
                            .listRowBackground(Theme.pendingGround)
                        }
                    }

                    Section {
                        ForEach(model.draft.groups) { group in
                            NavigationLink {
                                GroupEditorView(group: group, isNew: false)
                            } label: {
                                GroupRow(group: group,
                                         blockedUntil: model.isBlockedToday(group.id) && !pass.isOpen(group.id) ? model.active.dayStart.shown : nil,
                                         openUntil: pass.isOpen(group.id) ? pass.active?.until : nil,
                                         pending: model.hasPendingChange(group.id))
                            }
                            .contextMenu {
                                Button("Supprimer", systemImage: "trash", role: .destructive) {
                                    if case .delayed(let date) = model.deleteGroup(group.id) { delayedUntil = date }
                                }
                            }
                        }
                        if max(model.active.groups.count, model.draft.groups.count) < Policy.maxGroups {
                            Button {
                                newGroup = LimitGroup(name: "")
                            } label: {
                                Label {
                                    Text("Ajouter une limite")
                                } icon: {
                                    Tile(glyph: .plus, tint: .blue)
                                }
                            }
                            .sensoryFeedback(.selection, trigger: newGroup?.id)
                        }
                    } header: {
                        Text("Limites")
                    }

                    if verdict != .suspended {
                        Section {
                            Button {
                                passSheet = true
                            } label: {
                                HStack {
                                    TileLabel(String(localized: "Parenthèse"), glyph: .parenthesis, tint: isEmpty(verdict) ? .gray : .brown)
                                    Spacer()
                                    Text(passValue(verdict))
                                        .monospacedDigit()
                                        .foregroundStyle(.secondary)
                                    Image(systemName: "chevron.right")
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                        .accessibilityHidden(true)
                                }
                            }
                            .foregroundStyle(.primary)
                            .sensoryFeedback(.selection, trigger: passSheet) { _, shown in shown }
                        }
                    }

                    Section {
                        NavigationLink {
                            DomainsView()
                        } label: {
                            LabeledContent {
                                Text("\(model.draft.blockedDomains.count)")
                            } label: {
                                TileLabel(String(localized: "Sites bloqués"), glyph: .globe, tint: .indigo)
                            }
                        }
                    }

                    Section {
                        NavigationLink {
                            SettingsView()
                        } label: {
                            TileLabel(String(localized: "Réglages"), glyph: .gear, tint: .gray)
                        }
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .nightList()
            .sheet(item: $newGroup) { group in
                NavigationStack {
                    GroupEditorView(group: group, isNew: true)
                }
                .tint(Theme.link)
            }
            .sheet(isPresented: $passSheet) {
                NavigationStack { PassSheet() }
                    .tint(Theme.link)
            }
            .navigationDestination(isPresented: $settings) { SettingsView() }
            .navigationDestination(isPresented: $sites) { DomainsView() }
        }
        .tint(Theme.link)
        .sensoryFeedback(.success, trigger: model.draft)
        .delayedAlert($delayedUntil)
        .onAppear(perform: follow)
        .onChange(of: router.destination) { _, _ in follow() }
    }
}

extension MainView {
    private func follow() {
        switch router.destination {
        case .sites: sites = true
        case .settings: settings = true
        case .newLimit:
            if max(model.active.groups.count, model.draft.groups.count) < Policy.maxGroups { newGroup = LimitGroup(name: "") }
        case nil: return
        }
        router.destination = nil
    }
}

private struct GroupRow: View {
    let group: LimitGroup
    let blockedUntil: String?
    let openUntil: Date?
    let pending: Bool

    var body: some View {
        LabeledContent {
            Text(formatMinutes(group.minutes))
                .monospacedDigit()
                .accessibilityLabel("\(formatMinutes(group.minutes)) par jour")
        } label: {
            Label {
                details
            } icon: {
                Tile(glyph: blockedUntil == nil ? .clock : .lock,
                     tint: blockedUntil == nil ? .blue : .red)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(group.name.isEmpty ? String(localized: "Sans nom") : group.name)
                .foregroundStyle(Theme.ink)
            if let blockedUntil {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill").accessibilityHidden(true)
                    Text("Bloqué jusqu'à \(blockedUntil)")
                }
                .font(.subheadline)
                .foregroundStyle(.red)
            } else if let openUntil {
                Text("Ouvert jusqu'à \(openUntil.passTime)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if pending {
                Text("Changement en attente")
                    .font(.subheadline)
                    .foregroundStyle(Theme.pending)
            } else if !group.isEmpty {
                Text(group.contentLabel)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension LimitGroup {
    var contentLabel: String {
        let parts = [
            counted(selection.applicationTokens.count, String(localized: "app"), String(localized: "apps")),
            counted(selection.categoryTokens.count, String(localized: "catégorie"), String(localized: "catégories")),
            counted(selection.webDomainTokens.count, String(localized: "site"), String(localized: "sites")),
        ].compactMap { $0 }
        return parts.joined(separator: " · ")
    }

    private func counted(_ count: Int, _ one: String, _ many: String) -> String? {
        count == 0 ? nil : "\(count) \(count > 1 ? many : one)"
    }
}

func formatMinutes(_ minutes: Int) -> String {
    let h = minutes / 60, m = minutes % 60
    if h == 0 { return "\(m) min" }
    return m == 0 ? "\(h) h" : "\(h) h \(String(format: "%02d", m))"
}

extension View {
    func delayedAlert(_ date: Binding<Date?>, onDismiss: @escaping () -> Void = {}) -> some View {
        alert("Dans 24 h", isPresented: Binding(
            get: { date.wrappedValue != nil },
            set: { if !$0 { date.wrappedValue = nil; onDismiss() } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Le \(date.wrappedValue?.formatted(date: .abbreviated, time: .shortened) ?? "").")
        }
    }
}

extension DayStart {
    var shown: String {
        if !spansMidnight { return String(localized: "minuit") }
        let date = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }
}
