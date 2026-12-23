import AppKit
import VigieCore

/// Paper label, in a top-left origin context. The same drawing feeds the live layer and the offscreen renders.
@MainActor
struct Bubble {
    let title: String
    let lines: [(String, Bool)]

    init(title: String, lines: [(String, Bool)]) {
        self.title = title
        self.lines = lines
    }

    init(_ session: Session, question: Bool) {
        if question {
            title = session.question ?? "Une réponse à donner"
            lines = [(Self.origin(session), false)]
        } else {
            title = session.title
            let doing: String? =
                switch session.state {
                case .needsYou: session.question ?? "Attend une réponse"
                case .working: session.doing ?? "Au travail"
                case .unread: "A fini : viens voir"
                case .idle: "Se repose : donne-lui du travail"
                case .unknown: "État inconnu"
                }
            lines = [(Self.origin(session), false), (doing ?? "", true)].filter { !$0.0.isEmpty }
        }
    }

    private static func origin(_ session: Session) -> String {
        [session.project, session.agent.name].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static func text(_ string: String, bold: Bool, soft: Bool) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = bold ? .byWordWrapping : .byTruncatingTail
        let base = NSFont.systemFont(ofSize: bold ? 12.5 : 11.5, weight: bold ? .bold : .medium)
        let font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 0) } ?? base
        return NSAttributedString(string: string, attributes: [
            .font: font, .paragraphStyle: style,
            .foregroundColor: soft ? Paint.ink.withAlphaComponent(0.62) : Paint.ink,
        ])
    }

    private var rows: [NSAttributedString] {
        [Self.text(title, bold: true, soft: false)] + lines.map { Self.text($0.0, bold: false, soft: !$0.1) }
    }

    var size: CGSize {
        let widest = rows.map { $0.size().width }.max() ?? 0
        let width = min(ceil(widest), 220)
        return CGSize(width: width + 22, height: heights(width).reduce(14, +))
    }

    private func heights(_ width: CGFloat) -> [CGFloat] {
        rows.enumerated().map { i, row in i == 0 && row.size().width > width ? 32 : 16 }
    }

    func draw(at origin: CGPoint, in context: CGContext) {
        let area = CGRect(origin: origin, size: size)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        let shape = NSBezierPath(roundedRect: area, xRadius: 10, yRadius: 10)
        Paint.paper.setFill()
        shape.fill()
        Paint.ink.setStroke()
        shape.lineWidth = 1.3
        shape.stroke()
        var y = area.minY + 7
        for (row, height) in zip(rows, heights(area.width - 22)) {
            row.draw(with: CGRect(x: area.minX + 11, y: y, width: area.width - 22, height: height),
                     options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
            y += height
        }
        NSGraphicsContext.restoreGraphicsState()
    }

    func image(scale: CGFloat) -> CGImage? {
        let full = CGSize(width: size.width + 4, height: size.height + 4)
        guard let context = bitmap(full, scale: scale) else { return nil }
        draw(at: CGPoint(x: 2, y: 2), in: context)
        return context.makeImage()
    }
}

func bitmap(_ size: CGSize, scale: CGFloat) -> CGContext? {
    let context = CGContext(
        data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8,
        bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    context?.translateBy(x: 0, y: size.height * scale)
    context?.scaleBy(x: scale, y: -scale)
    return context
}
