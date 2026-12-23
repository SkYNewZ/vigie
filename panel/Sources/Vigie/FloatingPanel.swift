import AppKit
import SwiftUI

@MainActor
final class FloatingPanel: NSPanel {
    static let width: CGFloat = 380
    private static let anchorKey = "panelTopLeft"
    private var anchor: CGPoint
    private var isPlacing = false

    init(model: PanelModel, openLink: @escaping (URL) -> Void, showMenu: @escaping () -> Void) {
        let screen = NSScreen.screens.first?.visibleFrame ?? .zero
        anchor =
            UserDefaults.standard.string(forKey: Self.anchorKey).map(NSPointFromString)
            ?? CGPoint(x: screen.maxX - Self.width - 16, y: screen.maxY - 12)
        super.init(
            contentRect: CGRect(x: 0, y: 0, width: Self.width, height: 60),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Vigie"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let backdrop = NSVisualEffectView()
        backdrop.material = .windowBackground
        backdrop.state = .active
        backdrop.maskImage = Self.roundedMask(radius: 16)
        contentView = backdrop
        let host = FirstMouseHostingView(
            rootView: PanelView(
                model: model, openLink: openLink, showMenu: showMenu,
                hide: { [weak self] in self?.orderOut(nil) },
                onHeight: { [weak self] in self?.place(height: $0) }))
        host.sizingOptions = []
        host.frame = backdrop.bounds
        host.autoresizingMask = [.width, .height]
        backdrop.addSubview(host)

        let center = NotificationCenter.default
        center.addObserver(forName: NSWindow.didMoveNotification, object: self, queue: .main) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.rememberAnchor() }
        }
        center.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self.map { $0.place(height: $0.wantedHeight) } }
        }
    }

    private var wantedHeight: CGFloat = 60

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    private func place(height: CGFloat) {
        wantedHeight = height
        let header = CGRect(x: anchor.x, y: anchor.y - 40, width: Self.width, height: 40)
        let screen = NSScreen.screens.first { $0.frame.intersects(header) } ?? NSScreen.screens.first
        guard let area = screen?.visibleFrame else { return }
        let size = CGSize(width: Self.width, height: min(ceil(height), area.height))
        let x = min(max(anchor.x, area.minX), area.maxX - size.width)
        let top = min(max(anchor.y, area.minY + size.height), area.maxY)
        isPlacing = true
        setFrame(CGRect(origin: CGPoint(x: x, y: top - size.height), size: size), display: true)
        isPlacing = false
        invalidateShadow()
    }

    private func rememberAnchor() {
        guard !isPlacing else { return }
        anchor = CGPoint(x: frame.minX, y: frame.maxY)
        UserDefaults.standard.set(NSStringFromPoint(anchor), forKey: Self.anchorKey)
    }

    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { bounds in
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
