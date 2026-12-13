import AppKit
import Observation
import SwiftUI

@main
struct BoardApp: App {
    @NSApplicationDelegateAdaptor(BoardAppDelegate.self) private var appDelegate

    var body: some Scene {
        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class BoardAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var state: AppState!
    private var statusItem: NSStatusItem?
    private var alertDotView: NSView?
    private var popoverPanel: FloatingPopoverPanel?
    private var hostingView: NSHostingView<MenuBarPopoverView>?
    private var settingsWindow: NSWindow?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var lastContentHeight: CGFloat = 340
    private var lastClosedAt: Date = .distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        state = AppState()
        setupStatusItem()
        setupPopoverPanel()
        observeLowQuotaState()
    }

    func applicationWillTerminate(_ notification: Notification) {
        removeEventMonitors()
    }

    // MARK: - Menu Bar Status Item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = item.button else { return }

        button.image = MenuBarIconRenderer.renderTemplate()
        button.imagePosition = .imageOnly
        button.action = #selector(togglePopover(_:))
        button.target = self
        button.toolTip = "Board"

        let dot = NSView(frame: NSRect(x: 15.5, y: 13.5, width: 5, height: 5))
        dot.wantsLayer = true
        dot.layer?.backgroundColor = NSColor.systemRed.cgColor
        dot.layer?.cornerRadius = 2.5
        dot.isHidden = !state.hasLowQuota
        button.addSubview(dot)

        self.statusItem = item
        self.alertDotView = dot
    }

    private func observeLowQuotaState() {
        withObservationTracking {
            let hasAlert = state.hasLowQuota
            alertDotView?.isHidden = !hasAlert
            statusItem?.button?.toolTip = hasAlert ? "Board · 存在低额度提醒" : "Board"
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeLowQuotaState()
            }
        }
    }

    // MARK: - Borderless Rounded Popover Panel

    private func setupPopoverPanel() {
        let width = MenuBarPopoverView.popoverWidth
        let cornerRadius = MenuBarPopoverView.outerCornerRadius

        let panel = FloatingPopoverPanel(
            contentRect: NSRect(x: 0, y: 0, width: width, height: lastContentHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.delegate = self

        let effectView = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: width, height: lastContentHeight))
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.maskImage = Self.makeRoundedMaskImage(cornerRadius: cornerRadius)
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = cornerRadius
        effectView.layer?.cornerCurve = .circular
        effectView.layer?.masksToBounds = true
        effectView.autoresizingMask = [.width, .height]

        let rootView = MenuBarPopoverView(
            state: state,
            onOpenSettings: { [weak self] in
                self?.openSettingsWindow()
            },
            onContentHeightChange: { [weak self] height in
                self?.updatePanelHeight(height)
            }
        )
        let hosting = NSHostingView(rootView: rootView)
        hosting.translatesAutoresizingMaskIntoConstraints = false

        effectView.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: effectView.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: effectView.bottomAnchor)
        ])

        panel.contentView = effectView
        self.popoverPanel = panel
        self.hostingView = hosting
    }

    private static func makeRoundedMaskImage(cornerRadius: CGFloat) -> NSImage {
        let edge = cornerRadius * 2 + 2
        let size = NSSize(width: edge, height: edge)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.clear.setFill()
            rect.fill()
            let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
            NSColor.black.setFill()
            path.fill()
            return true
        }
        image.capInsets = NSEdgeInsets(
            top: cornerRadius,
            left: cornerRadius,
            bottom: cornerRadius,
            right: cornerRadius
        )
        image.resizingMode = .stretch
        return image
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let panel = popoverPanel else { return }
        if panel.isVisible {
            closePopover()
        } else if Date().timeIntervalSince(lastClosedAt) > 0.22 {
            showPopover()
        }
    }

    private func showPopover() {
        guard let panel = popoverPanel else { return }

        if let hosting = hostingView {
            hosting.layoutSubtreeIfNeeded()
            let fitHeight = hosting.fittingSize.height
            if fitHeight > 60 {
                lastContentHeight = ceil(fitHeight)
            }
        }

        positionPanel(height: lastContentHeight)
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
        NSApp.activate(ignoringOtherApps: true)
        installEventMonitors()
    }

    private func closePopover() {
        guard popoverPanel?.isVisible == true else {
            removeEventMonitors()
            return
        }
        lastClosedAt = Date()
        popoverPanel?.orderOut(nil)
        removeEventMonitors()
    }

    private func updatePanelHeight(_ height: CGFloat) {
        let clamped = max(120, ceil(height))
        guard abs(clamped - lastContentHeight) > 0.5 else { return }
        lastContentHeight = clamped
        guard let panel = popoverPanel, panel.isVisible else { return }
        positionPanel(height: clamped)
        panel.invalidateShadow()
    }

    private func positionPanel(height: CGFloat) {
        guard let panel = popoverPanel,
              let button = statusItem?.button,
              let buttonWindow = button.window
        else { return }

        let width = MenuBarPopoverView.popoverWidth
        let buttonRectInWindow = button.convert(button.bounds, to: nil)
        let buttonScreenRect = buttonWindow.convertToScreen(buttonRectInWindow)

        let screen = buttonWindow.screen ?? NSScreen.main
        let visibleFrame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x = round(buttonScreenRect.midX - width / 2.0)
        let minX = visibleFrame.minX + 10
        let maxX = visibleFrame.maxX - width - 10
        x = max(minX, min(maxX, x))

        let topY = buttonScreenRect.minY - 6
        let y = round(max(visibleFrame.minY + 10, topY - height))

        panel.setFrame(NSRect(x: x, y: y, width: width, height: height), display: true)
    }

    // MARK: - Dismiss Monitors

    private func installEventMonitors() {
        removeEventMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.closePopover()
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.closePopover()
                return nil
            }
            return event
        }
    }

    private func removeEventMonitors() {
        if let monitor = globalClickMonitor {
            NSEvent.removeMonitor(monitor)
            globalClickMonitor = nil
        }
        if let monitor = localKeyMonitor {
            NSEvent.removeMonitor(monitor)
            localKeyMonitor = nil
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        if (notification.object as? NSWindow) === popoverPanel {
            closePopover()
        }
    }

    // MARK: - Settings Window

    private func openSettingsWindow() {
        closePopover()

        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let hosting = NSHostingController(rootView: SettingsWindowView(state: state))
        let window = NSWindow(contentViewController: hosting)
        window.title = "Board 设置"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.setContentSize(NSSize(width: 460, height: 376))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.settingsWindow = window
    }
}

private final class FloatingPopoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}
