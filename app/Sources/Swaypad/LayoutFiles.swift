import AppKit
import SwaypadCore
import UniformTypeIdentifiers

/// A layout as a file someone can be given. It is the profile document under its own extension, so
/// that opening one brings up the review.
enum LayoutFile {
    static let type = UTType("app.swaypad.layout") ?? UTType(filenameExtension: "swaypad", conformingTo: .json) ?? .json

    static func accepts(_ url: URL) -> Bool { url.isFileURL && ["swaypad", "json"].contains(url.pathExtension.lowercased()) }

    /// Reads no more than a layout file could be, whatever the file turns out to be.
    static func read(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard (try url.resourceValues(forKeys: [.isRegularFileKey])).isRegularFile == true else { throw ProfileError("That isn’t a file Swaypad can read.") }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        let limit = ProfileStore.maxFileSize + 1
        var data = Data()
        while data.count < limit, let chunk = try handle.read(upToCount: limit - data.count), !chunk.isEmpty { data.append(chunk) }
        return data
    }

    static func fileName(for name: String) -> String {
        var clean = String(name.map { "/:\\".contains($0) || $0.isNewline ? "-" : $0 }.prefix(80))
        while clean.hasPrefix(".") { clean.removeFirst() }
        return "\(clean.isEmpty ? "Layout" : clean).swaypad"
    }

    /// Asks where, then writes. Returns why it could not, or nil.
    @MainActor static func share(_ name: String, _ data: () throws -> Data) -> String? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = fileName(for: name)
        panel.allowedContentTypes = [type]
        panel.message = "Anyone you give this file to can read the commands, links and snippets in it."
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do { try data().write(to: url, options: .atomic) } catch { return error.localizedDescription }
        return nil
    }
}

extension Navigation {
    /// Puts a file up for review. Nothing in it is saved here.
    func openLayout(_ url: URL, in engine: any SwaypadEngine) {
        pane = .controls
        do { review = try engine.openLayout(LayoutFile.read(url), file: url.lastPathComponent) }
        catch { problem = error.localizedDescription }
    }
}
