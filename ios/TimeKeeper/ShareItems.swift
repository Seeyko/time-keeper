import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers

extension RulesExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { export in
            let url = FileManager.default.temporaryDirectory.appending(path: "Time Keeper.json")
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(export).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }

    static func read(_ url: URL) -> RulesExport? {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(RulesExport.self, from: data)
    }
}

enum AppLinks {
    static let store = URL(string: "https://apps.apple.com/app/id6837784248")!
}
