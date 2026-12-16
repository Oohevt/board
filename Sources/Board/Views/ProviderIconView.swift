import AppKit
import SwiftUI

struct ProviderIconView: View {
    let providerID: ProviderID
    var size: CGFloat = 17

    @Environment(\.colorScheme) private var colorScheme

    private var assetName: String {
        switch providerID {
        case .cursor: "logo-cursor"
        case .grokBot: "logo-grokbot"
        case .codex: "logo-codex"
        case .antigravity: "logo-antigravity"
        }
    }

    private var isMonochromeTemplate: Bool {
        switch providerID {
        case .cursor, .codex: true
        case .grokBot, .antigravity: false
        }
    }

    var body: some View {
        Group {
            if let image = Self.loadImage(named: assetName) {
                if isMonochromeTemplate {
                    Image(nsImage: image)
                        .renderingMode(.template)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .foregroundStyle(colorScheme == .dark ? Color.white.opacity(0.92) : Color(red: 0.12, green: 0.12, blue: 0.14))
                } else if providerID == .grokBot {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                                .strokeBorder(
                                    colorScheme == .dark ? Color.white.opacity(0.18) : Color.black.opacity(0.10),
                                    lineWidth: 0.5
                                )
                        )
                } else {
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                }
            } else {
                Image(systemName: "app.fill")
                    .font(.system(size: size * 0.75))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }

    @MainActor
    private static var imageCache: [String: NSImage] = [:]

    @MainActor
    private static func loadImage(named name: String) -> NSImage? {
        if let cached = imageCache[name] {
            return cached
        }
        if let url = Bundle.main.url(forResource: name, withExtension: "png"),
           let image = NSImage(contentsOf: url)
        {
            imageCache[name] = image
            return image
        }
        if let url = Bundle.module.url(forResource: name, withExtension: "png"),
           let image = NSImage(contentsOf: url)
        {
            imageCache[name] = image
            return image
        }
        return nil
    }
}
