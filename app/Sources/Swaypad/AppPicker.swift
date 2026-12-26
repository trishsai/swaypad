import AppKit
import SwiftUI

/// An app on this Mac, as the picker lists it.
struct InstalledApp: Identifiable, Sendable {
    var id: String
    var name: String
    var url: URL

    /// The usual places, one folder deep. Read when the picker opens and forgotten when it closes.
    static func all() -> [InstalledApp] {
        let manager = FileManager.default
        let roots = ["/Applications", "/System/Applications", NSHomeDirectory() + "/Applications"].map { URL(fileURLWithPath: $0) }
        func contents(_ folder: URL) -> [URL] {
            (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        }
        var found: [String: InstalledApp] = [:]
        func add(_ url: URL) {
            guard url.pathExtension == "app", let id = Bundle(url: url)?.bundleIdentifier, found[id] == nil else { return }
            found[id] = InstalledApp(id: id, name: manager.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""), url: url)
        }
        for root in roots {
            for item in contents(root) {
                if item.pathExtension == "app" { add(item) }
                else if (try? item.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { contents(item).forEach(add) }
            }
        }
        add(URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))
        return found.values.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// The app an "open an app" control opens, with the button that chooses it.
struct AppField: View {
    let bundleID: String
    let name: String
    let set: (String, String) -> Void
    @State private var choosing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("App").font(.system(size: 12, weight: .semibold))
            HStack(spacing: 8) {
                if !bundleID.isEmpty {
                    AppIcon(bundleID: bundleID, mode: .custom)
                    Text(name)
                }
                Button(bundleID.isEmpty ? "Choose app…" : "Change") { choosing = true }
            }
            if !bundleID.isEmpty, NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) == nil {
                Text("\(name) isn’t installed on this Mac.").font(.system(size: 12)).foregroundStyle(Stone.secondary)
            }
        }
        .sheet(isPresented: $choosing) {
            AppPicker { app in
                if let app { set(app.id, app.name) }
                choosing = false
            }
        }
    }
}

struct AppPicker: View {
    let finish: (InstalledApp?) -> Void
    @State private var apps: [InstalledApp]?
    @State private var query = ""
    @State private var chosen: InstalledApp.ID?

    private var found: [InstalledApp] {
        query.isEmpty ? apps ?? [] : (apps ?? []).filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Choose an app").font(.system(size: 17, weight: .semibold))
            TextField("", text: $query, prompt: Text("Search apps")).textFieldStyle(.roundedBorder).accessibilityLabel("Search apps")
            Group {
                if apps == nil { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
                else if found.isEmpty { Text("No app matches “\(query)”.").foregroundStyle(Stone.secondary).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading).padding(12) }
                else {
                    List(found, selection: $chosen) { app in
                        HStack(spacing: 8) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: app.url.path)).resizable().frame(width: 20, height: 20).accessibilityHidden(true)
                            Text(app.name)
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(height: 300).background(RoundedRectangle(cornerRadius: Radius.control).fill(Stone.sunken))
            HStack {
                Spacer()
                Button("Cancel") { finish(nil) }.keyboardShortcut(.cancelAction)
                Button("Use this") { finish(apps?.first { $0.id == chosen }) }.keyboardShortcut(.defaultAction).disabled(chosen == nil)
            }
        }
        .font(.system(size: 13)).padding(20).frame(width: 420)
        .task { apps = await Task.detached { InstalledApp.all() }.value }
    }
}
