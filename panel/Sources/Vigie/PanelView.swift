import SwiftUI
import VigieCore

struct PanelView: View {
    let model: PanelModel
    let openLink: (URL) -> Void
    let showMenu: () -> Void
    let hide: () -> Void
    let onHeight: (CGFloat) -> Void

    private static let headerHeight: CGFloat = 40

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                content
                    .padding([.horizontal, .bottom], 8)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        onHeight($0 + Self.headerHeight)
                    }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(width: FloatingPanel.width)
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.separator) }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Group {
                if let problem = model.problem {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                } else {
                    Text(model.board?.summary ?? "Connexion…")
                }
            }
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            headerButton("Menu", symbol: "ellipsis", action: showMenu)
            headerButton("Masquer le panneau", symbol: "xmark", action: hide)
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .frame(height: Self.headerHeight)
        .contentShape(.rect)
        .gesture(WindowDragGesture())
        .allowsWindowActivationEvents(true)
    }

    private func headerButton(_ label: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.quiet)
                .frame(width: 24, height: 24)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    @ViewBuilder private var content: some View {
        if let board = model.board, !board.sections.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(board.sections) { section in
                    VStack(alignment: .leading, spacing: section.state == .needsYou ? 4 : 0) {
                        Text(section.state.label)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color.quiet)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(section.rows) { row in item(row) }
                    }
                }
            }
            .opacity(model.problem == nil ? 1 : 0.5)
        } else if model.board != nil {
            Text("Aucune session ouverte")
                .foregroundStyle(Color.quiet)
                .frame(maxWidth: .infinity, minHeight: 44)
        } else {
            Color.clear.frame(height: 4)
        }
    }

    @ViewBuilder private func item(_ row: Row) -> some View {
        if let link = row.session.link {
            Button {
                openLink(link)
            } label: {
                RowView(row: row, isHovered: model.hovered == row.id)
            }
            .buttonStyle(.plain)
            .onHover { inside in
                if inside { model.hovered = row.id } else if model.hovered == row.id { model.hovered = nil }
            }
            .accessibilityLabel(row.spoken)
            .accessibilityHint("Ouvre la session dans Claude")
        } else {
            RowView(row: row, isHovered: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.spoken)
        }
    }
}
