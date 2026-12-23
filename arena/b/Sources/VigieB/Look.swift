import CoreGraphics
import Foundation

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
        blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

// Swift's hashValue is reseeded at every launch; a character must keep its look across launches.
func fnv(_ text: String) -> UInt64 {
    text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
}

enum Hat: Int { case cone, beanie, brim, tall, nightcap, helmet }

enum Paint {
    static let ink = rgb(0x1b2730)
    static let cream = rgb(0xfbf3e3)
    static let trousers = rgb(0x44586a)
    static let boot = rgb(0xc98f52)
    static let wood = rgb(0xc59358)
    static let woodLight = rgb(0xe6c592)
    static let steel = rgb(0x8fa2b1)
    static let brass = rgb(0xdcaa3e)
    static let signal = rgb(0xff5533)
    static let star = rgb(0xffd75a)
}

struct Look: Equatable {
    static let palette: [(UInt32, UInt32)] = [
        (0xf4c430, 0xc98a1b), (0x7fd6ae, 0x2f9a78), (0xbda4f2, 0x7b5fc6), (0x7dc0f4, 0x3b7fc4),
        (0xf4a3c4, 0xc25f8f), (0xc3da5a, 0x7e992b), (0x52cbcb, 0x1f8c96), (0xeef1f4, 0x8e9fb3),
        (0xf7b27a, 0xc9743a),
    ]
    static let skins: [UInt32] = [0xf4cda6, 0xdba677, 0xad7a55]

    var colour: Int
    let skinTone: Int
    let hat: Hat
    let beard: Int
    let girth: CGFloat
    let size: CGFloat
    let facesLeft: Bool
    let codex: Bool

    init(project: String, id: String, codex: Bool = false, helper: Bool = false) {
        self.codex = codex
        let seed = fnv(id)
        colour = Int(fnv(project) % UInt64(Self.palette.count))
        skinTone = Int((seed >> 8) % 3)
        hat = codex ? .helmet : helper ? .beanie : Hat(rawValue: Int((seed >> 16) % 5))!
        beard = helper || codex ? 0 : Int((seed >> 24) % 3)
        girth = helper ? 1 : [0.9, 1, 1.14][Int((seed >> 32) % 3)]
        size = helper ? 0.6 : [0.94, 1, 1.06][Int((seed >> 40) % 3)]
        facesLeft = (seed >> 48) % 2 == 1
    }

    var hatColour: CGColor { rgb(Self.palette[colour].0) }
    var tunic: CGColor { rgb(Self.palette[colour].1) }
    var skin: CGColor { rgb(Self.skins[skinTone]) }
}
