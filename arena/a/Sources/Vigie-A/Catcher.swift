import AppKit

// The scene lets every click through. This small window slips under the pointer only while it is on a diver.
@MainActor
final class Catcher {
    static let radius: CGFloat = 27
    let window = overlayPanel()
    private let target: Target

    init(onClick: @escaping () -> Void, onMenu: @escaping (NSEvent) -> Void, onScroll: @escaping () -> Void) {
        target = Target(onClick: onClick, onMenu: onMenu, onScroll: onScroll)
        window.contentView = target
        // A fully clear pixel lets the click through to the window below.
        window.backgroundColor = NSColor(white: 0.5, alpha: 0.012)
        window.ignoresMouseEvents = false
    }

    func cover(_ center: CGPoint, label: String) {
        target.setAccessibilityLabel(label)
        window.setFrame(
            CGRect(
                x: center.x - Self.radius, y: center.y - Self.radius, width: Self.radius * 2,
                height: Self.radius * 2),
            display: true)
        window.orderFrontRegardless()
    }

    func withdraw() { window.orderOut(nil) }

    private final class Target: NSView {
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
