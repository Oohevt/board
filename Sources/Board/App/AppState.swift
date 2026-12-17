import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    let settings = SettingsStore()

    var snapshots: [ProviderID: ProviderCardSnapshot] = [:]
    var isRefreshing: Bool = false
    var lastUpdatedAt: Date?
    var now: Date = Date()
    var isDraggingDashboardCard: Bool = false
    var cancelDashboardDragToken: Int = 0

    private var refreshLoopTask: Task<Void, Never>?
    private var clockTask: Task<Void, Never>?
    private var activeRefreshTask: Task<Void, Never>?
    private var wakeRefreshTask: Task<Void, Never>?

    init() {
        Task {
            let cached = await SnapshotCache.shared.loadAll()
            self.snapshots = cached
            self.lastUpdatedAt = cached.values.map(\.fetchedAt).max()
            await self.refreshAll()
            self.rescheduleBackgroundRefresh()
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
            threshold: settings.lowQuotaThreshold
        )
    }

    /// 供菜单栏刻度环使用的实时剩余比例（0...1）：
    /// 开启菜单栏数字时与数字严格一致；关闭数字时自动反映所有可见平台中最低的剩余比例。
    var menuBarGaugeFraction: Double? {
        if let readout = menuBarQuotaReadout {
            return Double(readout.percent) / 100.0
        }
        var lowest: Double?
        for id in settings.visibleProviders {
            guard let snap = snapshots[id], !snap.isDimmed else { continue }
            for row in snap.rows {
                if let current = lowest {
                    lowest = min(current, row.remainingPercent)
                } else {
                    lowest = row.remainingPercent
                }
            }
        }
        return lowest.map { $0 / 100.0 }
    }

    static func resolveMenuBarReadout(
        mode: MenuBarDisplayMode,
        snapshots: [ProviderID: ProviderCardSnapshot],
        visibleProviders: [ProviderID],
        threshold: Double
    ) -> MenuBarQuotaReadout? {
        switch mode {
        case .hidden:
            return nil
        case .lowest:
            var best: (provider: ProviderID, row: QuotaRow)?
            for id in visibleProviders {
                guard let snap = snapshots[id], !snap.isDimmed else { continue }
                for row in snap.rows {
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
            guard let snap = snapshots[providerID], !snap.rows.isEmpty else { return nil }
            let matchedRow = matchRow(in: snap.rows, rowID: rowID, rowLabel: rowLabel)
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
        if let rowID, let exact = rows.first(where: { $0.id == rowID }) {
            return exact
        }
        if let rowLabel {
            let target = rowLabel.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !target.isEmpty {
                if let exactLabel = rows.first(where: { $0.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == target }) {
                    return exactLabel
                }
                if let partialLabel = rows.first(where: { $0.label.lowercased().contains(target) }) {
                    return partialLabel
                }
            }
        }
        return rows.min(by: { $0.remainingPercent < $1.remainingPercent })
    }

    func refreshAll() async {
        if let existing = activeRefreshTask {
            await existing.value
            return
        }

        isRefreshing = true
        var providersToFetch = settings.visibleProviders
        if let pinnedProvider = settings.menuBarDisplayMode.selectedProvider,
           !providersToFetch.contains(pinnedProvider)
        {
            providersToFetch.append(pinnedProvider)
        }
        let existingSnapshots = snapshots

        let task = Task { @MainActor in
            var liveSnapshots: [ProviderCardSnapshot] = []
            await withTaskGroup(of: (ProviderID, ProviderCardSnapshot).self) { group in
                for id in providersToFetch {
                    let provider = ProviderRegistry.provider(for: id)
                    let cached = existingSnapshots[id]
                    group.addTask {
                        let snapshot = await provider.fetch(cached: cached)
                        return (id, snapshot)
                    }
                }
                for await (id, snapshot) in group {
                    self.snapshots[id] = snapshot
                    if case .live = snapshot.health {
                        liveSnapshots.append(snapshot)
                    }
                }
            }
            if !liveSnapshots.isEmpty {
                await SnapshotCache.shared.saveBatch(liveSnapshots)
            }
            self.lastUpdatedAt = Date()
            self.now = Date()
            self.isRefreshing = false
            self.activeRefreshTask = nil
            LowQuotaNotifier.shared.evaluate(
                snapshots: self.snapshots,
                visibleProviders: self.settings.visibleProviders,
                threshold: self.settings.lowQuotaThreshold,
                enabled: self.settings.lowQuotaNotificationsEnabled,
                now: self.now
            )
            await SnapshotCache.shared.saveDiagnostics(self.snapshots)
        }

        activeRefreshTask = task
        await task.value
    }

    func triggerRefresh() {
        Task {
            await refreshAll()
        }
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
        guard !isRefreshing else { return }

        guard let lastUpdatedAt else {
            triggerRefresh()
            return
        }

        let elapsed = current.timeIntervalSince(lastUpdatedAt)
        if settings.refreshOnOpen && elapsed >= 20 {
            triggerRefresh()
            return
        }

        let visible = settings.visibleProviders

        let hasDegraded = visible.contains { id in
            guard let snap = snapshots[id] else { return true }
            switch snap.health {
            case .cached, .warning: return true
            case .live, .unauthenticated: return false
            }
        }
        let hasExpiredWindow = visible.contains { id in
            snapshots[id]?.rows.contains { row in
                if let resetAt = row.resetAt {
                    return resetAt <= current
                }
                return false
            } == true
        }

        if (hasDegraded || hasExpiredWindow) && elapsed >= 20 {
            triggerRefresh()
            return
        }

        let interval = TimeInterval(settings.refreshInterval.rawValue)
        if interval > 0 && elapsed >= interval {
            triggerRefresh()
        }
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
