import AppKit
import QuartzCore

struct Shape {
    var path: CGPath
    var fill: NSColor?
    var stroke: NSColor?
    var width: CGFloat = 1
}

struct Motion {
    enum Key: String {
        case angle = "transform.rotation.z"
        case x = "transform.translation.x"
        case y = "transform.translation.y"
        case sx = "transform.scale.x"
        case sy = "transform.scale.y"
        case alpha = "opacity"
    }
    var key: Key
    var values: [CGFloat]
    var period: Double
    var phase: Double = 0

    func value(at t: Double) -> CGFloat {
        var u = ((t + phase) / period).truncatingRemainder(dividingBy: 1)
        if u < 0 { u += 1 }
        let position = u * Double(values.count - 1)
        let i = min(Int(position), values.count - 2)
        var f = position - Double(i)
        f = f * f * (3 - 2 * f)
        return values[i] + (values[i + 1] - values[i]) * CGFloat(f)
    }
}

struct Node {
    var at: CGPoint = .zero
    var angle: CGFloat = 0
    var scale: CGFloat = 1
    var shapes: [Shape] = []
    var motions: [Motion] = []
    var kids: [Node] = []

    func draw(_ context: CGContext, t: Double) {
        var (x, y, turn, sx, sy, alpha) = (at.x, at.y, angle, scale, scale, CGFloat(1))
        for motion in motions {
            let v = motion.value(at: t)
            switch motion.key {
            case .angle: turn += v
            case .x: x += v
            case .y: y += v
            case .sx: sx *= v
            case .sy: sy *= v
            case .alpha: alpha *= v
            }
        }
        context.saveGState()
        context.translateBy(x: x, y: y)
        context.rotate(by: turn)
        context.scaleBy(x: sx, y: sy)
        context.setAlpha(alpha)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for shape in shapes {
            if let fill = shape.fill {
                context.addPath(shape.path)
                context.setFillColor(fill.cgColor)
                context.fillPath()
            }
            if let stroke = shape.stroke {
                context.addPath(shape.path)
                context.setStrokeColor(stroke.cgColor)
                context.setLineWidth(shape.width)
                context.strokePath()
            }
        }
        for kid in kids { kid.draw(context, t: t) }
        context.restoreGState()
    }

    @MainActor
    func layer(animated: Bool, scale backing: CGFloat) -> CALayer {
        let layer = CALayer()
        layer.position = at
        var transform = CATransform3DMakeRotation(angle, 0, 0, 1)
        transform = CATransform3DScale(transform, scale, scale, 1)
        layer.transform = transform
        for shape in shapes {
            let drawn = CAShapeLayer()
            drawn.path = shape.path
            drawn.fillColor = shape.fill?.cgColor
            drawn.strokeColor = shape.stroke?.cgColor
            drawn.lineWidth = shape.width
            drawn.lineCap = .round
            drawn.lineJoin = .round
            drawn.contentsScale = backing
            layer.addSublayer(drawn)
        }
        for motion in motions {
            let base: CGFloat =
                switch motion.key {
                case .angle: angle
                case .sx, .sy: scale
                default: 0
                }
            let values = motion.values.map {
                motion.key == .sx || motion.key == .sy ? base * $0 : base + $0
            }
            if !animated {
                let still = motion.values[0]
                if motion.key == .alpha { layer.opacity = Float(still) }
                let v = motion.key == .sx || motion.key == .sy ? base * still : base + still
                if motion.key != .alpha { layer.setValue(v, forKeyPath: motion.key.rawValue) }
                continue
            }
            let animation = CAKeyframeAnimation(keyPath: motion.key.rawValue)
            animation.values = values
            animation.duration = motion.period
            animation.timingFunctions = Array(
                repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: values.count - 1)
            animation.repeatCount = .infinity
            animation.timeOffset = motion.phase.truncatingRemainder(dividingBy: motion.period)
            animation.preferredFrameRateRange = CAFrameRateRange(minimum: 12, maximum: 30, preferred: 24)
            layer.add(animation, forKey: nil)
        }
        for kid in kids { layer.addSublayer(kid.layer(animated: animated, scale: backing)) }
        return layer
    }
}
