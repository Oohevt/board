import CoreGraphics
import Foundation

enum LiquidGhostKind {
    case full
    case compactDual
    case horizontalBrick
    case verticalBrick
}

enum LiquidSnapZoneStyle: Equatable {
    case fullWidth
    case leftHalf
    case rightHalf
    case leftTopBrick
    case leftBottomBrick
    case rightTopBrick
    case rightBottomBrick

    var symbolName: String {
        switch self {
        case .fullWidth: "rectangle.fill"
        case .leftHalf: "rectangle.lefthalf.filled"
        case .rightHalf: "rectangle.righthalf.filled"
        case .leftTopBrick, .leftBottomBrick: "rectangle.lefthalf.inset.filled"
        case .rightTopBrick, .rightBottomBrick: "rectangle.righthalf.inset.filled"
        }
    }

    var caption: String {
        switch self {
        case .fullWidth: "通栏吸附"
        case .leftHalf: "左侧半宽"
        case .rightHalf: "右侧半宽"
        case .leftTopBrick: "左上堆叠"
        case .leftBottomBrick: "左下堆叠"
        case .rightTopBrick: "右上堆叠"
        case .rightBottomBrick: "右下堆叠"
        }
    }
}

struct LiquidSnapTarget {
    let order: [ProviderID]
    var targetRect: CGRect
    let zoneStyle: LiquidSnapZoneStyle
}

enum LiquidLayoutRow: Identifiable {
    case full(ProviderID)
    case asymmetricTrio(dual: ProviderID, topBrick: ProviderID, bottomBrick: ProviderID, dualOnLeft: Bool)
    case dualAndSingle(dual: ProviderID, single: ProviderID, dualOnLeft: Bool)
    case brickPair(ProviderID, ProviderID)

    var id: String {
        switch self {
        case .full(let provider):
            return "liquid-full-\(provider.rawValue)"
        case .asymmetricTrio(let dual, let topBrick, let bottomBrick, let dualOnLeft):
            return "liquid-trio-\(dualOnLeft ? "L" : "R")-\(dual.rawValue)-\(topBrick.rawValue)-\(bottomBrick.rawValue)"
        case .dualAndSingle(let dual, let single, let dualOnLeft):
            return "liquid-ds-\(dualOnLeft ? "L" : "R")-\(dual.rawValue)-\(single.rawValue)"
        case .brickPair(let left, let right):
            return "liquid-pair-\(left.rawValue)-\(right.rawValue)"
        }
    }
}

struct LiquidPoolSection: Identifiable {
    let id: String
    let title: String
    let rows: [QuotaRow]

    static func extract(from rows: [QuotaRow]) -> [LiquidPoolSection]? {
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
        return order.map { LiquidPoolSection(id: $0, title: $0, rows: grouped[$0] ?? []) }
    }
}

enum LiquidLayoutMetrics {
    static let rowSpacing: CGFloat = 9
    static let bentoSpacing: CGFloat = 9
    static let contentWidth: CGFloat = 336 // popoverWidth (360) - 24
    static let bentoLeftWidth: CGFloat = floor((contentWidth - bentoSpacing) * 0.58)
    static let bentoRightWidth: CGFloat = contentWidth - bentoSpacing - bentoLeftWidth
    static let halfWidth: CGFloat = (contentWidth - bentoSpacing) / 2.0
}

enum LiquidLayoutEngine {
    static func buildRows(
        pinnedProvider: ProviderID?,
        draggableOrder: [ProviderID],
        snapshots: [ProviderID: ProviderCardSnapshot]
    ) -> [LiquidLayoutRow] {
        var rows: [LiquidLayoutRow] = []

        // 后台选定在菜单栏优先显示的平台固定独占首行，不参与下方积木拖拽混排
        if let pinnedProvider {
            rows.append(.full(pinnedProvider))
        }

        let order = draggableOrder
        var idx = 0

        while idx < order.count {
            let current = order[idx]

            if isDualHorizontalCandidate(current, snapshots: snapshots),
               idx + 2 < order.count,
               isSingleBrickCandidate(order[idx + 1], snapshots: snapshots),
               isSingleBrickCandidate(order[idx + 2], snapshots: snapshots)
            {
                rows.append(.asymmetricTrio(
                    dual: current,
                    topBrick: order[idx + 1],
                    bottomBrick: order[idx + 2],
                    dualOnLeft: true
                ))
                idx += 3
                continue
            }

            if isSingleBrickCandidate(current, snapshots: snapshots),
               idx + 2 < order.count,
               isSingleBrickCandidate(order[idx + 1], snapshots: snapshots),
               isDualHorizontalCandidate(order[idx + 2], snapshots: snapshots)
            {
                rows.append(.asymmetricTrio(
                    dual: order[idx + 2],
                    topBrick: current,
                    bottomBrick: order[idx + 1],
                    dualOnLeft: false
                ))
                idx += 3
                continue
            }

            if isDualHorizontalCandidate(current, snapshots: snapshots),
               idx + 1 < order.count,
               isSingleBrickCandidate(order[idx + 1], snapshots: snapshots)
            {
                rows.append(.dualAndSingle(
                    dual: current,
                    single: order[idx + 1],
                    dualOnLeft: true
                ))
                idx += 2
                continue
            }

            if isSingleBrickCandidate(current, snapshots: snapshots),
               idx + 1 < order.count,
               isDualHorizontalCandidate(order[idx + 1], snapshots: snapshots)
            {
                rows.append(.dualAndSingle(
                    dual: order[idx + 1],
                    single: current,
                    dualOnLeft: false
                ))
                idx += 2
                continue
            }

            if isSingleBrickCandidate(current, snapshots: snapshots),
               idx + 1 < order.count,
               isSingleBrickCandidate(order[idx + 1], snapshots: snapshots)
            {
                rows.append(.brickPair(current, order[idx + 1]))
                idx += 2
                continue
            }

            rows.append(.full(current))
            idx += 1
        }

        return rows
    }

    static func ghostKind(for id: ProviderID, in rows: [LiquidLayoutRow]) -> LiquidGhostKind {
        for row in rows {
            switch row {
            case .full(let provider) where provider == id:
                return .full
            case .asymmetricTrio(let dual, let topBrick, let bottomBrick, _):
                if dual == id { return .compactDual }
                if topBrick == id || bottomBrick == id { return .horizontalBrick }
            case .dualAndSingle(let dual, let single, _):
                if dual == id { return .compactDual }
                if single == id { return .verticalBrick }
            case .brickPair(let left, let right) where left == id || right == id:
                return .horizontalBrick
            default:
                continue
            }
        }
        return .full
    }

    static func estimatedFullHeight(
        for id: ProviderID,
        snapshots: [ProviderID: ProviderCardSnapshot]
    ) -> CGFloat {
        guard let snap = snapshots[id] else { return 72 }
        let extraH = CGFloat(snap.extraMetrics.count) * 18
        if LiquidPoolSection.extract(from: snap.rows) != nil {
            return 172 + extraH
        }
        if snap.rows.count == 2 {
            let hasSlim = snap.rows.contains(where: \.isSlimStrip)
            return (hasSlim ? 128 : 108) + extraH
        }
        if snap.rows.count == 1 && snap.extraMetrics.isEmpty {
            return 62
        }
        return 96 + extraH
    }

    /// 预计算所有可行插入位（0...others.count）在 Bento 网格中的精确目标区域与吸附形态，
    /// 让指针靠近左半/右半/通栏区域时能像 macOS 窗口磁吸一样即时识别并预览目标形态。
    static func buildSnapTargets(
        dragging: ProviderID,
        baseDraggableOrder: [ProviderID],
        startY: CGFloat,
        snapshots: [ProviderID: ProviderCardSnapshot],
        measuredFrames: [ProviderID: CGRect]
    ) -> [LiquidSnapTarget] {
        let others = baseDraggableOrder.filter { $0 != dragging }
        let rowSpacing = LiquidLayoutMetrics.rowSpacing
        let bentoSpacing = LiquidLayoutMetrics.bentoSpacing
        let contentWidth = LiquidLayoutMetrics.contentWidth
        let dualW = LiquidLayoutMetrics.bentoLeftWidth
        let brickW = LiquidLayoutMetrics.bentoRightWidth
        let halfW = LiquidLayoutMetrics.halfWidth

        var targets: [LiquidSnapTarget] = []
        for insertIndex in 0...others.count {
            var candidateOrder = others
            candidateOrder.insert(dragging, at: insertIndex)
            let rows = buildRows(
                pinnedProvider: nil,
                draggableOrder: candidateOrder,
                snapshots: snapshots
            )

            var y = startY
            for row in rows {
                switch row {
                case .full(let id):
                    let h: CGFloat = {
                        if let m = measuredFrames[id], abs(m.width - contentWidth) < 8, m.height > 40 {
                            return m.height
                        }
                        return estimatedFullHeight(for: id, snapshots: snapshots)
                    }()
                    if id == dragging {
                        targets.append(LiquidSnapTarget(
                            order: candidateOrder,
                            targetRect: CGRect(x: 0, y: y, width: contentWidth, height: h),
                            zoneStyle: .fullWidth
                        ))
                    }
                    y += h + rowSpacing

                case .brickPair(let leftID, let rightID):
                    let h: CGFloat = 86
                    if leftID == dragging {
                        targets.append(LiquidSnapTarget(
                            order: candidateOrder,
                            targetRect: CGRect(x: 0, y: y, width: halfW, height: h),
                            zoneStyle: .leftHalf
                        ))
                    } else if rightID == dragging {
                        targets.append(LiquidSnapTarget(
                            order: candidateOrder,
                            targetRect: CGRect(x: halfW + bentoSpacing, y: y, width: halfW, height: h),
                            zoneStyle: .rightHalf
                        ))
                    }
                    y += h + rowSpacing

                case .dualAndSingle(let dualID, let singleID, let dualOnLeft):
                    let extraH = CGFloat(snapshots[dualID]?.extraMetrics.count ?? 0) * 18
                    let h: CGFloat = 152 + extraH
                    if dualOnLeft {
                        if dualID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: 0, y: y, width: dualW, height: h),
                                zoneStyle: .leftHalf
                            ))
                        } else if singleID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: dualW + bentoSpacing, y: y, width: brickW, height: h),
                                zoneStyle: .rightHalf
                            ))
                        }
                    } else {
                        if singleID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: 0, y: y, width: brickW, height: h),
                                zoneStyle: .leftHalf
                            ))
                        } else if dualID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: brickW + bentoSpacing, y: y, width: dualW, height: h),
                                zoneStyle: .rightHalf
                            ))
                        }
                    }
                    y += h + rowSpacing

                case .asymmetricTrio(let dualID, let topBrickID, let bottomBrickID, let dualOnLeft):
                    let extraH = CGFloat(snapshots[dualID]?.extraMetrics.count ?? 0) * 18
                    let h: CGFloat = 166 + extraH
                    let brickH = (h - bentoSpacing) / 2.0
                    if dualOnLeft {
                        if dualID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: 0, y: y, width: dualW, height: h),
                                zoneStyle: .leftHalf
                            ))
                        } else if topBrickID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: dualW + bentoSpacing, y: y, width: brickW, height: brickH),
                                zoneStyle: .rightTopBrick
                            ))
                        } else if bottomBrickID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: dualW + bentoSpacing, y: y + brickH + bentoSpacing, width: brickW, height: brickH),
                                zoneStyle: .rightBottomBrick
                            ))
                        }
                    } else {
                        if topBrickID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: 0, y: y, width: brickW, height: brickH),
                                zoneStyle: .leftTopBrick
                            ))
                        } else if bottomBrickID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: 0, y: y + brickH + bentoSpacing, width: brickW, height: brickH),
                                zoneStyle: .leftBottomBrick
                            ))
                        } else if dualID == dragging {
                            targets.append(LiquidSnapTarget(
                                order: candidateOrder,
                                targetRect: CGRect(x: brickW + bentoSpacing, y: y, width: dualW, height: h),
                                zoneStyle: .rightHalf
                            ))
                        }
                    }
                    y += h + rowSpacing
                }
            }
        }

        // 同一侧的两种排列可能完全重叠，按插入顺序分区，避免原位置始终胜出。
        for i in targets.indices {
            let a = targets[i].targetRect
            let overlap = targets.indices.filter { j in
                let b = targets[j].targetRect
                return a.minX == b.minX && a.minY == b.minY && a.width == b.width
            }
            guard overlap.count > 1 else { continue }
            let step = overlap.map { targets[$0].targetRect.height }.max()! / CGFloat(overlap.count)
            for (rank, j) in overlap.enumerated() {
                targets[j].targetRect.origin.y += CGFloat(rank) * step
                targets[j].targetRect.size.height = step
            }
        }
        return targets
    }

    static func snapIndex(pointer: CGPoint, currentIdx: Int?, snapTargets: [LiquidSnapTarget]) -> Int? {
        var bestIndex: Int?
        var bestScore = CGFloat.greatestFiniteMagnitude

        for (index, target) in snapTargets.enumerated() {
            let rect = target.targetRect
            let dx = max(rect.minX - pointer.x, 0, pointer.x - rect.maxX)
            let dy = max(rect.minY - pointer.y, 0, pointer.y - rect.maxY)
            let edgeDistance = hypot(dx, dy)
            let centerDistance = hypot(pointer.x - rect.midX, pointer.y - rect.midY)
            var score = edgeDistance + centerDistance * 0.16
            if index == currentIdx {
                score -= 12
            }
            if score < bestScore {
                bestScore = score
                bestIndex = index
            }
        }

        return bestIndex
    }

    private static func isSingleBrickCandidate(
        _ id: ProviderID,
        snapshots: [ProviderID: ProviderCardSnapshot]
    ) -> Bool {
        guard let snap = snapshots[id] else { return false }
        return snap.rows.count == 1 && snap.rows.first?.isSlimStrip != true && snap.extraMetrics.isEmpty
    }

    private static func isDualHorizontalCandidate(
        _ id: ProviderID,
        snapshots: [ProviderID: ProviderCardSnapshot]
    ) -> Bool {
        guard let snap = snapshots[id], snap.rows.count == 2 else { return false }
        return LiquidPoolSection.extract(from: snap.rows) == nil
    }
}
