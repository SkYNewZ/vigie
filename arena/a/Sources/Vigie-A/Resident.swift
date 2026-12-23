import Foundation
import VigieCore

struct Resident: Equatable {
    let id: String
    let role: Role
    let state: SessionState
    let kind: String?
    let since: Double?
    let helpers: Int
    let title: String
    let project: String?
    let detail: String?
    let question: String?
    let link: URL?

    static let guideID = "vigie.guide"

    init(_ session: Session, role: Role) {
        id = session.id
        self.role = role
        state = session.state
        kind = session.action?.kind
        since = session.since
        helpers = session.runningAgents
        title = session.title ?? "Session sans titre"
        project = session.project
        question = session.state == .needsYou ? session.question ?? "Une réponse à donner" : nil
        link = session.link
        let verb = Self.verbs[session.action?.kind ?? ""] ?? "Utilise un outil"
        let label = session.action?.label.flatMap { $0.isEmpty ? nil : $0 }
        switch session.state {
        case .needsYou: detail = nil
        case .working: detail = label.map { "\(verb) : \($0)" } ?? verb
        case .unread: detail = "A terminé, le résultat est à lire"
        case .idle: detail = "Disponible, attend du travail"
        case .unknown: detail = "On ne sait pas ce qu’il fait"
        }
    }

    // Someone must stay on screen when there is nobody to show, or the app could not be quit.
    init(guide title: String, detail: String, lost: Bool) {
        id = Self.guideID
        role = Role(team: 0, headgear: .hood, skin: 0, find: .amphora)
        state = lost ? .unknown : .idle
        (kind, since, project, question, link) = (nil, nil, nil, nil, nil)
        helpers = 0
        self.title = title
        self.detail = detail
    }

    private static let verbs = [
        "read": "Lit", "write": "Écrit", "run": "Exécute", "web": "Cherche sur le web", "delegate": "Délègue",
        "ask": "Prépare une question",
    ]

    func urgency(now: Date) -> Int { VigieCore.urgency(waitingSeconds: seconds(now)) }

    private func seconds(_ now: Date) -> Double { since.map { now.timeIntervalSince1970 - $0 / 1000 } ?? 0 }

    func caption(now: Date) -> String {
        if id == Self.guideID { return "Vigie" }
        return [role.agent.label, project, state.label, since == nil ? nil : formatElapsed(seconds(now))]
            .compactMap { $0 }
            .joined(separator: "\u{a0}· ")
    }

    var footnote: String? {
        var parts: [String] = []
        if helpers > 0 { parts.append(helpers == 1 ? "1 sous-agent" : "\(helpers) sous-agents") }
        if link == nil, id != Self.guideID { parts.append("rien à ouvrir pour cette session") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
