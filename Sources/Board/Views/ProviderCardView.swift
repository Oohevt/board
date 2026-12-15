import SwiftUI

struct ProviderCardView: View {
    let providerID: ProviderID
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    var isReorderable: Bool = false
    var isDragging: Bool = false
    var isHovering: Bool = false
    var isDimmedByOtherDrag: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    private var cardBackground: Color {
        if isDragging {
            return colorScheme == .dark
                ? Color.white.opacity(0.13)
                : Color.white.opacity(0.88)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.075)
            : Color.white.opacity(0.62)
    }

    private var cardBorder: Color {
        if isDragging {
            return colorScheme == .dark
                ? Color.white.opacity(0.22)
                : Color.black.opacity(0.14)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.09)
            : Color.black.opacity(0.065)
    }

    private var dividerColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.08)
            : Color.black.opacity(0.065)
    }

    private var dragShadowColor: Color {
        guard isDragging else { return .clear }
        return colorScheme == .dark
            ? Color.black.opacity(0.42)
            : Color.black.opacity(0.15)
    }

    private var showDragHandle: Bool {
        isReorderable && (isHovering || isDragging)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 9)

            Rectangle()
                .fill(dividerColor)
                .frame(height: 0.5)
                .padding(.bottom, 9)

            rowsBody
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 11)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(cardBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(cardBorder, lineWidth: isDragging ? 0.75 : 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .scaleEffect(isDragging ? 1.02 : 1.0)
        .shadow(color: dragShadowColor, radius: isDragging ? 12 : 0, x: 0, y: isDragging ? 6 : 0)
        .opacity(isDimmedByOtherDrag ? 0.86 : 1.0)
        .animation(.snappy(duration: 0.18, extraBounce: 0.02), value: isDragging)
        .animation(.easeOut(duration: 0.14), value: isDimmedByOtherDrag)
    }

    private var header: some View {
        HStack(spacing: 8) {
            ProviderIconView(providerID: providerID, size: 17)

            Text(providerID.displayName)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)

            if let plan = snapshot?.planTier, !plan.isEmpty {
                Text(plan)
                    .font(.system(size: 12.5, weight: .regular))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            statusBadge

            if isReorderable {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isDragging ? .secondary : .tertiary)
                    .opacity(showDragHandle ? 1.0 : 0.0)
                    .animation(.easeOut(duration: 0.14), value: showDragHandle)
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let snapshot {
            switch snapshot.health {
            case .live:
                EmptyView()
            case .cached(let reason):
                Text("\(reason) · \(DurationFormatter.relativeAge(since: snapshot.fetchedAt, now: now))")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.065)))
            case .warning(let title, _), .unauthenticated(let title, _):
                let warn = BoardPalette.low(for: colorScheme)
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(warn)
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

    @ViewBuilder
    private var rowsBody: some View {
        if let snapshot {
            if !snapshot.rows.isEmpty {
                VStack(spacing: 9) {
                    ForEach(snapshot.rows) { row in
                        QuotaRowView(
                            row: row,
                            threshold: threshold,
                            isDimmed: snapshot.isDimmed,
                            now: now
                        )
                    }

                    if !snapshot.extraMetrics.isEmpty {
                        Rectangle()
                            .fill(dividerColor)
                            .frame(height: 0.5)
                            .padding(.vertical, 1)

                        ForEach(snapshot.extraMetrics) { extra in
                            HStack {
                                Text(extra.label)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(extra.valueText)
                                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }
                .opacity(snapshot.isDimmed ? 0.56 : 1.0)
            } else {
                switch snapshot.health {
                case .warning(let title, let detail), .unauthenticated(let title, let detail):
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(BoardPalette.low(for: colorScheme))
                        Spacer()
                        Text(detail)
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                case .live, .cached:
                    Text("暂无可用额度数据")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        } else {
            HStack {
                Text("正在读取额度…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
            }
        }
    }
}
