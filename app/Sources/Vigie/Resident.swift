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
    let logo: String?
    let background: [BackgroundTask]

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
        logo = session.logo
        background = session.state == .background ? session.background : []
        let verb = Self.verbs[session.action?.kind ?? ""] ?? "Utilise un outil"
        let label = session.action?.label.flatMap { $0.isEmpty ? nil : $0 }
        switch session.state {
        case .needsYou: detail = nil
        case .working: detail = label.map { "\(verb) : \($0)" } ?? verb
        case .background: detail = nil
        case .unread: detail = "A terminé, le résultat est à lire"
        case .idle: detail = "Disponible, attend du travail"
        case .unknown: detail = "On ne sait pas ce qu’il fait"
        }
    }

    init(sample role: Role, logo: String, project: String) {
        (id, title) = (project, project)
        self.role = role
        self.logo = logo
        self.project = project
        state = .unknown
        (kind, since, detail, question, link, background, helpers) = (nil, nil, nil, nil, nil, [], 0)
    }

    // Someone must stay on screen when there is nobody to show, or the app could not be quit.
    init(guide title: String, detail: String, lost: Bool) {
        id = Self.guideID
        role = Role(team: 0, headgear: .hood, skin: 0, find: .amphora)
        state = lost ? .unknown : .idle
        (kind, since, project, question, link, logo) = (nil, nil, nil, nil, nil, nil)
        background = []
        helpers = 0
        self.title = title
        self.detail = detail
    }

    private static let verbs = [
        "read": "Lit", "write": "Écrit", "run": "Exécute", "web": "Cherche sur le web", "delegate": "Délègue",
        "ask": "Prépare une question",
    ]

    func urgency(now: Date) -> Int { VigieCore.urgency(waitingSeconds: seconds(now)) }

    private func seconds(_ now: Date) -> Double { Self.seconds(since: since, now) }

    private static func seconds(since: Double?, _ now: Date) -> Double {
        since.map { now.timeIntervalSince1970 - $0 / 1000 } ?? 0
    }

    func body(now: Date) -> String? {
        guard state == .background else { return question ?? detail }
        guard let job = background.first else { return "Attend une tâche en arrière-plan" }
        let label = job.label.flatMap { $0.isEmpty ? nil : $0 } ?? "une commande"
        let time =
            job.since == nil ? "" : "\u{a0}·\u{a0}\(formatElapsed(Self.seconds(since: job.since, now)))"
        let others = background.count - 1
        return "Attend : \(label.prefix(110))\(time)"
            + (others > 0 ? "\n+ \(others) \(others == 1 ? "autre" : "autres")" : "")
    }

    func caption(now: Date) -> String {
        if id == Self.guideID { return "Vigie" }
        return [
            role.agent.label, project, state.label,
            since == nil || state == .background ? nil : formatElapsed(seconds(now)),
        ]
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
