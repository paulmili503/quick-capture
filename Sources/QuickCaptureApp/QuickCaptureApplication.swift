import AppKit
import QuickCaptureCore
import SwiftUI

@main
struct QuickCaptureApplication: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Quick Capture", systemImage: "square.and.pencil") {
            Button("New Capture") { appDelegate.panelController.show() }
                .keyboardShortcut(.space, modifiers: [.control, .option])
            Button("Open Ideas Folder") { appDelegate.openIdeasFolder() }
            Button("Open Read Later") { appDelegate.openReadLater() }
            Divider()
            Button("Quit Quick Capture") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let paths = Paths()
    lazy var panelController = CapturePanelController(
        service: CaptureService(paths: paths, taskSink: RemindersSink())
    )
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let hotKey = HotKey { [weak self] in self?.panelController.toggle() }
        if !hotKey.register() {
            NSLog("Quick Capture: could not register ⌃⌥Space (already used by another app?)")
        }
        self.hotKey = hotKey
    }

    func openIdeasFolder() {
        try? FileManager.default.createDirectory(at: paths.ideasDir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(paths.ideasDir)
    }

    /// Opens ~/Notes/read-later.md; if it does not exist yet, opens its folder instead
    /// (the app itself never creates or edits notes outside CaptureService).
    func openReadLater() {
        guard let file = paths.readLaterFiles.first else { return }
        if FileManager.default.fileExists(atPath: file.path) {
            NSWorkspace.shared.open(file)
        } else {
            let dir = file.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            NSWorkspace.shared.open(dir)
        }
    }
}
