import Foundation
import Observation
import ServiceManagement

enum DashboardLayoutStyle: String, CaseIterable, Codable, Identifiable, Sendable {
    case bars
    case rings
    case liquid

    var id: String { rawValue }

    var label: String {
        switch self {
        case .bars: "横条卡片"
        case .rings: "环形仪表"
        case .liquid: "液态蓄能"
        }
    }

    var subtitle: String {
        switch self {
        case .bars: "通栏进度条卡片，支持直接拖拽排序"
        case .rings: "关注平台置顶突出，其余按环形仪表排布"
        case .liquid: "关注平台置顶，充液积木可拖拽排布"
        }
    }
}

enum MenuBarDisplayMode: Codable, Equatable, Sendable {
    case hidden
    case lowest
    case specific(providerID: ProviderID, rowID: String?, rowLabel: String?)

    var selectedProvider: ProviderID? {
        if case .specific(let providerID, _, _) = self {
            return providerID
        }
        return nil
    }
}

enum RefreshIntervalOption: Int, CaseIterable, Identifiable {
    case twoMinutes = 120
    case fiveMinutes = 300
    case fifteenMinutes = 900
    case manual = 0

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .twoMinutes: "2m"
        case .fiveMinutes: "5m"
        case .fifteenMinutes: "15m"
        case .manual: "手动"
        }
    }
}

@MainActor
@Observable
final class SettingsStore {
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let providerOrder = "board.providerOrder"
        static let hiddenProviders = "board.hiddenProviders"
        static let refreshInterval = "board.refreshIntervalSeconds"
        static let refreshOnOpen = "board.refreshOnOpen"
        static let lowThreshold = "board.lowQuotaThreshold"
        static let toggleHotKey = "board.toggleHotKey"
        static let lowQuotaNotifications = "board.lowQuotaNotificationsEnabled"
        static let showLowestQuotaInMenuBar = "board.showLowestQuotaInMenuBar"
        static let menuBarDisplayMode = "board.menuBarDisplayMode"
        static let dashboardLayoutStyle = "board.dashboardLayoutStyle"
        static let openAIMonthlyBudgetUSD = "board.openAIMonthlyBudgetUSD"
        static let openAICostOffsetUSD = "board.openAICostOffsetUSD"
        static let openAICostOffsetCycleStart = "board.openAICostOffsetCycleStart"
        static let openAILastRawSpentUSD = "board.openAILastRawSpentUSD"
        static let openAILastCycleStart = "board.openAILastCycleStart"
    }

    var providerOrder: [ProviderID] {
        didSet {
            defaults.set(providerOrder.map(\.rawValue), forKey: Keys.providerOrder)
        }
    }

    var hiddenProviders: Set<ProviderID> {
        didSet {
            defaults.set(hiddenProviders.map(\.rawValue), forKey: Keys.hiddenProviders)
        }
    }

    var refreshInterval: RefreshIntervalOption {
        didSet {
            defaults.set(refreshInterval.rawValue, forKey: Keys.refreshInterval)
        }
    }

    var refreshOnOpen: Bool {
        didSet {
            defaults.set(refreshOnOpen, forKey: Keys.refreshOnOpen)
        }
    }

    var lowQuotaThreshold: Double {
        didSet {
            defaults.set(lowQuotaThreshold, forKey: Keys.lowThreshold)
        }
    }

    var toggleHotKey: HotKeyShortcut? {
        didSet {
            if let toggleHotKey, let data = try? JSONEncoder().encode(toggleHotKey) {
                defaults.set(data, forKey: Keys.toggleHotKey)
            } else {
                defaults.removeObject(forKey: Keys.toggleHotKey)
            }
        }
    }

    var isRecordingHotKey: Bool = false
    var hotKeyError: String?

    var lowQuotaNotificationsEnabled: Bool {
        didSet {
            defaults.set(lowQuotaNotificationsEnabled, forKey: Keys.lowQuotaNotifications)
        }
    }
    var notificationPermissionError: String?

    var menuBarDisplayMode: MenuBarDisplayMode {
        didSet {
            if let data = try? JSONEncoder().encode(menuBarDisplayMode) {
                defaults.set(data, forKey: Keys.menuBarDisplayMode)
            }
        }
    }

    var dashboardLayoutStyle: DashboardLayoutStyle {
        didSet {
            defaults.set(dashboardLayoutStyle.rawValue, forKey: Keys.dashboardLayoutStyle)
        }
    }

    var openAIMonthlyBudgetUSD: Double {
        didSet {
            let clamped = max(1, openAIMonthlyBudgetUSD)
            if clamped != openAIMonthlyBudgetUSD {
                openAIMonthlyBudgetUSD = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.openAIMonthlyBudgetUSD)
        }
    }

    nonisolated static var storedOpenAIMonthlyBudgetUSD: Double {
        let value = UserDefaults.standard.double(forKey: "board.openAIMonthlyBudgetUSD")
        return value > 0 ? value : 100
    }

    var openAICostOffsetUSD: Double {
        didSet {
            defaults.set(openAICostOffsetUSD, forKey: Keys.openAICostOffsetUSD)
        }
    }

    var openAICostOffsetCycleStart: Double {
        didSet {
            defaults.set(openAICostOffsetCycleStart, forKey: Keys.openAICostOffsetCycleStart)
        }
    }

    var hasActiveOpenAICalibration: Bool {
        abs(openAICostOffsetUSD) > 0.001 && openAICostOffsetCycleStart > 0
    }

    nonisolated static func recordOpenAIRawCost(spentUSD: Double, cycleStart: Date) {
        let ud = UserDefaults.standard
        ud.set(spentUSD, forKey: "board.openAILastRawSpentUSD")
        ud.set(cycleStart.timeIntervalSince1970, forKey: "board.openAILastCycleStart")
    }

    /// 返回当前计费周期内有效的抵扣差额；进入新周期后自动失效。
    nonisolated static func storedOpenAICostOffset(for cycleStart: Date) -> Double {
        let ud = UserDefaults.standard
        let savedStart = ud.double(forKey: "board.openAICostOffsetCycleStart")
        guard savedStart > 0, abs(savedStart - cycleStart.timeIntervalSince1970) <= 3600 else {
            return 0
        }
        return ud.double(forKey: "board.openAICostOffsetUSD")
    }

    func calibrateOpenAIRemainingUSD(_ actualRemainingUSD: Double) -> Double? {
        let ud = UserDefaults.standard
        let lastCycleStart = ud.double(forKey: Keys.openAILastCycleStart)
        guard lastCycleStart > 0 else { return nil }
        let lastRawSpent = ud.double(forKey: Keys.openAILastRawSpentUSD)
        let actualSpent = openAIMonthlyBudgetUSD - actualRemainingUSD
        let offset = ((lastRawSpent - actualSpent) * 100).rounded() / 100
        openAICostOffsetUSD = offset
        openAICostOffsetCycleStart = lastCycleStart
        return offset
    }

    func clearOpenAICalibration() {
        openAICostOffsetUSD = 0
        openAICostOffsetCycleStart = 0
    }

    var launchAtLogin: Bool = false
    var launchAtLoginError: String?

    init() {
        let savedOrder = (defaults.stringArray(forKey: Keys.providerOrder) ?? [])
            .compactMap(ProviderID.init(rawValue:))
        var merged = savedOrder
        for id in ProviderID.allCases where !merged.contains(id) {
            merged.append(id)
        }
        self.providerOrder = merged

        let savedHidden = (defaults.stringArray(forKey: Keys.hiddenProviders) ?? [])
            .compactMap(ProviderID.init(rawValue:))
        self.hiddenProviders = Set(savedHidden)

        if defaults.object(forKey: Keys.refreshInterval) != nil,
           let option = RefreshIntervalOption(rawValue: defaults.integer(forKey: Keys.refreshInterval))
        {
            self.refreshInterval = option
        } else {
            self.refreshInterval = .fiveMinutes
        }

        if defaults.object(forKey: Keys.refreshOnOpen) != nil {
            self.refreshOnOpen = defaults.bool(forKey: Keys.refreshOnOpen)
        } else {
            self.refreshOnOpen = true
        }

        let savedThreshold = defaults.double(forKey: Keys.lowThreshold)
        self.lowQuotaThreshold = savedThreshold > 0 ? savedThreshold : 15

        if let data = defaults.data(forKey: Keys.toggleHotKey),
           let decoded = try? JSONDecoder().decode(HotKeyShortcut.self, from: data),
           decoded.isValid
        {
            self.toggleHotKey = decoded
        } else {
            self.toggleHotKey = nil
        }

        self.lowQuotaNotificationsEnabled = defaults.bool(forKey: Keys.lowQuotaNotifications)
        if let data = defaults.data(forKey: Keys.menuBarDisplayMode),
           let decoded = try? JSONDecoder().decode(MenuBarDisplayMode.self, from: data)
        {
            self.menuBarDisplayMode = decoded
        } else if defaults.bool(forKey: Keys.showLowestQuotaInMenuBar) {
            self.menuBarDisplayMode = .lowest
        } else {
            self.menuBarDisplayMode = .hidden
        }
        if let rawStyle = defaults.string(forKey: Keys.dashboardLayoutStyle),
           let style = DashboardLayoutStyle(rawValue: rawStyle)
        {
            self.dashboardLayoutStyle = style
        } else {
            // 默认切换到最新设计的环形仪表，用户可随时在设置中切回横条卡片
            self.dashboardLayoutStyle = .rings
        }
        let savedBudget = defaults.double(forKey: Keys.openAIMonthlyBudgetUSD)
        self.openAIMonthlyBudgetUSD = savedBudget > 0 ? savedBudget : 100
        self.openAICostOffsetUSD = defaults.double(forKey: Keys.openAICostOffsetUSD)
        self.openAICostOffsetCycleStart = defaults.double(forKey: Keys.openAICostOffsetCycleStart)
        self.launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var visibleProviders: [ProviderID] {
        providerOrder.filter { !hiddenProviders.contains($0) }
    }

    func isVisible(_ id: ProviderID) -> Bool {
        !hiddenProviders.contains(id)
    }

    func setVisible(_ id: ProviderID, visible: Bool) {
        if visible {
            hiddenProviders.remove(id)
        } else {
            hiddenProviders.insert(id)
        }
    }

    func moveProviderUp(_ id: ProviderID) {
        guard let idx = providerOrder.firstIndex(of: id), idx > 0 else { return }
        providerOrder.swapAt(idx, idx - 1)
    }

    func moveProviderDown(_ id: ProviderID) {
        guard let idx = providerOrder.firstIndex(of: id), idx < providerOrder.count - 1 else { return }
        providerOrder.swapAt(idx, idx + 1)
    }

    func moveVisibleProvider(_ id: ProviderID, toVisibleIndex destination: Int) {
        let visible = visibleProviders
        guard let sourceIndex = visible.firstIndex(of: id), visible.count > 1 else { return }
        let clampedDestination = max(0, min(destination, visible.count - 1))
        guard sourceIndex != clampedDestination else { return }

        var reorderedVisible = visible
        reorderedVisible.remove(at: sourceIndex)
        reorderedVisible.insert(id, at: clampedDestination)

        var next = providerOrder
        var visibleCursor = 0
        for index in next.indices where !hiddenProviders.contains(next[index]) {
            next[index] = reorderedVisible[visibleCursor]
            visibleCursor += 1
        }
        providerOrder = next
    }

    func applyVisibleOrder(_ reorderedVisible: [ProviderID]) {
        let currentVisible = visibleProviders
        guard reorderedVisible.count == currentVisible.count,
              Set(reorderedVisible) == Set(currentVisible),
              reorderedVisible != currentVisible
        else {
            return
        }
        var next = providerOrder
        var visibleCursor = 0
        for index in next.indices where !hiddenProviders.contains(next[index]) {
            next[index] = reorderedVisible[visibleCursor]
            visibleCursor += 1
        }
        providerOrder = next
    }

    func setLowQuotaNotificationsEnabled(_ enabled: Bool, onGranted: (@MainActor () -> Void)? = nil) {
        notificationPermissionError = nil
        if !enabled {
            lowQuotaNotificationsEnabled = false
            return
        }

        Task { @MainActor in
            let result = await LowQuotaNotifier.shared.requestPermissionIfNeeded()
            switch result {
            case .granted:
                self.lowQuotaNotificationsEnabled = true
                self.notificationPermissionError = nil
                onGranted?()
            case .denied(let message), .unavailable(let message):
                self.lowQuotaNotificationsEnabled = false
                self.notificationPermissionError = message
            }
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = SMAppService.mainApp.status == .enabled
        } catch {
            launchAtLogin = SMAppService.mainApp.status == .enabled
            launchAtLoginError = "打包为 .app 后即可启用开机自启"
        }
    }
}
