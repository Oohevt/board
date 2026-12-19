import Testing
import Foundation
@testable import Board

private actor Probe: QuotaProvider {
    nonisolated let id: ProviderID
    private(set) var count = 0
    let fail: Bool
    init(_ id: ProviderID, fail: Bool = false) { self.id = id; self.fail = fail }
    func fetch(cached: ProviderCardSnapshot?) async -> ProviderCardSnapshot {
        count += 1
        let n = count
        if n == 1 { try? await Task.sleep(for: .milliseconds(60)) }
        if fail { return sample([], health: .warning(title: "failed", detail: ""), id: id) }
        return sample([QuotaRow(id: "test", label: "7d", remainingPercent: Double(n))], id: id)
    }
}

@MainActor
struct StateTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let defaults: UserDefaults
    let settings: SettingsStore
    let cache: SnapshotCache
    init() {
        defaults = UserDefaults(suiteName: dir.lastPathComponent)!
        settings = SettingsStore(defaults: defaults)
        settings.hiddenProviders = [.grokBot, .cursor, .antigravity]
        cache = SnapshotCache(directory: dir)
    }
    func clean() {
        defaults.removePersistentDomain(forName: dir.lastPathComponent)
        try? FileManager.default.removeItem(at: dir)
    }

    @Test func accountAndCycleCalibration() {
        defer { clean() }
        let a = APISpend(scope: "A", start: Date(), end: .distantFuture, amount: 50)
        settings.recordSpend(a)
        #expect(settings.calibrateOpenAIRemainingUSD(120) == nil)
        #expect(settings.calibrateOpenAIRemainingUSD(.infinity) == nil)
        #expect(settings.calibrateOpenAIRemainingUSD(80) == 30)
        #expect(SettingsStore.storedOpenAICostOffset(for: a, defaults: defaults) == 30)
        let b = APISpend(scope: "B", start: a.start, end: a.end, amount: 40)
        let next = APISpend(scope: "A", start: a.start.addingTimeInterval(86400), end: a.end, amount: 40)
        #expect(SettingsStore.storedOpenAICostOffset(for: b, defaults: defaults) == 0)
        #expect(SettingsStore.storedOpenAICostOffset(for: next, defaults: defaults) == 0)
        settings.recordSpend(b)
        #expect(!settings.hasActiveOpenAICalibration)
    }

    @Test func coldStartAndUnchangedCache() async throws {
        defer { clean() }
        let rows = [QuotaRow(id: "7d", label: "7d", remainingPercent: 10),
                    QuotaRow(id: "api", label: "API", remainingPercent: 3, isCompactStrip: true)]
        await cache.saveBatch([sample(rows)])
        let path = dir.appendingPathComponent("snapshots.json")
        let before = try Data(contentsOf: path)
        await cache.saveBatch([sample(rows)])
        #expect(try Data(contentsOf: path) == before)
        let disk = SnapshotCache(directory: dir)
        let restored = await disk.loadAll()[.codex]
        #expect(restored?.isDimmed == true)
        #expect(restored?.rows.count == 1)
        await disk.remove([.codex])
        #expect(await SnapshotCache(directory: dir).loadAll().isEmpty)
    }

    @Test func configurationDuringRefresh() async throws {
        defer { clean() }
        let codex = Probe(.codex)
        let cursor = Probe(.cursor)
        let app = AppState(settings: settings, cache: cache, providerFor: { $0 == .codex ? codex : cursor }, start: false)
        let first = Task { await app.refreshAll() }
        while await codex.count == 0 { await Task.yield() }
        settings.setVisible(.cursor, visible: true)
        app.configurationChanged([.codex, .cursor], discard: true)
        await first.value
        for _ in 0..<100 where app.snapshots.count < 2 || app.isRefreshing {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await codex.count == 2)
        #expect(await cursor.count == 1)
        #expect(app.snapshots[.codex]?.rows.first?.remainingPercent == 2)
        #expect(!app.isRefreshing)
    }

    @Test func manualModeAndFailure() async throws {
        defer { clean() }
        settings.refreshOnOpen = false
        settings.refreshInterval = .manual
        let provider = Probe(.codex, fail: true)
        let app = AppState(settings: settings, cache: cache, providerFor: { _ in provider }, start: false)
        await app.refreshAll()
        #expect(app.lastUpdatedAt == nil)
        app.handlePopoverOpened()
        try await Task.sleep(for: .milliseconds(20))
        #expect(await provider.count == 1)
    }

    @Test func mergeIdenticalRequests() async {
        defer { clean() }
        let provider = Probe(.codex)
        let app = AppState(settings: settings, cache: cache, providerFor: { _ in provider }, start: false)
        async let a: Void = app.refreshAll()
        async let b: Void = app.refreshAll()
        _ = await (a, b)
        #expect(await provider.count == 1)
        #expect(app.lastUpdatedAt != nil)
    }

    @Test func reachableDragTargets() {
        defer { clean() }
        let ids: [ProviderID] = [.cursor, .grokBot, .codex]
        let one = QuotaRow(id: "a", label: "5h", remainingPercent: 30)
        let two = QuotaRow(id: "b", label: "7d", remainingPercent: 10)
        let snapshots = [ProviderID.cursor: sample([one], id: .cursor), .grokBot: sample([two], id: .grokBot), .codex: sample([one, two])]
        let targets = LiquidLayoutEngine.buildSnapTargets(dragging: .codex, baseDraggableOrder: ids, startY: 0, snapshots: snapshots, measuredFrames: [:])
        var counts = [0, 0, 0]
        for y in 0...250 {
            for x in 0...336 {
                if let i = LiquidLayoutEngine.snapIndex(pointer: CGPoint(x: x, y: y), currentIdx: 2, snapTargets: targets) { counts[i] += 1 }
            }
        }
        #expect(counts.allSatisfy { $0 > 0 })
        #expect(counts.reduce(0, +) == 84587)
        print("Drag hit counts", counts)
    }

    @Test func lockedAndHiddenOrder() {
        defer { clean() }
        settings.hiddenProviders = [.antigravity]
        settings.applyVisibleOrder([.codex, .grokBot, .cursor])
        #expect(settings.providerOrder == [.codex, .grokBot, .cursor, .antigravity])
        let rows = LiquidLayoutEngine.buildRows(pinnedProvider: .codex, draggableOrder: [.grokBot, .cursor], snapshots: [:])
        #expect(rows.first?.id == "liquid-full-codex")
        #expect(SettingsStore(defaults: defaults).providerOrder == settings.providerOrder)
    }
}

extension StateTests {
    @Test func failedNotificationCanRetry() async {
        defer { clean() }
        let notifier = LowQuotaNotifier(defaults: defaults)
        var attempts = 0
        await notifier.submit("a") {
            attempts += 1
            await notifier.submit("a") { attempts += 1 }
            throw URLError(.timedOut)
        }
        await notifier.submit("a") { attempts += 1 }
        await notifier.submit("a") { attempts += 1 }
        let restored = LowQuotaNotifier(defaults: defaults)
        await restored.submit("a") { attempts += 1 }
        #expect(attempts == 2)
    }

    @Test func notificationsRespectAccounts() {
        defer { clean() }
        var snap = sample([QuotaRow(id: "7d", label: "7d", remainingPercent: 5)])
        var sent = Set<String>()
        func alerts(_ scope: String) -> Int {
            snap.accountScope = scope
            return LowQuotaNotifier.computeDeliveries(snapshots: [.codex: snap],
                visibleProviders: [.codex], threshold: 15, sentKeys: &sent).count
        }
        #expect(alerts("a") == 1)
        #expect(alerts("a") == 0)
        #expect(alerts("b") == 1)
        snap.health = .cached(reason: "test")
        #expect(alerts("c") == 0)
    }

    @Test func invalidShortcutRestoresPrevious() throws {
        defer { clean() }
        let manager = GlobalHotKeyManager()
        defer { manager.teardown() }
        let previous = HotKeyShortcut(keyCode: 79, modifiers: HotKeyShortcut.allowedCarbonModifiers)
        let invalid = HotKeyShortcut(keyCode: 0, modifiers: 0)
        try #require(manager.update(shortcut: previous, recording: false) == nil)
        #expect(manager.update(shortcut: previous, recording: true) == nil)
        #expect(manager.registeredShortcut == nil)
        #expect(manager.update(shortcut: invalid, recording: false) != nil)
        #expect(manager.registeredShortcut == previous)
    }
}
