import SwiftUI

/// Admin → Gestionar en el iPhone (`AdminManage.tsx` en la web): todo lo demás, como Ajustes, con una línea que dice qué hay dentro.
struct AdminManageView: View {
    @EnvironmentObject private var session: SessionModel
    var onNavigate: (AppSection) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Button("Entrenar") { Haptics.tap(); session.setTraining(true) }
                    .buttonStyle(.pill)
                    .accessibilityHint("Abre tu app de entreno con esta misma cuenta")
                ForEach(AppSection.adminGroups.dropFirst(), id: \.label) { group in
                    AdminList(header: group.label) {
                        ForEach(group.items) { item in
                            AdminRow(title: item.title, detail: item.adminHint, separator: item != group.items.first) { onNavigate(item) }
                        }
                    }
                }
                AdminList {
                    AdminRow(title: "Cambiar de cuenta", chevron: false, separator: false) { session.showPicker = true }
                    AdminRow(title: "Cerrar sesión", chevron: false, destructive: true) { Task { await session.signOut() } }
                }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .screenBackground()
    }
}

/// Lista agrupada del panel, como las de Ajustes: título en gris y filas en una tarjeta lisa.
struct AdminList<Content: View>: View {
    var header: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let header {
                Text(header).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                    .padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content }.surface()
        }
    }
}

/// Fila que se toca entera: título, una línea y, a la derecha, su dato y la flecha.
struct AdminRow<Trailing: View>: View {
    let title: String
    var detail: String?
    var chevron = true
    var destructive = false
    var strong = false
    var separator = true
    let action: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        Button { Haptics.tap(); action() } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.apBody.weight(strong ? .semibold : .regular))
                        .foregroundStyle(destructive ? Palette.destructive : Palette.foreground)
                    if let detail, !detail.isEmpty { Text(detail).font(.apFootnote).foregroundStyle(Palette.muted) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing
                if chevron { DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6)).accessibilityHidden(true) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(minHeight: 52)
            .overlay(alignment: .top) {
                if separator { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 16) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension AdminRow where Trailing == EmptyView {
    init(title: String, detail: String? = nil, chevron: Bool = true, destructive: Bool = false, separator: Bool = true, action: @escaping () -> Void) {
        self.init(title: title, detail: detail, chevron: chevron, destructive: destructive, separator: separator, action: action) { EmptyView() }
    }
}
