import SwiftUI

struct PassSheet: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var pass: PassModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var chosen: UUID?
    @State private var airlockEnd: Date?
    @State private var frozenAt: Date?
    @State private var anchor = Date()
    @State private var opening = false
    @State private var failed = false
    @State private var opened = 0
    @State private var cancelled = 0

    private var motion: Animation { reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.4) }

    private var blocked: [LimitGroup] {
        model.active.groups.filter { model.isBlockedToday($0.id) && !pass.isOpen($0.id) }
    }

    private var target: LimitGroup? {
        blocked.first(where: { $0.id == chosen }) ?? blocked.first
    }

    var body: some View {
        TimelineView(.periodic(from: (airlockEnd ?? anchor).addingTimeInterval(-Policy.passAirlock), by: 1)) { context in
            tick(frozenAt ?? context.date.addingTimeInterval(pass.shift))
        }
        .tint(Theme.accent)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if airlockEnd == nil {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(airlockEnd != nil)
        .sensoryFeedback(.selection, trigger: chosen)
        .sensoryFeedback(.selection, trigger: pass.reminder)
        .sensoryFeedback(.selection, trigger: cancelled)
        .sensoryFeedback(.impact(weight: .medium), trigger: airlockEnd) { _, end in end != nil }
        .sensoryFeedback(.success, trigger: opened)
        .sensoryFeedback(.error, trigger: failed) { _, now in now }
        .onAppear {
            stageCapture()
            let verdict = pass.availability(blocked: !blocked.isEmpty, dayStart: model.active.dayStart)
            Analytics.capture("pass_sheet_viewed", ["availability": verdict.label, "blocked_limits": blocked.count, "stock": pass.stock])
        }
    }

    private func secondsLeft(_ now: Date) -> Int? {
        guard let airlockEnd else { return nil }
        let remaining = Int(airlockEnd.timeIntervalSince(now).rounded())
        return min(Int(Policy.passAirlock), max(0, remaining))
    }

    private func tick(_ now: Date) -> some View {
        let verdict = pass.availability(blocked: !blocked.isEmpty, dayStart: model.active.dayStart, now: now)
        let left = secondsLeft(now)
        return content(verdict: verdict, left: left, now: now)
            .onChange(of: left) { (_: Int?, seconds: Int?) in
                if seconds == 0 { finish() }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: left) { (_: Int?, seconds: Int?) -> Bool in
                seconds.map { [20, 10].contains($0) } ?? false
            }
    }

    private func content(verdict: PassAvailability, left: Int?, now: Date) -> some View {
        let until = openUntil(verdict)
        let choosing = left == nil && until == nil
        let listing = choosing && verdict == .available
        let tokenFace = face(verdict: verdict, now: now)
        let heading: String = title(verdict: verdict, left: left, until: until)
        let spoken: String = left.map { String(localized: "Ouverture dans \($0) secondes") } ?? heading
        let headingFont: Font = left == nil ? .title.bold() : .system(size: 72, weight: .bold, design: .rounded)
        let headingColor: Color = failed && listing ? Theme.blocked : Theme.ink
        return VStack(spacing: 0) {
            if !listing {
                Spacer(minLength: 0)
            }
            VStack(spacing: 8) {
                PassToken(face: tokenFace, stock: pass.stock, size: choosing ? 176 : 220, ticking: frozenAt == nil)
                    .padding(.bottom, 12)
                Text(heading)
                    .font(headingFont)
                    .monospacedDigit()
                    .foregroundStyle(headingColor)
                    .multilineTextAlignment(.center)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy, value: left)
                    .accessibilityLabel(spoken)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            if listing {
                List {
                    Group {
                        Section {
                            ForEach(blocked) { group in
                                row(group)
                            }
                            Picker("Me prévenir", selection: Binding(
                                get: { pass.reminder },
                                set: { pass.setReminder($0) }
                            )) {
                                ForEach(PassReminder.allCases, id: \.self) { choice in
                                    Text(choice.label).tag(choice)
                                }
                            }
                        }
                    }
                    .listRowBackground(Theme.surface)
                }
                .nightList()
                .contentMargins(.top, 16, for: .scrollContent)
                .scrollBounceBehavior(.basedOnSize)
                .scrollContentBackground(.hidden)
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.ground)
        .safeAreaInset(edge: .bottom) {
            action(verdict: verdict, airlock: left != nil, open: until != nil)
                .padding(.horizontal, 24)
                .padding(.top, 8)
                .padding(.bottom, 16)
        }
    }

    @ViewBuilder
    private func action(verdict: PassAvailability, airlock: Bool, open: Bool) -> some View {
        if airlock {
            Button(action: cancel) {
                Text("Annuler")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
        } else if open {
            Button {
                dismiss()
            } label: {
                Text("OK").frame(maxWidth: .infinity)
            }
            .primaryButton()
        } else if verdict == .available {
            Button(action: start) {
                Text("Ouvrir 5 min").frame(maxWidth: .infinity)
            }
            .primaryButton()
            .disabled(target == nil)
        }
    }

    private func row(_ group: LimitGroup) -> some View {
        let selected = target?.id == group.id
        return Button {
            chosen = group.id
        } label: {
            HStack {
                Label {
                    Text(group.name.isEmpty ? String(localized: "Sans nom") : group.name)
                } icon: {
                    Tile(glyph: .lock, tint: .red)
                }
                Spacer()
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
                    .opacity(selected ? 1 : 0)
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.primary)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func openUntil(_ verdict: PassAvailability) -> Date? {
        if case .open(let until) = verdict { return until }
        return nil
    }

    private func face(verdict: PassAvailability, now: Date) -> PassToken.Face {
        if let airlockEnd {
            return .airlock(min(1, max(0, 1 - airlockEnd.timeIntervalSince(now) / Policy.passAirlock)))
        }
        switch verdict {
        case .open(let until): return .open(min(1, max(0, until.timeIntervalSince(now) / Policy.passDuration)))
        case .empty: return .spent
        default: return .rest
        }
    }

    private func title(verdict: PassAvailability, left: Int?, until: Date?) -> String {
        if let left { return "\(left)" }
        if let until { return String(localized: "Ouvert jusqu’à \(until.passTime)") }
        switch verdict {
        case .night: return String(localized: "Pas entre 22 h et 6 h.")
        case .usedToday: return String(localized: "Déjà utilisée aujourd’hui.")
        case .nothingBlocked, .suspended: return String(localized: "Rien n’est bloqué.")
        case .empty(let next): return String(localized: "Prochaine le \(next.passDay)")
        case .clockMoved: return String(localized: "Remets l’heure automatique.")
        case .available, .open: return failed ? String(localized: "Pas ouvert. Réessaie.") : String(localized: "Ouvrir une parenthèse")
        }
    }

    private func start() {
        guard target != nil else { return }
        failed = false
        Analytics.capture("pass_airlock_started", ["stock": pass.stock])
        withAnimation(motion) { airlockEnd = pass.now.addingTimeInterval(Policy.passAirlock) }
    }

    private func cancel() {
        guard !opening else { return }
        cancelled += 1
        Analytics.capture("pass_airlock_cancelled", ["seconds_left": secondsLeft(pass.now) ?? 0])
        frozenAt = nil
        withAnimation(motion) { airlockEnd = nil }
    }

    private func finish() {
        guard !opening, let end = airlockEnd else { return }
        guard let id = target?.id, pass.now.timeIntervalSince(end) < Policy.passDuration else {
            airlockEnd = nil
            return
        }
        opening = true
        withAnimation(motion) { commit(id) }
    }

    private func commit(_ id: UUID) {
        if let group = model.active.groups.first(where: { $0.id == id }) {
            do {
                try pass.open(group, blocked: true, dayStart: model.active.dayStart)
                opened += 1
            } catch PassError.refused(_) {
                failed = false
            } catch {
                failed = true
            }
        }
        airlockEnd = nil
        opening = false
    }

    private func stageCapture() {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-pass-open"), let active = pass.active {
            frozenAt = active.opened.addingTimeInterval(100)
            return
        }
        if arguments.contains("-pass-film"), airlockEnd == nil {
            chosen = blocked.first?.id
            Task {
                try? await Task.sleep(for: .seconds(2))
                withAnimation(motion) { airlockEnd = pass.now.addingTimeInterval(6) }
            }
            return
        }
        guard arguments.contains("-pass-sas"), airlockEnd == nil else { return }
        let start = pass.now
        chosen = blocked.first?.id
        frozenAt = start
        airlockEnd = start.addingTimeInterval(18)
    }
}

extension PassReminder {
    var label: String {
        switch self {
        case .minuteBefore: String(localized: "1 min avant")
        case .atEnd: String(localized: "À la fin")
        case .never: String(localized: "Jamais")
        }
    }
}

extension Date {
    var passTime: String { formatted(.dateTime.hour().minute()) }
    var passDay: String { formatted(.dateTime.day().month(.abbreviated)) }
}
