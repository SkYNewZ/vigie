import Foundation

public struct Row: Equatable, Identifiable, Sendable {
    public let session: Session
    public let elapsed: String
    public var id: String { session.id }
    public var title: String { session.title ?? "Session sans titre" }
    public var question: String { session.question ?? "Une réponse à donner" }

    public var actionLabel: String? {
        guard let label = session.action?.label, !label.isEmpty else { return nil }
        return session.state == .needsYou && label == session.question ? nil : label
    }

    public var spoken: String {
        var parts = [session.state.label, title]
        if let project = session.project { parts.append("projet \(project)") }
        if session.state == .needsYou { parts.append(question) }
        if let actionLabel, session.state != .idle { parts.append("action : \(actionLabel)") }
        if let plan = session.plan { parts.append("plan : \(plan.done) sur \(plan.total)") }
        if session.runningAgents > 0 {
            parts.append(session.runningAgents == 1 ? "1 sous-agent" : "\(session.runningAgents) sous-agents")
        }
        if !elapsed.isEmpty { parts.append("depuis \(elapsed)") }
        return parts.joined(separator: ", ")
    }
}

public struct Section: Equatable, Identifiable, Sendable {
    public let state: SessionState
    public let rows: [Row]
    public var id: SessionState { state }
}

public struct Board: Equatable, Sendable {
    public let sections: [Section]

    public init(_ snapshot: Snapshot, now: Date) {
        let milliseconds = now.timeIntervalSince1970 * 1000
        sections = SessionState.allCases.compactMap { state in
            let rows = snapshot.sessions.filter { $0.state == state }
                .sorted { ($0.since ?? .infinity, $0.id) < ($1.since ?? .infinity, $1.id) }
                .map {
                    Row(
                        session: $0, elapsed: $0.since.map { formatElapsed((milliseconds - $0) / 1000) } ?? ""
                    )
                }
            return rows.isEmpty ? nil : Section(state: state, rows: rows)
        }
    }

    public func rows(_ state: SessionState) -> [Row] { sections.first { $0.state == state }?.rows ?? [] }

    public var summary: String {
        let waiting = rows(.needsYou).count
        let working = rows(.working).count
        let first =
            waiting == 0 ? "Personne ne t’attend" : waiting == 1 ? "1 t’attend" : "\(waiting) t’attendent"
        return working == 0 ? first : "\(first) · \(working) \(working == 1 ? "travaille" : "travaillent")"
    }
}

public func formatElapsed(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 60 else { return "< 1 min" }
    let minutes = Int(min(seconds, 1e9)) / 60
    if minutes < 60 { return "\(minutes) min" }
    if minutes < 24 * 60 { return "\(minutes / 60) h \(String(format: "%02d", minutes % 60))" }
    return "\(minutes / (24 * 60)) j"
}
