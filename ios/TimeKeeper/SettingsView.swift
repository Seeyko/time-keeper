import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var delayedUntil: Date?
    @State private var feedback = false
    @State private var analytics = Analytics.enabled
    @State private var replay = false
    @State private var importing = false
    @State private var importFailed = false
    @Environment(\.openURL) private var openURL

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    }

    var body: some View {
        List {
            Group {
                Section {
                    HeaderCard(title: String(localized: "Réglages"), detail: String(localized: "Version \(version)")) {
                        Image("owl-garde")
                            .resizable()
                            .scaledToFit()
                            .padding(8)
                            .frame(width: 72, height: 72)
                            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .accessibilityHidden(true)
                    }
                }

                Section {
                    DatePicker(selection: dayStartBinding, displayedComponents: .hourAndMinute) {
                        TileLabel(String(localized: "Remise à zéro à"), glyph: .reset, tint: .blue)
                    }
                    Toggle(isOn: Binding(
                        get: { model.draft.denyAppRemoval },
                        set: { on in handle(model.setDenyAppRemoval(on)) }
                    )) {
                        TileLabel(String(localized: "Verrouiller la suppression d'apps"), glyph: .lock, tint: .gray)
                    }
                    .tint(Theme.on)
                }

                Section {
                    Toggle(isOn: Binding(
                        get: { model.reminders.atHalf },
                        set: { on in var r = model.reminders; r.atHalf = on; model.setReminders(r) }
                    )) {
                        TileLabel(String(localized: "Me prévenir à la moitié"), glyph: .bell, tint: .orange)
                    }
                    .tint(Theme.on)
                    Picker(selection: Binding(
                        get: { model.reminders.minutesBefore },
                        set: { m in var r = model.reminders; r.minutesBefore = m; model.setReminders(r) }
                    )) {
                        ForEach(ReminderSettings.beforeChoices, id: \.self) { minutes in
                            Text(minutes == 0 ? String(localized: "Jamais") : "\(minutes) min").tag(minutes)
                        }
                    } label: {
                        TileLabel(String(localized: "Me prévenir avant la fin"), glyph: .clockAlert, tint: .orange)
                    }
                    if model.notificationsDenied && (model.reminders.atHalf || model.reminders.minutesBefore > 0) {
                        Button("Autoriser les notifications") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .frame(minHeight: 44)
                    }
                }

                Section {
                    Toggle(isOn: $analytics) {
                        TileLabel(String(localized: "Statistiques anonymes"), glyph: .chart, tint: .purple)
                    }
                    .tint(Theme.on)
                    .onChange(of: analytics) { _, on in Analytics.enabled = on }
                    Button {
                        feedback = true
                    } label: {
                        HStack {
                            TileLabel(String(localized: "Ton avis"), glyph: .email, tint: .teal)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(.primary)
                }

                Section {
                    Button {
                        replay = true
                    } label: {
                        TileLabel(String(localized: "Revoir l'accueil"), glyph: .replay, tint: .blue)
                    }
                    ShareLink(item: RulesExport(model.draft), preview: SharePreview("Time Keeper")) {
                        TileLabel(String(localized: "Exporter"), glyph: .export, tint: .gray)
                    }
                    Button {
                        importing = true
                    } label: {
                        TileLabel(String(localized: "Importer"), glyph: .importing, tint: .gray)
                    }
                    ShareLink(item: AppLinks.store) {
                        TileLabel(String(localized: "Inviter un proche"), glyph: .invite, tint: .pink)
                    }
                }
            }
            .listRowBackground(Theme.surface)
        }
        .nightList()
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: model.reminders)
        .sensoryFeedback(.selection, trigger: analytics)
        .sensoryFeedback(.selection, trigger: feedback)
        .sensoryFeedback(.selection, trigger: replay)
        .sensoryFeedback(.error, trigger: importFailed) { _, now in now }
        .fullScreenCover(isPresented: $replay) {
            OnboardingFlow(replay: true)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result, let export = RulesExport.read(url) else {
                importFailed = true
                return
            }
            importFailed = false
            handle(model.save(export.merged(into: model.draft)))
        }
        .alert("Fichier illisible", isPresented: $importFailed) {
            Button("OK", role: .cancel) {}
        }
        .sheet(isPresented: $feedback) {
            NavigationStack { FeedbackView() }
                .tint(Theme.link)
        }
        .delayedAlert($delayedUntil)
    }

    private var dayStartBinding: Binding<Date> {
        Binding(
            get: {
                let d = model.draft.dayStart
                return Calendar.current.date(bySettingHour: d.hour, minute: d.minute, second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                let wanted = DayStart(hour: c.hour ?? 0, minute: c.minute ?? 0)
                if wanted != model.draft.dayStart { handle(model.setDayStart(wanted)) }
            }
        )
    }

    private func handle(_ outcome: SaveOutcome) {
        if case .delayed(let date) = outcome { delayedUntil = date }
    }
}
