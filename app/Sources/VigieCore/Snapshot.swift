import Foundation

public enum SessionState: String, CaseIterable, Sendable {
    case needsYou = "needs_you"
    case unread, working, background, unknown, idle

    public var label: String {
        switch self {
        case .needsYou: "T’attend"
        case .unread: "Fini, à lire"
        case .working: "Travaille"
        case .background: "Tâche en arrière-plan"
        case .unknown: "État inconnu"
        case .idle: "Au repos"
        }
    }
}

public enum Agency: String, Sendable {
    case claude, codex, antigravity

    public var label: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: "Antigravity"
        }
    }
}

public struct Action: Decodable, Equatable, Sendable {
    public let kind: String?
    public let label: String?
    public let at: Double?
}

public struct BackgroundTask: Decodable, Equatable, Sendable {
    public let label: String?
    public let since: Double?
}

public struct Plan: Decodable, Equatable, Sendable {
    public let done: Int
    public let total: Int
}

private struct Agent: Decodable {
    let running: Bool
}

private struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
}

public struct Session: Decodable, Equatable, Sendable {
    public let id: String
    public let title: String?
    public let project: String?
    public let state: SessionState
    public let since: Double?
    public let question: String?
    public let action: Action?
    public let plan: Plan?
    public let runningAgents: Int
    public let link: URL?
    public let agent: Agency
    public let background: [BackgroundTask]
    public let logo: String?

    private enum Key: String, CodingKey {
        case id, title, project, state, since, question, action, plan, agents, link, agent, background, logo
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        func read<T: Decodable>(_ key: Key) -> T? { try? box.decode(T.self, forKey: key) }
        id = try box.decode(String.self, forKey: .id)
        title = read(.title)
        project = read(.project)
        state = read(.state).flatMap(SessionState.init(rawValue:)) ?? .unknown
        since = read(.since)
        question = read(.question)
        action = read(.action)
        plan = read(.plan)
        let agents: [Lossy<Agent>] = read(.agents) ?? []
        runningAgents = agents.count { $0.value?.running == true }
        link = read(.link).flatMap(sessionURL)
        let jobs: [Lossy<BackgroundTask>] = read(.background) ?? []
        background = jobs.compactMap(\.value)
        logo = read(.logo)
        agent = read(.agent).flatMap(Agency.init(rawValue:)) ?? .claude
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
    guard let url = URL(string: text), ["claude", "codex"].contains(url.scheme?.lowercased()) else {
        return nil
    }
    return url
}
