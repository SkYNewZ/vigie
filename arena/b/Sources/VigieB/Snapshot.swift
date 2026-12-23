import Foundation

enum SessionState: String, CaseIterable, Sendable {
    case needsYou = "needs_you"
    case unread, working, unknown, idle

    var label: String {
        switch self {
        case .needsYou: "T’attend"
        case .unread: "Fini, à lire"
        case .working: "Travaille"
        case .unknown: "État inconnu"
        case .idle: "Au repos"
        }
    }
}

struct Action: Decodable, Equatable, Sendable {
    let kind: String?
    let label: String?
    let at: Double?
}

struct Plan: Decodable, Equatable, Sendable {
    let done: Int
    let total: Int
}

struct Agent: Decodable {
    let running: Bool
}

private struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: any Decoder) throws { value = try? Value(from: decoder) }
}

struct Session: Decodable, Equatable, Sendable {
    let id: String
    let title: String?
    let project: String?
    let state: SessionState
    let since: Double?
    let question: String?
    let action: Action?
    let plan: Plan?
    let runningAgents: Int
    let link: URL?
    let codex: Bool

    private enum Key: String, CodingKey {
        case id, title, project, state, since, question, action, plan, agents, link, agent
    }

    init(from decoder: any Decoder) throws {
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
        link = read(.link).flatMap(agentURL)
        codex = (read(.agent) as String?) == "codex"
    }
}

struct Snapshot: Decodable, Sendable {
    let sessions: [Session]

    private enum Key: String, CodingKey { case sessions }

    init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: Key.self)
        sessions = try box.decode([Lossy<Session>].self, forKey: .sessions).compactMap(\.value)
    }
}

func agentURL(_ text: String) -> URL? {
    guard let url = URL(string: text), ["claude", "codex"].contains(url.scheme?.lowercased() ?? "") else { return nil }
    return url
}
