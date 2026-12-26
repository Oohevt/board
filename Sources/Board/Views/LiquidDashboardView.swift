import AppKit
import SwiftUI

@MainActor
private final class LiquidSlotFrameStore {
    var frames: [ProviderID: CGRect] = [:]
}

struct LiquidDashboardView: View {
    let visibleProviders: [ProviderID]
    let pinnedProvider: ProviderID?
    let snapshots: [ProviderID: ProviderCardSnapshot]
    let threshold: Double
    let now: Date
    let glassStyle: LiquidGlassStyle
    let cancelDragToken: Int
    let onDraggingChange: (Bool) -> Void
    let onReorderVisible: ([ProviderID]) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var slotStore = LiquidSlotFrameStore()
    @State private var gridHeight: CGFloat = 0
    @State private var lockedDragMinHeight: CGFloat?

    // 拖拽态与底层 Bento 网格严格隔离：高频鼠标移动只驱动悬浮幽灵卡片的纯 GPU 变换
    @State private var draggingProvider: ProviderID?
    @State private var draggedSlotFrame: CGRect = .zero
    @State private var draggedGhostKind: LiquidGhostKind = .full
    @State private var dragTranslation: CGSize = .zero
    @State private var minDragTopY: CGFloat = 0
    @State private var previewOrder: [ProviderID]?
    @State private var snapTargets: [LiquidSnapTarget] = []
    @State private var activeSnapIndex: Int?
    @State private var lastSnapChangeTime: Date = .distantPast
    @State private var dragCancelledByKey: Bool = false

    // 松手飞入落位态（Settle Glide）
    @State private var isSettling: Bool = false
    @State private var settleTargetRect: CGRect?
    @State private var settleToken: Int = 0

    nonisolated private static let gridCoordinateSpace = "board.liquidGrid"

    private var lockedPinnedProvider: ProviderID? {
        guard let pinnedProvider, visibleProviders.contains(pinnedProvider) else { return nil }
        return pinnedProvider
    }

    private var baseDraggableProviders: [ProviderID] {
        guard let locked = lockedPinnedProvider else { return visibleProviders }
        return visibleProviders.filter { $0 != locked }
    }

    private var activeDraggableOrder: [ProviderID] {
        previewOrder ?? baseDraggableProviders
    }

    private var canReorder: Bool {
        baseDraggableProviders.count > 1
    }

    private var activeSnapBadge: LiquidSnapZoneStyle {
        guard let idx = activeSnapIndex, snapTargets.indices.contains(idx) else {
            return .fullWidth
        }
        return snapTargets[idx].zoneStyle
    }

    private var ghostDisplayFrame: CGRect {
        if isSettling, let target = settleTargetRect {
            return target
        }
        let rawX = draggedSlotFrame.minX + dragTranslation.width
        let rawY = draggedSlotFrame.minY + dragTranslation.height
        let dampedY: CGFloat = rawY < minDragTopY
            ? minDragTopY + (rawY - minDragTopY) * 0.22
            : rawY

        let minX: CGFloat = -10
        let maxX = max(minX, LiquidLayoutMetrics.contentWidth - draggedSlotFrame.width + 10)
        let dampedX: CGFloat
        if rawX < minX {
            dampedX = minX + (rawX - minX) * 0.25
        } else if rawX > maxX {
            dampedX = maxX + (rawX - maxX) * 0.25
        } else {
            dampedX = rawX
        }
        return CGRect(
            x: dampedX,
            y: dampedY,
            width: draggedSlotFrame.width,
            height: draggedSlotFrame.height
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 底层 Bento 网格：Equatable 严格隔离 dragTranslation，120Hz 拖拽移动期间 0 次重绘
            LiquidBentoGrid(
                pinnedProvider: lockedPinnedProvider,
                draggableOrder: activeDraggableOrder,
                snapshots: snapshots,
                threshold: threshold,
                now: now,
                glassStyle: glassStyle,
                draggingProvider: draggingProvider,
                isSettling: isSettling,
                activeSnapZoneStyle: activeSnapBadge,
                canReorder: canReorder,
                coordinateSpaceName: Self.gridCoordinateSpace,
                slotStore: slotStore
            )
            .equatable()
            .frame(maxWidth: .infinity, minHeight: lockedDragMinHeight, alignment: .top)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: activeDraggableOrder)

            // 顶层悬浮拖拽卡片：一次性 GPU 纹理光栅化，拖拽时微微半透露出下方磁吸区，松手平滑飞入落位
            if let draggingProvider, draggedSlotFrame.width > 1 {
                let frame = ghostDisplayFrame
                let ghostTintOpacity: Double = {
                    switch glassStyle {
                    case .clear: colorScheme == .dark ? 0.52 : 0.62
                    case .regular: colorScheme == .dark ? 0.68 : 0.78
                    case .tinted: colorScheme == .dark ? 0.86 : 0.92
                    }
                }()
                LiquidDragGhostCard(
                    providerID: draggingProvider,
                    kind: draggedGhostKind,
                    snapshot: snapshots[draggingProvider],
                    threshold: threshold,
                    now: now,
                    glassStyle: glassStyle,
                    isHighlighted: pinnedProvider == draggingProvider
                )
                .equatable()
                .frame(width: frame.width, height: frame.height)
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                .drawingGroup()
                .background(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(
                            (colorScheme == .dark ? Color(red: 0.14, green: 0.15, blue: 0.17) : Color.white)
                                .opacity(ghostTintOpacity)
                        )
                        .shadow(
                            color: Color.black.opacity(isSettling ? 0.04 : (colorScheme == .dark ? 0.45 : 0.18)),
                            radius: isSettling ? 4 : 14,
                            x: 0,
                            y: isSettling ? 2 : 7
                        )
                )
                .scaleEffect(isSettling ? 1.0 : 0.92)
                .opacity(isSettling ? 0.96 : 0.88)
                .offset(x: frame.minX, y: frame.minY)
                .allowsHitTesting(false)
                .zIndex(50)
            }
        }
        .environment(\.liquidGlassStyle, glassStyle)
        .coordinateSpace(name: Self.gridCoordinateSpace)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            if newHeight > 1, abs(gridHeight - newHeight) > 0.5 {
                gridHeight = newHeight
            }
        }
        .simultaneousGesture(
            DragGesture(
                minimumDistance: 4,
                coordinateSpace: .named(Self.gridCoordinateSpace)
            )
            .onChanged { value in
                handleDragChanged(value)
            }
            .onEnded { _ in
                handleDragEnded()
            },
            isEnabled: canReorder
        )
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if draggingProvider != nil {
                resetDragState()
            }
        }
        .onChange(of: visibleProviders) { _, newOrder in
            if let draggingProvider, !isSettling, (!newOrder.contains(draggingProvider) || draggingProvider == lockedPinnedProvider) {
                resetDragState()
            }
        }
        .onChange(of: pinnedProvider) { _, _ in
            if draggingProvider != nil {
                resetDragState()
            }
        }
        .onChange(of: cancelDragToken) { _, _ in
            if draggingProvider != nil && !isSettling {
                cancelActiveDragWithBounceBack()
            }
        }
    }

    // MARK: - 120fps Magnetic Snap Drag, Boundary Damping, Settle Glide & Esc Cancel

    private func handleDragChanged(_ value: DragGesture.Value) {
        if dragCancelledByKey {
            return
        }

        if draggingProvider == nil || isSettling {
            let movables = baseDraggableProviders
            guard movables.count > 1,
                  let hitProvider = movables.first(where: { id in
                      slotStore.frames[id]?.contains(value.startLocation) == true
                  }),
                  let startFrame = slotStore.frames[hitProvider]
            else {
                return
            }

            settleToken += 1
            isSettling = false
            settleTargetRect = nil

            let rows = LiquidLayoutEngine.buildRows(
                pinnedProvider: lockedPinnedProvider,
                draggableOrder: movables,
                snapshots: snapshots
            )
            let pinnedBottomY: CGFloat = {
                guard let locked = lockedPinnedProvider else { return 0 }
                if let frame = slotStore.frames[locked], frame.height > 1 {
                    return frame.maxY + LiquidLayoutMetrics.rowSpacing
                }
                return LiquidLayoutEngine.estimatedFullHeight(for: locked, snapshots: snapshots) + LiquidLayoutMetrics.rowSpacing
            }()

            let targets = LiquidLayoutEngine.buildSnapTargets(
                dragging: hitProvider,
                baseDraggableOrder: movables,
                startY: pinnedBottomY,
                snapshots: snapshots,
                measuredFrames: slotStore.frames
            )
            let initialIdx = movables.firstIndex(of: hitProvider) ?? 0

            draggingProvider = hitProvider
            draggedSlotFrame = startFrame
            draggedGhostKind = LiquidLayoutEngine.ghostKind(for: hitProvider, in: rows)
            minDragTopY = lockedPinnedProvider != nil ? pinnedBottomY : -4
            dragTranslation = value.translation
            snapTargets = targets
            activeSnapIndex = min(initialIdx, max(0, targets.count - 1))
            previewOrder = movables
            lockedDragMinHeight = max(gridHeight, startFrame.maxY)
            lastSnapChangeTime = .distantPast
            onDraggingChange(true)
            return
        }

        guard draggingProvider != nil else { return }
        dragTranslation = value.translation

        guard !snapTargets.isEmpty else { return }
        let pointer = value.location
        let currentIdx = activeSnapIndex

        let bestIndex = LiquidLayoutEngine.snapIndex(pointer: pointer, currentIdx: currentIdx, snapTargets: snapTargets)
        if let bestIndex, bestIndex != currentIdx {
            let nowTime = Date()
            guard nowTime.timeIntervalSince(lastSnapChangeTime) > 0.08 else { return }
            lastSnapChangeTime = nowTime
            activeSnapIndex = bestIndex
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                previewOrder = snapTargets[bestIndex].order
            }
        }
    }

    private func handleDragEnded() {
        if dragCancelledByKey {
            dragCancelledByKey = false
            return
        }
        guard let dragged = draggingProvider, !isSettling else {
            resetDragState()
            return
        }

        let targetRect: CGRect = {
            if let measured = slotStore.frames[dragged], measured.width > 1 {
                return measured
            }
            if let idx = activeSnapIndex, snapTargets.indices.contains(idx) {
                return snapTargets[idx].targetRect
            }
            return draggedSlotFrame
        }()

        if let finalDraggable = previewOrder, finalDraggable != baseDraggableProviders {
            let mergedVisible: [ProviderID]
            if let locked = lockedPinnedProvider {
                var cursor = 0
                mergedVisible = visibleProviders.map { id in
                    if id == locked { return locked }
                    defer { cursor += 1 }
                    return finalDraggable[cursor]
                }
            } else {
                mergedVisible = finalDraggable
            }
            onReorderVisible(mergedVisible)
        }

        let destinationOrder = previewOrder ?? baseDraggableProviders
        let destinationRows = LiquidLayoutEngine.buildRows(
            pinnedProvider: lockedPinnedProvider,
            draggableOrder: destinationOrder,
            snapshots: snapshots
        )
        let destinationKind = LiquidLayoutEngine.ghostKind(for: dragged, in: destinationRows)

        beginSettleGlide(to: targetRect, targetKind: destinationKind, revertingOrder: false)
    }

    private func cancelActiveDragWithBounceBack() {
        dragCancelledByKey = true
        beginSettleGlide(to: draggedSlotFrame, targetKind: nil, revertingOrder: true)
    }

    private func beginSettleGlide(
        to destinationRect: CGRect,
        targetKind: LiquidGhostKind?,
        revertingOrder: Bool
    ) {
        onDraggingChange(false)
        settleToken += 1
        let token = settleToken

        withAnimation(.spring(response: 0.20, dampingFraction: 0.86)) {
            if revertingOrder {
                previewOrder = nil
            }
            if let targetKind {
                draggedGhostKind = targetKind
            }
            isSettling = true
            settleTargetRect = destinationRect
        }

        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(195))
            guard settleToken == token else { return }
            withAnimation(.easeOut(duration: 0.14)) {
                draggingProvider = nil
                isSettling = false
                settleTargetRect = nil
                previewOrder = nil
                snapTargets = []
                activeSnapIndex = nil
                dragTranslation = .zero
                lockedDragMinHeight = nil
            }
        }
    }

    private func resetDragState() {
        settleToken += 1
        dragCancelledByKey = false
        onDraggingChange(false)
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            draggingProvider = nil
            isSettling = false
            settleTargetRect = nil
            previewOrder = nil
            snapTargets = []
            activeSnapIndex = nil
            dragTranslation = .zero
            lockedDragMinHeight = nil
        }
    }
}

// MARK: - Isolated Bento Grid (Zero Re-renders During High-Frequency Drag Movement)

private struct LiquidBentoGrid: View, Equatable {
    let pinnedProvider: ProviderID?
    let draggableOrder: [ProviderID]
    let snapshots: [ProviderID: ProviderCardSnapshot]
    let threshold: Double
    let now: Date
    let glassStyle: LiquidGlassStyle
    let draggingProvider: ProviderID?
    let isSettling: Bool
    let activeSnapZoneStyle: LiquidSnapZoneStyle
    let canReorder: Bool
    let coordinateSpaceName: String
    let slotStore: LiquidSlotFrameStore

    nonisolated static func == (lhs: LiquidBentoGrid, rhs: LiquidBentoGrid) -> Bool {
        lhs.pinnedProvider == rhs.pinnedProvider
            && lhs.draggableOrder == rhs.draggableOrder
            && lhs.snapshots == rhs.snapshots
            && lhs.threshold == rhs.threshold
            && lhs.now == rhs.now
            && lhs.glassStyle == rhs.glassStyle
            && lhs.draggingProvider == rhs.draggingProvider
            && lhs.isSettling == rhs.isSettling
            && lhs.activeSnapZoneStyle == rhs.activeSnapZoneStyle
            && lhs.canReorder == rhs.canReorder
    }

    var body: some View {
        let rows = LiquidLayoutEngine.buildRows(
            pinnedProvider: pinnedProvider,
            draggableOrder: draggableOrder,
            snapshots: snapshots
        )
        VStack(spacing: LiquidLayoutMetrics.rowSpacing) {
            ForEach(rows) { layoutRow in
                rowView(for: layoutRow)
            }
        }
    }

    @ViewBuilder
    private func rowView(for layoutRow: LiquidLayoutRow) -> some View {
        switch layoutRow {
        case .full(let providerID):
            slotContainer(for: providerID) {
                LiquidFullWidthCard(
                    providerID: providerID,
                    snapshot: snapshots[providerID],
                    threshold: threshold,
                    now: now,
                    isHighlighted: pinnedProvider == providerID
                )
            }

        case .asymmetricTrio(let dualID, let topBrickID, let bottomBrickID, let dualOnLeft):
            let dualColumn = slotContainer(for: dualID) {
                LiquidCompactDualCard(
                    providerID: dualID,
                    snapshot: snapshots[dualID],
                    threshold: threshold,
                    now: now,
                    isHighlighted: pinnedProvider == dualID
                )
            }
            .frame(width: LiquidLayoutMetrics.bentoLeftWidth)
            .frame(maxHeight: .infinity)

            let bricksColumn = VStack(spacing: LiquidLayoutMetrics.bentoSpacing) {
                slotContainer(for: topBrickID) {
                    LiquidFluidBrickCard(
                        providerID: topBrickID,
                        snapshot: snapshots[topBrickID],
                        threshold: threshold,
                        now: now,
                        axis: .horizontal,
                        minHeight: 78,
                        isHighlighted: pinnedProvider == topBrickID
                    )
                }
                slotContainer(for: bottomBrickID) {
                    LiquidFluidBrickCard(
                        providerID: bottomBrickID,
                        snapshot: snapshots[bottomBrickID],
                        threshold: threshold,
                        now: now,
                        axis: .horizontal,
                        minHeight: 78,
                        isHighlighted: pinnedProvider == bottomBrickID
                    )
                }
            }
            .frame(width: LiquidLayoutMetrics.bentoRightWidth)
            .frame(maxHeight: .infinity)

            HStack(alignment: .top, spacing: LiquidLayoutMetrics.bentoSpacing) {
                if dualOnLeft {
                    dualColumn
                    bricksColumn
                } else {
                    bricksColumn
                    dualColumn
                }
            }
            .fixedSize(horizontal: false, vertical: true)

        case .dualAndSingle(let dualID, let singleID, let dualOnLeft):
            let dualColumn = slotContainer(for: dualID) {
                LiquidCompactDualCard(
                    providerID: dualID,
                    snapshot: snapshots[dualID],
                    threshold: threshold,
                    now: now,
                    isHighlighted: pinnedProvider == dualID
                )
            }
            .frame(width: LiquidLayoutMetrics.bentoLeftWidth)
            .frame(maxHeight: .infinity)

            let uprightColumn = slotContainer(for: singleID) {
                LiquidFluidBrickCard(
                    providerID: singleID,
                    snapshot: snapshots[singleID],
                    threshold: threshold,
                    now: now,
                    axis: .vertical,
                    minHeight: 146,
                    isHighlighted: pinnedProvider == singleID
                )
            }
            .frame(width: LiquidLayoutMetrics.bentoRightWidth)
            .frame(maxHeight: .infinity)

            HStack(alignment: .top, spacing: LiquidLayoutMetrics.bentoSpacing) {
                if dualOnLeft {
                    dualColumn
                    uprightColumn
                } else {
                    uprightColumn
                    dualColumn
                }
            }
            .fixedSize(horizontal: false, vertical: true)

        case .brickPair(let leftID, let rightID):
            HStack(alignment: .top, spacing: LiquidLayoutMetrics.bentoSpacing) {
                slotContainer(for: leftID) {
                    LiquidFluidBrickCard(
                        providerID: leftID,
                        snapshot: snapshots[leftID],
                        threshold: threshold,
                        now: now,
                        axis: .horizontal,
                        minHeight: 84,
                        isHighlighted: pinnedProvider == leftID
                    )
                }
                slotContainer(for: rightID) {
                    LiquidFluidBrickCard(
                        providerID: rightID,
                        snapshot: snapshots[rightID],
                        threshold: threshold,
                        now: now,
                        axis: .horizontal,
                        minHeight: 84,
                        isHighlighted: pinnedProvider == rightID
                    )
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func slotContainer<Content: View>(
        for providerID: ProviderID,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let isLocked = providerID == pinnedProvider
        let isMovable = canReorder && !isLocked
        let isBeingDragged = draggingProvider == providerID
        let space = coordinateSpaceName
        let store = slotStore

        return content()
            .opacity(isBeingDragged ? 0.0 : 1.0)
            .overlay {
                if isBeingDragged && !isSettling {
                    LiquidDropSlotPlaceholder(zoneStyle: activeSnapZoneStyle)
                }
            }
            .pointerStyle(
                (draggingProvider != nil && !isSettling)
                    ? .grabActive
                    : (isMovable ? .grabIdle : .default)
            )
            .onGeometryChange(for: CGRect.self) { proxy in
                proxy.frame(in: .named(space))
            } action: { rect in
                if rect.width > 1, rect.height > 1 {
                    store.frames[providerID] = rect
                }
            }
    }
}

private struct LiquidDropSlotPlaceholder: View {
    let zoneStyle: LiquidSnapZoneStyle
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let accent = colorScheme == .dark
            ? Color(red: 0.420, green: 0.860, blue: 0.700)
            : Color(red: 0.231, green: 0.620, blue: 0.482)

        ZStack {
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(accent.opacity(colorScheme == .dark ? 0.16 : 0.13))
                .shadow(color: accent.opacity(colorScheme == .dark ? 0.22 : 0.14), radius: 8, x: 0, y: 2)

            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(
                    accent.opacity(colorScheme == .dark ? 0.68 : 0.62),
                    lineWidth: 1.5
                )

            HStack(spacing: 5) {
                Image(systemName: zoneStyle.symbolName)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)

                Text(zoneStyle.caption)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(
                        colorScheme == .dark
                            ? Color(red: 0.770, green: 0.960, blue: 0.885)
                            : Color(red: 0.071, green: 0.286, blue: 0.212)
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(colorScheme == .dark ? Color.black.opacity(0.42) : Color.white.opacity(0.86))
            )
        }
    }
}

private struct LiquidDragGhostCard: View, Equatable {
    let providerID: ProviderID
    let kind: LiquidGhostKind
    let snapshot: ProviderCardSnapshot?
    let threshold: Double
    let now: Date
    let glassStyle: LiquidGlassStyle
    let isHighlighted: Bool

    nonisolated static func == (lhs: LiquidDragGhostCard, rhs: LiquidDragGhostCard) -> Bool {
        lhs.providerID == rhs.providerID
            && lhs.kind == rhs.kind
            && lhs.snapshot == rhs.snapshot
            && lhs.threshold == rhs.threshold
            && lhs.now == rhs.now
            && lhs.glassStyle == rhs.glassStyle
            && lhs.isHighlighted == rhs.isHighlighted
    }

    var body: some View {
        switch kind {
        case .full:
            LiquidFullWidthCard(
                providerID: providerID,
                snapshot: snapshot,
                threshold: threshold,
                now: now,
                isHighlighted: isHighlighted
            )
        case .compactDual:
            LiquidCompactDualCard(
                providerID: providerID,
                snapshot: snapshot,
                threshold: threshold,
                now: now,
                isHighlighted: isHighlighted
            )
        case .horizontalBrick:
            LiquidFluidBrickCard(
                providerID: providerID,
                snapshot: snapshot,
                threshold: threshold,
                now: now,
                axis: .horizontal,
                minHeight: 0,
                isHighlighted: isHighlighted
            )
        case .verticalBrick:
            LiquidFluidBrickCard(
                providerID: providerID,
                snapshot: snapshot,
                threshold: threshold,
                now: now,
                axis: .vertical,
                minHeight: 0,
                isHighlighted: isHighlighted
            )
        }
    }
}
