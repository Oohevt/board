import SwiftUI

struct SettingsGeneralPageView: View {
    let state: AppState
    @Binding var hotKeyValidationMessage: String?
    let panelFill: Color
    let subtleBorder: Color
    let accentColor: Color

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 卡片 1：呼出与展示样式
            VStack(spacing: 0) {
                hotKeyRow
                SettingsDivider(color: subtleBorder)
                dashboardStyleRow
                SettingsDivider(color: subtleBorder)
                menuBarDisplayRow
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))

            // 卡片 2：后台刷新、提醒与自启
            VStack(spacing: 0) {
                refreshIntervalRow
                SettingsDivider(color: subtleBorder)
                refreshOnOpenRow
                SettingsDivider(color: subtleBorder)
                lowThresholdRow
                SettingsDivider(color: subtleBorder)
                notificationRow
                SettingsDivider(color: subtleBorder)
                launchAtLoginRow
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))
        }
    }

    // MARK: - Group 1: Shortcut & Menu Bar

    private var hotKeyRow: some View {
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
        .padding(.vertical, 11)
    }

    private var dashboardStyleRow: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("看板卡片样式")
                        .font(.system(size: 13, weight: .medium))
                    Text(state.settings.dashboardLayoutStyle.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                SegmentedPill(
                    options: DashboardLayoutStyle.allCases,
                    selection: Binding(
                        get: { state.settings.dashboardLayoutStyle },
                        set: { style in
                            withAnimation(.easeOut(duration: 0.14)) {
                                state.settings.dashboardLayoutStyle = style
                            }
                        }
                    ),
                    label: \.label
                )
            }

            if state.settings.dashboardLayoutStyle == .liquid {
                HStack(spacing: 6) {
                    Text("Liquid Glass")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)

                    Text("· \(state.settings.liquidGlassStyle.hint)")
                        .font(.system(size: 11))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    SegmentedPill(
                        options: LiquidGlassStyle.allCases,
                        selection: Binding(
                            get: { state.settings.liquidGlassStyle },
                            set: { tier in
                                withAnimation(.easeOut(duration: 0.16)) {
                                    state.settings.liquidGlassStyle = tier
                                }
                            }
                        ),
                        label: \.label
                    )
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var menuBarDisplayRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("菜单栏额度显示")
                        .font(.system(size: 13, weight: .medium))
                    Text(menuBarDisplaySubtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                menuBarTargetMenu
            }

            if let selectedProvider = state.settings.menuBarDisplayMode.selectedProvider {
                menuBarWindowSelector(for: selectedProvider)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    // MARK: - Group 2: Refresh & Notifications

    private var refreshIntervalRow: some View {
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
        .padding(.vertical, 11)
    }

    private var refreshOnOpenRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("打开看板时自动刷新")
                    .font(.system(size: 13, weight: .medium))
                Text("展开时在后台静默更新，距上次满 20 秒生效")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { state.settings.refreshOnOpen },
                set: { state.settings.refreshOnOpen = $0 }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var lowThresholdRow: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("低额度提醒阈值")
                    .font(.system(size: 13, weight: .medium))
                Text("剩余低于该比例时进度条变红提醒")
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
        .padding(.vertical, 11)
    }

    private var notificationRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("低额度系统通知")
                        .font(.system(size: 13, weight: .medium))
                    Text("跌破阈值时发一次系统提醒，同周期不重复")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { state.settings.lowQuotaNotificationsEnabled },
                    set: { state.setLowQuotaNotificationsEnabled($0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            }
            if let err = state.settings.notificationPermissionError {
                Text(err)
                    .font(.system(size: 11))
                    .foregroundStyle(BoardPalette.low(for: colorScheme))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }

    private var launchAtLoginRow: some View {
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
        .padding(.vertical, 11)
    }

    // MARK: - Menu Bar Display Selector

    private struct MenuBarWindowOption: Hashable {
        let rowID: String?
        let rowLabel: String?
        let displayLabel: String
    }

    private var menuBarDisplaySubtitle: String {
        switch state.settings.menuBarDisplayMode {
        case .hidden:
            return "仅显示图标，保持菜单栏简洁"
        case .lowest:
            return "在图标旁显示所有平台中最低的剩余比例"
        case .specific(let providerID, _, _):
            return "在图标旁显示 \(providerID.displayName) 指定额度，红点同步跟随"
        }
    }

    private var menuBarTargetLabel: String {
        switch state.settings.menuBarDisplayMode {
        case .hidden:
            return "关闭"
        case .lowest:
            return "最低额度"
        case .specific(let providerID, _, _):
            return providerID.displayName
        }
    }

    private var menuBarTargetMenu: some View {
        var items: [SettingsDropdownItem] = [
            SettingsDropdownItem(
                id: "__hidden__",
                title: "关闭",
                isSelected: state.settings.menuBarDisplayMode == .hidden
            ),
            SettingsDropdownItem(
                id: "__lowest__",
                title: "最低额度",
                isSelected: state.settings.menuBarDisplayMode == .lowest
            )
        ]

        for (index, providerID) in state.settings.providerOrder.enumerated() {
            items.append(SettingsDropdownItem(
                id: providerID.rawValue,
                title: providerID.displayName,
                isSelected: state.settings.menuBarDisplayMode.selectedProvider == providerID,
                startsSection: index == 0
            ))
        }

        return SettingsDropdownButton(title: menuBarTargetLabel, items: items) { selectedID in
            if selectedID == "__hidden__" {
                withAnimation(.easeOut(duration: 0.14)) {
                    state.settings.menuBarDisplayMode = .hidden
                }
            } else if selectedID == "__lowest__" {
                withAnimation(.easeOut(duration: 0.14)) {
                    state.settings.menuBarDisplayMode = .lowest
                }
            } else if let providerID = ProviderID(rawValue: selectedID) {
                selectMenuBarProvider(providerID)
            }
        }
    }

    @ViewBuilder
    private func menuBarWindowSelector(for providerID: ProviderID) -> some View {
        let options = menuBarWindowOptions(for: providerID)
        let current = resolvedWindowOption(for: providerID, options: options)
        let totalLength = options.reduce(0) { $0 + $1.displayLabel.count }

        HStack(spacing: 8) {
            Text("显示窗口")
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)

            Spacer()

            if options.count <= 1, let only = options.first {
                Text(only.displayLabel)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055))
                    )
            } else if options.count <= 4 && totalLength <= 32 {
                SegmentedPill(
                    options: options,
                    selection: Binding(
                        get: { current },
                        set: { selected in
                            state.settings.menuBarDisplayMode = .specific(
                                providerID: providerID,
                                rowID: selected.rowID,
                                rowLabel: selected.rowLabel
                            )
                        }
                    ),
                    label: \.displayLabel
                )
            } else {
                let items = options.enumerated().map { idx, option in
                    SettingsDropdownItem(
                        id: "\(idx)",
                        title: option.displayLabel,
                        isSelected: option == current
                    )
                }
                SettingsDropdownButton(title: current.displayLabel, items: items) { selectedID in
                    if let idx = Int(selectedID), options.indices.contains(idx) {
                        let option = options[idx]
                        state.settings.menuBarDisplayMode = .specific(
                            providerID: providerID,
                            rowID: option.rowID,
                            rowLabel: option.rowLabel
                        )
                    }
                }
            }
        }
    }

    private func selectMenuBarProvider(_ providerID: ProviderID) {
        let rawRows = rawWindowSpecs(for: providerID)
        let first = rawRows.first
        withAnimation(.easeOut(duration: 0.14)) {
            state.settings.menuBarDisplayMode = .specific(
                providerID: providerID,
                rowID: first?.id,
                rowLabel: first?.label
            )
        }
        let snapshot = state.snapshots[providerID]
        if !state.settings.isVisible(providerID) || snapshot?.health != .live || (snapshot?.rows.isEmpty ?? true) {
            state.configurationChanged([providerID])
        }
    }

    private func rawWindowSpecs(for providerID: ProviderID) -> [(id: String, label: String)] {
        if let rows = state.snapshots[providerID]?.rows, !rows.isEmpty {
            return rows.map { ($0.id, $0.label) }
        }
        switch providerID {
        case .cursor:
            return [("cursor-auto", "Cursor Models"), ("cursor-api", "Other Models")]
        case .grokBot:
            return [("grok-bot-weekly", "7d")]
        case .codex:
            return [("codex-primary", "5h"), ("codex-secondary", "7d")]
        case .antigravity:
            return [
                ("agy-gemini-5h", "Gemini · 5h"),
                ("agy-gemini-weekly", "Gemini · 7d"),
                ("agy-3p-5h", "Claude / GPT · 5h"),
                ("agy-3p-weekly", "Claude / GPT · 7d")
            ]
        }
    }

    private func menuBarWindowOptions(for providerID: ProviderID) -> [MenuBarWindowOption] {
        let specs = rawWindowSpecs(for: providerID)
        let shortLabels = compactDisplayLabels(for: specs.map(\.label))

        var options: [MenuBarWindowOption] = []
        let tracksLowest = state.settings.menuBarDisplayMode == .specific(providerID: providerID, rowID: nil, rowLabel: nil)
        if specs.count > 1 || tracksLowest {
            options.append(MenuBarWindowOption(rowID: nil, rowLabel: nil, displayLabel: "最低"))
        }
        for (spec, shortLabel) in zip(specs, shortLabels) {
            options.append(MenuBarWindowOption(rowID: spec.id, rowLabel: spec.label, displayLabel: shortLabel))
        }
        if case .specific(providerID, let id, let label?) = state.settings.menuBarDisplayMode,
           !specs.contains(where: { $0.label == label }) {
            options.append(MenuBarWindowOption(rowID: id, rowLabel: label, displayLabel: "\(label)（暂不可用）"))
        }
        return options
    }

    private func compactDisplayLabels(for labels: [String]) -> [String] {
        guard labels.count > 1 else { return labels }
        let splitParts = labels.map { $0.components(separatedBy: " · ") }
        if splitParts.allSatisfy({ $0.count == 2 }),
           let commonPrefix = splitParts.first?.first,
           splitParts.allSatisfy({ $0.first == commonPrefix })
        {
            return splitParts.map { $0[1] }
        }
        return labels
    }

    private func resolvedWindowOption(
        for providerID: ProviderID,
        options: [MenuBarWindowOption]
    ) -> MenuBarWindowOption {
        guard case .specific(providerID, let rowID, let rowLabel) = state.settings.menuBarDisplayMode else {
            return options.first ?? MenuBarWindowOption(rowID: nil, rowLabel: nil, displayLabel: "最低")
        }
        if rowID == nil && rowLabel == nil,
           let lowestOption = options.first(where: { $0.rowID == nil && $0.rowLabel == nil })
        {
            return lowestOption
        }
        if let exact = options.first(where: { $0.rowID == rowID && $0.rowLabel == rowLabel }) { return exact }
        if let rowLabel, let match = options.first(where: { $0.rowLabel == rowLabel }) { return match }
        return options.first ?? MenuBarWindowOption(rowID: nil, rowLabel: nil, displayLabel: "最低")
    }
}
