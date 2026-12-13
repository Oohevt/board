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

    private var refreshLoopTask: Task<Void, Never>?
    private var clockTask: Task<Void, Never>?
    private var activeRefreshTask: Task<Void, Never>?

    init() {
        startClock()
        Task {
            let cached = await SnapshotCache.shared.loadAll()
            self.snapshots = cached
            self.lastUpdatedAt = cached.values.map(\.fetchedAt).max()
            await self.refreshAll()
            self.rescheduleBackgroundRefresh()
        }
    }

    var hasLowQuota: Bool {
        let threshold = settings.lowQuotaThreshold
        return settings.visibleProviders.contains { id in
            snapshots[id]?.hasLowQuota(threshold: threshold) == true
        }
    }

    func refreshAll() async {
        if let existing = activeRefreshTask {
            await existing.value
            return
        }

        isRefreshing = true
        let visible = settings.visibleProviders
        let existingSnapshots = snapshots

        let task = Task { @MainActor in
            await withTaskGroup(of: (ProviderID, ProviderCardSnapshot).self) { group in
                for id in visible {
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
                        await SnapshotCache.shared.save(snapshot)
                    }
                }
            }
            self.lastUpdatedAt = Date()
            self.now = Date()
            self.isRefreshing = false
            self.activeRefreshTask = nil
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

    private func startClock() {
        clockTask?.cancel()
        clockTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(30))
                guard !Task.isCancelled, let self else { break }
                self.now = Date()
            }
        }
    }
}
