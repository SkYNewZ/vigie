import AppKit
import VigieCore

@MainActor
final class StatusItem: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu: NSMenu
    private let onClick: () -> Void

    init(menu: NSMenu, onClick: @escaping () -> Void) {
        self.menu = menu
        self.onClick = onClick
        super.init()
        item.button?.target = self
        item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.imagePosition = .imageLeading
        item.button?.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        show(board: nil, problem: nil)
    }

    func show(board: Board?, problem: String?) {
        guard let button = item.button else { return }
        let waiting = problem == nil ? board?.rows(.needsYou).count ?? 0 : 0
        if problem != nil {
            button.image = Self.symbol("exclamationmark.triangle")
            button.title = ""
        } else {
            button.image = waiting > 0 ? Self.waitingBadge(waiting) : Self.symbol("binoculars.fill")
            button.title = board.map { " \($0.rows(.working).count)" } ?? ""
        }
        let text = problem ?? board?.summary ?? "Connexion…"
        button.toolTip = "Vigie : \(text)"
        button.setAccessibilityLabel("Vigie, \(text)")
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        guard event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true else {
            return onClick()
        }
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    private static func symbol(_ name: String) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        image?.isTemplate = true
        return image
    }

    private static func waitingBadge(_ count: Int) -> NSImage {
        let ink = NSColor.black
        let text = NSAttributedString(
            string: "\(count)",
            attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .bold), .foregroundColor: ink,
            ])
        let hand = NSImage(systemSymbolName: "hand.raised.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(
                .init(pointSize: 11, weight: .bold).applying(.init(paletteColors: [ink])))
        let handSize = hand?.size ?? .zero
        let textSize = text.size()
        let size = NSSize(width: ceil(handSize.width + textSize.width + 15), height: 18)
        return NSImage(size: size, flipped: false) { bounds in
            NSColor.systemOrange.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
            hand?.draw(
                in: NSRect(
                    x: 6, y: (bounds.height - handSize.height) / 2, width: handSize.width,
                    height: handSize.height))
            text.draw(at: NSPoint(x: 9 + handSize.width, y: (bounds.height - textSize.height) / 2))
            return true
        }
    }
}
