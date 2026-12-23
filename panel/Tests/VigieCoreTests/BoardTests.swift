import Foundation
import Testing

@testable import VigieCore

private func board(_ sessions: String, now: Double = 1000) throws -> Board {
    let snapshot = try JSONDecoder().decode(
        Snapshot.self, from: Data(#"{"at":0,"sessions":[\#(sessions)]}"#.utf8))
    return Board(snapshot, now: Date(timeIntervalSince1970: now))
}

@Test func nullsAndUnknownStatesStillGiveARow() throws {
    let row = try #require(
        try board(
            #"{"id":"a","title":null,"project":null,"state":"brand_new","since":null,"question":null,"action":null,"plan":null,"agents":null,"link":null}"#
        ).rows(.unknown).first)
    #expect(row.title == "Session sans titre")
    #expect(row.elapsed == "")
    #expect(row.session.link == nil)
    #expect(row.spoken == "État inconnu, Session sans titre")
}

@Test func aBrokenSessionDoesNotHideTheOthers() throws {
    let result = try board(#"{"title":"no id"},42,{"id":"b","state":"needs_you","plan":{"done":"x"}}"#)
    #expect(result.sections.map(\.state) == [.needsYou])
    #expect(result.rows(.needsYou).first?.question == "Une réponse à donner")
}

@Test func aForeignPayloadIsRefused() {
    #expect(throws: (any Error).self) { try JSONDecoder().decode(Snapshot.self, from: Data("{}".utf8)) }
}

@Test func waitingComesFirstAndTheLongestWaitLeads() throws {
    let result = try board(
        #"{"id":"i","state":"idle"},{"id":"w","state":"working"},{"id":"n1","state":"needs_you","since":900000},{"id":"u","state":"unread"},{"id":"x","state":"?"},{"id":"n2","state":"needs_you","since":400000}"#
    )
    #expect(result.sections.flatMap(\.rows).map(\.id) == ["n2", "n1", "u", "w", "x", "i"])
    #expect(result.rows(.needsYou).map(\.elapsed) == ["10 min", "1 min"])
    #expect(result.summary == "2 t’attendent · 1 travaille")
}

@Test func onlyRunningAgentsCount() throws {
    let result = try board(
        #"{"id":"a","state":"working","agents":[{"running":true},{"running":false},{"running":true},{}]}"#)
    #expect(result.rows(.working).first?.session.runningAgents == 2)
}

@Test(arguments: [
    (-5.0, "< 1 min"), (.nan, "< 1 min"), (59, "< 1 min"), (60, "1 min"), (3599, "59 min"), (3600, "1 h 00"),
    (3900, "1 h 05"), (86399, "23 h 59"), (86400, "1 j"), (200_000, "2 j"),
])
func elapsed(seconds: Double, text: String) {
    #expect(formatElapsed(seconds) == text)
}

@Test func onlyClaudeLinksAreAccepted() {
    #expect(claudeURL("claude://claude.ai/epitaxy/x") != nil)
    #expect(claudeURL("CLAUDE://x") != nil)
    for text in ["https://claude.ai", "file:///etc/passwd", "claude", "", "javascript:claude://x"] {
        #expect(claudeURL(text) == nil)
    }
}
