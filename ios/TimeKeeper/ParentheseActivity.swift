import ActivityKit
import Foundation
import WidgetKit

@MainActor
enum ParentheseActivity {
    static func start(_ pass: ActivePass, name: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        let state = ParentheseAttributes.ContentState(opened: pass.opened, until: pass.until)
        _ = try? Activity.request(
            attributes: ParentheseAttributes(name: name),
            content: ActivityContent(state: state, staleDate: pass.until)
        )
    }

    static func sync(_ pass: ActivePass?, now: Date) {
        guard pass.map({ $0.isOver(at: now) }) ?? true else { return }
        end()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func end() {
        for activity in Activity<ParentheseAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
