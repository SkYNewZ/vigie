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
        // A tube's rim is one thick stroke along its axis, far cheaper than a stroke around its outline.
        var axis: (line: CGPath, width: CGFloat)?
    }

    private var shapes: [Shape] = []
    private var frame = CGAffineTransform.identity

    var bounds: CGRect {
        shapes.reduce(CGRect.null) { $0.union($1.path.boundingBoxOfPath) }.insetBy(dx: -2.3, dy: -2.3)
    }

    func touches(_ point: CGPoint, within slack: CGFloat) -> Bool {
        shapes.contains { shape in
            shape.rim && shape.path.boundingBoxOfPath.insetBy(dx: -slack, dy: -slack).contains(point)
                && (shape.path.contains(point)
                    || shape.path.copy(
                        strokingWithWidth: slack * 2, lineCap: .round, lineJoin: .round, miterLimit: 4
                    ).contains(point))
        }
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
        var frame = frame
        shapes[shapes.count - 1].axis = line.copy(using: &frame).map { ($0, width * hypot(frame.a, frame.b)) }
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

    // Meant for an empty context: the whole of it is then thinned to `alpha`, which costs far less than a
    // transparency layer.
    func drawRim(in context: CGContext, _ width: CGFloat, _ tint: Tint, alpha: CGFloat) {
        context.saveGState()
        context.setLineJoin(.round)
        context.setStrokeColor(tint.cg)
        context.setFillColor(tint.cg)
        context.setLineCap(.round)
        for shape in shapes where shape.rim {
            context.setLineWidth(width * 2 + (shape.axis?.width ?? 0))
            context.addPath(shape.axis?.line ?? shape.path)
            context.drawPath(using: shape.axis == nil ? .fillStroke : .stroke)
        }
        if alpha < 1 {
            context.setBlendMode(.destinationIn)
            context.setFillColor(CGColor(gray: 0, alpha: alpha))
            context.fill(context.boundingBoxOfClipPath)
        }
        context.restoreGState()
    }

    func draw(in context: CGContext) {
        drawRim(in: context, 2.3, Tint(0x0a2430), alpha: 0.42)
        drawRim(in: context, 1.45, Tint(0xfdf8ea), alpha: 1)
        for shape in shapes {
            context.addPath(shape.path)
            context.setFillColor(shape.tint.cg)
            context.fillPath()
        }
    }
}
