import SwiftUI

enum BoardPalette {
    static let accentLight = Color(red: 0.357, green: 0.494, blue: 0.537) // #5B7E89
    static let accentDark = Color(red: 0.498, green: 0.663, blue: 0.714)  // #7FA9B6
    static let lowLight = Color(red: 0.745, green: 0.231, blue: 0.212)    // #BE3B36
    static let lowDark = Color(red: 1.0, green: 0.42, blue: 0.39)         // #FF6B63

    static func accent(for scheme: ColorScheme) -> Color {
        scheme == .dark ? accentDark : accentLight
    }

    static func low(for scheme: ColorScheme) -> Color {
        scheme == .dark ? lowDark : lowLight
    }
}

struct QuotaRowView: View {
    let row: QuotaRow
    let threshold: Double
    let isDimmed: Bool
    let now: Date

    @Environment(\.colorScheme) private var colorScheme

    private var isLow: Bool {
        !isDimmed && row.remainingPercent < threshold
    }

    private var trackColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.14)
            : Color.black.opacity(0.085)
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(row.label)
                .font(.system(size: 12.5, weight: .regular))
                .foregroundStyle(.primary.opacity(0.92))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            let countdown = row.countdownText(now: now)
            if !countdown.isEmpty {
                let tooltip = row.resetAt.map { DurationFormatter.resetTimeTooltip(for: $0, now: now) } ?? ""
                Text(countdown)
                    .font(.system(size: 12, weight: .regular).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .fixedSize()
                    .help(tooltip)
            }

            QuotaProgressBar(
                fraction: row.remainingPercent / 100.0,
                isLow: isLow,
                healthyColor: BoardPalette.accent(for: colorScheme),
                lowColor: BoardPalette.low(for: colorScheme),
                trackColor: trackColor
            )
            .frame(width: 70, height: 4.5)

            Text("\(Int(row.remainingPercent.rounded()))%")
                .font(.system(size: 12.5, weight: isLow ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(isLow ? BoardPalette.low(for: colorScheme) : .primary.opacity(0.92))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .frame(width: 44, alignment: .trailing)
        }
        .frame(height: 19)
    }
}

private struct QuotaProgressBar: View {
    let fraction: Double
    let isLow: Bool
    let healthyColor: Color
    let lowColor: Color
    let trackColor: Color

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let clamped = max(0, min(1, fraction))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(trackColor)

                if isLow {
                    let dotWidth = max(h, min(geo.size.width * clamped, h * 1.6))
                    Capsule()
                        .fill(lowColor)
                        .frame(width: dotWidth, height: h)
                } else if clamped > 0 {
                    let fillWidth = max(h, geo.size.width * clamped)
                    Capsule()
                        .fill(healthyColor)
                        .frame(width: fillWidth, height: h)
                }
            }
        }
    }
}
