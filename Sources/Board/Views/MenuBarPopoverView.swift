import AppKit
import SwiftUI

struct MenuBarPopoverView: View {
    let state: AppState
    let onOpenSettings: () -> Void
    let onContentHeightChange: (CGFloat) -> Void

    @Environment(\.colorScheme) private var colorScheme

    static let popoverWidth: CGFloat = 360
    static let outerCornerRadius: CGFloat = 22

    private var outerBorderColor: Color {
        colorScheme == .dark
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
                VStack(spacing: 10) {
                    ForEach(visible) { providerID in
                        ProviderCardView(
                            providerID: providerID,
                            snapshot: state.snapshots[providerID],
                            threshold: state.settings.lowQuotaThreshold,
                            now: state.now
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 12)
            }

            footer
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
        }
        .frame(width: Self.popoverWidth)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { newHeight in
            onContentHeightChange(newHeight)
        }
        .clipShape(RoundedRectangle(cornerRadius: Self.outerCornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Self.outerCornerRadius, style: .continuous)
                .strokeBorder(outerBorderColor, lineWidth: 0.5)
                .allowsHitTesting(false)
        )
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if state.isRefreshing {
                Text("刷新中…")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else if let updated = state.lastUpdatedAt {
                Text("更新于 \(DurationFormatter.relativeAge(since: updated, now: state.now))")
                    .font(.system(size: 11.5).monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Button {
                state.triggerRefresh()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .regular))
                    .rotationEffect(.degrees(state.isRefreshing ? 360 : 0))
                    .animation(
                        state.isRefreshing
                            ? .linear(duration: 0.85).repeatForever(autoreverses: false)
                            : .default,
                        value: state.isRefreshing
                    )
            }
            .buttonStyle(HoverIconButtonStyle())
            .disabled(state.isRefreshing)
            .help("立即刷新全部额度")

            Button {
                onOpenSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .regular))
            }
            .buttonStyle(HoverIconButtonStyle())
            .help("偏好设置")
        }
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
            .onHover { hovering = $0 }
    }
}
