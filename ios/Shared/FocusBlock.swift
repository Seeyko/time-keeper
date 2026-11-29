import Foundation

enum FocusBlock {
    static func apply(now: Date = Date()) {
        guard !SharedStorage.suspended else { return }
        for group in SharedStorage.load().active.groups where !group.isEmpty {
            SharedStorage.markShieldedToday(group.id, now: now)
            if SharedStorage.activePass?.groupID != group.id { Shield.apply(group) }
        }
    }
}
