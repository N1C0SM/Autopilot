import SwiftUI
import Supabase

/// Un aviso del panel, venga de donde venga, con el sitio donde se resuelve. Igual que `adminNotices.ts` en la web.
struct AdminNotice: Identifiable, Equatable {
    let id: UUID
    /// De `notifications` (rutinas por revisar, lanzamiento) o de `admin_notifications` (cancelaciones de Stripe).
    let fromAccount: Bool
    let title: String
    let detail: String
    let at: String
    var read: Bool
    let target: AppSection?
}

enum AdminNotices {
    private static let targets: [String: AppSection] = ["routine_pending": .adminRoutines, "launch_ready": .adminRoadmap, "feedback": .adminFeedback]
    /// La tabla aún no existe en esa base: no es un fallo, es que no hay avisos de ese tipo.
    private static let missing = ["42P01", "PGRST205"]

    private struct Cancellation: Decodable {
        let id: UUID; let user_id: UUID; let kind: String; let plan_key: String
        let period_end: String?; let read_at: String?; let created_at: String
    }
    private struct Person: Decodable { let user_id: UUID; let name: String?; let email: String? }

    static func load(userId: UUID) async throws -> [AdminNotice] {
        async let account: [AppNotice] = Backend.client.from("notifications").select("id, type, title, message, read, created_at")
            .eq("user_id", value: userId).in("type", values: Array(targets.keys))
            .order("created_at", ascending: false).limit(50).execute().value
        async let ended = cancellations()
        let own = try await account.map {
            AdminNotice(id: $0.id, fromAccount: true, title: $0.title, detail: $0.message ?? "", at: $0.created_at, read: $0.read,
                        target: targets[$0.type ?? ""])
        }
        return try await (own + ended).sorted { $0.at > $1.at }
    }

    private static func cancellations() async throws -> [AdminNotice] {
        let rows: [Cancellation]
        do {
            rows = try await Backend.client.from("admin_notifications").select("id, user_id, kind, plan_key, period_end, read_at, created_at")
                .order("created_at", ascending: false).limit(50).execute().value
        } catch let error as PostgrestError where missing.contains(error.code ?? "") { return [] }
        guard !rows.isEmpty else { return [] }
        let people: [Person] = (try? await Backend.client.from("profiles").select("user_id, name, email")
            .in("user_id", values: rows.map { $0.user_id.uuidString.lowercased() }).execute().value) ?? []
        return rows.map { row in
            let person = people.first { $0.user_id == row.user_id }
            let name = person?.name?.trimmingCharacters(in: .whitespaces) ?? ""
            let who = name.isEmpty ? person?.email ?? "Una cuenta eliminada" : name
            let plan = row.plan_key == "coach" ? "Coach" : "Plus"
            let scheduled = row.kind == "scheduled_cancel"
            let until = row.period_end.flatMap { DateFormatter.ymd.date(from: String($0.prefix(10))) }?
                .formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_ES")))
            return AdminNotice(id: row.id, fromAccount: false, title: scheduled ? "\(who) cancela \(plan)" : "\(who) ya no tiene \(plan)",
                               detail: scheduled ? until.map { "Lo conserva hasta el \($0)." } ?? "Lo conserva hasta que acabe el periodo pagado." : "Su suscripción ha terminado.",
                               at: row.created_at, read: row.read_at != nil, target: .adminUsers)
        }
    }

    static func markRead(_ notices: [AdminNotice]) async -> Bool {
        let own = notices.filter(\.fromAccount).map { $0.id.uuidString.lowercased() }
        let ended = notices.filter { !$0.fromAccount }.map { $0.id.uuidString.lowercased() }
        do {
            if !own.isEmpty { try await Backend.client.from("notifications").update(["read": true]).in("id", values: own).execute() }
            if !ended.isEmpty {
                try await Backend.client.from("admin_notifications").update(["read_at": ISO8601DateFormatter().string(from: Date())]).in("id", values: ended).execute()
            }
            return true
        } catch { return false }
    }
}

/// Los avisos del panel, compartidos por Hoy y Avisos.
@MainActor
final class AdminNoticeCenter: ObservableObject {
    static let shared = AdminNoticeCenter()
    @Published private(set) var notices: [AdminNotice]?
    @Published private(set) var failed = false

    func load(_ userId: UUID?) async {
        guard let userId else { return }
        // En su propia tarea: si la pantalla se repinta al cargar, iOS corta la petición y parecía un fallo.
        await Task {
            do { notices = try await AdminNotices.load(userId: userId); failed = false } catch { failed = notices == nil }
        }.value
    }

    /// Se marca al tocar y la red va detrás; si falla, vuelve a estar sin leer.
    func markRead(_ read: [AdminNotice]) {
        let pending = read.filter { !$0.read }
        guard !pending.isEmpty else { return }
        set(pending, true)
        Task { if await !AdminNotices.markRead(pending) { set(pending, false); Haptics.error() } }
    }

    private func set(_ changed: [AdminNotice], _ read: Bool) {
        let ids = Set(changed.map(\.id))
        notices = notices?.map { var copy = $0; if ids.contains($0.id) { copy.read = read }; return copy }
    }
}

/// Una fila por aviso: tocarla la marca como leída y te lleva a donde se resuelve.
struct AdminNoticeRow: View {
    let notice: AdminNotice
    var separator = true
    let onNavigate: (AppSection) -> Void

    var body: some View {
        AdminRow(title: notice.title, detail: notice.detail, chevron: notice.target != nil, strong: !notice.read, separator: separator, action: {
            AdminNoticeCenter.shared.markRead([notice])
            if let target = notice.target { onNavigate(target) }
        }) {
            HStack(spacing: 8) {
                Text(NoticesRepo.ago(notice.at)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                if !notice.read { Circle().fill(Palette.brandGold).frame(width: 8, height: 8).accessibilityLabel("Sin leer") }
            }
        }
    }
}

/// Admin → Avisos: rutinas que revisar, cancelaciones y el lanzamiento, en una lista.
struct AdminNotificationsView: View {
    @EnvironmentObject private var session: SessionModel
    @ObservedObject private var center = AdminNoticeCenter.shared
    var onNavigate: (AppSection) -> Void = { _ in }
    @State private var testing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let notices = center.notices {
                    if notices.isEmpty {
                        EmptyStateView(symbol: "bell", title: "Todo al día",
                                       message: "Aquí verás las rutinas por revisar, las cancelaciones y cuándo se puede lanzar.")
                            .frame(maxWidth: .infinity).padding(.top, 60)
                    } else {
                        AdminList {
                            ForEach(notices) { AdminNoticeRow(notice: $0, separator: $0.id != notices.first?.id, onNavigate: onNavigate) }
                        }
                        if notices.contains(where: { !$0.read }) {
                            Button("Marcar todo como leído") { Haptics.tap(); center.markRead(notices) }.buttonStyle(.pillSecondary)
                        }
                    }
                } else if center.failed {
                    AdminErrorCard(title: "No se han podido cargar los avisos", message: "Comprueba la conexión e inténtalo de nuevo.") {
                        Task { await center.load(session.userId) }
                    }
                } else {
                    AdminLoadingView()
                }
                #if os(iOS)
                AdminList {
                    AdminRow(title: "Probar las notificaciones", detail: "Todas las que manda la app, en este iPhone", chevron: true, strong: false, separator: false, action: { testing = true }) { EmptyView() }
                }
                #endif
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .screenBackground()
        #if os(iOS)
        .sheet(isPresented: $testing) { NoticeTester() }
        #endif
        .refreshable { await center.load(session.userId) }
        .task { await center.load(session.userId) }
    }
}

#if os(iOS)
/// «Probar las notificaciones», en Ajustes → Administración y en Admin → Avisos: todas; al tocar una llega la de verdad a este iPhone.
struct NoticeTester: View {
    @EnvironmentObject private var session: SessionModel
    @Environment(\.dismiss) private var dismiss
    @State private var groups: [(group: String, items: [HabitReminders.Sample])] = []
    /// Las enviadas que aún no han llegado.
    @State private var sent: Set<String> = []
    @State private var blocked = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(blocked ? "El iPhone no deja salir las notificaciones de Autopilot. Actívalas en los Ajustes del iPhone." : "Toca una y llega en 5 segundos. Bloquea el iPhone para verla ahí. No se avisa a nadie más.")
                        .font(.apSubhead).foregroundStyle(Palette.muted).padding(.horizontal, 4)
                    ForEach(groups, id: \.group) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.group).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
                            VStack(spacing: 0) {
                                ForEach(group.items) { item in
                                    if item.id != group.items.first?.id { Rectangle().fill(Palette.separator).frame(height: 0.5) }
                                    row(item)
                                }
                            }
                            .padding(.horizontal, 16).surface(Radius.card)
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 28)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("Probar las notificaciones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } } }
            .task { groups = await HabitReminders.samples(userId: session.userId) }
        }
    }

    private func row(_ item: HabitReminders.Sample) -> some View {
        Button { send(item) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(.apBody).foregroundStyle(Palette.foreground)
                    Text("\(item.title). \(item.body)").font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(sent.contains(item.id) ? "Enviada" : "Probar").font(.apSubhead.weight(.semibold)).foregroundStyle(sent.contains(item.id) ? Palette.brandGold : Palette.foreground)
                    .contentTransition(.opacity)
            }
            .padding(.vertical, 10).frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Probar: \(item.name)")
    }

    private func send(_ item: HabitReminders.Sample) {
        Haptics.tap()
        withAnimation(.smooth(duration: 0.2)) { _ = sent.insert(item.id) }
        Task {
            let out = await HabitReminders.sendTest(item)
            blocked = !out
            if out { try? await Task.sleep(for: .seconds(5)) } else { Haptics.error() }
            withAnimation(.smooth(duration: 0.2)) { _ = sent.remove(item.id) }
        }
    }
}
#endif

/// Admin → Sugerencias (`AdminFeedback.tsx` en la web): lo que pide la gente y por qué cancela. Al abrirla, lo nuevo queda leído.
struct AdminFeedbackView: View {
    private struct Person: Decodable { let user_id: UUID; let name: String?; let email: String? }
    @State private var rows: [Feedback.Row]?
    @State private var people: [UUID: String] = [:]
    @State private var failed = false
    /// La denuncia cuyo mensaje se va a borrar del chat.
    @State private var removing: Feedback.Row?

    private var reasons: [(title: String, count: Int)] {
        Feedback.reasons.map { reason in (reason.title, (rows ?? []).filter { $0.kind == "cancel" && $0.reason == reason.id }.count) }
            .filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if let rows {
                    if rows.isEmpty {
                        EmptyStateView(symbol: "bubble.left", title: "Aún no hay sugerencias", message: "Aquí verás lo que la gente pide y por qué cancela.")
                            .frame(maxWidth: .infinity).padding(.top, 60)
                    } else {
                        if !reasons.isEmpty {
                            AdminList(header: "Por qué cancelan") {
                                ForEach(reasons, id: \.title) { item in
                                    HStack { Text(item.title).font(.apBody); Spacer(); Text("\(item.count)").font(.apHeadline.monospacedDigit()) }
                                        .padding(.horizontal, 16).frame(minHeight: 52).accessibilityElement(children: .combine)
                                        .overlay(alignment: .top) { if item.title != reasons.first?.title { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 16) } }
                                }
                            }
                        }
                        AdminList { ForEach(rows) { row($0, first: $0.id == rows.first?.id) } }
                    }
                } else if failed {
                    AdminErrorCard(title: "No se han podido cargar las sugerencias", message: "Comprueba la conexión e inténtalo de nuevo.") { Task { await load() } }
                } else { AdminLoadingView() }
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 28)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .screenBackground()
        .refreshable { await load() }
        .task { await load() }
        .confirmationDialog("¿Borrar este mensaje del chat del grupo?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { item in
            Button("Borrar el mensaje", role: .destructive) {
                Task {
                    guard let id = item.chat_message, await GroupChats.delete(id) else { Haptics.error(); return }
                    Haptics.success(); await load()
                }
            }
        } message: { _ in Text("No se puede deshacer.") }
    }

    private func row(_ item: Feedback.Row, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("\(item.label) · \(people[item.user_id] ?? "Alguien")").lineLimit(1)
                Spacer(minLength: 8)
                Text(NoticesRepo.ago(item.created_at)).monospacedDigit()
                if item.read_at == nil { Circle().fill(Palette.brandGold).frame(width: 8, height: 8).accessibilityLabel("Nueva") }
            }
            .font(.apFootnote).foregroundStyle(Palette.muted)
            if !item.message.isEmpty { Text(item.message).font(.apBody.weight(item.read_at == nil ? .semibold : .regular)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
            if let id = item.chat_message, item.message.contains("«Imagen»") { ChatImage(id: id).frame(width: 224).padding(.top, 8) }
            if item.chat_message != nil { Button("Borrar el mensaje") { Haptics.warning(); removing = item }.buttonStyle(PillButtonStyle(kind: .secondary, height: 44)).padding(.top, 8) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 14)
        .overlay(alignment: .top) { if !first { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 16) } }
    }

    private func load() async {
        guard let fresh: [Feedback.Row] = try? await Backend.client.from("user_feedback").select()
            .order("created_at", ascending: false).limit(200).execute().value else { failed = rows == nil; return }
        failed = false
        rows = fresh
        let ids = Set(fresh.map { $0.user_id.uuidString.lowercased() })
        if !ids.isEmpty, let found: [Person] = try? await Backend.client.from("profiles").select("user_id, name, email").in("user_id", values: Array(ids)).execute().value {
            people = found.reduce(into: [:]) { out, person in
                let name = person.name?.trimmingCharacters(in: .whitespaces) ?? ""
                out[person.user_id] = name.isEmpty ? person.email : name
            }
        }
        let new = fresh.filter { $0.read_at == nil }.map { $0.id.uuidString.lowercased() }
        if !new.isEmpty { _ = try? await Backend.client.from("user_feedback").update(["read_at": ISO8601DateFormatter().string(from: Date())]).in("id", values: new).execute() }
    }
}
