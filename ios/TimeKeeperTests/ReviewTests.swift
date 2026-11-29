import XCTest
@testable import TimeKeeper

final class ReviewTests: XCTestCase {
    func testAsksAfterThreeDaysWhereALimitHeld() {
        var ask = ReviewAsk(heldDays: [], askedVersion: nil)
        ask.record(day: "2026-11-01", blocked: true)
        ask.record(day: "2026-11-02", blocked: true)
        XCTAssertFalse(ask.shouldAsk(version: "1.0", blockedNow: false))
        ask.record(day: "2026-11-03", blocked: true)
        XCTAssertTrue(ask.shouldAsk(version: "1.0", blockedNow: false))
    }

    func testDaysWithoutABlockDoNotCount() {
        var ask = ReviewAsk(heldDays: [], askedVersion: nil)
        for day in ["a", "b", "c", "d"] { ask.record(day: day, blocked: false) }
        XCTAssertFalse(ask.shouldAsk(version: "1.0", blockedNow: false))
    }

    func testNeverWhileSomethingIsBlocked() {
        let ask = ReviewAsk(heldDays: ["a", "b", "c"], askedVersion: nil)
        XCTAssertFalse(ask.shouldAsk(version: "1.0", blockedNow: true))
    }

    func testOncePerVersion() {
        let ask = ReviewAsk(heldDays: ["a", "b", "c"], askedVersion: "1.0")
        XCTAssertFalse(ask.shouldAsk(version: "1.0", blockedNow: false))
        XCTAssertTrue(ask.shouldAsk(version: "1.1", blockedNow: false))
    }
}
