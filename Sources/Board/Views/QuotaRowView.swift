import SwiftUI

enum BoardPalette {
    static let accentLight = Color(red: 0.357, green: 0.494, blue: 0.537) // #5B7E89
    static let accentDark = Color(red: 0.498, green: 0.663, blue: 0.714)  // #7FA9B6
    static let secondaryAccentLight = Color(red: 0.545, green: 0.408, blue: 0.659) // #8B68A8
    static let secondaryAccentDark = Color(red: 0.769, green: 0.647, blue: 0.871)  // #C4A5DE
    static let lowLight = Color(red: 0.745, green: 0.231, blue: 0.212)    // #BE3B36
    static let lowDark = Color(red: 1.0, green: 0.42, blue: 0.39)         // #FF6B63

    static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? accentDark : accentLight
    }

    static func secondaryAccent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? secondaryAccentDark : secondaryAccentLight
    }

    static func low(for scheme: ColorScheme) -> Color {
        scheme == .dark ? lowDark : lowLight
    }

    // 卡片在拖拽放大/阴影时会进入独立合成层，使用显式深浅色避免系统 Vibrancy 语义色（如 .tertiary）脱离滤镜变黑或闪烁
    static func primaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.94) : Color.black.opacity(0.88)
    }

    static func secondaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.62) : Color.black.opacity(0.56)
    }

    static func tertiaryText(for scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.44) : Color.black.opacity(0.42)
    }
}

struct QuotaRowView: View {
    let row: QuotaRow
    let threshold: Double
    let isDimmed: Bool
    let now: Date
    var displayLabel: String? = nil
    var compact: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var isLow: Bool {
        !isDimmed && row.isCurrent(at: now) && row.remainingPercent < threshold
    }

    private var trackColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.14)
            : Color.black.opacity(0.085)
    }

    private var resolvedLabel: String {
        displayLabel ?? row.label
    }

    private func resetCaption(for countdown: String) -> String {
        var parts: [String] = []
        if !compact, let detail = row.detailText, !detail.isEmpty {
            parts.append(detail)
        }
        if !countdown.isEmpty {
            if compact || countdown == "待更新" {
                parts.append(countdown)
            } else {
                parts.append("\(countdown) 后重置")
            }
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        let countdown = row.countdownText(now: now)
        let caption = resetCaption(for: countdown)
        let tooltip = row.resetTooltip(now: now)
        let pace = isDimmed ? nil : row.weeklyPace(now: now)

        VStack(alignment: .leading, spacing: compact ? 5 : 5.5) {
            HStack(alignment: .firstTextBaseline, spacing: compact ? 5 : 6) {
                Text(resolvedLabel)
                    .font(.system(size: compact ? 12 : 12.5, weight: compact ? .medium : .regular))
                    .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                    .lineLimit(1)
                    .truncationMode(.tail)

                if !caption.isEmpty {
                    Text(caption)
                        .font(.system(size: compact ? 10.5 : 11, weight: .regular).monospacedDigit())
                        .foregroundStyle(BoardPalette.tertiaryText(for: colorScheme))
                        .lineLimit(1)
                        .fixedSize()
                        .help(tooltip)
                }

                Spacer(minLength: compact ? 4 : 6)

                Text("\(Int(row.remainingPercent.rounded()))%")
                    .font(.system(size: compact ? 13.5 : 14, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isLow ? BoardPalette.low(for: colorScheme) : BoardPalette.primaryText(for: colorScheme))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            QuotaProgressBar(
                fraction: row.remainingPercent / 100.0,
                isLow: isLow,
                healthyColor: BoardPalette.accent(for: colorScheme),
                lowColor: BoardPalette.low(for: colorScheme),
                trackColor: trackColor,
                pace: pace
            )
            .frame(height: compact ? 3.8 : 4.0)
            .help(tooltip)
        }
    }
}

private struct QuotaProgressBar: View {
    let fraction: Double
    let isLow: Bool
    let healthyColor: Color
    let lowColor: Color
    let trackColor: Color
    var pace: QuotaPace? = nil

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let clamped = max(0, min(1, fraction))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)

                if isLow {
                    let fillWidth = max(h, geo.size.width * clamped)
                    Capsule()
                        .fill(lowColor)
                        .frame(width: fillWidth, height: h)
                } else if clamped > 0 {
                    let fillWidth = max(h, geo.size.width * clamped)
                    Capsule()
                        .fill(healthyColor)
                        .frame(width: fillWidth, height: h)
                }

                // 7d 周期节奏参考：始终显示轻刻度线标记「按时间此刻应剩位置」，仅超支时铺琥珀斜纹
                if clamped > 0.005, let pace {
                    let expected = pace.expectedFraction
                    let lo = min(clamped, expected)
                    let hi = max(clamped, expected)
                    let spanWidth = geo.size.width * (hi - lo)
                    let leftOffset = geo.size.width * lo

                    if pace.isBurningFast, spanWidth >= 2 {
                        let base = colorScheme == .dark
                            ? Color(red: 1.00, green: 0.68, blue: 0.30).opacity(0.28)
                            : Color(red: 0.788, green: 0.455, blue: 0.110).opacity(0.26)
                        let stripe = colorScheme == .dark
                            ? Color(red: 1.00, green: 0.72, blue: 0.34).opacity(0.85)
                            : Color(red: 0.788, green: 0.455, blue: 0.110).opacity(0.80)
                        Canvas { context, size in
                            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(base))
                            var path = Path()
                            let pitch: CGFloat = 4.0
                            var x: CGFloat = -size.height
                            while x <= size.width + size.height {
                                path.move(to: CGPoint(x: x, y: size.height))
                                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                                x += pitch
                            }
                            context.stroke(path, with: .color(stripe), lineWidth: 1.6)
                        }
                        .frame(width: spanWidth, height: h)
                        .offset(x: leftOffset)
                    }

                    if expected > 0.01 {
                        let tickColor = pace.isBurningFast
                            ? (colorScheme == .dark ? Color(red: 1.00, green: 0.74, blue: 0.36) : Color(red: 0.788, green: 0.455, blue: 0.110))
                            : (colorScheme == .dark ? Color.white.opacity(0.68) : Color.black.opacity(0.32))
                        Rectangle()
                            .fill(tickColor)
                            .frame(width: 1.5, height: h)
                            .offset(x: max(0, min(geo.size.width - 1.5, geo.size.width * expected - 0.75)))
                    }
                }
            }
            .clipShape(Capsule())
        }
    }
}
