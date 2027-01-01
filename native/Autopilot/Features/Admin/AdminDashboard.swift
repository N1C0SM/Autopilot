import SwiftUI
import Charts
import PhotosUI
import Supabase

/// Datos comunes de Admin, con las mismas reglas que la web: clientes = perfiles sin
/// administradores, entrenadores ni cuentas de prueba (`adminMetrics.ts`), y plan por
/// `getConsumerPlan` (`supabase/functions/_shared/entitlements.ts`).
@MainActor
final class AdminData: ObservableObject {
    struct Profile: Decodable, Identifiable {
        let user_id: String; let name: String?; let email: String?; let created_at: String
        let plan_status: String?; let payment_status: String?; let subscription_tier: String?
        let subscription_status: String?; let subscription_end: String?; let stripe_payment_id: String?
        let travel_mode_until: String?; let avatar_url: String?
        var id: String { user_id }
        var display: String { (name?.trimmingCharacters(in: .whitespaces)).flatMap { $0.isEmpty ? nil : $0 } ?? email ?? "?" }
        var createdDate: Date? { DateFormatter.ymd.date(from: String(created_at.prefix(10))) }
        var showsPaymentIndicator: Bool {
            AdminPaymentIndicator.isVisible(tier: subscription_tier, status: payment_status)
        }
        var traveling: Bool {
            guard let t = travel_mode_until, let d = DateFormatter.ymd.date(from: String(t.prefix(10))) else { return false }
            return d >= Calendar.current.startOfDay(for: Date())
        }
        /// free / plus / coach.
        var plan: String {
            let plus = ["training", "plus"], coach = ["full", "transform", "personal", "coach"]
            let tier = subscription_tier ?? ""
            guard payment_status == "paid", (plus + coach).contains(tier) else { return "free" }
            if stripe_payment_id == nil {
                guard ["active", "trialing"].contains(subscription_status ?? "") else { return "free" }
                if let end = subscription_end, let d = ISODate.parse(end) ?? DateFormatter.ymd.date(from: String(end.prefix(10))), d <= Date() { return "free" }
            }
            return coach.contains(tier) ? "coach" : "plus"
        }
    }

    static let testEmails: Set<String> = ["nikosanmarcos4@gmail.com", "nicolassanmarcos4@gmail.com", "nicolasmr2026@gmail.com"]
    static let price = (plus: 14.99, coach: 49.0)
    static let estimateNote = "Según las tarifas de los planes activos, no cobros de Stripe. Solo clientes; sin admins, entrenadores ni cuentas de prueba."

    @Published var profiles: [Profile] = []
    @Published var clients: [Profile] = []
    @Published var loaded = false
    @Published var failed = false

    func load() async {
        struct R: Decodable { let user_id: String; let role: String }
        struct T: Decodable { let user_id: String }
        do {
            profiles = try await Backend.client.from("profiles")
                .select("user_id, name, email, created_at, plan_status, payment_status, subscription_tier, subscription_status, subscription_end, stripe_payment_id, travel_mode_until, avatar_url")
                .execute().value
            let roles: [R] = (try? await Backend.client.from("user_roles").select("user_id, role").in("role", values: ["admin", "trainer"]).execute().value) ?? []
            let tests: [T] = (try? await Backend.client.from("metrics_excluded_users").select("user_id").execute().value) ?? []
            let staff = Set(roles.map(\.user_id)).union(tests.map(\.user_id))
            clients = profiles.filter { !staff.contains($0.user_id) && !Self.testEmails.contains(($0.email ?? "").lowercased()) }
            failed = false
        } catch { failed = true }
        loaded = true
        if !failed { await saveMoneyWidget() }
    }

    /// Quien paga de verdad: los días de prueba aún no dejan dinero.
    var payers: (plus: Int, coach: Int) {
        let paying = clients.filter { $0.subscription_status != "trialing" }.map(\.plan)
        return (paying.filter { $0 == "plus" }.count, paying.filter { $0 == "coach" }.count)
    }

    private func saveMoneyWidget() async {
        #if os(iOS)
        await MoneyPlan.load().widget(plus: payers.plus, coach: payers.coach).save()
        #endif
    }

    var counts: (free: Int, plus: Int, coach: Int) {
        var c = (free: 0, plus: 0, coach: 0)
        for p in clients { switch p.plan { case "plus": c.plus += 1; case "coach": c.coach += 1; default: c.free += 1 } }
        return c
    }
    var activePlans: Int { counts.plus + counts.coach }
    var estimatedMonthly: Double { Double(counts.plus) * Self.price.plus + Double(counts.coach) * Self.price.coach }
}

enum Euro {
    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "es_ES"))) + " €"
    }
}

// MARK: - Piezas compartidas del Admin

/// Cifra protagonista sobre negro (HeroFigure): etiqueta dorada, cifra enorme y contexto.
struct HeroFigure: View {
    let label: String; let value: String; var hint: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).eyebrow()
            Text(value)
                .font(.figure(size: 76))
                .foregroundStyle(Palette.foreground)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let hint {
                Text(hint)
                    .font(.apFootnote)
                    .foregroundStyle(Palette.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue([value, hint].compactMap { $0 }.joined(separator: ", "))
    }
}

/// Fila de cifras al estilo Salud, sin cajas y separadas por líneas finas (StatRow).
struct StatRow: View {
    let items: [(label: String, value: String, hint: String?)]

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.label)
                        .font(.apFootnote)
                        .foregroundStyle(Palette.muted)
                        .lineLimit(1)
                    Text(item.value)
                        .font(.apFigureSmall)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    if let h = item.hint {
                        Text(h)
                            .font(.apFootnote)
                            .foregroundStyle(Palette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .padding(.vertical, 12)
                .padding(.leading, i > 0 ? 14 : 0)
                .padding(.trailing, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    if i > 0 { Rectangle().fill(Palette.separator).frame(width: 0.5) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(item.label)
                .accessibilityValue([item.value, item.hint].compactMap { $0 }.joined(separator: ", "))
            }
        }
        .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
        .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
    }
}

/// Grupo de lista con cabecera (ListGroup): tarjeta del sistema con título pequeño en gris.
struct ListGroupView<Content: View>: View {
    let header: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(header.uppercased())
                .font(.apFootnote.weight(.semibold))
                .tracking(0.6)
                .foregroundStyle(Palette.muted)
                .padding(.horizontal, 16)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) { content }
                .surface()
        }
    }
}

/// Aviso compacto cuando falla una actualización pero ya había datos en pantalla.
struct AdminKitRefreshWarning: View {
    var message = "No se han podido actualizar los datos."
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark")
                .font(.inter(size: 15, weight: .semibold))
                .foregroundStyle(Palette.gold)
                .accessibilityHidden(true)
            Text(message)
                .font(.apFootnote)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                Haptics.tap()
                retry()
            } label: {
                Text("Reintentar")
                    .font(.apFootnote.weight(.semibold))
                    .foregroundStyle(Palette.gold)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Vuelve a pedir los datos del panel")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .surface(16)
    }
}

/// Un solo pulso de opacidad por esqueleto (barato) y respeto por «Reducir movimiento».
struct AdminKitSkeletonPulse<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        content
            .opacity(dimmed ? 0.55 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(autoreverses: true), value: dimmed)
            .onAppear { if !reduceMotion { dimmed = true } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Cargando")
    }
}

/// Bloque gris del esqueleto de carga.
struct AdminKitSkeletonBlock: View {
    var height: CGFloat
    var radius: CGFloat = 12
    var width: CGFloat? = nil

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Palette.secondary)
            .frame(width: width, height: height)
    }
}

// MARK: - Dashboard

/// Admin → Hoy (`AdminHome.tsx` en la web): lo que te espera, cómo va y quién ha llegado. Lo que está a cero no sale.
struct AdminDashboardView: View {
    @EnvironmentObject private var session: SessionModel
    @StateObject private var data = AdminData()
    @ObservedObject private var center = AdminNoticeCenter.shared
    @State private var toReview = 0
    var onNavigate: (AppSection) -> Void = { _ in }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if !data.loaded {
                    skeleton
                } else if data.failed && data.clients.isEmpty {
                    AdminErrorCard(title: "No hemos podido cargar el panel",
                                   message: "Revisa la conexión y vuelve a intentarlo.") {
                        Task { await load() }
                    }
                } else {
                    if data.failed { AdminKitRefreshWarning { Task { await load() } } }
                    waiting
                    figures
                    recent
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .screenBackground()
        .refreshable { await load() }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .refreshSection)) { _ in Task { await load() } }
    }

    private func load() async {
        // En su propia tarea: repintar la pantalla no corta la petición.
        let userId = session.userId
        await Task {
            async let panel: Void = data.load()
            async let notices: Void = center.load(userId)
            async let routines = Self.countToReview()
            _ = await (panel, notices)
            toReview = await routines
        }.value
    }

    /// Rutinas enviadas que esperan respuesta. Sin esa columna todavía, ninguna.
    private static func countToReview() async -> Int {
        struct Row: Decodable { let id: UUID }
        let rows: [Row]? = try? await Backend.client.from("routine_templates").select("id").eq("in_review", value: true).execute().value
        return rows?.count ?? 0
    }

    // MARK: Te espera

    private var waiting: some View {
        let todo: [(title: String, count: Int, section: AppSection)] = [
            (title: "Rutinas por revisar", count: toReview, section: .adminRoutines),
            (title: "Sin pagar", count: data.clients.filter { $0.showsPaymentIndicator && $0.payment_status == "unpaid" }.count, section: .adminUsers),
            (title: "Esperan su plan", count: data.clients.filter { $0.plan_status == "plan_pending" }.count, section: .adminUsers),
        ].filter { $0.count > 0 }
        // Las rutinas por revisar ya están arriba: aquí, el resto de lo que no has leído.
        let unread = Array((center.notices ?? []).filter { !$0.read && $0.target != .adminRoutines }.prefix(3))
        return AdminList(header: "Te espera") {
            ForEach(Array(todo.enumerated()), id: \.element.title) { index, row in
                AdminRow(title: row.title, separator: index > 0, action: { onNavigate(row.section) }) {
                    Text("\(row.count)").font(.apBody.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.foreground)
                }
            }
            ForEach(Array(unread.enumerated()), id: \.element.id) { index, notice in
                AdminNoticeRow(notice: notice, separator: index > 0 || !todo.isEmpty, onNavigate: onNavigate)
            }
            if todo.isEmpty && unread.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Todo al día").font(.apBody)
                    Text("No tienes nada pendiente.").font(.apFootnote).foregroundStyle(Palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12)
                .accessibilityElement(children: .combine)
            }
            AdminRow(title: "Todos los avisos") { onNavigate(.adminAlerts) }
        }
    }

    // MARK: Cómo va

    private var figures: some View {
        let week = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? .distantPast
        let items = [
            ("Usuarios", "\(data.clients.count)"),
            ("Nuevos, 7 días", "\(data.clients.filter { ($0.createdDate ?? .distantPast) >= week }.count)"),
            ("Al mes, \(data.activePlans) de pago", data.estimatedMonthly.formatted(.number.precision(.fractionLength(0)).locale(Locale(identifier: "es_ES"))) + " €"),
        ]
        return Button { Haptics.tap(); onNavigate(.adminAcquisition) } label: {
            HStack(alignment: .top, spacing: 12) {
                ForEach(items, id: \.0) { label, value in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(value).font(.apTitle1.monospacedDigit()).foregroundStyle(Palette.foreground).lineLimit(1).minimumScaleFactor(0.6)
                        Text(label).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2).multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(16).surface().contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Abre Crecimiento")
    }

    // MARK: Últimos en llegar

    private var recent: some View {
        let users = Array(data.clients.sorted { $0.created_at > $1.created_at }.prefix(5))
        return AdminList(header: "Últimos en llegar") {
            if users.isEmpty {
                EmptyStateView(symbol: "person.2", title: data.profiles.isEmpty ? "Todavía no hay usuarios" : "Nadie nuevo de momento", message: data.profiles.isEmpty ? "Cuando alguien se registre aparecerá aquí." : "Las cuentas de prueba y las del equipo no cuentan.")
            }
            ForEach(Array(users.enumerated()), id: \.element.id) { index, user in
                Button { Haptics.tap(); onNavigate(.adminUsers) } label: {
                    HStack(spacing: 12) {
                        AvatarView(name: user.display, url: user.avatar_url, size: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(user.display).font(.apBody).foregroundStyle(Palette.foreground).lineLimit(1)
                            Text(subtitle(user)).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        DisclosureChevron().foregroundStyle(Palette.muted.opacity(0.6))
                    }
                    .padding(.horizontal, 16).frame(minHeight: 60)
                    .overlay(alignment: .top) {
                        if index > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 64) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if !users.isEmpty { AdminRow(title: "Ver todos") { onNavigate(.adminUsers) } }
        }
    }

    private func subtitle(_ user: AdminData.Profile) -> String {
        let plan = switch user.plan { case "plus": "Plus"; case "coach": "Coach"; default: "Gratis" }
        guard let date = user.createdDate else { return plan }
        return "\(date.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "es_ES")))) · \(plan)"
    }

    // MARK: Carga

    private var skeleton: some View {
        AdminKitSkeletonPulse {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    AdminKitSkeletonBlock(height: 12, radius: 6, width: 156)
                    AdminKitSkeletonBlock(height: 50, radius: 10, width: 236)
                    HStack(spacing: 12) {
                        ForEach(0..<3, id: \.self) { _ in
                            AdminKitSkeletonBlock(height: 54, radius: 10).frame(maxWidth: .infinity)
                        }
                    }
                    AdminKitSkeletonBlock(height: 12, radius: 6, width: 268)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .surface(Radius.hero)
                AdminKitSkeletonBlock(height: 12, radius: 6, width: 132).padding(.horizontal, 16)
                AdminKitSkeletonBlock(height: 218, radius: Radius.card)
                AdminKitSkeletonBlock(height: 12, radius: 6, width: 160).padding(.horizontal, 16)
                AdminKitSkeletonBlock(height: 300, radius: Radius.card)
            }
        }
    }
}

struct PlanBadge: View {
    let planStatus: String?; let traveling: Bool
    var body: some View {
        let (label, color): (String, Color) = traveling ? ("En viaje", Palette.gold)
            : planStatus == "plan_ready" ? ("Plan listo", Palette.success)
            : planStatus == "plan_pending" ? ("Pendiente", Palette.gold) : ("Sin terminar", Palette.muted)
        AdminStatusPill(text: label, tint: color)
    }
}

enum AdminPaymentIndicator {
    static func isVisible(tier: String?, status: String?) -> Bool {
        ["training", "plus", "full", "transform", "personal", "coach"].contains(tier ?? "")
            && ["paid", "unpaid"].contains(status ?? "")
    }
}

struct PaymentDot: View {
    let paid: Bool
    var body: some View {
        Circle()
            .fill(paid ? Palette.success : Palette.destructive)
            .frame(width: 8, height: 8)
            .accessibilityLabel(paid ? "pagado" : "sin pagar")
    }
}

// MARK: - Métricas (web)

/// Métricas de Admin, calcadas de `AdminMetrics.tsx`: cuatro cifras clave, nota, emails fallidos,
/// Clientes por plan, Embudo, Actividad y Últimos 30 días.
struct AdminMetricsWebView: View {
    @StateObject private var data = AdminData()
    @State private var active7 = 0
    @State private var active30 = 0
    @State private var workoutsToday = 0
    @State private var workouts7 = 0
    @State private var sets7 = 0
    @State private var prs7 = 0
    @State private var emailsFailed = 0
    @State private var daily: [(d: String, entrenos: Int, registros: Int)] = []
    @State private var confirmReset = false

    private var total: Int { data.clients.count }
    private var newUsers7: Int {
        let limit = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: Date())) ?? .distantPast
        return data.clients.filter { ($0.createdDate ?? .distantPast) >= limit }.count
    }
    private var onboarded: Int { data.clients.filter { $0.plan_status == "plan_ready" }.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                if !data.loaded {
                    skeleton
                } else if data.failed && data.clients.isEmpty {
                    AdminErrorCard(title: "No hemos podido cargar las métricas",
                                   message: "Revisa la conexión y vuelve a intentarlo.") {
                        Task { await load() }
                    }
                } else {
                    if data.failed {
                        AdminKitRefreshWarning { Task { await load() } }
                    }
                    figures
                    if total == 0 {
                        Card(padding: 8, radius: Radius.hero) {
                            EmptyStateView(symbol: "person.2", title: "Todavía no hay clientes",
                                           message: "En cuanto se registre alguien verás aquí el plan, el pago y la actividad.")
                        }
                    } else {
                        Text(AdminData.estimateNote)
                            .font(.apFootnote)
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }
                    if emailsFailed > 0 { emailsCard }
                    breakdown
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenBackground()
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .refreshSection)) { _ in Task { await load() } }
        .confirmationDialog("¿Resetear todas las métricas?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Resetear", role: .destructive) {
                Task {
                    _ = try? await Backend.client.functions.invoke("admin-reset-metrics")
                    await load()
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Se borran scans, leads, logs de emails, entrenos, pesos, PRs, fotos, chat, notificaciones y recordatorios. Las cuentas no se borran. No se puede deshacer.")
        }
    }

    private var header: some View {
        // Misma cabecera que el resto del Admin: contexto a la izquierda y acciones a la derecha.
        AdminPaneHeader("Planes y actividad de los clientes.") {
            HStack(spacing: 4) {
                Spacer(minLength: 0)
                AdminIconButton(symbol: "arrow.clockwise", label: "Actualizar métricas", tint: Palette.gold) {
                    Haptics.tap()
                    Task { await load() }
                }
                AdminIconButton(symbol: "trash", label: "Resetear métricas", tint: Palette.destructive) {
                    Haptics.warning()
                    confirmReset = true
                }
                .accessibilityHint("Borra los datos de prueba de la app; no borra las cuentas")
            }
        }
    }

    private var figures: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
            FigureTile(label: "Estimación mensual", value: Euro.format(data.estimatedMonthly),
                       hint: "\(Euro.format(data.activePlans > 0 ? (data.estimatedMonthly / Double(data.activePlans)).rounded() : 0)) por plan", accent: true)
            FigureTile(label: "Plus y Coach", value: "\(data.activePlans)", hint: "\(pct(data.activePlans, total))% del total")
            FigureTile(label: "Clientes", value: "\(total)", hint: "+\(newUsers7) esta semana")
            FigureTile(label: "Activos 7 días", value: "\(pct(active7, total))%", hint: "\(active7) entrenando")
        }
    }

    private var emailsCard: some View {
        Card {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "exclamationmark.circle")
                    .font(.inter(size: 22))
                    .foregroundStyle(Palette.destructive)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(emailsFailed) emails fallidos").font(.apHeadline)
                    Text("En los últimos 30 días.").font(.apSubhead).foregroundStyle(Palette.muted)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var breakdown: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 12, alignment: .top)], spacing: 12) {
            Card {
                SectionTitle(title: "Clientes por plan")
                BarRowView(label: "Free · 0 €", value: data.counts.free, percent: pct(data.counts.free, total))
                BarRowView(label: "Plus · \(Euro.format(AdminData.price.plus))", value: data.counts.plus, percent: pct(data.counts.plus, total))
                BarRowView(label: "Coach · \(Euro.format(AdminData.price.coach))", value: data.counts.coach, percent: pct(data.counts.coach, total))
            }
            Card {
                SectionTitle(title: "Actividad")
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 18) {
                    mini("Entrenos hoy", workoutsToday); mini("Entrenos 7 días", workouts7)
                    mini("Series 7 días", sets7); mini("Récords 7 días", prs7)
                }
            }
            Card {
                HStack(alignment: .firstTextBaseline) {
                    SectionTitle(title: "Últimos 30 días")
                    Spacer(minLength: 8)
                    Label("Entrenos", systemImage: "circle.fill").font(.apFootnote).foregroundStyle(Palette.gold)
                    Label("Registros", systemImage: "circle.fill").font(.apFootnote).foregroundStyle(Palette.muted)
                }
                .labelStyle(DotLabel())
                if daily.contains(where: { $0.entrenos > 0 || $0.registros > 0 }) {
                    Chart {
                        ForEach(daily, id: \.d) { day in
                            AreaMark(x: .value("Día", day.d), y: .value("Entrenos", day.entrenos)).foregroundStyle(Palette.goldTint)
                            LineMark(x: .value("Día", day.d), y: .value("Entrenos", day.entrenos), series: .value("s", "e")).foregroundStyle(Palette.gold)
                            LineMark(x: .value("Día", day.d), y: .value("Registros", day.registros), series: .value("s", "r")).foregroundStyle(Palette.muted)
                        }
                    }
                    .chartYAxis(.hidden)
                    .chartXAxis { AxisMarks(values: .stride(by: 7)) { _ in AxisValueLabel().font(.inter(.caption2)) } }
                    .frame(height: 160)
                } else {
                    EmptyStateView(symbol: "chart.bar", title: "Sin actividad", message: "No hay entrenos ni registros en los últimos 30 días.")
                }
            }
        }
    }

    private var skeleton: some View {
        AdminKitSkeletonPulse {
            VStack(alignment: .leading, spacing: 20) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 12)], spacing: 12) {
                    ForEach(0..<4, id: \.self) { _ in
                        AdminKitSkeletonBlock(height: 92, radius: Radius.card)
                    }
                }
                AdminKitSkeletonBlock(height: 12, radius: 6, width: 300)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 12)], spacing: 12) {
                    ForEach(0..<2, id: \.self) { _ in
                        AdminKitSkeletonBlock(height: 180, radius: Radius.card)
                    }
                }
            }
        }
    }

    private func pct(_ a: Int, _ b: Int) -> Int { b > 0 ? Int((Double(a) / Double(b) * 100).rounded()) : 0 }

    private func mini(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.apFootnote)
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text("\(value)").font(.apFigureSmall)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue("\(value)")
    }

    private func load() async {
        await data.load()
        let clientIds = Set(data.clients.map(\.user_id))
        struct C: Decodable { let user_id: String; let completed_at: String }
        struct L: Decodable { let user_id: String; let sets_completed: [SetLog]? }
        struct P: Decodable { let user_id: String }
        struct E: Decodable { let status: String?; let message_id: String?; let created_at: String }
        let today = LocalDate.string(), d7 = LocalDate.daysAgo(6), d30 = LocalDate.daysAgo(29)
        let comps: [C] = ((try? await Backend.client.from("day_completions").select("user_id, completed_at").gte("completed_at", value: d30).execute().value) ?? [])
            .filter { clientIds.contains($0.user_id) }
        let logs: [L] = ((try? await Backend.client.from("workout_logs").select("user_id, sets_completed").gte("logged_at", value: d7).execute().value) ?? [])
            .filter { clientIds.contains($0.user_id) }
        let prs: [P] = ((try? await Backend.client.from("personal_records").select("user_id").gte("achieved_at", value: d7).execute().value) ?? [])
            .filter { clientIds.contains($0.user_id) }
        let emails: [E] = (try? await Backend.client.from("email_send_log").select("status, message_id, created_at")
            .gte("created_at", value: ISO8601DateFormatter().string(from: Calendar.current.date(byAdding: .day, value: -30, to: Date())!)).execute().value) ?? []
        active7 = Set(comps.filter { $0.completed_at >= d7 }.map(\.user_id)).count
        active30 = Set(comps.map(\.user_id)).count
        workoutsToday = comps.filter { $0.completed_at == today }.count
        workouts7 = comps.filter { $0.completed_at >= d7 }.count
        sets7 = logs.reduce(0) { $0 + ($1.sets_completed ?? []).filter { $0.done && $0.isWarmup != true }.count }
        prs7 = prs.count
        var latest: [String: E] = [:]
        for e in emails { guard let id = e.message_id else { continue }; if (latest[id]?.created_at ?? "") < e.created_at { latest[id] = e } }
        emailsFailed = latest.values.filter { $0.status == "dlq" || $0.status == "failed" }.count
        daily = (0..<30).reversed().map { i in
            let k = LocalDate.daysAgo(i)
            return (String(k.suffix(2)), comps.filter { $0.completed_at == k }.count, data.clients.filter { String($0.created_at.prefix(10)) == k }.count)
        }
    }
}

struct DotLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.inter(size: 7))
            configuration.title.foregroundStyle(Palette.muted)
        }
    }
}

// MARK: - Dinero

/// Lo que te queda cada mes. Misma cuenta y mismos datos que `adminMoney.ts` en la web: cambia los dos a la vez.
struct MoneyPlan: Codable, Equatable {
    struct Cost: Codable, Equatable, Identifiable {
        var id = UUID().uuidString.lowercased()
        var name = ""
        var amount = 0.0
        var every = "month"
        var monthly: Double { every == "year" ? amount / 12 : amount }
    }
    var plus = 14.99, coach = 49.0, vat = 21.0, fee = 15.0
    struct Goal: Codable, Equatable, Identifiable {
        var id = UUID().uuidString.lowercased()
        var name = ""
        var users = 0
    }
    var costs = [Cost(id: "lovable", name: "Lovable", amount: 20), Cost(id: "apple", name: "Apple Developer", amount: 100, every: "year")]
    var goals = [Goal(id: "cubrir", name: "Cubrir los gastos", users: 3), Goal(id: "validar", name: "Validar que la gente paga", users: 10),
                 Goal(id: "crecer", name: "Empezar a ganar dinero", users: 50), Goal(id: "cien", name: "Los primeros 100", users: 100)]
    static let steps = [1, 2, 3, 5, 10, 25, 50, 100]

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let base = MoneyPlan()
        plus = try c.decodeIfPresent(Double.self, forKey: .plus) ?? base.plus
        coach = try c.decodeIfPresent(Double.self, forKey: .coach) ?? base.coach
        vat = try c.decodeIfPresent(Double.self, forKey: .vat) ?? base.vat
        fee = try c.decodeIfPresent(Double.self, forKey: .fee) ?? base.fee
        costs = try c.decodeIfPresent([Cost].self, forKey: .costs) ?? base.costs
        goals = try c.decodeIfPresent([Goal].self, forKey: .goals) ?? base.goals
    }

    /// Lo que deja cada usuario de Plus al mes, ya sin IVA ni comisión.
    var perUser: Double { plus / (1 + vat / 100) * (1 - fee / 100) }
    /// Con cuántos usuarios de Plus se cubren los gastos; `nil` si no se puede.
    var breakEven: Int? {
        let spent = costs.reduce(0) { $0 + $1.monthly }
        return spent <= 0 ? 0 : perUser > 0 ? Int(min((spent / perUser - 1e-9).rounded(.up), 10_000_000)) : nil
    }

    /// Precio × usuarios − IVA − comisión de Apple (sobre el precio sin IVA) − tus gastos al mes.
    func monthly(plus users: Int, coach coaches: Int) -> (gross: Double, vat: Double, apple: Double, costs: Double, net: Double) {
        let gross = plus * Double(users) + coach * Double(coaches)
        let base = gross / (1 + vat / 100), apple = base * fee / 100, spent = costs.reduce(0) { $0 + $1.monthly }
        return (gross, gross - base, apple, spent, base - apple - spent)
    }

    #if os(iOS)
    func widget(plus users: Int, coach coaches: Int) -> MoneySnapshot {
        let m = monthly(plus: users, coach: coaches)
        var out = MoneySnapshot()
        out.gross = m.gross; out.vat = m.vat; out.apple = m.apple; out.costs = m.costs; out.net = m.net; out.payers = users + coaches
        return out
    }
    #endif

    private static let local = "admin-money"
    static func load() async -> MoneyPlan {
        struct Row: Decodable { let config: MoneyPlan }
        let rows: [Row]? = try? await Backend.client.from("admin_money").select("config").limit(1).execute().value
        if let plan = rows?.first?.config { return plan }
        return UserDefaults.standard.data(forKey: local).flatMap { try? JSONDecoder().decode(MoneyPlan.self, from: $0) } ?? MoneyPlan()
    }
    /// `false`: solo ha quedado en este iPhone.
    func save() async -> Bool {
        struct Row: Encodable { let id = true; let config: MoneyPlan }
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.local)
        return (try? await Backend.client.from("admin_money").upsert(Row(config: self)).execute()) != nil
    }
}

/// Admin → Dinero (`AdminMoney.tsx` en la web): lo que te queda al mes, con todo editable. Se guarda solo.
struct AdminMoneyView: View {
    @StateObject private var data = AdminData()
    @State private var plan: MoneyPlan?
    @State private var saved: MoneyPlan?
    /// Usuarios que se prueban en la cuenta; `nil`, los de verdad.
    @State private var people: Int?
    @State private var onlyHere = false
    @State private var editingGoals = false
    @FocusState private var typing: Bool

    private var real: (plus: Int, coach: Int) { data.payers }

    var body: some View {
        ScrollView {
            if let plan, data.loaded {
                VStack(alignment: .leading, spacing: 24) {
                    result(plan)
                    goals(plan)
                    steps(plan)
                    account(plan)
                    costs(plan)
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 28)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .toolbar {
            #if os(iOS)
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Listo") { typing = false } }
            #endif
        }
        .task {
            async let people: Void = data.load()
            if plan == nil { let read = await MoneyPlan.load(); saved = read; plan = read }
            await people
        }
        // Se guarda solo, un momento después de dejar de escribir.
        .task(id: plan) {
            guard let plan, plan != saved else { return }
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await store(plan)
        }
        .onDisappear { if let plan, plan != saved { Task { await store(plan) } } }
    }

    private func store(_ plan: MoneyPlan) async {
        saved = plan
        #if os(iOS)
        if data.loaded, !data.failed { plan.widget(plus: real.plus, coach: real.coach).save() }
        #endif
        onlyHere = !(await plan.save())
    }

    private func result(_ plan: MoneyPlan) -> some View {
        let m = plan.monthly(plus: people ?? real.plus, coach: real.coach)
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Te quedan al mes").font(.apSubhead).foregroundStyle(Palette.muted)
                Text(euro(m.net)).font(.apLargeTitle.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 8) {
                ForEach([("Pagan los usuarios", m.gross), ("IVA", -m.vat), ("Comisión de Apple", -m.apple), ("Tus gastos", -m.costs)], id: \.0) { label, value in
                    HStack {
                        Text(label).foregroundStyle(Palette.muted)
                        Spacer(minLength: 8)
                        Text(euro(value)).monospacedDigit()
                    }
                    .font(.apSubhead).accessibilityElement(children: .combine)
                }
            }
            Rectangle().fill(Palette.separator).frame(height: 0.5)
            VStack(spacing: 8) {
                line("Te deja cada usuario", euro(plan.perUser))
                if let enough = plan.breakEven { line("Cubres los gastos con", Self.users(enough)) }
            }
            if onlyHere { Text("Guardado solo en este iPhone").font(.apFootnote).foregroundStyle(Palette.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16).surface()
    }

    private static func users(_ count: Int) -> String { count == 1 ? "1 usuario" : "\(count) usuarios" }
    private func line(_ label: String, _ value: String) -> some View {
        HStack { Text(label).foregroundStyle(Palette.muted); Spacer(minLength: 8); Text(value).monospacedDigit() }
            .font(.apSubhead).accessibilityElement(children: .combine)
    }

    private func goals(_ plan: MoneyPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Tus metas").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted).accessibilityAddTraits(.isHeader)
                Spacer()
                Button(editingGoals ? "Listo" : "Editar") { Haptics.selection(); typing = false; withAnimation(.smooth(duration: 0.3)) { editingGoals.toggle() } }
                    .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground).buttonStyle(.plain).frame(minHeight: 44)
            }
            .padding(.horizontal, 16)
            VStack(spacing: 0) {
                if plan.goals.isEmpty { Text("Sin metas").font(.apBody).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).padding(.horizontal, 16) }
                ForEach(editingGoals ? plan.goals : plan.goals.sorted { $0.users < $1.users }) { goal in
                    Group { if editingGoals { goalField(goal) } else { goalRow(goal, plan) } }
                        .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 16) }
                }
            }
            .surface()
            if editingGoals { Button("Añadir meta") { Haptics.tap(); self.plan?.goals.append(MoneyPlan.Goal()) }.buttonStyle(.pill) }
        }
    }

    private func goalRow(_ goal: MoneyPlan.Goal, _ plan: MoneyPlan) -> some View {
        let done = real.plus >= goal.users
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name.isEmpty ? "Meta" : goal.name).font(.apHeadline).lineLimit(1)
                    Text("\(euro(plan.monthly(plus: goal.users, coach: real.coach).net)) al mes").font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                }
                Spacer(minLength: 8)
                if done { DoneCheck().accessibilityLabel("Conseguida") }
                else { Text("\(real.plus) de \(goal.users)").font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted) }
            }
            GeometryReader { box in
                Capsule().fill(Palette.secondary)
                    .overlay(alignment: .leading) { Capsule().fill(Palette.brandGold).frame(width: box.size.width * (done ? 1 : Double(real.plus) / Double(max(goal.users, 1)))) }
            }
            .frame(height: 6).accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 14).accessibilityElement(children: .combine)
    }

    private func goalField(_ goal: MoneyPlan.Goal) -> some View {
        HStack(spacing: 8) {
            TextField("Nombre de la meta", text: Binding(get: { goal.name }, set: { name in edit(goal: goal.id) { $0.name = name } }))
                .textFieldStyle(.plain).font(.apBody).focused($typing).frame(minHeight: 44)
            MoneyField(label: "Usuarios de \(goal.name)", value: Binding(get: { Double(goal.users) }, set: { users in edit(goal: goal.id) { $0.users = Int(min(users, 10_000_000)) } })).focused($typing)
            Button { Haptics.tap(); plan?.goals.removeAll { $0.id == goal.id } } label: {
                Image(systemName: "xmark").font(.inter(size: 13, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 36, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("Quitar \(goal.name.isEmpty ? "meta" : goal.name)")
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 6)
    }

    private func steps(_ plan: MoneyPlan) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cuánto te quedaría").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], spacing: 16) {
                ForEach(MoneyPlan.steps, id: \.self) { count in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.users(count)).font(.apFootnote).foregroundStyle(Palette.muted)
                        Text(euro(plan.monthly(plus: count, coach: real.coach).net)).font(.apHeadline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(16).surface()
        }
    }

    private func account(_ plan: MoneyPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            AdminList(header: "La cuenta") {
                field("Usuarios de pago", detail: people.map { $0 != real.plus } == true ? "Ahora tienes \(real.plus)" : nil, separator: false,
                      value: Binding(get: { Double(people ?? real.plus) }, set: { people = Int(min($0, 10_000_000)) }))
                field("Precio de Plus", unit: "€", value: bind(\.plus))
                if real.coach > 0 { field("Precio de Coach", detail: "\(real.coach) de pago", unit: "€", value: bind(\.coach)) }
                field("IVA", unit: "%", value: bind(\.vat))
                field("Comisión de Apple", unit: "%", value: Binding(get: { plan.fee }, set: { self.plan?.fee = min($0, 100) }))
            }
            Text("Cambia los usuarios para ver cuánto ganarías con más. Los días de prueba no cuentan. El precio de aquí es solo para calcular.")
                .font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16)
        }
    }

    private func costs(_ plan: MoneyPlan) -> some View {
        VStack(spacing: 12) {
            AdminList(header: "Tus gastos") {
                if plan.costs.isEmpty { Text("Sin gastos").font(.apBody).foregroundStyle(Palette.muted).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).padding(.horizontal, 16) }
                ForEach(plan.costs) { cost in
                    VStack(spacing: 4) {
                        HStack(spacing: 8) {
                            TextField("Nombre del gasto", text: Binding(get: { cost.name }, set: { name in edit(cost.id) { $0.name = name } }))
                                .textFieldStyle(.plain).font(.apBody).focused($typing).frame(minHeight: 44)
                            Button { Haptics.tap(); self.plan?.costs.removeAll { $0.id == cost.id } } label: {
                                Image(systemName: "xmark").font(.inter(size: 13, weight: .semibold)).foregroundStyle(Palette.muted).frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel("Quitar \(cost.name.isEmpty ? "gasto" : cost.name)")
                        }
                        HStack(spacing: 8) {
                            Button { Haptics.selection(); edit(cost.id) { $0.every = $0.every == "year" ? "month" : "year" } } label: {
                                Text(cost.every == "year" ? "Al año" : "Al mes").font(.apSubhead).padding(.horizontal, 12).frame(minHeight: 40)
                                    .background(Palette.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain).accessibilityHint("Cambia entre al mes y al año")
                            Spacer(minLength: 0)
                            MoneyField(label: "Importe de \(cost.name)", unit: "€", value: Binding(get: { cost.amount }, set: { amount in edit(cost.id) { $0.amount = amount } })).focused($typing)
                        }
                    }
                    .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 8)
                    .overlay(alignment: .top) {
                        if cost.id != plan.costs.first?.id { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 16) }
                    }
                }
            }
            Button("Añadir gasto") { Haptics.tap(); self.plan?.costs.append(MoneyPlan.Cost()) }.buttonStyle(.pill)
        }
    }

    private func field(_ title: String, detail: String? = nil, unit: String = "", separator: Bool = true, value: Binding<Double>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.apBody)
                if let detail { Text(detail).font(.apFootnote).foregroundStyle(Palette.muted) }
            }
            Spacer(minLength: 8)
            MoneyField(label: title, unit: unit, value: value).focused($typing)
        }
        .padding(.leading, 16).padding(.trailing, 12).frame(minHeight: 56)
        .overlay(alignment: .top) {
            if separator { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 16) }
        }
    }

    private func bind(_ path: WritableKeyPath<MoneyPlan, Double>) -> Binding<Double> {
        Binding(get: { plan?[keyPath: path] ?? 0 }, set: { plan?[keyPath: path] = $0 })
    }
    private func edit(_ id: String, _ change: (inout MoneyPlan.Cost) -> Void) {
        guard let i = plan?.costs.firstIndex(where: { $0.id == id }) else { return }
        change(&plan!.costs[i])
    }
    private func edit(goal id: String, _ change: (inout MoneyPlan.Goal) -> Void) {
        guard let i = plan?.goals.firstIndex(where: { $0.id == id }) else { return }
        change(&plan!.goals[i])
    }
    private func euro(_ value: Double) -> String {
        (abs(value) < 0.005 ? 0 : value).formatted(.number.precision(.fractionLength(2)).locale(Locale(identifier: "es_ES"))) + " €"
    }
}

/// Cifra que se escribe en la propia fila; admite coma.
private struct MoneyField: View {
    let label: String
    var unit = ""
    @Binding var value: Double
    @State private var text = ""

    private static func number(_ text: String) -> Double { max(0, Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0) }
    private static func write(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(Locale(identifier: "es_ES")))
    }

    var body: some View {
        HStack(spacing: 6) {
            TextField("0", text: $text)
                .textFieldStyle(.plain).multilineTextAlignment(.trailing).font(.apBody.monospacedDigit())
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
                .padding(.horizontal, 12).frame(width: 88, height: 40)
                .background(Palette.secondary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel(label)
            Text(unit).font(.apBody).foregroundStyle(Palette.muted).frame(width: 16, alignment: .leading).accessibilityHidden(true)
        }
        .onAppear { text = Self.write(value) }
        .onChange(of: text) { _, next in if Self.number(next) != value { value = Self.number(next) } }
        .onChange(of: value) { _, next in if Self.number(text) != next { text = Self.write(next) } }
    }
}

// MARK: - Iconos y fotos

/// Admin → Iconos y fotos (`AdminLook.tsx` en la web). Cada toque se guarda solo.
struct AdminLookView: View {
    @State private var look: AppLook?
    @State private var picked: [PhotosPickerItem] = []
    @State private var uploading = false
    @State private var pickedIcon: PhotosPickerItem?
    @State private var uploadingIcon = false
    @State private var saving: Task<Void, Never>?
    @State private var toast: String?
    private let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]

    var body: some View {
        ScrollView {
            if let look {
                VStack(alignment: .leading, spacing: 28) {
                    group("Icono predeterminado", "Es el de quien no ha elegido otro. Cambia al abrir la app y el iPhone avisa de ello. En la App Store y recién instalada sale siempre el de Autopilot.") {
                        ForEach(look.icons_all) { option in defaultTile(option, look) }
                    }
                    group("Iconos que se pueden elegir", "Toca uno para quitarlo o ponerlo en Ajustes → Apariencia. Quien ya lo tenga, lo conserva. Los que añadas llegan a la gente con la siguiente versión de la app: Apple no deja ponerlos antes.") {
                        ForEach(AppIconChoice.allCases) { choice in
                            toggle(choice.title, on: !look.icons_off.contains(choice.rawValue), locked: look.icon == choice.rawValue) {
                                change { $0.icons_off = Self.flip($0.icons_off, choice.rawValue) }
                            } image: { AppIconImage(option: AppIconOption(choice), size: 64) }
                        }
                        ForEach(look.icons) { item in addedIcon(item) }
                        PhotosPicker(selection: $pickedIcon, matching: .images) {
                            VStack(spacing: 8) {
                                Group { if uploadingIcon { ProgressView() } else { Image(systemName: "photo.badge.plus").font(.system(size: 22, weight: .medium)) } }
                                    .frame(width: 64, height: 64).background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                Text("Añadir").font(.apFootnote)
                            }
                            .foregroundStyle(Palette.foreground).frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .buttonStyle(.pressableCard(scale: 0.95)).disabled(uploadingIcon).accessibilityLabel("Añadir un icono")
                    }
                    group("Fotos de perfil", "Las que salen al cambiar la foto, además de poder subir la suya. Las nuevas aparecen al momento, sin actualizar la app.") {
                        ForEach(AvatarChoice.allCases) { choice in
                            toggle(choice.title, on: !look.faces_off.contains(choice.rawValue)) {
                                change { $0.faces_off = Self.flip($0.faces_off, choice.rawValue) }
                            } image: { Image(choice.image).resizable().scaledToFill().frame(width: 64, height: 64).clipShape(Circle()) }
                        }
                        ForEach(Array(look.faces.enumerated()), id: \.element) { index, url in uploaded(url, index) }
                        PhotosPicker(selection: $picked, matching: .images) {
                            VStack(spacing: 8) {
                                Group { if uploading { ProgressView() } else { Image(systemName: "photo.badge.plus").font(.system(size: 22, weight: .medium)) } }
                                    .frame(width: 64, height: 64).background(Palette.secondary, in: Circle())
                                Text("Añadir").font(.apFootnote)
                            }
                            .foregroundStyle(Palette.foreground).frame(maxWidth: .infinity).contentShape(Rectangle())
                        }
                        .buttonStyle(.pressableCard(scale: 0.95)).disabled(uploading)
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 28)
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 80)
            }
        }
        .screenBackground()
        .overlay(alignment: .top) { ToastView(text: toast) }
        .task { if look == nil { look = await AppLook.load() ?? AppLook.cached } }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await upload(items) }
        }
        .onChange(of: pickedIcon) { _, item in
            guard let item else { return }
            pickedIcon = nil
            Task { await uploadIcon(item) }
        }
    }

    private func group<C: View>(_ title: String, _ note: String, @ViewBuilder _ tiles: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted).padding(.horizontal, 16).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: columns, spacing: 16) { tiles() }.padding(16).surface(Radius.card)
            Text(note).font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 16).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Uno subido por ti: se le pone nombre y se quita.
    private func addedIcon(_ item: AppLook.Extra) -> some View {
        VStack(spacing: 8) {
            AppIconImage(option: AppIconOption(item), size: 64)
                .overlay(alignment: .topTrailing) {
                    removeButton("Quitar \(item.title)") {
                        change { look in
                            look.icons.removeAll { $0.id == item.id }
                            look.icons_off.removeAll { $0 == item.id }
                            if look.icon == item.id { look.icon = "autopilot" }
                        }
                    }
                }
            IconNameField(title: item.title) { title in
                change { look in if let i = look.icons.firstIndex(where: { $0.id == item.id }) { look.icons[i].title = title } }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func removeButton(_ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.background)
                .frame(width: 24, height: 24).background(Palette.foreground, in: Circle())
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).offset(x: 14, y: -14).accessibilityLabel(label)
    }

    private func defaultTile(_ choice: AppIconOption, _ look: AppLook) -> some View {
        let on = look.icon == choice.id
        return Button {
            change { $0.icon = choice.id; $0.icons_off.removeAll { $0 == choice.id } }
        } label: {
            VStack(spacing: 6) {
                AppIconImage(option: choice, size: 64).padding(4)
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Palette.foreground : .clear, lineWidth: 2.5))
                Text(choice.title).font(.apFootnote.weight(on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Palette.foreground).frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard(scale: 0.95)).allowsHitTesting(!on)
        .accessibilityLabel("Predeterminado: \(choice.title)").accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Con marca, la gente lo puede elegir; apagado, no sale en Ajustes.
    private func toggle<I: View>(_ title: String, on: Bool, locked: Bool = false, _ action: @escaping () -> Void, @ViewBuilder image: () -> I) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                image().opacity(on ? 1 : 0.35)
                    .overlay(alignment: .bottomTrailing) { if on { DoneCheck().offset(x: 6, y: 6) } }
                Text(title).font(.apFootnote).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(Palette.foreground).frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard(scale: 0.95)).allowsHitTesting(!locked)
        .accessibilityLabel(title).accessibilityValue(on ? "Se puede elegir" : "Quitado")
    }

    private func uploaded(_ url: String, _ index: Int) -> some View {
        VStack(spacing: 8) {
            AvatarView(name: "", url: url, size: 64)
                .overlay(alignment: .topTrailing) {
                    removeButton("Quitar la foto \(index + 1)") { change { $0.faces.removeAll { $0 == url } } }
                }
            Text("Tuya").font(.apFootnote).foregroundStyle(Palette.foreground)
        }
        .frame(maxWidth: .infinity)
    }

    private static func flip(_ list: [String], _ id: String) -> [String] { list.contains(id) ? list.filter { $0 != id } : list + [id] }

    private func change(_ edit: (inout AppLook) -> Void) {
        guard let before = look else { return }
        var next = before
        edit(&next)
        Haptics.selection()
        look = next
        let previous = saving
        // En orden: dos toques seguidos no se pisan.
        saving = Task {
            await previous?.value
            if await next.save() { return }
            look = before; Haptics.error(); show("No se pudo guardar")
        }
    }

    private func upload(_ items: [PhotosPickerItem]) async {
        uploading = true
        var urls: [String] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self), let jpeg = PlatformImage(data: data)?.jpegData(maxSide: 512) else { continue }
            let path = "avatars/\(UUID().uuidString.lowercased()).jpg", bucket = Backend.client.storage.from("site-assets")
            guard (try? await bucket.upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg"))) != nil,
                  let url = try? bucket.getPublicURL(path: path).absoluteString else { continue }
            urls.append(url)
        }
        uploading = false
        if urls.count < items.count { Haptics.error(); show("No se pudo subir alguna foto") }
        if !urls.isEmpty { change { $0.faces += urls } }
    }

    private func uploadIcon(_ item: PhotosPickerItem) async {
        uploadingIcon = true
        defer { uploadingIcon = false }
        let id = "x" + UUID().uuidString.lowercased().prefix(8), path = "app-icons/\(id).png", bucket = Backend.client.storage.from("site-assets")
        guard let data = try? await item.loadTransferable(type: Data.self), let png = AppIconOption.square(data),
              (try? await bucket.upload(path, data: png, options: FileOptions(contentType: "image/png"))) != nil,
              let url = try? bucket.getPublicURL(path: path).absoluteString else { Haptics.error(); show("No se pudo subir el icono"); return }
        change { $0.icons.append(AppLook.Extra(id: id, title: "Nuevo", url: url)) }
    }

    private func show(_ text: String) { toast = text; Task { try? await Task.sleep(for: .seconds(2.5)); toast = nil } }
}

/// El nombre de un icono subido, escrito debajo de él; se guarda al terminar.
private struct IconNameField: View {
    let title: String
    let save: (String) -> Void
    @State private var text = ""
    @FocusState private var on: Bool

    var body: some View {
        TextField("Nombre", text: $text).textFieldStyle(.plain).font(.apFootnote).multilineTextAlignment(.center).submitLabel(.done).focused($on)
            .onAppear { text = title }
            .onChange(of: title) { _, next in if !on { text = next } }
            .onChange(of: on) { _, on in
                let name = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(14))
                if !on, name != title { save(name) }
            }
            .accessibilityLabel("Nombre del icono")
    }
}
