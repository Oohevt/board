import Foundation

enum ProviderID: String, CaseIterable, Codable, Identifiable, Sendable {
    case cursor
    case grokBot = "grok_bot"
    case codex
    case antigravity

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .cursor: "Cursor"
        case .grokBot: "Grok Bot"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        }
    }

    var defaultOrderIndex: Int {
        switch self {
        case .cursor: 0
        case .grokBot: 1
        case .codex: 2
        case .antigravity: 3
        }
    }

    var credentialHint: String {
        switch self {
        case .cursor: "本机 state.vscdb"
        case .grokBot: "Cursor 会话 / Grok Bot 本地"
        case .codex: "~/.codex/auth.json"
        case .antigravity: "桌面端 / agy CLI"
        }
    }
}

struct QuotaRow: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let label: String
    let remainingPercent: Double
    let resetAt: Date?
    let resetFallbackText: String?
    let group: String?
    let detailText: String?
    let isCompactStrip: Bool?
    let cycleStart: Date?

    init(
        id: String,
        label: String,
        remainingPercent: Double,
        resetAt: Date? = nil,
        resetFallbackText: String? = nil,
        group: String? = nil,
        detailText: String? = nil,
        isCompactStrip: Bool? = nil,
        cycleStart: Date? = nil
    ) {
        self.id = id
        self.label = label
        self.remainingPercent = max(0, min(100, remainingPercent))
        self.resetAt = resetAt
        self.resetFallbackText = resetFallbackText
        self.group = group
        self.detailText = detailText
        self.isCompactStrip = isCompactStrip
        self.cycleStart = cycleStart
    }

    var isSlimStrip: Bool {
        isCompactStrip == true
    }

    /// 当卡片按 group 分组展示时，去掉行标签里重复的分组前缀（如 "Gemini · 5h" -> "5h"）。
    var labelWithinGroup: String {
        guard let group, !group.isEmpty else { return label }
        let prefix = "\(group) · "
        if label.hasPrefix(prefix) {
            return String(label.dropFirst(prefix.count))
        }
        return label
    }

    func isCurrent(at now: Date) -> Bool {
        resetAt.map { $0 > now } ?? true
    }

    func countdownText(now: Date = Date()) -> String {
        if let resetAt {
            let interval = resetAt.timeIntervalSince(now)
            if interval <= 0 {
                return "待更新"
            }
            return DurationFormatter.compactCountdown(seconds: interval)
        }
        return resetFallbackText ?? ""
    }

    /// 针对 7d 周期窗口或带明确起止时间的计费周期（如 Cursor 按月额度）按天计算目标进度。
    func weeklyPace(now: Date = Date()) -> QuotaPace? {
        guard !isSlimStrip, let resetAt else {
            return nil
        }
        let daySeconds: TimeInterval = 24 * 3600
        let remainingSeconds = resetAt.timeIntervalSince(now)
        guard remainingSeconds > 0 else {
            return nil
        }

        let totalDays: Int
        if labelWithinGroup.caseInsensitiveCompare("7d") == .orderedSame {
            guard remainingSeconds <= 7 * daySeconds else { return nil }
            totalDays = 7
        } else if let cycleStart {
            let cycleSeconds = resetAt.timeIntervalSince(cycleStart)
            guard cycleSeconds >= 2 * daySeconds,
                  cycleSeconds <= 366 * daySeconds,
                  remainingSeconds <= cycleSeconds + daySeconds
            else {
                return nil
            }
            totalDays = max(2, Int((cycleSeconds / daySeconds).rounded()))
        } else {
            return nil
        }

        // 今天之后还剩几个整天（totalDays-1...0），对应当前处于第 1...totalDays 天
        let fullDaysAfterToday = min(totalDays - 1, max(0, Int(floor(remainingSeconds / daySeconds))))
        let dayIndex = totalDays - fullDaysAfterToday
        let expectedRemaining = (Double(fullDaysAfterToday) / Double(totalDays)) * 100.0
        let delta = remainingPercent - expectedRemaining
        let remainingDays = max(Double(fullDaysAfterToday) + 1.0, 1.0)
        let suggestedDaily = remainingPercent / remainingDays
        return QuotaPace(
            dayIndex: dayIndex,
            expectedRemainingPercent: expectedRemaining,
            deltaPercent: delta,
            suggestedDailyPercent: suggestedDaily,
            totalDays: totalDays
        )
    }

    func resetTooltip(now: Date = Date()) -> String {
        var parts: [String] = []
        if let resetAt {
            parts.append(DurationFormatter.resetTimeTooltip(for: resetAt, now: now))
        }
        if let pace = weeklyPace(now: now) {
            parts.append(pace.tooltipSummary)
        }
        return parts.joined(separator: " · ")
    }

    /// 仅在额度归零（0%）且存在未来重置时间时返回简短的「何时重置」文案，例如「周三 22:30 重置」。
    func exhaustedResetText(now: Date = Date()) -> String? {
        guard Int(remainingPercent.rounded()) <= 0,
              let resetAt,
              resetAt > now
        else {
            return nil
        }
        return "\(DurationFormatter.compactResetClock(for: resetAt, now: now)) 重置"
    }
}

struct QuotaPace: Equatable, Sendable {
    /// 当前处于周期的第几天（1...totalDays）
    let dayIndex: Int
    /// 按每天均匀推进，今天结束后理论上应剩余的百分比
    let expectedRemainingPercent: Double
    /// 实际剩余 - 今日应剩：正数表示今天还能用，负数表示已超前消耗
    let deltaPercent: Double
    /// 包含今天在内的剩余天数，日均建议消耗百分比
    let suggestedDailyPercent: Double
    /// 周期总天数（7d 窗口为 7，按月订阅为真实账期天数）
    var totalDays: Int = 7

    var showsGapBand: Bool {
        abs(deltaPercent) >= 3.0
    }

    var isBurningFast: Bool {
        deltaPercent < -3.0
    }

    var expectedFraction: Double {
        max(0, min(1, expectedRemainingPercent / 100.0))
    }

    var tooltipSummary: String {
        let expected = Int(expectedRemainingPercent.rounded())
        let delta = Int(deltaPercent.rounded())
        if dayIndex >= totalDays {
            return "第 \(totalDays) 天 · 最后一天，剩余 \(Int((expectedRemainingPercent + deltaPercent).rounded()))% 可用完"
        }
        if delta < -3 {
            let daily = max(1, Int(suggestedDailyPercent.rounded()))
            return "第 \(dayIndex) 天 · 今日应剩 \(expected)%（已超前 \(abs(delta))%，之后日均 ≤ \(daily)%）"
        }
        if delta > 3 {
            return "第 \(dayIndex) 天 · 今日应剩 \(expected)%（今天还能用约 \(delta)%）"
        }
        return "第 \(dayIndex) 天 · 今日应剩 \(expected)%（今天额度差不多用完了）"
    }
}

struct ExtraMetric: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let label: String
    let valueText: String
}

enum ProviderHealth: Codable, Equatable, Sendable {
    case live
    case cached(reason: String)
    case warning(title: String, detail: String)
    case unauthenticated(title: String, detail: String)
}

struct ProviderCardSnapshot: Codable, Equatable, Sendable {
    let providerID: ProviderID
    let planTier: String?
    var rows: [QuotaRow]
    let extraMetrics: [ExtraMetric]
    let sourceLabel: String?
    let fetchedAt: Date
    var health: ProviderHealth

    var accountScope: String?
    var apiSpend: APISpend?

    func cachedCopy(reason: String) -> Self {
        var copy = self
        copy.health = .cached(reason: reason)
        copy.apiSpend = nil
        copy.rows.removeAll { $0.isSlimStrip }
        return copy
    }

    var isDimmed: Bool {
        if case .cached = health { return true }
        return false
    }

    func hasLowQuota(threshold: Double) -> Bool {
        guard case .live = health else { return false }
        return rows.contains { $0.isCurrent(at: Date()) && $0.remainingPercent < threshold }
    }
}

enum DurationFormatter {
    static func compactCountdown(seconds: TimeInterval) -> String {
        let totalMinutes = max(1, Int(ceil(seconds / 60.0)))
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60

        if days > 0 {
            return hours > 0 ? "\(days)d \(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
        }
        return "\(minutes)m"
    }

    static func relativeAge(since date: Date, now: Date = Date()) -> String {
        let delta = max(0, now.timeIntervalSince(date))
        if delta < 60 {
            return "刚刚"
        }
        let minutes = Int(delta / 60)
        if minutes < 60 {
            return "\(minutes)m 前"
        }
        let hours = minutes / 60
        if hours < 24 {
            return "\(hours)h 前"
        }
        let days = hours / 24
        return "\(days)d 前"
    }

    static func windowLabel(seconds: Int) -> String {
        if seconds <= 0 { return "周期" }
        if seconds % 86400 == 0 {
            let days = seconds / 86400
            return "\(days)d"
        }
        if seconds % 3600 == 0 {
            let hours = seconds / 3600
            return "\(hours)h"
        }
        if seconds >= 86400 {
            return "\(Int(round(Double(seconds) / 86400.0)))d"
        }
        let hours = max(1, Int(round(Double(seconds) / 3600.0)))
        return "\(hours)h"
    }

    static func resetTimeTooltip(for date: Date, now: Date = Date()) -> String {
        "预计\(shortResetTimestamp(for: date, now: now))重置"
    }

    static func shortResetTimestamp(for date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let timeText = String(format: "%02d:%02d", hour, minute)
        if calendar.isDate(date, inSameDayAs: now) {
            return "今天 \(timeText)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow)
        {
            return "明天 \(timeText)"
        }
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(month)月\(day)日 \(timeText)"
    }

    /// 归零卡片内使用的简短重置时刻：今天/明天/周X/M/D + HH:mm
    static func compactResetClock(for date: Date, now: Date = Date()) -> String {
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: date)
        let minute = calendar.component(.minute, from: date)
        let timeText = String(format: "%02d:%02d", hour, minute)
        if calendar.isDate(date, inSameDayAs: now) {
            return "今天 \(timeText)"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow)
        {
            return "明天 \(timeText)"
        }
        let deltaDays = date.timeIntervalSince(now) / 86400.0
        if deltaDays < 6.5 {
            let weekdayIndex = calendar.component(.weekday, from: date) // 1 = Sun ... 7 = Sat
            let weekdays = ["", "周日", "周一", "周二", "周三", "周四", "周五", "周六"]
            if weekdayIndex >= 1 && weekdayIndex < weekdays.count {
                return "\(weekdays[weekdayIndex]) \(timeText)"
            }
        }
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(month)/\(day) \(timeText)"
    }
}

enum ISO8601Parser {
    private static let fractionalStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let standardStyle = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    static func parse(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let date = try? fractionalStyle.parse(trimmed) {
            return date
        }
        if let date = try? standardStyle.parse(trimmed) {
            return date
        }

        if let seconds = Double(trimmed), seconds > 1_000_000_000 {
            return Date(timeIntervalSince1970: seconds)
        }
        return nil
    }
}
