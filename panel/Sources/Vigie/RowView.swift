import SwiftUI
import VigieCore

struct RowView: View {
    let row: Row
    let isHovered: Bool

    private var state: SessionState { row.session.state }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: state == .needsYou ? 16 : 12, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(row.title)
                        .font(.system(size: state == .needsYou ? 14 : 13, weight: titleWeight))
                        .foregroundStyle(state == .idle ? Color.quiet : .primary)
                    if state == .idle { project.layoutPriority(1) }
                    Spacer(minLength: 0)
                    Text(row.elapsed)
                        .font(.system(size: 11).monospacedDigit())
                        .foregroundStyle(Color.quiet)
                        .fixedSize()
                }
                .lineLimit(1)
                if state == .needsYou {
                    Text(row.question)
                        .font(.system(size: 13))
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                if state != .idle { details }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, state == .needsYou ? 8 : 4)
        .background(background, in: .rect(cornerRadius: 8))
        .contentShape(.rect)
    }

    private var project: some View {
        Text(row.session.project ?? "").font(.system(size: 11)).foregroundStyle(Color.quiet)
    }

    private var details: some View {
        HStack(spacing: 4) {
            project.fontWeight(.medium).layoutPriority(1)
            if let action = row.actionLabel {
                Text("· \(action)")
            }
            Spacer(minLength: 4)
            if row.session.runningAgents > 0 {
                HStack(spacing: 3) {
                    Image(systemName: "person.2.fill").font(.system(size: 9))
                    Text("\(row.session.runningAgents)")
                }
                .fixedSize()
                .padding(.trailing, 4)
                .help("Sous-agents en cours")
            }
            if let plan = row.session.plan {
                HStack(spacing: 4) {
                    ProgressBar(fraction: plan.total > 0 ? Double(plan.done) / Double(plan.total) : 0)
                    Text("\(plan.done)/\(plan.total)")
                }
                .fixedSize()
                .help("Avancement du plan")
            }
        }
        .font(.system(size: 11).monospacedDigit())
        .foregroundStyle(Color.quiet)
        .lineLimit(1)
    }

    private var titleWeight: Font.Weight {
        switch state {
        case .needsYou: .semibold
        case .idle: .regular
        default: .medium
        }
    }

    private var symbol: String {
        switch state {
        case .needsYou: "hand.raised.fill"
        case .unread: "checkmark.circle.fill"
        case .unknown: "questionmark.circle"
        case .idle: "moon.zzz"
        case .working:
            switch row.session.action?.kind {
            case "read": "doc.text"
            case "write": "pencil"
            case "run": "terminal"
            case "delegate": "person.2"
            case "web": "globe"
            case "ask": "questionmark.bubble"
            default: "gearshape"
            }
        }
    }

    private var tint: Color {
        switch state {
        case .needsYou: .orange
        case .unread: .blue
        case .working: .green
        case .unknown, .idle: .secondary
        }
    }

    private var background: Color {
        if state == .needsYou { return .orange.opacity(isHovered ? 0.28 : 0.18) }
        return .primary.opacity(isHovered ? 0.08 : 0)
    }
}

extension Color {
    // The system secondary colour falls under 4.5:1 at 11 pt on the orange rows in light mode.
    static let quiet = Color.primary.opacity(0.7)
}

private struct ProgressBar: View {
    let fraction: Double

    var body: some View {
        Capsule().fill(.quaternary)
            .frame(width: 32, height: 4)
            .overlay(alignment: .leading) {
                Capsule().fill(Color.quiet).frame(width: 32 * min(max(fraction, 0), 1), height: 4)
            }
    }
}
