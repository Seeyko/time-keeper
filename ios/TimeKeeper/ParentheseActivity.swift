import ActivityKit
import Foundation
import WidgetKit

@MainActor
enum ParentheseActivity {
    static func start(_ pass: ActivePass, name: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = ParentheseAttributes.ContentState(opened: pass.opened, until: pass.until)
        let kept = try? Activity.request(
            attributes: ParentheseAttributes(name: name),
            content: ActivityContent(state: state, staleDate: pass.until)
        ).id
        Task { await end(keeping: kept) }
    }

    static func sync(_ pass: ActivePass?, now: Date) {
        guard pass.map({ $0.isOver(at: now) }) ?? true else { return }
        Task { await end(keeping: nil) }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private nonisolated static func end(keeping id: String?) async {
        for activity in Activity<ParentheseAttributes>.activities where activity.id != id {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
