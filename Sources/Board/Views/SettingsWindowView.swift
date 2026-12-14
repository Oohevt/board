import AppKit
import Carbon
import SwiftUI

private enum SettingsTab: String, CaseIterable, Identifiable {
    case providers
    case general
    case credentials

    var id: String { rawValue }

    var title: String {
        switch self {
        case .providers: "平台"
        case .general: "通用"
        case .credentials: "凭证"
        }
    }

    var icon: String {
        switch self {
        case .providers: "square.grid.2x2"
        case .general: "slider.horizontal.3"
        case .credentials: "key.horizontal"
        }
    }
}

struct SettingsWindowView: View {
    let state: AppState

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: SettingsTab = .providers
    @State private var hoveredProvider: ProviderID?
    @State private var manualCookieDraft: String = ""
    @State private var hasStoredCookie: Bool = false
    @State private var cookieFeedback: String?
    @State private var hotKeyValidationMessage: String?

    private var accentColor: Color {
        BoardPalette.accent(for: colorScheme)
    }

    private var panelFill: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.055)
            : Color.black.opacity(0.038)
    }

    private var subtleBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.06)
    }

    var body: some View {
        VStack(spacing: 0) {
            tabBar
                .padding(.top, 14)
                .padding(.bottom, 16)

            Group {
                switch selectedTab {
                case .providers:
                    providersPage
                case .general:
                    generalPage
                case .credentials:
                    credentialsPage
                }
            }
            .padding(.horizontal, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            bottomBar
                .padding(.horizontal, 22)
                .padding(.vertical, 12)
        }
        .frame(width: 460, height: 430)
        .tint(accentColor)
        .background(.thickMaterial)
        .onAppear {
            hasStoredCookie = KeychainStore.read(.cursorManualCookie) != nil
        }
        .onChange(of: selectedTab) { _, newTab in
            if newTab != .general && state.settings.isRecordingHotKey {
                state.settings.isRecordingHotKey = false
                hotKeyValidationMessage = nil
            }
        }
        .onDisappear {
            state.settings.isRecordingHotKey = false
            hotKeyValidationMessage = nil
        }
    }

    // MARK: - Top Tab Bar

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(SettingsTab.allCases) { tab in
                let active = selectedTab == tab
                Button {
                    withAnimation(.easeOut(duration: 0.14)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 11.5, weight: .medium))
                        Text(tab.title)
                            .font(.system(size: 12.5, weight: active ? .semibold : .medium))
                    }
                    .foregroundStyle(active ? .primary : .secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(active ? (colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.88)) : Color.clear)
                            .shadow(color: active ? Color.black.opacity(colorScheme == .dark ? 0.25 : 0.06) : .clear, radius: 2, y: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(panelFill)
        )
    }

    // MARK: - Providers Page

    private var providersPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                let order = state.settings.providerOrder
                ForEach(Array(order.enumerated()), id: \.element.id) { index, providerID in
                    let isHovered = hoveredProvider == providerID
                    HStack(spacing: 11) {
                        ProviderIconView(providerID: providerID, size: 19)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(providerID.displayName)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.primary)

                            HStack(spacing: 5) {
                                Circle()
                                    .fill(statusDotColor(for: providerID))
                                    .frame(width: 6, height: 6)
                                Text(statusSummary(for: providerID))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()

                        HStack(spacing: 2) {
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    state.settings.moveProviderUp(providerID)
                                }
                            } label: {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(index == 0 ? .quaternary : .secondary)
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .disabled(index == 0)

                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    state.settings.moveProviderDown(providerID)
                                }
                            } label: {
                                Image(systemName: "arrow.down")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(index == order.count - 1 ? .quaternary : .secondary)
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .disabled(index == order.count - 1)
                        }
                        .opacity(isHovered ? 1.0 : 0.32)

                        Toggle("", isOn: Binding(
                            get: { state.settings.isVisible(providerID) },
                            set: { visible in
                                state.settings.setVisible(providerID, visible: visible)
                                if visible { state.triggerRefresh() }
                            }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(isHovered ? Color.primary.opacity(0.03) : Color.clear)
                    .onHover { inside in
                        hoveredProvider = inside ? providerID : (hoveredProvider == providerID ? nil : hoveredProvider)
                    }

                    if index < order.count - 1 {
                        Rectangle()
                            .fill(subtleBorder)
                            .frame(height: 0.5)
                            .padding(.leading, 44)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    // MARK: - General Page

    private var generalPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("呼出看板快捷键")
                                .font(.system(size: 13, weight: .medium))
                            Text(
                                state.settings.isRecordingHotKey
                                    ? "按下组合键，Esc 取消，⌫ 清除"
                                    : "任意界面快速打开或收起看板"
                            )
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                        }
                        Spacer()
                        HotKeyRecorderButton(
                            shortcut: Binding(
                                get: { state.settings.toggleHotKey },
                                set: { state.settings.toggleHotKey = $0 }
                            ),
                            isRecording: Binding(
                                get: { state.settings.isRecordingHotKey },
                                set: { state.settings.isRecordingHotKey = $0 }
                            ),
                            validationMessage: $hotKeyValidationMessage,
                            accentColor: accentColor
                        )
                    }
                    if let message = hotKeyValidationMessage ?? state.settings.hotKeyError {
                        Text(message)
                            .font(.system(size: 11))
                            .foregroundStyle(BoardPalette.low(for: colorScheme))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                Rectangle()
                    .fill(subtleBorder)
                    .frame(height: 0.5)
                    .padding(.leading, 14)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("自动刷新频率")
                            .font(.system(size: 13, weight: .medium))
                        Text("在菜单栏后台静默更新各平台额度")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    SegmentedPill(
                        options: RefreshIntervalOption.allCases,
                        selection: Binding(
                            get: { state.settings.refreshInterval },
                            set: {
                                state.settings.refreshInterval = $0
                                state.rescheduleBackgroundRefresh()
                            }
                        ),
                        label: \.label
                    )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                Rectangle()
                    .fill(subtleBorder)
                    .frame(height: 0.5)
                    .padding(.leading, 14)

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("低额度提醒阈值")
                            .font(.system(size: 13, weight: .medium))
                        Text("剩余低于该比例时进度点变红并亮起红点")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    SegmentedPill(
                        options: [10, 15, 20],
                        selection: Binding(
                            get: { Int(state.settings.lowQuotaThreshold) },
                            set: { state.settings.lowQuotaThreshold = Double($0) }
                        ),
                        label: { "\($0)%" }
                    )
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                Rectangle()
                    .fill(subtleBorder)
                    .frame(height: 0.5)
                    .padding(.leading, 14)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("开机自动启动")
                                .font(.system(size: 13, weight: .medium))
                            Text("登录 macOS 时自动常驻菜单栏")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { state.settings.launchAtLogin },
                            set: { state.settings.setLaunchAtLogin($0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                    if let err = state.settings.launchAtLoginError {
                        Text(err)
                            .font(.system(size: 11))
                            .foregroundStyle(BoardPalette.low(for: colorScheme))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))
        }
    }

    // MARK: - Credentials Page

    private var credentialsPage: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("自动只读本机凭证")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    Text("不会修改原客户端登录态")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                VStack(spacing: 7) {
                    credentialStatusRow(id: .cursor, path: "Cursor state.vscdb")
                    credentialStatusRow(id: .grokBot, path: "复用 Cursor 会话")
                    credentialStatusRow(id: .codex, path: "~/.codex/auth.json")
                    credentialStatusRow(id: .antigravity, path: "agy CLI → 桌面端 → 缓存")
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Cursor / Grok Bot 备用 Cookie")
                        .font(.system(size: 12.5, weight: .semibold))
                    Spacer()
                    if hasStoredCookie {
                        Text("已启用钥匙串覆盖")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(accentColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(accentColor.opacity(0.14)))
                    }
                }

                SecureField("粘贴 WorkosCursorSessionToken（选填，安全存至钥匙串）", text: $manualCookieDraft)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))

                HStack(spacing: 8) {
                    Button("保存到钥匙串") {
                        if KeychainStore.save(manualCookieDraft, for: .cursorManualCookie) {
                            hasStoredCookie = !manualCookieDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            manualCookieDraft = ""
                            cookieFeedback = hasStoredCookie ? "已保存并刷新" : "已清除"
                            state.triggerRefresh()
                        } else {
                            cookieFeedback = "钥匙串写入失败"
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(manualCookieDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if hasStoredCookie {
                        Button("恢复自动读取") {
                            KeychainStore.delete(.cursorManualCookie)
                            hasStoredCookie = false
                            cookieFeedback = "已恢复自动读取"
                            state.triggerRefresh()
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    Spacer()

                    if let feedback = cookieFeedback {
                        Text(feedback)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))
        }
    }

    private func credentialStatusRow(id: ProviderID, path: String) -> some View {
        HStack(spacing: 8) {
            ProviderIconView(providerID: id, size: 14)
            Text(id.displayName)
                .font(.system(size: 12, weight: .medium))
            Spacer()
            Text(path)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            Circle()
                .fill(statusDotColor(for: id))
                .frame(width: 6, height: 6)
        }
    }

    // MARK: - Bottom Bar

    private var bottomBar: some View {
        HStack {
            Text("Board 0.1.0")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)

            Spacer()

            Button("立即刷新") {
                state.triggerRefresh()
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)

            Button("退出 Board") {
                NSApplication.shared.terminate(nil)
            }
            .buttonStyle(.plain)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(BoardPalette.low(for: colorScheme))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
    }

    // MARK: - Helpers

    private func statusDotColor(for id: ProviderID) -> Color {
        guard let snap = state.snapshots[id] else { return .secondary }
        switch snap.health {
        case .live: return Color(red: 0.24, green: 0.68, blue: 0.44)
        case .cached: return .orange
        case .warning, .unauthenticated: return BoardPalette.low(for: colorScheme)
        }
    }

    private func statusSummary(for id: ProviderID) -> String {
        guard let snap = state.snapshots[id] else { return id.credentialHint }
        switch snap.health {
        case .live:
            let parts = [snap.sourceLabel, snap.planTier].compactMap { $0 }
            return parts.isEmpty ? "已连接" : parts.joined(separator: " · ")
        case .cached(let reason):
            return "\(reason) · 缓存于 \(DurationFormatter.relativeAge(since: snap.fetchedAt, now: state.now))"
        case .warning(let title, let detail), .unauthenticated(let title, let detail):
            return "\(title) · \(detail)"
        }
    }
}

private struct SegmentedPill<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let active = selection == option
                Button {
                    withAnimation(.easeOut(duration: 0.12)) {
                        selection = option
                    }
                } label: {
                    Text(label(option))
                        .font(.system(size: 11.5, weight: active ? .semibold : .regular))
                        .foregroundStyle(active ? .primary : .secondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(active ? (colorScheme == .dark ? Color.white.opacity(0.14) : Color.white.opacity(0.9)) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055))
        )
        .fixedSize()
    }
}

private struct HotKeyRecorderButton: View {
    @Binding var shortcut: HotKeyShortcut?
    @Binding var isRecording: Bool
    @Binding var validationMessage: String?
    let accentColor: Color

    @Environment(\.colorScheme) private var colorScheme
    @State private var liveModifiers: UInt32 = 0
    @State private var keyMonitor: Any?
    @State private var isHoveringClear: Bool = false

    private var pillBackground: Color {
        if isRecording {
            return accentColor.opacity(colorScheme == .dark ? 0.22 : 0.14)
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
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.06)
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
