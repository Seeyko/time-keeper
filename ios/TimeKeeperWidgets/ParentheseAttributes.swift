import ActivityKit
import Foundation

struct ParentheseAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var opened: Date
        var until: Date
    }

    var name: String
}
