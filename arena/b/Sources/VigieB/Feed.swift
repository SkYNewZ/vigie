import Foundation

enum FeedResult {
    case snapshot(Snapshot)
    case refused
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

    func fetch() async -> FeedResult {
        guard let url = URL(string: "http://127.0.0.1:\(port)/api/snapshot") else { return .silent }
        do {
            let (data, _) = try await session.data(from: url)
            guard let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return .silent }
            return .snapshot(snapshot)
        } catch let error as URLError where error.code == .cannotConnectToHost {
            return .refused
        } catch {
            return .silent
        }
    }
}
