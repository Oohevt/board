import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    let state: AppState
    let onOpenSettings: () -> Void
    let onContentHeightChange: (CGFloat) -> Void

    @Environment(\.colorScheme) private var colorScheme

    @State private var cardHeights: [ProviderID: CGFloat] = [:]
    @State private var hoveredProvider: ProviderID?
    @State private var draggingProvider: ProviderID?
    @GestureState private var barGestureActive = false
    @State private var barDragCancelled = false
    @State private var dragSourceIndex: Int?
    @State private var dragTargetIndex: Int?
    @State private var dragTranslationY: CGFloat = 0
    @State private var settlingProvider: ProviderID?
    @State private var settlingOffsetY: CGFloat = 0
    @State private var isSettlingElevated: Bool = false
    @State private var settleToken: Int = 0
    @State private var cardsContentHeight: CGFloat = 0

    static let popoverWidth: CGFloat = 360
    static let outerCornerRadius: CGFloat = 22
    private static let cardSpacing: CGFloat = 10
    private static let cardStackCoordinateSpace = "board.cardStack"

    private var maxCardsHeight: CGFloat {
        let screenHeight = state.screenHeight
        return max(200, screenHeight - 96)
    }

    private var outerBorderColor: Color {
        if usesNativeGlassPopoverBorder {
            return colorScheme == .dark
                ? Color.white.opacity(0.14)
                : Color.black.opacity(0.11)
        }
        return colorScheme == .dark
            ? Color.white.opacity(0.14)
            : Color.black.opacity(0.08)
    }

    var body: some View {
        VStack(spacing: 0) {
            let visible = state.settings.visibleProviders
            if visible.isEmpty {
                VStack(spacing: 10) {
                    Text("已隐藏所有平台")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    Button("打开设置启用平台") {
                        onOpenSettings()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            } else {
                switch state.settings.dashboardLayoutStyle {
                case .rings:
                    let ringsContent = RingDashboardView(
                        visibleProviders: visible,
                        pinnedProvider: state.settings.menuBarDisplayMode.selectedProvider,
                        snapshots: state.snapshots,
                        threshold: state.settings.lowQuotaThreshold,
                        now: state.now
                    )
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        if newHeight > 0, abs(cardsContentHeight - newHeight) > 0.5 {
                            cardsContentHeight = newHeight
                        }
                    }

                    if cardsContentHeight > maxCardsHeight {
                        ScrollView(.vertical) {
                            ringsContent
                        }
                        .frame(height: maxCardsHeight)
                    } else {
                        ringsContent
                    }

                case .liquid:
                    let liquidContent = LiquidDashboardView(
                        visibleProviders: visible,
                        pinnedProvider: state.settings.menuBarDisplayMode.selectedProvider,
                        snapshots: state.snapshots,
                        threshold: state.settings.lowQuotaThreshold,
                        now: state.now,
                        glassStyle: state.settings.liquidGlassStyle,
                        cancelDragToken: state.cancelDashboardDragToken,
                        onDraggingChange: { dragging in
                            state.isDraggingDashboardCard = dragging
                        },
                        onReorderVisible: { reordered in
                            state.settings.applyVisibleOrder(reordered)
                        }
                    )
                    .padding(.horizontal, 12)
                    .padding(.top, 12)
                    .padding(.bottom, 7)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        if newHeight > 0, abs(cardsContentHeight - newHeight) > 0.5 {
                            cardsContentHeight = newHeight
                        }
                    }

                    if cardsContentHeight > maxCardsHeight {
                        ScrollView(.vertical) {
                            liquidContent
                        }
                        .frame(height: maxCardsHeight)
                    } else {
                        liquidContent
                    }

                case .bars:
                    let canReorder = visible.count > 1
                    let cardsStack = VStack(spacing: Self.cardSpacing) {
                        ForEach(Array(visible.enumerated()), id: \.element.id) { index, providerID in
                            let isActivelyDragging = draggingProvider == providerID
                            let isElevated = isActivelyDragging || (settlingProvider == providerID && isSettlingElevated)
                            let isDimmedByOtherDrag = draggingProvider != nil && draggingProvider != providerID
                            let isHovering = hoveredProvider == providerID && (draggingProvider == nil || isActivelyDragging)

                            ProviderCardView(
                                providerID: providerID,
                                snapshot: state.snapshots[providerID],
                                threshold: state.settings.lowQuotaThreshold,
                                now: state.now,
                                isReorderable: canReorder,
                                isDragging: isElevated,
                                isHovering: isHovering,
                                isDimmedByOtherDrag: isDimmedByOtherDrag
                            )
                            .onGeometryChange(for: CGFloat.self) { proxy in
                                proxy.size.height
                            } action: { height in
                                if height > 0, abs((cardHeights[providerID] ?? 0) - height) > 0.5 {
                                    cardHeights[providerID] = height
                                }
                            }
                            .offset(y: cardOffsetY(for: providerID, index: index))
                            .zIndex(cardZIndex(for: providerID))
                            .onHover { inside in
                                if inside {
                                    hoveredProvider = providerID
                                } else if hoveredProvider == providerID {
                                    hoveredProvider = nil
                                }
                            }
                            .pointerStyle(canReorder ? (isActivelyDragging ? .grabActive : .grabIdle) : .default)
                            .gesture(
                                DragGesture(
                                    minimumDistance: 4,
                                    coordinateSpace: .named(Self.cardStackCoordinateSpace)
                                )
                                .updating($barGestureActive) { _, active, _ in active = true }
                                .onChanged { value in
                                    handleDragChanged(providerID: providerID, value: value, visible: visible)
                                }
                                .onEnded { _ in
                                    handleDragEnded(providerID: providerID, visible: visible)
                                },
                                isEnabled: canReorder
                            )
                        }
                    }
                    .coordinateSpace(name: Self.cardStackCoordinateSpace)
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                    .padding(.bottom, 12)
                    .onGeometryChange(for: CGFloat.self) { proxy in
                        proxy.size.height
                    } action: { newHeight in
                        if newHeight > 0, abs(cardsContentHeight - newHeight) > 0.5 {
                            cardsContentHeight = newHeight
                        }
                    }
                    .onChange(of: barGestureActive) { _, active in
                        if !active { barDragCancelled = false }
                    }
                    .onChange(of: state.cancelDashboardDragToken) { _, _ in
                        if draggingProvider != nil {
                            barDragCancelled = barGestureActive
                            resetDragState()
                        }
                    }
                    .onChange(of: visible) { _, _ in
                        if draggingProvider != nil {
                            resetDragState()
                        }
                    }

                    if cardsContentHeight > maxCardsHeight {
                        ScrollView(.vertical) {
                            cardsStack
                        }
                        .frame(height: maxCardsHeight)
                    } else {
                        cardsStack
                    }
                }
            }

            if state.settings.dashboardLayoutStyle == .liquid {
                liquidDockFooter
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
            } else {
                footer
                    .padding(.leading, 16)
                    .padding(.trailing, 14)
                    .padding(.bottom, 14)
            }
        }
        .frame(width: Self.popoverWidth)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            onContentHeightChange(newHeight)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            hoveredProvider = nil
            barDragCancelled = false
            if draggingProvider != nil || settlingProvider != nil {
                resetDragState()
            }
        }
        .clipShape(
            RoundedRectangle(
                cornerRadius: Self.outerCornerRadius,
                style: usesNativeGlassPopoverBorder ? .continuous : .circular
            )
        )
        .overlay {
            RoundedRectangle(
                cornerRadius: Self.outerCornerRadius,
                style: usesNativeGlassPopoverBorder ? .continuous : .circular
            )
            .strokeBorder(outerBorderColor, lineWidth: 0.5)
            .allowsHitTesting(false)
        }
    }

    private var usesNativeGlassPopoverBorder: Bool {
        if #available(macOS 26.0, *) {
            return state.settings.dashboardLayoutStyle == .liquid
        }
        return false
    }

    // MARK: - Card Drag Reordering

    private func cardHeight(for id: ProviderID) -> CGFloat {
        cardHeights[id] ?? 86
    }

    private func prefixHeight(of providers: [ProviderID], count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let limit = min(count, providers.count)
        var y: CGFloat = 0
        for idx in 0..<limit {
            y += cardHeight(for: providers[idx]) + Self.cardSpacing
        }
        return y
    }

    private func totalStackHeight(of providers: [ProviderID]) -> CGFloat {
        guard !providers.isEmpty else { return 0 }
        let sum = providers.reduce(CGFloat(0)) { $0 + cardHeight(for: $1) }
        return sum + CGFloat(providers.count - 1) * Self.cardSpacing
    }

    private func cardOffsetY(for id: ProviderID, index: Int) -> CGFloat {
        if draggingProvider == id {
            return dragTranslationY
        }
        if settlingProvider == id {
            return settlingOffsetY
        }
        guard let dragged = draggingProvider,
              let sourceIdx = dragSourceIndex,
              let targetIdx = dragTargetIndex
        else {
            return 0
        }
        let step = cardHeight(for: dragged) + Self.cardSpacing
        if targetIdx > sourceIdx && index > sourceIdx && index <= targetIdx {
            return -step
        }
        if targetIdx < sourceIdx && index >= targetIdx && index < sourceIdx {
            return step
        }
        return 0
    }

    private func cardZIndex(for id: ProviderID) -> Double {
        if draggingProvider == id { return 10 }
        if settlingProvider == id { return 5 }
        return 0
    }

    private func handleDragChanged(
        providerID: ProviderID,
        value: DragGesture.Value,
        visible: [ProviderID]
    ) {
        guard !barDragCancelled else { return }
        if draggingProvider != nil && !state.isDraggingDashboardCard { return }
        if draggingProvider == nil {
            guard visible.count > 1, let sourceIdx = visible.firstIndex(of: providerID) else {
                return
            }
            settleToken += 1
            settlingProvider = nil
            settlingOffsetY = 0
            isSettlingElevated = false
            state.isDraggingDashboardCard = true
            draggingProvider = providerID
            dragSourceIndex = sourceIdx
            dragTargetIndex = sourceIdx
        }

        guard draggingProvider == providerID,
              let sourceIdx = dragSourceIndex,
              var currentTarget = dragTargetIndex
        else {
            return
        }

        let sourceMinY = prefixHeight(of: visible, count: sourceIdx)
        let draggedHeight = cardHeight(for: providerID)
        let stackHeight = totalStackHeight(of: visible)
        let minAllowedY: CGFloat = -6
        let maxAllowedY: CGFloat = max(0, stackHeight - draggedHeight) + 6

        let visualMinY = min(max(sourceMinY + value.translation.height, minAllowedY), maxAllowedY)
        dragTranslationY = visualMinY - sourceMinY

        let others = visible.filter { $0 != providerID }
        while currentTarget < others.count {
            let baseY = prefixHeight(of: others, count: currentTarget)
            let neighborHeight = cardHeight(for: others[currentTarget])
            if visualMinY > baseY + neighborHeight / 2 + Self.cardSpacing {
                currentTarget += 1
            } else {
                break
            }
        }
        while currentTarget > 0 {
            let prevIdx = currentTarget - 1
            let baseY = prefixHeight(of: others, count: prevIdx)
            let neighborHeight = cardHeight(for: others[prevIdx])
            if visualMinY < baseY + neighborHeight / 2 {
                currentTarget -= 1
            } else {
                break
            }
        }

        if currentTarget != dragTargetIndex {
            NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
            withAnimation(.snappy(duration: 0.22, extraBounce: 0.04)) {
                dragTargetIndex = currentTarget
            }
        }
    }

    private func handleDragEnded(providerID: ProviderID, visible: [ProviderID]) {
        barDragCancelled = false
        defer { state.isDraggingDashboardCard = false }
        guard state.isDraggingDashboardCard, draggingProvider == providerID,
              let sourceIdx = dragSourceIndex,
              let targetIdx = dragTargetIndex
        else {
            resetDragState()
            return
        }

        let sourceMinY = prefixHeight(of: visible, count: sourceIdx)
        let currentVisualMinY = sourceMinY + dragTranslationY
        let others = visible.filter { $0 != providerID }
        let finalMinY = prefixHeight(of: others, count: targetIdx)
        let remainingOffset = currentVisualMinY - finalMinY

        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            if targetIdx != sourceIdx {
                state.settings.moveVisibleProvider(providerID, toVisibleIndex: targetIdx)
            }
            draggingProvider = nil
            dragSourceIndex = nil
            dragTargetIndex = nil
            dragTranslationY = 0
            settlingProvider = providerID
            settlingOffsetY = remainingOffset
            isSettlingElevated = true
        }

        settleToken += 1
        let token = settleToken
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            guard settleToken == token, settlingProvider == providerID else { return }
            withAnimation(.snappy(duration: 0.22, extraBounce: 0.02)) {
                settlingOffsetY = 0
                isSettlingElevated = false
            } completion: {
                if settleToken == token && settlingProvider == providerID {
                    settlingProvider = nil
                }
            }
        }
    }

    private func resetDragState() {
        state.isDraggingDashboardCard = false
        settleToken += 1
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            draggingProvider = nil
            dragSourceIndex = nil
            dragTargetIndex = nil
            dragTranslationY = 0
            settlingProvider = nil
            settlingOffsetY = 0
            isSettlingElevated = false
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Group {
                if state.isRefreshing {
                    Text("刷新中…")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                } else if let updated = state.lastUpdatedAt {
                    Text("更新于 \(DurationFormatter.relativeAge(since: updated, now: state.now))")
                        .font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)

            Spacer()

            Button {
                state.triggerRefresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .regular))
                    .symbolEffect(.rotate, options: .repeating, isActive: state.isRefreshing)
            }
            .buttonStyle(HoverIconButtonStyle())
            .disabled(state.isRefreshing)
            .help("立即刷新全部额度 (⌘R)")

            Button {
                onOpenSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .regular))
            }
            .buttonStyle(HoverIconButtonStyle())
            .help("偏好设置 (⌘,)")
        }
        .frame(height: 26)
    }

    private var liquidDockFooter: some View {
        HStack {
            Spacer(minLength: 0)

            HStack(spacing: 6.5) {
                Group {
                    if state.isRefreshing {
                        Text("刷新中…")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                    } else if let updated = state.lastUpdatedAt {
                        Text("更新于 \(DurationFormatter.relativeAge(since: updated, now: state.now))")
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                    } else {
                        Text("Board")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(BoardPalette.secondaryText(for: colorScheme))
                    }
                }
                .lineLimit(1)

                Rectangle()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.09))
                    .frame(width: 0.75, height: 10)

                HStack(spacing: 3) {
                    Button {
                        state.triggerRefresh()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10, weight: .medium))
                            .offset(y: -1)
                            .symbolEffect(.rotate, options: .repeating, isActive: state.isRefreshing)
                    }
                    .buttonStyle(LiquidDockIconButtonStyle())
                    .disabled(state.isRefreshing)
                    .help("立即刷新全部额度 (⌘R)")

                    Button {
                        onOpenSettings()
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .buttonStyle(LiquidDockIconButtonStyle())
                    .help("偏好设置 (⌘,)")
                }
            }
            .padding(.leading, 10)
            .padding(.trailing, 3)
            .frame(height: 24)
            .modifier(LiquidDockGlassCapsuleModifier(glassStyle: state.settings.liquidGlassStyle))

            Spacer(minLength: 0)
        }
    }
}

private struct LiquidDockGlassCapsuleModifier: ViewModifier {
    let glassStyle: LiquidGlassStyle
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content
                .glassEffect(resolvedGlass, in: .capsule)
                .overlay(
                    Capsule()
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.09),
                            lineWidth: 0.5
                        )
                        .allowsHitTesting(false)
                )
        } else {
            content
                .background(
                    Capsule()
                        .fill(colorScheme == .dark ? Color.white.opacity(0.085) : Color.white.opacity(0.90))
                        .shadow(
                            color: colorScheme == .dark ? .clear : Color.black.opacity(0.045),
                            radius: 4,
                            x: 0,
                            y: 1.5
                        )
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            colorScheme == .dark ? Color.white.opacity(0.11) : Color.black.opacity(0.06),
                            lineWidth: 0.6
                        )
                )
        }
    }

    @available(macOS 26.0, *)
    private var resolvedGlass: Glass {
        switch glassStyle {
        case .clear:
            let tint = colorScheme == .dark
                ? Color.white.opacity(0.05)
                : Color.white.opacity(0.42)
            return .clear.tint(tint).interactive()
        case .regular:
            let tint = colorScheme == .dark
                ? Color.white.opacity(0.08)
                : Color.white.opacity(0.68)
            return .regular.tint(tint).interactive()
        case .tinted:
            let tint = colorScheme == .dark
                ? Color(red: 0.14, green: 0.16, blue: 0.20).opacity(0.54)
                : Color.white.opacity(0.86)
            return .regular.tint(tint).interactive()
        }
    }
}

private struct LiquidDockIconButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var colorScheme
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(
                hovering
                    ? BoardPalette.primaryText(for: colorScheme)
                    : BoardPalette.secondaryText(for: colorScheme)
            )
            .frame(width: 18, height: 18)
            .background(
                Circle()
                    .fill(buttonFill(isPressed: configuration.isPressed))
            )
            .contentShape(Circle())
            .onHover { hovering = $0 }
    }

    private func buttonFill(isPressed: Bool) -> Color {
        if isPressed {
            return colorScheme == .dark ? Color.white.opacity(0.20) : Color.black.opacity(0.12)
        }
        if hovering {
            return colorScheme == .dark ? Color.white.opacity(0.14) : Color(red: 0.89, green: 0.92, blue: 0.94)
        }
        return colorScheme == .dark ? Color.white.opacity(0.08) : Color(red: 0.937, green: 0.953, blue: 0.965)
    }
}

private struct HoverIconButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovering ? .primary : .secondary)
            .frame(width: 26, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        configuration.isPressed
                            ? Color.primary.opacity(0.12)
                            : (hovering ? Color.primary.opacity(0.065) : Color.clear)
                    )
            )
            .contentShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .onHover { hovering = $0 }
    }
}
