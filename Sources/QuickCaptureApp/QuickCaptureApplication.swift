import AppKit
import EventKit
import QuickCaptureCore
import SwiftUI

@main
struct QuickCaptureApplication: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Quick Capture", systemImage: "square.and.pencil") {
            TodayView(model: appDelegate.todayModel,
                      onNewCapture: { appDelegate.panelController.show() },
                      onOpenIdeas: { appDelegate.openIdeasFolder() },
                      onOpenReadLater: { appDelegate.openReadLater() })
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let paths = Paths()
    /// One EventKit store shared by captures (RemindersSink) and the Today panel.
    let eventStore = EKEventStore()
    lazy var panelController = CapturePanelController(
        service: CaptureService(paths: paths, taskSink: RemindersSink(store: eventStore))
    )
    lazy var todayModel = TodayModel(store: eventStore)
    private var hotKey: HotKey?
    private var windowObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let hotKey = HotKey { [weak self] in self?.panelController.toggle() }
        if !hotKey.register() {
            NSLog("Quick Capture: could not register ⌃⌥Space (already used by another app?)")
        }
        self.hotKey = hotKey

        // Refresh the Today panel each time its window opens (it becomes key; the capture panel is excluded).
        windowObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main
        ) { [weak self] note in
            let isCapturePanel = note.object is CapturePanel
            MainActor.assumeIsolated {
                if !isCapturePanel { self?.todayModel.refresh() }
            }
        }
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
