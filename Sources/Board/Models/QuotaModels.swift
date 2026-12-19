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

    init(
        id: String,
        label: String,
        remainingPercent: Double,
        resetAt: Date? = nil,
        resetFallbackText: String? = nil,
        group: String? = nil,
        detailText: String? = nil,
        isCompactStrip: Bool? = nil
    ) {
        self.id = id
        self.label = label
        self.remainingPercent = max(0, min(100, remainingPercent))
        self.resetAt = resetAt
        self.resetFallbackText = resetFallbackText
        self.group = group
        self.detailText = detailText
        self.isCompactStrip = isCompactStrip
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
