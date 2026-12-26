import AppKit
import SwiftUI
import Testing
@testable import Board

@MainActor
struct DashboardTests {
    @Test(arguments: DashboardLayoutStyle.allCases)
    func render(_ style: DashboardLayoutStyle) throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        settings.dashboardLayoutStyle = style
        settings.menuBarDisplayMode = .specific(providerID: .codex, rowID: "codex-primary", rowLabel: "7d")
        let state = AppState(settings: settings, start: false)
        let reset = Date().addingTimeInterval(23456)
        let week = QuotaRow(id: "week", label: "7d", remainingPercent: 6, resetAt: reset)
        let short = QuotaRow(id: "primary", label: "5h", remainingPercent: 87, resetAt: reset)
        let api = QuotaRow(id: "api", label: "API", remainingPercent: 57.5, resetAt: reset,
                           detailText: "$57.5 / $100", isCompactStrip: true)
        let cursor = try CursorProvider().parse(Data(#"{"individualUsage":{"onDemand":{"used":210}}}"#.utf8),
            auth: CursorResolvedAuth(cookieHeader: "test", sourceLabel: "test", cachedPlan: nil, expiresAt: nil),
            cached: nil, now: Date())
        state.snapshots = [.codex: sample([short, week, api]), .cursor: cursor,
                           .antigravity: sample([short, week], health: .cached(reason: "缓存"), id: .antigravity),
                           .grokBot: sample([week], id: .grokBot)]
        for scheme in [ColorScheme.light, .dark] {
            let view = MenuBarPopoverView(state: state, onOpenSettings: {}, onContentHeightChange: { _ in })
                .background(scheme == .dark ? Color.black : Color.white)
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            #expect(image.width == 720)
            #expect(image.height > 400)
            if let path = ProcessInfo.processInfo.environment["BOARD_TEST_IMAGES"] {
                let url = URL(fileURLWithPath: path).appendingPathComponent("\(style.rawValue)-\(scheme).png")
                try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: url)
            }
        }
    }

    @Test(arguments: LiquidGlassStyle.allCases)
    func renderLiquidGlassTiers(_ tier: LiquidGlassStyle) throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = SettingsStore(defaults: defaults)
        settings.dashboardLayoutStyle = .liquid
        settings.liquidGlassStyle = tier

        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.liquidGlassStyle == tier)

        let state = AppState(settings: reloaded, start: false)
        let reset = Date().addingTimeInterval(23456)
        let week = QuotaRow(id: "week", label: "7d", remainingPercent: 42, resetAt: reset)
        let api = QuotaRow(id: "api", label: "API", remainingPercent: 89, resetAt: reset,
                           detailText: "$89 / $100", isCompactStrip: true)
        state.snapshots = [.codex: sample([week, api]), .grokBot: sample([week], id: .grokBot)]

        for scheme in [ColorScheme.light, .dark] {
            let view = MenuBarPopoverView(state: state, onOpenSettings: {}, onContentHeightChange: { _ in })
                .environment(\.colorScheme, scheme)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            #expect(image.width == 720)
            #expect(image.height > 200)
        }
    }
}
