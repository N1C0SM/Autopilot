import SwiftUI
import PhotosUI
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
        withAnimation(A11y.reduceMotion ? nil : .snappy) { screen = s }
    }
}

/// Bienvenida: la pantera saluda, la promesa en una frase y dos botones.
struct WelcomeView: View {
    var onStart: () -> Void
    var onLogin: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            BrandMark(size: 44).padding(.top, 20).accessibilityLabel("Autopilot")
            Spacer(minLength: 8)
            PantherSays(panther: "pantera-alto", title: "¡Ey! ¿Entrenamos?", big: true, heading: false)
            Text("Tu entrenamiento,\nen piloto automático.")
                .font(.apLargeTitle).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20).accessibilityAddTraits(.isHeader)
            Text("Tu rutina, tus cargas y tu progreso, siempre al día.")
                .font(.apBody).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8).padding(.bottom, 24)
            VStack(spacing: 10) {
                Button("Crear mi rutina gratis") { Haptics.tap(); onStart() }.buttonStyle(.pill)
                Button("Ya tengo cuenta") { Haptics.tap(); onLogin() }.buttonStyle(.pillSecondary)
            }
            Text("Al continuar aceptas los [términos](https://autopilotplan.com/legal/terminos) y la [política de privacidad](https://autopilotplan.com/legal/privacidad).")
                .font(.apFootnote).foregroundStyle(Palette.muted).tint(Palette.foreground)
                .multilineTextAlignment(.center).padding(.vertical, 12)
        }
        .frame(maxWidth: 420).padding(.horizontal, 24).frame(maxWidth: .infinity)
        .screenBackground()
    }
}

/// La pantera que habla: dice la pregunta letra a letra moviendo la boca y, cuando respondes, salta a otro gesto y te
/// contesta. `big` la pone en grande con el bocadillo encima (bienvenida y saludo). Igual que `PantherSays` en la web.
struct PantherSays: View {
    let panther: String
    let title: String
    var detail = ""
    var reply: String?
    var big = false
    /// Alto de la pantera en grande.
    var height: CGFloat = 360
    var heading = true
    @State private var saidTitle = 0
    @State private var saidLine = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var line: String { reply ?? detail }
    private var pose: String { reply == nil ? panther : panther == "pantera-anima" ? "pantera-explica" : "pantera-anima" }
    private var talking: Bool { (saidTitle > 0 && saidTitle < title.count) || (saidLine > 0 && saidLine < line.count) }

    /// Lo dicho se ve; el resto guarda su sitio para que el bocadillo no cambie de tamaño.
    private func spoken(_ text: String, _ n: Int) -> Text {
        let k = reduceMotion ? text.count : min(n, text.count)
        return Text(text.prefix(k)) + Text(text.dropFirst(k)).foregroundColor(.clear)
    }

    var body: some View {
        Group {
            if big {
                VStack(spacing: 14) { bubble; cat(CGSize(width: height * 330 / 360, height: height)).frame(maxWidth: .infinity) }
            } else {
                HStack(alignment: .center, spacing: 6) { cat(CGSize(width: 134, height: 152)).padding(.leading, -8); bubble.frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
        .task(id: title) {
            saidTitle = 0
            guard await pause(450) else { return }
            while saidTitle < title.count { saidTitle += 1; guard await pause(30) else { return } }
        }
        .task(id: line) {
            saidLine = 0
            guard await pause(reply == nil ? 650 + title.count * 30 : 120) else { return }
            while saidLine < line.count { saidLine += 1; guard await pause(30) else { return } }
        }
    }

    private func pause(_ ms: Int) async -> Bool { (try? await Task.sleep(for: .milliseconds(ms))) != nil }

    private func cat(_ size: CGSize) -> some View {
        Mascot(name: pose, size: size, from: big ? 0 : -1, talking: talking).id(pose)
    }

    private var bubble: some View {
        VStack(alignment: big ? .center : .leading, spacing: 4) {
            spoken(title, saidTitle).font(big ? .apTitle1 : .apTitle2).foregroundStyle(Palette.foreground)
                .accessibilityLabel(title).accessibilityAddTraits(heading ? .isHeader : [])
            if !line.isEmpty {
                spoken(line, saidLine).font(reply == nil ? .apBody : .apBody.weight(.semibold)).foregroundStyle(reply == nil ? Palette.muted : Palette.gold)
                    .accessibilityLabel(line)
            }
        }
        .multilineTextAlignment(big ? .center : .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .background(alignment: big ? .bottom : .leading) {
            RoundedRectangle(cornerRadius: 3).fill(Palette.card).frame(width: 18, height: 18).rotationEffect(.degrees(45))
                .offset(x: big ? 0 : -7, y: big ? 7 : 0)
        }
    }
}

// MARK: - Respuestas del cuestionario

/// Lo mismo que guarda el configurador de la web (`Configurator.tsx`). Se conserva en el
/// dispositivo hasta que la cuenta está verificada, así no se pierde si se cierra la app.
struct OnboardingDraft: Codable, Equatable {
    var name = ""
    var mode = "individual"
    var partnerEmail = ""
    var goal = ""
    var focus = ""
    var days: [Int] = []
    var minutes = 55
    var structure = "coach"
    var weight = ""

    private static let key = "onboarding-draft"
    private static let emailKey = "onboarding-pending-email"

    private enum CodingKeys: String, CodingKey {
        case name, mode, partnerEmail, goal, focus, days, minutes, structure, weight
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        mode = try values.decodeIfPresent(String.self, forKey: .mode) ?? "individual"
        partnerEmail = try values.decodeIfPresent(String.self, forKey: .partnerEmail) ?? ""
        goal = try values.decodeIfPresent(String.self, forKey: .goal) ?? ""
        focus = try values.decodeIfPresent(String.self, forKey: .focus) ?? ""
        days = try values.decodeIfPresent([Int].self, forKey: .days) ?? []
        minutes = try values.decodeIfPresent(Int.self, forKey: .minutes) ?? 55
        structure = try values.decodeIfPresent(String.self, forKey: .structure) ?? "coach"
        weight = try values.decodeIfPresent(String.self, forKey: .weight) ?? ""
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

    var firstName: String { String(name.split(separator: " ").first ?? "") }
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
        _ = try? await Backend.client.from("user_consents")
            .insert(["terms", "privacy", "health_data"].map { Consent(user_id: userId, consent_type: $0) }).execute()
        _ = try? await Backend.client.from("profiles").update(["plan_status": "plan_pending"]).eq("user_id", value: userId).execute()
        _ = await TrainingRepo.generateStarterPlan(userId: userId)
    }
}

// MARK: - Cuestionario y cuenta al final

/// Opciones del configurador de la web, con los mismos valores que se guardan.
private enum Quiz {
    struct Option: Identifiable { let v: String; let l: String; var d: String? = nil; var icon: String? = nil; var id: String { v } }
    struct Day: Identifiable { let v: Int; let s: String; let l: String; var id: Int { v } }

    static let goals = [Option(v: "lose_weight", l: "Perder grasa", d: "Verte más definido", icon: "flame"), Option(v: "gain_muscle", l: "Ganar músculo", d: "Verte más grande y fuerte", icon: "dumbbell"),
                        Option(v: "recomp", l: "Recomposición", d: "Las dos cosas a la vez", icon: "arrow.triangle.2.circlepath"), Option(v: "general_health", l: "Fuerza y salud", d: "Sentirte bien cada día", icon: "heart.text.square")]
    static let focuses = [Option(v: "gimnasio", l: "Pesas"), Option(v: "calistenia", l: "Calistenia"), Option(v: "mixto", l: "Híbrido")]
    static let modes = [Option(v: "individual", l: "Individual", icon: "person"), Option(v: "pareja", l: "En pareja", icon: "person.2")]
    static let durations = [Option(v: "40", l: "30–45 min"), Option(v: "55", l: "45–60 min"), Option(v: "75", l: "60–90 min")]
    static let structures = [Option(v: "full_body", l: "Full Body"), Option(v: "torso_pierna", l: "Torso / Pierna"),
                             Option(v: "ppl", l: "Empuje / Tirón / Pierna"), Option(v: "coach", l: "No lo sé, que Autopilot elija")]
    static let week = [Day(v: 1, s: "L", l: "Lunes"), Day(v: 2, s: "M", l: "Martes"), Day(v: 3, s: "X", l: "Miércoles"),
                       Day(v: 4, s: "J", l: "Jueves"), Day(v: 5, s: "V", l: "Viernes"), Day(v: 6, s: "S", l: "Sábado"),
                       Day(v: 0, s: "D", l: "Domingo")]
    /// La figura de cada modalidad, la misma que la web (`Configurator.tsx`).
    static func figure(_ focus: String) -> String {
        switch focus {
        case "calistenia": "elevaciones-piernas"
        case "mixto": "prensa"
        default: "press-banca"
        }
    }
    static func label(_ options: [Option], _ v: String) -> String { options.first { $0.v == v }?.l ?? "—" }
}

/// Las pantallas del cuestionario, con la pantera que pregunta (`QUIZ_STEPS` en onboardingSteps.ts).
private enum QuizStep: Int, CaseIterable {
    case hello, name, goal, focus, mode, days, minutes, weight, `try`, building, plan

    var panther: String {
        switch self {
        case .hello, .plan: "pantera-alto"
        case .name, .goal, .mode, .days, .weight: "pantera-explica"
        case .focus, .minutes, .try: "pantera-anima"
        case .building: "pantera-movil"
        }
    }
    var title: String {
        switch self {
        case .hello: "¡Ey! Soy la pantera."
        case .name: "¿Cómo te llamas?"
        case .goal: "¿Qué quieres conseguir?"
        case .focus: "¿Cómo te gusta entrenar?"
        case .mode: "¿Entrenas solo o con alguien?"
        case .days: "¿Qué días puedes entrenar?"
        case .minutes: "¿Cuánto tiempo tienes cada día?"
        case .weight: "¿Cuánto pesas?"
        case .try: "Prueba: apunta tu primera serie."
        case .building: "Preparando tu plan…"
        case .plan: "¡Tu plan está listo!"
        }
    }
    var detail: String {
        switch self {
        case .hello: "Yo te preparo la rutina. ¿Cómo empezamos?"
        case .days: "Elige al menos dos."
        case .weight: "Es para calcular tus calorías. Puedes saltártelo."
        case .try: "Toca la casilla, como si la acabaras de hacer."
        case .plan: "Mira lo que te he preparado."
        default: ""
        }
    }
}

/// Lo que contesta la pantera a cada respuesta (`QUIZ_REPLIES`).
private enum QuizReply {
    static let texts = [
        "lose_weight": "¡Hecho! A por esa grasa.",
        "gain_muscle": "¡Músculo! Mi palabra favorita.",
        "recomp": "Menos grasa y más músculo. Me gusta.",
        "general_health": "Fuerte y sano. Buena elección.",
        "gimnasio": "Hierro. ¡Nos vemos en el gimnasio!",
        "calistenia": "Con tu propio cuerpo. ¡Respeto!",
        "mixto": "Un poco de todo. No te vas a aburrir.",
        "individual": "Tú y yo, entonces.",
        "pareja": "¡En equipo se falla menos!",
        "40": "Corto e intenso. Me vale.",
        "55": "Lo justo para hacerlo bien.",
        "75": "¡Vienes con ganas!",
        "weight": "¡Listo! Ya puedo calcular tus calorías.",
        "try": "¡Eso es! Así de fácil es entrenar conmigo.",
    ]
    static func name(_ name: String) -> String { "¡Mucho gusto, \(name)!" }
    /// Con tu nombre delante: «Nico, ¿qué quieres conseguir?».
    static func with(_ name: String, _ text: String) -> String {
        guard !name.isEmpty else { return text }
        let sign = text.prefix { "¿¡".contains($0) }, rest = text.dropFirst(sign.count)
        return "\(name), \(sign)\(rest.prefix(1).lowercased())\(rest.dropFirst())"
    }
    static func days(_ n: Int) -> String? { n < 2 ? nil : n == 7 ? "¿Los siete? Deja uno para descansar." : "\(n) días a la semana. ¡Eso se cumple!" }
}

/// `Configurator.tsx` de la web: una pregunta por pantalla, con la pantera; se prueba la app antes de crear la cuenta.
struct OnboardingQuizView: View {
    var onExit: () -> Void
    @State private var c = OnboardingDraft.load() ?? OnboardingDraft()
    @State private var step = OnboardingDraft.load().map { d in !d.validStep0 ? (d.name.isEmpty ? QuizStep.name : .goal) : d.days.count < 2 ? .days : .plan } ?? .hello
    @State private var accept = OnboardingDraft.pendingEmail != nil
    @State private var showValidation = false
    /// La pregunta que está a punto de pasar sola.
    @State private var turning: Task<Void, Never>?
    @State private var creatingAccount = OnboardingDraft.pendingEmail != nil
    /// La respuesta recién dada en esta pantalla: la pantera contesta a eso.
    @State private var reply: String?
    @State private var setDone = false
    @State private var built = 0
    /// Se ha elegido empezar con una foto; `proposed`: el objetivo lo ha propuesto ese análisis.
    @State private var photoStart = false
    @State private var proposed = false
    @FocusState private var typing: Bool

    private func t(_ solo: String, _ pair: String) -> String { c.duo ? pair : solo }

    /// Lo que falta en esta pantalla para seguir.
    private var missing: String? {
        switch step {
        case .name: c.firstName.isEmpty ? "Dime cómo te llamas." : nil
        case .goal: c.goal.isEmpty ? "Elige un objetivo" : nil
        case .focus: c.focus.isEmpty ? "Elige cómo te gusta entrenar" : nil
        case .mode: c.duo && !(c.partnerEmail.contains("@") && c.partnerEmail.contains(".")) ? "Añade un email válido de tu pareja" : nil
        case .days: c.days.count < 2 ? "Selecciona al menos 2 días para continuar." : nil
        case .try: setDone ? nil : "Marca la serie."
        case .plan: accept ? nil : "Marca la casilla de términos y condiciones para guardar tu plan."
        default: nil
        }
    }

    private var action: String {
        switch step {
        case .weight: c.weightValue == nil ? "Ahora no" : "Continuar"
        case .plan: "Guardar mi plan gratis"
        default: "Continuar"
        }
    }

    var body: some View {
        if creatingAccount {
            CreateAccountView(draft: c) { withAnimation { creatingAccount = false } }
        } else if photoStart {
            PhotoStartView(onBack: { withAnimation(.snappy) { photoStart = false } }) { goal in
                proposed = Quiz.goals.contains { $0.v == goal }
                if proposed, let goal { c.goal = goal; c.save() }
                withAnimation(.snappy) { photoStart = false }
                go(.name)
            }
        } else {
            quiz
        }
    }

    private var quiz: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Button { Haptics.tap(); back() } label: {
                    Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                }
                .foregroundStyle(Palette.foreground).accessibilityLabel("Atrás")
                // El avance ya empieza empezado: saludar también cuenta.
                GeometryReader { geo in
                    Capsule().fill(Palette.secondary)
                        .overlay(alignment: .leading) {
                            Capsule().fill(Palette.brandGold)
                                .frame(width: geo.size.width * CGFloat(step.rawValue + 1) / CGFloat(QuizStep.allCases.count))
                        }
                }
                .frame(height: 14).padding(.trailing, 16)
                .apAnimation(.smooth(duration: 0.4), value: step, reduceMotion: A11y.reduceMotion)
                .accessibilityElement().accessibilityLabel("Paso \(step.rawValue + 1) de \(QuizStep.allCases.count)")
            }
            .padding(.leading, 8).padding(.top, 4)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        PantherSays(panther: step.panther, title: title, detail: step == .goal && proposed ? PhotoCopy.proposal : step.detail, reply: reply, big: step == .hello)
                            .padding(.top, step == .hello ? 24 : 0)
                        content
                    }
                    .frame(maxWidth: 560).padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 24).frame(maxWidth: .infinity)
                    .id(step)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                }
                .scrollDismissesKeyboard(.interactively)
                // La casilla de términos queda al final: si falta, se lleva la vista hasta ella.
                .onChange(of: showValidation) { _, on in
                    if on, step == .plan { withAnimation(A11y.reduceMotion ? nil : .snappy) { proxy.scrollTo("terms", anchor: .bottom) } }
                }
            }
            if step != .building, step != .hello {
                VStack(spacing: 8) {
                    if showValidation, let missing {
                        Text(missing).font(.apFootnote).foregroundStyle(Palette.destructive)
                            .frame(maxWidth: .infinity).multilineTextAlignment(.center).accessibilityAddTraits(.updatesFrequently)
                    }
                    Button(action) { next() }.buttonStyle(.pill)
                }
                .frame(maxWidth: 560).padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
        .screenBackground()
        .task(id: step) { if step == .building { await build() } }
    }

    private func go(_ s: QuizStep) {
        turning?.cancel()
        typing = false
        withAnimation(A11y.reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.85)) {
            step = s
            reply = nil
            showValidation = false
        }
    }

    private func back() {
        // El plan no vuelve a «Preparando…», sino a la prueba.
        guard let previous = QuizStep(rawValue: step.rawValue - (step == .plan ? 2 : 1)) else { return onExit() }
        go(previous)
    }

    private func next() {
        guard missing == nil else { Haptics.error(); showValidation = true; return }
        c.save()
        if step == .name {
            // Al decir tu nombre, te saluda y sigue.
            guard reply == nil else { return }
            Haptics.success(); typing = false
            reply = QuizReply.name(c.firstName)
            Task { try? await Task.sleep(for: .milliseconds(1200)); if step == .name { go(.goal) } }
        } else if step == .plan {
            Haptics.signature()
            withAnimation { creatingAccount = true }
        } else if let s = QuizStep(rawValue: step.rawValue + 1) {
            Haptics.tap()
            go(s)
        }
    }

    private func answer(_ key: String) {
        Haptics.selection()
        withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { reply = QuizReply.texts[key]; showValidation = false }
        advance()
    }

    /// Una sola respuesta: con tocarla basta, la pantera contesta y sigue sola (con VoiceOver, «Continuar»).
    private func advance() {
        let from = step
        guard [.goal, .focus, .mode, .minutes].contains(from), !(from == .mode && c.duo), !A11y.voiceOver else { return }
        turning?.cancel()
        turning = Task {
            try? await Task.sleep(for: .milliseconds(1100))
            guard !Task.isCancelled, step == from else { return }
            next()
        }
    }

    /// Repasa tus respuestas, una a una, y enseña el plan que sale de ellas.
    private func build() async {
        built = 0
        for i in 1...recap.count {
            try? await Task.sleep(for: .milliseconds(380))
            guard !Task.isCancelled else { return }
            Haptics.selection()
            withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { built = i }
        }
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled, step == .building else { return }
        Haptics.success()
        go(.plan)
    }

    /// Te llama por tu nombre en tres pantallas (en todas cansaría), como `NAMED_STEPS`.
    private var title: String { [.goal, .days, .plan].contains(step) ? QuizReply.with(c.firstName, step.title) : step.title }

    // MARK: Lo que se responde

    @ViewBuilder private var content: some View {
        switch step {
        case .hello: starts
        case .name:
            TextField("Tu nombre", text: $c.name).font(.apTitle1).multilineTextAlignment(.center).givenName()
                .focused($typing).submitLabel(.next).onSubmit { next() }
                .frame(maxWidth: .infinity, minHeight: 68).surface().contentShape(Rectangle()).onTapGesture { typing = true }
                .onChange(of: c.name) { _, v in if v.count > 40 { c.name = String(v.prefix(40)) }; showValidation = false }
                .onAppear { typing = true }
        case .goal: choices(Quiz.goals, c.goal) { c.goal = $0 }
        case .focus: HStack(spacing: 10) { ForEach(Quiz.focuses) { photoChoice($0) } }
        case .mode:
            choices(Quiz.modes, c.mode) { c.mode = $0 }
            if c.duo {
                PillField(label: "Email de tu pareja de entreno", text: $c.partnerEmail, contentType: .email).focused($typing)
            }
        case .days: week
        case .minutes: choices(Quiz.durations, String(c.minutes)) { c.minutes = Int($0) ?? 55 }
        case .weight:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("72", text: $c.weight).font(.figure(size: 64)).multilineTextAlignment(.trailing).fixedSize()
                    .focused($typing).decimalKeyboard().accessibilityLabel("Tu peso en kg")
                Text("kg").font(.apTitle1).foregroundStyle(Palette.muted)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 28)
            .surface().contentShape(Rectangle()).onTapGesture { typing = true }
            .onChange(of: c.weight) { _, v in
                let clean = String(v.filter { $0.isNumber || $0 == "," || $0 == "." }.prefix(5))
                if clean != v { c.weight = clean }
                withAnimation(A11y.reduceMotion ? nil : .snappy) { reply = c.weightValue == nil ? nil : QuizReply.texts["weight"] }
            }
            .onAppear { typing = true }
        case .try: trySet
        case .building:
            VStack(spacing: 0) {
                ForEach(Array(recap.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: 12) {
                        selectMark(i < built).scaleEffect(i < built ? 1 : 0.8)
                        Text(row).font(.apHeadline).foregroundStyle(i < built ? Palette.foreground : Palette.muted)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 60)
                    .accessibilityElement(children: .combine)
                }
            }
            .surface()
        case .plan:
            summary
            PlanPreviewView(focus: c.focus, goal: c.goal, weight: c.weightValue, days: c.days.count)
            HStack(alignment: .top, spacing: 12) {
                Button { Haptics.selection(); accept.toggle(); showValidation = false } label: {
                    Image(systemName: accept ? "checkmark.square.fill" : "square").font(.inter(size: 22))
                        .foregroundStyle(accept ? Palette.gold : Palette.muted)
                }
                .buttonStyle(.plain).frame(minWidth: 44, minHeight: 44, alignment: .top)
                .accessibilityLabel("Acepto los términos, la privacidad y el tratamiento de mis datos de salud")
                .accessibilityValue(accept ? "Activado" : "Desactivado")
                Text("Acepto los [términos](https://autopilotplan.com/legal/terminos), la [privacidad](https://autopilotplan.com/legal/privacidad) y el tratamiento de mis datos de salud para preparar mi plan.")
                    .font(.apFootnote).foregroundStyle(Palette.muted).tint(Palette.gold).padding(.top, 2)
            }
            .padding(.horizontal, 4)
            .id("terms")
        }
    }

    private var recap: [String] {
        [Quiz.label(Quiz.goals, c.goal), "\(Quiz.label(Quiz.focuses, c.focus)) · \(Quiz.label(Quiz.modes, c.mode))",
         "\(c.days.count) días a la semana", Quiz.label(Quiz.durations, String(c.minutes))]
            + (c.weightValue.map { ["\(NumberText.decimal($0)) kg"] } ?? [])
    }

    /// Tú eliges cómo empezar; los dos caminos acaban en tu rutina.
    private var starts: some View {
        VStack(spacing: 10) {
            start("Con unas preguntas", "Un minuto y tienes rutina", "checklist", main: true) { next() }
            start("Con una foto", "Miro tu físico y empezamos por ahí", "camera", main: false) { Haptics.tap(); withAnimation(.snappy) { photoStart = true } }
        }
    }

    private func start(_ title: String, _ line: String, _ symbol: String, main: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.system(size: 21, weight: .medium)).frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.apHeadline)
                    Text(line).font(.apSubhead).opacity(0.7).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                DisclosureChevron().opacity(0.5)
            }
            .foregroundStyle(main ? Palette.background : Palette.foreground)
            .padding(.horizontal, 20).padding(.vertical, 12).frame(maxWidth: .infinity, minHeight: 72)
            .background(main ? Palette.foreground : Palette.card, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard(scale: 0.98))
    }

    private var week: some View {
        VStack(spacing: 10) {
            ForEach(Quiz.week) { d in
                let on = c.days.contains(d.v)
                Button {
                    if on { c.days.removeAll { $0 == d.v } } else { c.days.append(d.v) }
                    Haptics.selection()
                    withAnimation(A11y.reduceMotion ? nil : .snappy) { reply = QuizReply.days(c.days.count); showValidation = false }
                } label: { optionRow(d.l, on: on) }
                .buttonStyle(.pressableCard).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    /// Una serie de verdad, con su animación: se entiende la app antes de pedir nada. No se guarda.
    private var trySet: some View {
        let body = c.focus == "calistenia"
        let name = body ? "Elevaciones de piernas" : "Press banca"
        return VStack(spacing: 16) {
            if let url = BundledFigure.url(name).flatMap(URL.init(string:)) {
                BundledFigurePlayer(url: url) { $0.resizable().scaledToFit().figureTone() }.frame(height: 210).frame(maxWidth: .infinity).padding(.vertical, 16)
                    .background(Beige.fill, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous)).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 12) {
                Text(name).font(.apTitle2)
                HStack(spacing: 0) {
                    cell("Serie", "1"); cell("kg", body ? "—" : "40"); cell("Reps", "10")
                    Button {
                        guard !setDone else { return }
                        Haptics.success()
                        withAnimation(A11y.reduceMotion ? nil : .smooth(duration: 0.3)) { setDone = true }
                        answer("try")
                    } label: {
                        Image(systemName: "checkmark").font(.system(size: 20, weight: .bold))
                            .foregroundStyle(setDone ? Palette.onGold : Palette.muted)
                            .frame(width: 56, height: 56).background(setDone ? Palette.brandGold : Palette.secondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                    }
                    .buttonStyle(.pressableCard(scale: 0.88))
                    .accessibilityLabel("Marcar la serie como hecha").accessibilityAddTraits(setDone ? .isSelected : [])
                }
                Text("Es solo una prueba: no se guarda.").font(.apFootnote).foregroundStyle(Palette.muted)
            }
            .padding(16).surface()
        }
        .onAppear { if setDone { reply = QuizReply.texts["try"] } }
    }

    private func cell(_ caption: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(caption).font(.apFootnote).foregroundStyle(Palette.muted)
            Text(value).font(.figure(size: 26))
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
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
            .surface(Radius.card)
            if c.duo {
                Text("Mismo calendario, cargas adaptadas a cada uno.").font(.apFootnote).foregroundStyle(Palette.muted).padding(.horizontal, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryRow(_ symbol: String, _ k: String, _ v: String, first: Bool = false) -> some View {
        HStack(spacing: 16) {
            RoundIcon(symbol: symbol)
            VStack(alignment: .leading, spacing: 1) {
                Text(k).font(.apFootnote).foregroundStyle(Palette.muted)
                Text(v).font(.apHeadline).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(alignment: .top) { if !first { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 76) } }
        .accessibilityElement(children: .combine)
    }

    /// Círculo de selección del rediseño: anillo vacío o dorado con check (`SelectMark` de la web).
    private func selectMark(_ on: Bool) -> some View {
        ZStack {
            if on {
                Circle().fill(Palette.brandGold)
                Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13).foregroundStyle(Palette.onGold)
            } else {
                Circle().strokeBorder(Palette.foreground.opacity(0.25), lineWidth: 1.5)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }

    /// Cada opción en su tarjeta grande: icono, texto claro y círculo; la elegida, con su marca dorada.
    private func choices(_ options: [Quiz.Option], _ value: String, _ set: @escaping (String) -> Void) -> some View {
        VStack(spacing: 10) {
            ForEach(options) { o in
                Button { set(o.v); answer(o.v) } label: { optionRow(o.l, detail: o.d, icon: o.icon, on: o.v == value) }
                    .buttonStyle(.pressableCard).accessibilityAddTraits(o.v == value ? .isSelected : [])
            }
        }
    }

    private func optionRow(_ title: String, detail: String? = nil, icon: String? = nil, on: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
        return HStack(spacing: 14) {
            if let icon { RoundIcon(symbol: icon) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.apHeadline)
                if let detail { Text(detail).font(.apSubhead).foregroundStyle(Palette.muted) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            selectMark(on)
        }
        .foregroundStyle(Palette.foreground)
        .padding(.horizontal, 16).padding(.vertical, 10).frame(minHeight: icon == nil ? 54 : 68)
        .background(Palette.card, in: shape)
        .overlay(shape.strokeBorder(on ? Palette.foreground : .clear, lineWidth: 2.5))
        .contentShape(shape)
    }

    private func photoChoice(_ o: Quiz.Option) -> some View {
        let on = c.focus == o.v
        return Button { c.focus = o.v; answer(o.v) } label: {
            // El hueco 4:5 manda (tres iguales, como `grid-cols-3` en la web); dentro, la figura de la app.
            Color.clear.aspectRatio(4 / 5, contentMode: .fit).frame(maxWidth: .infinity)
                .overlay { FigureStill(slug: Quiz.figure(o.v)).figureTone().padding(.horizontal, 4).padding(.top, 24).padding(.bottom, 40) }
                .overlay(alignment: .bottomLeading) {
                    Text(o.l).font(.apHeadline).foregroundStyle(Color(red: 0.09, green: 0.08, blue: 0.07)).lineLimit(1).minimumScaleFactor(0.8).padding(12)
                }
                .background(Beige.fill)
            .overlay(alignment: .topTrailing) { selectMark(on).padding(8) }
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(on ? Palette.brandGold : .clear, lineWidth: 3))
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
                RoundIcon(symbol: "fork.knife")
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
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surface()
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
                VStack(spacing: 20) {
                    if codeSent {
                        PantherSays(panther: "pantera-explica", title: "Mira tu correo", detail: "Te he mandado un código de 8 dígitos a \(email).")
                    } else {
                        PantherSays(panther: "pantera-explica", title: draft.firstName.isEmpty ? "Guardo tu plan" : "\(draft.firstName), guardo tu plan",
                                    detail: "Dime tu correo y una contraseña, y es tuyo para siempre.")
                        planCard
                    }
                    VStack(spacing: 12) {
                        if codeSent {
                            PillField(label: "Código de verificación", text: $code).oneTimeCode()
                                .onChange(of: code) { _, v in
                                    let digits = String(v.filter(\.isNumber).prefix(8))
                                    if digits != v { code = digits }
                                }
                        } else {
                            // Quien viene del cuestionario ya ha dicho su nombre: no se vuelve a pedir.
                            if draft.firstName.isEmpty { PillField(label: "Nombre", text: $name, icon: "person") }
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
                            if loading { BrandLoader(color: Palette.onPrimary).accessibilityHidden(true) }
                            else { Text(codeSent ? "Entrar" : "Guardar mi plan") }
                        }
                        .buttonStyle(.pill)
                        .disabled(loading || (codeSent ? ![6, 8].contains(code.count) : (email.isEmpty || password.count < 6)))
                        .accessibilityLabel(loading ? (codeSent ? "Verificando" : "Guardando tu plan…") : (codeSent ? "Entrar" : "Guardar mi plan"))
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
        .screenBackground()
        .onAppear { if name.isEmpty { name = draft.name } }
        // El código lo envía la función auth-email-hook: despertarla al abrir el formulario
        // quita su arranque en frío (~2 s) del momento de pulsar «Crear cuenta».
        .task { _ = try? await Backend.client.functions.invoke("auth-email-hook", options: FunctionInvokeOptions(method: .get)) }
        .onChange(of: error) { _, text in
            if let text { A11y.announce("Error: \(text)") }
        }
    }

    /// Lo que se guarda al crear la cuenta: tu objetivo, tus días y tu tiempo (`QuizPlanCard`).
    @ViewBuilder private var planCard: some View {
        if !draft.goal.isEmpty, !draft.days.isEmpty {
            HStack(alignment: .top, spacing: 0) {
                planFigure("target", Quiz.label(Quiz.goals, draft.goal), "Objetivo")
                planFigure("calendar", "\(draft.days.count) días", "Cada semana")
                planFigure("clock", "\(draft.minutes) min", "Por sesión")
            }
            .padding(.vertical, 16).surface()
        }
    }

    private func planFigure(_ symbol: String, _ value: String, _ caption: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.gold)
            Text(value).font(.apSubhead.weight(.bold)).lineLimit(1).minimumScaleFactor(0.8)
            Text(caption).font(.apFootnote).foregroundStyle(Palette.muted)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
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
            // La foto con la que empezó pasa a sus escáneres; si falla, la rutina no espera.
            await PhotoStart.flush(userId: response.user.id)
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

    /// Nombre de pila: mayúscula inicial y el que sugiere el iPhone.
    @ViewBuilder func givenName() -> some View {
        #if os(iOS)
        self.textContentType(.givenName).textInputAutocapitalization(.words).autocorrectionDisabled()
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

// MARK: - Empezar con una foto

/// Los mismos textos que `PHOTO_COPY` en la web.
private enum PhotoCopy {
    static let title = "Déjame verte."
    static let detail = "De frente, cuerpo entero y con buena luz."
    static let consent = "Acepto que Autopilot analice mi foto con inteligencia artificial, solo para preparar mi plan."
    static let missingPhoto = "Haz o elige una foto."
    static let missingConsent = "Marca la casilla para poder mirar tu foto."
    static let action = "Analizar mi foto"
    static let skip = "Mejor con preguntas"
    static let next = "Montar mi rutina"
    static let doneTitle = "Ya te tengo visto."
    static let doneDetail = "Ahora dime cuándo entrenas y te monto la rutina."
    static let error = "No he podido mirar bien la foto. Prueba con otra o sigue con las preguntas."
    static let proposal = "Por tu foto, yo elegiría la marcada."
}

/// El análisis hecho antes de tener cuenta: espera en el teléfono y, al crearla, pasa a «Mis escáneres» (`photoStart.ts` en la web).
enum PhotoStart {
    private static var folder: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("photo-start", isDirectory: true) }
    private static var photo: URL { folder.appendingPathComponent("front.jpg") }
    private static var result: URL { folder.appendingPathComponent("result.json") }

    static func save(jpeg: Data, raw: Data) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        try? jpeg.write(to: photo, options: [.atomic, .completeFileProtection])
        try? raw.write(to: result, options: [.atomic, .completeFileProtection])
        #else
        try? jpeg.write(to: photo, options: .atomic)
        try? raw.write(to: result, options: .atomic)
        #endif
    }

    static func clear() { try? FileManager.default.removeItem(at: folder) }

    /// Un reintento y nada inventado: si la IA no ha mirado la foto, es un error y se sigue con las preguntas.
    static func analyze(_ jpeg: Data) async throws -> (ScanResult, Data) {
        struct Body: Encodable { let currentImage: String }
        struct NotSeen: Error {}
        let body = Body(currentImage: await Task.detached(priority: .userInitiated) { jpeg.dataURL }.value)
        func call() async throws -> (ScanResult, Data) {
            let raw = try await withThrowingTaskGroup(of: Data.self) { group in
                group.addTask { try await Backend.client.functions.invoke("analyze-physique", options: FunctionInvokeOptions(body: body)) { data, _ in data } }
                group.addTask { try await Task.sleep(for: .seconds(75)); throw CancellationError() }
                defer { group.cancelAll() }
                guard let first = try await group.next() else { throw NotSeen() }
                return first
            }
            let found = try JSONDecoder().decode(ScanResult.self, from: raw)
            guard found.estimated != true, found.physique != nil else { throw NotSeen() }
            return (found, raw)
        }
        do { return try await call() } catch { return try await call() }
    }

    static func flush(userId: UUID) async {
        guard let raw = try? Data(contentsOf: result), let jpeg = try? Data(contentsOf: photo),
              let found = try? JSONDecoder().decode(ScanResult.self, from: raw), let full = try? JSONDecoder().decode(AnyJSON.self, from: raw) else { return }
        let path = "\(userId.uuidString.lowercased())/scan_\(Int(Date().timeIntervalSince1970 * 1000))_front.jpg"
        let uploaded = (try? await Backend.client.storage.from("progress-photos").upload(path, data: jpeg, options: FileOptions(contentType: "image/jpeg"))) != nil
        struct Row: Encodable {
            let user_id: UUID; let current_photo_url: String?; let result: AnyJSON
            let attractiveness: Double?; let potential: Double?; let physique: Double?; let style: Double?
        }
        struct Saved: Decodable { let id: String }
        struct PhotoRow: Encodable { let user_id: UUID; let photo_url: String; let note: String; let taken_at: String; let scan_history_id: String }
        guard let saved: Saved = try? await Backend.client.from("scan_history")
            .insert(Row(user_id: userId, current_photo_url: uploaded ? path : nil, result: full, attractiveness: found.attractiveness,
                        potential: found.potential, physique: found.physique, style: found.style)).select("id").single().execute().value else { return }
        clear()
        guard uploaded else { return }
        _ = try? await Backend.client.from("progress_photos")
            .insert(PhotoRow(user_id: userId, photo_url: path, note: "Scan · frente", taken_at: LocalDate.string(), scan_history_id: saved.id)).execute()
    }
}

/// La pantera te mira, te dice por dónde empezar y sigue con las preguntas que faltan (`PhotoStart` en la web).
private struct PhotoStartView: View {
    let onBack: () -> Void
    let onDone: (String?) -> Void
    @State private var photo: PlatformImage?
    @State private var item: PhotosPickerItem?
    @State private var camera = false
    @State private var accept = false
    @State private var busy = false
    @State private var found: ScanResult?
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if !busy {
                    Button { Haptics.tap(); onBack() } label: { Image(systemName: "chevron.left").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44) }
                        .foregroundStyle(Palette.foreground).accessibilityLabel("Atrás")
                }
                Spacer()
            }
            .frame(minHeight: 44).padding(.leading, 8).padding(.top, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if busy { ScanAnalyzingView(photo: photo, stage: .analyzing) } else if let found { done(found) } else { ask }
                }
                .frame(maxWidth: 560).padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 24).frame(maxWidth: .infinity)
            }
            if !busy {
                VStack(spacing: 6) {
                    if let error {
                        Text(error).font(.apFootnote).foregroundStyle(Palette.destructive).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                    }
                    if let found {
                        Button(PhotoCopy.next) { Haptics.tap(); onDone(found.inferred_goal) }.buttonStyle(.pill)
                    } else {
                        Button(PhotoCopy.action) { Task { await analyze() } }.buttonStyle(.pill)
                        Button(PhotoCopy.skip) { Haptics.tap(); onDone(nil) }.buttonStyle(.plain).font(.apSubhead.weight(.semibold))
                            .foregroundStyle(Palette.foreground).frame(minHeight: 44)
                    }
                }
                .frame(maxWidth: 560).padding(.horizontal, 16).padding(.vertical, 12)
            }
        }
        .screenBackground()
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                guard let data = try? await picked.loadTransferable(type: Data.self) else { return }
                photo = await Task.detached(priority: .userInitiated) { PlatformImage.downscaled(from: data, maxSide: 1600) }.value
                error = nil; item = nil
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $camera) { CameraPicker { photo = $0; error = nil }.ignoresSafeArea() }
        #endif
    }

    @ViewBuilder private var ask: some View {
        PantherSays(panther: "pantera-explica", title: PhotoCopy.title, detail: PhotoCopy.detail)
        ZStack {
            Palette.card
            if let photo {
                Color.clear.overlay { Image(platformImage: photo).resizable().scaledToFill() }
            } else {
                Image("pose-front").renderingMode(.template).resizable().scaledToFit().foregroundStyle(Palette.foreground.opacity(0.14)).padding(.vertical, 24)
            }
        }
        .frame(width: 220, height: 300).clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
        .frame(maxWidth: .infinity).accessibilityLabel(photo == nil ? "Sin foto todavía" : "Tu foto")
        HStack(spacing: 10) {
            #if os(iOS)
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { Haptics.tap(); camera = true } label: { Label("Hacer foto", systemImage: "camera") }.buttonStyle(PillButtonStyle(kind: .secondary, height: 48))
            }
            #endif
            PhotosPicker(selection: $item, matching: .images, preferredItemEncoding: .current) { Label("Elegir foto", systemImage: "photo") }
                .buttonStyle(PillButtonStyle(kind: .secondary, height: 48))
        }
        HStack(alignment: .top, spacing: 8) {
            Button { Haptics.selection(); accept.toggle(); error = nil } label: {
                Image(systemName: accept ? "checkmark.square.fill" : "square").font(.system(size: 22)).foregroundStyle(accept ? Palette.brandGold : Palette.muted)
                    .frame(width: 44, height: 44, alignment: .top)
            }
            .buttonStyle(.plain).accessibilityLabel(PhotoCopy.consent).accessibilityValue(accept ? "Activado" : "Desactivado")
            Text("\(PhotoCopy.consent) [Privacidad](https://autopilotplan.com/legal/privacidad)").font(.apFootnote).foregroundStyle(Palette.muted).tint(Palette.foreground)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 3)
        }
    }

    @ViewBuilder private func done(_ r: ScanResult) -> some View {
        PantherSays(panther: "pantera-anima", title: PhotoCopy.doneTitle, detail: PhotoCopy.doneDetail)
        let top = (r.improvements ?? []).compactMap(\.label).filter { !$0.isEmpty }.prefix(3)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 32) { mark("Tu físico", r.physique); mark("Tu potencial", r.potential) }
            if !top.isEmpty {
                Rectangle().fill(Palette.separator).frame(height: 0.5)
                Text("Por dónde empezamos").font(.apHeadline)
                ForEach(Array(top.enumerated()), id: \.offset) { i, text in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(i + 1)").foregroundStyle(Palette.muted).monospacedDigit()
                        Text(text.prefix(1).uppercased() + text.dropFirst()).fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.apBody)
                }
            }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
    }

    private func mark(_ label: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.apSubhead).foregroundStyle(Palette.muted)
            Text(value.map { $0.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "es_ES"))) } ?? "—").font(.apLargeTitle.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }

    private func analyze() async {
        guard let photo else { return fail(PhotoCopy.missingPhoto) }
        guard accept else { return fail(PhotoCopy.missingConsent) }
        busy = true; error = nil
        defer { busy = false }
        guard let jpeg = await Task.detached(priority: .userInitiated, operation: { photo.jpegData() }).value else { return fail(PhotoCopy.error) }
        do {
            let (result, raw) = try await PhotoStart.analyze(jpeg)
            PhotoStart.save(jpeg: jpeg, raw: raw)
            Haptics.success()
            found = result
        } catch { fail(PhotoCopy.error) }
    }

    private func fail(_ text: String) { Haptics.error(); error = text }
}

#if os(iOS)
/// La cámara del sistema, para hacerte la foto en el momento.
private struct CameraPicker: UIViewControllerRepresentable {
    let onPhoto: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onPhoto(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}
#endif
