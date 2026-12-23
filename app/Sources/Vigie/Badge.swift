import AppKit

// The project's logo, or its initial, on a small light plate.
@MainActor
final class Badges {
    static let side: CGFloat = 14
    private var logos: [String: NSImage?] = [:]
    private var plates: [String: CGImage] = [:]

    func plate(_ resident: Resident, side: CGFloat, pixels: CGFloat) -> CGImage? {
        guard let project = resident.project, !project.isEmpty else { return nil }
        let key = "\(resident.logo ?? "") \(project) \(resident.role.team) \(side) \(pixels)"
        if let known = plates[key] { return known }
        let context = Clips.context(CGSize(width: side * pixels, height: side * pixels))
        context.scaleBy(x: pixels, y: pixels)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        draw(project, resident.logo.flatMap(logo), Outfit(resident.role).accent, side)
        NSGraphicsContext.restoreGraphicsState()
        plates[key] = context.makeImage()
        return plates[key]
    }

    private func logo(_ path: String) -> NSImage? {
        if let known = logos[path] { return known }
        let image = Self.isFree(path) ? NSImage(contentsOfFile: path) : nil
        let usable = image.flatMap { $0.isValid && $0.size.width > 0 && $0.size.height > 0 ? $0 : nil }
        logos[path] = usable
        return usable
    }

    // macOS asks the user before an app reads these folders, and a badge is not worth a prompt.
    static func isFree(_ path: String) -> Bool {
        let home = NSHomeDirectory()
        let guarded =
            ["Desktop", "Documents", "Downloads", "Library"].map { "\(home)/\($0)/" } + ["/Volumes/"]
        let real = URL(filePath: path).standardizedFileURL.path
        return !guarded.contains { real.hasPrefix($0) }
    }

    private func draw(_ project: String, _ logo: NSImage?, _ accent: Tint, _ side: CGFloat) {
        let unit = side / Self.side
        func plate(_ inset: CGFloat) -> NSBezierPath {
            let rect = CGRect(x: 0, y: 0, width: side, height: side).insetBy(
                dx: inset * unit, dy: inset * unit)
            return NSBezierPath(
                roundedRect: rect, xRadius: (4.2 - inset) * unit, yRadius: (4.2 - inset) * unit)
        }
        NSColor(cgColor: Tint(0x0a2430, 0.5).cg)!.setFill()
        plate(0).fill()
        NSColor(cgColor: Tint(0xfdf8ea).cg)!.setFill()
        plate(0.5).fill()
        let face = plate(1.5)
        face.addClip()
        guard let logo else {
            NSColor(cgColor: accent.cg)!.setFill()
            face.fill()
            let letter = NSAttributedString(
                string: String(project.prefix(1)).uppercased(),
                attributes: [
                    .font: NSFont.systemFont(ofSize: 9.5 * unit, weight: .heavy),
                    .foregroundColor: NSColor(cgColor: Tint(0x0b1f29).cg)!,
                ])
            let size = letter.size()
            letter.draw(at: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2))
            return
        }
        let room = face.bounds
        let fit = min(room.width / logo.size.width, room.height / logo.size.height)
        let size = CGSize(width: logo.size.width * fit, height: logo.size.height * fit)
        logo.draw(
            in: CGRect(
                x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width,
                height: size.height))
    }
}
