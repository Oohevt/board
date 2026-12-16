import AppKit

enum MenuBarIconRenderer {
    private static let canvasSize = NSSize(width: 18, height: 18)
    private static let center = NSPoint(x: 9, y: 9)
    private static let radius: CGFloat = 6.2
    private static let strokeWidth: CGFloat = 2.0
    private static let centerDotRadius: CGFloat = 1.6

    /// 静态刻度环：外圈底轨 + 顺时针实线进度弧（反映剩余比例）+ 中心稳重圆点
    static func renderGauge(fraction: Double?, isLow: Bool) -> NSImage {
        let clamped = fraction.map { max(0, min(1, $0)) }
        let image = NSImage(size: canvasSize, flipped: false) { _ in
            drawTrackRing()

            if let value = clamped {
                if value >= 0.995 {
                    drawFullRing()
                } else if value > 0.005 {
                    let sweepDegrees = max(12.0, value * 360.0)
                    drawArc(startDegrees: 90.0, sweepDegrees: sweepDegrees)
                }
            } else {
                // 尚未拉到数据时先展示一个默认 75% 弧度，避免空白
                drawArc(startDegrees: 90.0, sweepDegrees: 270.0)
            }

            drawCenterDot(alpha: isLow ? 1.0 : 0.85)
            return true
        }
        image.isTemplate = true
        return image
    }

    /// 刷新中刻度环：一段 115° 圆弧顺时针平滑旋转（phase 取值 0..<1）
    static func renderRefreshingGauge(phase: Double) -> NSImage {
        let normalized = phase.truncatingRemainder(dividingBy: 1.0)
        let startDegrees = 90.0 - normalized * 360.0
        let image = NSImage(size: canvasSize, flipped: false) { _ in
            drawTrackRing()
            drawArc(startDegrees: startDegrees, sweepDegrees: 115.0)
            drawCenterDot(alpha: 0.78)
            return true
        }
        image.isTemplate = true
        return image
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
