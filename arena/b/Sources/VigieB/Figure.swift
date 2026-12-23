import AppKit
import QuartzCore

final class Figure: CALayer {
    let look: Look
    private var parts: [PartID: CALayer] = [:]
    private var rims: [PartID: CALayer] = [:]
    private(set) var act: Act?
    private let clock = Double.random(in: 0..<20)
    var pacing: (span: CGFloat, centre: CGFloat, speed: CGFloat)?
    var facing: CGFloat = 1 { didSet { transform = CATransform3DMakeScale(facing * look.size, look.size, 1) } }

    init(look: Look) {
        self.look = look
        super.init()
        // Every part has a twin underneath, drawn as a light rim: dark parts stay readable on dark wallpapers.
        for part in PartID.allCases {
            rims[part] = CALayer()
            addSublayer(rims[part]!)
        }
        for part in PartID.allCases {
            parts[part] = CALayer()
            addSublayer(parts[part]!)
        }
        facing = 1
    }

    override init(layer: Any) {
        look = (layer as! Figure).look
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { nil }

    func play(_ act: Act, phase: Double? = nil) {
        self.act = act
        for part in PartID.allCases {
            let inks = Puppet.shapes(part, look: look, act: act)
            let outline = CGMutablePath()
            for ink in inks where ink.stroke != nil { outline.addPath(ink.path) }
            let rim = CAShapeLayer()
            rim.path = outline
            rim.fillColor = nil
            rim.strokeColor = Paint.cream
            rim.lineWidth = 3.4
            rim.lineJoin = .round
            rim.contentsScale = 2
            rims[part]!.sublayers = [rim]
            parts[part]!.sublayers = inks.map { ink in
                let shape = CAShapeLayer()
                shape.path = ink.path
                shape.fillColor = ink.fill
                shape.strokeColor = ink.stroke
                shape.lineWidth = ink.width
                shape.lineJoin = .round
                shape.contentsScale = 2
                return shape
            }
        }
        apply(Puppet.pose(act, phase ?? act.stillPhase, hat: look.hat))
    }

    func step(_ time: Double) {
        guard let act else { return }
        let phase = ((time + clock) / act.period).truncatingRemainder(dividingBy: 1)
        apply(Puppet.pose(act, phase, hat: look.hat))
        guard let pacing else { return }
        let lap = (time * Double(pacing.speed) / Double(4 * pacing.span) + clock).truncatingRemainder(dividingBy: 1)
        position.x = pacing.centre + pacing.span * CGFloat(lap < 0.5 ? 4 * lap - 1 : 3 - 4 * lap)
        let direction: CGFloat = lap < 0.5 ? 1 : -1
        if facing != direction { facing = direction }
    }

    private func apply(_ pose: [PartID: Joint]) {
        for (part, joint) in pose {
            let transform = CATransform3DScale(
                CATransform3DMakeRotation(joint.r, 0, 0, 1), joint.scale, joint.scale * joint.stretch, 1)
            for layer in [parts[part]!, rims[part]!] {
                layer.position = joint.p
                layer.transform = transform
                layer.opacity = Float(joint.opacity)
            }
        }
    }
}
