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
    private let hotKeyManager = GlobalHotKeyManager()
    private var statusItem: NSStatusItem?
    private var alertDotView: NSView?
    private var popoverPanel: FloatingPopoverPanel?
    private var hostingView: NSHostingView<MenuBarPopoverView>?
    private var settingsWindow: NSWindow?
    private var previousFrontmostApp: NSRunningApplication?
    private var wakeObserver: NSObjectProtocol?
    private var refreshAnimationTimer: Timer?
    private var refreshAnimationStartedAt: Date?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private var lastContentHeight: CGFloat = 340
    private var lastClosedAt: Date = .distantPast
    private var openingScreen: NSScreen?
    private var lastOpenedFromHotKey: Bool = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        state = AppState()
        LowQuotaNotifier.shared.installDelegateIfNeeded()
        hotKeyManager.onTrigger = { [weak self] in
            self?.togglePopoverFromHotKey()
        }
        setupStatusItem()
        setupPopoverPanel()
        observeStatusItemAppearance()
        observeHotKeySettings()
        observeSystemWake()
    }

    func applicationWillTerminate(_ notification: Notification) {
        stopRefreshAnimation()
        removeEventMonitors()
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        hotKeyManager.teardown()
    }

    // MARK: - Menu Bar Status Item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = item.button else { return }

        button.image = MenuBarIconRenderer.renderGauge(fraction: state.menuBarGaugeFraction, isLow: state.showsMenuBarAlertDot)
        button.imagePosition = .imageOnly
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.action = #selector(handleStatusItemClick(_:))
        button.target = self
        button.sendAction(on: [.leftMouseDown, .rightMouseDown])
        button.toolTip = "Board"

        let dot = NSView(frame: NSRect(x: 15.5, y: 13.5, width: 5, height: 5))
        dot.wantsLayer = true
        dot.layer?.backgroundColor = NSColor.systemRed.cgColor
        dot.layer?.cornerRadius = 2.5
        dot.isHidden = !state.showsMenuBarAlertDot
        button.addSubview(dot)

        self.statusItem = item
        self.alertDotView = dot
    }

    private func observeStatusItemAppearance() {
        let (hasAlert, readout, gaugeFraction, isRefreshing) = withObservationTracking {
            (
                state.showsMenuBarAlertDot,
                state.menuBarQuotaReadout,
                state.menuBarGaugeFraction,
                state.isRefreshing
            )
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeStatusItemAppearance()
            }
        }
        updateStatusItemDisplay(
            hasAlert: hasAlert,
            readout: readout,
            gaugeFraction: gaugeFraction,
            isRefreshing: isRefreshing
        )
        updateStatusToolTip()
    }

    private func updateStatusItemDisplay(
        hasAlert: Bool,
        readout: AppState.MenuBarQuotaReadout?,
        gaugeFraction: Double?,
        isRefreshing: Bool
    ) {
        guard let item = statusItem, let button = item.button else { return }

        if let readout {
            item.length = NSStatusItem.variableLength
            button.imagePosition = .imageLeading
            button.title = " \(readout.percent)%"
        } else {
            item.length = NSStatusItem.squareLength
            button.imagePosition = .imageOnly
            if case .specific = state.settings.menuBarDisplayMode {
                item.length = NSStatusItem.variableLength
                button.imagePosition = .imageLeading
                button.title = " —"
            } else {
                button.title = ""
            }
        }

        if isRefreshing {
            startRefreshAnimation()
        } else {
            stopRefreshAnimation()
            button.image = MenuBarIconRenderer.renderGauge(fraction: gaugeFraction, isLow: hasAlert)
        }

        button.layoutSubtreeIfNeeded()
        updateAlertDotFrame(on: button, isIconOnly: readout == nil)
        alertDotView?.isHidden = !hasAlert
    }

    private func startRefreshAnimation() {
        guard refreshAnimationTimer == nil else { return }
        let startDate = Date()
        refreshAnimationStartedAt = startDate
        statusItem?.button?.image = MenuBarIconRenderer.renderRefreshingGauge(phase: 0)

        let timer = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let startedAt = self.refreshAnimationStartedAt else { return }
                let elapsed = Date().timeIntervalSince(startedAt)
                let phase = (elapsed / 1.25).truncatingRemainder(dividingBy: 1.0)
                self.statusItem?.button?.image = MenuBarIconRenderer.renderRefreshingGauge(phase: phase)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshAnimationTimer = timer
    }

    private func stopRefreshAnimation() {
        refreshAnimationTimer?.invalidate()
        refreshAnimationTimer = nil
        refreshAnimationStartedAt = nil
    }

    private func updateAlertDotFrame(on button: NSStatusBarButton, isIconOnly: Bool) {
        guard let dot = alertDotView else { return }
        if isIconOnly {
            dot.frame = NSRect(x: 15.5, y: 13.5, width: 5, height: 5)
            return
        }
        let imageRect = button.cell?.imageRect(forBounds: button.bounds) ?? .zero
        if imageRect.width > 0 && imageRect.height > 0 {
            let dotSize: CGFloat = 5
            let x = round(imageRect.maxX - 3.5)
            let y: CGFloat = button.isFlipped
                ? max(1.5, round(imageRect.minY + 1.0))
                : round(imageRect.maxY - dotSize - 0.5)
            dot.frame = NSRect(x: x, y: y, width: dotSize, height: dotSize)
        } else {
            dot.frame = NSRect(x: 18.5, y: 13.5, width: 5, height: 5)
        }
    }

    private func observeHotKeySettings() {
        let (shortcut, isRecording) = withObservationTracking {
            (state.settings.toggleHotKey, state.settings.isRecordingHotKey)
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.observeHotKeySettings()
            }
        }
        let error = hotKeyManager.update(shortcut: shortcut, recording: isRecording)
        if error != nil, let previous = hotKeyManager.registeredShortcut, previous != shortcut {
            // 在下一次监听之前恢复设置，保留本次失败的提示。
            state.settings.toggleHotKey = previous
        }
        if error != nil || isRecording || shortcut == nil {
            state.settings.hotKeyError = error
        }
        updateStatusToolTip()
    }

    private func updateStatusToolTip() {
        var parts: [String] = ["Board"]
        if state.showsMenuBarAlertDot {
            parts.append("存在低额度提醒")
        }
        if let readout = state.menuBarQuotaReadout {
            let prefix = readout.isLowestMode ? "最低 " : ""
            parts.append("\(prefix)\(readout.providerID.displayName) \(readout.rowLabel) \(readout.percent)%")
        }
        if state.menuBarQuotaReadout == nil, case .specific(let id, _, let label) = state.settings.menuBarDisplayMode {
            parts.append("\(id.displayName) \(label ?? "最低") 暂不可用")
        }
        var text = parts.joined(separator: " · ")
        if let shortcut = hotKeyManager.registeredShortcut {
            text += " (\(shortcut.displayString))"
        }
        statusItem?.button?.toolTip = text
    }

    private func observeSystemWake() {
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.state.handleSystemWake()
            }
        }
    }

    private func syncClockActivity() {
        let active = (popoverPanel?.isVisible == true) || (settingsWindow?.isVisible == true)
        state.setClockActive(active)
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

    @objc private func handleStatusItemClick(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseDown
            || (event?.type == .leftMouseDown && event?.modifierFlags.contains(.control) == true)

        if isRightClick {
            closePopover(restorePreviousApp: false)
            showStatusContextMenu()
            return
        }

        togglePopover(sender)
    }

    private func showStatusContextMenu() {
        guard let button = statusItem?.button else { return }

        let menu = NSMenu()

        let refreshItem = NSMenuItem(
            title: state.isRefreshing ? "正在刷新…" : "立即刷新",
            action: #selector(triggerRefreshFromMenu),
            keyEquivalent: "r"
        )
        refreshItem.target = self
        refreshItem.isEnabled = !state.isRefreshing
        menu.addItem(refreshItem)

        let styleSubmenu = NSMenu(title: "看板样式")
        for style in DashboardLayoutStyle.allCases {
            let item = NSMenuItem(
                title: style.label,
                action: #selector(selectDashboardStyleFromMenu(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = style.rawValue
            item.state = state.settings.dashboardLayoutStyle == style ? .on : .off
            styleSubmenu.addItem(item)
        }
        let styleMenuItem = NSMenuItem(title: "看板样式", action: nil, keyEquivalent: "")
        styleMenuItem.submenu = styleSubmenu
        menu.addItem(styleMenuItem)

        let settingsItem = NSMenuItem(
            title: "偏好设置…",
            action: #selector(openSettingsFromMenu),
            keyEquivalent: ","
        )
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "退出 Board",
            action: #selector(quitFromMenu),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        let popupY: CGFloat = button.isFlipped ? (button.bounds.height + 4) : -4
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: popupY), in: button)
    }

    @objc private func triggerRefreshFromMenu() {
        state.triggerRefresh()
    }

    @objc private func selectDashboardStyleFromMenu(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let style = DashboardLayoutStyle(rawValue: raw)
        else {
            return
        }
        state.settings.dashboardLayoutStyle = style
    }

    @objc private func openSettingsFromMenu() {
        openSettingsWindow()
    }

    @objc private func quitFromMenu() {
        NSApplication.shared.terminate(nil)
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let panel = popoverPanel else { return }
        if panel.isVisible {
            closePopover(restorePreviousApp: false)
        } else if Date().timeIntervalSince(lastClosedAt) > 0.15 {
            showPopover(fromHotKey: false)
        }
    }

    private func togglePopoverFromHotKey() {
        guard let panel = popoverPanel else { return }
        if panel.isVisible {
            closePopover(restorePreviousApp: true)
        } else {
            showPopover(fromHotKey: true)
        }
    }

    private func showPopover(fromHotKey: Bool = false) {
        guard let panel = popoverPanel else { return }
        openingScreen = nil
        lastOpenedFromHotKey = fromHotKey

        if let frontmost = NSWorkspace.shared.frontmostApplication,
           frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier
        {
            previousFrontmostApp = frontmost
        }

        state.handlePopoverOpened()

        if let hosting = hostingView {
            hosting.layoutSubtreeIfNeeded()
            let fitHeight = hosting.fittingSize.height
            if fitHeight > 60 {
                lastContentHeight = ceil(fitHeight)
            }
        }

        positionPanel(height: lastContentHeight, fromHotKey: fromHotKey)
        panel.makeKeyAndOrderFront(nil)
        panel.invalidateShadow()
        NSApp.activate(ignoringOtherApps: true)
        installEventMonitors()
        syncClockActivity()
    }

    private func closePopover(restorePreviousApp: Bool = false) {
        guard popoverPanel?.isVisible == true else {
            removeEventMonitors()
            syncClockActivity()
            return
        }
        if state.isDraggingDashboardCard {
            state.cancelDashboardDragToken += 1
            state.isDraggingDashboardCard = false
        }
        lastClosedAt = Date()
        popoverPanel?.orderOut(nil)
        removeEventMonitors()
        syncClockActivity()

        if restorePreviousApp,
           settingsWindow?.isVisible != true,
           let previousApp = previousFrontmostApp
        {
            previousFrontmostApp = nil
            previousApp.activate()
        }
    }

    private func updatePanelHeight(_ height: CGFloat) {
        let clamped = max(120, ceil(height))
        guard abs(clamped - lastContentHeight) > 0.5 else { return }
        lastContentHeight = clamped
        guard let panel = popoverPanel, panel.isVisible else { return }
        positionPanel(height: clamped, fromHotKey: lastOpenedFromHotKey)
        panel.invalidateShadow()
    }

    private func positionPanel(height: CGFloat, fromHotKey: Bool) {
        guard let panel = popoverPanel else { return }

        let width = MenuBarPopoverView.popoverWidth
        let mouseLocation = NSEvent.mouseLocation
        let activeScreen = openingScreen.flatMap { NSScreen.screens.contains($0) ? $0 : nil }
            ?? NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main

        var anchorButtonRect: NSRect?
        var targetScreen = activeScreen

        if let button = statusItem?.button,
           let buttonWindow = button.window,
           button.bounds.width > 1
        {
            let rectInWindow = button.convert(button.bounds, to: nil)
            let screenRect = buttonWindow.convertToScreen(rectInWindow)
            let buttonScreen = buttonWindow.screen ?? activeScreen
            let buttonVisibleOnScreen = buttonScreen.map { screen in
                // 全屏隐藏菜单栏时，statusItem 会被推到屏幕顶部以外
                screenRect.minY < screen.frame.maxY - 2 && screenRect.maxY > screen.frame.minY
            } ?? false

            if !fromHotKey {
                anchorButtonRect = screenRect
                targetScreen = buttonScreen
            } else if buttonVisibleOnScreen,
                      buttonScreen?.frame == activeScreen?.frame
            {
                anchorButtonRect = screenRect
                targetScreen = buttonScreen
            }
        }

        openingScreen = targetScreen
        state.screenHeight = targetScreen?.visibleFrame.height ?? 900
        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let maxHeight = max(220, visibleFrame.height - 24)
        let clampedHeight = min(height, maxHeight)

        let x: CGFloat
        let topY: CGFloat
        if let anchorButtonRect {
            let preferredX = round(anchorButtonRect.midX - width / 2.0)
            let minX = visibleFrame.minX + 10
            let maxX = visibleFrame.maxX - width - 10
            x = max(minX, min(maxX, preferredX))
            topY = min(visibleFrame.maxY - 6, anchorButtonRect.minY - 6)
        } else {
            // 全屏或跨屏快捷键呼出兜底：停靠在当前活跃屏幕右上角安全区
            x = round(visibleFrame.maxX - width - 14)
            topY = visibleFrame.maxY - 12
        }

        let y = round(max(visibleFrame.minY + 10, topY - clampedHeight))
        panel.setFrame(NSRect(x: x, y: y, width: width, height: clampedHeight), display: true)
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
            guard let self, self.popoverPanel?.isVisible == true else { return event }
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])

            if event.keyCode == 53 && flags.isEmpty { // Escape
                if self.state.isDraggingDashboardCard {
                    self.state.isDraggingDashboardCard = false
                    self.state.cancelDashboardDragToken += 1
                    return nil
                }
                self.closePopover(restorePreviousApp: true)
                return nil
            }
            if flags == .command {
                let key = event.charactersIgnoringModifiers?.lowercased()
                if key == "r" {
                    self.state.triggerRefresh()
                    return nil
                }
                if key == "," {
                    self.openSettingsWindow()
                    return nil
                }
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

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === settingsWindow {
            Task { @MainActor [weak self] in
                self?.syncClockActivity()
            }
        }
    }

    // MARK: - Settings Window

    private func openSettingsWindow() {
        closePopover()

        if let existing = settingsWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            syncClockActivity()
            return
        }

        let hosting = NSHostingController(rootView: SettingsWindowView(state: state))
        hosting.sizingOptions = []

        let window = NSWindow(contentViewController: hosting)
        window.title = "Board 设置"
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setContentSize(NSSize(
            width: SettingsWindowView.windowWidth,
            height: SettingsWindowView.windowHeight
        ))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)

        self.settingsWindow = window
        syncClockActivity()
    }
}

private final class FloatingPopoverPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}
