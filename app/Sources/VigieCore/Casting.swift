import Foundation

public enum Headgear: Int, CaseIterable, Sendable {
    case hood, bun, beanie, crest, afro, beard, pony, mohawk
}

public enum Find: Int, CaseIterable, Sendable { case amphora, starfish, pearl, chest }

public struct Role: Hashable, Sendable {
    public let team: Int
    public let headgear: Headgear
    public let skin: Int
    public let find: Find
    public let agent: Agency

    public init(team: Int, headgear: Headgear, skin: Int, find: Find, agent: Agency = .claude) {
        self.agent = agent
        self.team = team
        self.headgear = headgear
        self.skin = skin
        self.find = find
    }
}

// The project picks the team colours, the session picks the individual. Both are remembered, because
// probing past a colour already taken depends on who came first.
public struct Casting: Codable, Equatable, Sendable {
    public static let teams = 8
    private var teamOf: [String: Int] = [:]
    private var headOf: [String: Int] = [:]

    public init() {}

    public mutating func role(session: String, project: String?, peers: [String], agent: Agency = .claude)
        -> Role
    {
        let project = project ?? ""
        let team =
            teamOf[project] ?? Self.probe(stableHash(project), Self.teams, taken: Set(teamOf.values))
        teamOf[project] = team
        let heads = Headgear.allCases.count
        let head =
            headOf[session]
            ?? Self.probe(stableHash(session), heads, taken: Set(peers.compactMap { headOf[$0] }))
        headOf[session] = head
        let hash = stableHash(session)
        return Role(
            team: team, headgear: Headgear(rawValue: head) ?? .hood, skin: Int((hash >> 8) % 5),
            find: Find(rawValue: Int((hash >> 16) % 4)) ?? .amphora, agent: agent)
    }

    public mutating func forget(exceptSessions sessions: Set<String>, projects: Set<String>) {
        headOf = headOf.filter { sessions.contains($0.key) }
        // Colours stay reserved for absent projects until every colour is taken.
        if teamOf.count >= Self.teams { teamOf = teamOf.filter { projects.contains($0.key) } }
    }

    private static func probe(_ hash: UInt64, _ count: Int, taken: Set<Int>) -> Int {
        let first = Int(hash % UInt64(count))
        return (0..<count).map { (first + $0) % count }.first { !taken.contains($0) } ?? first
    }
}

public func stableHash(_ text: String) -> UInt64 {
    var hash = text.utf8.reduce(0xcbf2_9ce4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01b3 }
    hash ^= hash >> 33
    hash = hash &* 0xff51_afd7_ed55_8ccd
    return hash ^ (hash >> 33)
}

public func formatElapsed(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 60 else { return "<\u{a0}1\u{a0}min" }
    let minutes = Int(min(seconds, 1e9)) / 60
    if minutes < 60 { return "\(minutes)\u{a0}min" }
    if minutes < 24 * 60 { return "\(minutes / 60)\u{a0}h\u{a0}\(String(format: "%02d", minutes % 60))" }
    return "\(minutes / (24 * 60))\u{a0}j"
}

public func urgency(waitingSeconds: Double) -> Int { waitingSeconds < 120 ? 0 : waitingSeconds < 600 ? 1 : 2 }
