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

    /// Hora del aviso en el centro de notificaciones (ref. 01): «8:00» hoy, «Ayer», el día de la semana
    /// («Lun») esta semana y, antes, «8 dic».
    static func stamp(_ iso: String, now: Date = Date()) -> String {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = withFraction.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) else { return "" }
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "es_ES")
        if cal.isDateInToday(date) { f.dateFormat = "H:mm"; return f.string(from: date) }
        if cal.isDateInYesterday(date) { return "Ayer" }
        if let week = cal.dateInterval(of: .weekOfYear, for: now), week.contains(date) {
            f.dateFormat = "EEE"; return f.string(from: date).replacingOccurrences(of: ".", with: "").capitalized
        }
        return ago(iso, now: now)
    }

    /// Icono gris por tipo, como `typeIcon` de la web.
    static func icon(_ type: String?) -> String {
        switch type {
        case "plan_renewed": "person"
        case "macros_adjusted": "fork.knife"
        case "reminder": "calendar"
        case "record": "chart.bar"
        case "scan": "viewfinder"
        case "goal": "trophy"
        default: "bell"
        }
    }
}

/// Campana de la cabecera (iPhone) y de la barra de la ventana (Mac): un círculo gris con punto
/// dorado si hay avisos sin leer (ref. 01). En el iPhone abre «Notificaciones» como pantalla con «‹»;
/// en el Mac, como hoja. Abrirla marca los avisos como leídos.
struct NotificationsBell: View {
    @EnvironmentObject private var session: SessionModel
    @State private var notices: [AppNotice] = []
    @State private var open = false
    /// Los que estaban sin leer al abrir: se marcan en la lista con el punto dorado.
    @State private var fresh: Set<String> = []

    private var unread: Int { notices.filter { !$0.read }.count }

    var body: some View {
        CircleIconButton(symbol: "bell", label: unread > 0 ? "Notificaciones, \(unread) sin leer" : "Notificaciones",
                         dot: unread > 0) {
            let ids = notices.filter { !$0.read }.map(\.id)
            fresh = Set(ids.map { "\($0)" })
            if !ids.isEmpty {
                for index in notices.indices { notices[index].read = true }
                Task { await NoticesRepo.markRead(ids) }
            }
            open = true
        }
        .task(id: session.userIdString) { await load() }
        #if os(iOS)
        .navigationDestination(isPresented: $open) {
            NoticesScreen(notices: notices, fresh: $fresh)
        }
        #else
        .sheet(isPresented: $open) {
            NavigationStack { NoticesScreen(notices: notices, fresh: $fresh) }
                .frame(minWidth: 460, minHeight: 520)
        }
        #endif
    }

    private func load() async {
        guard let userId = session.userId, let rows = try? await NoticesRepo.latest(userId: userId) else { return }
        notices = rows
    }
}

/// Centro de notificaciones (ref. 01): título centrado, filtros en cápsula y los avisos en tarjetas
/// agrupadas por «Hoy», «Esta semana» y «Anteriores», con su icono en círculo y la hora a la derecha.
struct NoticesScreen: View {
    let notices: [AppNotice]
    @Binding var fresh: Set<String>
    @State private var category = 0
    #if os(macOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    private static let categories = ["Todas", "Entreno", "Progreso", "Cuenta"]

    private static func belongs(_ notice: AppNotice, to category: Int) -> Bool {
        guard category > 0 else { return true }
        let group = switch (notice.type ?? "") {
        case "reminder", "workout", "training": 1
        case "macros_adjusted", "record", "scan", "progress": 2
        default: 3
        }
        return group == category
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                FilterChips(options: Self.categories, selection: $category, fill: true)
                let filtered = notices.filter { Self.belongs($0, to: category) }
                if filtered.isEmpty {
                    EmptyStateView(symbol: "bell", title: "Todo al día",
                                   message: category == 0 ? "Aquí verás los cambios en tu plan y los recordatorios."
                                                          : "Cuando haya novedades, aparecerán aquí.")
                        .padding(.vertical, 32)
                } else {
                    ForEach(Self.groupByTime(filtered), id: \.title) { section in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(section.title).font(.apTitle3).accessibilityAddTraits(.isHeader)
                            VStack(spacing: 0) {
                                ForEach(section.notices.indices, id: \.self) { index in
                                    row(section.notices[index])
                                    if index < section.notices.count - 1 {
                                        Divider().overlay(Palette.secondary).padding(.leading, 74)
                                    }
                                }
                            }
                            .surface(Radius.card)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 32)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .screenBackground()
        .navigationTitle("Notificaciones")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        #endif
        .toolbar {
            #if os(macOS)
            ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() } }
            #endif
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Marcar todas como leídas", systemImage: "checkmark.circle") { fresh = [] }
                        .disabled(fresh.isEmpty)
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Palette.foreground)
                        .frame(width: 40, height: 40).background(Circle().fill(Palette.card))
                }
                .accessibilityLabel("Más opciones")
            }.withoutGlass()
        }
    }

    private func row(_ notice: AppNotice) -> some View {
        let isNew = fresh.contains("\(notice.id)")
        return HStack(alignment: .center, spacing: 14) {
            RoundIcon(symbol: NoticesRepo.icon(notice.type))
            VStack(alignment: .leading, spacing: 3) {
                Text(notice.title).font(.apHeadline).foregroundStyle(Palette.foreground)
                if let message = notice.message, !message.isEmpty {
                    Text(message).font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 8) {
                Text(NoticesRepo.stamp(notice.created_at)).font(.apFootnote).monospacedDigit()
                    .foregroundStyle(Palette.muted).lineLimit(1).fixedSize()
                Circle().fill(Palette.gold).frame(width: 8, height: 8).opacity(isNew ? 1 : 0)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 14)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isNew ? "Nueva" : "")
    }

    // MARK: - Agrupación temporal

    private struct TimeSection {
        let title: String
        let notices: [AppNotice]
    }

    /// Agrupa en «Hoy», «Esta semana» y «Anteriores» por `created_at`.
    private static func groupByTime(_ notices: [AppNotice]) -> [TimeSection] {
        let cal = Calendar.current
        let now = Date()
        let startOfToday = cal.startOfDay(for: now)
        let startOfWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start ?? startOfToday
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let isoFallback = ISO8601DateFormatter()
        func parse(_ s: String) -> Date { iso.date(from: s) ?? isoFallback.date(from: s) ?? .distantPast }

        var today: [AppNotice] = [], week: [AppNotice] = [], older: [AppNotice] = []
        for n in notices {
            let d = parse(n.created_at)
            if d >= startOfToday { today.append(n) } else if d >= startOfWeek { week.append(n) } else { older.append(n) }
        }
        var result: [TimeSection] = []
        if !today.isEmpty { result.append(.init(title: "Hoy", notices: today)) }
        if !week.isEmpty { result.append(.init(title: "Esta semana", notices: week)) }
        if !older.isEmpty { result.append(.init(title: "Anteriores", notices: older)) }
        return result
    }
}
