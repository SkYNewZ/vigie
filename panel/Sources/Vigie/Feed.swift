import Foundation
import VigieCore

enum FeedResult {
    case board(Board)
    case refused
    case foreign
    case silent
}

struct Feed {
    let port: Int
    private let session: URLSession

    init(port: Int) {
        self.port = port
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 5
        configuration.connectionProxyDictionary = [:]
        session = URLSession(configuration: configuration)
    }

    func page(_ path: String) -> URL? { URL(string: "http://127.0.0.1:\(port)/\(path)") }

    func fetch() async -> FeedResult {
        guard let url = page("api/snapshot") else { return .foreign }
        do {
            let (data, _) = try await session.data(from: url)
            guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return .foreign }
            return .board(Board(snapshot, now: .now))
        } catch let error as URLError where error.code == .cannotConnectToHost {
            return .refused
        } catch {
            return .silent
        }
    }
}
