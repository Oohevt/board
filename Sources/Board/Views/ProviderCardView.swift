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

    private struct RowSection: Identifiable {
        let id: String
        let title: String
        let rows: [QuotaRow]
    }

    private var cardBackground: Color {
        if isDragging {
            return colorScheme == .dark
                ? Color.white.opacity(0.13)
                : Color.white.opacity(0.88)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.075)
            : Color.white.opacity(0.68)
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

    private var planChipBackground: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.085)
            : Color.black.opacity(0.055)
    }

    private var dividerColor: Color {
        colorScheme == .dark
            ? Color.white.opacity(0.075)
            : Color.black.opacity(0.06)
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
                .padding(.bottom, 10)

            rowsBody
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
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
        HStack(spacing: 7) {
            ProviderIconView(providerID: providerID, size: 16)

            Text(providerID.displayName)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(BoardPalette.primaryText(for: colorScheme))

            if let plan = snapshot?.planTier, !plan.isEmpty {
                Text(plan)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                    .lineLimit(1)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(planChipBackground))
            }

            Spacer(minLength: 6)

            statusBadge

            if isReorderable {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(isDragging ? BoardPalette.secondaryText(for: colorScheme) : BoardPalette.tertiaryText(for: colorScheme))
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

    @ViewBuilder
    private var rowsBody: some View {
        if let snapshot {
            if !snapshot.rows.isEmpty || !snapshot.extraMetrics.isEmpty {
                VStack(alignment: .leading, spacing: 11) {
                    if let sections = groupedSections(for: snapshot.rows) {
                        groupedRowsView(sections: sections, isDimmed: snapshot.isDimmed)
                    } else {
                        ForEach(snapshot.rows) { row in
                            QuotaRowView(
                                row: row,
                                threshold: threshold,
                                isDimmed: snapshot.isDimmed,
                                now: now
                            )
                        }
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
                                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                                Spacer()
                                Text(extra.valueText)
                                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                                    .foregroundStyle(BoardPalette.primaryText(for: colorScheme))
                            }
                        }
                    }
                }
                .opacity(snapshot.isDimmed ? 0.56 : 1.0)
            } else {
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
        } else {
            HStack {
                Text("正在读取额度…")
                    .font(.system(size: 12))
                    .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                Spacer()
            }
        }
    }

    /// 只有当卡片内存在 2 个及以上具名额度池分组（如 Antigravity 的 Gemini 与 Claude / GPT）时，才启用分组展示。
    private func groupedSections(for rows: [QuotaRow]) -> [RowSection]? {
        var order: [String] = []
        var bucket: [String: [QuotaRow]] = [:]

        for row in rows {
            guard let group = row.group?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !group.isEmpty
            else {
                return nil
            }
            if bucket[group] == nil {
                order.append(group)
                bucket[group] = []
            }
            bucket[group]?.append(row)
        }

        guard order.count >= 2 else { return nil }
        return order.map { title in
            RowSection(id: title, title: title, rows: bucket[title] ?? [])
        }
    }

    private func groupedRowsView(sections: [RowSection], isDimmed: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                if index > 0 {
                    Rectangle()
                        .fill(dividerColor)
                        .frame(height: 0.5)
                }

                VStack(alignment: .leading, spacing: 7) {
                    let hideDefaultGroupTitle = providerID == .antigravity
                        && section.title.caseInsensitiveCompare("Gemini") == .orderedSame

                    if !hideDefaultGroupTitle {
                        HStack(spacing: 5) {
                            Text(section.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))

                            if !isDimmed && section.rows.contains(where: { $0.remainingPercent < threshold }) {
                                Circle()
                                    .fill(BoardPalette.low(for: colorScheme))
                                    .frame(width: 5, height: 5)
                            }
                        }
                    }

                    let useSideBySide = section.rows.count == 2
                        && section.rows.allSatisfy { $0.labelWithinGroup.count <= 8 }

                    if useSideBySide {
                        HStack(spacing: 12) {
                            ForEach(section.rows) { row in
                                QuotaRowView(
                                    row: row,
                                    threshold: threshold,
                                    isDimmed: isDimmed,
                                    now: now,
                                    displayLabel: row.labelWithinGroup,
                                    compact: true
                                )
                                .frame(maxWidth: .infinity)
                            }
                        }
                    } else {
                        VStack(spacing: 9) {
                            ForEach(section.rows) { row in
                                QuotaRowView(
                                    row: row,
                                    threshold: threshold,
                                    isDimmed: isDimmed,
                                    now: now,
                                    displayLabel: row.labelWithinGroup
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
