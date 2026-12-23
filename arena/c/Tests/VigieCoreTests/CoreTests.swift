import CoreGraphics
import Foundation
import Testing
@testable import VigieCore

@Test func perchesStayPutWhenOthersLeave() {
    var perches = Perches()
    let all = (0..<10).map { (id: "s\($0)", project: "p\($0 % 3)") }
    let first = perches.assign(all)
    #expect(Set(first.values).count == 10)
    let after = perches.assign(Array(all.dropFirst(4)))
    #expect(after.allSatisfy { first[$0.key] == $0.value })
}

@Test func moreSessionsThanPerchesNeverDoubleUp() {
    var perches = Perches()
    let spots = perches.assign((0..<20).map { (id: "s\($0)", project: "p") })
    #expect(spots.count == Perches.count && Set(spots.values).count == Perches.count)
}

@Test func waitingComesLowerWithTime() {
    let now = Date(timeIntervalSince1970: 10_000)
    let steps = [30.0, 300, 900].map { waitStep(since: (10_000 - $0) * 1000, now: now) }
    #expect(steps == [0, 1, 2])
    let lengths = steps.map { threadLength(.needsYou, step: $0, seed: 0) }
    #expect(lengths == lengths.sorted() && Set(lengths).count == 3)
}

@Test func onlySessionLinksAreAccepted() {
    #expect(sessionURL("claude://claude.ai/epitaxy/x") != nil)
    #expect(sessionURL("codex://threads/x") != nil)
    #expect(sessionURL("https://example.com") == nil)
    #expect(sessionURL("file:///etc/passwd") == nil)
}

@Test func aSessionWithoutAnAgentIsClaude() throws {
    let json = #"{"sessions":[{"id":"a"},{"id":"b","agent":"codex"}]}"#
    let snapshot = try JSONDecoder().decode(Snapshot.self, from: Data(json.utf8))
    #expect(snapshot.sessions.map(\.agent) == [.claude, .codex])
}

@Test func aWorkPoseIsHeldBeforeItChanges() {
    let start = Date(timeIntervalSince1970: 0)
    #expect(heldWork(.read, since: start, wanted: .run, now: start + 2) == .read)
    #expect(heldWork(.read, since: start, wanted: .run, now: start + 8) == .run)
    #expect(waitSway(step: 2) > waitSway(step: 0))
}

@Test func brokenSessionsDoNotHideTheOthers() throws {
    let json = #"{"sessions":[{"nope":1},{"id":"a","state":"??","agents":[{"running":true},{}]}]}"#
    let snapshot = try JSONDecoder().decode(Snapshot.self, from: Data(json.utf8))
    #expect(snapshot.sessions.map(\.id) == ["a"])
    #expect(snapshot.sessions[0].state == .unknown && snapshot.sessions[0].helpers == 1)
}

@Test func aimedCharacterIsCaughtAndARestingPointerSendsItUp() {
    var pointer = Pointer()
    let areas = ["a": CGRect(x: 100, y: 20, width: 48, height: 60)]
    let on = CGPoint(x: 120, y: 50)
    let start = Date(timeIntervalSince1970: 0)
    pointer.track(on, areas: areas, now: start, pressed: false)
    #expect(pointer.hovered == "a" && pointer.shy.isEmpty)
    pointer.track(on, areas: areas, now: start + 3, pressed: false)
    #expect(pointer.hovered == nil && pointer.shy == ["a"])
    pointer.track(on, areas: areas, now: start + 10, pressed: false)
    #expect(pointer.hovered == nil)
    pointer.track(CGPoint(x: 600, y: 50), areas: areas, now: start + 11, pressed: false)
    #expect(pointer.shy.isEmpty)
}
