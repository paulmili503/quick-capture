import AppKit
import QuickCaptureCore
import SwiftUI

/// Borderless floating panel that can still become key (so the text field gets typing focus).
final class CapturePanel: NSPanel {
    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 560, height: 100),
                   styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                   backing: .buffered,
                   defer: true)
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class CapturePanelController: NSObject, NSWindowDelegate {
    private let model: CaptureModel
    private let panel = CapturePanel()
    private var keyMonitor: Any?
    /// Top edge to keep fixed while the panel grows/shrinks with its content.
    private var pinnedTop: NSPoint?

    init(service: CaptureService) {
        model = CaptureModel(service: service)
        super.init()

        let hosting = NSHostingController(rootView: CaptureView(model: model))
        hosting.sizingOptions = .preferredContentSize
        hosting.view.wantsLayer = true
        hosting.view.layer?.backgroundColor = .clear
        panel.contentViewController = hosting
        panel.delegate = self

        model.onFinished = { [weak self] in self?.hide() }
    }

    var isVisible: Bool { panel.isVisible }

    func toggle() {
        if panel.isVisible && panel.isKeyWindow { hide() } else { show() }
    }

    func show() {
        if !panel.isVisible {
            model.reset()
            positionPanel()
        }
        installKeyMonitor()
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
        // Focus after the window is key so SwiftUI's FocusState sticks.
        DispatchQueue.main.async { [model] in model.requestFocus() }
    }

    func hide() {
        removeKeyMonitor()
        guard panel.isVisible else { return }
        panel.orderOut(nil)
        model.reset()
        // Hand focus back to whatever app was frontmost before.
        if NSApp.isActive { NSApp.hide(nil) }
    }

    // MARK: - Layout

    private func positionPanel() {
        let screen = NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }
            ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        panel.layoutIfNeeded()
        let width = panel.frame.width
        let top = NSPoint(x: visible.midX - width / 2, y: visible.maxY - visible.height * 0.22)
        pinnedTop = top
        panel.setFrameTopLeftPoint(top)
    }

    func windowDidResize(_ notification: Notification) {
        guard let top = pinnedTop else { return }
        let frame = panel.frame
        if frame.minX != top.x || frame.maxY != top.y {
            panel.setFrameTopLeftPoint(top)
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        // Clicking elsewhere dismisses the box, like Spotlight — unless a save is in flight.
        if !model.isSaving { hide() }
    }

    // MARK: - Keys

    /// Esc closes; Return saves. Handled here (rather than only via SwiftUI) because the multi-line
    /// field's text view would otherwise treat Esc as "complete". Input-method composition is left alone.
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let windowNumber = event.windowNumber
            let keyCode = Int(event.keyCode)
            let mods = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let newlineModifier = mods.contains(.shift) || mods.contains(.option)
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self, windowNumber == self.panel.windowNumber else { return false }
                if let textView = self.panel.firstResponder as? NSTextView, textView.hasMarkedText() {
                    return false
                }
                switch keyCode {
                case 53: // Escape
                    self.hide()
                    return true
                case 36, 76: // Return, keypad Enter
                    if newlineModifier { return false }
                    self.model.save()
                    return true
                default:
                    return false
                }
            }
            return consumed ? nil : event
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }
}
