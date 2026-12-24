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

    @Test func weeklyPaceByDay() {
        let now = Date(timeIntervalSince1970: 1_797_840_000)

        let day1 = QuotaRow(id: "w1", label: "7d", remainingPercent: 95, resetAt: now.addingTimeInterval(6 * 86400 + 6 * 3600))
        let p1 = day1.weeklyPace(now: now)
        #expect(p1?.dayIndex == 1)
        #expect(Int((p1?.expectedRemainingPercent ?? -1).rounded()) == 86)
        #expect(p1?.isBurningFast == false)

        let day2 = QuotaRow(id: "w2", label: "7d", remainingPercent: 82, resetAt: now.addingTimeInterval(5 * 86400 + 14 * 3600))
        let p2 = day2.weeklyPace(now: now)
        #expect(p2?.dayIndex == 2)
        #expect(Int((p2?.expectedRemainingPercent ?? -1).rounded()) == 71)
        #expect(p2?.isBurningFast == false)

        let day2Fast = QuotaRow(id: "w2f", label: "7d", remainingPercent: 60, resetAt: now.addingTimeInterval(5 * 86400 + 14 * 3600))
        #expect(day2Fast.weeklyPace(now: now)?.isBurningFast == true)

        let day7 = QuotaRow(id: "w7", label: "7d", remainingPercent: 12, resetAt: now.addingTimeInterval(12 * 3600))
        let p7 = day7.weeklyPace(now: now)
        #expect(p7?.dayIndex == 7)
        #expect(p7?.expectedRemainingPercent == 0)

        let short5h = QuotaRow(id: "s5", label: "5h", remainingPercent: 50, resetAt: now.addingTimeInterval(3 * 3600))
        #expect(short5h.weeklyPace(now: now) == nil)
    }

    @Test func monthlyCyclePace() {
        let now = Date(timeIntervalSince1970: 1_797_840_000)
        let cycleStart = now.addingTimeInterval(-6 * 86400 - 10 * 3600)
        let resetAt = cycleStart.addingTimeInterval(30 * 86400)

        let normal = QuotaRow(
            id: "cursor-auto",
            label: "Cursor Models",
            remainingPercent: 85,
            resetAt: resetAt,
            cycleStart: cycleStart
        )
        let pace = normal.weeklyPace(now: now)
        #expect(pace?.totalDays == 30)
        #expect(pace?.dayIndex == 7)
        #expect(Int((pace?.expectedRemainingPercent ?? -1).rounded()) == 77)
        #expect(pace?.isBurningFast == false)

        let fast = QuotaRow(
            id: "cursor-api",
            label: "Other Models",
            remainingPercent: 60,
            resetAt: resetAt,
            cycleStart: cycleStart
        )
        #expect(fast.weeklyPace(now: now)?.isBurningFast == true)

        let noCycleStart = QuotaRow(id: "cursor-old", label: "Cursor Models", remainingPercent: 80, resetAt: resetAt)
        #expect(noCycleStart.weeklyPace(now: now) == nil)
    }

    @Test func exhaustedResetCaption() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 10, minute: 0))!

        let sameDay = QuotaRow(id: "e0", label: "7d", remainingPercent: 0, resetAt: now.addingTimeInterval(5 * 3600 + 30 * 60))
        #expect(sameDay.exhaustedResetText(now: now) == "今天 15:30 重置")

        let tomorrow = QuotaRow(id: "e1", label: "7d", remainingPercent: 0, resetAt: now.addingTimeInterval(24 * 3600))
        #expect(tomorrow.exhaustedResetText(now: now) == "明天 10:00 重置")

        let nonZero = QuotaRow(id: "e2", label: "7d", remainingPercent: 12, resetAt: now.addingTimeInterval(5 * 3600))
        #expect(nonZero.exhaustedResetText(now: now) == nil)

        let expired = QuotaRow(id: "e3", label: "7d", remainingPercent: 0, resetAt: now.addingTimeInterval(-60))
        #expect(expired.exhaustedResetText(now: now) == nil)
    }
}
