import CoreGraphics

struct Tint {
    let r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat

    init(_ hex: Int, _ alpha: CGFloat = 1) {
        r = CGFloat(hex >> 16 & 255) / 255
        g = CGFloat(hex >> 8 & 255) / 255
        b = CGFloat(hex & 255) / 255
        a = alpha
    }

    private init(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        (self.r, self.g, self.b, self.a) = (r, g, b, a)
    }

    func mixed(_ other: Tint, _ share: CGFloat) -> Tint {
        Tint(
            r: r + (other.r - r) * share, g: g + (other.g - g) * share, b: b + (other.b - b) * share, a: a)
    }

    var shade: Tint { mixed(Tint(0x04121a), 0.34) }
    var light: Tint { mixed(Tint(0xffffff), 0.42) }
    var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

func polar(_ from: CGPoint, _ angle: CGFloat, _ length: CGFloat) -> CGPoint {
    p(from.x + cos(angle) * length, from.y + sin(angle) * length)
}

// Records shapes so that one rim can be drawn behind the whole silhouette instead of around every part.
struct Sketch {
    private struct Shape {
        let path: CGPath
        let tint: Tint
        let rim: Bool
    }

    private var shapes: [Shape] = []
    private var frame = CGAffineTransform.identity

    var bounds: CGRect {
        shapes.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }.insetBy(dx: -2.3, dy: -2.3)
    }

    mutating func add(_ path: CGPath, _ tint: Tint, rim: Bool = true) {
        var frame = frame
        shapes.append(Shape(path: path.copy(using: &frame) ?? path, tint: tint, rim: rim))
    }

    mutating func placed(
        at point: CGPoint, turn: CGFloat = 0, scale: CGFloat = 1, _ draw: (inout Sketch) -> Void
    ) {
        let outer = frame
        frame = CGAffineTransform(translationX: point.x, y: point.y).rotated(by: turn).scaledBy(
            x: scale, y: scale
        )
        .concatenating(outer)
        draw(&self)
        frame = outer
    }

    mutating func ellipse(_ center: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ tint: Tint, rim: Bool = true) {
        add(
            CGPath(
                ellipseIn: CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2),
                transform: nil), tint, rim: rim)
    }

    mutating func box(
        _ center: CGPoint, _ width: CGFloat, _ height: CGFloat, radius: CGFloat, _ tint: Tint,
        rim: Bool = true
    ) {
        let rect = CGRect(x: center.x - width / 2, y: center.y - height / 2, width: width, height: height)
        let radius = min(radius, width / 2, height / 2)
        add(
            CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil), tint,
            rim: rim)
    }

    mutating func tube(
        _ from: CGPoint, _ through: CGPoint? = nil, _ to: CGPoint, _ width: CGFloat, _ tint: Tint,
        rim: Bool = true
    ) {
        let line = CGMutablePath()
        line.move(to: from)
        if let through { line.addQuadCurve(to: to, control: through) } else { line.addLine(to: to) }
        add(
            line.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 4), tint,
            rim: rim)
    }

    mutating func polygon(_ points: [CGPoint], _ tint: Tint, rim: Bool = true) {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        add(path, tint, rim: rim)
    }

    // Smooth closed outline through the midpoints of its control points.
    mutating func blob(_ points: [CGPoint], _ tint: Tint, rim: Bool = true) {
        let path = CGMutablePath()
        func middle(_ i: Int) -> CGPoint {
            let a = points[i % points.count]
            let b = points[(i + 1) % points.count]
            return p((a.x + b.x) / 2, (a.y + b.y) / 2)
        }
        path.move(to: middle(0))
        for i in 1...points.count { path.addQuadCurve(to: middle(i), control: points[i % points.count]) }
        path.closeSubpath()
        add(path, tint, rim: rim)
    }

    func draw(in context: CGContext) {
        context.setLineJoin(.round)
        func rim(_ width: CGFloat, _ tint: Tint, alpha: CGFloat) {
            context.saveGState()
            context.setAlpha(alpha)
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            context.setStrokeColor(tint.cg)
            context.setFillColor(tint.cg)
            context.setLineWidth(width * 2)
            for shape in shapes where shape.rim {
                context.addPath(shape.path)
                context.drawPath(using: .fillStroke)
            }
            context.endTransparencyLayer()
            context.restoreGState()
        }
        rim(2.3, Tint(0x0a2430), alpha: 0.42)
        rim(1.45, Tint(0xfdf8ea), alpha: 1)
        for shape in shapes {
            context.addPath(shape.path)
            context.setFillColor(shape.tint.cg)
            context.fillPath()
        }
    }
}
