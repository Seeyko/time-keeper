import ActivityKit
import SwiftUI
import WidgetKit

private let lume = Color(red: 0xA6 / 255, green: 0xF2 / 255, blue: 0xC8 / 255)
private let ground = Color(red: 0x05 / 255, green: 0x07 / 255, blue: 0x0D / 255)

@main
struct TimeKeeperWidgets: WidgetBundle {
    var body: some Widget {
        BlockedWidget()
        ParentheseLive()
    }
}

struct ParentheseLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ParentheseAttributes.self) { context in
            HStack(spacing: 14) {
                Image(systemName: "hourglass")
                    .font(.title2)
                    .foregroundStyle(lume)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.name)
                        .font(.headline)
                    ProgressView(timerInterval: context.state.opened...context.state.until, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                        .tint(lume)
                }
                Text(timerInterval: context.state.opened...context.state.until, countsDown: true)
                    .font(.title2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(lume)
                    .frame(width: 72, alignment: .trailing)
            }
            .padding(16)
            .foregroundStyle(.white)
            .activityBackgroundTint(ground.opacity(0.85))
            .activitySystemActionForegroundColor(lume)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "hourglass").foregroundStyle(lume)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.state.opened...context.state.until, countsDown: true)
                        .monospacedDigit()
                        .foregroundStyle(lume)
                        .frame(width: 56, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.name).font(.headline).lineLimit(1)
                }
            } compactLeading: {
                Image(systemName: "hourglass").foregroundStyle(lume)
            } compactTrailing: {
                Text(timerInterval: context.state.opened...context.state.until, countsDown: true)
                    .monospacedDigit()
                    .foregroundStyle(lume)
                    .frame(width: 40)
            } minimal: {
                Image(systemName: "hourglass").foregroundStyle(lume)
            }
            .keylineTint(lume)
        }
    }
}

struct BlockedEntry: TimelineEntry {
    let date: Date
    let blocked: Int
}

struct BlockedProvider: TimelineProvider {
    func placeholder(in context: Context) -> BlockedEntry { BlockedEntry(date: Date(), blocked: 1) }

    func getSnapshot(in context: Context, completion: @escaping (BlockedEntry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BlockedEntry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .after(Date().addingTimeInterval(15 * 60))))
    }

    private func entry() -> BlockedEntry {
        let groups = SharedStorage.load().active.groups
        return BlockedEntry(date: Date(), blocked: groups.filter { SharedStorage.isShieldedToday($0.id) }.count)
    }
}

struct BlockedWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "bloquees", provider: BlockedProvider()) { entry in
            BlockedView(entry: entry)
                .containerBackground(for: .widget) { ground }
        }
        .configurationDisplayName("Bloquées")
        .supportedFamilies([.accessoryCircular, .accessoryInline, .systemSmall])
    }
}

struct BlockedView: View {
    let entry: BlockedEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(entry.blocked == 0 ? String(localized: "Libre") : String(localized: "\(entry.blocked) bloquée(s)"), systemImage: entry.blocked == 0 ? "lock.open" : "lock.fill")
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: entry.blocked == 0 ? "lock.open" : "lock.fill").font(.caption)
                    Text("\(entry.blocked)").font(.title3.weight(.semibold))
                }
            }
        default:
            VStack(alignment: .leading) {
                Image(systemName: entry.blocked == 0 ? "lock.open" : "lock.fill")
                    .font(.title2)
                    .foregroundStyle(lume)
                Spacer()
                Text("\(entry.blocked)")
                    .font(.system(size: 44, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text(entry.blocked > 1 ? String(localized: "bloquées") : String(localized: "bloquée"))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
