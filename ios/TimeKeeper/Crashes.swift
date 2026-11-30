import Foundation
import MetricKit
import PostHog

@MainActor
enum Crashes {
    private static var started = false

    static func start() {
        guard !started else { return }
        started = true
        let config = PostHogConfig(projectToken: Telemetry.projectKey, host: "https://eu.i.posthog.com")
        config.errorTrackingConfig.autoCapture = true
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.preloadFeatureFlags = false
        config.sendFeatureFlagEvent = false
        config.setDefaultPersonProperties = false
        config.surveys = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        config.rageClickConfig.enabled = false
        config.personProfiles = .never
        config.disableGeoIp = true
        config.flushAt = 1
        config.optOut = !Telemetry.enabled
        if Telemetry.enabled { config.bootstrap = PostHogBootstrapConfig(anonymousId: Telemetry.id) }
        PostHogSDK.shared.setup(config)
        apply(Telemetry.enabled)
        MXMetricManager.shared.add(HangReporter.shared)
    }

    static func apply(_ on: Bool) {
        guard started else { return }
        if on {
            PostHogSDK.shared.optIn()
            PostHogSDK.shared.register(["canal": Telemetry.channel, "version_app": Telemetry.version])
        } else {
            PostHogSDK.shared.reset()
            PostHogSDK.shared.optOut()
        }
    }
}

final class HangReporter: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = HangReporter()

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            for hang in payload.hangDiagnostics ?? [] {
                let seconds = hang.hangDuration.converted(to: .seconds).value
                let props = HangReport.properties(seconds: seconds, tree: hang.callStackTree.jsonRepresentation(), app: HangReport.appBinary)
                Telemetry.record("$exception", props, at: payload.timeStampEnd)
            }
        }
        Telemetry.flush()
    }
}

enum HangReport {
    static let maxFrames = 80

    static var appBinary: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String ?? "TimeKeeper"
    }

    static func frames(_ tree: Data, app: String) -> [[String: Any]] {
        guard let json = try? JSONSerialization.jsonObject(with: tree) as? [String: Any],
              let stacks = json["callStacks"] as? [[String: Any]],
              let stack = stacks.first(where: { $0["threadAttributed"] as? Bool == true }) ?? stacks.first,
              var frame = (stack["callStackRootFrames"] as? [[String: Any]])?.first else { return [] }
        var out: [[String: Any]] = []
        while out.count < maxFrames {
            let binary = frame["binaryName"] as? String ?? "?"
            let offset = (frame["offsetIntoBinaryTextSegment"] as? NSNumber)?.uint64Value ?? 0
            out.append([
                "platform": "custom",
                "lang": "swift",
                "function": "\(binary) + 0x\(String(offset, radix: 16))",
                "module": binary,
                "filename": binary,
                "in_app": binary == app,
                "resolved": true,
            ])
            guard let next = (frame["subFrames"] as? [[String: Any]])?.first else { break }
            frame = next
        }
        return out.reversed()
    }

    static func properties(seconds: Double, tree: Data, app: String) -> [String: Any] {
        let shown = (seconds * 10).rounded() / 10
        return [
            "$exception_level": "warning",
            "$exception_list": [[
                "type": "AppHang",
                "value": "App figée \(shown) s",
                "mechanism": ["handled": false, "synthetic": false],
                "stacktrace": ["type": "raw", "frames": frames(tree, app: app)],
            ]],
            "hang_seconds": shown,
        ]
    }
}
