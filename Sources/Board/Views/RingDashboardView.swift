import SwiftUI

struct RingDashboardView: View {
    let visibleProviders: [ProviderID]
    let pinnedProvider: ProviderID?
    let snapshots: [ProviderID: ProviderCardSnapshot]
    let threshold: Double
    let now: Date

    private enum LayoutRow: Identifiable {
        case full(ProviderID, highlighted: Bool)
        case pair(ProviderID, ProviderID)

        var id: String {
            switch self {
            case .full(let provider, let highlighted):
                return "full-\(provider.rawValue)-\(highlighted)"
            case .pair(let left, let right):
                return "pair-\(left.rawValue)-\(right.rawValue)"
            }
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(buildLayoutRows()) { layoutRow in
                switch layoutRow {
                case .full(let providerID, let highlighted):
                    RingFullWidthCard(
                        providerID: providerID,
                        snapshot: snapshots[providerID],
                        threshold: threshold,
                        now: now,
                        isHighlighted: highlighted
                    )
                case .pair(let leftID, let rightID):
                    HStack(alignment: .top, spacing: 10) {
                        RingHalfTileCard(
                            providerID: leftID,
                            snapshot: snapshots[leftID],
                            threshold: threshold,
                            now: now
                        )
                        RingHalfTileCard(
                            providerID: rightID,
                            snapshot: snapshots[rightID],
                            threshold: threshold,
                            now: now
                        )
                    }
                }
            }
        }
    }

    private func buildLayoutRows() -> [LayoutRow] {
        var rows: [LayoutRow] = []
        var consumed = Set<ProviderID>()

        // 1. 若在菜单栏关注了某个可见平台，优先独占第一行并微微高亮（不显示“已关注”文字）
        if let pinnedProvider, visibleProviders.contains(pinnedProvider) {
            rows.append(.full(pinnedProvider, highlighted: true))
            consumed.insert(pinnedProvider)
        }

        // 2. 其余平台按顺序自然排布：单窗口两两配对，多窗口/异常/落单自动走整宽饱满横卡
        let remaining = visibleProviders.filter { !consumed.contains($0) }
        for providerID in remaining {
            guard !consumed.contains(providerID) else { continue }
            consumed.insert(providerID)

            if isSingleWindowPairable(providerID) {
                if let partner = remaining.first(where: { !consumed.contains($0) && isSingleWindowPairable($0) }) {
                    consumed.insert(partner)
                    rows.append(.pair(providerID, partner))
                    continue
                }
            }
            rows.append(.full(providerID, highlighted: false))
        }

        return rows
    }

    private func isSingleWindowPairable(_ id: ProviderID) -> Bool {
        guard let snap = snapshots[id] else { return false }
        return snap.rows.count == 1 && snap.extraMetrics.isEmpty
    }
}

// MARK: - Full Width Ring Card (Antigravity 4-ring / Dual-pill / Balanced Single-window / Empty State)

private struct RingFullWidthCard: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    let isHighlighted: Bool

    @Environment(\.colorScheme) private var colorScheme

    private struct PoolSection: Identifiable {
        let id: String
        let title: String
        let rows: [QuotaRow]
    }

    private var cardBackground: Color {
        if isHighlighted {
            return colorScheme == .dark
                ? BoardPalette.accentDark.opacity(0.115)
                : Color.white.opacity(0.90)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.075)
            : Color.white.opacity(0.68)
    }

    private var cardBorder: Color {
        if isHighlighted {
            return BoardPalette.accent(for: colorScheme).opacity(colorScheme == .dark ? 0.42 : 0.44)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.065)
    }

    private var subCardBackground: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.04)
            : Color.black.opacity(0.032)
    }

    private var dividerColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.13)
            : Color.black.opacity(0.11)
    }

    private var planChipBackground: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.085)
            : Color.black.opacity(0.055)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 10)

            contentBody
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: isHighlighted ? 0.9 : 0.5)
        )
        .shadow(
            color: isHighlighted
                ? (colorScheme == .dark
                    ? BoardPalette.accentDark.opacity(0.10)
                    : Color.black.opacity(0.055))
                : .clear,
            radius: isHighlighted ? 6 : 0,
            x: 0,
            y: isHighlighted ? 2 : 0
        )
    }

    private var header: some View {
        HStack(spacing: 6) {
            ProviderIconView(providerID: providerID, size: 15)

            Text(providerID.displayName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                .lineLimit(1)

            if let plan = snapshot?.planTier, !plan.isEmpty {
                Text(plan)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                    .lineLimit(1)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(planChipBackground))
            }

            Spacer(minLength: 6)

            RingStatusBadge(snapshot: snapshot, now: now)
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        if let snapshot {
            if !snapshot.rows.isEmpty || !snapshot.extraMetrics.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    if let sections = multiPoolSections(for: snapshot.rows) {
                        multiPoolBody(sections: sections, isDimmed: snapshot.isDimmed)
                    } else if snapshot.rows.count == 2 {
                        dualPillBody(rows: snapshot.rows, isDimmed: snapshot.isDimmed)
                    } else if snapshot.rows.count == 1, let single = snapshot.rows.first {
                        balancedSingleBody(row: single, isDimmed: snapshot.isDimmed)
                    } else if !snapshot.rows.isEmpty {
                        fallbackMultiRowGrid(rows: snapshot.rows, isDimmed: snapshot.isDimmed)
                    }

                    if !snapshot.extraMetrics.isEmpty {
                        Rectangle()
                            .fill(dividerColor)
                            .frame(height: 0.5)

                        ForEach(snapshot.extraMetrics) { extra in
                            HStack {
                                Text(extra.label)
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                                Spacer()
                                Text(extra.valueText)
                                    .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                            }
                        }
                    }
                }
                .opacity(snapshot.isDimmed ? 0.56 : 1.0)
            } else {
                emptyHealthBody(for: snapshot)
            }
        } else {
            HStack {
                Text("正在读取额度…")
                    .font(.system(size: 12))
                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                Spacer()
            }
        }
    }

    // 1. 多分组双池四环（如 Antigravity 的默认池 | Claude / GPT）
    private func multiPoolBody(sections: [PoolSection], isDimmed: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                if index > 0 {
                    Rectangle()
                        .fill(dividerColor)
                        .frame(width: 0.5, height: 74)
                        .padding(.top, 21)
                }

                let poolColor = index == 0
                    ? BoardPalette.accent(for: colorScheme)
                    : BoardPalette.secondaryAccent(for: colorScheme)
                let hideDefaultGroupTitle = providerID == .antigravity
                    && section.title.caseInsensitiveCompare("Gemini") == .orderedSame

                VStack(spacing: 7) {
                    Text(hideDefaultGroupTitle ? " " : section.title)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                        .lineLimit(1)
                        .opacity(hideDefaultGroupTitle ? 0 : 1)
                        .accessibilityHidden(hideDefaultGroupTitle)

                    HStack(alignment: .top, spacing: 8) {
                        ForEach(section.rows) { row in
                            compactRingColumn(
                                row: row,
                                label: row.labelWithinGroup,
                                healthyColor: poolColor,
                                isDimmed: isDimmed
                            )
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func compactRingColumn(
        row: QuotaRow,
        label: String,
        healthyColor: Color,
        isDimmed: Bool
    ) -> some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let pct = Int(row.remainingPercent.rounded())
        let countdown = row.detailText ?? row.countdownText(now: now)
        let tooltip = row.resetAt.map { DurationFormatter.resetTimeTooltip(for: $0, now: now) } ?? ""

        return VStack(spacing: 4.5) {
            QuotaRingGauge(
                fraction: row.remainingPercent / 100.0,
                size: 46,
                lineWidth: 3.6,
                color: isLow ? BoardPalette.low(for: colorScheme) : healthyColor,
                isLow: isLow
            ) {
                RingPercentText(
                    percent: pct,
                    numberSize: 11.5,
                    percentSize: 8.5,
                    weight: .semibold,
                    color: isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.primaryText(for: colorScheme)
                )
            }

            VStack(spacing: 1) {
                Text(label)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                    .lineLimit(1)

                Text(countdown.isEmpty ? " " : countdown)
                    .font(.system(size: 10, weight: .regular).monospacedDigit())
                    .foregroundStyle(BoardPalette.tertiaryText(for: colorScheme))
                    .lineLimit(1)
                    .opacity(countdown.isEmpty ? 0 : 1)
                    .help(tooltip)
            }
        }
    }

    // 2. 双窗口双胶囊横卡（如 Cursor: Cursor Models | Other Models）
    private func dualPillBody(rows: [QuotaRow], isDimmed: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(rows) { row in
                let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
                let pct = Int(row.remainingPercent.rounded())
                let countdown = row.detailText ?? row.countdownText(now: now)
                let resetText: String = if let detail = row.detailText, !detail.isEmpty {
                    detail
                } else if countdown.isEmpty {
                    ""
                } else {
                    countdown == "待更新" ? countdown : "\(countdown) 后重置"
                }
                let tooltip = row.resetAt.map { DurationFormatter.resetTimeTooltip(for: $0, now: now) } ?? ""
                let displayLabel = (providerID == .antigravity && row.group?.caseInsensitiveCompare("Gemini") == .orderedSame)
                    ? row.labelWithinGroup
                    : row.label

                HStack(spacing: 7.5) {
                    QuotaRingGauge(
                        fraction: row.remainingPercent / 100.0,
                        size: 42,
                        lineWidth: 3.5,
                        color: isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.accent(for: colorScheme),
                        isLow: isLow
                    ) {
                        RingPercentText(
                            percent: pct,
                            numberSize: 10.5,
                            percentSize: 8,
                            weight: .semibold,
                            color: isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.primaryText(for: colorScheme)
                        )
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayLabel)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                            .truncationMode(.tail)

                        if !resetText.isEmpty {
                            Text(resetText)
                                .font(.system(size: 10, weight: .regular).monospacedDigit())
                                .foregroundStyle(BoardPalette.tertiaryText(for: colorScheme))
                                .lineLimit(1)
                                .minimumScaleFactor(0.9)
                                .help(tooltip)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(subCardBackground)
                )
            }
        }
    }

    // 3. 单窗口饱满横卡（左大环含周期 + 右侧「距离重置」与「重置时间」两块小卡）
    private func balancedSingleBody(row: QuotaRow, isDimmed: Bool) -> some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let remaining = Int(row.remainingPercent.rounded())
        let countdown = row.detailText ?? row.countdownText(now: now)
        let countdownValue = countdown.isEmpty ? "—" : countdown
        let resetAbsolute = row.resetAt.map { DurationFormatter.shortResetTimestamp(for: $0, now: now) }
            ?? "—"

        return HStack(spacing: 12) {
            QuotaRingGauge(
                fraction: row.remainingPercent / 100.0,
                size: 58,
                lineWidth: 4.5,
                color: isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.accent(for: colorScheme),
                isLow: isLow
            ) {
                VStack(spacing: 0.5) {
                    RingPercentText(
                        percent: remaining,
                        numberSize: 13.5,
                        percentSize: 9.5,
                        weight: .bold,
                        color: isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.primaryText(for: colorScheme)
                    )
                    Text(row.label)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(BoardPalette.tertiaryText(for: colorScheme))
                        .lineLimit(1)
                }
            }

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.detailText == nil ? "距离重置" : "剩余预算")
                        .font(.system(size: 10))
                        .foregroundStyle(BoardPalette.tertiaryText(for: colorScheme))
                        .lineLimit(1)
                    Text(countdownValue)
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                        .lineLimit(1)
                }
                .frame(width: 78, alignment: .leading)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(subCardBackground)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text("重置时间")
                        .font(.system(size: 10))
                        .foregroundStyle(BoardPalette.tertiaryText(for: colorScheme))
                        .lineLimit(1)
                    Text(resetAbsolute)
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                        .lineLimit(1)
                        .minimumScaleFactor(0.92)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 9)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(subCardBackground)
                )
            }
        }
    }

    // 4. 兜底：3+ 非分组窗口时使用自适应 2 列环网格
    private func fallbackMultiRowGrid(rows: [QuotaRow], isDimmed: Bool) -> some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            ForEach(rows) { row in
                compactRingColumn(
                    row: row,
                    label: row.label,
                    healthyColor: BoardPalette.accent(for: colorScheme),
                    isDimmed: isDimmed
                )
            }
        }
    }

    @ViewBuilder
    private func emptyHealthBody(for snapshot: ProviderCardSnapshot) -> some View {
        switch snapshot.health {
        case .warning(_, let detail), .unauthenticated(_, let detail):
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .live, .cached:
            Text("暂无可用额度数据")
                .font(.system(size: 12))
                .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
        }
    }

    private func multiPoolSections(for rows: [QuotaRow]) -> [PoolSection]? {
        var order: [String] = []
        var grouped: [String: [QuotaRow]] = [:]
        for row in rows {
            guard let group = row.group?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !group.isEmpty
            else {
                return nil
            }
            if grouped[group] == nil {
                order.append(group)
                grouped[group] = []
            }
            grouped[group]?.append(row)
        }
        guard order.count == 2 else { return nil }
        return order.map { PoolSection(id: $0, title: $0, rows: grouped[$0] ?? []) }
    }
}

// MARK: - Half-Width Ring Tile (Paired Single-Window Providers like Grok Bot & Codex)

private struct RingHalfTileCard: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date

    @Environment(\.colorScheme) private var colorScheme

    private var cardBackground: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.075)
            : Color.white.opacity(0.68)
    }

    private var cardBorder: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.065)
    }

    private var planChipBackground: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.085)
            : Color.black.opacity(0.055)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                ProviderIconView(providerID: providerID, size: 14)

                Text(providerID.displayName)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                    .lineLimit(1)

                if let plan = snapshot?.planTier, !plan.isEmpty {
                    Text(plan)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                        .lineLimit(1)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(planChipBackground))
                }

                Spacer(minLength: 2)
            }
            .padding(.bottom, 10)

            if let snapshot, let row = snapshot.rows.first {
                let isLow = !snapshot.isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
                let pct = Int(row.remainingPercent.rounded())
                let countdown = row.detailText ?? row.countdownText(now: now)
                let tooltip = row.resetAt.map { DurationFormatter.resetTimeTooltip(for: $0, now: now) } ?? ""

                VStack(spacing: 5.5) {
                    QuotaRingGauge(
                        fraction: row.remainingPercent / 100.0,
                        size: 54,
                        lineWidth: 4.2,
                        color: isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.accent(for: colorScheme),
                        isLow: isLow
                    ) {
                        RingPercentText(
                            percent: pct,
                            numberSize: 13.5,
                            percentSize: 9.5,
                            weight: .semibold,
                            color: isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.primaryText(for: colorScheme)
                        )
                    }

                    VStack(spacing: 1) {
                        Text(row.label)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                            .lineLimit(1)

                        Text(countdown.isEmpty ? " " : countdown)
                            .font(.system(size: 10, weight: .regular).monospacedDigit())
                            .foregroundStyle(BoardPalette.tertiaryText(for: colorScheme))
                            .lineLimit(1)
                            .opacity(countdown.isEmpty ? 0 : 1)
                            .help(tooltip)
                    }
                }
                .opacity(snapshot.isDimmed ? 0.56 : 1.0)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 11)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: 0.5)
        )
    }
}

// MARK: - Shared Ring & Status Badge

private struct RingPercentText: View {
    let percent: Int
    let numberSize: CGFloat
    let percentSize: CGFloat
    let weight: Font.Weight
    let color: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0.5) {
            Text("\(percent)")
                .font(.system(size: numberSize, weight: weight).monospacedDigit())
            Text("%")
                .font(.system(size: percentSize, weight: .medium))
                .opacity(0.75)
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }
}

private struct QuotaRingGauge<Center: View>: View {
    let fraction: Double
    let size: CGFloat
    let lineWidth: CGFloat
    let color: Color
    let isLow: Bool
    @ViewBuilder let center: () -> Center

    @Environment(\.colorScheme) private var colorScheme

    private var trackColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.13)
            : Color.black.opacity(0.085)
    }

    var body: some View {
        let clamped = max(0, min(1, fraction))
        let inset = lineWidth / 2
        ZStack {
            Circle()
                .stroke(trackColor, lineWidth: lineWidth)
                .padding(inset)

            if clamped >= 0.995 {
                Circle()
                    .stroke(color, lineWidth: lineWidth)
                    .padding(inset)
            } else if clamped > 0.005 {
                Circle()
                    .trim(from: 0, to: max(0.02, clamped))
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(inset)
            } else if isLow {
                // 0% 耗尽时在顶部 12 点位置留一个精致红点提示
                Circle()
                    .trim(from: 0, to: 0.001)
                    .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(inset)
            }

            center()
        }
        .frame(width: size, height: size)
    }
}

private struct RingStatusBadge: View {
    let snapshot: ProviderCardSnapshot?
    let now: Date

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if let snapshot {
            switch snapshot.health {
            case .live:
                EmptyView()
            case .cached(let reason):
                Text("\(reason) · \(DurationFormatter.relativeAge(since: snapshot.fetchedAt, now: now))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.065)))
            case .warning(let title, _), .unauthenticated(let title, _):
                let warn = BoardPalette.low(for: colorScheme)
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(warn)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(warn.opacity(0.12)))
            }
        } else {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.72)
        }
    }
}
