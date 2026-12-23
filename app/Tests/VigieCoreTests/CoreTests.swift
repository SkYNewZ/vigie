import CoreGraphics
import Foundation
import Testing

@testable import VigieCore

private func sessions(_ json: String) throws -> [Session] {
    try JSONDecoder().decode(Snapshot.self, from: Data(#"{"sessions":[\#(json)]}"#.utf8)).sessions
}

@Test func brokenSessionsAreSkippedAndUnknownValuesAreNeutral() throws {
    let read = try sessions(
        #"{"title":"no id"},42,{"id":"a","state":"new","agent":"other"},{"id":"b","agent":"codex","agents":[{"running":true},{}]},{"id":"c","agent":"antigravity"}"#
    )
    #expect(read.map(\.id) == ["a", "b", "c"])
    #expect(read[0].state == .unknown && read[0].agent == .claude)
    #expect(read[1].agent == .codex && read[1].runningAgents == 1)
    #expect(read.map(\.agent.label) == ["Claude", "Codex", "Antigravity"])
}

@Test func aBackgroundTaskIsAStateOfItsOwn() throws {
    let read = try sessions(
        #"{"id":"a","state":"background","background":[{"id":"b","kind":"monitor","label":"CI","since":5},7,{}],"logo":"/x.svg"},{"id":"b","logo":3}"#
    )
    #expect(read[0].state == .background && read[0].logo == "/x.svg")
    #expect(read[0].background.map(\.label) == ["CI", nil])
    #expect(read[1].background.isEmpty && read[1].logo == nil)
    #expect(SessionState.allCases == [.needsYou, .unread, .working, .background, .unknown, .idle])
}

@Test func aDeadServerIsRestartedLessAndLessOften() {
    var backoff = Backoff()
    var starts: [Int] = []
    for second in 0..<200 where backoff.isDue(Double(second)) { starts.append(second) }
    #expect(starts == [0, 1, 3, 7, 15, 31, 63, 123, 183])
    backoff.reset()
    let isDueAgain = backoff.isDue(200)
    #expect(isDueAgain)
}

@Test func onlySessionLinksAreAccepted() {
    for text in ["claude://x", "CLAUDE://x", "codex://threads/1"] { #expect(sessionURL(text) != nil) }
    for text in ["https://claude.ai", "file:///etc/passwd", "claude", "", "javascript:codex://x"] {
        #expect(sessionURL(text) == nil)
    }
}

@Test func aSessionKeepsItsLookAndTeammatesDiffer() {
    var casting = Casting()
    let ids = (0..<6).map { "s\($0)" }
    let first = ids.map { id in casting.role(session: id, project: "shop", peers: ids.filter { $0 != id }) }
    #expect(Set(first.map(\.team)).count == 1)
    #expect(Set(first.map(\.headgear)).count == 6)
    let again = ids.map { id in casting.role(session: id, project: "shop", peers: ids.filter { $0 != id }) }
    #expect(first == again)
}

@Test func liveProjectsGetDifferentColours() {
    var casting = Casting()
    let teams = (0..<Casting.teams).map { casting.role(session: "s\($0)", project: "p\($0)", peers: []).team }
    #expect(Set(teams).count == Casting.teams)
    casting.forget(exceptSessions: ["s0"], projects: ["p0"])
    #expect(casting.role(session: "s0", project: "p0", peers: []).team == teams[0])
    #expect(casting.role(session: "n", project: "new", peers: []).team != teams[0])
}

@Test(
    arguments: Side.allCases,
    [CGSize(width: 1512, height: 877), CGSize(width: 1024, height: 640), CGSize(width: 3840, height: 2000)])
func theLaneStaysInTheMargins(side: Side, size: CGSize) {
    let lane = Lane(side: side, size: size)
    for depth in stride(from: 0, through: lane.length, by: 5) {
        let at = lane.point(depth)
        #expect(at.x >= 0 && at.x <= size.width && at.y >= 0 && at.y <= size.height)
        #expect(at.y < 100 || min(at.x, size.width - at.x) < 80)
    }
}

@Test func depthTellsTheState() {
    let lane = Lane(side: .right, size: CGSize(width: 1512, height: 877))
    let stays = Layout.stays(
        [
            ("i", .idle), ("b", .background), ("w1", .working), ("w2", .working), ("n", .needsYou),
            ("u", .unread),
        ], in: lane)
    let order = ["n", "u", "w1", "b", "i", "w2"].compactMap { stays[$0]?.middle }
    #expect(order.count == 6 && order == order.sorted())
}

@Test func aCrowdStaysOnTheLaneWithoutOverlap() {
    let lane = Lane(side: .left, size: CGSize(width: 1280, height: 640))
    let states: [SessionState] = [
        .needsYou, .needsYou, .needsYou, .needsYou, .unread, .idle, .idle, .working, .working,
    ]
    let stays = Layout.stays(states.enumerated().map { ("\($0)", $1) }, in: lane)
    #expect(stays.count == states.count)
    #expect(stays.values.allSatisfy { $0.from >= 0 && $0.to <= lane.length && $0.from <= $0.to })
    let sorted = stays.values.sorted { $0.middle < $1.middle }
    for (a, b) in zip(sorted, sorted.dropFirst()) { #expect(b.from - a.to > 20) }
}

@Test func waitingGetsMoreUrgentSlowly() {
    #expect([0, 119, 120, 599, 600].map { urgency(waitingSeconds: $0) } == [0, 0, 1, 1, 2])
    #expect(formatElapsed(3900) == "1\u{a0}h\u{a0}05" && formatElapsed(.nan) == "<\u{a0}1\u{a0}min")
}
