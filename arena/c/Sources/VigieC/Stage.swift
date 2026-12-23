import VigieCore
import Foundation

/// Where each character hangs, shared by the overlay and the renders.
struct Placed {
    let session: Session
    let look: Look
    var pose: Pose
    let x: CGFloat
    let length: CGFloat
    let seed: Int

    var tree: Node { creature(look, pose, length: length, seed: seed) }
    var hit: CGRect {
        let wheel = pose.state == .working && pose.work == .run
        let swing = pose.state == .needsYou ? length * waitSway(step: pose.step) : 0
        let body: CGFloat = pose.state == .idle ? 36 : wheel ? 34 : look.agent == .codex ? 33 : 24
        let half = body + swing
        return CGRect(x: x - half, y: length - 10, width: half * 2, height: wheel ? 70 : 60)
    }
}

func place(_ sessions: [Session], perches: inout Perches, width: CGFloat, now: Date) -> [Placed] {
    // Whoever waits for him gets a perch first when there are more sessions than perches.
    let ranked = sessions.filter { $0.state == .needsYou } + sessions.filter { $0.state != .needsYou }
    let spots = perches.assign(ranked.map { ($0.id, $0.project) })
    let margin: CGFloat = 56
    let pitch = (width - margin * 2) / CGFloat(Perches.count - 1)
    return sessions.compactMap { session in
        guard let spot = spots[session.id] else { return nil }
        let seed = stableHash(session.id)
        let step = session.state == .needsYou ? waitStep(since: session.since, now: now) : 0
        return Placed(
            session: session,
            look: Look(id: session.id, project: session.project, agent: session.agent),
            pose: Pose(state: session.state, work: session.state == .working ? session.work : .tool, step: step, helpers: session.helpers),
            x: (margin + CGFloat(spot) * pitch).rounded(),
            length: threadLength(session.state, step: step, seed: seed),
            seed: seed)
    }
}
