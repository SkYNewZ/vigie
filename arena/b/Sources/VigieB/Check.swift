import Foundation

@MainActor
enum Check {
    static func run() {
        precondition(Look(project: "boutique", id: "a") == Look(project: "boutique", id: "a"))
        precondition(Look(project: "boutique", id: "a").colour == Look(project: "boutique", id: "b").colour)
        precondition(Look(project: "p", id: "a", codex: true).hat == .helmet)
        precondition(agentURL("claude://claude.ai/x") != nil && agentURL("codex://thread/1") != nil)
        precondition(agentURL("https://example.org") == nil && agentURL("file:///etc/passwd") == nil)
        precondition(Casting.waveLevel(waited: 10) == 0 && Casting.waveLevel(waited: 90) == 1 && Casting.waveLevel(waited: 900) == 2)
        precondition(Casting.hit(CGPoint(x: 10, y: 30), feet: .zero) && !Casting.hit(CGPoint(x: 40, y: 30), feet: .zero))

        let visible = CGRect(x: 0, y: 78, width: 1512, height: 880)
        let wishes = (0..<10).map { Wish(id: "s\($0)", project: "p\($0 / 3)", act: $0 == 4 ? .wave(2) : .read, perch: $0 == 4, helpers: $0 == 1 ? 3 : 0) }
        for window in [nil, CGRect(x: 330, y: 170, width: 860, height: 620), CGRect(x: 300, y: 78, width: 900, height: 700), CGRect(x: 0, y: 78, width: 1512, height: 880)] {
            let world = World(visible: visible, window: window)
            let spots = Casting.arrange(wishes, in: world)
            precondition(spots.count == 10)
            let ground = spots.values.filter { $0.y == world.ground }.map(\.x).sorted()
            precondition(ground.allSatisfy { $0 >= visible.minX + 20 && $0 <= visible.maxX - 20 })
            precondition(zip(ground, ground.dropFirst()).allSatisfy { $1 - $0 >= 40 }, "characters overlap")
            if let ledge = world.ledge {
                precondition(spots["s4"]!.y == ledge.minY, "a long wait climbs to the window edge")
            } else {
                precondition(spots["s4"]!.y == world.ground)
            }
            if let window, window.minY < world.ground + 70, window.width < 1000 {
                precondition(ground.allSatisfy { $0 < window.minX || $0 > window.maxX }, "characters stand clear of the front window")
            }
        }
        let tight = Casting.arrange(wishes, in: World(visible: CGRect(x: 0, y: 0, width: 500, height: 400), window: nil))
        precondition(tight.values.allSatisfy { $0.x > 0 && $0.x < 500 })
        for act in [Act.read, .hammer, .crank, .spy, .carry, .wave(0), .wave(2), .nap, .sit, .float] {
            precondition(Puppet.pose(act, 0, hat: .cone).count == PartID.allCases.count)
        }
        print("check ok")
    }
}
