import SwiftUI
import Supabase

private struct AdminSubscriptionNotice: Decodable, Identifiable {
    let id: String
    let user_id: String
    let subscription_id: String
    let kind: String
    let plan_key: String
    let period_end: String?
    let read_at: String?
    let created_at: String
}

private struct AdminNoticeProfile: Decodable {
    let user_id: String
    let name: String?
    let email: String?
}

/// Admin-only operational inbox for Stripe cancellation events; it never edits billing state.
struct AdminNotificationsView: View {
    @State private var notices: [AdminSubscriptionNotice] = []
    @State private var profiles: [String: AdminNoticeProfile] = [:]
    @State private var loading = true
    @State private var failed = false

    private var unreadCount: Int { notices.filter { $0.read_at == nil }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Seguimiento").eyebrow()
                    Text("Actividad de suscripciones")
                        .font(.apTitle2)
                        .foregroundStyle(Palette.foreground)
                    Text("Cancelaciones de Plus y Coach recibidas desde Stripe.")
                        .font(.apSubhead)
                        .foregroundStyle(Palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 8) {
                    Image(systemName: "bell")
                        .font(.apFootnote.weight(.semibold))
                    Text(unreadCount == 0 ? "Todo al día" : "\(unreadCount) \(unreadCount == 1 ? "aviso nuevo" : "avisos nuevos")")
                        .font(.apFootnote)
                    Spacer()
                }
                .foregroundStyle(Palette.muted)

                if unreadCount > 0 {
                    Button("Marcar al día") {
                        Haptics.selection()
                        Task { await markAllRead() }
                    }
                    .font(.apFootnote.weight(.semibold))
                    .foregroundStyle(Palette.gold)
                    .frame(minHeight: 44)
                }

                if loading {
                    AdminLoadingView()
                } else if failed {
                    AdminErrorCard(title: "No se han podido cargar los avisos",
                                   message: "Comprueba la conexión e inténtalo de nuevo.") {
                        Task { await load() }
                    }
                } else if notices.isEmpty {
                    Card(padding: 8, radius: Radius.hero) {
                        EmptyStateView(
                            symbol: "bell",
                            title: "Sin cancelaciones",
                            message: "Cuando alguien programe o complete la cancelación de su plan, aparecerá aquí."
                        )
                    }
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(notices) { notice in
                            noticeRow(notice)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenBackground()
        .refreshable { await load() }
        .task { await load() }
    }

    private func noticeRow(_ notice: AdminSubscriptionNotice) -> some View {
        let scheduled = notice.kind == "scheduled_cancel"
        let plan = notice.plan_key == "coach" ? "Coach" : "Plus"
        let profile = profiles[notice.user_id]
        let name = profile?.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = (name?.isEmpty == false ? name : nil) ?? profile?.email ?? "Cuenta eliminada"

        return Card(padding: 15) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: scheduled ? "calendar.badge.clock" : "xmark.circle")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(notice.read_at == nil ? Palette.gold : Palette.muted)
                    .frame(width: 40, height: 40)
                    .background(notice.read_at == nil ? Palette.gold.opacity(0.12) : Palette.secondary, in: Circle())
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Text(scheduled ? "Cancelación programada" : "Suscripción finalizada")
                            .font(.apHeadline)
                            .foregroundStyle(Palette.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(plan)
                            .font(.apCaption.weight(.semibold))
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Palette.secondary, in: Capsule())
                        Spacer(minLength: 0)
                    }

                    Text(noticeMessage(name: displayName, plan: plan, scheduled: scheduled, periodEnd: notice.period_end))
                        .font(.apSubhead)
                        .foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 8) {
                        Text(relativeDate(notice.created_at))
                            .font(.apFootnote)
                            .foregroundStyle(Palette.muted)
                        Spacer()
                        if notice.read_at == nil {
                            Button("Marcar leído") {
                                Haptics.selection()
                                Task { await markRead(notice) }
                            }
                            .font(.apFootnote.weight(.semibold))
                            .foregroundStyle(Palette.gold)
                            .frame(minHeight: 44)
                            .accessibilityHint("Marca este aviso como leído")
                        } else {
                            Text("Leído")
                                .font(.apFootnote)
                                .foregroundStyle(Palette.muted)
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    private func noticeMessage(name: String, plan: String, scheduled: Bool, periodEnd: String?) -> String {
        if scheduled {
            let date = periodEnd.flatMap(dateLabel)
            return "\(name) ha solicitado cancelar \(plan)\(date.map { "; mantiene el acceso hasta el \($0)" } ?? "")."
        }
        return "\(name) ya no tiene activa su suscripción \(plan)."
    }

    private func dateLabel(_ value: String) -> String? {
        guard let date = parseDate(value) else { return nil }
        return date.formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "es_ES")))
    }

    private func relativeDate(_ value: String) -> String {
        guard let date = parseDate(value) else { return "Aviso reciente" }
        return date.formatted(.relative(presentation: .named).locale(Locale(identifier: "es_ES")))
    }

    private func parseDate(_ value: String) -> Date? {
        ISO8601DateFormatter().date(from: value)
    }

    @MainActor
    private func markAllRead() async {
        let ids = notices.filter { $0.read_at == nil }.map { $0.id }
        guard !ids.isEmpty else { return }
        let timestamp = ISO8601DateFormatter().string(from: Date())
        do {
            try await Backend.client
                .from("admin_notifications")
                .update(["read_at": timestamp])
                .in("id", values: ids)
                .execute()
            await load()
        } catch {
            Haptics.error()
        }
    }

    @MainActor
    private func load() async {
        loading = true
        do {
            let rows: [AdminSubscriptionNotice] = try await Backend.client
                .from("admin_notifications")
                .select()
                .order("created_at", ascending: false)
                .limit(100)
                .execute()
                .value
            let people: [AdminNoticeProfile] = (try? await Backend.client
                .from("profiles")
                .select("user_id, name, email")
                .execute()
                .value) ?? []
            notices = rows
            profiles = Dictionary(people.map { ($0.user_id, $0) }, uniquingKeysWith: { first, _ in first })
            failed = false
        } catch {
            failed = true
        }
        loading = false
    }

    @MainActor
    private func markRead(_ notice: AdminSubscriptionNotice) async {
        do {
            let timestamp = ISO8601DateFormatter().string(from: Date())
            try await Backend.client
                .from("admin_notifications")
                .update(["read_at": timestamp])
                .eq("id", value: notice.id)
                .execute()
            await load()
        } catch {
            Haptics.error()
        }
    }
}
