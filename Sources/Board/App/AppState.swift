import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    let settings: SettingsStore
    var screenHeight: CGFloat = 900
    private let cache: SnapshotCache
    private let providerFor: (ProviderID) -> any QuotaProvider
    private var lastAttempt: [ProviderID: Date] = [:]
    private var jobs: [ProviderID: Task<Void, Never>] = [:]
    private var expiryTask: Task<Void, Never>?

    var snapshots: [ProviderID: ProviderCardSnapshot] = [:]
    var isRefreshing: Bool = false
    var lastUpdatedAt: Date?
    var now: Date = Date()
    var isDraggingDashboardCard: Bool = false
    var cancelDashboardDragToken: Int = 0

    private var refreshLoopTask: Task<Void, Never>?
    private var clockTask: Task<Void, Never>?
    private var wakeRefreshTask: Task<Void, Never>?

    init(settings: SettingsStore = SettingsStore(), cache: SnapshotCache = .shared,
         providerFor: @escaping (ProviderID) -> any QuotaProvider = ProviderRegistry.provider,
         start: Bool = true) {
        self.settings = settings
        self.cache = cache
        self.providerFor = providerFor
        guard start else { return }
        Task {
            let cached = await cache.loadAll()
            for (id, snapshot) in cached where snapshots[id] == nil && lastAttempt[id] == nil {
                snapshots[id] = snapshot
            }
            updateTimestamp()
            await refreshAll()
            rescheduleBackgroundRefresh()
        }
    }

    struct MenuBarQuotaReadout: Equatable, Sendable {
        let providerID: ProviderID
        let rowLabel: String
        let percent: Int
        let isLow: Bool
        let isLowestMode: Bool
    }

    var hasLowQuota: Bool {
        let threshold = settings.lowQuotaThreshold
        return settings.visibleProviders.contains { id in
            snapshots[id]?.hasLowQuota(threshold: threshold) == true
        }
    }

    /// 菜单栏红点状态：当手动指定了菜单栏跟踪的厂家/窗口时，仅跟随该目标；否则跟随全局最低额度。
    var showsMenuBarAlertDot: Bool {
        switch settings.menuBarDisplayMode {
        case .specific:
            return menuBarQuotaReadout?.isLow == true
        case .lowest:
            return menuBarQuotaReadout?.isLow == true
        case .hidden:
            return hasLowQuota
        }
    }

    var menuBarQuotaReadout: MenuBarQuotaReadout? {
        Self.resolveMenuBarReadout(
            mode: settings.menuBarDisplayMode,
            snapshots: snapshots,
            visibleProviders: settings.visibleProviders,
            threshold: settings.lowQuotaThreshold, now: now
        )
    }

    /// 供菜单栏刻度环使用的实时剩余比例（0...1）：
    /// 开启菜单栏数字时与数字严格一致；关闭数字时自动反映所有可见平台中最低的剩余比例。
    var menuBarGaugeFraction: Double? {
        if let readout = menuBarQuotaReadout {
            return Double(readout.percent) / 100.0
        }
        guard case .hidden = settings.menuBarDisplayMode else { return nil }
        return Self.resolveMenuBarReadout(mode: .lowest, snapshots: snapshots,
            visibleProviders: settings.visibleProviders, threshold: settings.lowQuotaThreshold,
            now: now).map { Double($0.percent) / 100 }
    }

    static func resolveMenuBarReadout(
        mode: MenuBarDisplayMode,
        snapshots: [ProviderID: ProviderCardSnapshot],
        visibleProviders: [ProviderID],
        threshold: Double, now: Date = Date()
    ) -> MenuBarQuotaReadout? {
        switch mode {
        case .hidden:
            return nil
        case .lowest:
            var best: (provider: ProviderID, row: QuotaRow)?
            for id in visibleProviders {
                guard let snap = snapshots[id], case .live = snap.health else { continue }
                for row in snap.rows where row.isCurrent(at: now) {
                    if let current = best {
                        if row.remainingPercent < current.row.remainingPercent {
                            best = (id, row)
                        }
                    } else {
                        best = (id, row)
                    }
                }
            }
            guard let best else { return nil }
            return MenuBarQuotaReadout(
                providerID: best.provider,
                rowLabel: best.row.label,
                percent: Int(best.row.remainingPercent.rounded()),
                isLow: best.row.remainingPercent < threshold,
                isLowestMode: true
            )
        case .specific(let providerID, let rowID, let rowLabel):
            guard let snap = snapshots[providerID], case .live = snap.health else { return nil }
            let matchedRow = matchRow(in: snap.rows.filter { $0.isCurrent(at: now) }, rowID: rowID, rowLabel: rowLabel)
            guard let matchedRow else { return nil }
            return MenuBarQuotaReadout(
                providerID: providerID,
                rowLabel: matchedRow.label,
                percent: Int(matchedRow.remainingPercent.rounded()),
                isLow: !snap.isDimmed && matchedRow.remainingPercent < threshold,
                isLowestMode: false
            )
        }
    }

    private static func matchRow(in rows: [QuotaRow], rowID: String?, rowLabel: String?) -> QuotaRow? {
        if rowID == nil && rowLabel == nil {
            return rows.min(by: { $0.remainingPercent < $1.remainingPercent })
        }
        if let rowLabel {
            // 主窗口可能从 7d 变成 5h。保留用户选择的周期，不用其他窗口顶替。
            let matches = rows.filter { $0.label == rowLabel }
            if matches.count == 1 { return matches.first }
            return matches.first { $0.id == rowID }
        }
        return rows.first { $0.id == rowID }
    }

    private var targets: Set<ProviderID> {
        var ids = Set(settings.visibleProviders)
        if let pinned = settings.menuBarDisplayMode.selectedProvider { ids.insert(pinned) }
        return ids
    }

    private func updateTimestamp() {
        lastUpdatedAt = targets.compactMap { id -> Date? in
            guard let snapshot = snapshots[id] else { return nil }
            switch snapshot.health {
            case .live, .cached: return snapshot.fetchedAt
            case .warning, .unauthenticated: return nil
            }
        }.max()
    }

    func refreshAll() async {
        await refresh(targets)
    }

    private func refresh(_ ids: Set<ProviderID>) async {
        let tasks = ids.map { id -> Task<Void, Never> in
            if let job = jobs[id] { return job }
            let provider = providerFor(id)
            let cached = snapshots[id]
            isRefreshing = true
            let job = Task { @MainActor in
                guard !Task.isCancelled else { return }
                let result = await provider.fetch(cached: cached)
                // 配置变更时即使旧请求不响应取消，也不能回写旧额度。
                guard !Task.isCancelled else { return }
                now = Date()
                lastAttempt[id] = now
                snapshots[id] = result
                if id == .codex { settings.recordSpend(result.apiSpend) }
                updateTimestamp()
                scheduleExpiry()
                if case .live = result.health {
                    LowQuotaNotifier.shared.evaluate(snapshots: [id: result],
                        visibleProviders: settings.visibleProviders, threshold: settings.lowQuotaThreshold,
                        enabled: settings.lowQuotaNotificationsEnabled, now: now)
                }
                guard !Task.isCancelled else { return }
                jobs[id] = nil
                if jobs.isEmpty {
                    isRefreshing = false
                    let liveSnapshots = snapshots.values.filter {
                        if case .live = $0.health { return true }
                        return false
                    }
                    if !liveSnapshots.isEmpty {
                        await cache.saveBatch(Array(liveSnapshots))
                    }
                    await cache.saveDiagnostics(snapshots)
                }
            }
            jobs[id] = job
            return job
        }
        for task in tasks { await task.value }
    }

    // 关闭看板时也要让已到期的菜单栏数字失效，无需常驻倒计时。
    private func scheduleExpiry() {
        expiryTask?.cancel()
        let next = snapshots.values.flatMap(\.rows).compactMap(\.resetAt).filter { $0 > now }.min()
        guard let next else { return }
        expiryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(min(86400, max(0.1, next.timeIntervalSinceNow))))
            guard !Task.isCancelled, let self else { return }
            self.now = Date()
            self.scheduleExpiry()
        }
    }

    func configurationChanged(_ affected: Set<ProviderID>, discard: Bool = false) {
        for id in affected {
            jobs.removeValue(forKey: id)?.cancel()
            lastAttempt[id] = nil
            if discard {
                snapshots[id] = nil
                if id == .codex { settings.recordSpend(nil) }
            }
        }
        isRefreshing = !jobs.isEmpty
        updateTimestamp()
        Task {
            if discard { await cache.remove(affected) }
            await refresh(affected.intersection(targets))
        }
    }

    func triggerRefresh() {
        Task { await refreshAll() }
    }

    func setLowQuotaNotificationsEnabled(_ enabled: Bool) {
        settings.setLowQuotaNotificationsEnabled(enabled) { [weak self] in
            guard let self else { return }
            LowQuotaNotifier.shared.evaluate(
                snapshots: self.snapshots,
                visibleProviders: self.settings.visibleProviders,
                threshold: self.settings.lowQuotaThreshold,
                enabled: self.settings.lowQuotaNotificationsEnabled,
                now: Date()
            )
        }
    }

    func handlePopoverOpened() {
        let current = Date()
        now = current
        guard settings.refreshOnOpen else { return }
        let due = targets.filter { id in
            let elapsed = current.timeIntervalSince(lastAttempt[id] ?? .distantPast)
            if let snapshot = snapshots[id], case .live = snapshot.health,
               !snapshot.extraMetrics.contains(where: { $0.id == "codex-api-error" }) {
                return elapsed >= 20
            }
            return elapsed >= 120
        }
        if !due.isEmpty { Task { await refresh(due) } }
    }

    func handleSystemWake() {
        wakeRefreshTask?.cancel()
        wakeRefreshTask = Task { @MainActor [weak self] in
            // 休眠唤醒后稍等网络与本地服务恢复再静默刷新
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled, let self else { return }
            self.now = Date()
            await self.refreshAll()
            self.rescheduleBackgroundRefresh()
        }
    }

    func setClockActive(_ active: Bool) {
        if active {
            now = Date()
            guard clockTask == nil else { return }
            clockTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(30))
                    guard !Task.isCancelled, let self else { break }
                    self.now = Date()
                }
            }
        } else {
            clockTask?.cancel()
            clockTask = nil
        }
    }

    func rescheduleBackgroundRefresh() {
        refreshLoopTask?.cancel()
        refreshLoopTask = nil

        let seconds = settings.refreshInterval.rawValue
        guard seconds > 0 else { return }

        refreshLoopTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(seconds))
                guard !Task.isCancelled, let self else { break }
                await self.refreshAll()
            }
        }
    }
}
