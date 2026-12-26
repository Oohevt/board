import AppKit

@MainActor
enum MenuBarIconRenderer {
    private static let canvasSize = NSSize(width: 18, height: 18)
    private static let center = NSPoint(x: 9, y: 9)
    private static let radius: CGFloat = 6.2
    private static let strokeWidth: CGFloat = 2.0
    private static let centerDotRadius: CGFloat = 1.6
    static let refreshFrameCount = 15

    private struct GaugeCacheKey: Hashable {
        let percentBucket: Int // -1 = nil, 0...100
        let isLow: Bool
    }

    private static var gaugeCache: [GaugeCacheKey: NSImage] = [:]
    private static var cachedRefreshFrames: [NSImage]?

    /// 静态刻度环：外圈底轨 + 顺时针实线进度弧（反映剩余比例）+ 中心稳重圆点（按整百分比缓存，零重复绘制）
    static func renderGauge(fraction: Double?, isLow: Bool) -> NSImage {
        let bucket = fraction.map { Int((max(0, min(1, $0)) * 100.0).rounded()) } ?? -1
        let key = GaugeCacheKey(percentBucket: bucket, isLow: isLow)
        if let cached = gaugeCache[key] {
            return cached
        }

        let clamped = bucket >= 0 ? Double(bucket) / 100.0 : nil
        let image = NSImage(size: canvasSize, flipped: false) { _ in
            drawTrackRing()

            if let value = clamped {
                if value >= 0.995 {
                    drawFullRing()
                } else if value > 0.005 {
                    let sweepDegrees = max(12.0, value * 360.0)
                    drawArc(startDegrees: 90.0, sweepDegrees: sweepDegrees)
                }
            }

            drawCenterDot(alpha: isLow ? 1.0 : 0.85)
            return true
        }
        image.isTemplate = true
        if gaugeCache.count > 64 {
            gaugeCache.removeAll(keepingCapacity: true)
        }
        gaugeCache[key] = image
        return image
    }

    /// 刷新中刻度环：复用 15 帧预渲染缓存，刷新动画期间零 CoreGraphics 分配。
    static func renderRefreshingGauge(phase: Double) -> NSImage {
        let frames = refreshFrames()
        let normalized = phase.truncatingRemainder(dividingBy: 1.0)
        let positive = normalized < 0 ? normalized + 1.0 : normalized
        let index = min(frames.count - 1, max(0, Int((positive * Double(frames.count)).rounded(.down))))
        return frames[index]
    }

    private static func refreshFrames() -> [NSImage] {
        if let cached = cachedRefreshFrames {
            return cached
        }
        let frames = (0..<refreshFrameCount).map { idx -> NSImage in
            let phase = Double(idx) / Double(refreshFrameCount)
            let startDegrees = 90.0 - phase * 360.0
            let image = NSImage(size: canvasSize, flipped: false) { _ in
                drawTrackRing()
                drawArc(startDegrees: startDegrees, sweepDegrees: 115.0)
                drawCenterDot(alpha: 0.78)
                return true
            }
            image.isTemplate = true
            return image
        }
        cachedRefreshFrames = frames
        return frames
    }

    private static func drawTrackRing() {
        let trackRect = NSRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        let track = NSBezierPath(ovalIn: trackRect)
        track.lineWidth = strokeWidth
        NSColor.black.withAlphaComponent(0.24).setStroke()
        track.stroke()
    }

    private static func drawFullRing() {
        let ringRect = NSRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        let ring = NSBezierPath(ovalIn: ringRect)
        ring.lineWidth = strokeWidth
        NSColor.black.setStroke()
        ring.stroke()
    }

    private static func drawArc(startDegrees: CGFloat, sweepDegrees: CGFloat) {
        let arc = NSBezierPath()
        arc.appendArc(
            withCenter: center,
            radius: radius,
            startAngle: startDegrees,
            endAngle: startDegrees - sweepDegrees,
            clockwise: true
        )
        arc.lineWidth = strokeWidth
        arc.lineCapStyle = .round
        NSColor.black.setStroke()
        arc.stroke()
    }

    private static func drawCenterDot(alpha: CGFloat) {
        let dotRect = NSRect(
            x: center.x - centerDotRadius,
            y: center.y - centerDotRadius,
            width: centerDotRadius * 2,
            height: centerDotRadius * 2
        )
        NSColor.black.withAlphaComponent(alpha).setFill()
        NSBezierPath(ovalIn: dotRect).fill()
    }
}
