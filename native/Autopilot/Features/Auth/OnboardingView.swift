import SwiftUI
import Supabase

/// Sin sesión: bienvenida (primer uso), acceso y el cuestionario que prepara la rutina antes de
/// pedir la cuenta, como `/onboarding` en la web. Con cuentas guardadas se abre el acceso.
struct SignedOutView: View {
    @EnvironmentObject private var session: SessionModel
    @EnvironmentObject private var accounts: AccountStore
    @State private var screen: Screen? = OnboardingDraft.pendingEmail == nil ? nil : .quiz
    enum Screen { case welcome, login, quiz }

    private var current: Screen {
        // Al añadir otra cuenta: el acceso o, si es alguien nuevo, el cuestionario y su alta.
        if session.addingAccount { return screen == .quiz ? .quiz : .login }
        return screen ?? (accounts.accounts.isEmpty ? .welcome : .login)
    }

    var body: some View {
        Group {
            switch current {
            case .welcome: WelcomeView(onStart: { go(.quiz) }, onLogin: { go(.login) })
            case .login: LoginView(onCreateAccount: { go(.quiz) })
            case .quiz: OnboardingQuizView(onExit: { go(accounts.accounts.isEmpty && !session.addingAccount ? .welcome : .login) })
            }
        }
        .transition(.opacity)
    }

    private func go(_ s: Screen) {
        withAnimation(A11y.reduceMotion ? nil : .easeOut(duration: 0.2)) { screen = s }
    }
}

/// Bienvenida de la app — hero foto a sangre, logo + título encima, botones abajo.
struct WelcomeView: View {
    var onStart: () -> Void
    var onLogin: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            // Foto hero a sangre — CachedAsyncImage para no re-descargar en cada apertura.
            CachedAsyncImage(url: BrandPhotos.url(.gym), maxSide: MediaSizing.hero) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Palette.secondary
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)

            // Gradientes
            LinearGradient(
                colors: [.black.opacity(0.45), .clear],
                startPoint: .top, endPoint: .init(x: 0.5, y: 0.35)
            )
            .ignoresSafeArea()
            .accessibilityHidden(true)

            LinearGradient(
                colors: [.clear, .black.opacity(0.88), .black],
                startPoint: .init(x: 0.5, y: 0.4), endPoint: .bottom
            )
            .ignoresSafeArea()
            .accessibilityHidden(true)

            // Halo dorado
            RadialGradient(
                colors: [Palette.gold.opacity(0.08), .clear],
                center: .bottom, startRadius: 0, endRadius: 400
            )
            .ignoresSafeArea()
            .accessibilityHidden(true)

            // Contenido
            VStack(alignment: .leading, spacing: 0) {
                Spacer()

                // Logo + nombre
                // Rediseño 12-2026: el monograma dorado y el antetítulo de la app.
                VStack(alignment: .leading, spacing: 20) {
                    BrandMark(size: 40)
                    Text("Entrenamiento adaptativo").eyebrow()
                }
                .padding(.bottom, 6)

                // Titular
                Text("Tu entrenamiento,\nen piloto automático.")
                    .font(.heading(44, relativeTo: .largeTitle))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)

                // Features compactas
                VStack(alignment: .leading, spacing: 10) {
                    featureRow("dumbbell.fill", "Rutina adaptativa que sube las cargas cada semana")
                    featureRow("fork.knife", "Nutrición: macros y comidas del día")
                    featureRow("sparkles", "Todo en automático, tú solo apareces")
                }
                .padding(.top, 18)
                .padding(.bottom, 32)

                // CTAs
                VStack(spacing: 10) {
                    Button("Crear mi rutina gratis") { Haptics.tap(); onStart() }
                        .buttonStyle(.pill)
                    Button("Ya tengo cuenta") { Haptics.tap(); onLogin() }
                        .font(.apSubhead.weight(.semibold))
                        .foregroundStyle(Palette.foreground)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(.black.opacity(0.0))
                }

                // Legible (AA) sobre la foto oscura, como la web: nada de gris al 30 %.
                Text("Al continuar aceptas los [términos](https://autopilotplan.com/legal/terminos) y la [política de privacidad](https://autopilotplan.com/legal/privacidad).")
                    .font(.apFootnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
                    .tint(.white.opacity(0.8))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 16)
            }
            .frame(maxWidth: 420)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .ignoresSafeArea(edges: .top)
        .screenBackground()

    }

    private func featureRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Rectangle().fill(Palette.foreground.opacity(0.3)).frame(width: 12, height: 2)
                .accessibilityHidden(true)
            Text(text)
                .font(.apSubhead)
                .foregroundStyle(.white.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Respuestas del cuestionario

/// Lo mismo que guarda el configurador de la web (`Configurator.tsx`). Se conserva en el
/// dispositivo hasta que la cuenta está verificada, así no se pierde si se cierra la app.
struct OnboardingDraft: Codable, Equatable {
    var mode = "individual"
    var partnerEmail = ""
    var goal = ""
    var focus = ""
    var days: [Int] = []
    var minutes = 55
    var structure = "coach"
    var weight = ""
    var appearance = "system"
    var workoutLayout = "rows"

    private static let key = "onboarding-draft"
    private static let emailKey = "onboarding-pending-email"

    private enum CodingKeys: String, CodingKey {
        case mode, partnerEmail, goal, focus, days, minutes, structure, weight, appearance, workoutLayout
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        mode = try values.decodeIfPresent(String.self, forKey: .mode) ?? "individual"
        partnerEmail = try values.decodeIfPresent(String.self, forKey: .partnerEmail) ?? ""
        goal = try values.decodeIfPresent(String.self, forKey: .goal) ?? ""
        focus = try values.decodeIfPresent(String.self, forKey: .focus) ?? ""
        days = try values.decodeIfPresent([Int].self, forKey: .days) ?? []
        minutes = try values.decodeIfPresent(Int.self, forKey: .minutes) ?? 55
        structure = try values.decodeIfPresent(String.self, forKey: .structure) ?? "coach"
        weight = try values.decodeIfPresent(String.self, forKey: .weight) ?? ""
        appearance = try values.decodeIfPresent(String.self, forKey: .appearance) ?? "system"
        workoutLayout = try values.decodeIfPresent(String.self, forKey: .workoutLayout) ?? "rows"
    }

    static func load() -> OnboardingDraft? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(OnboardingDraft.self, from: $0) }
    }
    func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }
    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: emailKey)
    }
    /// Correo con la cuenta creada y el código aún sin introducir.
    static var pendingEmail: String? {
        get { UserDefaults.standard.string(forKey: emailKey) }
        set { UserDefaults.standard.set(newValue, forKey: emailKey) }
    }

    var duo: Bool { mode == "pareja" }
    var weightValue: Double? { Double(weight.replacingOccurrences(of: ",", with: ".")).flatMap { $0 > 30 ? $0 : nil } }
    var validStep0: Bool { !goal.isEmpty && !focus.isEmpty && (!duo || partnerEmail.contains("@") && partnerEmail.contains(".")) }

    /// Guarda las respuestas como la web, registra los consentimientos y prepara la rutina.
    func persist(userId: UUID) async throws {
        struct Availability: Encodable {
            let days: String; let hours: String; let training_days: [Int]; let session_minutes: Int; let structure: String
            let checkin_dow = 0; let checkin_time = "19:30"; let coach_style = "flexible"
            let training_mode: String; let partner_email: String?
        }
        struct Row: Encodable {
            let user_id: UUID; let goal: String; let primary_focus: String; let equipment_type: String
            let intensity_level = 7; let weight: Double?; let availability: Availability
        }
        struct Consent: Encodable {
            let user_id: UUID; let consent_type: String; let granted = true; let document_version = "1.0"
            let user_agent = "Autopilot nativa"; let metadata = ["source": "configurator"]
        }
        let row = Row(user_id: userId, goal: goal, primary_focus: focus,
                      equipment_type: focus == "gimnasio" ? "Gimnasio" : focus == "calistenia" ? "Calistenia" : "Mixto",
                      weight: weightValue,
                      availability: Availability(days: String(days.count), hours: String(format: "%g", (Double(minutes) / 60 * 100).rounded() / 100),
                                                 training_days: days, session_minutes: minutes, structure: structure,
                                                 training_mode: mode, partner_email: duo ? partnerEmail : nil))
        try await Backend.client.from("onboarding").upsert(row, onConflict: "user_id").execute()
        // El peso del cuestionario es también el primer registro de Progreso (no se vuelve a pedir).
        if let kg = weightValue { _ = await WeightLog.save(userId: userId, kg: kg) }
        UserDefaults.standard.set(appearance, forKey: "appearance")
        UserDefaults.standard.set(workoutLayout, forKey: "workout-layout")
        _ = try? await Backend.client.from("user_consents")
            .insert(["terms", "privacy", "health_data"].map { Consent(user_id: userId, consent_type: $0) }).execute()
        _ = try? await Backend.client.from("profiles").update(["plan_status": "plan_pending"]).eq("user_id", value: userId).execute()
        _ = await TrainingRepo.generateStarterPlan(userId: userId)
    }
}

// MARK: - Cuestionario (3 pasos) y cuenta al final

/// Opciones del configurador de la web, con los mismos valores que se guardan.
private enum Quiz {
    struct Option: Identifiable { let v: String; let l: String; var d: String? = nil; var icon: String? = nil; var id: String { v } }
    struct Day: Identifiable { let v: Int; let s: String; let l: String; var id: Int { v } }

    static let goals = [Option(v: "lose_weight", l: "Perder grasa", icon: "flame"), Option(v: "gain_muscle", l: "Ganar músculo", icon: "dumbbell"),
                        Option(v: "recomp", l: "Recomposición", icon: "arrow.triangle.2.circlepath"), Option(v: "general_health", l: "Fuerza y salud", icon: "heart.text.square")]
    static let focuses = [Option(v: "gimnasio", l: "Pesas"), Option(v: "calistenia", l: "Calistenia"), Option(v: "mixto", l: "Híbrido")]
    // Filas de una línea, iguales que «Perder grasa» / «Ganar músculo».
    static let modes = [Option(v: "individual", l: "Individual", icon: "person"), Option(v: "pareja", l: "En pareja", icon: "person.2")]
    static let durations = [Option(v: "40", l: "30–45 min"), Option(v: "55", l: "45–60 min"), Option(v: "75", l: "60–90 min")]
    static let structures = [Option(v: "full_body", l: "Full Body"), Option(v: "torso_pierna", l: "Torso / Pierna"),
                             Option(v: "ppl", l: "Empuje / Tirón / Pierna"), Option(v: "coach", l: "No lo sé, que Autopilot elija")]
    static let appearances = [Option(v: "system", l: "Según el sistema", d: "Sigue el modo del dispositivo", icon: "iphone"),
                             Option(v: "light", l: "Claro", d: "Fondo claro siempre", icon: "sun.max"),
                             Option(v: "dark", l: "Oscuro", d: "Fondo oscuro siempre", icon: "moon")]
    static let workoutLayouts = [Option(v: "rows", l: "Una columna", d: "Un ejercicio a lo ancho, en cada fila.", icon: "list.bullet.rectangle"),
                                Option(v: "columns", l: "Dos columnas", d: "Dos ejercicios lado a lado, en cada fila.", icon: "rectangle.split.2x1")]
    static let week = [Day(v: 1, s: "L", l: "Lunes"), Day(v: 2, s: "M", l: "Martes"), Day(v: 3, s: "X", l: "Miércoles"),
                       Day(v: 4, s: "J", l: "Jueves"), Day(v: 5, s: "V", l: "Viernes"), Day(v: 6, s: "S", l: "Sábado"),
                       Day(v: 0, s: "D", l: "Domingo")]
    /// Las mismas fotos de marca que la web (`brandPhotos.ts`).
    static func photo(_ focus: String) -> URL? {
        switch focus {
        case "gimnasio": BrandPhotos.url(.gym)
        case "calistenia": BrandPhotos.url(.pullupBar)
        case "mixto": BrandPhotos.url(.dumbbells)
        default: nil
        }
    }
    static func photoAsset(_ focus: String) -> String {
        switch focus {
        case "calistenia": "onboarding-calisthenics"
        case "mixto": "onboarding-hybrid"
        default: "onboarding-gym"
        }
    }
    /// Lado de las fotos del cuestionario en pt: un tercio de pantalla, sin bajar la foto grande.
    static let photoSide: CGFloat = 160
    static func label(_ options: [Option], _ v: String) -> String { options.first { $0.v == v }?.l ?? "—" }
}

/// `Configurator.tsx` de la web: objetivo, semana y el plan de arranque; la cuenta, al final.
struct OnboardingQuizView: View {
    var onExit: () -> Void
    @State private var c = OnboardingDraft.load() ?? OnboardingDraft()
    @State private var step = OnboardingDraft.load().map { d in !d.validStep0 ? 0 : d.days.count < 2 ? 1 : 2 } ?? 0
    @State private var accept = OnboardingDraft.pendingEmail != nil
    @State private var scrollRequest = 0
    @State private var showValidation = false
    @State private var creatingAccount = OnboardingDraft.pendingEmail != nil
    @AppStorage("appearance") private var appearance = "system"
    @AppStorage("workout-layout") private var workoutLayout = "rows"

    private func t(_ solo: String, _ pair: String) -> String { c.duo ? pair : solo }
    private var titles: [String] { [t("¿Qué quieres conseguir?", "¿Qué queréis conseguir?"), t("Tu semana", "Vuestra semana juntos"), t("Tu plan Autopilot", "Vuestro plan conjunto")] }
    private var leads: [String] {
        [t("Cuéntanos tu objetivo y cómo te gusta entrenar.", "Un mismo calendario, con cargas adaptadas a cada uno."),
         t("Elige al menos dos días. Ajustamos el plan a tu semana.", "Elegid al menos dos días que os vengan bien a los dos."),
         t("Así queda con tus respuestas. Crea tu cuenta para guardar tu plan completo.", "Así queda vuestro plan. Crea tu cuenta para guardarlo.")]
    }
    private var valid: [Bool] { [c.validStep0, c.days.count >= 2, accept] }
    private var validationMessage: String? {
        guard showValidation else { return nil }
        switch step {
        case 0:
            var missing: [String] = []
            if c.goal.isEmpty { missing.append("Elige un objetivo") }
            if c.focus.isEmpty { missing.append("Elige cómo te gusta entrenar") }
            if c.duo && !(c.partnerEmail.contains("@") && c.partnerEmail.contains(".")) { missing.append("Añade un email válido de tu pareja") }
            return missing.isEmpty ? nil : "\(missing.joined(separator: ". "))."
        case 1:
            return c.days.count < 2 ? "Selecciona al menos 2 días para continuar." : nil
        default:
            return accept ? nil : "Marca la casilla de términos y condiciones para guardar tu plan."
        }
    }

    var body: some View {
        Group {
            if creatingAccount {
                CreateAccountView(draft: c) { withAnimation { creatingAccount = false } }
            } else {
                quiz
            }
        }
        .onAppear {
            appearance = c.appearance
            workoutLayout = c.workoutLayout
        }
    }

    private var quiz: some View {
        VStack(spacing: 0) {
            HStack {
                Button { Haptics.tap(); if step == 0 { onExit() } else { step -= 1 } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                }
                .foregroundStyle(Palette.foreground).accessibilityLabel("Atrás")
                Spacer()
                Text("\(step + 1) / \(titles.count)").font(.apFootnote.weight(.semibold)).monospacedDigit().foregroundStyle(Palette.muted)
                Spacer()
                Color.clear.frame(width: 44, height: 44)
            }
            .padding(.horizontal, 8)
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.frame(height: 0).id("issue-0")
                    // Barra de avance de 6 pt en píldora, como la de la web (`h-1.5 rounded-full`), no la de iOS.
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Rectangle().fill(Palette.separator)
                            Rectangle().fill(Palette.gold)
                                .frame(width: geo.size.width * CGFloat(step + 1) / CGFloat(max(1, titles.count)))
                        }
                    }
                    .frame(height: 2)
                    .apAnimation(.easeOut(duration: 0.3), value: step, reduceMotion: A11y.reduceMotion)
                    .accessibilityElement()
                    .accessibilityLabel("Paso \(step + 1) de \(titles.count)")
                    Text(titles[step]).font(.heading(40, relativeTo: .largeTitle)).padding(.top, 28).accessibilityAddTraits(.isHeader)
                    Text(leads[step]).font(.apSubhead).foregroundStyle(Palette.muted).padding(.top, 8)
                    VStack(alignment: .leading, spacing: 32) { content }.padding(.top, 32).padding(.bottom, 16)
                }
                .frame(maxWidth: 560).padding(.horizontal, 16).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            // Si falta algo, se lleva la vista hasta ello (la casilla de términos queda al final y no se veía).
            .onChange(of: scrollRequest) { _, _ in
                withAnimation(A11y.reduceMotion ? nil : .easeOut(duration: 0.3)) {
                    proxy.scrollTo(step == 2 ? "issue-2" : "issue-0", anchor: step == 2 ? .bottom : .top)
                }
            }
            }
            Group {
                if let validationMessage {
                    Text(validationMessage).font(.apFootnote).foregroundStyle(Palette.destructive)
                        .frame(maxWidth: .infinity, alignment: .center).multilineTextAlignment(.center)
                        .padding(.horizontal, 12).padding(.bottom, 8)
                        .accessibilityAddTraits(.updatesFrequently)
                }
                if step < titles.count - 1 {
                    Button("Continuar") {
                        Haptics.tap()
                        guard valid[step] else { showValidation = true; scrollRequest += 1; return }
                        showValidation = false
                        c.save()
                        step += 1
                    }.buttonStyle(.pill)
                } else {
                    Button {
                        Haptics.signature()
                        guard accept else { showValidation = true; scrollRequest += 1; return }
                        showValidation = false
                        c.save()
                        withAnimation { creatingAccount = true }
                    } label: {
                        HStack(spacing: 8) { Text("Guardar mi plan gratis"); Image(systemName: "arrow.right").accessibilityHidden(true) }
                    }
                    .buttonStyle(.pill)
                }
            }
            .frame(maxWidth: 560).padding(.horizontal, 16).padding(.vertical, 12)
        }
        .screenBackground()
        .animation(A11y.reduceMotion ? nil : .easeInOut(duration: 0.25), value: step)
    }

    @ViewBuilder private var content: some View {
        switch step {
        case 0:
            choices("¿Cómo vas a entrenar?", Quiz.modes, c.mode, columns: true) { c.mode = $0 }
            if c.duo {
                group("Tu pareja de entreno") { PillField(label: "Email de tu pareja de entreno", text: $c.partnerEmail, contentType: .email) }
            }
            choices(t("¿Cuál es tu objetivo principal?", "¿Cuál es vuestro objetivo principal?"), Quiz.goals, c.goal) { c.goal = $0 }
            question(t("¿Cómo te gusta entrenar?", "¿Cómo os gusta entrenar?")) {
                HStack(spacing: 10) { ForEach(Quiz.focuses) { photoChoice($0) } }
            }
        case 1:
            group(t("¿Qué días vas a entrenar?", "¿Qué días entrenáis juntos?")) {
                HStack(spacing: 4) {
                    ForEach(Quiz.week) { d in
                        let on = c.days.contains(d.v)
                        Button { Haptics.selection(); if on { c.days.removeAll { $0 == d.v } } else { c.days.append(d.v) } } label: {
                            // Día elegido en dorado macizo (como el plan semanal de Entreno): se ve de un vistazo.
                            Text(d.s).font(.apHeadline).foregroundStyle(on ? Palette.onGold : Palette.foreground)
                                .frame(width: 44, height: 44)
                                .background(on ? Palette.gold : Palette.card, in: Circle())
                        }
                        .buttonStyle(.plain).frame(maxWidth: .infinity)
                        .accessibilityLabel(d.l).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            choices("Tiempo por sesión", Quiz.durations, String(c.minutes)) { c.minutes = Int($0) ?? 55 }
            choices("Estructura", Quiz.structures, c.structure) { c.structure = $0 }
            group("Tu peso en kg (opcional)") { PillField(label: "Tu peso en kg", text: $c.weight).decimalKeyboard() }
        default:
            choices("Apariencia", Quiz.appearances, c.appearance) {
                c.appearance = $0
                appearance = $0
            }
            choices("¿Cómo quieres ver los ejercicios?", Quiz.workoutLayouts, c.workoutLayout, iconTiles: true) {
                c.workoutLayout = $0
                workoutLayout = $0
            }
            summary
            PlanPreviewView(focus: c.focus, goal: c.goal, weight: c.weightValue, days: c.days.count)
            HStack(alignment: .top, spacing: 12) {
                Button { Haptics.selection(); accept.toggle() } label: {
                    Image(systemName: accept ? "checkmark.circle.fill" : "circle").font(.inter(size: 22))
                        .foregroundStyle(accept ? Palette.gold : Palette.muted)
                }
                .buttonStyle(.plain).frame(minWidth: 44, minHeight: 44, alignment: .top)
                .accessibilityLabel("Acepto los términos, la privacidad y el tratamiento de mis datos de salud")
                .accessibilityValue(accept ? "Activado" : "Desactivado")
                Text("Acepto los [términos](https://autopilotplan.com/legal/terminos), la [privacidad](https://autopilotplan.com/legal/privacidad) y el tratamiento de mis datos de salud para preparar mi plan.")
                    .font(.apFootnote).foregroundStyle(Palette.muted).tint(Palette.gold).padding(.top, 2)
            }
            .padding(.horizontal, 4)
            .id("issue-2")
        }
    }

    /// Resumen en filas con icono y lo que incluye el plan (diseño ChatGPT).
    private var summary: some View {
        let dayNames = Quiz.week.filter { c.days.contains($0.v) }.map(\.s).joined(separator: ", ")
        return VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                summaryRow("target", "Objetivo", Quiz.label(Quiz.goals, c.goal), first: true)
                summaryRow("dumbbell", "Tipo de entrenamiento", Quiz.label(Quiz.focuses, c.focus))
                summaryRow(c.duo ? "person.2" : "person", "Modalidad", Quiz.label(Quiz.modes, c.mode))
                summaryRow("calendar", t("Tu semana", "Vuestra semana"), "\(c.days.count) días (\(dayNames)) · \(Quiz.label(Quiz.durations, String(c.minutes)))")
            }
            .surface(Radius.hero)
            Text((c.structure == "coach" ? "Distribución: Autopilot elige la mejor para \(c.days.count) días." : "Distribución: \(Quiz.label(Quiz.structures, c.structure)).")
                 + (c.duo ? " Mismo calendario, cargas adaptadas a cada uno." : ""))
                .font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            VStack(alignment: .leading, spacing: 10) {
                Text(t("Tu plan incluirá", "Vuestro plan incluirá")).font(.apHeadline).accessibilityAddTraits(.isHeader)
                ForEach(Self.planIncludes, id: \.self) { item in
                    Label {
                        Text(item).font(.apSubhead)
                    } icon: {
                        Image(systemName: "checkmark").font(.inter(size: 15, weight: .bold)).foregroundStyle(Palette.gold)
                    }
                }
            }
            .padding(.horizontal, 4).padding(.top, 8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Lo que de verdad trae el plan gratuito: rutina, progresión, nutrición básica y progreso.
    private static let planIncludes = ["Rutina de entrenamiento personalizada", "Progresión de cargas", "Recomendaciones de nutrición", "Seguimiento de tu progreso"]

    private func summaryRow(_ symbol: String, _ k: String, _ v: String, first: Bool = false) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.inter(size: 20)).foregroundStyle(Palette.gold).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(k).font(.apFootnote).foregroundStyle(Palette.muted)
                Text(v).font(.apHeadline).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func group<Content: View>(_ header: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(header).sectionKicker()
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// Pregunta del rediseño (como `type-headline` de la web) sobre sus opciones.
    private func question<Content: View>(_ header: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(header).sectionKicker().accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// Círculo de selección del rediseño: anillo vacío o dorado con check (`SelectMark` de la web).
    private func selectMark(_ on: Bool) -> some View {
        ZStack {
            if on {
                Circle().fill(Palette.gold)
                Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13).foregroundStyle(Palette.onGold)
            } else {
                Circle().strokeBorder(Palette.foreground.opacity(0.25), lineWidth: 1.5)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }

    /// Cada opción en su tarjeta (maqueta de ChatGPT): icono, texto y círculo; la elegida con borde dorado.
    private func choices(_ header: String?, _ options: [Quiz.Option], _ value: String, columns: Bool = false, iconTiles: Bool = false, _ set: @escaping (String) -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.chip, style: .continuous)
        let cards = ForEach(options) { o in
            let on = o.v == value
            Button { Haptics.selection(); set(o.v) } label: {
                HStack(spacing: columns ? 8 : 12) {
                    if let icon = o.icon {
                        if iconTiles {
                            Image(systemName: icon).font(.system(size: 21, weight: .semibold))
                                .foregroundStyle(on ? Palette.gold : Palette.muted)
                                .frame(width: 44, height: 44)
                                .background(on ? Palette.gold.opacity(0.15) : Palette.secondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                                .accessibilityHidden(true)
                        } else {
                            Image(systemName: icon).font(.system(size: 18)).foregroundStyle(on ? Palette.gold : Palette.muted)
                                .frame(width: 22).accessibilityHidden(true)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        // En columnas no se parte la palabra («Individu-al»): se reduce un poco.
                        Text(o.l).font(.apBody.weight(.semibold)).lineLimit(columns ? 1 : 2).minimumScaleFactor(columns ? 0.7 : 0.85)
                        if let d = o.d { Text(d).font(.apSubhead).foregroundStyle(Palette.muted) }
                    }
                    Spacer(minLength: 0)
                    selectMark(on)
                }
                .padding(.horizontal, columns ? 12 : 16).padding(.vertical, 12).frame(minHeight: 56)
                .background(on ? Palette.gold.opacity(0.08) : Palette.card, in: shape)
                // Elegida con el filo dorado entero, como Apariencia y Plan (ref. 10/11).
                .overlay { shape.strokeBorder(on ? Palette.gold : .clear, lineWidth: 2) }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
        let list = Group {
            if columns { HStack(spacing: 10) { cards } } else { VStack(spacing: 10) { cards } }
        }
        return Group { if let header { question(header) { list } } else { list } }
    }

    private func photoChoice(_ o: Quiz.Option) -> some View {
        let on = c.focus == o.v
        return Button { Haptics.selection(); c.focus = o.v } label: {
            // El hueco 4:5 manda (tres iguales, como `grid-cols-3` en la web); la foto solo lo rellena.
            // Cada modalidad con su foto propia incluida en la app (gimnasio, calistenia y, en Mixto, el collage
            // de las dos): antes las tres salían iguales cuando la biblioteca no tenía las fotos de marca.
            Color.clear.aspectRatio(4 / 5, contentMode: .fit).frame(maxWidth: .infinity)
                .background { Image(Quiz.photoAsset(o.v)).resizable().scaledToFill() }
                .clipped()
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    Text(o.l).font(.apHeadline).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8).padding(12)
                }
            .overlay(alignment: .topTrailing) { selectMark(on).padding(8) }
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).stroke(on ? Palette.gold : .clear, lineWidth: 2))
        }
        .buttonStyle(.pressableCard)
        .accessibilityLabel(o.l).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// `PlanPreview.tsx` de la web: un día de ejemplo y la nutrición estimada con el peso.
struct PlanPreviewView: View {
    let focus: String
    let goal: String
    let weight: Double?
    let days: Int

    private var sample: (title: String, muscle: String, exercises: [(String, String)]) {
        switch focus {
        case "calistenia":
            return ("Día 1 · Empuje (Calistenia)", "Pecho · Hombro · Tríceps",
                    [("Flexiones lastradas", "4 × 8"), ("Fondos en paralelas", "4 × 6"), ("Pike push-ups", "3 × 10"), ("Plancha lastrada", "3 × 45s")])
        case "mixto":
            return ("Día 1 · Full body híbrido", "Cuerpo completo",
                    [("Sentadilla con barra", "4 × 6"), ("Dominadas lastradas", "4 × 6"), ("Press militar", "3 × 8"), ("L-sit / Core", "3 × 30s")])
        default:
            return ("Día 1 · Empuje (Gimnasio)", "Pecho · Hombro · Tríceps",
                    [("Press banca", "4 × 6-8"), ("Press militar", "4 × 8"), ("Aperturas con mancuerna", "3 × 10"), ("Extensiones de tríceps", "3 × 12")])
        }
    }

    var body: some View {
        let s = sample
        let n = weight.flatMap { MacroEstimate.estimate(weight: $0, sex: nil, goal: goal) }
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 8) {
                Text(s.title).font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted).padding(.horizontal, 16)
                VStack(spacing: 0) {
                    ForEach(Array(s.exercises.enumerated()), id: \.offset) { i, ex in
                        HStack(spacing: 12) {
                            Image(systemName: "dumbbell.fill").foregroundStyle(Palette.muted).accessibilityHidden(true)
                            Text(ex.0).font(.apBody)
                            Spacer(minLength: 8)
                            Text(ex.1).font(.apBody).monospacedDigit().foregroundStyle(Palette.muted)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 50)
                        .overlay(alignment: .bottom) { if i < s.exercises.count - 1 { Palette.separator.frame(height: 0.5).padding(.leading, 16) } }
                        .accessibilityElement(children: .combine)
                    }
                }
                .surface()
                Text("\(s.muscle) · +\(max(days - 1, 2)) sesiones que se completarán al crear el plan")
                    .font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 16)
            }
            HStack(alignment: .top, spacing: 16) {
                Image(systemName: "fork.knife").font(.system(size: 24, weight: .semibold)).foregroundStyle(Palette.gold)
                    .frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tu nutrición diaria").font(.apHeadline)
                    if let n {
                        HStack(spacing: 32) {
                            figure(NumberText.integer(Int(n.kcal)), "kcal al día")
                            figure("\(Int(n.p)) g", "proteína")
                        }
                        .padding(.top, 8)
                        Text("Menús y cantidades al generar el plan.").font(.apSubhead).foregroundStyle(Palette.muted).padding(.top, 12)
                    } else {
                        Text("Añade tu peso para ver kcal y proteína personalizadas. Menús y cantidades al generar el plan.")
                            .font(.apSubhead).foregroundStyle(Palette.muted).padding(.top, 4)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func figure(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.figure(size: 28))
            Text(caption).font(.apSubhead).foregroundStyle(Palette.muted)
        }
        .accessibilityElement(children: .combine)
    }
}

/// La cuenta, después de ver el plan (web `Signup.tsx` + `VerifyEmail.tsx`), sin salir de la app.
struct CreateAccountView: View {
    let draft: OnboardingDraft
    var onBack: () -> Void
    @EnvironmentObject private var session: SessionModel
    @State private var name = ""
    @State private var email = OnboardingDraft.pendingEmail ?? ""
    @State private var password = ""
    @State private var code = ""
    @State private var codeSent = OnboardingDraft.pendingEmail != nil
    @State private var loading = false
    @State private var error: String?
    @State private var notice: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { Haptics.tap(); if codeSent { codeSent = false; OnboardingDraft.pendingEmail = nil } else { onBack() } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                }
                .foregroundStyle(Palette.foreground).accessibilityLabel("Atrás")
                Spacer()
            }
            .padding(.horizontal, 8)
            ScrollView {
                VStack(spacing: 28) {
                    VStack(alignment: .leading, spacing: 4) {
                        BrandMark(size: 44).padding(.bottom, 24).accessibilityLabel("Autopilot")
                        Text(codeSent ? "Autopilot · Verificación" : "Autopilot · Registro").eyebrow()
                        Text(codeSent ? "Introduce el código" : "Crea tu cuenta").font(.heading(40, relativeTo: .largeTitle))
                            .lineLimit(1).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
                        Text(codeSent ? "Te hemos enviado un código de 8 dígitos a \(email). Escríbelo aquí para activar tu cuenta."
                                      : "Desbloquea tu plan.")
                            .font(.apSubhead).foregroundStyle(Palette.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 12) {
                        if codeSent {
                            PillField(label: "Código de verificación", text: $code).oneTimeCode()
                                .onChange(of: code) { _, v in
                                    let digits = String(v.filter(\.isNumber).prefix(8))
                                    if digits != v { code = digits }
                                }
                        } else {
                            PillField(label: "Nombre", text: $name, icon: "person")
                            PillField(label: "Correo electrónico", text: $email, contentType: .email, icon: "envelope")
                            PillField(label: "Contraseña, mínimo 6 caracteres", text: $password, secure: true, contentType: .password, icon: "lock")
                        }
                        if let error {
                            Text(error).font(.apFootnote).foregroundStyle(Palette.destructive)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                        } else if let notice {
                            Text(notice).font(.apFootnote).foregroundStyle(Palette.muted)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 8)
                        }
                    }
                    VStack(spacing: 12) {
                        Button { Task { if codeSent { await verify() } else { await create() } } } label: {
                            if loading { BrandLoader(color: Palette.onGold).accessibilityHidden(true) }
                            else { Text(codeSent ? "Verificar cuenta" : "Crear cuenta gratis") }
                        }
                        .buttonStyle(.pill)
                        .disabled(loading || (codeSent ? ![6, 8].contains(code.count) : (email.isEmpty || password.count < 6)))
                        .accessibilityLabel(loading ? (codeSent ? "Verificando" : "Creando cuenta…") : (codeSent ? "Verificar cuenta" : "Crear cuenta gratis"))
                        if codeSent {
                            Button("Reenviar código") { Task { await resend() } }
                                .font(.apSubhead).foregroundStyle(Palette.gold).frame(minHeight: 44).disabled(loading)
                        }
                    }
                }
                .frame(maxWidth: 420).padding(.horizontal, 24).padding(.top, 16).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(alignment: .top) { AuthPhotoBackdrop() }
        .screenBackground()
        // El código lo envía la función auth-email-hook: despertarla al abrir el formulario
        // quita su arranque en frío (~2 s) del momento de pulsar «Crear cuenta».
        .task { _ = try? await Backend.client.functions.invoke("auth-email-hook", options: FunctionInvokeOptions(method: .get)) }
        .onChange(of: error) { _, text in
            if let text { A11y.announce("Error: \(text)") }
        }
    }

    private func create() async {
        guard !loading else { return }
        error = nil
        let mail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return fail("El nombre es obligatorio.") }
        loading = true
        defer { loading = false }
        do {
            // Sin consulta previa: el correo sale en la misma petición. Si ya hay cuenta,
            // Supabase devuelve un usuario sin identidades y no envía nada.
            let response = try await Backend.client.auth.signUp(email: mail, password: password,
                                                                data: ["display_name": .string(name.trimmingCharacters(in: .whitespaces)),
                                                                       "is_free": "true", "selected_plan": ""])
            if response.user.identities?.isEmpty == true { return fail("Este correo ya está registrado.") }
            email = mail
            OnboardingDraft.pendingEmail = mail
            codeSent = true
            Haptics.success()
        } catch {
            fail(AccountStore.isNetworkError(error)
                 ? "No hemos podido crear tu cuenta. Comprueba tu conexión y vuelve a intentarlo."
                 : Self.signupMessage(String(describing: error).lowercased()))
        }
    }

    private func verify() async {
        guard !loading else { return }
        error = nil
        loading = true
        // Mientras se guardan las respuestas, la app no salta al panel con la rutina vacía.
        session.finishingSignup = true
        defer { loading = false; session.finishingSignup = false }
        do {
            let response = try await Backend.client.auth.verifyOTP(email: email, token: code, type: .signup)
            // Si algo falla al guardar, Inicio ofrece «Preparar mi rutina gratis»: nunca queda vacío.
            try? await draft.persist(userId: response.user.id)
            OnboardingDraft.clear()
            // Alta hecha desde «Añadir cuenta»: se sale del modo añadir y entra la cuenta nueva.
            session.addingAccount = false
            Haptics.success()
        } catch {
            let text = String(describing: error).lowercased()
            fail(text.contains("too many") || text.contains("rate") || text.contains("429")
                 ? "Demasiados intentos. Espera un minuto y vuelve a intentarlo."
                 : AccountStore.isNetworkError(error) ? "No hemos podido verificar el código. Comprueba la conexión e inténtalo de nuevo."
                 : "El código no es válido o ha caducado. Pide uno nuevo.")
        }
    }

    private func resend() async {
        error = nil
        do {
            try await Backend.client.auth.resend(email: email, type: .signup)
            notice = "Código reenviado. Revisa tu correo."
        } catch {
            fail("No hemos podido reenviar el código. Espera un momento y vuelve a intentarlo.")
        }
    }

    /// Mismos textos que el alta web (`signupErrorMessage` en authFormHelpers.ts).
    static func signupMessage(_ text: String) -> String {
        if text.contains("pwned") || text.contains("known to be weak") || text.contains("easy to guess") {
            return "Esa contraseña es demasiado común. Elige otra que no uses en otros sitios."
        }
        if text.contains("weak_password") || text.contains("password should") || text.contains("at least") {
            return "La contraseña es demasiado débil. Usa al menos 6 caracteres mezclando letras y números."
        }
        if text.contains("rate limit") || text.contains("too many") || text.contains("429") {
            return "Demasiados intentos seguidos. Espera un minuto y vuelve a intentarlo."
        }
        if (text.contains("invalid") && text.contains("email")) || text.contains("email_address_invalid") {
            return "Ese correo no parece válido. Revisa que tenga el formato nombre@dominio.com."
        }
        if text.contains("signup") && (text.contains("disabled") || text.contains("not allowed")) {
            return "Ahora mismo no se pueden crear cuentas. Inténtalo en unos minutos."
        }
        return "No hemos podido crear tu cuenta. Revisa el correo y la contraseña."
    }

    private func fail(_ message: String) {
        error = message
        Haptics.error()
    }
}

extension View {
    /// Teclado numérico con coma (solo iPhone/iPad).
    @ViewBuilder func decimalKeyboard() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    /// Campo de código: el iPhone ofrece el que llega por correo encima del teclado.
    @ViewBuilder func oneTimeCode() -> some View {
        #if os(iOS)
        self.textContentType(.oneTimeCode).keyboardType(.numberPad)
        #else
        self
        #endif
    }
}
