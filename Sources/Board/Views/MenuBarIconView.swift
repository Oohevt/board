import AppKit
import SwiftUI

struct MenuBarIconView: View {
    let hasAlert: Bool

    var body: some View {
        Image(nsImage: MenuBarIconRenderer.render(hasAlert: hasAlert))
            .accessibilityLabel(hasAlert ? "Board · 存在低额度提醒" : "Board")
    }
}

enum MenuBarIconRenderer {
    static func renderTemplate() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            let bars: [(y: CGFloat, width: CGFloat, alpha: CGFloat)] = [
                (12.2, 12.6, 0.95),
                (7.8, 9.4, 0.72),
                (3.4, 6.2, 0.48)
            ]

            for bar in bars {
                NSColor.black.withAlphaComponent(bar.alpha).setFill()
                let barRect = NSRect(x: 2.2, y: bar.y, width: bar.width, height: 2.3)
                NSBezierPath(roundedRect: barRect, xRadius: 1.15, yRadius: 1.15).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    static func render(hasAlert: Bool) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let barColor = hasAlert ? NSColor.labelColor : NSColor.black
            let bars: [(y: CGFloat, width: CGFloat, alpha: CGFloat)] = [
                (12.2, 12.6, 0.95),
                (7.8, 9.4, 0.72),
                (3.4, 6.2, 0.48)
            ]

            for bar in bars {
                barColor.withAlphaComponent(bar.alpha).setFill()
                let barRect = NSRect(x: 2.2, y: bar.y, width: bar.width, height: 2.3)
                NSBezierPath(roundedRect: barRect, xRadius: 1.15, yRadius: 1.15).fill()
            }

            if hasAlert {
                NSColor.systemRed.setFill()
                let dotRect = NSRect(x: 13.0, y: 12.8, width: 4.4, height: 4.4)
                NSBezierPath(ovalIn: dotRect).fill()
            }
            return true
        }
        image.isTemplate = !hasAlert
        return image
    }
}
