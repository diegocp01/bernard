import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct Entry: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let prompt: String
    let answer: String
}

enum LocalHistory {
    private static var file: URL {
        URL.applicationSupportDirectory.appending(path: "recent.json")
    }
    static func load() -> [Entry] {
        guard let data = try? Data(contentsOf: file) else { return [] }
        return (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
    }
    static func save(_ entries: [Entry]) throws {
        let manager = FileManager.default
        if entries.isEmpty {
            if manager.fileExists(atPath: file.path) { try manager.removeItem(at: file) }
            return
        }
        try manager.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try JSONEncoder().encode(Array(entries.prefix(30))).write(to: file, options: [.atomic, .completeFileProtection])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var location = file
        try location.setResourceValues(values)
    }
}

struct CopyAnswer: View {
    let text: String
    @State private var copied = false
    var body: some View {
        Button {
            UIPasteboard.general.setItems([[UTType.plainText.identifier: text]],
                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(300)])
            copied = true
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
        }.sensoryFeedback(.success, trigger: copied).onChange(of: text) { copied = false }
    }
}

struct AnswerText: View {
    let answer: String
    var body: some View {
        let lines = answer.components(separatedBy: "\n")
        VStack(alignment: .leading, spacing: 4) {
            ForEach(lines.indices, id: \.self) { i in
                let line = lines[i]
                if let url = URL(string: line), ["https", "http"].contains(url.scheme), let host = url.host {
                    Link(destination: url) { Label(host, systemImage: "arrow.up.right").font(.callout) }
                } else { Text(line).textSelection(.enabled) }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
