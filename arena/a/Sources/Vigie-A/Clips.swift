import AppKit
import VigieCore

final class Clip {
    let frames: [CGImage]
    let order: [Int]
    let seconds: [Double]
    let canvas: CGRect
    var duration: Double { seconds.reduce(0, +) }

    init(frames: [CGImage], order: [Int], seconds: [Double], canvas: CGRect) {
        self.frames = frames
        self.order = order
        self.seconds = seconds
        self.canvas = canvas
    }

    // The render server flips through baked frames, so a moving diver costs this process nothing.
    @MainActor var animation: CAAnimation {
        let flip = CAKeyframeAnimation(keyPath: "contents")
        flip.calculationMode = .discrete
        flip.values = order.map { frames[$0] }
        var time = 0.0
        flip.keyTimes =
            [0]
            + seconds.map {
                time += $0
                return NSNumber(value: min(1, time / duration))
            }
        flip.duration = duration
        flip.repeatCount = .infinity
        flip.preferredFrameRateRange = CAFrameRateRange(minimum: 8, maximum: 24, preferred: 15)
        return flip
    }
}

@MainActor
final class Clips {
    private let cache = NSCache<NSString, Clip>()
    var pixels: CGFloat = 2.5 { didSet { if pixels != oldValue { cache.removeAllObjects() } } }

    init() { cache.totalCostLimit = 48 << 20 }

    func clip(_ role: Role, _ act: Act) -> Clip {
        let key = "\(role) \(act)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let art = DiverArt(outfit: Outfit(role), act: act)
        let made: Clip
        switch act {
        case .rest:
            let sketches = [
                art.sketch(0), art.sketch(0, blink: true), art.sketch(0, glance: 1),
                art.sketch(0, glance: -1),
            ]
            made = Clip(
                frames: sketches.map { bake($0, art.canvas) }, order: [0, 1, 0, 2, 1, 0, 3, 0, 1, 0],
                seconds: [3.1, 0.13, 2.2, 1.6, 0.13, 2.7, 1.3, 1.8, 0.13, 0.9], canvas: art.canvas)
        case .wave(let level):
            let count = 12
            let sketches =
                (0..<count).map { art.sketch(CGFloat($0) / CGFloat(count)) } + [art.sketch(0, blink: true)]
            let waves = [2, 3, 4][min(level, 2)]
            let pause = [5.0, 3.0, 1.6][min(level, 2)]
            let cycle = Array(repeating: Array(0..<count), count: waves).flatMap { $0 }
            made = Clip(
                frames: sketches.map { bake($0, art.canvas) }, order: cycle + [0, count, 0],
                seconds: cycle.map { _ in 0.085 } + [pause * 0.4, 0.13, pause * 0.6], canvas: art.canvas)
        default:
            let (count, duration) = Self.pace(act)
            made = Clip(
                frames: (0..<count).map { bake(art.sketch(CGFloat($0) / CGFloat(count)), art.canvas) },
                order: Array(0..<count), seconds: Array(repeating: duration / Double(count), count: count),
                canvas: art.canvas)
        }
        cache.setObject(made, forKey: key, cost: made.frames.reduce(0) { $0 + $1.bytesPerRow * $1.height })
        return made
    }

    func fish(_ role: Role) -> Clip {
        let key = "fish \(role.team)" as NSString
        if let known = cache.object(forKey: key) { return known }
        let art = FishArt(accent: Outfit(role).accent)
        let made = Clip(
            frames: (0..<6).map { bake(art.sketch(CGFloat($0) / 6), FishArt.canvas) }, order: Array(0..<6),
            seconds: Array(repeating: 0.1, count: 6), canvas: FishArt.canvas)
        cache.setObject(made, forKey: key)
        return made
    }

    lazy var bubble: CGImage = {
        let context = Self.context(CGSize(width: 32, height: 32))
        context.setFillColor(Tint(0xdff5f6, 0.5).cg)
        context.fillEllipse(in: CGRect(x: 4, y: 4, width: 24, height: 24))
        context.setStrokeColor(Tint(0x1d5a6b, 0.75).cg)
        context.setLineWidth(5)
        context.strokeEllipse(in: CGRect(x: 4, y: 4, width: 24, height: 24))
        context.setStrokeColor(Tint(0xfafdfb).cg)
        context.setLineWidth(2.6)
        context.strokeEllipse(in: CGRect(x: 5.4, y: 5.4, width: 21.2, height: 21.2))
        context.setFillColor(Tint(0xffffff).cg)
        context.fillEllipse(in: CGRect(x: 9, y: 17, width: 6, height: 6))
        return context.makeImage()!
    }()

    private static func pace(_ act: Act) -> (Int, Double) {
        switch act {
        case .scooter: (10, 0.8)
        case .net: (18, 1.9)
        case .slate: (24, 2.8)
        case .conduct: (16, 1.6)
        case .present: (20, 2.6)
        case .fogged: (16, 4)
        default: (16, 1.6)
        }
    }

    private func bake(_ sketch: Sketch, _ canvas: CGRect) -> CGImage {
        let scale = pixels * DiverArt.scale
        let context = Self.context(CGSize(width: canvas.width * scale, height: canvas.height * scale))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -canvas.minX, y: -canvas.minY)
        sketch.draw(in: context)
        return context.makeImage()!
    }

    static func context(_ size: CGSize) -> CGContext {
        CGContext(
            data: nil, width: Int(ceil(size.width)), height: Int(ceil(size.height)), bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    }
}
