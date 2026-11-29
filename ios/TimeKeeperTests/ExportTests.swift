import XCTest
@testable import TimeKeeper

final class ExportTests: XCTestCase {
    func testImportOnlyAddsSites() {
        var mine = Rules()
        mine.blockedDomains = ["youtube.com"]
        var other = Rules()
        other.blockedDomains = ["tiktok.com"]
        let merged = RulesExport(other).merged(into: mine)
        XCTAssertEqual(merged.blockedDomains, ["youtube.com", "tiktok.com"])
    }

    func testImportNeverTurnsTheLockOff() {
        var mine = Rules()
        mine.denyAppRemoval = true
        let merged = RulesExport(Rules()).merged(into: mine)
        XCTAssertTrue(merged.denyAppRemoval)
    }

    func testImportedLooseningStillWaits24Hours() {
        var active = Rules()
        active.blockedDomains = ["youtube.com"]
        active.dayStart = DayStart(hour: 4, minute: 0)
        var file = Rules()
        file.dayStart = DayStart(hour: 9, minute: 0)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let state = Engine.plan(TimeKeeperState(active: active), draft: RulesExport(file).merged(into: active), now: now)
        XCTAssertNotNil(state.pending)
        XCTAssertEqual(state.active.dayStart, active.dayStart)
    }

    func testExportRoundTrips() throws {
        var rules = Rules()
        rules.blockedDomains = ["x.com"]
        rules.denyAppRemoval = true
        let export = RulesExport(rules)
        let back = try JSONDecoder().decode(RulesExport.self, from: JSONEncoder().encode(export))
        XCTAssertEqual(back, export)
    }
}
