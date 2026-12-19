import Foundation
import Testing
@testable import Board

func sample(_ rows: [QuotaRow], health: ProviderHealth = .live, id: ProviderID = .codex) -> ProviderCardSnapshot {
    ProviderCardSnapshot(providerID: id, planTier: nil, rows: rows, extraMetrics: [], sourceLabel: nil, fetchedAt: Date(), health: health)
}

@MainActor
struct BoardTests {
    let five = QuotaRow(id: "codex-primary", label: "5h", remainingPercent: 87)
    let week = QuotaRow(id: "codex-secondary", label: "7d", remainingPercent: 6)

    func readout(_ snapshot: ProviderCardSnapshot, id: String, label: String) -> AppState.MenuBarQuotaReadout? {
        AppState.resolveMenuBarReadout(mode: .specific(providerID: .codex, rowID: id, rowLabel: label),
                                      snapshots: [.codex: snapshot], visibleProviders: [.codex], threshold: 15)
    }

    @Test func changedPlan() {
        let value = readout(sample([five, week]), id: "codex-primary", label: "7d")
        #expect(value?.percent == 6)
        #expect(value?.isLow == true)
    }

    @Test func missingWindow() {
        #expect(readout(sample([five, week]), id: "codex-api-credit", label: "API") == nil)
        #expect(readout(sample([week], health: .cached(reason: "offline")), id: week.id, label: week.label) == nil)
    }

    @Test func expiredWindow() {
        let row = QuotaRow(id: "api", label: "API", remainingPercent: 4, resetAt: .distantPast)
        var sent = Set<String>()
        let alerts = LowQuotaNotifier.computeDeliveries(snapshots: [.codex: sample([row])], visibleProviders: [.codex], threshold: 15, sentKeys: &sent)
        #expect(alerts.isEmpty)
    }
}
