import AppKit

struct Speech: Equatable {
    let title: String?
    let caption: String
    let body: String?
    let footnote: String?

    init(full resident: Resident, problem: String?, now: Date) {
        title = resident.title
        caption = resident.caption(now: now)
        body = resident.question ?? resident.detail
        footnote = [problem, resident.footnote].compactMap { $0 }.joined(separator: "\n").nonEmpty
    }

    init(question resident: Resident) {
        title = nil
        caption = [resident.role.agent.label, resident.project].compactMap { $0 }.joined(separator: " · ")
        body = resident.question
        footnote = nil
    }
}

extension String {
    fileprivate var nonEmpty: String? { isEmpty ? nil : self }
}

final class BubbleView: NSView {
    private let text: NSAttributedString
    private let tailOnLeft: Bool
    static let tail: CGFloat = 20
    private static let width: CGFloat = 232
    private static let padding = CGSize(width: 12, height: 9)

    init(_ speech: Speech, tailOnLeft: Bool) {
        self.tailOnLeft = tailOnLeft
        text = Self.compose(speech)
        let fit = text.boundingRect(
            with: CGSize(width: Self.width, height: 400),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
        super.init(
            frame: CGRect(
                x: 0, y: 0, width: ceil(fit.width) + Self.padding.width * 2 + Self.tail + 4,
                height: ceil(fit.height) + Self.padding.height * 2 + 5))
    }

    required init?(coder: NSCoder) { nil }

    private static func compose(_ speech: Speech) -> NSAttributedString {
        let result = NSMutableAttributedString()
        func line(_ text: String?, _ size: CGFloat, _ weight: NSFont.Weight, _ tint: Int, limit: Int) {
            guard var text else { return }
            if text.count > limit { text = text.prefix(limit - 1).trimmingCharacters(in: .whitespaces) + "…" }
            let style = NSMutableParagraphStyle()
            style.paragraphSpacing = 2
            result.append(
                NSAttributedString(
                    string: (result.length == 0 ? "" : "\n") + text,
                    attributes: [
                        .font: NSFont.systemFont(ofSize: size, weight: weight),
                        .foregroundColor: NSColor(cgColor: Tint(tint).cg)!,
                        .paragraphStyle: style,
                    ]))
        }
        line(speech.title, 12.5, .semibold, 0x0b1f29, limit: 90)
        line(speech.caption, 10.5, .medium, 0x4a646e, limit: 70)
        line(speech.body, 12, .regular, 0x0b1f29, limit: 170)
        line(speech.footnote, 10.5, .regular, 0x4a646e, limit: 160)
        return result
    }

    override func draw(_ dirtyRect: NSRect) {
        let slate = CGRect(
            x: (tailOnLeft ? Self.tail : 0) + 2, y: 2, width: bounds.width - Self.tail - 4,
            height: bounds.height - 4)
        NSColor(cgColor: Tint(0xfdfaf0).cg)!.setFill()
        NSColor(cgColor: Tint(0x0b1f29, 0.78).cg)!.setStroke()
        let shapes = [
            NSBezierPath(roundedRect: slate, xRadius: 11, yRadius: 11), dot(from: slate, 8, 3.8),
            dot(from: slate, 15.5, 2.2),
        ]
        for shape in shapes {
            shape.lineWidth = 1.2
            shape.fill()
            shape.stroke()
        }
        text.draw(
            with: slate.insetBy(dx: Self.padding.width, dy: Self.padding.height - 2),
            options: [.usesLineFragmentOrigin, .usesFontLeading])
    }

    private func dot(from slate: CGRect, _ gap: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        let x = tailOnLeft ? slate.minX - gap : slate.maxX + gap
        return NSBezierPath(
            ovalIn: CGRect(
                x: x - radius, y: bounds.midY - radius - gap * 0.2, width: radius * 2, height: radius * 2))
    }
}

@MainActor
final class BubblePanel {
    let window = overlayPanel()
    private var shown: Speech?
    private var size = CGSize.zero

    // `at` is the diver's body centre, all in screen coordinates.
    func show(_ speech: Speech, at: CGPoint, area: CGRect) {
        let onLeft = at.x < area.midX
        if speech != shown {
            let view = BubbleView(speech, tailOnLeft: onLeft)
            // A window resizes the content view it is given, so the wanted size is read first.
            size = view.frame.size
            window.contentView = view
            shown = speech
        }
        let x = onLeft ? at.x + 30 : at.x - 30 - size.width
        window.setFrame(
            CGRect(
                x: min(max(x, area.minX), area.maxX - size.width),
                y: min(max(at.y + 8 - size.height / 2, area.minY + 4), area.maxY - size.height - 4),
                width: size.width,
                height: size.height), display: true)
        window.orderFrontRegardless()
    }

    func hide() {
        shown = nil
        window.orderOut(nil)
    }
}

@MainActor
func overlayPanel() -> NSPanel {
    let panel = QuietPanel(
        contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.title = "Vigie-A"
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = .statusBar
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.animationBehavior = .none
    panel.ignoresMouseEvents = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    return panel
}

private final class QuietPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
