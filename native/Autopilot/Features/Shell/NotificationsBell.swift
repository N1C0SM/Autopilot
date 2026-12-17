import SwiftUI
import Supabase

/// Un aviso de la cuenta (tabla `notifications`): lo crean la renovación del plan, el ajuste de
/// macros, los recordatorios y los pagos. El mismo que lista la campana de la web.
struct AppNotice: Decodable, Identifiable, Equatable {
    let id: UUID
    let type: String?
    let title: String
    let message: String?
    var read: Bool
    let created_at: String
}

enum NoticesRepo {
    /// Los 20 últimos, como `NotificationsBell.tsx`.
    static func latest(userId: UUID) async throws -> [AppNotice] {
        try await Backend.client.from("notifications").select("id, type, title, message, read, created_at")
            .eq("user_id", value: userId).order("created_at", ascending: false).limit(20).execute().value
    }

    static func markRead(_ ids: [UUID]) async {
        guard !ids.isEmpty else { return }
        struct Update: Encodable { let read: Bool }
        _ = try? await Backend.client.from("notifications").update(Update(read: true))
            .in("id", values: ids.map { $0.uuidString.lowercased() }).execute()
    }

    /// «Ahora», «5 min», «3 h», «2 d» y, pasada una semana, «12 nov» (con el año si no es este):
    /// `noticeAgo` de la web (`src/shared/lib/noticeTime.ts`). Nunca «0m».
    static func ago(_ iso: String, now: Date = Date()) -> String {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = withFraction.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) else { return "" }
        let mins = max(0, Int(now.timeIntervalSince(date) / 60))
        if mins < 1 { return "Ahora" }
        if mins < 60 { return "\(mins) min" }
        let hours = mins / 60
        if hours < 24 { return "\(hours) h" }
        let days = hours / 24
        if days < 7 { return "\(days) d" }
        let months = ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sept", "oct", "nov", "dic"]
        let calendar = Calendar.current
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        let day = "\(parts.day ?? 1) \(months[max(0, min(11, (parts.month ?? 1) - 1))])"
        return parts.year == calendar.component(.year, from: now) ? day : "\(day) \(parts.year ?? 0)"
    }

    /// Icono gris por tipo, como `typeIcon` de la web.
    static func icon(_ type: String?) -> String {
        switch type {
        case "plan_renewed": "calendar.badge.clock"
        case "macros_adjusted": "target"
        case "reminder": "dumbbell"
        default: "tray"
        }
    }
}

/// Campana de la cabecera (iPhone) y de la barra de la ventana (Mac), como `NotificationsBell`
/// de la web: contador dorado de no leídos y, al abrirla, la lista; abrirla los marca como leídos.
struct NotificationsBell: View {
    @EnvironmentObject private var session: SessionModel
    @State private var notices: [AppNotice] = []
    @State private var open = false
    /// Los que estaban sin leer al abrir: se marcan en la hoja con el punto dorado.
    @State private var fresh: Set<String> = []

    private var unread: Int { notices.filter { !$0.read }.count }

    var body: some View {
        Button {
            Haptics.tap()
            open = true
            let ids = notices.filter { !$0.read }.map(\.id)
            fresh = Set(ids.map { "\($0)" })
            if !ids.isEmpty {
                for index in notices.indices { notices[index].read = true }
                Task { await NoticesRepo.markRead(ids) }
            }
        } label: {
            Image(systemName: "bell").resizable().scaledToFit().frame(width: 22, height: 22)
                .frame(width: 30, height: 30)
                .frame(width: 44, height: 44)
                .overlay(alignment: .topTrailing) {
                    if unread > 0 {
                        Text(unread > 9 ? "9+" : "\(unread)")
                            .font(.inter(size: 11, weight: .bold)).monospacedDigit()
                            .foregroundStyle(Palette.onGold)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Palette.gold, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                            .padding(2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Palette.foreground)
        .accessibilityLabel(unread > 0 ? "Notificaciones, \(unread) sin leer" : "Notificaciones")
        .task(id: session.userIdString) { await load() }
        .sheet(isPresented: $open) {
            NoticesSheet(notices: notices, fresh: fresh)
                .presentationDetents([.medium, .large])
                .presentationBackground(Palette.background)
                #if os(macOS)
                .frame(minWidth: 460, minHeight: 420)
                #endif
        }
    }

    private func load() async {
        guard let userId = session.userId, let rows = try? await NoticesRepo.latest(userId: userId) else { return }
        notices = rows
    }
}

/// La hoja «Notificaciones» (rediseño 12-2026): antetítulo y titular condensado, filas con hairline
/// sin tarjeta, punto dorado en las nuevas y la hora como antetítulo pequeño.
private struct NoticesSheet: View {
    let notices: [AppNotice]
    var fresh: Set<String> = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(fresh.isEmpty ? "Avisos" : "\(fresh.count) \(fresh.count == 1 ? "nueva" : "nuevas")").eyebrow()
                        Text("Notificaciones").font(.heading(34, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                    }
                    Spacer()
                    #if os(macOS)
                    Button("Cerrar") { dismiss() }.buttonStyle(.plain).foregroundStyle(Palette.gold)
                    #endif
                }
                if notices.isEmpty {
                    EmptyStateView(symbol: "bell", title: "Todo al día",
                                   message: "Aquí verás los cambios en tu plan y los recordatorios.")
                        .padding(.vertical, 24)
                } else {
                    // F4 (ref. 01): agrupación temporal — Hoy / Esta semana / Anteriores.
                    let grouped = Self.groupByTime(notices)
                    VStack(spacing: 0) {
                        ForEach(grouped, id: \.title) { section in
                            Text(section.title)
                                .font(.apCaption.weight(.semibold))
                                .foregroundStyle(Palette.muted)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, section.title == grouped.first?.title ? 0 : 20)
                                .padding(.bottom, 8)
                            ForEach(section.notices, id: \.id) { notice in
                                let isNew = fresh.contains("\(notice.id)")
                                HStack(alignment: .top, spacing: 14) {
                                    Image(systemName: NoticesRepo.icon(notice.type)).resizable().scaledToFit()
                                        .frame(width: 20, height: 20).foregroundStyle(isNew ? Palette.gold : Palette.muted)
                                        .frame(width: 24).padding(.top, 2).accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                                            Text(notice.title).font(.apHeadline)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                            Text(NoticesRepo.ago(notice.created_at))
                                                .font(.apCaption.weight(.semibold)).monospacedDigit()
                                                .foregroundStyle(isNew ? Palette.gold : Palette.muted).lineLimit(1).fixedSize()
                                        }
                                        if let message = notice.message, !message.isEmpty {
                                            Text(message).font(.apSubhead).foregroundStyle(Palette.muted)
                                                .fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                }
                                .padding(.vertical, 14)
                                .accessibilityElement(children: .combine)
                                .accessibilityValue(isNew ? "Nueva" : "")
                            }
                        }
                    }
                }
            }
            .padding(20)
        }
        .screenBackground()
    }

    // MARK: - Agrupación temporal (F4)

    private struct TimeSection {
        let title: String
        let notices: [AppNotice]
    }

    /// Agrupa notificaciones en "Hoy", "Esta semana" y "Anteriores" usando `created_at`.
    private static func groupByTime(_ notices: [AppNotice]) -> [TimeSection] {
        let cal = Calendar.current
        let now = Date()
        let startOfToday = cal.startOfDay(for: now)
        let startOfWeek  = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFallback = ISO8601DateFormatter()
        isoFallback.formatOptions = [.withInternetDateTime]

        func parse(_ s: String) -> Date {
            iso.date(from: s) ?? isoFallback.date(from: s) ?? .distantPast
        }

        var today:    [AppNotice] = []
        var week:     [AppNotice] = []
        var older:    [AppNotice] = []

        for n in notices {
            let d = parse(n.created_at)
            if d >= startOfToday       { today.append(n) }
            else if d >= startOfWeek   { week.append(n) }
            else                       { older.append(n) }
        }

        var result: [TimeSection] = []
        if !today.isEmpty { result.append(.init(title: "Hoy", notices: today)) }
        if !week.isEmpty  { result.append(.init(title: "Esta semana", notices: week)) }
        if !older.isEmpty { result.append(.init(title: "Anteriores", notices: older)) }
        return result
    }
}
