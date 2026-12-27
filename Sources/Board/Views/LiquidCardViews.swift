import SwiftUI

extension EnvironmentValues {
    @Entry var liquidGlassStyle: LiquidGlassStyle = .regular
}

// MARK: - Translucent Glass-Inset Card & Pace Chip Modifiers
// 外层弹窗已使用原生 NSGlassEffectView；内层卡片采用通透玻璃内衬 + 镜面高光描边，
// 避免在 NSGlassEffectView 内部二次嵌套 .glassEffect(.regular) 导致浅色模式下发灰浑浊。

private struct LiquidGlassCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let highlighted: Bool
    let hasLowQuota: Bool
    let isDimmed: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.liquidGlassStyle) private var glassStyle

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(
                shape
                    .fill(
                        LiquidPalette.cardFill(
                            for: colorScheme,
                            glassStyle: glassStyle,
                            highlighted: highlighted,
                            hasLowQuota: hasLowQuota
                        )
                    )
                    .shadow(
                        color: highlighted
                            ? (colorScheme == .dark ? Color.black.opacity(0.24) : Color.black.opacity(0.075))
                            : (colorScheme == .dark ? Color.black.opacity(0.14) : Color.black.opacity(0.055)),
                        radius: highlighted ? 7 : 3.5,
                        x: 0,
                        y: highlighted ? 2.5 : 1.5
                    )
            )
            .overlay {
                if isDimmed {
                    shape
                        .strokeBorder(
                            LiquidPalette.dashedCachedBorder(for: colorScheme),
                            style: StrokeStyle(lineWidth: 1, dash: [4, 3])
                        )
                } else if highlighted || hasLowQuota {
                    shape
                        .strokeBorder(
                            LiquidPalette.cardBorder(
                                for: colorScheme,
                                highlighted: highlighted,
                                hasLowQuota: hasLowQuota
                            ),
                            lineWidth: highlighted ? 0.95 : 0.75
                        )
                } else {
                    shape
                        .strokeBorder(specularRimGradient, lineWidth: 0.7)
                }
            }
    }

    private var specularRimGradient: LinearGradient {
        if colorScheme == .dark {
            return LinearGradient(
                colors: [
                    Color.white.opacity(glassStyle == .clear ? 0.24 : 0.18),
                    Color.white.opacity(0.07),
                    Color.white.opacity(0.11)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
        // 浅色模式在纯白窗口前需要轻微冷灰发丝描边，避免白卡与白玻璃融成一片
        return LinearGradient(
            colors: [
                Color.black.opacity(glassStyle == .clear ? 0.10 : 0.08),
                Color.black.opacity(glassStyle == .clear ? 0.08 : 0.07),
                Color.black.opacity(glassStyle == .clear ? 0.12 : 0.10)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

private struct LiquidGlassPaceChipModifier: ViewModifier {
    let isBurningFast: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.liquidGlassStyle) private var glassStyle

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 4.5, style: .continuous)
        let chipBackground: Color = {
            if isBurningFast {
                return colorScheme == .dark
                    ? Color(red: 0.16, green: 0.12, blue: 0.06).opacity(0.70)
                    : Color(red: 1.0, green: 0.97, blue: 0.90).opacity(0.90)
            }
            return colorScheme == .dark
                ? Color.black.opacity(glassStyle == .clear ? 0.44 : 0.52)
                : Color.white.opacity(glassStyle == .clear ? 0.78 : 0.88)
        }()
        let chipBorder: Color = colorScheme == .dark
            ? Color.white.opacity(0.18)
            : Color.white.opacity(0.85)
        content
            .background(
                shape
                    .fill(chipBackground)
                    .overlay(
                        shape.strokeBorder(chipBorder, lineWidth: 0.5)
                    )
            )
    }
}

extension View {
    func liquidGlassCard(
        cornerRadius: CGFloat = 17,
        highlighted: Bool = false,
        hasLowQuota: Bool = false,
        isDimmed: Bool = false
    ) -> some View {
        modifier(
            LiquidGlassCardModifier(
                cornerRadius: cornerRadius,
                highlighted: highlighted,
                hasLowQuota: hasLowQuota,
                isDimmed: isDimmed
            )
        )
    }

    func liquidGlassPaceChip(isBurningFast: Bool) -> some View {
        modifier(LiquidGlassPaceChipModifier(isBurningFast: isBurningFast))
    }
}

// MARK: - Palette & Tone System (Light & Dark)

enum LiquidTone {
    case sage
    case periwinkle
    case coral
    case mist

    func gradientColors(for scheme: ColorScheme, glassStyle: LiquidGlassStyle = .regular) -> [Color] {
        let lightAlpha: (Double, Double) = {
            switch glassStyle {
            case .clear: (0.56, 0.42)
            case .regular: (0.76, 0.64)
            case .tinted: (0.94, 0.86)
            }
        }()
        let darkScale: Double = {
            switch glassStyle {
            case .clear: 0.80
            case .regular: 1.00
            case .tinted: 1.24
            }
        }()

        switch (self, scheme) {
        case (.sage, .light):
            return [
                Color(red: 0.640, green: 0.895, blue: 0.815).opacity(lightAlpha.0),
                Color(red: 0.530, green: 0.835, blue: 0.740).opacity(lightAlpha.1)
            ]
        case (.sage, .dark):
            return [
                Color(red: 0.220, green: 0.660, blue: 0.505).opacity(min(0.62, 0.42 * darkScale)),
                Color(red: 0.145, green: 0.500, blue: 0.385).opacity(min(0.48, 0.30 * darkScale))
            ]
        case (.periwinkle, .light):
            return [
                Color(red: 0.780, green: 0.835, blue: 0.985).opacity(lightAlpha.0),
                Color(red: 0.680, green: 0.750, blue: 0.965).opacity(lightAlpha.1)
            ]
        case (.periwinkle, .dark):
            return [
                Color(red: 0.460, green: 0.545, blue: 0.910).opacity(min(0.60, 0.40 * darkScale)),
                Color(red: 0.340, green: 0.415, blue: 0.770).opacity(min(0.45, 0.28 * darkScale))
            ]
        case (.coral, .light):
            return [
                Color(red: 0.985, green: 0.755, blue: 0.715).opacity(lightAlpha.0),
                Color(red: 0.960, green: 0.655, blue: 0.605).opacity(lightAlpha.1)
            ]
        case (.coral, .dark):
            return [
                Color(red: 0.960, green: 0.385, blue: 0.315).opacity(min(0.62, 0.44 * darkScale)),
                Color(red: 0.820, green: 0.255, blue: 0.215).opacity(min(0.46, 0.30 * darkScale))
            ]
        case (.mist, .light):
            return [
                Color(red: 0.820, green: 0.865, blue: 0.890).opacity(lightAlpha.0),
                Color(red: 0.745, green: 0.810, blue: 0.845).opacity(lightAlpha.1)
            ]
        case (.mist, .dark):
            return [
                Color(red: 0.600, green: 0.680, blue: 0.740).opacity(min(0.42, 0.28 * darkScale)),
                Color(red: 0.470, green: 0.550, blue: 0.610).opacity(min(0.30, 0.18 * darkScale))
            ]
        @unknown default:
            return [Color.accentColor.opacity(0.25), Color.accentColor.opacity(0.18)]
        }
    }

    func meniscusColor(for scheme: ColorScheme) -> Color {
        switch (self, scheme) {
        case (.sage, .light): Color.white.opacity(0.62)
        case (.sage, .dark): Color(red: 0.64, green: 0.96, blue: 0.84).opacity(0.38)
        case (.periwinkle, .light): Color.white.opacity(0.64)
        case (.periwinkle, .dark): Color(red: 0.78, green: 0.84, blue: 1.00).opacity(0.38)
        case (.coral, .light): Color.white.opacity(0.58)
        case (.coral, .dark): Color(red: 1.00, green: 0.72, blue: 0.66).opacity(0.38)
        case (.mist, .light): Color.white.opacity(0.50)
        case (.mist, .dark): Color.white.opacity(0.22)
        @unknown default: Color.white.opacity(0.35)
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
    static func cardFill(
        for scheme: ColorScheme,
        glassStyle: LiquidGlassStyle = .regular,
        highlighted: Bool,
        hasLowQuota: Bool = false
    ) -> Color {
        if highlighted {
            if hasLowQuota {
                switch (scheme, glassStyle) {
                case (.dark, .clear): return Color(red: 0.920, green: 0.340, blue: 0.280).opacity(0.10)
                case (.dark, .regular): return Color(red: 0.920, green: 0.340, blue: 0.280).opacity(0.13)
                case (.dark, .tinted): return Color(red: 0.920, green: 0.340, blue: 0.280).opacity(0.16)
                case (.light, .clear): return Color.white.opacity(0.56)
                case (.light, .regular): return Color.white.opacity(0.78)
                case (.light, .tinted): return Color.white.opacity(0.92)
                @unknown default: return Color.white.opacity(0.78)
                }
            }
            switch (scheme, glassStyle) {
            case (.dark, .clear): return Color(red: 0.220, green: 0.620, blue: 0.480).opacity(0.12)
            case (.dark, .regular): return Color(red: 0.220, green: 0.620, blue: 0.480).opacity(0.15)
            case (.dark, .tinted): return Color(red: 0.220, green: 0.620, blue: 0.480).opacity(0.18)
            case (.light, .clear): return Color.white.opacity(0.58)
            case (.light, .regular): return Color.white.opacity(0.80)
            case (.light, .tinted): return Color.white.opacity(0.93)
            @unknown default: return Color.white.opacity(0.80)
            }
        }
        switch (scheme, glassStyle) {
        case (.dark, .clear): return Color.white.opacity(0.065)
        case (.dark, .regular): return Color.white.opacity(0.090)
        case (.dark, .tinted): return Color.white.opacity(0.115)
        case (.light, .clear): return Color.white.opacity(0.62)
        case (.light, .regular): return Color.white.opacity(0.82)
        case (.light, .tinted): return Color.white.opacity(0.94)
        @unknown default: return Color.white.opacity(0.82)
        }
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

    static func wellFill(
        for scheme: ColorScheme,
        glassStyle: LiquidGlassStyle = .regular,
        isLow: Bool,
        isCached: Bool = false
    ) -> Color {
        if isLow {
            switch (scheme, glassStyle) {
            case (.dark, .clear): return Color(red: 0.950, green: 0.340, blue: 0.280).opacity(0.10)
            case (.dark, .regular): return Color(red: 0.950, green: 0.340, blue: 0.280).opacity(0.13)
            case (.dark, .tinted): return Color(red: 0.950, green: 0.340, blue: 0.280).opacity(0.17)
            case (.light, .clear): return Color(red: 0.920, green: 0.380, blue: 0.320).opacity(0.09)
            case (.light, .regular): return Color(red: 0.920, green: 0.420, blue: 0.360).opacity(0.13)
            case (.light, .tinted): return Color(red: 0.965, green: 0.925, blue: 0.918).opacity(0.84)
            @unknown default: return Color.red.opacity(0.12)
            }
        }
        if isCached {
            switch (scheme, glassStyle) {
            case (.dark, .clear): return Color.white.opacity(0.032)
            case (.dark, .regular): return Color.white.opacity(0.046)
            case (.dark, .tinted): return Color.white.opacity(0.065)
            case (.light, .clear): return Color.black.opacity(0.032)
            case (.light, .regular): return Color.black.opacity(0.048)
            case (.light, .tinted): return Color(red: 0.937, green: 0.949, blue: 0.957).opacity(0.82)
            @unknown default: return Color.primary.opacity(0.05)
            }
        }
        switch (scheme, glassStyle) {
        case (.dark, .clear): return Color.white.opacity(0.042)
        case (.dark, .regular): return Color.white.opacity(0.062)
        case (.dark, .tinted): return Color.white.opacity(0.085)
        case (.light, .clear): return Color.black.opacity(0.038)
        case (.light, .regular): return Color.black.opacity(0.056)
        case (.light, .tinted): return Color(red: 0.900, green: 0.925, blue: 0.945).opacity(0.78)
        @unknown default: return Color.primary.opacity(0.06)
        }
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

    static func countdownInk(for scheme: ColorScheme, isLow: Bool, lowColor: Color) -> Color {
        isLow
            ? lowColor.opacity(scheme == .dark ? 0.86 : 0.80)
            : tertiaryInk(for: scheme)
    }
}

/// 统一全看板的窗口标签与倒计时排版，避免各卡片字号、字重与基线不一致。
private enum LiquidMetaTypography {
    static let labelFont: Font = .system(size: 10, weight: .semibold)
    static let countdownFont: Font = .system(size: 10, weight: .regular).monospacedDigit()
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
            let singlePrimaryMeta: (label: String, countdown: String)? = {
                guard let snapshot else { return nil }
                let primaryRows = snapshot.rows.filter { !$0.isSlimStrip }
                guard primaryRows.count == 1, let single = primaryRows.first else { return nil }
                return (single.label, single.countdownText(now: now))
            }()
            VStack(alignment: .leading, spacing: 0) {
                LiquidCardHeader(
                    providerID: providerID,
                    snapshot: snapshot,
                    threshold: threshold,
                    now: now,
                    compact: false,
                    trailingMetaLabel: singlePrimaryMeta?.label,
                    trailingMetaCountdown: singlePrimaryMeta?.countdown
                )
                .padding(.bottom, 7)

                cardBody
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .liquidGlassCard(
                cornerRadius: 17,
                highlighted: isHighlighted,
                hasLowQuota: hasLowQuota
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
                            height: slimRows.isEmpty ? 48 : 46,
                            hideInnerMeta: true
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

    @ViewBuilder
    private func multiPoolTanks(sections: [LiquidPoolSection], isDimmed: Bool) -> some View {
        if providerID == .antigravity,
           let windowGroups = buildAntigravityWindowGroups(from: sections)
        {
            HStack(alignment: .top, spacing: 10) {
                ForEach(windowGroups) { group in
                    HStack(spacing: 7) {
                        ForEach(Array(group.entries.enumerated()), id: \.element.id) { idx, entry in
                            LiquidVerticalTank(
                                windowLabel: idx == 0 ? group.windowLabel : nil,
                                row: entry.row,
                                healthyTone: entry.tone,
                                threshold: threshold,
                                isDimmed: isDimmed,
                                now: now,
                                height: 108,
                                compactLeadingHeader: true
                            )
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                    let baseTone: LiquidTone = index == 0 ? .sage : .periwinkle

                    VStack(alignment: .leading, spacing: 5) {
                        Text(section.title)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(LiquidPalette.tertiaryInk(for: colorScheme))
                            .lineLimit(1)
                            .padding(.leading, 2)

                        HStack(spacing: 8) {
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
    }

    private struct WindowGroupEntry: Identifiable {
        let id: String
        let row: QuotaRow
        let tone: LiquidTone
    }

    private struct WindowGroup: Identifiable {
        let id: String
        let windowLabel: String
        let entries: [WindowGroupEntry]
    }

    /// 将 Antigravity 两个池子按周期窗口重组：左侧共用 `5h`（绿+紫），右侧共用 `7d`（绿+紫），各自保留独立倒计时。
    private func buildAntigravityWindowGroups(from sections: [LiquidPoolSection]) -> [WindowGroup]? {
        guard sections.count == 2 else { return nil }
        var order: [String] = []
        var grouped: [String: [WindowGroupEntry]] = [:]

        for (index, section) in sections.enumerated() {
            let tone: LiquidTone = index == 0 ? .sage : .periwinkle
            for row in section.rows {
                let win = row.labelWithinGroup
                let key = win.lowercased()
                if grouped[key] == nil {
                    order.append(key)
                    grouped[key] = []
                }
                grouped[key]?.append(WindowGroupEntry(id: row.id, row: row, tone: tone))
            }
        }
        guard order.count == 2 else { return nil }
        return order.compactMap { key in
            guard let entries = grouped[key], let first = entries.first else { return nil }
            return WindowGroup(id: key, windowLabel: first.row.labelWithinGroup, entries: entries)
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
                compact: true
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
                            height: 33,
                            compact: true,
                            metaOutsideAbove: true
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
        .liquidGlassCard(
            cornerRadius: 17,
            highlighted: isHighlighted,
            hasLowQuota: hasLowQuota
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
            .padding(.bottom, 6)

            if let row {
                VStack(spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        if !leftMeta.isEmpty {
                            Text(leftMeta)
                                .font(LiquidMetaTypography.labelFont)
                                .foregroundStyle(isLow ? tone.numeralColor(for: colorScheme) : LiquidPalette.secondaryInk(for: colorScheme))
                                .lineLimit(1)
                                .minimumScaleFactor(0.88)
                        }
                        Spacer(minLength: 2)
                        if !countdown.isEmpty {
                            Text(countdown)
                                .font(LiquidMetaTypography.countdownFont)
                                .foregroundStyle(LiquidPalette.countdownInk(for: colorScheme, isLow: isLow, lowColor: tone.numeralColor(for: colorScheme)))
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 2)

                    let pace = row.weeklyPace(now: now)
                    let verticalNudge = LiquidPaceLayout.verticalNumeralNudge(for: pace, isDimmed: isDimmed, fraction: fraction)
                    let horizontalAlignment = LiquidPaceLayout.horizontalBrickAlignment(for: pace, isDimmed: isDimmed, fraction: fraction)
                    let horizontalVerticalNudge = LiquidPaceLayout.horizontalBrickVerticalNudge(for: pace, isDimmed: isDimmed, fraction: fraction)
                    let exhaustedReset = isDimmed ? nil : row.exhaustedResetText(now: now)
                    ZStack(alignment: axis == .vertical ? .center : horizontalAlignment) {
                        LiquidSurfaceBackground(
                            fraction: fraction,
                            tone: tone,
                            isLow: isLow,
                            isCached: isDimmed,
                            axis: axis == .vertical ? .vertical : .horizontal,
                            cornerRadius: 13,
                            pace: pace
                        )

                        VStack(spacing: 3) {
                            LiquidPercentText(
                                percent: pct,
                                numberSize: axis == .vertical ? 26 : 22,
                                percentSize: 11.5,
                                color: tone.numeralColor(for: colorScheme)
                            )
                            if let exhaustedReset {
                                Text(exhaustedReset)
                                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: true))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.82)
                                    .padding(.horizontal, 6)
                            }
                        }
                        .padding(.horizontal, axis == .horizontal && horizontalAlignment != .center ? 10 : 0)
                        .offset(y: axis == .vertical ? verticalNudge : horizontalVerticalNudge)
                    }
                    .frame(maxWidth: .infinity, minHeight: max(68, minHeight - 48), maxHeight: .infinity)
                }
            } else if let snapshot {
                LiquidEmptyHealthBody(snapshot: snapshot)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
        .liquidGlassCard(
            cornerRadius: 17,
            highlighted: isHighlighted,
            hasLowQuota: isLow,
            isDimmed: isDimmed
        )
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
        if let row {
            let resetInfo = row.resetTooltip(now: now)
            if !resetInfo.isEmpty {
                parts.append(resetInfo)
            }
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
                cornerRadius: 17,
                pace: row.weeklyPace(now: now)
            )
        }
        .liquidGlassCard(
            cornerRadius: 17,
            highlighted: isHighlighted,
            hasLowQuota: isLow,
            isDimmed: isDimmed
        )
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
        if !snapshot.isDimmed, let exhaustedReset = row.exhaustedResetText(now: now) {
            parts.append(exhaustedReset)
        } else if !countdown.isEmpty {
            parts.append(countdown)
        }
        return parts.joined(separator: " · ")
    }

    private func buildTooltip() -> String {
        var parts: [String] = []
        if let plan = snapshot.planTier, !plan.isEmpty {
            parts.append("\(providerID.displayName) \(plan)")
        }
        let resetInfo = row.resetTooltip(now: now)
        if !resetInfo.isEmpty {
            parts.append(resetInfo)
        }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Vertical & Horizontal Fluid Tanks (Zero Capsule Clutter)

private struct LiquidVerticalTank: View {
    let windowLabel: String?
    let row: QuotaRow
    let healthyTone: LiquidTone
    let threshold: Double
    let isDimmed: Bool
    let now: Date
    var height: CGFloat = 108
    var compactLeadingHeader: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let fraction = row.remainingPercent / 100.0
        let pct = Int(row.remainingPercent.rounded())
        let rawCountdown = row.countdownText(now: now)
        // 满额 100% 且倒计时文字恰好与当前窗口标签相同（如 "5h" 对 "5h"）时省略重复显示
        let countdown: String = {
            if pct >= 100,
               !rawCountdown.isEmpty,
               rawCountdown.caseInsensitiveCompare(row.labelWithinGroup) == .orderedSame
            {
                return ""
            }
            return rawCountdown
        }()
        let baseTooltip = row.resetTooltip(now: now)
        let tooltip = baseTooltip.isEmpty ? row.label : "\(row.label) · \(baseTooltip)"
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : healthyTone)
        let countdownColor = LiquidPalette.countdownInk(
            for: colorScheme,
            isLow: isLow,
            lowColor: tone.numeralColor(for: colorScheme)
        )

        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                if let windowLabel, !windowLabel.isEmpty {
                    Text(windowLabel)
                        .font(LiquidMetaTypography.labelFont)
                        .foregroundStyle(isLow ? tone.numeralColor(for: colorScheme) : LiquidPalette.secondaryInk(for: colorScheme))
                        .lineLimit(1)

                    if compactLeadingHeader {
                        if !countdown.isEmpty {
                            Text("· \(countdown)")
                                .font(LiquidMetaTypography.countdownFont)
                                .foregroundStyle(countdownColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        Spacer(minLength: 0)
                    } else {
                        Spacer(minLength: 2)
                        if !countdown.isEmpty {
                            Text(countdown)
                                .font(LiquidMetaTypography.countdownFont)
                                .foregroundStyle(countdownColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                    }
                } else {
                    Spacer(minLength: 0)
                    if !countdown.isEmpty {
                        Text(countdown)
                            .font(LiquidMetaTypography.countdownFont)
                            .foregroundStyle(countdownColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
            }
            .frame(height: 13)
            .padding(.horizontal, 2)

            let pace = row.weeklyPace(now: now)
            let verticalNudge = LiquidPaceLayout.verticalNumeralNudge(for: pace, isDimmed: isDimmed, fraction: fraction)
            let exhaustedReset = isDimmed ? nil : row.exhaustedResetText(now: now)
            ZStack {
                LiquidSurfaceBackground(
                    fraction: fraction,
                    tone: tone,
                    isLow: isLow,
                    isCached: isDimmed,
                    axis: .vertical,
                    cornerRadius: 13,
                    pace: pace
                )

                VStack(spacing: 2.5) {
                    LiquidPercentText(
                        percent: pct,
                        numberSize: 19,
                        percentSize: 10.5,
                        color: tone.numeralColor(for: colorScheme)
                    )
                    if let exhaustedReset {
                        Text(exhaustedReset)
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: true))
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .padding(.horizontal, 5)
                    }
                }
                .offset(y: verticalNudge)
            }
            .frame(maxWidth: .infinity)
            .frame(height: max(84, height - 14))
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
    var hideInnerMeta: Bool = false
    var metaOutsideAbove: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let isLow = !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
        let fraction = row.remainingPercent / 100.0
        let pct = Int(row.remainingPercent.rounded())
        let countdown = row.countdownText(now: now)
        let tooltip = row.resetTooltip(now: now)
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : .sage)
        let numeralColor = tone.numeralColor(for: colorScheme)

        VStack(alignment: .leading, spacing: 3) {
            if metaOutsideAbove {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(label)
                        .font(LiquidMetaTypography.labelFont)
                        .foregroundStyle(isLow ? numeralColor : LiquidPalette.secondaryInk(for: colorScheme))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    if !countdown.isEmpty {
                        Text(countdown)
                            .font(LiquidMetaTypography.countdownFont)
                            .foregroundStyle(LiquidPalette.countdownInk(for: colorScheme, isLow: isLow, lowColor: numeralColor))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 2)
            }

            let pace = row.weeklyPace(now: now)
            let exhaustedReset = isDimmed ? nil : row.exhaustedResetText(now: now)
            let canAlignLeading = hideInnerMeta || metaOutsideAbove
            let leadingThreshold: Double = compact ? 0.55 : 0.72
            let alignPercentLeading = canAlignLeading && !isDimmed && fraction > 0.005 && (pace?.expectedFraction ?? 0) > leadingThreshold
            HStack(spacing: 6) {
                if !hideInnerMeta && !metaOutsideAbove {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label)
                            .font(.system(size: compact ? 11 : 11.5, weight: .medium))
                            .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                            .lineLimit(1)
                            .minimumScaleFactor(0.9)
                            .truncationMode(.tail)

                        if let exhaustedReset {
                            Text(exhaustedReset)
                                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: true))
                                .lineLimit(1)
                        } else if !countdown.isEmpty {
                            Text(countdown)
                                .font(.system(size: 9.5, weight: .regular).monospacedDigit())
                                .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if let exhaustedReset {
                    Text(exhaustedReset)
                        .font(.system(size: compact ? 9.5 : 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                } else if !alignPercentLeading {
                    Spacer(minLength: 0)
                }

                LiquidPercentText(
                    percent: pct,
                    numberSize: hideInnerMeta ? 22 : (compact ? 16.5 : 18.5),
                    percentSize: hideInnerMeta ? 11 : 9.5,
                    color: numeralColor
                )

                if alignPercentLeading {
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, metaOutsideAbove ? 4 : 7)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background {
                LiquidSurfaceBackground(
                    fraction: fraction,
                    tone: tone,
                    isLow: isLow,
                    isCached: isDimmed,
                    axis: .horizontal,
                    cornerRadius: metaOutsideAbove ? 11 : 12.5,
                    pace: pace
                )
            }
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

        let leftSubtitle: String? = {
            var parts: [String] = []
            if let detail = row.detailText, !detail.isEmpty {
                parts.append(detail)
            }
            if !compact && !countdown.isEmpty {
                parts.append(countdown)
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }()

        HStack(spacing: compact ? 5 : 6) {
            Text(row.label)
                .font(.system(size: compact ? 10 : 10.5, weight: .semibold))
                .foregroundStyle(LiquidPalette.primaryInk(for: colorScheme))
                .lineLimit(1)

            if let leftSubtitle {
                Text(leftSubtitle)
                    .font(.system(size: compact ? 9.5 : 10, weight: .regular).monospacedDigit())
                    .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: isLow))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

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
        let tooltip = row.resetTooltip(now: now)
        let tone: LiquidTone = isDimmed ? .mist : (isLow ? .coral : .sage)
        let numeralColor = tone.numeralColor(for: colorScheme)
        let pace = row.weeklyPace(now: now)
        let exhaustedReset = isDimmed ? nil : row.exhaustedResetText(now: now)
        let alignPercentLeading = !isDimmed && fraction > 0.005 && (pace?.expectedFraction ?? 0) > 0.55

        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(label)
                    .font(LiquidMetaTypography.labelFont)
                    .foregroundStyle(isLow ? numeralColor : LiquidPalette.secondaryInk(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                if !countdown.isEmpty {
                    Text(countdown)
                        .font(LiquidMetaTypography.countdownFont)
                        .foregroundStyle(LiquidPalette.countdownInk(for: colorScheme, isLow: isLow, lowColor: numeralColor))
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 2)

            HStack(spacing: 6) {
                if let exhaustedReset {
                    Text(exhaustedReset)
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(LiquidPalette.subtleCaptionOnLiquid(for: colorScheme, isLow: true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                } else if !alignPercentLeading {
                    Spacer(minLength: 0)
                }

                LiquidPercentText(
                    percent: pct,
                    numberSize: 20,
                    percentSize: 10.5,
                    color: numeralColor
                )

                if alignPercentLeading {
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .frame(height: 43)
            .background {
                LiquidSurfaceBackground(
                    fraction: fraction,
                    tone: tone,
                    isLow: isLow,
                    isCached: isDimmed,
                    axis: .horizontal,
                    cornerRadius: 12,
                    pace: pace
                )
            }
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
    var pace: QuotaPace? = nil

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.liquidGlassStyle) private var glassStyle

    var body: some View {
        let clamped = max(0, min(1, fraction))
        let colors = tone.gradientColors(for: colorScheme, glassStyle: glassStyle)
        let meniscus = tone.meniscusColor(for: colorScheme)

        GeometryReader { geo in
            ZStack(alignment: axis == .vertical ? .bottom : .leading) {
                LiquidPalette.wellFill(
                    for: colorScheme,
                    glassStyle: glassStyle,
                    isLow: isLow,
                    isCached: isCached
                )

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
                        .overlay(alignment: .top) {
                            if clamped > 0.04 && clamped < 0.98 {
                                Rectangle()
                                    .fill(meniscus)
                                    .frame(height: 1)
                            }
                        }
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
                        .overlay(alignment: .trailing) {
                            if clamped > 0.04 && clamped < 0.98 {
                                Rectangle()
                                    .fill(meniscus)
                                    .frame(width: 1)
                            }
                        }
                        .frame(width: fillWidth, height: geo.size.height)
                    }
                }

                // 7d 周期节奏参考：始终显示轻虚线标记「按时间此刻应剩位置」，仅超支时铺琥珀斜纹
                if !isCached, clamped > 0.005, let pace {
                    let expected = pace.expectedFraction

                    if pace.isBurningFast {
                        let lo = min(clamped, expected)
                        let hi = max(clamped, expected)
                        let span = hi - lo
                        if span > 0.005 {
                            if axis == .vertical {
                                LiquidPaceDeficitBand()
                                    .frame(width: geo.size.width, height: geo.size.height * span)
                                    .offset(y: -(geo.size.height * lo))
                            } else {
                                LiquidPaceDeficitBand()
                                    .frame(width: geo.size.width * span, height: geo.size.height)
                                    .offset(x: geo.size.width * lo)
                            }
                        }
                    }

                    if expected > 0.01 {
                        LiquidPaceTickLine(
                            isVerticalCard: axis == .vertical,
                            isBurningFast: pace.isBurningFast,
                            tone: tone,
                            expectedFraction: expected,
                            containerSize: geo.size
                        )
                    }
                }
            }
            .animation(.spring(response: 0.48, dampingFraction: 0.82), value: clamped)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.08) : Color.white.opacity(0.42),
                    lineWidth: 0.5
                )
        )
    }
}

private struct LiquidPaceDeficitBand: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let baseFill = colorScheme == .dark
            ? Color(red: 1.00, green: 0.68, blue: 0.30).opacity(0.09)
            : Color(red: 0.788, green: 0.455, blue: 0.110).opacity(0.085)
        let stripeColor = colorScheme == .dark
            ? Color(red: 1.00, green: 0.68, blue: 0.30).opacity(0.24)
            : Color(red: 0.788, green: 0.455, blue: 0.110).opacity(0.24)

        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(baseFill))
            var stripes = Path()
            let pitch: CGFloat = 6.5
            let maxExtent = size.width + size.height
            var offset: CGFloat = -size.height
            while offset <= maxExtent {
                stripes.move(to: CGPoint(x: offset, y: size.height))
                stripes.addLine(to: CGPoint(x: offset + size.height, y: 0))
                offset += pitch
            }
            context.stroke(stripes, with: .color(stripeColor), lineWidth: 2.2)
        }
    }
}

private struct LiquidPaceTickLine: View {
    let isVerticalCard: Bool
    let isBurningFast: Bool
    let tone: LiquidTone
    let expectedFraction: Double
    let containerSize: CGSize

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let targetPct = Int((expectedFraction * 100.0).rounded())
        let strokeColor: Color = {
            if isBurningFast {
                return colorScheme == .dark
                    ? Color(red: 1.00, green: 0.74, blue: 0.36).opacity(0.86)
                    : Color(red: 0.788, green: 0.455, blue: 0.110).opacity(0.75)
            }
            return tone.numeralColor(for: colorScheme)
                .opacity(colorScheme == .dark ? 0.52 : 0.34)
        }()
        let chipTextColor: Color = {
            if isBurningFast {
                return colorScheme == .dark
                    ? Color(red: 1.00, green: 0.80, blue: 0.48)
                    : Color(red: 0.680, green: 0.360, blue: 0.060)
            }
            return tone.numeralColor(for: colorScheme)
                .opacity(colorScheme == .dark ? 0.94 : 0.84)
        }()

        if isVerticalCard {
            let yOffset = containerSize.height * expectedFraction
            let placeBelowLine = expectedFraction > 0.72 || (expectedFraction >= 0.22 && expectedFraction <= 0.50)
            let chipYOffset = placeBelowLine ? min(-3, -(yOffset - 16.5)) : -(yOffset + 3)

            ZStack(alignment: .bottomTrailing) {
                Path { path in
                    let inset: CGFloat = 7
                    path.move(to: CGPoint(x: inset, y: 0.75))
                    path.addLine(to: CGPoint(x: max(inset, containerSize.width - inset), y: 0.75))
                }
                .stroke(
                    strokeColor,
                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round, dash: [3.5, 3])
                )
                .frame(width: containerSize.width, height: 1.5)
                .offset(y: -yOffset)

                Text("\(targetPct)%")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(chipTextColor)
                    .lineLimit(1)
                    .padding(.horizontal, 3.5)
                    .padding(.vertical, 1.5)
                    .liquidGlassPaceChip(isBurningFast: isBurningFast)
                    .padding(.trailing, 5.5)
                    .offset(y: chipYOffset)
            }
            .frame(width: containerSize.width, height: containerSize.height, alignment: .bottom)
        } else {
            let xOffset = containerSize.width * expectedFraction
            let placeLeftOfLine = expectedFraction > 0.24
            let chipXOffset = placeLeftOfLine ? max(4, xOffset - 29) : min(containerSize.width - 28, xOffset + 4)
            let chipYOffset: CGFloat = containerSize.height <= 44 ? max(3, (containerSize.height - 14) / 2) : 5

            ZStack(alignment: .topLeading) {
                Path { path in
                    let inset: CGFloat = 5
                    path.move(to: CGPoint(x: 0.75, y: inset))
                    path.addLine(to: CGPoint(x: 0.75, y: max(inset, containerSize.height - inset)))
                }
                .stroke(
                    strokeColor,
                    style: StrokeStyle(lineWidth: 1.25, lineCap: .round, dash: [3.5, 3])
                )
                .frame(width: 1.5, height: containerSize.height)
                .offset(x: xOffset)

                Text("\(targetPct)%")
                    .font(.system(size: 8.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(chipTextColor)
                    .lineLimit(1)
                    .padding(.horizontal, 3.5)
                    .padding(.vertical, 1.5)
                    .liquidGlassPaceChip(isBurningFast: isBurningFast)
                    .offset(x: chipXOffset, y: chipYOffset)
            }
            .frame(width: containerSize.width, height: containerSize.height, alignment: .leading)
        }
    }
}

private enum LiquidPaceLayout {
    /// 第 3–4 天虚线落在竖槽正中（36%–64%）时，将居中大数字轻推避开虚线与角标。
    static func verticalNumeralNudge(for pace: QuotaPace?, isDimmed: Bool, fraction: Double) -> CGFloat {
        guard !isDimmed, fraction > 0.005, let pace else { return 0 }
        let expected = pace.expectedFraction
        guard expected >= 0.36, expected <= 0.64 else { return 0 }
        return expected > 0.50 ? 18 : -18
    }

    /// 横向液态砖（如 Grok Bot）有消耗线时，将居中大数字自动贴向远离虚线的一侧，避免虚线穿过数字。
    static func horizontalBrickAlignment(for pace: QuotaPace?, isDimmed: Bool, fraction: Double) -> Alignment {
        guard !isDimmed, fraction > 0.005, let pace, pace.expectedFraction > 0.01 else { return .center }
        return pace.expectedFraction > 0.50 ? .leading : .trailing
    }

    /// 横向液态砖角标贴近顶部且落在中段时，将数字轻推 5pt 避开角标下缘。
    static func horizontalBrickVerticalNudge(for pace: QuotaPace?, isDimmed: Bool, fraction: Double) -> CGFloat {
        guard !isDimmed, fraction > 0.005, let pace else { return 0 }
        let expected = pace.expectedFraction
        guard expected >= 0.24, expected <= 0.72 else { return 0 }
        return 5
    }
}

// MARK: - Minimal Shared Header, Typography, Extra Metrics & Health States

private struct LiquidCardHeader: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    let compact: Bool
    var trailingMetaLabel: String? = nil
    var trailingMetaCountdown: String? = nil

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
                if let label = trailingMetaLabel, !label.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(label)
                            .font(LiquidMetaTypography.labelFont)
                            .foregroundStyle(LiquidPalette.secondaryInk(for: colorScheme))
                            .lineLimit(1)

                        if let countdown = trailingMetaCountdown, !countdown.isEmpty {
                            Text("· \(countdown)")
                                .font(LiquidMetaTypography.countdownFont)
                                .foregroundStyle(LiquidPalette.tertiaryInk(for: colorScheme))
                                .lineLimit(1)
                        }
                    }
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
