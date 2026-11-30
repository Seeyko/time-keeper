import XCTest
@testable import TimeKeeper

final class CrashTests: XCTestCase {
    private let tree = """
    {"callStackPerThread":true,"callStacks":[
      {"threadAttributed":false,"callStackRootFrames":[{"binaryName":"libsystem_kernel.dylib","offsetIntoBinaryTextSegment":1,"sampleCount":1}]},
      {"threadAttributed":true,"callStackRootFrames":[
        {"binaryName":"libsystem_kernel.dylib","offsetIntoBinaryTextSegment":4096,"sampleCount":10,"subFrames":[
          {"binaryName":"TimeKeeper","offsetIntoBinaryTextSegment":255,"sampleCount":10,"subFrames":[
            {"binaryName":"UIKitCore","offsetIntoBinaryTextSegment":16,"sampleCount":10}
          ]}
        ]}
      ]}
    ]}
    """.data(using: .utf8)!

    func testHangFramesFollowTheBlockedThreadOldestFirst() {
        let frames = HangReport.frames(tree, app: "TimeKeeper")
        XCTAssertEqual(frames.map { $0["function"] as? String }, ["UIKitCore + 0x10", "TimeKeeper + 0xff", "libsystem_kernel.dylib + 0x1000"])
        XCTAssertEqual(frames.map { $0["in_app"] as? Bool }, [false, true, false])
        XCTAssertTrue(frames.allSatisfy { $0["platform"] as? String == "custom" })
    }

    func testHangBecomesAPostHogException() {
        let props = HangReport.properties(seconds: 3.24, tree: tree, app: "TimeKeeper")
        XCTAssertEqual(props["hang_seconds"] as? Double, 3.2)
        XCTAssertEqual(props["$exception_level"] as? String, "warning")
        let list = props["$exception_list"] as? [[String: Any]]
        XCTAssertEqual(list?.first?["type"] as? String, "AppHang")
        let stack = list?.first?["stacktrace"] as? [String: Any]
        XCTAssertEqual((stack?["frames"] as? [[String: Any]])?.count, 3)
        XCTAssertNotNil(try? JSONSerialization.data(withJSONObject: props))
    }

    func testBrokenTreeGivesNoFrames() {
        XCTAssertTrue(HangReport.frames(Data("{}".utf8), app: "TimeKeeper").isEmpty)
    }
}
