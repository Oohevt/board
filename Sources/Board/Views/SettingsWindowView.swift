import AppKit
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

    static let windowWidth: CGFloat = 460
    static let windowHeight: CGFloat = 566

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedTab: SettingsTab = .providers
    @State private var hoveredProvider: ProviderID?
    @State private var manualCookieDraft: String = ""
    @State private var hasStoredCookie: Bool = false
    @State private var cookieFeedback: String?
    @State private var openAIKeyDraft: String = ""
    @State private var hasStoredOpenAIKey: Bool = false
    @State private var openAIBudgetDraft: String = "100"
    @State private var openAICalibrateDraft: String = ""
    @State private var openAIFeedback: String?
    @State private var openAIFeedbackIsError: Bool = false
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
                .padding(.top, 12)
                .padding(.bottom, 16)

            ScrollView(.vertical) {
                Group {
                    switch selectedTab {
                    case .providers:
                        providersPage
                    case .general:
                        SettingsGeneralPageView(
                            state: state,
                            hotKeyValidationMessage: $hotKeyValidationMessage,
                            panelFill: panelFill,
                            subtleBorder: subtleBorder,
                            accentColor: accentColor
                        )
                    case .credentials:
                        credentialsPage
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            Rectangle()
                .fill(subtleBorder)
                .frame(height: 0.5)

            bottomBar
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .padding(.bottom, 14)
        }
        .frame(width: Self.windowWidth, height: Self.windowHeight)
        .background(.thickMaterial, ignoresSafeAreaEdges: .all)
        .ignoresSafeArea(.container, edges: .top)
        .tint(accentColor)
        .task {
            let budget = state.settings.openAIMonthlyBudgetUSD
            openAIBudgetDraft = budget.truncatingRemainder(dividingBy: 1) == 0
                ? String(format: "%.0f", budget)
                : String(format: "%.2f", budget)
            let (cookieStored, openAIStored) = await Task.detached(priority: .utility) {
                (
                    KeychainStore.read(.cursorManualCookie) != nil,
                    KeychainStore.read(.openaiAdminKey) != nil
                )
            }.value
            hasStoredCookie = cookieStored
            hasStoredOpenAIKey = openAIStored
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
                    .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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
        VStack(alignment: .leading, spacing: 8) {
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
                            .buttonStyle(SettingsHoverButtonStyle(cornerRadius: 5))
                            .disabled(index == 0)
                            .help("上移")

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
                            .buttonStyle(SettingsHoverButtonStyle(cornerRadius: 5))
                            .disabled(index == order.count - 1)
                            .help("下移")
                        }
                        .opacity(isHovered ? 1.0 : 0.36)

                        Toggle("", isOn: Binding(
                            get: { state.settings.isVisible(providerID) },
                            set: { visible in
                                state.settings.setVisible(providerID, visible: visible)
                                state.configurationChanged([providerID])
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
                        SettingsDivider(color: subtleBorder, leadingInset: 44)
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            Text("在菜单栏看板中也可直接拖拽卡片调整顺序")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 4)
        }
    }

    // MARK: - Credentials Page

    private var credentialsPage: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                    credentialStatusRow(id: .cursor, path: "Cursor state.vscdb → Grok Bot 凭证")
                    credentialStatusRow(id: .grokBot, path: "共享会话 → Grok Bot 本地")
                    credentialStatusRow(id: .codex, path: hasStoredOpenAIKey ? "~/.codex/auth.json + Admin Key" : "~/.codex/auth.json")
                    credentialStatusRow(id: .antigravity, path: "桌面端 → agy CLI → 缓存")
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
                            cookieFeedback = hasStoredCookie ? "已保存" : "已清除"
                            Task {
                                await CursorAuthReader.invalidateCache()
                                state.configurationChanged([.cursor, .grokBot], discard: true)
                            }
                        } else {
                            cookieFeedback = "钥匙串写入失败"
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .disabled(manualCookieDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if hasStoredCookie {
                        Button("恢复自动读取") {
                            guard KeychainStore.delete(.cursorManualCookie) else {
                                cookieFeedback = "移除失败，请重试"
                                return
                            }
                            hasStoredCookie = false
                            cookieFeedback = "已恢复自动读取"
                            Task {
                                await CursorAuthReader.invalidateCache()
                                state.configurationChanged([.cursor, .grokBot], discard: true)
                            }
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

            openAIAPICredentialCard
        }
    }

    private var openAIAPICredentialCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text("Codex / OpenAI API 额度")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                if hasStoredOpenAIKey {
                    Text("已保存密钥")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accentColor.opacity(0.14)))
                }
            }

            Text("在 platform.openai.com → Organization → Admin keys 新建，仅勾选 Usage 只读权限（不调模型、不产生费用）。")
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            SecureField("粘贴 sk-admin- 只读密钥（安全存至钥匙串）", text: $openAIKeyDraft)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))

            HStack(spacing: 8) {
                Text("每月总额")
                    .help("按设定预算减去本期消费估算，沿用原预算周期，新用户按 UTC 自然月计算")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)

                HStack(spacing: 3) {
                    Text("$")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("100", text: $openAIBudgetDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12).monospacedDigit())
                        .frame(width: 66)
                        .onSubmit {
                            applyOpenAIBudget(refresh: true)
                        }
                }

                Spacer()

                if hasStoredOpenAIKey {
                    Button("清除") {
                        guard KeychainStore.delete(.openaiAdminKey) else {
                            openAIFeedbackIsError = true
                            openAIFeedback = "密钥移除失败，请重试"
                            return
                        }
                        state.settings.clearOpenAICalibration()
                        hasStoredOpenAIKey = false
                        openAIFeedbackIsError = false
                        openAIFeedback = "已移除"
                        state.configurationChanged([.codex], discard: true)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button("保存") {
                    saveOpenAIAdminKey()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(
                    openAIKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && !isBudgetDraftChanged
                )
            }

            if hasStoredOpenAIKey {
                HStack(spacing: 8) {
                    Text("校准余额")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 3) {
                        Text("$")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        TextField("实际剩余", text: $openAICalibrateDraft)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12).monospacedDigit())
                            .frame(width: 66)
                            .onSubmit {
                                applyOpenAICalibration()
                            }
                    }

                    Button("对齐") {
                        applyOpenAICalibration()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(openAICalibrateDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Spacer()

                    if state.settings.hasActiveOpenAICalibration {
                        Text(String(format: "抵扣 $%.2f", state.settings.openAICostOffsetUSD))
                            .font(.system(size: 10.5).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Button("重置") {
                            state.settings.clearOpenAICalibration()
                            openAIFeedbackIsError = false
                            openAIFeedback = "已清除校准"
                            state.configurationChanged([.codex], discard: true)
                        }
                        .buttonStyle(.borderless)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    }
                }
            }

            if let feedback = openAIFeedback {
                Text(feedback)
                    .font(.system(size: 11))
                    .foregroundStyle(openAIFeedbackIsError ? BoardPalette.low(for: colorScheme) : .secondary)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(panelFill))
    }

    private var isBudgetDraftChanged: Bool {
        guard let parsed = Double(openAIBudgetDraft.trimmingCharacters(in: .whitespacesAndNewlines)),
              parsed.isFinite, parsed >= 1, (parsed * 100).isFinite
        else { return false }
        return abs(parsed - state.settings.openAIMonthlyBudgetUSD) > 0.001
    }

    @discardableResult
    private func applyOpenAIBudget(refresh: Bool) -> Bool {
        let trimmed = openAIBudgetDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let parsed = Double(trimmed), parsed.isFinite, parsed >= 1, (parsed * 100).isFinite else {
            openAIFeedbackIsError = true
            openAIFeedback = "请输入至少 1 美元的有效总额"
            return false
        }
        state.settings.openAIMonthlyBudgetUSD = parsed
        openAIBudgetDraft = parsed.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", parsed)
            : String(format: "%.2f", parsed)
        if refresh {
            openAIFeedbackIsError = false
            openAIFeedback = "总额已更新"
            state.configurationChanged([.codex], discard: true)
        }
        return true
    }

    private func saveOpenAIAdminKey() {
        let trimmedKey = openAIKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedKey.isEmpty {
            _ = applyOpenAIBudget(refresh: true)
            return
        }
        if !trimmedKey.hasPrefix("sk-admin-") || trimmedKey.count <= 9 || trimmedKey.contains(where: \.isWhitespace) {
            openAIFeedbackIsError = true
            openAIFeedback = "请使用 sk-admin- 开头的只读密钥"
            return
        }
        let previousBudget = state.settings.openAIMonthlyBudgetUSD
        guard applyOpenAIBudget(refresh: false) else { return }

        if KeychainStore.save(trimmedKey, for: .openaiAdminKey) {
            if state.settings.lastSpend?.scope != accountScope(trimmedKey) {
                state.settings.clearOpenAICalibration()
            }
            hasStoredOpenAIKey = true
            openAIKeyDraft = ""
            openAIFeedbackIsError = false
            openAIFeedback = "已保存"
            state.configurationChanged([.codex], discard: true)
        } else {
            openAIFeedbackIsError = true
            state.settings.openAIMonthlyBudgetUSD = previousBudget
            openAIFeedback = "钥匙串写入失败"
        }
    }

    private func applyOpenAICalibration() {
        let trimmed = openAICalibrateDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let actualRemaining = Double(trimmed), actualRemaining.isFinite, (0...state.settings.openAIMonthlyBudgetUSD).contains(actualRemaining) else {
            openAIFeedbackIsError = true
            openAIFeedback = "剩余金额必须在 0 和已保存的每月总额之间"
            return
        }
        guard let offset = state.settings.calibrateOpenAIRemainingUSD(actualRemaining) else {
            openAIFeedbackIsError = true
            openAIFeedback = "请先刷新一次账单后再对齐"
            return
        }
        openAICalibrateDraft = ""
        openAIFeedbackIsError = false
        openAIFeedback = String(format: "已对齐至 $%.2f（本周期抵扣 $%.2f，下周期自动清零）", actualRemaining, offset)
        state.configurationChanged([.codex], discard: true)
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

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.3.3"
    }

    private var bottomBar: some View {
        HStack(spacing: 4) {
            Text("Board \(appVersion)")
                .font(.system(size: 11.5))
                .foregroundStyle(.tertiary)

            Spacer()

            Button {
                state.triggerRefresh()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .symbolEffect(.rotate, options: .repeating, isActive: state.isRefreshing)
                    Text(state.isRefreshing ? "刷新中…" : "立即刷新")
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(state.isRefreshing ? .tertiary : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
            }
            .buttonStyle(SettingsHoverButtonStyle())
            .disabled(state.isRefreshing)

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Text("退出 Board")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(BoardPalette.low(for: colorScheme))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
            }
            .buttonStyle(SettingsHoverButtonStyle())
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
