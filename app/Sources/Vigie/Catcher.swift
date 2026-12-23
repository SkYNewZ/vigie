import AppKit

struct Silhouette {
    let sketch: Sketch
    let placing: CGAffineTransform

    var bounds: CGRect { sketch.bounds.applying(placing) }

    func contains(_ point: CGPoint, within slack: CGFloat) -> Bool {
        sketch.touches(point.applying(placing.inverted()), within: slack / DiverArt.scale)
    }

    func moved(by offset: CGPoint) -> Silhouette {
        Silhouette(
            sketch: sketch,
            placing: placing.concatenating(CGAffineTransform(translationX: offset.x, y: offset.y)))
    }
}

// The scene lets every click through. This small window slips under the pointer only while it is on a diver.
@MainActor
final class Catcher {
    static let slack: CGFloat = 5
    let window = overlayPanel(catchesClicks: true)
    private let target: Target

    init(onClick: @escaping () -> Void, onMenu: @escaping (NSEvent) -> Void, onScroll: @escaping () -> Void) {
        target = Target(onClick: onClick, onMenu: onMenu, onScroll: onScroll)
        window.contentView = target
    }

    func cover(_ silhouette: Silhouette, label: String) {
        target.setAccessibilityLabel(label)
        let frame = silhouette.bounds.insetBy(dx: -Self.slack, dy: -Self.slack).integral
        target.silhouette = silhouette.moved(by: CGPoint(x: -frame.minX, y: -frame.minY))
        target.needsDisplay = true
        window.setFrame(frame, display: true)
        window.orderFrontRegardless()
        CATransaction.flush()
    }

    func withdraw() { window.orderOut(nil) }

    private final class Target: NSView {
        var silhouette: Silhouette?
        let onClick: () -> Void
        let onMenu: (NSEvent) -> Void
        let onScroll: () -> Void

        init(
            onClick: @escaping () -> Void, onMenu: @escaping (NSEvent) -> Void, onScroll: @escaping () -> Void
        ) {
            (self.onClick, self.onMenu, self.onScroll) = (onClick, onMenu, onScroll)
            super.init(frame: .zero)
            setAccessibilityElement(true)
            setAccessibilityRole(.button)
        }

        required init?(coder: NSCoder) { nil }

        // The window server sends a click to the window below wherever the pixel is fully clear, so the
        // silhouette is painted just above clear.
        override func draw(_ dirtyRect: NSRect) {
            guard let context = NSGraphicsContext.current?.cgContext, let silhouette else { return }
            context.concatenate(silhouette.placing)
            silhouette.sketch.drawRim(
                in: context, Catcher.slack / DiverArt.scale, Tint(0x808080), alpha: 0.012)
        }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseUp(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { return }
            if bounds.contains(convert(event.locationInWindow, from: nil)) { onClick() }
        }
        override func mouseDown(with event: NSEvent) {
            if event.modifierFlags.contains(.control) { onMenu(event) }
        }
        override func rightMouseDown(with event: NSEvent) { onMenu(event) }
        override func scrollWheel(with event: NSEvent) { onScroll() }
        override func accessibilityPerformPress() -> Bool {
            onClick()
            return true
        }
    }
}
