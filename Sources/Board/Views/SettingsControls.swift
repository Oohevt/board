import AppKit
import Carbon
import SwiftUI

struct SettingsDivider: View {
    let color: Color
    var leadingInset: CGFloat = 14

    var body: some View {
        Rectangle()
            .fill(color)
            .frame(height: 0.5)
            .padding(.leading, leadingInset)
    }
}

struct SettingsHoverButtonStyle: ButtonStyle {
    var cornerRadius: CGFloat = 6
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(
                        configuration.isPressed
                            ? Color.primary.opacity(0.11)
                            : (hovering ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .onHover { hovering = $0 }
    }
}

struct SegmentedPill<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    @Environment(\.colorScheme) private var colorScheme
    @State private var hoveredOption: Option?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let active = selection == option
                let hovered = hoveredOption == option
                Button {
                    withAnimation(.easeOut(duration: 0.12)) {
                        selection = option
                    }
                } label: {
                    Text(label(option))
                        .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active || hovered ? .primary : .secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(pillItemFill(active: active, hovered: hovered))
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    hoveredOption = inside ? option : (hoveredOption == option ? nil : hoveredOption)
                }
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055))
        )
        .fixedSize()
    }

    private func pillItemFill(active: Bool, hovered: Bool) -> Color {
        if active {
            return colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.9)
        }
        if hovered {
            return Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04)
        }
        return .clear
    }
}

struct SettingsDropdownItem: Identifiable, Hashable {
    let id: String
    let title: String
    let isSelected: Bool
    var startsSection: Bool = false
}

struct SettingsDropdownButton: View {
    let title: String
    let items: [SettingsDropdownItem]
    let onSelect: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false
    @State private var anchorView: NSView?

    private var fillColor: Color {
        if hovering {
            return colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.085)
        }
        return colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055)
    }

    var body: some View {
        Button {
            presentMenu()
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(fillColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(hovering ? 0.14 : 0.08)
                            : Color.black.opacity(hovering ? 0.11 : 0.06),
                        lineWidth: 0.5
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .background(DropdownAnchorView(nsView: $anchorView))
        .onHover { hovering = $0 }
        .fixedSize()
    }

    private func presentMenu() {
        guard let view = anchorView else { return }
        let menu = NSMenu()
        let coordinator = DropdownMenuCoordinator(onSelect: onSelect)

        for item in items {
            if item.startsSection && !menu.items.isEmpty {
                menu.addItem(.separator())
            }
            let menuItem = NSMenuItem(
                title: item.title,
                action: #selector(DropdownMenuCoordinator.handleSelect(_:)),
                keyEquivalent: ""
            )
            menuItem.target = coordinator
            menuItem.representedObject = item.id
            menuItem.state = item.isSelected ? .on : .off
            menu.addItem(menuItem)
        }

        let popupY: CGFloat = view.isFlipped ? (view.bounds.height + 4) : -4
        withExtendedLifetime(coordinator) {
            _ = menu.popUp(positioning: nil, at: NSPoint(x: 0, y: popupY), in: view)
        }
    }
}

@MainActor
private final class DropdownMenuCoordinator: NSObject {
    let onSelect: (String) -> Void

    init(onSelect: @escaping (String) -> Void) {
        self.onSelect = onSelect
    }

    @objc func handleSelect(_ sender: NSMenuItem) {
        if let id = sender.representedObject as? String {
            onSelect(id)
        }
    }
}

private struct DropdownAnchorView: NSViewRepresentable {
    @Binding var nsView: NSView?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            self.nsView = view
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if self.nsView !== nsView {
            DispatchQueue.main.async {
                self.nsView = nsView
            }
        }
    }
}

struct HotKeyRecorderButton: View {
    @Binding var shortcut: HotKeyShortcut?
    @Binding var isRecording: Bool
    @Binding var validationMessage: String?
    let accentColor: Color

    @Environment(\.colorScheme) private var colorScheme
    @State private var liveModifiers: UInt32 = 0
    @State private var keyMonitor: Any?
    @State private var isHovering: Bool = false
    @State private var isHoveringClear: Bool = false

    private var pillBackground: Color {
        if isRecording {
            return accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
        }
        if isHovering {
            return colorScheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.085)
        }
        return colorScheme == .dark
            ? Color.black.opacity(0.24)
            : Color.black.opacity(0.055)
    }

    private var borderColor: Color {
        if isRecording {
            return accentColor.opacity(0.85)
        }
        return colorScheme == .dark
            ? Color.white.opacity(isHovering ? 0.14 : 0.08)
            : Color.black.opacity(isHovering ? 0.11 : 0.06)
    }

    private var displayTitle: String {
        if isRecording {
            if liveModifiers != 0 {
                return HotKeyShortcut.modifierSymbols(for: liveModifiers) + "…"
            }
            return "按下快捷键…"
        }
        return shortcut?.displayString ?? "点击设置"
    }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                toggleRecording()
            } label: {
                Text(displayTitle)
                    .font(.system(size: 11.5, weight: (isRecording || shortcut != nil) ? .semibold : .regular))
                    .foregroundStyle(
                        isRecording
                            ? accentColor
                            : (shortcut != nil ? .primary : .secondary)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.leading, 10)
                    .padding(.trailing, (!isRecording && shortcut != nil) ? 4 : 10)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !isRecording, shortcut != nil {
                Button {
                    shortcut = nil
                    validationMessage = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(isHoveringClear ? .primary : .secondary)
                        .padding(.trailing, 7)
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("清除快捷键")
                .onHover { isHoveringClear = $0 }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(pillBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(borderColor, lineWidth: isRecording ? 1 : 0.5)
        )
        .fixedSize()
        .onHover { isHovering = $0 }
        .onChange(of: isRecording) { _, recording in
            if recording {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if isRecording {
                cancelRecording()
            }
        }
        .onDisappear {
            stopMonitoring()
            if isRecording {
                isRecording = false
            }
        }
    }

    private func toggleRecording() {
        if isRecording {
            cancelRecording()
        } else {
            validationMessage = nil
            liveModifiers = 0
            isRecording = true
        }
    }

    private func cancelRecording() {
        isRecording = false
        liveModifiers = 0
        validationMessage = nil
    }

    private func startMonitoring() {
        stopMonitoring()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            guard isRecording else { return event }

            if event.type == .flagsChanged {
                liveModifiers = HotKeyShortcut.carbonModifiers(from: event.modifierFlags)
                return event
            }

            let keyCode = UInt32(event.keyCode)
            let modifiers = HotKeyShortcut.carbonModifiers(from: event.modifierFlags)

            if HotKeyShortcut.isModifierOnlyKeyCode(keyCode) {
                return nil
            }

            if keyCode == UInt32(kVK_Escape) && modifiers == 0 {
                cancelRecording()
                return nil
            }

            if (keyCode == UInt32(kVK_Delete) || keyCode == UInt32(kVK_ForwardDelete)) && modifiers == 0 {
                shortcut = nil
                cancelRecording()
                return nil
            }

            let candidate = HotKeyShortcut(keyCode: keyCode, modifiers: modifiers)
            if candidate.isValid {
                shortcut = candidate
                validationMessage = nil
                liveModifiers = 0
                isRecording = false
            } else {
                validationMessage = "请搭配 ⌘ / ⌥ / ⌃ 修饰键或使用功能键"
            }
            return nil
        }
    }

    private func stopMonitoring() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        liveModifiers = 0
    }
}
