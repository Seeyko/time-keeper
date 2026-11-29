import XCTest
import DeviceActivity
@testable import TimeKeeper

final class WatchTests: XCTestCase {
    private let fourAM = DayStart(hour: 4, minute: 0)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute, second: second))!
    }

    func testNoScheduleEverCrossesMidnight() {
        for hour in 0..<24 {
            for minute in [0, 30] {
                let start = DayStart(hour: hour, minute: minute).clamped
                let end = start.intervalEnd
                XCTAssertEqual(end, DateComponents(hour: 23, minute: 59, second: 59))
                let length = 86_399 - start.secondsFromMidnight
                XCTAssertGreaterThanOrEqual(length, Policy.minimumInterval, start.label)
            }
        }
    }

    func testNightCoversMidnightToDayStart() {
        let window = NightWindow.current(dayStart: fourAM, now: at(28, 21), calendar: calendar)
        XCTAssertEqual(window?.day, "2026-11-28")
        XCTAssertEqual(window?.start, at(29, 0))
        XCTAssertEqual(window?.end, at(29, 3, 59, 59))
    }

    func testNightStartedLateStartsNowAndKeepsTheSameDay() {
        let window = NightWindow.current(dayStart: fourAM, now: at(29, 0, 40), calendar: calendar)
        XCTAssertEqual(window?.day, "2026-11-28")
        XCTAssertEqual(window?.midnight, at(29, 0))
        XCTAssertEqual(window?.start, at(29, 0, 40))
        XCTAssertEqual(window?.end, at(29, 3, 59, 59))
    }

    func testNightIsNeverShorterThanAppleMinimum() {
        let window = NightWindow.current(dayStart: fourAM, now: at(29, 3, 55), calendar: calendar)!
        XCTAssertGreaterThanOrEqual(window.end.timeIntervalSince(window.start) + 1, Policy.minimumInterval)
        let early = NightWindow.current(dayStart: DayStart(hour: 0, minute: 5), now: at(28, 12), calendar: calendar)!
        XCTAssertGreaterThanOrEqual(early.end.timeIntervalSince(early.start) + 1, Policy.minimumInterval)
    }

    func testNoNightWhenDayStartsAtMidnight() {
        XCTAssertNil(NightWindow.current(dayStart: DayStart(), now: at(28, 23), calendar: calendar))
    }

    func testNightLeavesOnlyWhatIsLeftOfTheDay() {
        XCTAssertEqual(Night.remaining(limit: 30, used: 0), 30)
        XCTAssertEqual(Night.remaining(limit: 30, used: 25), 5)
        XCTAssertEqual(Night.remaining(limit: 30, used: 30), 1)
        XCTAssertEqual(Night.remaining(limit: 30, used: 90), 1)
    }

    func testThresholdHasBackups() {
        let plan = LimitGroup.thresholdPlan(remaining: 30)
        XCTAssertEqual(plan["threshold"], 30)
        XCTAssertEqual(plan.count, 1 + Policy.thresholdBackups.count)
        for (name, minutes) in plan {
            XCTAssertEqual(LimitSignal(DeviceActivityEvent.Name(rawValue: name)), .limit)
            XCTAssertGreaterThanOrEqual(minutes, 30)
        }
    }

    func testCheckpointsStayUnderTheLimitAndAreFew() {
        for limit in Policy.minutesRange {
            let plan = LimitGroup.checkpointPlan(minutes: limit)
            XCTAssertLessThanOrEqual(plan.count, Policy.checkpointCount, "\(limit)")
            for (name, minutes) in plan {
                XCTAssertLessThan(minutes, limit)
                XCTAssertEqual(LimitSignal(DeviceActivityEvent.Name(rawValue: name)), .used(minutes))
            }
        }
        XCTAssertEqual(Set(LimitGroup.checkpointPlan(minutes: 30).values), [5, 10, 15, 20, 25])
    }

    func testEventNamesNeverCollide() {
        let names = Set(LimitGroup.thresholdPlan(remaining: 60).keys)
            .union(LimitGroup.checkpointPlan(minutes: 60).keys)
            .union(Reminder.plan(limit: 60, settings: ReminderSettings()).keys)
        XCTAssertEqual(names.count, LimitGroup.thresholdPlan(remaining: 60).count + LimitGroup.checkpointPlan(minutes: 60).count + 2)
        XCTAssertEqual(LimitSignal(DeviceActivityEvent.Name(rawValue: "half")), .reminder(.half))
        XCTAssertNil(LimitSignal(DeviceActivityEvent.Name(rawValue: "pass")))
    }

    func testActivityNamesAreDistinct() {
        let id = UUID()
        let group = LimitGroup(id: id, name: "Vidéo")
        XCTAssertEqual(LimitGroup.id(from: group.activityName), id)
        XCTAssertNil(Night.groupID(from: group.activityName))
        XCTAssertEqual(Night.groupID(from: Night.activityName(id)), id)
        XCTAssertNil(LimitGroup.id(from: Night.activityName(id)))
        XCTAssertNil(ActivePass.groupID(from: Night.activityName(id)))
    }

    func testRearmAvoidsTheEdgesOfTheDay() {
        XCTAssertFalse(Engine.isSafeToRearm(dayStart: fourAM, now: at(28, 4, 2), calendar: calendar))
        XCTAssertTrue(Engine.isSafeToRearm(dayStart: fourAM, now: at(28, 12), calendar: calendar))
        XCTAssertFalse(Engine.isSafeToRearm(dayStart: fourAM, now: at(28, 23, 58), calendar: calendar))
        XCTAssertFalse(Engine.isSafeToRearm(dayStart: fourAM, now: at(29, 1), calendar: calendar))
    }

    func testMovingTheClockForwardDoesNotLiftTheBlock() {
        let hold = ShieldHold.make(now: at(28, 22), dayStart: fourAM, boot: "A", uptime: 1_000, calendar: calendar)
        XCTAssertEqual(hold.until, 1_000 + 6 * 3600)
        XCTAssertTrue(hold.holds(boot: "A", uptime: 1_000 + 60))
        XCTAssertTrue(hold.holds(boot: "A", uptime: 1_000 + 5 * 3600))
        XCTAssertFalse(hold.holds(boot: "A", uptime: 1_000 + 6 * 3600))
        XCTAssertFalse(hold.holds(boot: "B", uptime: 1_000 + 60))
        XCTAssertFalse(hold.holds(boot: nil, uptime: 1_000 + 60))
    }

    @MainActor
    func testAccessOnlyEndsOnProof() {
        XCTAssertEqual(AccessDecision.decide(entitled: true, previouslyGranted: false, sandbox: false, lapsed: false), .granted)
        XCTAssertEqual(AccessDecision.decide(entitled: false, previouslyGranted: false, sandbox: false, lapsed: false), .none)
        XCTAssertEqual(AccessDecision.decide(entitled: false, previouslyGranted: true, sandbox: false, lapsed: false), .granted)
        XCTAssertEqual(AccessDecision.decide(entitled: false, previouslyGranted: true, sandbox: true, lapsed: true), .granted)
        XCTAssertEqual(AccessDecision.decide(entitled: false, previouslyGranted: true, sandbox: false, lapsed: true), .none)
    }
}
