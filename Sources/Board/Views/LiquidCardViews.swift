import SwiftUI

// MARK: - Palette & Tone System (Light & Dark)

enum LiquidTone {
    case sage
    case periwinkle
    case coral
    case mist

    func gradientColors(for scheme: ColorScheme) -> [Color] {
        switch (self, scheme) {
        case (.sage, .light):
            return [
                Color(red: 0.788, green: 0.925, blue: 0.878), // #C9ECE0
                Color(red: 0.690, green: 0.878, blue: 0.808)  // #B0E0CE
            ]
        case (.sage, .dark):
            return [
                Color(red: 0.220, green: 0.640, blue: 0.490).opacity(0.42),
                Color(red: 0.145, green: 0.490, blue: 0.375).opacity(0.30)
            ]
        case (.periwinkle, .light):
            return [
                Color(red: 0.875, green: 0.902, blue: 0.988), // #DFE6FC
                Color(red: 0.796, green: 0.835, blue: 0.969)  // #CBD5F7
            ]
        case (.periwinkle, .dark):
            return [
                Color(red: 0.450, green: 0.530, blue: 0.890).opacity(0.40),
                Color(red: 0.330, green: 0.400, blue: 0.750).opacity(0.28)
            ]
        case (.coral, .light):
            return [
                Color(red: 0.988, green: 0.835, blue: 0.804), // #FCD5CD
                Color(red: 0.973, green: 0.749, blue: 0.706)  // #F8BFB4
            ]
        case (.coral, .dark):
            return [
                Color(red: 0.960, green: 0.380, blue: 0.310).opacity(0.44),
                Color(red: 0.820, green: 0.250, blue: 0.210).opacity(0.30)
            ]
        case (.mist, .light):
            return [
                Color(red: 0.878, green: 0.910, blue: 0.925), // #E0E8EC
                Color(red: 0.812, green: 0.863, blue: 0.886)  // #CFDCE2
            ]
        case (.mist, .dark):
            return [
                Color(red: 0.600, green: 0.680, blue: 0.740).opacity(0.28),
                Color(red: 0.470, green: 0.550, blue: 0.610).opacity(0.18)
            ]
        @unknown default:
            return [Color.accentColor.opacity(0.25), Color.accentColor.opacity(0.18)]
        }
    }

    func numeralColor(for scheme: ColorScheme) -> Color {
        switch (self, scheme) {
        case (.sage, .light): Color(red: 0.071, green: 0.286, blue: 0.212) // #124936
        case (.sage, .dark): Color(red: 0.770, green: 0.960, blue: 0.885)
        case (.periwinkle, .light): Color(red: 0.153, green: 0.196, blue: 0.420) // #27326B
        case (.periwinkle, .dark): Color(red: 0.845, green: 0.885, blue: 1.000)
        case (.coral, .light): Color(red: 0.588, green: 0.133, blue: 0.063) // #962210
        case (.coral, .dark): Color(red: 1.000, green: 0.745, blue: 0.705)
        case (.mist, .light): Color(red: 0.227, green: 0.294, blue: 0.337) // #3A4B56
        case (.mist, .dark): Color.white.opacity(0.76)
        @unknown default: BoardPalette.primaryText(for: scheme)
        }
    }
}

enum LiquidPalette {
    static func cardFill(for scheme: ColorScheme, highlighted: Bool, hasLowQuota: Bool = false) -> Color {
        if highlighted {
            if hasLowQuota {
                return scheme == .dark
                    ? Color(red: 0.920, green: 0.340, blue: 0.280).opacity(0.085)
                    : Color.white.opacity(0.95)
            }
            return scheme == .dark
                ? Color(red: 0.220, green: 0.620, blue: 0.480).opacity(0.11)
                : Color.white.opacity(0.95)
        }
        return scheme == .dark
            ? Color.white.opacity(0.072)
            : Color.white.opacity(0.86)
    }

    static func cardBorder(for scheme: ColorScheme, highlighted: Bool, hasLowQuota: Bool = false) -> Color {
        if highlighted {
            if hasLowQuota {
                return scheme == .dark
                    ? Color(red: 0.960, green: 0.440, blue: 0.380).opacity(0.40)
                    : Color(red: 0.875, green: 0.294, blue: 0.200).opacity(0.32)
            }
            return scheme == .dark
                ? Color(red: 0.380, green: 0.800, blue: 0.650).opacity(0.34)
                : Color(red: 0.231, green: 0.620, blue: 0.482).opacity(0.34)
        }
        return scheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.055)
    }

    static func wellFill(for scheme: ColorScheme, isLow: Bool, isCached: Bool = false) -> Color {
        if isLow {
            return scheme == .dark
                ? Color(red: 0.950, green: 0.340, blue: 0.280).opacity(0.095)
                : Color(red: 0.965, green: 0.925, blue: 0.918) // #F6ECEA
        }
        if isCached {
            return scheme == .dark
                ? Color.white.opacity(0.044)
                : Color(red: 0.937, green: 0.949, blue: 0.957) // #EFF2F4
        }
        return scheme == .dark
            ? Color.white.opacity(0.058)
            : Color(red: 0.914, green: 0.933, blue: 0.949) // #E9EEF2
    }

    static func dashedCachedBorder(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.20)
            : Color(red: 0.353, green: 0.424, blue: 0.471).opacity(0.36)
    }

    static func alertBadgeFill(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color(red: 0.960, green: 0.380, blue: 0.310).opacity(0.22)
            : Color(red: 0.988, green: 0.835, blue: 0.804) // #FCD5CD
    }

    static func alertBadgeText(for scheme: ColorScheme) -> Color {
        LiquidTone.coral.numeralColor(for: scheme)
    }

    static func primaryInk(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.94)
            : Color(red: 0.086, green: 0.106, blue: 0.125) // #161B20
    }

    static func secondaryInk(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.66)
            : Color(red: 0.275, green: 0.322, blue: 0.369) // #46525E
    }

    static func tertiaryInk(for scheme: ColorScheme) -> Color {
        scheme == .dark
            ? Color.white.opacity(0.52)
            : Color(red: 0.357, green: 0.408, blue: 0.459) // #5B6875
    }

    static func subtleCaptionOnLiquid(for scheme: ColorScheme, isLow: Bool) -> Color {
        if isLow {
            return scheme == .dark
                ? Color(red: 1.0, green: 0.74, blue: 0.70).opacity(0.84)
                : Color(red: 0.588, green: 0.133, blue: 0.063).opacity(0.78)
        }
        return scheme == .dark
            ? Color.white.opacity(0.64)
            : Color(red: 0.086, green: 0.106, blue: 0.125).opacity(0.60)
    }
}

// MARK: - Full-Width Bento Card (4-Tank Multi-Pool / Full Dual / Sleek Single Bar / Fallback / Empty)

struct LiquidFullWidthCard: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    let isHighlighted: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        // 独立单窗口平台：极简通栏液态条（左：图标+名称+周期倒计时，右：大号圆体百分比）
        if let snapshot,
           snapshot.rows.count == 1,
           snapshot.extraMetrics.isEmpty,
           let single = snapshot.rows.first, !single.isSlimStrip
        {
            LiquidFullWidthSingleBrick(
                providerID: providerID,
                snapshot: snapshot,
                row: single,
                threshold: threshold,
                now: now,
                isHighlighted: isHighlighted
            )
        } else {
            let hasLowQuota = snapshot?.hasLowQuota(threshold: threshold) == true
            VStack(alignment: .leading, spacing: 0) {
                LiquidCardHeader(
                    providerID: providerID,
                    snapshot: snapshot,
                    threshold: threshold,
                    now: now,
                    compact: false
                )
                .padding(.bottom, 8)

                cardBody
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(LiquidPalette.cardFill(for: colorScheme, highlighted: isHighlighted, hasLowQuota: hasLowQuota))
                    .shadow(
                        color: isHighlighted
                            ? (colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055))
                            : (colorScheme == .dark ? .clear : Color.black.opacity(0.03)),
                        radius: isHighlighted ? 6 : 2,
                        x: 0,
                        y: isHighlighted ? 2 : 1
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(
                        LiquidPalette.cardBorder(for: colorScheme, highlighted: isHighlighted, hasLowQuota: hasLowQuota),
                        lineWidth: isHighlighted ? 0.9 : 0.5
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
    }

    @ViewBuilder
    private var cardBody: some View {
        if let snapshot {
            if !snapshot.rows.isEmpty || !snapshot.extraMetrics.isEmpty {
                let primaryRows = snapshot.rows.filter { !$0.isSlimStrip }
                let slimRows = snapshot.rows.filter { $0.isSlimStrip }
                VStack(alignment: .leading, spacing: 6.5) {
                    if let sections = LiquidPoolSection.extract(from: primaryRows) {
                        multiPoolTanks(sections: sections, isDimmed: snapshot.isDimmed)
                    } else if primaryRows.count == 2 {
                        fullDualTanks(rows: primaryRows, isDimmed: snapshot.isDimmed)
                    } else if primaryRows.count == 1, let single = primaryRows.first {
                        LiquidHorizontalTank(
                            label: single.label,
                            row: single,
                            threshold: threshold,
                            isDimmed: snapshot.isDimmed,
                            now: now,
                            height: slimRows.isEmpty ? 54 : 50
                        )
                    } else if !primaryRows.isEmpty {
                        fallbackTanksGrid(rows: primaryRows, isDimmed: snapshot.isDimmed)
                    }

                    if !slimRows.isEmpty {
                        VStack(spacing: 5) {
                            ForEach(slimRows) { row in
                                LiquidSlimStripTank(
                                    row: row,
                                    threshold: threshold,
                                    isDimmed: snapshot.isDimmed,
                                    now: now
                                )
                            }
                        }
                    }

                    if !snapshot.extraMetrics.isEmpty {
                        LiquidExtraMetricsView(metrics: snapshot.extraMetrics)
                    }
                }
            } else {
                LiquidEmptyHealthBody(snapshot: snapshot)
            }
        } else {
            HStack {
                Text("正在读取额度…")
                    .font(.system(size: 12))
                    .foregroundStyle(LiquidPalette.secondaryInk(for: colorScheme))
                Spacer()
            }
        }
    }

    private func multiPoolTanks(sections: [LiquidPoolSection], isDimmed: Bool) -> some View {
        HStack(alignment: .top, spacing: 9) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                let baseTone: LiquidTone = index == 0 ? .sage : .periwinkle
                let hideDefaultGroupTitle = providerID == .antigravity
                    && section.title.caseInsensitiveCompare("Gemini") == .orderedSame

                VStack(alignment: .leading, spacing: 5) {
                    Text(hideDefaultGroupTitle ? " " : section.title)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(LiquidPalette.tertiaryInk(for: colorScheme))
                        .lineLimit(1)
                        .padding(.leading, 2)
                        .opacity(hideDefaultGroupTitle ? 0 : 1)
                        .accessibilityHidden(hideDefaultGroupTitle)

                    HStack(spacing: 6) {
                        ForEach(section.rows) { row in
                            LiquidVerticalTank(
                                windowLabel: row.labelWithinGroup,
                                row: row,
                                healthyTone: baseTone,
                                threshold: threshold,
                                isDimmed: isDimmed,
                                now: now,
                                height: 108
                            )
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func fullDualTanks(rows: [QuotaRow], isDimmed: Bool) -> some View {
        let canPlaceSideBySide = rows.allSatisfy { $0.label.count <= 16 }
        return Group {
            if canPlaceSideBySide {
                HStack(spacing: 8) {
                    ForEach(rows) { row in
                        let displayLabel = (providerID == .antigravity && row.group?.caseInsensitiveCompare("Gemini") == .orderedSame)
                            ? row.labelWithinGroup
                            : row.label
                        LiquidDualTileTank(
                            label: displayLabel,
                            row: row,
                            threshold: threshold,
                            isDimmed: isDimmed,
                            now: now
                        )
                    }
                }
            } else {
                VStack(spacing: 7) {
                    ForEach(rows) { row in
                        LiquidHorizontalTank(
                            label: row.label,
                            row: row,
                            threshold: threshold,
                            isDimmed: isDimmed,
                            now: now,
                            height: 52
                        )
                    }
                }
            }
        }
    }

    private func fallbackTanksGrid(rows: [QuotaRow], isDimmed: Bool) -> some View {
        let columns = [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)]
        return LazyVGrid(columns: columns, spacing: 7) {
            ForEach(rows) { row in
                LiquidVerticalTank(
                    windowLabel: row.label,
                    row: row,
                    healthyTone: .sage,
                    threshold: threshold,
                    isDimmed: isDimmed,
                    now: now,
                    height: 92
                )
            }
        }
    }
}

// MARK: - Compact Dual Horizontal Tanks Card (58% Column of Bento Trio / Pair)

struct LiquidCompactDualCard: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    var isHighlighted: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let hasLowQuota = snapshot?.hasLowQuota(threshold: threshold) == true
        VStack(alignment: .leading, spacing: 0) {
            LiquidCardHeader(
                providerID: providerID,
                snapshot: snapshot,
                threshold: threshold,
                now: now,
                compact: true,
                showLowPill: false
            )
            .padding(.bottom, 7)

            if let snapshot, !snapshot.rows.isEmpty {
                let primaryRows = snapshot.rows.filter { !$0.isSlimStrip }
                let slimRows = snapshot.rows.filter { $0.isSlimStrip }
                VStack(spacing: 6) {
                    ForEach(primaryRows) { row in
                        LiquidHorizontalTank(
                            label: row.label,
                            row: row,
                            threshold: threshold,
                            isDimmed: snapshot.isDimmed,
                            now: now,
                            height: 52,
                            compact: true
                        )
                    }
                    ForEach(slimRows) { row in
                        LiquidSlimStripTank(
                            row: row,
                            threshold: threshold,
                            isDimmed: snapshot.isDimmed,
                            now: now,
                            compact: true
                        )
                    }
                }
                .frame(maxHeight: .infinity, alignment: .center)

                if !snapshot.extraMetrics.isEmpty {
                    LiquidExtraMetricsView(metrics: snapshot.extraMetrics)
                        .padding(.top, 7)
                }
            } else if let snapshot {
                LiquidEmptyHealthBody(snapshot: snapshot)
                Spacer(minLength: 0)
            } else {
                Text("正在读取额度…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(LiquidPalette.secondaryInk(for: colorScheme))
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(LiquidPalette.cardFill(for: colorScheme, highlighted: isHighlighted, hasLowQuota: hasLowQuota))
                .shadow(
                    color: isHighlighted
                        ? (colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055))
                        : (colorScheme == .dark ? .clear : Color.black.opacity(0.03)),
                    radius: isHighlighted ? 6 : 2,
                    x: 0,
                    y: isHighlighted ? 2 : 1
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(
                    LiquidPalette.cardBorder(for: colorScheme, highlighted: isHighlighted, hasLowQuota: hasLowQuota),
                    lineWidth: isHighlighted ? 0.9 : 0.5
                )
        )
        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
    }
}

// MARK: - Full-Bleed Fluid Brick Card (Stacked Bricks / 50:50 Pair / Upright Cell)

struct LiquidFluidBrickCard: View {
    enum FillAxis {
        case horizontal
        case vertical
    }

    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    let axis: FillAxis
    let minHeight: CGFloat
    var isHighlighted: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let row = snapshot?.rows.first
        let isDimmed = snapshot?.isDimmed ?? false
        let isLow = !isDimmed && (row.map { $0.isCurrent(at: now) && $0.remainingPercent < threshold } ?? false)
        let fraction = (row?.remainingPercent ?? 0) / 100.0
        let pct = Int((row?.remainingPercent ?? 0).rounded())
        let countdown = row?.countdownText(now: now) ?? ""
        let tooltip = brickTooltip(snapshot: snapshot, row: row)
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : .sage)
        let leftMeta = compactMetaLeft(snapshot: snapshot, row: row)

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                ProviderIconView(providerID: providerID, size: 13.5)

                Text(providerID.displayName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)

                Spacer(minLength: 2)
            }

            Spacer(minLength: 6)

            if row != nil {
                VStack(alignment: .leading, spacing: 2) {
                    LiquidPercentText(
                        percent: pct,
                        numberSize: axis == .vertical ? 27 : 23,
                        percentSize: 11.5,
                        color: tone.numeralColor(for: colorScheme)
                    )

                    HStack(spacing: 4) {
                        if !leftMeta.isEmpty {
                            Text(leftMeta)
                                .lineLimit(1)
                                .minimumScaleFactor(0.88)
                        }
                        Spacer(minLength: 2)
                        if !countdown.isEmpty {
                            Text(countdown)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                    }
                    .font(.system(size: 9.5, weight: .regular))
                    .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                }
            } else if let snapshot {
                LiquidEmptyHealthBody(snapshot: snapshot)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
        .background {
            LiquidSurfaceBackground(
                fraction: fraction,
                tone: tone,
                isLow: isLow,
                isCached: isDimmed,
                axis: axis == .vertical ? .vertical : .horizontal,
                cornerRadius: 17
            )
            .shadow(
                color: isHighlighted
                    ? (colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055))
                    : (colorScheme == .dark ? .clear : Color.black.opacity(0.03)),
                radius: isHighlighted ? 6 : 2,
                x: 0,
                y: isHighlighted ? 2 : 1
            )
        }
        .overlay {
            if isDimmed {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(
                        LiquidPalette.dashedCachedBorder(for: colorScheme),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            } else {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(
                        LiquidPalette.cardBorder(for: colorScheme, highlighted: isHighlighted, hasLowQuota: isLow),
                        lineWidth: isHighlighted ? 0.9 : 0.5
                    )
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        .help(tooltip)
    }

    private func compactMetaLeft(snapshot: ProviderCardSnapshot?, row: QuotaRow?) -> String {
        let win = row?.label ?? ""
        if let snapshot, case .cached = snapshot.health {
            return win.isEmpty ? "缓存" : "缓存 · \(win)"
        }
        return win
    }

    private func brickTooltip(snapshot: ProviderCardSnapshot?, row: QuotaRow?) -> String {
        var parts: [String] = []
        if let plan = snapshot?.planTier, !plan.isEmpty {
            parts.append("\(providerID.displayName) \(plan)")
        }
        if let resetAt = row?.resetAt {
            parts.append(DurationFormatter.resetTimeTooltip(for: resetAt, now: now))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Sleek Full-Width Single Liquid Bar (Minimal 3-Element Design)

private struct LiquidFullWidthSingleBrick: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot
    let row: QuotaRow
    let threshold: Double
    let now: Date
    let isHighlighted: Bool

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isDimmed = snapshot.isDimmed
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let fraction = row.remainingPercent / 100.0
        let pct = Int(row.remainingPercent.rounded())
        let countdown = row.countdownText(now: now)
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : .sage)
        let subline = compactSubline(countdown: countdown)
        let tooltip = buildTooltip()

        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    ProviderIconView(providerID: providerID, size: 15)

                    Text(providerID.displayName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                        .lineLimit(1)
                }

                if !subline.isEmpty {
                    Text(subline)
                        .font(.system(size: 10.5, weight: .regular).monospacedDigit())
                        .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            LiquidPercentText(
                percent: pct,
                numberSize: 26,
                percentSize: 12,
                color: tone.numeralColor(for: colorScheme)
            )
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .background {
            LiquidSurfaceBackground(
                fraction: fraction,
                tone: tone,
                isLow: isLow,
                isCached: isDimmed,
                axis: .horizontal,
                cornerRadius: 17
            )
            .shadow(
                color: isHighlighted
                    ? (colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.055))
                    : (colorScheme == .dark ? .clear : Color.black.opacity(0.03)),
                radius: isHighlighted ? 6 : 2,
                x: 0,
                y: isHighlighted ? 2 : 1
            )
        }
        .overlay {
            if isDimmed {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(
                        LiquidPalette.dashedCachedBorder(for: colorScheme),
                        style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                    )
            } else {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .strokeBorder(
                        LiquidPalette.cardBorder(for: colorScheme, highlighted: isHighlighted, hasLowQuota: isLow),
                        lineWidth: isHighlighted ? 0.9 : 0.5
                    )
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        .help(tooltip)
    }

    private func compactSubline(countdown: String) -> String {
        var parts: [String] = []
        if case .cached(let reason) = snapshot.health {
            parts.append(reason)
        }
        if !row.label.isEmpty {
            parts.append(row.label)
        }
        if !countdown.isEmpty {
            parts.append(countdown)
        }
        return parts.joined(separator: " · ")
    }

    private func buildTooltip() -> String {
        var parts: [String] = []
        if let plan = snapshot.planTier, !plan.isEmpty {
            parts.append("\(providerID.displayName) \(plan)")
        }
        if let resetAt = row.resetAt {
            parts.append(DurationFormatter.resetTimeTooltip(for: resetAt, now: now))
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Vertical & Horizontal Fluid Tanks (Zero Capsule Clutter)

private struct LiquidVerticalTank: View {
    let windowLabel: String
    let row: QuotaRow
    let healthyTone: LiquidTone
    let threshold: Double
    let isDimmed: Bool
    let now: Date
    var height: CGFloat = 108

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let fraction = row.remainingPercent / 100.0
        let pct = Int(row.remainingPercent.rounded())
        let countdown = row.countdownText(now: now)
        let tooltip = row.resetAt.map { DurationFormatter.resetTimeTooltip(for: $0, now: now) } ?? ""
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : healthyTone)

        VStack(spacing: 0) {
            Text(windowLabel)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(isLow ? tone.numeralColor(for: colorScheme) : LiquidPalette.secondaryInk(for: colorScheme))
                .lineLimit(1)

            Spacer(minLength: 4)

            VStack(spacing: 1.5) {
                LiquidPercentText(
                    percent: pct,
                    numberSize: 19,
                    percentSize: 10.5,
                    color: tone.numeralColor(for: colorScheme)
                )

                Text(countdown.isEmpty ? " " : countdown)
                    .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                    .lineLimit(1)
                    .opacity(countdown.isEmpty ? 0 : 1)
            }
            .padding(.bottom, fraction < 0.22 ? 8 : 0)
        }
        .padding(.horizontal, 5)
        .padding(.top, 9)
        .padding(.bottom, 9)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background {
            LiquidSurfaceBackground(
                fraction: fraction,
                tone: tone,
                isLow: isLow,
                isCached: isDimmed,
                axis: .vertical,
                cornerRadius: 13
            )
        }
        .help(tooltip)
    }
}

private struct LiquidHorizontalTank: View {
    let label: String
    let row: QuotaRow
    let threshold: Double
    let isDimmed: Bool
    let now: Date
    var height: CGFloat = 52
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let fraction = row.remainingPercent / 100.0
        let pct = Int(row.remainingPercent.rounded())
        let countdown = row.countdownText(now: now)
        let tooltip = row.resetAt.map { DurationFormatter.resetTimeTooltip(for: $0, now: now) } ?? ""
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : .sage)
        let numeralColor = tone.numeralColor(for: colorScheme)

        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: compact ? 11 : 11.5, weight: .medium))
                    .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                    .lineLimit(1)
                    .minimumScaleFactor(0.9)
                    .truncationMode(.tail)

                if !countdown.isEmpty {
                    Text(countdown)
                        .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                        .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            LiquidPercentText(
                percent: pct,
                numberSize: compact ? 17.5 : 18.5,
                percentSize: 10,
                color: numeralColor
            )
        }
        .padding(.horizontal, compact ? 9 : 11)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background {
            LiquidSurfaceBackground(
                fraction: fraction,
                tone: tone,
                isLow: isLow,
                isCached: isDimmed,
                axis: .horizontal,
                cornerRadius: 12.5
            )
        }
        .help(tooltip)
    }
}

private struct LiquidSlimStripTank: View {
    let row: QuotaRow
    let threshold: Double
    let isDimmed: Bool
    let now: Date
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let fraction = row.remainingPercent / 100.0
        let pct = Int(row.remainingPercent.rounded())
        let countdown = row.countdownText(now: now)
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : .periwinkle)
        let tooltip = buildTooltip()

        HStack(spacing: compact ? 5 : 6) {
            Text(row.label)
                .font(.system(size: compact ? 10 : 10.5, weight: .semibold))
                .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                .lineLimit(1)

            if let detail = row.detailText, !detail.isEmpty {
                Text(detail)
                    .font(.system(size: compact ? 9.5 : 10, weight: .regular).monospacedDigit())
                    .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            if !compact && !countdown.isEmpty {
                Text(countdown)
                    .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                    .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                    .lineLimit(1)
            }

            LiquidPercentText(
                percent: pct,
                numberSize: compact ? 11.5 : 12.5,
                percentSize: 8.5,
                color: tone.numeralColor(for: colorScheme)
            )
        }
        .padding(.horizontal, compact ? 8.5 : 10)
        .frame(maxWidth: .infinity)
        .frame(height: compact ? 25 : 27)
        .background {
            LiquidSurfaceBackground(
                fraction: fraction,
                tone: tone,
                isLow: isLow,
                isCached: isDimmed,
                axis: .horizontal,
                cornerRadius: 8.5
            )
        }
        .help(tooltip)
    }

    private func buildTooltip() -> String {
        var parts: [String] = [row.label]
        if let detail = row.detailText, !detail.isEmpty {
            parts.append("剩余 \(detail)")
        }
        if let resetAt = row.resetAt {
            parts.append(DurationFormatter.resetTimeTooltip(for: resetAt, now: now))
        }
        return parts.joined(separator: " · ")
    }
}

private struct LiquidDualTileTank: View {
    let label: String
    let row: QuotaRow
    let threshold: Double
    let isDimmed: Bool
    let now: Date

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let fraction = row.remainingPercent / 100.0
        let pct = Int(row.remainingPercent.rounded())
        let countdown = row.countdownText(now: now)
        let tooltip = row.resetAt.map { DurationFormatter.resetTimeTooltip(for: $0, now: now) } ?? ""
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : .sage)

        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                .lineLimit(1)
                .minimumScaleFactor(0.9)
                .truncationMode(.tail)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                LiquidPercentText(
                    percent: pct,
                    numberSize: 20,
                    percentSize: 10.5,
                    color: tone.numeralColor(for: colorScheme)
                )

                Spacer(minLength: 2)

                if !countdown.isEmpty {
                    Text(countdown)
                        .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                        .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                        .lineLimit(1)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 58)
        .background {
            LiquidSurfaceBackground(
                fraction: fraction,
                tone: tone,
                isLow: isLow,
                isCached: isDimmed,
                axis: .horizontal,
                cornerRadius: 13
            )
        }
        .help(tooltip)
    }
}

// MARK: - Core Liquid Surface Background (Container = Progress Gauge, Pure Fill)

private struct LiquidSurfaceBackground: View {
    enum Axis {
        case vertical
        case horizontal
    }

    let fraction: Double
    let tone: LiquidTone
    let isLow: Bool
    let isCached: Bool
    let axis: Axis
    let cornerRadius: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let clamped = max(0, min(1, fraction))
        let colors = tone.gradientColors(for: colorScheme)

        GeometryReader { geo in
            ZStack(alignment: axis == .vertical ? .bottom : .leading) {
                LiquidPalette.wellFill(for: colorScheme, isLow: isLow, isCached: isCached)

                if clamped > 0.005 || isLow {
                    if axis == .vertical {
                        let fillHeight = clamped <= 0.005
                            ? 4.0
                            : max(5.0, geo.size.height * clamped)
                        LinearGradient(
                            colors: colors,
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(width: geo.size.width, height: fillHeight)
                    } else {
                        let fillWidth = clamped <= 0.005
                            ? 4.0
                            : max(5.0, geo.size.width * clamped)
                        LinearGradient(
                            colors: colors.reversed(),
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: fillWidth, height: geo.size.height)
                    }
                }
            }
            .animation(.spring(response: 0.48, dampingFraction: 0.82), value: clamped)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// MARK: - Minimal Shared Header, Typography, Extra Metrics & Health States

private struct LiquidCardHeader: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    let compact: Bool
    var showLowPill: Bool = true

    @Environment(\.colorScheme) private var colorScheme

    private var headerTooltip: String {
        if let plan = snapshot?.planTier, !plan.isEmpty {
            return "\(providerID.displayName) · \(plan)"
        }
        return providerID.displayName
    }

    var body: some View {
        HStack(spacing: compact ? 5 : 6) {
            ProviderIconView(providerID: providerID, size: compact ? 13.5 : 15)

            Text(providerID.displayName)
                .font(.system(size: compact ? 12 : 13, weight: .semibold))
                .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                .lineLimit(1)

            Spacer(minLength: 4)

            trailingBadge
        }
        .help(headerTooltip)
    }

    @ViewBuilder
    private var trailingBadge: some View {
        if let snapshot {
            switch snapshot.health {
            case .live:
                if showLowPill,
                   let lowest = snapshot.rows
                    .filter({ $0.isCurrent(at: now) && $0.remainingPercent < threshold })
                    .min(by: { $0.remainingPercent < $1.remainingPercent })
                {
                    let label = compactLowLabel(for: lowest)
                    let pct = Int(lowest.remainingPercent.rounded())
                    Text("\(label) · \(pct)%")
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .foregroundStyle(LiquidPalette.alertBadgeText(for: colorScheme))
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(LiquidPalette.alertBadgeFill(for: colorScheme)))
                }
            case .cached(let reason):
                Text("\(reason) · \(DurationFormatter.relativeAge(since: snapshot.fetchedAt, now: now))")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(LiquidPalette.secondaryInk(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.065)))
            case .warning(let title, _), .unauthenticated(let title, _):
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(LiquidPalette.alertBadgeText(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(LiquidPalette.alertBadgeFill(for: colorScheme)))
            }
        } else {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.72)
        }
    }

    private func compactLowLabel(for row: QuotaRow) -> String {
        if let group = row.group, !group.isEmpty {
            let shortGroup: String
            if group.caseInsensitiveCompare("Claude / GPT") == .orderedSame {
                shortGroup = "Claude/GPT"
            } else if group.caseInsensitiveCompare("Gemini") == .orderedSame {
                shortGroup = "Gemini"
            } else {
                shortGroup = group
            }
            return "\(shortGroup) \(row.labelWithinGroup)"
        }
        return row.label
    }
}

private struct LiquidPercentText: View {
    let percent: Int
    let numberSize: CGFloat
    let percentSize: CGFloat
    let color: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0.5) {
            Text("\(percent)")
                .font(.system(size: numberSize, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText())
            Text("%")
                .font(.system(size: percentSize, weight: .semibold, design: .rounded))
                .opacity(0.72)
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct LiquidExtraMetricsView: View {
    let metrics: [ExtraMetric]
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 4) {
            ForEach(metrics) { extra in
                HStack(spacing: 6) {
                    Text(extra.label)
                        .font(.system(size: 10.5))
                        .foregroundStyle(LiquidPalette.tertiaryInk(for: colorScheme))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(extra.valueText)
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(LiquidPalette.secondaryInk(for: colorScheme))
                        .lineLimit(1)
                }
                .padding(.horizontal, 2)
            }
        }
    }
}

struct LiquidEmptyHealthBody: View {
    let snapshot: ProviderCardSnapshot
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        switch snapshot.health {
        case .warning(_, let detail), .unauthenticated(_, let detail):
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(LiquidPalette.secondaryInk(for: colorScheme))
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .live, .cached:
            Text("暂无可用额度数据")
                .font(.system(size: 11.5))
                .foregroundStyle(LiquidPalette.secondaryInk(for: colorScheme))
        }
    }
}
