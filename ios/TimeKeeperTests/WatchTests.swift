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

    func testNightRunsFromMidnightToDayStartWithoutDates() {
        XCTAssertEqual(Night.intervalEnd(dayStart: fourAM), DateComponents(hour: 3, minute: 59, second: 59))
        XCTAssertEqual(Night.intervalEnd(dayStart: DayStart(hour: 1, minute: 30)), DateComponents(hour: 1, minute: 29, second: 59))
        XCTAssertEqual(Night.minutes(dayStart: fourAM), 240)
    }

    func testNightOnlyWhenLongEnoughForApple() {
        XCTAssertFalse(Night.isMonitored(dayStart: DayStart()))
        XCTAssertFalse(Night.isMonitored(dayStart: DayStart(hour: 0, minute: 10)))
        XCTAssertTrue(Night.isMonitored(dayStart: DayStart(hour: 0, minute: 15)))
        XCTAssertTrue(Night.isMonitored(dayStart: fourAM))
    }

    func testEventsLongerThanThePeriodAreLeftOut() {
        let plan = LimitGroup.thresholdPlan(remaining: 238)
        XCTAssertEqual(Set(LimitGroup.fitting(plan, within: 240).values), [238, 239])
        XCTAssertEqual(LimitGroup.fitting(["threshold": 0], within: 240), [:])
        XCTAssertEqual(fourAM.dayMinutes, 20 * 60)
        XCTAssertEqual(DayStart().dayMinutes, 24 * 60)
    }

    func testAllActivitiesFitInAppleLimit() {
        XCTAssertLessThanOrEqual(Policy.maxGroups * 2 + 1, Policy.maxActivities)
    }

    func testFewEventsPerActivity() {
        for limit in Policy.minutesRange {
            let count = LimitGroup.thresholdPlan(remaining: limit).count
                + LimitGroup.checkpointPlan(minutes: limit).count
                + Reminder.plan(limit: limit, settings: ReminderSettings()).count
            XCTAssertLessThanOrEqual(count, 14, "\(limit)")
        }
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
        XCTAssertEqual(Set(LimitGroup.checkpointPlan(minutes: 120).values), [15, 30, 45, 60, 75, 90, 105])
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
