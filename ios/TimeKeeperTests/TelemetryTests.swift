import XCTest
import DeviceActivity
@testable import TimeKeeper

final class TelemetryTests: XCTestCase {
    private func name(_ raw: String) -> DeviceActivityEvent.Name { DeviceActivityEvent.Name(rawValue: raw) }

    func testBackupThresholdsMeasureTheOverrun() {
        XCTAssertEqual(LimitGroup.limitExtra(name("threshold")), 0)
        for extra in Policy.thresholdBackups {
            XCTAssertEqual(LimitGroup.limitExtra(name("threshold.\(extra)")), extra)
        }
        XCTAssertTrue(Policy.thresholdBackups.contains(60))
        XCTAssertEqual(LimitGroup.limitExtra(name("used.15")), 0)
    }

    func testMeasuredMinutesComeFromEachSignal() {
        let group = LimitGroup(name: "Vidéos", minutes: 30)
        let settings = ReminderSettings(atHalf: true, minutesBefore: 5)
        XCTAssertEqual(Daily.minutes(for: .used(15), event: name("used.15"), group: group, settings: settings), 15)
        XCTAssertEqual(Daily.minutes(for: .limit, event: name("threshold"), group: group, settings: settings), 30)
        XCTAssertEqual(Daily.minutes(for: .limit, event: name("threshold.60"), group: group, settings: settings), 90)
        XCTAssertEqual(Daily.minutes(for: .reminder(.half), event: name("half"), group: group, settings: settings), 15)
        XCTAssertEqual(Daily.minutes(for: .reminder(.before), event: name("before"), group: group, settings: settings), 25)
    }

    func testOverrunIsFlaggedInTheDailySummary() {
        var tally = DayTally(day: "2026-11-29", limit: 30)
        tally.used = 90
        tally.reachedAt = Date()
        tally.overrun = 60
        let props = tally.summary(for: LimitGroup(name: "Vidéos", minutes: 30), dayStart: DayStart(hour: 4, minute: 0), suspended: false)
        XCTAssertEqual(props["suspect"] as? Bool, true)
        XCTAssertEqual(props["used_minutes_min"] as? Int, 90)
        XCTAssertEqual(props["limit_type"] as? String, "video")
        XCTAssertNil(props["name"])

        let quiet = DayTally(day: "2026-11-29", limit: 30).summary(for: nil, dayStart: DayStart(), suspended: false)
        XCTAssertEqual(quiet["suspect"] as? Bool, false)
        XCTAssertEqual(quiet["reached"] as? Bool, false)
    }

    func testLimitNamesNeverLeave() {
        XCTAssertEqual(LimitKind.of(LimitGroup(name: "Réseaux sociaux")), "social")
        XCTAssertEqual(LimitKind.of(LimitGroup(name: "Jeux")), "games")
        XCTAssertEqual(LimitKind.of(LimitGroup(name: "YouTube le soir")), "perso")
        let props = RulesStats.describe(LimitGroup(name: "YouTube le soir"))
        XCTAssertFalse(props.values.contains { ($0 as? String)?.contains("YouTube") ?? false })
        var rules = Rules()
        rules.blockedDomains = ["youtube.com"]
        let person = RulesStats.person(rules)
        XCTAssertEqual(person["nb_sites_bloques"] as? Int, 1)
        XCTAssertFalse(person.values.contains { "\($0)".contains("youtube") })
    }

    func testRuleChangesAreNamed() {
        let id = UUID()
        var old = Rules()
        old.groups = [LimitGroup(id: id, name: "Jeux", minutes: 30)]
        var new = old
        new.groups[0].minutes = 60
        new.blockedDomains = ["tiktok.com"]
        new.denyAppRemoval = true
        new.dayStart = DayStart(hour: 4, minute: 0)
        let events = RulesStats.changes(from: old, to: new).map { $0.event }
        XCTAssertEqual(events, ["site_blocked", "lock_changed", "day_start_changed"])
        XCTAssertTrue(RulesStats.changes(from: new, to: Rules()).map { $0.event }.contains("site_unblocked"))
        XCTAssertTrue(RulesStats.changes(from: old, to: old).isEmpty)
    }
}
