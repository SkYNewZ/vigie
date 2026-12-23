import Foundation
import Observation
import VigieCore

@MainActor @Observable
final class PanelModel {
    private(set) var board: Board?
    private(set) var problem: String?
    var hovered: String?

    @ObservationIgnored var onChange: () -> Void = {}
    @ObservationIgnored private var lastBoardAt = Date.now
    @ObservationIgnored private let feed: Feed
    @ObservationIgnored private let server: ServerProcess
    @ObservationIgnored private var serverFailure: String?

    init(feed: Feed, server: ServerProcess) {
        self.feed = feed
        self.server = server
    }

    func run() async {
        var first = true
        while !Task.isCancelled {
            let result = await feed.fetch()
            if first, case .refused = result { serverFailure = server.start(port: feed.port) }
            first = false
            receive(result)
            try? await Task.sleep(for: .seconds(1))
        }
    }

    private func receive(_ result: FeedResult) {
        var nextBoard = board
        var nextProblem = problem
        if case .board(let fresh) = result {
            lastBoardAt = .now
            nextBoard = fresh
            nextProblem = nil
        } else if let serverFailure {
            nextProblem = serverFailure
        } else if Date.now.timeIntervalSince(lastBoardAt) > 5 {
            if board != nil {
                nextProblem =
                    "Données figées depuis \(lastBoardAt.formatted(date: .omitted, time: .shortened))"
            } else if case .foreign = result {
                nextProblem = "Port \(feed.port) occupé par un autre programme"
            } else {
                nextProblem = "Le serveur ne répond pas"
            }
        }
        guard nextBoard != board || nextProblem != problem else { return }
        board = nextBoard
        problem = nextProblem
        onChange()
    }
}
