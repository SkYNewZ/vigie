import Foundation

public enum SessionState: String, Sendable {
    case needsYou = "needs_you"
    case unread, working, unknown, idle
}

public enum Agency: String, Sendable {
    case claude, codex

    public var name: String { self == .codex ? "Codex" : "Claude" }
}

public enum Work: String, CaseIterable, Sendable {
    case read, write, run, web, delegate, tool
}

private struct Action: Decodable {
    let kind: String?
    let label: String?
}

private struct Helper: Decodable {
    let running: Bool
}

private struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
}

public struct Session: Decodable, Equatable, Sendable {
    public let id: String
    public let agent: Agency
    public let title: String
    public let project: String
    public let state: SessionState
    public let since: Double?
    public let question: String?
    public let work: Work
    public let doing: String?
    public let helpers: Int
    public let link: URL?

    private enum Key: String, CodingKey {
        case id, agent, title, project, state, since, question, action, agents, link
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        func read<T: Decodable>(_ key: Key) -> T? { try? box.decode(T.self, forKey: key) }
        id = try box.decode(String.self, forKey: .id)
        agent = read(.agent).flatMap(Agency.init(rawValue:)) ?? .claude
        title = read(.title) ?? "Session sans titre"
        project = read(.project) ?? ""
        state = read(.state).flatMap(SessionState.init(rawValue:)) ?? .unknown
        since = read(.since)
        question = read(.question)
        let action: Action? = read(.action)
        work = action?.kind.flatMap(Work.init(rawValue:)) ?? .tool
        doing = action?.label
        let agents: [Lossy<Helper>] = read(.agents) ?? []
        helpers = agents.count { $0.value?.running == true }
        link = read(.link).flatMap(sessionURL)
    }
}

public struct Snapshot: Decodable, Sendable {
    public let sessions: [Session]

    private enum Key: String, CodingKey { case sessions }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        sessions = try box.decode([Lossy<Session>].self, forKey: .sessions).compactMap(\.value)
    }
}

public func sessionURL(_ text: String) -> URL? {
    guard let url = URL(string: text), ["claude", "codex"].contains(url.scheme?.lowercased()) else { return nil }
    return url
}
