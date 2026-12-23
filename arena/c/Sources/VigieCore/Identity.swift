import Foundation

// String.hashValue is reseeded at every launch; a character must keep its face.
public func stableHash(_ text: String) -> Int {
    Int(text.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 } % 1_000_003)
}

public func waitStep(since: Double?, now: Date) -> Int {
    guard let since else { return 0 }
    let minutes = (now.timeIntervalSince1970 - since / 1000) / 60
    return minutes < 2 ? 0 : minutes < 10 ? 1 : 2
}

public func threadLength(_ state: SessionState, step: Int, seed: Int) -> Double {
    let jitter = Double(seed % 23)
    return switch state {
    case .needsYou: [62, 118, 176][min(max(step, 0), 2)] + jitter / 2
    case .unread: 36 + jitter
    case .working: 22 + jitter
    case .idle: 10 + jitter
    case .unknown: 8 + jitter
    }
}

/// How far a waiting character swings, in radians; its hit box has to follow.
public func waitSway(step: Int) -> Double { [0.05, 0.08, 0.11][min(max(step, 0), 2)] }

/// Real sessions change tool every second or two; the prop must not flicker with them.
public func heldWork(_ shown: Work, since: Date, wanted: Work, now: Date) -> Work {
    now.timeIntervalSince(since) < 7 ? shown : wanted
}

public struct Perches: Sendable {
    public static let count = 14
    private var taken: [String: Int] = [:]
    public init() {}

    public mutating func assign(_ sessions: [(id: String, project: String)]) -> [String: Int] {
        let live = Set(sessions.map(\.id))
        taken = taken.filter { live.contains($0.key) }
        for session in sessions where taken[session.id] == nil {
            let wish = stableHash(session.project) % Self.count
            let free = (0..<Self.count).filter { !taken.values.contains($0) }
            guard let perch = free.min(by: { (abs($0 - wish), $0) < (abs($1 - wish), $1) }) else { continue }
            taken[session.id] = perch
        }
        return taken
    }
}
