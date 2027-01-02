import SwiftUI
import SpriteKit
import Supabase

/// ¿Tiene acceso a Nutrición (Plus)? Lo comparten la barra de pestañas, Hoy y Nutrición, y se recuerda por
/// usuario para que la pestaña no aparezca tarde. Solo pregunta: nunca recalcula ni escribe el plan.
@MainActor final class NutritionAccess: ObservableObject {
    static let shared = NutritionAccess()
    @Published private(set) var isOn = false
    /// Plus recién activado: la pestaña espera a que acabe la bienvenida.
    @Published private var arriving = false
    var tabOn: Bool { isOn && !arriving }
    func endWelcome() { welcome = false; arriving = false }
    private var userId: UUID?

    static func key(_ id: UUID) -> String { "nutrition-access.\(id.uuidString.lowercased())" }

    /// Lo último que dijo el servidor para esta cuenta, al instante.
    func use(_ id: UUID?) {
        userId = id
        let known = id.map { UserDefaults.standard.bool(forKey: Self.key($0)) } ?? false
        if known != isOn { isOn = known }
    }

    /// «Has desbloqueado Plus»: la bienvenida, encima de toda la app (`PlusWelcome`).
    @Published var welcome = false

    func set(_ value: Bool, for id: UUID) {
        // Solo al pasar de «sin Plus» a «con Plus»: quien ya lo tenía (o estrena el móvil) no la ve.
        if value, UserDefaults.standard.object(forKey: Self.key(id)) as? Bool == false, id == userId { arriving = true; Task { await celebrate(id) } }
        if !value { arriving = false }
        UserDefaults.standard.set(value, forKey: Self.key(id))
        if id == userId, value != isOn { isOn = value }
    }

    /// Te has ido de Plus: la pestaña y la bienvenida se quitan ya, y lo que estuviera en camino deja de contar.
    func leave(_ id: UUID?) {
        guard let id else { return }
        asking += 1
        welcome = false
        set(false, for: id)
    }

    /// Comidas que se están rehaciendo tras guardar tus datos en Ajustes: Nutrición lo enseña y se actualiza al acabar.
    @Published private(set) var regenerating = false
    @Published private(set) var regenerationFailed = false

    /// Rehace macros y comidas con lo que acabas de guardar (la web lo hace igual). Sigue aunque cambies de pantalla.
    func regenerateMeals(for id: UUID) {
        guard !regenerating else { return }
        regenerating = true; regenerationFailed = false
        Task {
            struct Body: Encodable { let regenerate_meals = true }
            struct Result: Decodable { let meals_updated: Bool?; let reason: String? }
            let result: Result? = try? await Backend.client.functions.invoke("sync-nutrition-macros", options: FunctionInvokeOptions(body: Body()))
            regenerationFailed = result?.meals_updated != true && result?.reason != "no_access"
            regenerating = false
            // También sin comidas nuevas: los macros pueden haber cambiado.
            NotificationCenter.default.post(name: .refreshSection, object: nil)
        }
    }

    /// La campaña gratuita abre Nutrición a todos sin ser Plus: ahí no se celebra.
    private func celebrate(_ id: UUID) async {
        let campaign: Bool? = try? await Backend.client.rpc("get_free_campaign").execute().value
        guard campaign != true else { arriving = false; return }
        // Deja que se cierre la pantalla de Plus.
        try? await Task.sleep(for: .milliseconds(600))
        // Se confirma otra vez: a quien acaba de irse de Plus nunca se le da la bienvenida.
        guard await ask(id) != false else { arriving = false; await refresh(id); return }
        if id == userId, isOn { welcome = true } else { arriving = false }
    }

    /// Tras comprar, Apple avisa al servidor y este activa Plus: se pregunta unos segundos hasta verlo.
    func waitForActivation(_ id: UUID?) async -> Bool {
        for _ in 0..<12 {
            await refresh(id)
            if isOn { return true }
            try? await Task.sleep(for: .seconds(2))
        }
        return false
    }

    /// Cada pregunta anula a la anterior: una respuesta vieja que llega tarde no quita ni pone la pestaña.
    private var asking = 0
    /// El único que decide si hay Plus. Sin red no cambia nada, y antes de quitar la pestaña se pregunta dos veces.
    func refresh(_ id: UUID?) async {
        use(id)
        guard let id else { return }
        asking += 1
        let turn = asking
        guard var value = await ask(id), turn == asking else { return }
        if !value, isOn {
            try? await Task.sleep(for: .seconds(1.5))
            guard let again = await ask(id), turn == asking else { return }
            value = again
        }
        set(value, for: id)
    }

    private func ask(_ id: UUID) async -> Bool? {
        struct Params: Encodable { let _user_id: UUID }
        return try? await Backend.client.rpc("has_active_nutrition_access", params: Params(_user_id: id)).execute().value
    }
}

/// Bienvenida a Plus (`PlusWelcome` en la web): el candado se abre, Nutrición entra en tu barra y aparece todo lo
/// que has desbloqueado. Oscura en los dos modos. Con «reducir movimiento» sale todo de una vez, sin confeti.
struct PlusWelcome: View {
    let onNutrition: () -> Void
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var ring: CGFloat = 0
    /// 0 candado · 1 abierto · 2 titular · 3 Nutrición en la barra · 4… cada ventaja · última, los botones.
    @State private var step = 0

    static let title = "Has desbloqueado Plus"
    static let menuNote = "Nuevo en tu menú: Nutrición"
    /// Lo que incluye de verdad (los mismos textos en la web).
    static let perks: [(symbol: String, title: String, detail: String)] = [
        ("fork.knife", "Nutrición", "Tus comidas de cada día, solo con lo que te gusta"),
        ("figure.stand", "Escáner completo y sin límite", "Tu físico a fondo y un plan listo para aplicar"),
        ("arrow.up.right", "Progresión de cargas", "Cuánto peso subir, según tus registros"),
        ("person.2.fill", "Ranking con amigos", "Quién entrena más y quién gana en cada músculo"),
    ]
    private var tabs: [AppSection] { AppSection.withNutrition(AppSection.userTabs, step >= 3) }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            .safeAreaInset(edge: .bottom, spacing: 8) { buttons }
            .frame(maxWidth: 480)
            if step >= 1 { CelebrationConfetti().ignoresSafeArea() }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityAddTraits(.isModal)
        .task { await play() }
    }

    private var content: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 8)
            // El candado se abre y, en su sitio, la pantera y la tortuga chocan la mano.
            ZStack {
                if step >= 2 { Mascot(name: "choca", size: CGSize(width: 168, height: 160)) } else { lock.transition(.scale(scale: 1.04).combined(with: .opacity)) }
            }
            .frame(height: 160)
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(Self.title).font(.figure(size: 28, relativeTo: .largeTitle)).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
                Text(Self.menuNote).font(.apBody).foregroundStyle(Palette.muted)
            }
            .modifier(Reveal(on: step >= 2))

            // Tu barra de verdad: Nutrición entra en su sitio, entre Entreno y Progreso.
            MiniTabBar(tabs: tabs, active: .nutrition, bounce: step >= 4)
            .modifier(Reveal(on: step >= 2))
            .accessibilityHidden(true)

            PlusPerkList(shown: step - 3)
            .modifier(Reveal(on: step >= 4))

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.bottom, 8)
    }

    /// Siempre a la vista, fuera de lo que se desplaza: con una ventaja más, «Ahora no» se salía por abajo.
    private var buttons: some View {
        VStack(spacing: 4) {
            Button("Ver Nutrición") { Haptics.tap(); onNutrition() }.buttonStyle(.pill)
            Button { Haptics.tap(); onClose() } label: {
                Text("Ahora no").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .modifier(Reveal(on: step >= last))
        .allowsHitTesting(step >= last)
    }

    private var lock: some View {
        ZStack {
            Circle().stroke(Palette.foreground.opacity(0.12), lineWidth: 5)
            Circle().trim(from: 0, to: ring).stroke(Palette.brandGold, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
            Circle().fill(Palette.brandGold).padding(10).scaleEffect(step >= 1 ? 1 : 0.4).opacity(step >= 1 ? 1 : 0)
            Image(systemName: step >= 1 ? "lock.open.fill" : "lock.fill").font(.system(size: 34, weight: .semibold))
                .foregroundStyle(step >= 1 ? Palette.onGold : Palette.foreground)
                .contentTransition(.symbolEffect(.replace))
        }
        .frame(width: 104, height: 104)
    }

    private var last: Int { 4 + Self.perks.count }

    private func play() async {
        if reduceMotion {
            ring = 1; step = last; Haptics.success(); titleFocused = true
            return
        }
        withAnimation(.easeInOut(duration: 0.8)) { ring = 1 }
        try? await Task.sleep(for: .milliseconds(850))
        Haptics.success()
        withAnimation(.smooth(duration: 0.45)) { step = 1 }
        try? await Task.sleep(for: .milliseconds(550))
        withAnimation(.smooth(duration: 0.45)) { step = 2 }
        titleFocused = true
        try? await Task.sleep(for: .milliseconds(750))
        Haptics.tap()
        withAnimation(.smooth(duration: 0.5)) { step = 3 }
        try? await Task.sleep(for: .milliseconds(600))
        for next in 4...last {
            withAnimation(.smooth(duration: 0.4)) { step = next }
            try? await Task.sleep(for: .milliseconds(170))
        }
    }

    /// Cada bloque sube un poco y aparece; ocupa su sitio desde el principio para que nada salte.
    private struct Reveal: ViewModifier {
        let on: Bool
        func body(content: Content) -> some View {
            content.opacity(on ? 1 : 0).offset(y: on ? 0 : 14).accessibilityHidden(!on)
        }
    }
}

/// La barra de pestañas en pequeño, para enseñar dónde ha entrado Nutrición (bienvenida a Plus).
private struct MiniTabBar: View {
    let tabs: [AppSection]
    let active: AppSection
    var bounce = false
    @Namespace private var lens

    var body: some View {
        HStack(spacing: 4) {
            ForEach(tabs) { tab in
                let on = tab == active
                VStack(spacing: 4) {
                    Image(tab.navIcon ?? "nav-hoy").resizable().scaledToFit().frame(width: 22, height: 22)
                        .symbolEffect(.bounce, value: on && bounce)
                    Text(tab.tabTitle).font(.system(size: 10, weight: .semibold)).lineLimit(1).fixedSize()
                }
                .foregroundStyle(on ? Palette.foreground : Palette.muted)
                .frame(width: 60, height: 50)
                .background { if on { Capsule().fill(Palette.foreground.opacity(0.12)).matchedGeometryEffect(id: "lens", in: lens) } }
                .transition(.scale(scale: 0.2).combined(with: .opacity))
            }
        }
        .padding(6)
        .background(Capsule().fill(Palette.card))
    }
}

/// Abre el recorrido por la app: solo, la primera vez que entra una cuenta nueva, desde el chat o desde Ajustes en una cuenta admin.
@MainActor final class AppTourState: ObservableObject {
    static let shared = AppTourState()
    @Published var open = false
    /// Con la campaña gratuita no se vende Plus.
    @Published private(set) var campaign = false
    /// Los amigos solo se enseñan si el servidor ya los tiene.
    @Published private(set) var friends = false

    /// Lo que mide la pantalla y sus márgenes seguros.
    var screen: (height: CGFloat, top: CGFloat, bottom: CGFloat) {
        #if os(iOS)
        let window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        return (window?.bounds.height ?? 850, window?.safeAreaInsets.top ?? 59, window?.safeAreaInsets.bottom ?? 34)
        #else
        return (NSApp.keyWindow?.contentLayoutRect.height ?? 800, 0, 0)
        #endif
    }

    /// Se ha abierto solo, en una cuenta nueva: ya conoce a la pantera del cuestionario y no se vuelve a presentar.
    private(set) var fresh = false

    /// Solo estos pasos: los ha pedido el chat de la pantera.
    private(set) var steps: [HelpStep]?

    /// Dónde te deja al acabar.
    private(set) var returnTo: AppSection = .home

    func show(fresh: Bool = false, steps: [HelpStep]? = nil, returnTo: AppSection = .home) {
        self.returnTo = returnTo
        self.fresh = fresh
        self.steps = steps
        open = true
        Task { let name: String? = try? await Backend.client.rpc("my_username").execute().value; friends = name != nil }
        Task { campaign = (try? await Backend.client.rpc("get_free_campaign").execute().value) ?? false }
    }

    /// Cuentas de menos de una semana que aún no lo han visto en este aparato: a quien ya usa la app no se le repite.
    func openIfNew(_ id: UUID?, createdAt: Date?) {
        guard let id, let createdAt, Date().timeIntervalSince(createdAt) < 7 * 86_400 else { return }
        let key = "tour-seen.\(id.uuidString.lowercased())"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        Task {
            // Un momento para que Hoy se pinte: el recorrido va encima.
            try? await Task.sleep(for: .milliseconds(1200))
            UserDefaults.standard.set(true, forKey: key)
            show(fresh: true)
        }
    }
}

/// Recorrido por la app (`AppTour` en la web), sobre las pantallas de verdad: la pantera dice qué tocar, lo tocas tú (se
/// ilumina), te felicita y sigue sola con lo siguiente. Nada se guarda.
/// Al final, Plus con la compra ahí mismo.
struct AppTour: View {
    /// Con Plus activo (o en campaña) no se ofrece.
    let offersPlus: Bool
    let onShow: (AppSection) -> Void
    let onClose: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @AccessibilityFocusState private var titleFocused: Bool
    @State private var index = 0
    @State private var forward = true
    @ObservedObject private var tour = AppTourState.shared
    @StateObject private var demo = TourDemo()
    /// Lo que te toca pulsar ahora, y dónde está.
    @State private var awaiting: String?
    @State private var spot: CGRect?
    /// Has tocado fuera: el foco da un toque de atención.
    @State private var missed = 0
    /// Paso hecho: la pantera te felicita.
    @State private var done = false
    /// Has tocado la pantalla mientras hablaba: que acabe ya.
    @State private var hurry = false
    @State private var swipedBack = false
    /// La tortuga ya ha contestado.
    @State private var replied = false
    /// Ya lo han contado: se encogen y dejan ver la pantalla entera.
    @State private var small = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    /// En el entreno y al terminarlo lo importante está abajo (series, descanso, compartir, aplicar): las mascotas se ponen arriba.
    private var atTop: Bool { page.scene == .workout || page.scene == .summary || page.scene == .template }
    /// Donde se ve bien un control, sin barras ni mascotas encima.
    private var visible: ClosedRange<CGFloat> {
        let s = tour.screen
        return atTop ? (s.top + 130)...(s.height - s.bottom - 130) : (s.top + 80)...(s.height - s.bottom - (page.scene == .app ? 175 : 115))
    }
    @State private var acting: Task<Void, Never>?

    /// Lo que se ve: la app tal cual (`app`) o una de sus pantallas de verdad con datos de ejemplo.
    enum Scene: Hashable { case hello, app, workout, summary, editor, template, picker, library, scan, result, streak, achievements, friends, account, settings(SettingsPage) }
    struct Page {
        let section: AppSection; let scene: Scene; let panther: String; let turtle: String; let ask: String; let title: String; var detail: String
        /// Lo que contesta la tortuga cuando ya lo ha hecho.
        let reply: String
        /// Lo que tocas tú en este paso, en orden (`TourBus`).
        var taps: [String] = []
        /// Solo para quien ya tiene Nutrición, o si los amigos están disponibles.
        var nutrition = false
        var friends = false
        /// Da paso a la oferta: solo para quien aún no tiene Plus.
        var plus = false
    }
    static let allPages: [Page] = [
        Page(section: .home, scene: .hello, panther: "pantera-alto", turtle: "tortuga-selfie", ask: "¡Hola! Yo soy la tortuga.",
             title: "¡Ey! Soy la pantera", detail: "Te enseño la app entera. Yo te digo qué tocar y lo haces tú.", reply: "¿Empezamos ya?"),
        Page(section: .home, scene: .app, panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y esta rutina de dónde sale?",
             title: "Esta rutina es tuya", detail: "Te la hice con lo que me contaste al empezar: tu objetivo, tus días y tu material.", reply: "¡Ah, por eso preguntabas!"),
        Page(section: .home, scene: .app, panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Hago lo mismo todos los días?",
             title: "Cada día, un entreno", detail: "Esta tarjeta es la de hoy. Deslízala y ves la del día siguiente.", reply: "¡Mañana toca otra cosa!", taps: ["day"]),
        Page(section: .home, scene: .app, panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Y estos números de arriba?",
             title: "Es tu semana", detail: "Relleno, ya entrenaste. Gris, te toca. Sin color, descansas.", reply: "Vale, vuelvo a hoy.", taps: ["today"]),
        Page(section: .home, scene: .app, panther: "pantera-movil", turtle: "tortuga-press-arriba", ask: "¿Y para entrenar?",
             title: "Empieza por aquí", detail: "Cuando vayas a entrenar, pulsa «Empezar». Yo te voy guiando.", reply: "¡Ah, qué fácil!", taps: ["start"]),
        Page(section: .home, scene: .workout, panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "La última vez levanté 60…",
             title: "Pon tus kilos", detail: "Toca el número y cámbialo por lo que levantas hoy.", reply: "62,5. Madre mía…", taps: ["kg0"]),
        Page(section: .home, scene: .workout, panther: "pantera-senala", turtle: "tortuga-duda", ask: "¡Hecho! ¿Y ahora?",
             title: "Marca la serie", detail: "Cuando la termines, toca su casilla. El descanso empieza solo.", reply: "Uf… qué bien me viene.", taps: ["check0"]),
        Page(section: .home, scene: .workout, panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Cuánto descanso?",
             title: "Descansa lo que te haga falta", detail: "El tiempo baja solo y te aviso al acabar. Con «+15» te das más.", reply: "¡Quince segundos más!", taps: ["rest"]),
        Page(section: .home, scene: .workout, panther: "pantera-anima", turtle: "tortuga-press-arriba", ask: "¡Quiero hacer otra!",
             title: "¿Una más?", detail: "Añade las series que quieras con este botón.", reply: "¡Una más y me voy!", taps: ["addSet"]),
        Page(section: .home, scene: .workout, panther: "pantera-explica", turtle: "tortuga-duda", ask: "La primera es de calentar",
             title: "Di qué tipo de serie es", detail: "Toca su número: calentamiento, al fallo o bajando peso. Las de calentar no cuentan.", reply: "Esa no cuenta. ¡Bien!", taps: ["num1", "kind-warmup"]),
        Page(section: .home, scene: .summary, panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Todo esto lo he movido yo?",
             title: "¡Más de 5.000 kilos!", detail: "Al terminar ves lo que has hecho y lo puedes compartir.", reply: "¡Esto se lo mando a mi madre!"),
        Page(section: .home, scene: .streak, panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Y si vengo todas las semanas?",
             title: "Esa es tu racha", detail: "Suma una semana cada vez que cumples. Dentro está el calendario con todos tus entrenos.", reply: "¡No la pienso perder!"),
        Page(section: .train, scene: .app, panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "¿Dónde veo la semana entera?",
             title: "Aquí están tus rutinas", detail: "La de arriba es la de esta semana. Tócala, ves todos sus días y empiezas el que quieras.", reply: "Hoy hago el de piernas. O no."),
        Page(section: .train, scene: .app, panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Y si no me gusta un ejercicio?",
             title: "Cámbialo cuando quieras", detail: "En los tres puntos, «Editar mi semana»: ejercicios, series, descansos y días.", reply: "¡Fuera las sentadillas!"),
        Page(section: .train, scene: .app, panther: "pantera-alto", turtle: "tortuga-press-arriba", ask: "¿Y si hoy voy a mi aire?",
             title: "Entrena sin rutina", detail: "También en los tres puntos. Vas eligiendo ejercicios y se guarda igual.", reply: "¡Hoy mando yo!"),
        Page(section: .train, scene: .editor, panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Puedo hacer una mía?",
             title: "Crea la tuya", detail: "Con el «+» haces una rutina nueva. Luego la pones en tu semana o la publicas.", reply: "Pecho y espalda. Suena bien.", taps: ["addSession"]),
        Page(section: .train, scene: .editor, panther: "pantera-explica", turtle: "tortuga-press-arriba", ask: "¿Y qué ejercicios pongo?",
             title: "Mete tus ejercicios", detail: "Elige los que te gusten. Cada uno te enseña cómo se hace.", reply: "Press banca. ¡Toma!", taps: ["addExercise"]),
        Page(section: .train, scene: .app, panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Y si me da pereza pensar?",
             title: "Usa una ya hecha", detail: "En Comunidad hay rutinas listas, nuestras y de otra gente.", reply: "¡Cuántas hay!", taps: ["trainTab"]),
        Page(section: .train, scene: .template, panther: "pantera-senala", turtle: "tortuga-salta", ask: "¡Me gusta esta!",
             title: "Ponla en tu semana", detail: "Con un toque ya es tu rutina.", reply: "Apuntada.", taps: ["apply"]),
        Page(section: .train, scene: .library, panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y si no sé hacer un ejercicio?",
             title: "Míralo aquí", detail: "Todos los ejercicios: cómo se hacen y qué músculos trabajan.", reply: "¡Así que era así!"),
        Page(section: .scan, scene: .app, panther: "pantera-senala", turtle: "tortuga-selfie", ask: "¡Hay que escanearse, no se piensa!",
             title: "Hazte una foto", detail: "El escáner mira tu cuerpo y te dice qué mejorar. Tus fotos son privadas.", reply: "¡Allá voy!", taps: ["scanStart"]),
        Page(section: .scan, scene: .result, panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Y qué me dice?",
             title: "Te pone nota", detail: "Del 0 al 10, y dos cosas que mejorar.", reply: "¡Y sin estudiar!", plus: true),
        Page(section: .scan, scene: .result, panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Y qué me dice?",
             title: "Tu físico, a fondo", detail: "Tu nota y cada músculo. Con «Aplicar todo» ajusta tu rutina y tus comidas.", reply: "¡Y sin estudiar!", nutrition: true),
        Page(section: .scan, scene: .app, panther: "pantera-movil", turtle: "tortuga-selfie", ask: "¿Y dentro de un mes?",
             title: "Compara tus fotos", detail: "Repite la foto cada mes. Se guardan aquí y puedes ver dos juntas.", reply: "¡Ese soy yo!"),
        Page(section: .progress, scene: .app, panther: "pantera-anima", turtle: "tortuga-salta", ask: "¿Se me nota ya?",
             title: "Tus músculos suben de nivel", detail: "Cuanto más entrenas uno, más sube. Aquí ves cuáles van por detrás.", reply: "¡Mira cómo sube!"),
        Page(section: .progress, scene: .app, panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¿Cuál ha sido mi mejor día?",
             title: "Tus mejores marcas", detail: "Lo máximo que has hecho en cada ejercicio, con su gráfica. Se guarda solo.", reply: "¡Ese disco es mío!"),
        Page(section: .progress, scene: .achievements, panther: "pantera-alto", turtle: "tortuga-salta", ask: "¿Me dais una medalla?",
             title: "Tus logros", detail: "Ganas uno al entrenar más días, mover más kilos o mantener la racha.", reply: "¡Me la cuelgo ya!"),
        Page(section: .progress, scene: .friends, panther: "pantera-explica", turtle: "tortuga-duda", ask: "Mi primo dice que entrena más",
             title: "Invítale y lo vemos", detail: "Aquí están tus amigos y tus grupos. Entras siempre con el icono de las dos personas, arriba.", reply: "¡Se va a enterar!", friends: true),
        Page(section: .home, scene: .settings(.entreno), panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Y si se me olvida venir?",
             title: "Yo te aviso", detail: "Te digo cuándo entrenar y cuándo parar. En Ajustes eliges qué más te llega.", reply: "Vale. Tú mandas."),
        Page(section: .home, scene: .account, panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Y si cambio de objetivo?",
             title: "Todo se cambia en Ajustes", detail: "Se abre tocando tu foto, arriba. Tu objetivo, tus días y tus avisos están ahí.", reply: "Lo apunto. Bueno, no hace falta."),
        Page(section: .nutrition, scene: .app, panther: "pantera-senala", turtle: "tortuga-duda", ask: "¿Y esta rueda qué es?",
             title: "Tu día en una rueda", detail: "Son las calorías que te tocan hoy por tu peso y tu objetivo. Al lado, tu proteína, tus hidratos y tus grasas.", reply: "¡Quiero llenarla!", nutrition: true),
        Page(section: .nutrition, scene: .app, panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y hoy qué como?",
             title: "Esto te toca hoy", detail: "Tus comidas del día, hechas solo con lo que te gusta y sin tus alergias. Juntas suman lo de la rueda.", reply: "¡Qué hambre!", nutrition: true),
        Page(section: .nutrition, scene: .app, panther: "pantera-movil", turtle: "tortuga-duda", ask: "¿Y cuánto me pongo?",
             title: "Qué lleva cada una", detail: "Toca una comida y ves sus ingredientes, con los gramos de cada uno.", reply: "¡Ah, así no peso a ojo!", taps: ["meal"], nutrition: true),
        Page(section: .nutrition, scene: .app, panther: "pantera-senala", turtle: "tortuga-salta", ask: "¡Ya me la he comido!",
             title: "Márcala al comerla", detail: "Toca su casilla y la rueda se llena con lo que llevas.", reply: "¡Mira cómo sube!", taps: ["mealCheck"], nutrition: true),
        Page(section: .nutrition, scene: .app, panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y si no me gusta?",
             title: "Cambia tus comidas", detail: "En los tres puntos eliges cuántas haces al día, qué te gusta y tus alergias. Y te las hago nuevas.", reply: "¡Sin brócoli, por favor!", taps: ["mealMenu"], nutrition: true),
        Page(section: .home, scene: .workout, panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¿Y cuánto levanto mañana?",
             title: "Los kilos los pongo yo", detail: "Miro lo que has hecho y te digo cuánto levantar la próxima vez.", reply: "¡Tú mandas!", nutrition: true),
        Page(section: .home, scene: .app, panther: "pantera-alto", turtle: "tortuga-duda", ask: "¿Y si luego se me olvida todo?",
             title: "Pregúntame lo que quieras", detail: "Estoy siempre en la interrogación, arriba. Te digo si se puede y te lo enseño.", reply: "¡Te voy a freír a preguntas!", taps: ["help"]),
        Page(section: .home, scene: .app, panther: "pantera-alto", turtle: "tortuga-salta", ask: "¿Y todo esto cuánto cuesta?",
             title: "Hasta aquí, todo gratis", detail: "Tu rutina, tus registros, el escáner básico y tu progreso. Ahora, lo que añade Plus.", reply: "¡A ver, a ver!", plus: true),
        Page(section: .nutrition, scene: .app, panther: "pantera-explica", turtle: "tortuga-duda", ask: "¿Y si quiero saber qué comer?",
             title: "Eso te lo da Plus", detail: "Te digo qué comer cada día, solo con lo que te gusta.", reply: "¡Eso me interesa!", plus: true),
        Page(section: .scan, scene: .result, panther: "pantera-senala", turtle: "tortuga-selfie", ask: "¿Y qué músculo me falta?",
             title: "El escáner, a fondo", detail: "Con Plus lo ves músculo a músculo y ajusta tu rutina y tus comidas.", reply: "¡Espalda, voy a por ti!", plus: true),
        Page(section: .home, scene: .workout, panther: "pantera-senala", turtle: "tortuga-press-arriba", ask: "¿Y cuánto levanto mañana?",
             title: "También te lo digo", detail: "Con Plus miro lo que has hecho y te pongo los kilos que tocan.", reply: "¡Entonces lo quiero!", plus: true),
    ]
    /// Lo que hay que tocar en cada paso, dicho en corto (`TOUR_HINTS` en la web).
    static let hints: [String: String] = ["day": "Desliza la tarjeta", "today": "Toca el día de hoy", "streak": "Toca la llama", "start": "Toca «Empezar»", "kg0": "Toca el 60", "check0": "Toca la casilla", "help": "Toca la interrogación", "rest": "Toca el descanso", "num1": "Toca el 2", "kind-warmup": "Toca «Calentamiento»", "addSet": "Toca «Añadir serie»", "addSession": "Toca «Añadir la primera sesión»", "newRoutine": "Toca el «+»", "addExercise": "Toca «Añadir ejercicios»", "trainTab": "Toca «Comunidad»", "apply": "Toca «Poner en mi semana»", "scanStart": "Toca el botón de escanear", "meal": "Toca la primera comida", "mealCheck": "Toca su casilla", "mealMenu": "Toca los tres puntos"]
    /// Lo que dice la pantera cuando lo haces (`TOUR_PRAISE`).
    static let praise = ["¡Muy bien!", "¡Eso es!", "¡Así se hace!", "¡Perfecto!"]
    /// Lo principal, para quien entra por primera vez (`TOUR_CORE`); el resto se le pregunta a la pantera.
    static let core: Set<String> = ["¡Ey! Soy la pantera", "Esta rutina es tuya", "Cada día, un entreno", "Empieza por aquí", "Pon tus kilos", "Marca la serie", "Aquí están tus rutinas", "Hazte una foto", "Tus músculos suben de nivel", "Esto te toca hoy", "Pregúntame lo que quieras", "Hasta aquí, todo gratis", "Eso te lo da Plus"]
    /// Recién activado Plus, «Ver Nutrición» la enseña (`NUTRITION_TOUR` en la web).
    static let nutrition = ["Tu día en una rueda", "Esto te toca hoy", "Qué lleva cada una", "Márcala al comerla", "Cambia tus comidas"].map { HelpStep(title: $0) }
    static let freshTitle = "¡Esta es tu app!"
    static let freshDetail = "Tu rutina ya está hecha con tus respuestas. ¿Entrenamos o te enseño la app antes?"
    private var fresh: Bool { tour.fresh && page.scene == .hello }
    static let plusTitle = "¡De 60 a 62,5!"
    static let plusAsk = "¡Lo quiero todo!"
    static let plusDetail = "Con Plus subes tú también. Pruébalo 7 días gratis."
    private var pages: [Page] {
        let all = Self.allPages.filter { (!$0.nutrition || !offersPlus) && (!$0.friends || tour.friends) && (!$0.plus || offersPlus) }
        // Lo que ha pedido el chat, en su orden y con las palabras que ha elegido para ti.
        // Se busca en todas: «amigos» se sabe un momento después de abrir, y sin ningún paso la app se cerraba.
        if let steps = tour.steps {
            let asked: [Page] = steps.compactMap { step in
                guard var page = (all + Self.allPages).first(where: { $0.title == step.title }) else { return nil }
                // En Amigos ya estás dentro: «toca arriba» no tendría nada que tocar.
                if let say = step.say, !say.isEmpty, !page.friends { page.detail = say }
                return page
            }
            return asked.isEmpty ? all : asked
        }
        return tour.fresh ? all.filter { Self.core.contains($0.title) } : all
    }
    private var count: Int { pages.count + (offersPlus && tour.steps == nil ? 1 : 0) }
    private var onPlus: Bool { index >= pages.count }
    private var page: Page { pages[min(index, pages.count - 1)] }

    var body: some View {
        ZStack(alignment: .bottom) {
            if onPlus {
                plus.transition(.opacity)
            } else {
                Color.black.opacity(0.001).ignoresSafeArea()
                if page.scene != .app {
                    TourScene(scene: page.scene, demo: demo)
                        .environment(\.tourDemo, true)
                        .environment(\.colorScheme, page.scene == .hello ? .dark : scheme)
                        .background(Color.black.ignoresSafeArea())
                        .allowsHitTesting(false).accessibilityHidden(true)
                        .id(page.scene).transition(.opacity)
                }
                if let spot { TourSpot(frame: spot, missed: missed).ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true).transition(.opacity) }
                // Los toques son tuyos: aquí se mira si has dado donde toca.
                Color.clear.contentShape(Rectangle()).ignoresSafeArea()
                    .onTapGesture(coordinateSpace: .global) { touch($0) }.accessibilityHidden(true)
                card
                    // La barra de pestañas se queda a la vista.
                    .padding(.bottom, page.scene == .app && !atTop ? 62 : 0)
                    .frame(maxHeight: .infinity, alignment: atTop ? .top : .bottom)
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityAddTraits(.isModal)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { value in
            guard !onPlus, abs(value.translation.width) > abs(value.translation.height) else { return }
            // «Desliza la tarjeta»: el gesto es tuyo, no pasa de paso.
            if awaiting == "day" { swipedBack = value.translation.width > 0; awaiting = nil; return }
            if value.translation.width < -50 { next() } else if value.translation.width > 50, index > 0 { go(index - 1) }
        })
        .onAppear {
            demo.prepare(page); onShow(page.section); titleFocused = true; act()
        }
        .onDisappear { acting?.cancel(); TourLift.shared.app = 0; TourLift.shared.demo = 0 }
    }

    private func next() { if index >= count - 1 { close() } else { go(index + 1) } }

    private func close() { onClose() }

    /// La app cambia de pestaña tal cual; los que se mueven son la pantera y la tortuga.
    private func go(_ to: Int) {
        forward = to > index
        Haptics.selection()
        acting?.cancel(); awaiting = nil; spot = nil; done = false; hurry = false; replied = false; small = false
        withAnimation(.easeInOut(duration: 0.3)) { TourLift.shared.app = 0 }
        // La misma pantalla sigue por donde iba; una nueva empieza arriba.
        if to >= pages.count || onPlus || pages[to].scene != page.scene { TourLift.shared.demo = 0 }
        if to < pages.count { demo.prepare(pages[to]); onShow(pages[to].section) }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { index = to }
        titleFocused = true
        act()
    }

    private func scroll(by delta: CGFloat) {
        withAnimation(.easeInOut(duration: 0.45)) {
            if page.scene == .app { TourLift.shared.app = max(0, TourLift.shared.app + delta) } else { TourLift.shared.demo = max(0, TourLift.shared.demo + delta) }
        }
    }

    /// Zona que se pulsa: el control o, en el selector de Entreno, su mitad de «Comunidad».
    private func target(_ id: String) -> CGRect? {
        if let live = TourBus.anchors[id]?() { return live }
        guard let frame = TourBus.frames[id] else { return nil }
        return id == "trainTab" ? CGRect(x: frame.midX, y: frame.minY, width: frame.width / 2, height: frame.height) : frame
    }

    /// Tu toque: si das donde toca, cuenta; si no, el foco avisa.
    private func touch(_ point: CGPoint) {
        guard let id = awaiting, let frame = target(id) else { hurry = true; return }
        // La tarjeta se desliza, no se toca (con VoiceOver o en el Mac sí vale un clic).
        #if os(iOS)
        if id == "day" { Haptics.warning(); missed += 1; return }
        #endif
        if frame.insetBy(dx: min(0, (frame.width - 56) / 2) - 8, dy: min(0, (frame.height - 56) / 2) - 8).contains(point) { awaiting = nil } else { Haptics.warning(); missed += 1 }
    }

    /// Un paso: la pantera lo cuenta, se aparta, se ilumina lo que toca y espera a que lo pulses tú.
    private func act() {
        guard !onPlus else { return }
        let page = page
        acting = Task {
            if page.title == "Aquí están tus rutinas" { TourBus.taps.send("train.routines") }
            // Hoy, siempre por el día de hoy (salvo al volver a él, que lo tocas tú).
            if page.section == .home, page.scene == .app, page.taps != ["today"] { TourBus.taps.send("today") }
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            // En el entreno, la tabla de series a la vista desde el principio.
            if page.scene == .workout, let table = TourBus.frames["check2"] ?? TourBus.frames["kg0"], !visible.contains(table.maxY + 60) { scroll(by: table.maxY + 60 - visible.upperBound) }
            for _ in 0..<(12 + (page.title.count + page.detail.count) / 3) where !hurry {
                guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
            }
            guard page.scene != .hello, !voiceOver else { withAnimation(.smooth(duration: 0.35)) { replied = true }; return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { small = true }
            guard (try? await Task.sleep(for: .milliseconds(400))) != nil, !page.taps.isEmpty else { return }
            for id in page.taps {
                for _ in 0..<20 where target(id) == nil {
                    guard (try? await Task.sleep(for: .milliseconds(150))) != nil else { return }
                }
                // Lo que queda fuera de la vista se acerca solo.
                if let frame = target(id), id != "apply", id != "trainTab", id != "help", !visible.contains(frame.midY) {
                    scroll(by: frame.midY - (visible.lowerBound + visible.upperBound) / 2)
                    guard (try? await Task.sleep(for: .milliseconds(550))) != nil else { return }
                }
                // Hoy no hay nada que pulsar (semana hecha, sin conexión): se cuenta y se sigue con la flecha.
                guard target(id) != nil else { return }
                if let frame = target(id) {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { spot = frame; awaiting = id }
                    while awaiting == id {
                        guard (try? await Task.sleep(for: .milliseconds(80))) != nil else { return }
                        // La pantalla puede moverse (una foto que llega): el foco la sigue.
                        if let now = target(id), now != spot { spot = now }
                    }
                }
                Haptics.success()
                withAnimation(.easeOut(duration: 0.25)) { spot = nil }
                demo.tap(id)
                TourBus.taps.send(id == "trainTab" ? "train.community" : id == "day" && swipedBack ? "day.back" : id)
                guard (try? await Task.sleep(for: .milliseconds(350))) != nil else { return }
            }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { done = true }
            A11y.announce(Self.praise[index % Self.praise.count])
            // Un momento para ver lo que ha pasado y, sola, lo siguiente.
            guard (try? await Task.sleep(for: .milliseconds(1900))) != nil else { return }
            next()
        }
    }

    private var card: some View {
        ComicCard(panther: page.panther, turtle: page.turtle, ask: replied ? page.reply : page.ask, title: fresh ? Self.freshTitle : page.title, detail: fresh ? Self.freshDetail : page.detail, hello: page.scene == .hello, index: index, count: count,
                  forward: forward, last: tour.steps == nil ? "Empezar" : "Listo", hint: awaiting.flatMap { Self.hints[$0] } ?? page.title, praise: done ? Self.praise[index % Self.praise.count] : nil, reply: page.reply, small: small, onStart: fresh ? { close(); NotificationCenter.default.post(name: .startTodayWorkout, object: nil) } : nil,
                  onExpand: { withAnimation(.smooth(duration: 0.4)) { small = false } }, onSkip: close, onNext: next)
    }

    private var dots: some View { StepDots(index: index, count: count) }

    private var plus: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    dots
                    Spacer()
                    Button { Haptics.tap(); close() } label: {
                        Text("Seguir gratis").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                ViewThatFits(in: .vertical) {
                    plusContent
                    ScrollView { plusContent }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 12)
            .frame(maxWidth: 520)
        }
    }

    private var plusContent: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            Mascot(name: "choca", size: CGSize(width: 200, height: 170), delay: 0.1)
                .overlay(alignment: .topTrailing) { SpeechBubble(text: Self.plusAsk).offset(x: 62, y: -4) }
            VStack(spacing: 6) {
                Text(Self.plusTitle).font(.figure(size: 28, relativeTo: .largeTitle)).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
                Text(Self.plusDetail).font(.apBody).foregroundStyle(Palette.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            PlusPerkList()
            Spacer(minLength: 8)
            PlusPurchase(onActive: close)
        }
        .frame(maxWidth: .infinity)
    }
}

/// La ficha de cómic del recorrido: la tortuga pregunta, la pantera responde y abajo se avanza.
struct ComicCard: View {
    let panther: String; let turtle: String; let ask: String; let title: String; let detail: String
    /// Saludo del principio: las dos en grande y la pantera habla primero.
    var hello = false
    let index: Int; let count: Int; let forward: Bool; let last: String
    /// Encogida: lo que tienes que tocar o, ya hecho, la felicitación (y lo que dice la tortuga).
    var hint = ""
    var praise: String?
    var reply = ""
    /// Encogidas: solo las dos y «Siguiente», para que se vea la pantalla. Tocando a la pantera lo repite.
    var small = false
    /// Cuenta nueva: entrenar ya, sin ver el recorrido (se puede pedir a la pantera).
    var onStart: (() -> Void)?
    var onExpand: () -> Void = {}
    let onSkip: () -> Void
    let onNext: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var titleFocused: Bool
    /// Letras que ya ha dicho la pantera: habla como en un cómic, y se mueve mientras lo hace.
    @State private var said = 0

    /// Lo dicho se ve; el resto guarda su sitio para que la ficha no cambie de tamaño.
    private func spoken(_ text: String, from start: Int) -> Text {
        let n = reduceMotion ? text.count : min(max(said - start, 0), text.count)
        return Text(text.prefix(n)) + Text(text.dropFirst(n)).foregroundColor(.clear)
    }

    private func speak() async {
        said = 0
        guard !reduceMotion else { return }
        let total = title.count + detail.count
        guard (try? await Task.sleep(for: .milliseconds(hello ? 450 : 750))) != nil else { return }
        while said < total {
            said = min(said + 2, total)
            guard (try? await Task.sleep(for: .milliseconds(28))) != nil else { return }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            mascots.padding(.bottom, hello ? 8 : 2)
            if !small { VStack(alignment: .leading, spacing: hello ? 14 : 8) {
                VStack(alignment: .leading, spacing: 4) {
                    spoken(title, from: 0).font(.figure(size: hello ? 28 : 21, relativeTo: .title2)).foregroundStyle(Palette.foreground)
                        .accessibilityLabel(title)
                        .accessibilityAddTraits(.isHeader).accessibilityFocused($titleFocused)
                    spoken(detail, from: title.count).font(hello ? .apBody : .apSubhead).foregroundStyle(Palette.muted).lineLimit(2...6).accessibilityLabel(detail)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(index)
                .task(id: index) { await speak() }
                if let onStart {
                    VStack(spacing: 6) {
                        Button("Empezar a entrenar") { Haptics.tap(); onStart() }.buttonStyle(.pill)
                        Button { onNext() } label: {
                            Text("Enséñame la app primero").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } else { HStack(spacing: 16) {
                    StepDots(index: index, count: count)
                    Spacer()
                    Button { Haptics.tap(); onSkip() } label: {
                        Text("Saltar").font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.muted)
                            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    nextButton
                } }
            }
            .padding(.horizontal, hello ? 20 : 18).padding(.vertical, hello ? 20 : 12)
            .background(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Palette.secondary))
            .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
            // La ficha es el bocadillo de la pantera: el pico sale hacia ella.
            .overlay(alignment: .topLeading) {
                Image(systemName: "arrowtriangle.up.fill").font(.system(size: 22)).foregroundStyle(Palette.secondary).offset(x: hello ? 74 : 42, y: -15)
            }
            .transition(.scale(scale: 0.96, anchor: .topLeading).combined(with: .opacity)) }
        }
        .frame(maxWidth: 480)
        .padding(.horizontal, hello ? 16 : 12)
        .padding(.bottom, hello ? 8 : 0)
        .onAppear { titleFocused = true }
        .onChange(of: index) { titleFocused = true }
    }

    /// Las dos mascotas, de pie sobre la ficha: cada una entra suave desde su lado en cada paso. En los pasos van pequeñas y el
    /// bocadillo de la tortuga a su lado, para dejar la pantalla entera a la app.
    private var mascots: some View {
        HStack(alignment: .bottom, spacing: 0) {
            Mascot(name: panther, size: hello ? CGSize(width: 220, height: 220) : small ? CGSize(width: 74, height: 72) : CGSize(width: 88, height: 84), delay: 0.05, from: -1, talking: said > 0 && said < title.count + detail.count)
                .id("p\(index)").transition(.asymmetric(insertion: .identity, removal: .opacity))
                .overlay { if small { Color.clear.contentShape(Rectangle()).onTapGesture { Haptics.tap(); onExpand() }.accessibilityLabel("Repetir la explicación").accessibilityAddTraits(.isButton) } }
            if small { bar } else { Spacer(minLength: hello ? -40 : 4) }
            if small { EmptyView() } else if hello {
                VStack(spacing: 6) { bubble; tortoise }
            } else {
                HStack(alignment: .center, spacing: 10) { bubble; tortoise }
            }
        }
        // Encogidas van en su propia barra, para que se distingan de la app.
        .background(alignment: .bottom) {
            if small { RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Palette.secondary).frame(height: 64).shadow(color: .black.opacity(0.45), radius: 14, y: 4).padding(.horizontal, -10).transition(.opacity) }
        }
        .padding(.horizontal, 10)
        .accessibilityElement(children: .contain)
    }
}

private extension ComicCard {
    /// La barra: qué tocar y, al hacerlo, «¡Muy bien!» con la tortuga celebrándolo.
    var bar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(praise ?? hint).font(.apHeadline).foregroundStyle(praise == nil ? Palette.foreground : Palette.brandGold).lineLimit(2).minimumScaleFactor(0.85)
                if praise != nil { Text(reply).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .id(praise ?? hint).transition(.opacity)
            if praise == nil { nextButton } else {
                Mascot(name: "tortuga-salta", size: CGSize(width: 62, height: 68), delay: 0, from: 1).transition(.opacity)
            }
        }
        .padding(.leading, 6).frame(height: 64)
    }
    var nextButton: some View {
        Button { onNext() } label: {
            Group {
                if small { Image(systemName: "arrow.right").font(.system(size: 17, weight: .bold)).frame(width: 46) }
                else { Text(index == count - 1 ? last : "Siguiente").font(.apSubhead.weight(.bold)).lineLimit(1).fixedSize().padding(.horizontal, 20) }
            }
            .foregroundStyle(Palette.onPrimary).frame(minHeight: 44).background(PillButtonStyle.shape.fill(Palette.foreground)).contentShape(PillButtonStyle.shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(index == count - 1 ? last : "Siguiente")
    }
    var bubble: some View {
        SpeechBubble(text: ask, beside: !hello).id("b\(index)\(ask)").transition(.asymmetric(insertion: .identity, removal: .opacity))
    }
    var tortoise: some View {
        Mascot(name: turtle, size: hello ? CGSize(width: 160, height: 170) : CGSize(width: 84, height: 80), delay: 0.16, from: 1)
            .id("t\(index)").transition(.asymmetric(insertion: .identity, removal: .opacity))
    }
}

/// Por dónde vas: una barra que se llena (con tantos pasos, los puntos no caben).
private struct StepDots: View {
    let index: Int
    let count: Int

    var body: some View {
        Capsule().fill(Palette.foreground.opacity(0.2)).frame(width: 84, height: 6)
            .overlay(alignment: .leading) { Capsule().fill(Palette.brandGold).frame(width: 84 * CGFloat(index + 1) / CGFloat(max(count, 1)), height: 6) }
            .accessibilityElement().accessibilityLabel("Paso \(index + 1) de \(count)")
    }
}

/// La pantera viva: el mismo dibujo, deformado por zonas en directo. Habla (abre y cierra la boca), parpadea y mueve
/// cabeza, mano y cola. Mismas medidas, movimiento y sombreado que `pantherRig.ts` en la web (lo vigila la prueba).
struct PantherRig {
    let size, eyes, mouth, neck, head, hand, tail, pivots: [Float]
    let wave: Double

    static let all: [String: PantherRig] = [
        "pantera-alto": PantherRig(size: [501, 658], eyes: [327, 95, 388, 118], mouth: [340, 153, 329, 198], neck: [322, 235, 34], head: [348, 95, 150, 160], hand: [125, 215, 215, 190], tail: [54, 560, 85, 110], pivots: [150, 365, 112, 648], wave: 1.5),
        "pantera-explica": PantherRig(size: [483, 657], eyes: [255, 88, 310, 113], mouth: [267, 140, 262, 167], neck: [250, 215, 32], head: [272, 88, 150, 150], hand: [70, 200, 95, 170], tail: [54, 560, 85, 110], pivots: [50, 350, 118, 648], wave: 1),
        "pantera-anima": PantherRig(size: [617, 613], eyes: [380, 90, 445, 111], mouth: [395, 147, 385, 200], neck: [375, 240, 38], head: [395, 95, 150, 165], hand: [130, 255, 130, 150], tail: [70, 475, 95, 110], pivots: [190, 330, 125, 560], wave: 0.9),
        "pantera-movil": PantherRig(size: [510, 660], eyes: [265, 71, 320, 88], mouth: [0, 0, 0, 1], neck: [262, 205, 0], head: [270, 85, 130, 150], hand: [95, 215, 130, 175], tail: [45, 610, 75, 75], pivots: [150, 330, 95, 660], wave: 0.4),
        "pantera-senala": PantherRig(size: [463, 658], eyes: [320, 100, 374, 130], mouth: [0, 0, 0, 1], neck: [310, 240, 0], head: [335, 105, 140, 160], hand: [190, 265, 130, 130], tail: [54, 560, 85, 110], pivots: [150, 200, 118, 648], wave: 0.4),
    ]

    /// Boca cerrada (0-1), cabeza, mano y cola (radianes) y parpadeo (0-1) en el segundo `t`.
    func move(_ t: Double, talk: Double) -> (move: SIMD4<Float>, blink: Float) {
        let syllable = abs(sin(t * 9.5)) * (0.62 + 0.38 * sin(t * 3.1 + 1))
        let blink = (t + 1.2).truncatingRemainder(dividingBy: 3.3)
        return (SIMD4(Float(0.82 - talk * syllable * 0.82),
                      Float(0.028 * sin(t * 1.3) + talk * 0.05 * sin(t * 4.2)),
                      Float(wave * (0.03 * sin(t * 1.1) + talk * 0.085 * sin(t * 5.3))),
                      Float(0.13 * sin(t * 1.7) + 0.05 * sin(t * 2.9))),
                blink < 0.18 ? Float(sin(blink / 0.18 * .pi)) : 0)
    }

    static let glsl = """
    float blob(vec2 p, vec4 c) { return 1.0 - smoothstep(0.62, 1.0, length((p - c.xy) / c.zw)); }
    vec2 spin(vec2 p, vec2 c, float a) { vec2 d = p - c; float s = sin(a); float k = cos(a); return c + vec2(k * d.x + s * d.y, k * d.y - s * d.x); }
    vec2 rig(vec2 p) {
      p = spin(p, u_pivots.zw, u_move.w * blob(p, u_tail));
      p = spin(p, u_pivots.xy, u_move.z * blob(p, u_hand));
      p = spin(p, u_neck.xy, u_move.y * blob(p, u_head));
      if (u_neck.z > 0.0) {
        vec2 axis = u_mouth.zw - u_mouth.xy;
        float len = length(axis);
        axis /= len;
        vec2 d = p - u_mouth.xy;
        float t = dot(d, axis) / len;
        float c = u_move.x * (1.0 - smoothstep(0.9, 1.9, abs(d.y * axis.x - d.x * axis.y) / u_neck.z));
        float from = t < 0.0 ? t : (t < 1.0 - c ? t / (1.0 - c) : t + c * (1.0 - min((t - 1.0 + c) / 1.5, 1.0)));
        p += axis * (from - t) * len;
      }
      return p;
    }
    float lid(vec2 p, vec2 eye) {
      vec2 d = p - eye;
      return (1.0 - smoothstep(0.8, 1.05, length(d / vec2(20.0, 15.0)))) * (1.0 - smoothstep(-1.5, 1.5, d.y - (32.0 * u_neck.w - 16.0)));
    }
    vec4 panther(vec2 at) {
      vec2 p = rig(vec2(at.x, 1.0 - at.y) * vec2(u_size.x + 80.0, u_size.y + 40.0) - 40.0);
      vec2 uv = (p + 40.0) / vec2(u_size.x + 80.0, u_size.y + 40.0);
      vec4 color = PIXEL(vec2(uv.x, 1.0 - uv.y));
      float shut = max(lid(p, u_eyes.xy), lid(p, u_eyes.zw)) * color.a;
      return vec4(mix(color.rgb, vec3(0.125, 0.11, 0.105), shut), color.a);
    }
    """
}

/// Dibuja la pantera con SpriteKit, que compila el sombreado al vuelo.
private final class PantherScene: SKScene {
    var talking = false
    private let rig: PantherRig
    private var talk = 0.0
    private let neck: SKUniform
    private let motion = SKUniform(name: "u_move", vectorFloat4: SIMD4(0.82, 0, 0, 0))

    init?(name: String, rig: PantherRig) {
        self.rig = rig
        neck = SKUniform(name: "u_neck", vectorFloat4: SIMD4(rig.neck[0], rig.neck[1], rig.neck[2], 0))
        let w = CGFloat(rig.size[0]), h = CGFloat(rig.size[1]), full = CGSize(width: w + 80, height: h + 40)
        #if os(macOS)
        guard let art = NSImage(named: "mascota-\(name)")?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        #else
        guard let art = UIImage(named: "mascota-\(name)")?.cgImage else { return nil }
        #endif
        // Margen alrededor para que la mano y las orejas no se corten al moverse (en Core Graphics la y sube).
        guard let sheet = CGContext(data: nil, width: Int(full.width), height: Int(full.height), bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        sheet.interpolationQuality = .high
        sheet.draw(art, in: CGRect(x: 40, y: 0, width: w, height: h))
        guard let padded = sheet.makeImage() else { return nil }
        super.init(size: full)
        scaleMode = .aspectFit
        backgroundColor = .clear
        func four(_ name: String, _ v: [Float]) -> SKUniform { SKUniform(name: name, vectorFloat4: SIMD4(v[0], v[1], v[2], v[3])) }
        let shader = SKShader(source: "#define PIXEL(p) texture2D(u_texture, p)\n" + PantherRig.glsl + "\nvoid main() { gl_FragColor = panther(v_tex_coord); }")
        shader.uniforms = [SKUniform(name: "u_size", vectorFloat2: SIMD2(rig.size[0], rig.size[1])), four("u_eyes", rig.eyes), four("u_mouth", rig.mouth),
                           four("u_head", rig.head), four("u_hand", rig.hand), four("u_tail", rig.tail), four("u_pivots", rig.pivots), neck, motion]
        let sprite = SKSpriteNode(texture: SKTexture(cgImage: padded), size: full)
        sprite.position = CGPoint(x: full.width / 2, y: full.height / 2)
        sprite.shader = shader
        addChild(sprite)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { nil }

    override func update(_ time: TimeInterval) {
        talk += ((talking ? 1 : 0) - talk) * 0.22
        let m = rig.move(time.truncatingRemainder(dividingBy: 10_000), talk: talk)
        motion.vectorFloat4Value = m.move
        neck.vectorFloat4Value = SIMD4(rig.neck[0], rig.neck[1], rig.neck[2], m.blink)
    }
}

private struct LivePanther: View {
    let name: String
    let rig: PantherRig
    let size: CGSize
    let talking: Bool
    @State private var scene: PantherScene?

    var body: some View {
        let w = CGFloat(rig.size[0]), h = CGFloat(rig.size[1]), k = min(size.width / w, size.height / h)
        Group {
            if let scene { SpriteView(scene: scene, preferredFramesPerSecond: 60, options: [.allowsTransparency]) }
            else { Color.clear }
        }
        .frame(width: (w + 80) * k, height: (h + 40) * k)
        .allowsHitTesting(false)
        .onAppear { if scene == nil { scene = PantherScene(name: name, rig: rig) }; scene?.talking = talking }
        .onChange(of: talking) { _, on in scene?.talking = on }
    }
}

/// Un gesto de la pantera o la tortuga: salta desde su lado (`from`: -1 izquierda, 1 derecha, 0 cae de golpe) y se queda
/// respirando. Cambia solo con lo que haces (cada paso).
struct Mascot: View {
    let name: String
    let size: CGSize
    var delay: Double = 0
    var from: CGFloat = 0
    /// Mientras habla mueve la boca, la cabeza y la mano.
    var talking = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var hop = false
    @State private var alive = false

    var body: some View {
        let on = shown || reduceMotion
        art
            .frame(width: size.width, height: size.height, alignment: .bottom)
            // Solo respira: ni giros ni aplastamientos.
            .scaleEffect(x: 1, y: alive ? 1.012 : 1, anchor: .bottom)
            .offset(y: hop ? -8 : 0)
            .offset(x: on ? 0 : from * 28, y: on || from != 0 ? 0 : 16)
            .opacity(on ? 1 : 0)
            .contentShape(Rectangle())
            .onTapGesture { Haptics.tap(); Task { await jump() } }
            .accessibilityHidden(true)
            .task {
                guard !reduceMotion else { return }
                withAnimation(.smooth(duration: 0.55).delay(delay)) { shown = true }
                try? await Task.sleep(for: .seconds(delay + 0.55))
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) { alive = true }
            }
    }

    /// La pantera va viva; la tortuga (y todo con «Reducir movimiento»), con su dibujo.
    @ViewBuilder private var art: some View {
        if let rig = PantherRig.all[name], !reduceMotion { LivePanther(name: name, rig: rig, size: size, talking: talking) }
        else { Image("mascota-\(name)").resizable().scaledToFit() }
    }

    /// Al tocarla, un gesto pequeño.
    private func jump() async {
        guard !reduceMotion, !hop else { return }
        withAnimation(.smooth(duration: 0.2)) { hop = true }
        try? await Task.sleep(for: .milliseconds(200))
        withAnimation(.smooth(duration: 0.35)) { hop = false }
    }
}

/// Bocadillo de la mascota: aparece suave cuando ella ya está.
private struct SpeechBubble: View {
    let text: String
    /// Al lado de quien habla (pico a la derecha) en vez de encima.
    var beside = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        Text(text).font(.apFootnote.weight(.semibold)).foregroundStyle(.black).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white))
            .overlay(alignment: beside ? .trailing : .bottom) {
                Image(systemName: beside ? "arrowtriangle.right.fill" : "arrowtriangle.down.fill").font(.system(size: 12)).foregroundStyle(.white).offset(x: beside ? 8 : 0, y: beside ? 0 : 8)
            }
            .frame(maxWidth: 156)
            .opacity(shown || reduceMotion ? 1 : 0)
            .scaleEffect(shown || reduceMotion ? 1 : 0.94, anchor: beside ? .trailing : .bottom)
            .onAppear { withAnimation(.smooth(duration: 0.35).delay(0.35)) { shown = true } }
    }
}

/// Lo que incluye Plus, en una tarjeta de filas; con `shown`, aparecen de una en una.
struct PlusPerkList: View {
    var shown = PlusWelcome.perks.count
    /// Con tus datos, en la oferta de Plus; si no, los textos de siempre.
    var facts = PlusFacts()

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(facts.perks.enumerated()), id: \.offset) { i, perk in
                HStack(spacing: 12) {
                    RoundIcon(symbol: perk.symbol, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(perk.title).font(.apHeadline).foregroundStyle(Palette.foreground)
                        Text(perk.detail).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
                .opacity(i < shown ? 1 : 0).offset(y: i < shown ? 0 : 14)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .surface(Radius.card)
    }
}

/// Lo tuyo, para que la oferta de Plus hable de ti y no en general (`plusPerks.ts` en la web: mismos textos).
struct PlusFacts: Equatable {
    struct Last: Equatable { let name: String; let weight: String; let reps: Int }
    var kcal: Int?
    var last: Last?
    var score: Double?
    var friends: [String] = []

    private static func first(_ name: String) -> String { String(name.split(separator: " ").first ?? "tu amigo") }

    /// «Tú contra Nico y Ana»: hasta dos nombres; a partir de tres, cuántos sois.
    static func rivals(_ friends: [String]) -> String? {
        switch friends.count {
        case 0: nil
        case 1: "Tú contra \(first(friends[0]))"
        case 2: "Tú contra \(first(friends[0])) y \(first(friends[1]))"
        default: "Tú contra tus \(friends.count) amigos"
        }
    }

    var perks: [(symbol: String, title: String, detail: String)] {
        let own: [String?] = [
            kcal.map { "Tus \(NumberText.grouped(Double($0))) kcal, en comidas con lo que te gusta" },
            score.map { "Tu \(NumberText.decimal($0)), músculo a músculo, y qué hacer para subirlo" },
            last.map { "Última vez, \($0.name): \($0.weight) kg × \($0.reps). Te digo cuánto toca hoy" },
            Self.rivals(friends).map { "\($0): quién entrena más y quién gana en cada músculo" },
        ]
        return zip(PlusWelcome.perks, own).map { perk, mine in (symbol: perk.symbol, title: perk.title, detail: mine ?? perk.detail) }
    }

    /// Lo que ya está en el móvil (calorías, nota, amigos) y, de la red, tu última serie con kilos.
    @MainActor static func load(_ userId: UUID?) async -> PlusFacts {
        guard let userId else { return PlusFacts() }
        var facts = PlusFacts()
        facts.kcal = Snapshots.load(TodaySnapshot.self, HomeView.latestKey(userId))?.calories
        facts.score = HomeScanCard.lastScore(userId)
        if !Friends.shared.loaded { await Friends.shared.load(userId) }
        facts.friends = Friends.shared.friends.map { $0.shown(Friends.shared.faces) }
        for log in (await ProgressModel.allLogs(userId: userId) ?? []).reversed() {
            let sets = (log.sets_completed ?? []).filter { $0.done && $0.isWarmup != true && $0.reps > 0 && Progression.weight($0.weight) != nil }
            if let set = sets.last {
                facts.last = Last(name: log.exercise_name, weight: set.weight.replacingOccurrences(of: ".", with: ","), reps: set.reps)
                break
            }
        }
        return facts
    }

    /// El día del primer cobro con siete días gratis.
    static func firstCharge(from date: Date = Date()) -> String {
        let day = Calendar.current.date(byAdding: .day, value: 7, to: date) ?? date
        return day.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "es_ES")))
    }
}

/// El usuario de ejemplo del recorrido: su entreno va avanzando con lo que toca la tortuga. No guarda nada.
@MainActor final class TourDemo: ObservableObject {
    static let exercises: [GymExercise] = [("Press banca", 3, "60", "Pecho"), ("Remo en máquina", 3, "50", "Espalda"), ("Prensa", 3, "120", "Piernas")].map {
        GymExercise(exercise_id: "", name: $0.0, series: $0.1, reps: "10", weight: $0.2, rest: "90s", image_url: nil, muscle_group: $0.3)
    }
    let workout: ActiveWorkout
    /// La hoja «Tipo de serie», abierta.
    @Published var sheet = false
    private var bench: String { Self.exercises[0].name }

    init() {
        let day = DayPlan(day: DayNames.today, type: "gimnasio", sport: nil, intensity: nil, duration: nil, routine_name: "Full Body",
                          muscle_focus: "Pecho, espalda y piernas", custom: nil, exercises: Self.exercises)
        let last = Dictionary(uniqueKeysWithValues: Self.exercises.map { ex in (ex.name, (0..<ex.series).map { _ in SetLog(reps: 9, weight: ex.weight, done: true, isWarmup: nil) }) })
        workout = ActiveWorkout(userId: ActiveWorkout.tourUser, day: day, previous: last)
        workout.previous = last
        workout.advice = false
    }

    /// Deja el entreno como toca en cada paso, también al volver atrás.
    func prepare(_ page: AppTour.Page) {
        guard page.scene == .workout || page.scene == .summary else { return }
        let done = page.scene == .summary
        while (workout.draft.logs[bench] ?? []).count > 3 { workout.removeSet(bench, at: 3) }
        for ex in workout.exercises {
            for i in (workout.draft.logs[ex.name] ?? []).indices {
                workout.update(ex.name, set: i) {
                    $0.isWarmup = nil
                    $0.done = done || (ex.name == bench && i == 0 && page.taps != ["kg0"] && page.taps.first != "check0")
                    $0.weight = ex.name == bench && page.taps != ["kg0"] ? "62,5" : ex.weight
                }
            }
        }
        if done || ["kg0", "check0", "addSet", "num1"].contains(page.taps.first) { workout.skipRest() }
        sheet = false
        workout.draft.startedAt = Date().addingTimeInterval(done ? -45 * 60 : -6 * 60)
        workout.finishedAt = done ? Date() : nil
        workout.records = done ? [bench] : []
        workout.advice = page.plus || page.nutrition
    }

    func tap(_ id: String) {
        switch id {
        case "kg0": withAnimation(.snappy) { workout.update(bench, set: 0) { $0.weight = "62,5" } }
        case "check0": workout.toggleDone(workout.exercises[0], set: 0)
        case "rest": workout.adjustRest(by: 15)
        case "num1": withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { sheet = true }
        case "kind-warmup": withAnimation(.snappy) { sheet = false; workout.toggleWarmup(bench, set: 1) }
        case "addSet": withAnimation(.snappy) { workout.addSet(bench) }
        default: break
        }
    }

    static let scan: ScanResult = {
        var r = ScanResult()
        r.physique = 7.4; r.potential = 8.6; r.attractiveness = 7.1
        r.headline_diagnosis = "Buena base; te falta espalda para la forma en V."
        r.improvements = [.init(label: "Espalda", priority: "alta"), .init(label: "Hombros", priority: "media")]
        r.muscle_breakdown = [.init(group: "Pecho", score: 7.8), .init(group: "Espalda", score: 6.4), .init(group: "Pierna", score: 7.2)]
        return r
    }()
    static let streak = StreakInfo(weeks: 4, trainedThisWeek: true, freezeAvailable: true)
    /// Tres entrenos por semana, el último mes.
    static let days: Set<String> = Set((0..<28).filter { [0, 2, 4].contains($0 % 7) }.map { HabitRules.ymd(Calendar.current.date(byAdding: .day, value: -$0, to: Date()) ?? Date()) })
}

/// Las pantallas de verdad que usa el recorrido, con datos de ejemplo.
private struct TourScene: View {
    let scene: AppTour.Scene
    @ObservedObject var demo: TourDemo

    var body: some View {
        switch scene {
        case .app: EmptyView()
        case .hello:
            VStack(spacing: 12) {
                Image("cara-autopilot").resizable().scaledToFit().frame(width: 88, height: 88).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                Text("Autopilot").font(.figure(size: 44, relativeTo: .largeTitle)).foregroundStyle(Palette.foreground)
                Text("Entrena. Yo me ocupo del resto.").font(.apBody).foregroundStyle(Palette.muted)
            }
            .padding(.top, 64).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        case .workout:
            NavigationStack { WorkoutView(workout: demo.workout, userId: UUID()) { _ in } }
                .overlay {
                    if demo.sheet {
                        ZStack {
                            Color.black.opacity(0.5)
                            // La hoja de verdad, a la altura que deja libre la ficha.
                            SetTypeSheet(current: .normal) { _ in }
                                .frame(height: 400).background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Palette.card))
                                .padding(.horizontal, 8).padding(.bottom, 8).frame(maxHeight: .infinity, alignment: .bottom)
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
        case .summary: WorkoutSummaryView(workout: demo.workout, rpe: 7, onDone: {})
        case .editor: RoutineEditorView { _, _, _ in false }
        case .template: TourTemplate()
        case .picker: ExercisePickerView(existing: []) { _ in }
        case .library: ExerciseLibraryView(userId: nil)
        case .scan: titled("Escáner") { ScanView() }
        case .result: titled("Escáner") { ScanResultView(result: TourDemo.scan, photo: PlatformImage(named: "cara-tortuga"), onAgain: {}) }
        case .streak: NavigationStack { StreakSheet(info: TourDemo.streak, days: TourDemo.days).navigationTitle("Racha").inlineTitle() }
        case .achievements: titled("Logros") { AchievementsGrid(stats: .init(sessions: 12, volumeKg: 14_200, longestStreak: 4, bestLevel: 1)) }
        case .friends: titled("Amigos") { FriendsSection() }
        case .account: NavigationStack { AccountView() }
        case .settings(let page): NavigationStack { AccountView(only: page) }
        }
    }

    private func titled<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            ScrollView { content().padding(16).tourScroll() }
                .screenBackground().navigationTitle(title).inlineTitle()
        }
    }
}

private extension View {
    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

/// Lo que tienes que tocar: todo se oscurece menos eso, con un aro que late y da un toque si fallas.
private struct TourSpot: View {
    let frame: CGRect
    let missed: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var beat = false

    var body: some View {
        let hole = frame.insetBy(dx: min(-6, (frame.width - 48) / 2), dy: min(-6, (frame.height - 48) / 2))
        let shape = RoundedRectangle(cornerRadius: min(20, hole.height / 2), style: .continuous)
        ZStack {
            Color.black.opacity(0.5)
                .overlay { shape.frame(width: hole.width, height: hole.height).position(x: hole.midX, y: hole.midY).blendMode(.destinationOut) }
                .compositingGroup()
            shape.stroke(Palette.brandGold, lineWidth: 3).frame(width: hole.width, height: hole.height)
                .scaleEffect(beat ? 1.05 : 1).opacity(beat ? 0.55 : 1)
                .phaseAnimator([0, 1, 0], trigger: missed) { view, phase in view.scaleEffect(phase == 1 ? 1.16 : 1) } animation: { _ in .spring(response: 0.22, dampingFraction: 0.5) }
                .position(x: hole.midX, y: hole.midY)
        }
        .onAppear { guard !reduceMotion else { return }; withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) { beat = true } }
    }
}

/// El chat de la pantera (`helpTopics.ts` en la web, los mismos temas): entiende la pregunta por sus palabras, responde al
/// momento y sin conexión (de respaldo cuando la IA de `help-chat` no contesta), y «Enséñamelo» abre el recorrido solo con esos pasos («*», entero).
/// Un paso de la demostración: cuál es y, si lo cuenta la IA, qué dice la pantera ahí.
struct HelpStep: Codable, Equatable { let title: String; var say: String? }

struct HelpTopic: Identifiable {
    let id: String; let question: String; let keys: [String]; let answer: String; var free: String?; let steps: [String]

    static let hello = "Dime qué necesitas, con tus palabras. Te lo explico y te lo enseño."
    static let unknown = "Ahora mismo no sé contestarte a eso. Dímelo de otra forma o prueba en un rato."
    static let all: [HelpTopic] = [
        HelpTopic(id: "origen", question: "¿De dónde sale mi rutina?", keys: ["de donde sale", "de donde viene", "quien hizo", "quien ha hecho", "por que me sale", "porque me sale", "por que esta rutina", "quien me puso"],
                  answer: "Te la hice yo con lo que me contaste al empezar: tu objetivo, tus días y tu material. Puedes cambiarla cuando quieras.", steps: []),
        HelpTopic(id: "dias", question: "¿Cómo veo el entreno de mañana?", keys: ["manana", "otro dia", "otros dias", "dia siguiente", "desliz", "que me toca", "esta semana", "numeros de arriba"],
                  answer: "Desliza la tarjeta de Hoy, o toca un día arriba. Relleno es entrenado, gris es que te toca y sin color, descanso.", steps: ["Cada día, un entreno", "Es tu semana"]),
        HelpTopic(id: "empezar", question: "¿Cómo empiezo a entrenar?", keys: ["empez", "empiez", "comenz", "comienz", "iniciar", "hacer el entreno", "terminar entreno", "acabar entreno", "finaliz"],
                  answer: "Pulsa «Empezar» en la tarjeta de Hoy. Cuando termines, «Finalizar» lo guarda todo.", steps: ["Empieza por aquí", "Pon tus kilos", "Marca la serie"]),
        HelpTopic(id: "kilos", question: "¿Dónde apunto los kilos?", keys: ["kilo", "kg", "apunt", "anot", "registr", "repeticion", "reps", "poner el peso", "cambiar el peso", "pongo el peso"],
                  answer: "Dentro del entreno, toca el número de la serie y escribe. Si ya entrenaste antes, sale lo de la última vez.", steps: ["Pon tus kilos", "Marca la serie"]),
        HelpTopic(id: "series", question: "¿Puedo hacer más series?", keys: ["mas series", "otra serie", "anadir serie", "anado serie", "agregar serie", "quitar serie", "borrar serie", "eliminar serie", "marc", "casilla", "serie"],
                  answer: "Sí. Con «Añadir serie» sumas las que quieras. Al acabar cada una, toca su casilla.", steps: ["Marca la serie", "¿Una más?"]),
        HelpTopic(id: "tipo", question: "¿Cómo marco una serie de calentamiento?", keys: ["calent", "calenta", "calentamiento", "al fallo", "dropset", "drop set", "superserie", "super serie", "biserie", "tipo de serie", "bajando peso"],
                  answer: "Sí, se puede. Toca el número de la serie y elige calentamiento, al fallo o bajando peso. Ahí mismo haces superseries.", steps: ["Di qué tipo de serie es"]),
        HelpTopic(id: "descanso", question: "¿Cómo cambio el descanso?", keys: ["descans", "cronometro", "temporizador", "segundos entre", "minutos entre", "sonido", "alarma"],
                  answer: "Empieza solo al marcar la serie. Puedes sumar o quitar 15 segundos, o saltarlo. El sonido del final se elige en Ajustes, «Tu forma de entrenar».", steps: ["Descansa lo que te haga falta"]),
        HelpTopic(id: "compartir", question: "¿Puedo compartir mi entreno?", keys: ["compart", "instagram", "historias", "tarjeta para", "ensenar mi entreno"],
                  answer: "Sí. Al terminar te salen unas tarjetas con lo que has hecho. Eliges una y la mandas donde quieras, también al chat de un grupo tuyo.", steps: ["¡Más de 5.000 kilos!"]),
        HelpTopic(id: "racha", question: "¿Qué es la racha?", keys: ["racha", "llama", "fuego", "calendario", "historial", "entrenos pasados", "entrenos anteriores", "que hice"],
                  answer: "Las semanas seguidas que has cumplido. Toca la llama de Hoy y verás el calendario con todos tus entrenos.", steps: ["Esa es tu racha"]),
        HelpTopic(id: "cambiar", question: "¿Puedo cambiar un ejercicio?", keys: ["cambiar ejercicio", "cambiar un ejercicio", "cambio un ejercicio", "cambio ejercicio", "quitar ejercicio", "quitar un ejercicio", "quito un ejercicio", "otro ejercicio", "sustitu", "modific", "editar", "edito", "no me gusta", "mover un dia", "cambiar de dia", "cambiar el dia", "cambiar rutina", "cambiar la rutina", "cambio la rutina", "maquina ocupada"],
                  answer: "Sí. En Entreno, toca los tres puntos y «Editar mi semana»: cambias ejercicios, series, descansos y días.", steps: ["Cámbialo cuando quieras"]),
        HelpTopic(id: "libre", question: "¿Puedo entrenar sin rutina?", keys: ["sin rutina", "libre", "a mi aire", "improvis", "vacio"],
                  answer: "Sí. En los tres puntos de Entreno, «Entrenar sin rutina». Vas eligiendo ejercicios y se guarda igual.", steps: ["Entrena sin rutina"]),
        HelpTopic(id: "crear", question: "¿Puedo crear mi rutina?", keys: ["crear", "creo", "nueva rutina", "rutina nueva", "propia", "hacer una rutina", "hacer mi rutina", "hago una rutina", "rutina mia", "portada"],
                  answer: "Sí. En Entreno, el «+». Le pones nombre y foto, añades sesiones y ejercicios, y la pones en tu semana.", steps: ["Crea la tuya", "Mete tus ejercicios"]),
        HelpTopic(id: "publicar", question: "¿Puedo publicar mi rutina?", keys: ["public", "publi", "publ", "subir mi rutina", "subir rutina", "subo mi rutina", "compartir mi rutina", "compartir rutina"],
                  answer: "Sí. En «Mis rutinas», toca los tres puntos de la tuya y «Publicar en la comunidad». La revisamos y sale con tu nombre.", steps: ["Crea la tuya", "Usa una ya hecha"]),
        HelpTopic(id: "pasar", question: "¿Puedo pasarle mi rutina a un amigo?", keys: ["pasar rutina", "pasarle", "pasar mi rutina", "rutina a un amigo", "rutina con un amigo", "rutina con mi amigo", "misma rutina"],
                  answer: "Sí. En los tres puntos de la rutina, «Compartir»: se la pasas a un amigo o mandas un enlace a quien quieras. Le sale en Entreno para guardarla, sin tus kilos.", steps: ["Aquí están tus rutinas"]),
        HelpTopic(id: "comunidad", question: "¿Hay rutinas ya hechas?", keys: ["comunidad", "ya hecha", "hechas", "plantilla", "push pull", "ppl", "full body", "torso pierna", "rutinas de otr", "copiar una rutina"],
                  answer: "Sí. En Entreno, «Comunidad». Ábrela, mírala y con un toque la pones en tu semana.", steps: ["Usa una ya hecha", "Ponla en tu semana"]),
        HelpTopic(id: "tecnica", question: "¿Cómo se hace un ejercicio?", keys: ["como se hace", "como hago el", "como hago la", "como hacer el", "como hacer la", "tecnica", "video", "gif", "animacion", "biblioteca", "lista de ejercicios", "todos los ejercicios", "que musculo trabaja"],
                  answer: "Toca su dibujo y verás el movimiento, los pasos y los músculos. Están todos en la biblioteca, en los tres puntos de Entreno.", steps: ["Míralo aquí"]),
        HelpTopic(id: "escaner", question: "¿Cómo funciona el escáner?", keys: ["escan", "scan", "fisico", "mi cuerpo", "grasa", "nota", "analiz", "foto"],
                  answer: "En Progreso, «Cuerpo». Te haces una foto y te digo tu nota, cada músculo y qué mejorar. Con Plus, además, ajusto tu plan con «Aplicar todo».",
                  free: "En Progreso, «Cuerpo». Te haces una foto y te digo tu nota y dos cosas que mejorar. Tienes uno cada 4 semanas. Con Plus, los que quieras y músculo a músculo.", steps: ["Hazte una foto", "Te pone nota", "Tu físico, a fondo"]),
        HelpTopic(id: "comparar", question: "¿Puedo comparar mis fotos?", keys: ["comparar foto", "comparar mis", "comparo mis", "comparar las foto", "antes y despues", "dos fotos", "fotos antiguas", "mis escaneres"],
                  answer: "Sí. En Progreso, «Cuerpo», abre una foto y toca «Comparar» para verla junto a otra.", steps: ["Compara tus fotos"]),
        HelpTopic(id: "privado", question: "¿Quién ve mis fotos?", keys: ["quien ve", "privad", "privacidad", "seguras", "borrar mis datos", "borrar cuenta", "borrar mi cuenta", "eliminar cuenta", "eliminar mi cuenta", "exportar", "mis datos"],
                  answer: "Solo tú. En Ajustes puedes descargar tus datos o eliminar tu cuenta cuando quieras.", steps: []),
        HelpTopic(id: "musculos", question: "¿Cómo suben mis músculos?", keys: ["musculo", "nivel", "rango", "bronce", "plata", "platino", "diamante"],
                  answer: "Entrenándolos. Cada músculo sube de nivel cuando mejoras tus marcas. Lo ves en Progreso.", steps: ["Tus músculos suben de nivel"]),
        HelpTopic(id: "marcas", question: "¿Dónde veo mis récords?", keys: ["marca", "record", "1rm", "maximo", "grafica", "evolucion", "progreso", "estadistica", "mejorad", "mejorando"],
                  answer: "En Progreso, «Mejores marcas»: lo máximo de cada ejercicio, con su gráfica. Se guarda solo.", steps: ["Tus mejores marcas"]),
        HelpTopic(id: "logros", question: "¿Qué logros hay?", keys: ["logro", "medalla", "premio", "insignia"],
                  answer: "Desde tu primer entreno hasta mover lo que pesa la Estación Espacial. Cada uno te da algo: un icono para la app, una foto de perfil, un sonido de descanso o una tarjeta para compartir. Están en Progreso.", steps: ["Tus logros"]),
        HelpTopic(id: "amigos", question: "¿Cómo añado a un amigo?", keys: ["amig", "nombre de usuario", "mi usuario", "solicitud", "invit", "colega", "clan", "ranking", "competir", "vs"],
                  answer: "Toca el icono de las dos personas, arriba del todo. En «Amigos» escribes su nombre de usuario y, cuando acepte, ya sois amigos: os pasáis rutinas y os veis en los grupos. Con Plus, además, tenéis ranking y comparáis músculos. El tuyo se cambia en tu perfil.", steps: ["Invítale y lo vemos"]),
        HelpTopic(id: "grupos", question: "¿Puedo hacer un grupo con mis amigos?", keys: ["grupo", "chat con", "hablar con mis", "mensaje", "ranking con varios", "ranking entre", "varios amigos"],
                  answer: "Sí. Toca el icono de las dos personas, arriba, y «Crear un grupo»: le pones nombre, eliges a quién y, cuando acepten, ya estáis dentro: tenéis un chat, se avisa solo cuando alguien entrena o gana una medalla y, con el «+», mandáis fotos, vuestro último entreno o escáner y rutinas que los demás guardan de un toque. Si te equivocas, mantén pulsado tu mensaje y «Eliminar para todos»: desaparece para todo el grupo, sin dejar rastro. Con Plus, además, competís por días, por músculos y por medallas, y os comparáis músculo a músculo. Quien lo crea lo administra: pone la foto, el nombre y la descripción, añade o saca gente y puede nombrar a otros. Si solo tienes uno, ese icono abre su chat directamente. Puedes estar en diez.", steps: ["Invítale y lo vemos"]),
        HelpTopic(id: "bloquear", question: "¿Cómo bloqueo o denuncio a alguien?", keys: ["bloque", "denunci", "acos", "ofensiv", "me molesta"],
                  answer: "Toca a esa persona, en Amigos o dentro del grupo: ahí tienes «Denunciar» y «Bloquear». Si la bloqueas, dejáis de veros y no puede pedirte amistad; no se lo decimos. Se deshace en Ajustes, «Privacidad y mis datos».",
                  steps: []),
        HelpTopic(id: "sugerencias", question: "¿Cómo os digo una idea?", keys: ["suger", "idea para", "una idea", "propon", "feedback", "opinion", "quej", "no funciona", "algo falla", "un fallo", "un error"],
                  answer: "En Ajustes, «Sugerencias». Escríbelo como te salga: lo leemos todo.", steps: []),
        HelpTopic(id: "avisos", question: "¿Me avisas para entrenar?", keys: ["avis", "notific", "recordat", "recuerd", "alarma"],
                  answer: "En el iPhone, sí: entreno y descanso, amigos y chat, racha, comidas (con Plus) y escáner. En Ajustes, «Privacidad y mis datos», eliges cuáles.", steps: ["Yo te aviso"]),
        HelpTopic(id: "ajustes", question: "¿Cómo cambio mi objetivo?", keys: ["objetivo", "ajustes", "configur", "dias a la semana", "dias por semana", "cuantos dias", "perfil", "mi nombre", "altura", "mi peso", "peso corporal", "cuanto peso yo", "modo oscuro", "modo claro", "apariencia", "icono", "contrasena", "perder peso", "ganar musculo", "material", "lesion"],
                  answer: "En Ajustes: toca tu foto, arriba en Hoy. Ahí cambias objetivo, días, peso, aspecto y contraseña.", steps: ["Todo se cambia en Ajustes"]),
        HelpTopic(id: "comida", question: "¿Qué tengo que comer?", keys: ["comer", "comida", "como hoy", "nutricion", "dieta", "caloria", "proteina", "macro", "alerg", "receta", "desayun", "cena", "menu"],
                  answer: "Está en Nutrición: tus comidas de hoy, solo con lo que te gusta. Cuántas haces, tus gustos y tus alergias se cambian en sus tres puntos.",
                  free: "Tus calorías y macros los tienes gratis en Hoy. Las comidas de cada día, con lo que te gusta, son de Plus.", steps: ["Tu día en una rueda", "Esto te toca hoy", "Qué lleva cada una", "Márcala al comerla", "Cambia tus comidas"]),
        HelpTopic(id: "subir", question: "¿Cuánto peso tengo que levantar?", keys: ["cuanto levant", "cuanto peso", "cuantos kilos", "que peso", "subir peso", "subo peso", "subir de peso", "progresion", "proxima vez"],
                  answer: "Te lo pongo yo en el entreno, según lo que hiciste la última vez.",
                  free: "Te sale lo que levantaste la última vez. Con Plus calculo yo cuánto te toca subir.", steps: []),
        HelpTopic(id: "plus", question: "¿Qué me da Plus?", keys: ["plus", "precio", "cuesta", "cuanto vale", "pagar", "pago", "gratis", "suscri", "cancel", "prueba", "tarjeta de credito"],
                  answer: "Ya tienes el escáner completo, tus comidas, cuánto subir de peso y más estadísticas. Se gestiona en Ajustes, en «Autopilot Plus».",
                  free: "Tus comidas de cada día, el escáner completo, cuánto subir de peso y más estadísticas. Entrenar, tus rutinas y tu progreso son gratis.", steps: []),
        HelpTopic(id: "salud", question: "¿Se conecta con Apple Salud?", keys: ["salud", "health", "apple watch", "reloj", "garmin", "strava", "smartwatch"],
                  answer: "En el iPhone, tus entrenos se guardan en Apple Salud. App para el reloj, Garmin o Strava todavía no hay.", steps: []),
        HelpTopic(id: "dolor", question: "Me duele al entrenar", keys: ["duele", "dolor", "lesionad", "me he hecho dano", "molestia"],
                  answer: "Si te duele, para y no fuerces. Yo no puedo decirte qué tienes: mejor un fisio o un médico. Mientras, puedes quitar ese ejercicio de tu semana.", steps: []),
        HelpTopic(id: "tour", question: "Enséñame la app entera", keys: ["toda la app", "app entera", "tutorial", "recorrido", "como funciona la app", "como va esto", "como va la app", "ayuda", "no entiendo", "perdid"],
                  answer: "Claro. Te la enseño paso a paso, y puedes saltarla cuando quieras.", steps: ["*"]),
    ]

    fileprivate static func plain(_ text: String) -> String {
        " " + text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }.joined(separator: " ")
    }

    /// El tema que mejor encaja: gana el que más letras reconoce de la pregunta (`findHelp`).
    static func find(_ text: String) -> HelpTopic? {
        let said = plain(text)
        var best: HelpTopic?, top = 0
        for topic in all {
            let score = topic.keys.reduce(0) { $0 + (said.contains(" " + $1) ? $1.count : 0) }
            if score > top { best = topic; top = score }
        }
        return best
    }
}

/// El chat de Admin sin IA (`admin-topics.ts` en la web): dice en qué sección está lo que preguntas. Se cambian a la vez.
struct AdminTopic: Identifiable {
    let id: String, section: AppSection, about: String, keys: [String]
    static let hello = "Pregúntame lo que quieras: tus números, qué hacer ahora o cómo funciona algo."
    static let unknown = "Ahora mismo no puedo contestarte a eso: la IA no responde. Prueba en un rato."
    static let all: [AdminTopic] = [
        AdminTopic(id: "users", section: .adminUsers, about: "La lista de cuentas: su plan, su rutina, y cambiarles el plan o borrarlas.", keys: ["usuario", "cliente", "borrar cuenta", "eliminar cuenta", "cuenta de prueba"]),
        AdminTopic(id: "alerts", section: .adminAlerts, about: "Lo que espera una respuesta tuya: rutinas por revisar, cancelaciones y el lanzamiento.", keys: ["aviso", "notificacion", "cancela"]),
        AdminTopic(id: "routines", section: .adminRoutines, about: "Las de Comunidad: crearlas, publicarlas y aceptar o rechazar las que envía la gente.", keys: ["rutina", "comunidad", "publicar"]),
        AdminTopic(id: "exercises", section: .adminExercises, about: "La ficha, la foto y la animación de cada ejercicio.", keys: ["ejercicio", "animacion", "gif", "biblioteca"]),
        AdminTopic(id: "rules", section: .adminRules, about: "Series, repeticiones y descansos que tiene que cumplir toda rutina.", keys: ["regla", "series", "repeticion", "descanso"]),
        AdminTopic(id: "physiques", section: .adminPhysiques, about: "Los físicos objetivo que se pueden elegir en el escáner.", keys: ["fisico", "objetivo del escaner"]),
        AdminTopic(id: "acquisition", section: .adminAcquisition, about: "De dónde llega la gente, cuántos se registran y cuánto dejan.", keys: ["crecimiento", "captacion", "de donde llega", "instagram", "tiktok", "enlace"]),
        AdminTopic(id: "money", section: .adminMoney, about: "Lo que te queda al mes, tus gastos, tus metas y con cuántos usuarios cubres gastos.", keys: ["dinero", "gano", "ganar", "gasto", "beneficio", "meta", "iva", "comision", "punto muerto"]),
        AdminTopic(id: "feedback", section: .adminFeedback, about: "Lo que la gente pide desde Ajustes y por qué cancela Plus.", keys: ["sugerencia", "feedback", "opinion", "que pide", "por que cancela", "motivo"]),
        AdminTopic(id: "products", section: .adminProducts, about: "El precio y lo que incluye cada plan, y qué planes se ven.", keys: ["precio", "plan", "plus", "coach"]),
        AdminTopic(id: "payments", section: .adminPayments, about: "Si los pagos son de prueba o reales.", keys: ["pago", "stripe", "cobro", "cobrar"]),
        AdminTopic(id: "reminders", section: .adminReminders, about: "Correos a quien tiene un pago pendiente.", keys: ["recordatorio", "pendiente de pago", "moroso"]),
        AdminTopic(id: "roadmap", section: .adminRoadmap, about: "Lo que falta para lanzar la versión y lo que viene después.", keys: ["roadmap", "lanzar", "lanzamiento", "version", "que falta", "tarea"]),
        AdminTopic(id: "landing", section: .adminLanding, about: "Textos y fotos de la web, los botones de las tiendas y las claves de IA.", keys: ["web", "landing", "app store", "google play", "clave", "deepseek", "openai"]),
        AdminTopic(id: "look", section: .adminLook, about: "El icono de la app, los que se pueden elegir y las fotos de perfil.", keys: ["icono", "logo", "foto de perfil", "avatar"]),
        AdminTopic(id: "blog", section: .adminBlog, about: "Escribir y publicar artículos.", keys: ["blog", "articulo"]),
        AdminTopic(id: "drive", section: .adminDrive, about: "Tus archivos y los libros que vendes.", keys: ["libro", "archivo", "ebook"]),
        AdminTopic(id: "emails", section: .adminEmails, about: "Los correos que envía la app: verlos, cambiarlos y si han llegado.", keys: ["correo", "email", "mail"]),
        AdminTopic(id: "trainers", section: .adminTrainers, about: "Quién puede llevar clientes.", keys: ["entrenador"]),
    ]
    static func find(_ text: String) -> AdminTopic? {
        let said = HelpTopic.plain(text)
        let scored = all.map { topic in (topic, topic.keys.reduce(0) { $0 + (said.contains(" \($1)") ? $1.count : 0) }) }
        // El primero gana los empates, como en la web.
        guard let top = scored.map(\.1).max(), top > 0 else { return nil }
        return scored.first { $0.1 == top }?.0
    }
}

/// La pantera, siempre a mano (`HelpChat.tsx` en la web): le escribes lo que quieras, te contesta sobre tu caso y te lo enseña sobre la pantalla.
struct HelpChatButton: View {
    var hasPlus = false
    /// En Admin contesta la tortuga, con los números de la app, y abre la sección que toca.
    var onOpenSection: ((AppSection) -> Void)?
    @State private var open = false
    @State private var steps: [HelpStep]?
    @State private var target: AppSection?

    var body: some View {
        Button { Haptics.selection(); open = true } label: {
            Label(onOpenSection == nil ? "Preguntar a la pantera" : "Preguntar a la IA", systemImage: "questionmark.circle")
        }
        .tint(Palette.foreground)
        .tourAnchor("help")
        .accessibilityLabel(onOpenSection == nil ? "Preguntar a la pantera" : "Preguntar a la IA")
        .sheet(isPresented: $open, onDismiss: {
            // El recorrido va encima de la app: primero se cierra la hoja.
            if let steps { AppTourState.shared.show(steps: steps.contains { $0.title == "*" } ? nil : steps) }
            steps = nil
            if let target { onOpenSection?(target) }
            target = nil
        }) {
            HelpChat(hasPlus: hasPlus, onOpenSection: onOpenSection == nil ? nil : { target = $0; open = false }) { steps = $0; open = false }
        }
    }
}

private struct HelpChat: View {
    let hasPlus: Bool
    var onOpenSection: ((AppSection) -> Void)?
    let onShow: ([HelpStep]) -> Void
    private struct Line: Identifiable { let id = UUID(); let mine: Bool; let text: String; var steps: [HelpStep] = []; var topic: AdminTopic? }
    @State private var lines: [Line] = []
    @State private var text = ""
    @Environment(\.dismiss) private var dismiss

    @State private var thinking = false
    /// Sin la función en el servidor no se vuelve a intentar hasta reabrir la app: contesta al momento con lo que sabe.
    @MainActor private static var reachable = true

    private struct Turn: Encodable { let role: String; let content: String }
    private struct Question: Encodable { let question: String; let history: [Turn]; let plus: Bool; let admin: Bool }
    private var admin: Bool { onOpenSection != nil }
    private struct Reply: Decodable { let answer: String; let steps: [HelpStep]?; let section: String? }

    /// La respuesta de la IA (`help-chat`), o nada si no llega a tiempo.
    private func askAI(_ said: String, history: [Turn]) async -> Reply? {
        guard Self.reachable else { return nil }
        let body = Question(question: said, history: history, plus: hasPlus, admin: admin)
        let call = Task { () -> Reply? in
            do { return try await Backend.client.functions.invoke("help-chat", options: FunctionInvokeOptions(body: body)) }
            catch FunctionsError.httpError(let code, _) where code == 404 { Self.reachable = false; return nil }
            catch { return nil }
        }
        let limit = Task { try? await Task.sleep(for: .seconds(admin ? 45 : 15)); call.cancel() }
        defer { limit.cancel() }
        return await call.value
    }

    private func ask() {
        let said = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty, !thinking else { return }
        Haptics.tap()
        text = ""
        let history = lines.suffix(admin ? 10 : 6).map { Turn(role: $0.mine ? "user" : "assistant", content: $0.text) }
        withAnimation(.smooth(duration: 0.3)) { lines.append(Line(mine: true, text: said)); thinking = true }
        Task {
            let reply = await askAI(said, history: history)
            if admin {
                let place = reply == nil ? AdminTopic.find(said) : AdminTopic.all.first { $0.id == reply?.section }
                let answer = reply?.answer ?? place.map { "Eso está en \($0.section.title). \($0.about)" } ?? AdminTopic.unknown
                withAnimation(.smooth(duration: 0.3)) { thinking = false; lines.append(Line(mine: false, text: answer, topic: place)) }
                A11y.announce(answer)
                return
            }
            let topic = HelpTopic.find(said)
            let answer = reply?.answer ?? topic.map { hasPlus ? $0.answer : $0.free ?? $0.answer } ?? HelpTopic.unknown
            let shown = showable(reply.map { $0.steps ?? [] } ?? topic?.steps.map { HelpStep(title: $0) } ?? [])
            withAnimation(.smooth(duration: 0.3)) { thinking = false; lines.append(Line(mine: false, text: answer, steps: shown)) }
            A11y.announce(answer)
        }
    }

    /// Lo que se puede enseñar con tu plan.
    private func showable(_ steps: [HelpStep]) -> [HelpStep] {
        steps.filter { step in step.title == "*" || AppTour.allPages.contains { $0.title == step.title && !(hasPlus ? $0.plus : $0.nutrition) } }
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        said(admin ? AdminTopic.hello : HelpTopic.hello)
                        ForEach(lines) { line in
                            if line.mine {
                                Text(line.text).font(.apBody).foregroundStyle(Palette.onPrimary)
                                    .padding(.horizontal, 16).padding(.vertical, 10)
                                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.foreground))
                                    .padding(.leading, 56).frame(maxWidth: .infinity, alignment: .trailing)
                            } else { said(line.text, steps: line.steps, topic: line.topic) }
                        }
                        if thinking { said("…").phaseAnimator([1, 0.45]) { view, o in view.opacity(o) } animation: { _ in .easeInOut(duration: 0.6) }.accessibilityLabel("Pensando") }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(16).frame(maxWidth: 680).frame(maxWidth: .infinity)
                }
                .onChange(of: lines.count + (thinking ? 1 : 0)) { withAnimation(.smooth(duration: 0.3)) { proxy.scrollTo("end", anchor: .bottom) } }
            }
            .screenBackground()
            .safeAreaInset(edge: .bottom) { field }
            .navigationTitle("Pregúntame").inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { dismiss() }.tint(Palette.foreground) } }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func said(_ text: String, steps: [HelpStep] = [], topic: AdminTopic? = nil) -> some View {
        HStack(alignment: .bottom, spacing: 10) {
            Image(admin ? "cara-tortuga" : "cara-pantera").resizable().scaledToFill().frame(width: 36, height: 36).clipShape(Circle()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(text).font(.apBody).foregroundStyle(Palette.foreground).fixedSize(horizontal: false, vertical: true)
                if !steps.isEmpty {
                    Button("Enséñamelo") { Haptics.tap(); onShow(steps) }.buttonStyle(.pill)
                }
                if let topic { Button("Abrir \(topic.section.title)") { Haptics.tap(); onOpenSection?(topic.section) }.buttonStyle(.pill) }
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Palette.secondary))
            .padding(.trailing, 24)
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            TextField("Escríbeme lo que sea", text: $text).font(.apBody).submitLabel(.send)
                .onSubmit { ask() }
                .padding(.horizontal, 16).frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.secondary))
                .accessibilityLabel("Tu pregunta")
            Button { ask() } label: {
                Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.onPrimary)
                    .frame(width: 48, height: 48).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.foreground))
            }
            .buttonStyle(.plain).disabled(text.isEmpty || thinking).opacity(text.isEmpty || thinking ? 0.4 : 1).accessibilityLabel("Enviar")
        }
        .padding(.horizontal, 16).padding(.vertical, 10).frame(maxWidth: 680).frame(maxWidth: .infinity).background(Palette.background)
    }
}

/// Nutrición minimalista, calcada de `MealsList.tsx` y `BasicNutrition.tsx`: el anillo de calorías
/// con las barras de macros como única protagonista y «Comidas de hoy» como una lista limpia (foto,
/// nombre, plato y kcal con macros en una línea tranquila, y el check). «Regenerar comidas» y
/// «Actualizar mis datos» van en «···»; en Gratis, lo de Plus en una sola fila tranquila.
struct NutritionView: View {
    @State private var offering = false
    @EnvironmentObject private var session: SessionModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Ancho de la ventana: márgenes de móvil en el iPhone y de escritorio en iPad.
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var macros: Macros?
    @State private var meals: [Meal] = []
    @State private var loaded = false

    /// Lo último que se pintó (en memoria, por usuario). La pestaña se vuelve a crear al entrar: con esto el
    /// primer fotograma ya sale relleno, sin el «0 kcal» que luego se rellenaba con animación (parecía un reinicio).
    private struct Memory: Codable { let user: String; let macros: Macros?; let meals: [Meal]; let done: Set<String>; let hasAccess: Bool? }
    @MainActor private static var memory: Memory?

    init() {
        // En memoria o, en frío, la última copia del disco: la pestaña nunca abre con esqueleto.
        let mem = MainActor.assumeIsolated({ Self.memory })
        if let m = mem ?? Snapshots.load(Memory.self, "nutrition-memory") {
            if mem == nil { MainActor.assumeIsolated { Self.memory = m } }
            _macros = State(initialValue: m.macros)
            _meals = State(initialValue: m.meals)
            _done = State(initialValue: mem == nil ? [] : m.done)
            _hasAccess = State(initialValue: m.hasAccess)
            _loaded = State(initialValue: true)
        }
    }

    private func remember() {
        guard let user = session.userIdString else { return }
        let m = Memory(user: user, macros: macros, meals: meals, done: done, hasAccess: hasAccess)
        Self.memory = m
        Snapshots.save(m, "nutrition-memory")
    }
    /// La red ha fallado en todos los intentos: se ofrece reintentar en vez de un vacío falso.
    @State private var failed = false
    /// En Mac el padding horizontal lo pone `RootView` (el `<main>` de la web): aquí 0.
    private var pagePadding: CGFloat {
        #if os(macOS)
        return 0
        #else
        return singleColumn ? 16 : 32
        #endif
    }

    /// Evita dos cargas simultáneas (`.task` + botón de reintentar).
    @State private var loading = false
    @State private var done: Set<String> = []
    /// Foto propia de cada plato (clave: el plato). Sin foto propia, la fila va sin foto.
    @State private var photos: [String: URL] = [:]
    /// Sin comidas: nil = comprobando, true = tiene Plus (se generan), false = aviso de Plus.
    /// Se recuerda por usuario: al volver a abrir no aparece el estado de «preparando» de Plus.
    @State private var hasAccess: Bool?
    /// El acceso guardado se vuelve a confirmar una vez por apertura (por si cambió el plan).
    @State private var accessChecked = false
    /// Mientras el servidor confirma el acceso no se enseña ninguna tarjeta (ni «Preparando…» ni «Sin comidas»).
    @State private var preparing = false
    @State private var generatingHere = false
    @State private var generateFailedHere = false
    @ObservedObject private var access = NutritionAccess.shared
    /// Se rehacen aquí (con «···») o al guardar tus datos en Ajustes.
    private var generating: Bool { generatingHere || access.regenerating }
    private var generateFailed: Bool { generateFailedHere || access.regenerationFailed }
    /// Confirmación de «Regenerar comidas» (como en la web).
    @State private var confirmingNew = false
    /// Plus sin preferencias de comidas: se le preguntan antes de prepararlas (como la web).
    @State private var needsSetup = false
    /// Comida abierta, con sus cifras dentro: en dos estados sueltos la hoja se abría sin ellas.
    private struct OpenMeal: Identifiable { let meal: Meal; let macros: MealMacros?; var id: String { meal.id } }
    @State private var selectedMeal: OpenMeal?
    @State private var setupOpen = false
    /// Nunca ha dicho cuántas comidas hace: se pregunta encima de las suyas, a un toque.
    @State private var asksCount = false
    /// Lo que hace el recorrido, sin guardar nada: comida abierta y marcada.
    @State private var tourOpen = false
    @State private var tourEaten = false
    struct Macros: Codable { let calories: Double?; let protein: Double?; let carbs: Double?; let fats: Double? }
    /// Ingredientes con su peso y gramos de cada macro si la IA los dio; sin macros, la comida
    /// cuenta como una parte igual del día.
    struct Meal: Codable, Hashable, Identifiable {
        let name: String?; let description: String?
        var ingredients: [Ingredient]? = nil
        var protein: Double? = nil; var carbs: Double? = nil; var fats: Double? = nil
        var id: String { name ?? description ?? "Comida" }
    }
    /// Todo opcional: un ingrediente incompleto se descarta sin romper la carga del plan.
    struct Ingredient: Codable, Hashable { let food: String?; let grams: Double?; var unit: String? = nil }
    /// Macros de una comida ya cuadrados con el objetivo del día (enteros).
    struct MealMacros: Equatable { var kcal = 0; var protein = 0; var carbs = 0; var fats = 0 }
    struct Row: Codable { let macros_json: Macros?; let meals_json: [Meal]? }
    static let defaultDish = "Pollo a la plancha con arroz integral y verduras asadas"
    /// Intentos totales al cargar el plan: el primero más dos reintentos automáticos.
    private static let loadAttempts = 3
    /// Espera entre reintentos (backoff creciente) para dejar pasar fallos transitorios.
    private static let retryBackoff: [Duration] = [.milliseconds(400), .milliseconds(1600)]

    private var doneKey: String { HabitWidget.mealsKey(session.userIdString) }

    /// iPhone (o texto muy grande): márgenes de móvil. Nutrición va siempre en una columna.
    private var singleColumn: Bool { sizeClass == .compact || dynamicTypeSize.isAccessibilitySize }

    var body: some View {
        ScrollView {
            // Tarjetas apiladas como en Hoy: el día, las comidas y tus datos. Sin pestañas.
            VStack(alignment: .leading, spacing: 14) {
                GreetingHeader(.nutrition)
                if failed {
                    retryCard
                } else if loaded {
                    content
                } else {
                    // Skeleton en vez de una pantalla vacía mientras llega la red.
                    NutritionSkeleton()
                }
            }
            .padding(.horizontal, pagePadding).padding(.top, 8).padding(.bottom, 24)
            // Una columna en todas partes, como la web: en iPad/Mac no se estira de lado a lado.
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .screenBackground()
        .sheet(isPresented: $setupOpen) {
            if let id = session.userId {
                NutritionSetupView(userId: id) {
                    setupOpen = false
                    needsSetup = false; asksCount = false
                    Task { await generateMeals() }
                }
                .presentationDragIndicator(.visible)
                .presentationBackground(Palette.background)
                #if os(macOS)
                .frame(minWidth: 460, minHeight: 620)
                #endif
            }
        }
        .keeping(photos)
        .sheet(item: $selectedMeal) { open in
            MealDetailSheet(meal: open.meal, image: photos[Self.dish(open.meal)], macros: open.macros)
                .presentationDetents([.medium, .large])
                .presentationBackground(Palette.background)
                #if os(macOS)
                .frame(minWidth: 420, minHeight: 520)
                #endif
        }
        .task {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-previewNutrition") {
                macros = Macros(calories: 2700, protein: 170, carbs: 330, fats: 90)
                meals = [
                    Meal(name: "Desayuno", description: "Avena con yogur griego, arándanos y almendras", protein: 40, carbs: 62, fats: 14),
                    Meal(name: "Comida", description: "Pollo a la plancha con arroz integral y verduras", protein: 52, carbs: 78, fats: 20),
                    Meal(name: "Merienda", description: "Tostada con pavo y aguacate", protein: 22, carbs: 28, fats: 12),
                    Meal(name: "Cena", description: "Salmón al horno con patata y ensalada", protein: 42, carbs: 60, fats: 26),
                ]
                done = ["Desayuno", "Comida"]
                hasAccess = true
                loaded = true
                return
            }
            #endif
            await load()
        }
        // Plus puesto o quitado con la pantalla ya abierta.
        .onChange(of: access.isOn) { _, on in hasAccess = on; accessChecked = false; Task { await load() } }
        .onTourTap(true) { tap in
            guard tap == "meal" || tap == "mealCheck" else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { if tap == "meal" { tourOpen = true } else { tourEaten = true } }
            Task {
                try? await Task.sleep(for: .milliseconds(2400))
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.35)) { tourOpen = false; tourEaten = false }
            }
        }
        // Como pestaña sigue viva: al aplicar el escáner u otro cambio del plan, relee macros y comidas.
        .onReceive(NotificationCenter.default.publisher(for: .refreshSection)) { _ in Task { await load() } }
    }

    /// Lo que Plus añade a Nutrición, en una sola fila (`NUTRITION_PLUS_ROW` de la web): solo funciones reales.
    static let plusRowTitle = "Comidas de cada día"
    static let plusRowDetail = "Ajustadas a tus macros y a lo que te gusta."
    /// Vista previa de Plus en Gratis: platos de ejemplo (se marcan como «Ejemplo», nunca como suyos).
    static let plusPreview: [(String, String, String)] = [
        ("Desayuno", "Avena con yogur griego, arándanos y almendras", "580"),
        ("Comida", "Pollo a la plancha con arroz integral y verduras", "720"),
        ("Cena", "Salmón al horno con patata y ensalada", "640"),
    ]
    /// Aviso de los objetivos estimados, bajo el anillo (`NUTRITION_ESTIMATE_NOTE` de la web).
    static let estimateNote = "Estimación según tus datos y objetivo. No sustituye una valoración nutricional individual."
    /// Error de red (`NUTRITION_LOAD_ERROR` de la web).
    static let loadErrorTitle = "No hemos podido cargar tu plan"
    static let loadErrorMessage = "Revisa tu conexión y vuelve a intentarlo. Tus datos siguen guardados."
    /// Textos de Plus sin comidas y de las filas (`MEALS_COPY` de la web).
    static let preparingTitle = "Preparando tus comidas…"
    static let preparingDetail = "Con tus macros y lo que te gusta."
    static let readyTitle = "Tus comidas de hoy"
    static let readyDetail = "Te las preparamos con tus macros y lo que te gusta."
    static let readyAction = "Preparar mis comidas"
    static let changeMeals = "Cambiar mis comidas"
    static let countTitle = "¿Cuántas comidas quieres al día?"
    static let regenerateFailed = "Tus comidas siguen aquí. Prueba a regenerarlas en unos minutos."
    static let weightTitle = "Añade tu peso"
    static let weightDetail = "Con tu peso calculamos tus macros. Hasta entonces, las comidas son orientativas."

    /// Ajustes, para revisar peso y objetivo (como `onOpenProfile` / `onEdit` en la web).
    private func openSettings() {
        Haptics.tap()
        // Directo a «Tus datos y objetivo» (antes dejaba en el índice de Ajustes).
        SettingsPage.datos.open()
    }

    /// Nutrición en Gratis: lo de Plus en una sola fila tranquila bajo el anillo (icono en su losa,
    /// título, una línea y la insignia Plus), como `NutritionPlusSection` en la web, y el botón que abre la
    /// oferta: aquí se llega desde «Ver Plus» de Hoy. La compra es con Apple, sin pagos externos.
    private var plusRow: some View {
        // Rediseño 12-2026: lo que da Plus, enseñado con su propio diseño. «INCLUIDO EN PLUS», el titular y
        // tres filas de ejemplo (marcadas como tal) que se funden hacia abajo.
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Self.plusRowTitle).font(.apTitle3)
                    Text(Self.plusRowDetail).font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                PlusBadge()
            }
            Text("Ejemplo de un día").font(.apFootnote).foregroundStyle(Palette.muted).accessibilityHidden(true)
            VStack(spacing: 0) {
                ForEach(Self.plusPreview, id: \.0) { moment, dish, kcal in
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(moment).font(.apHeadline)
                            Text(dish).font(.apSubhead).foregroundStyle(Palette.muted).rowLine()
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(kcal).font(.figure(size: 22)).monospacedDigit()
                            Text("kcal").font(.apFootnote).foregroundStyle(Palette.muted)
                        }
                    }
                    .padding(.vertical, 12)
                }
            }
            .mask(LinearGradient(colors: [.black, .black.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            Button("Ver Autopilot Plus") { Haptics.tap(); offering = true }.buttonStyle(.pill)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
        .accessibilityElement(children: .contain)
        .sheet(isPresented: $offering) { PlusView() }
    }

    @ViewBuilder private var content: some View {
        let p = macros?.protein ?? 0, c = macros?.carbs ?? 0, f = macros?.fats ?? 0
        let energy = p * 4 + c * 4 + f * 9
        let kcal = NutritionMath.kcal(calories: macros?.calories, energy: energy)
        let hasMeals = !meals.isEmpty
        let showTargets = macros != nil && kcal > 0
        if !hasMeals && kcal <= 0 {
            // Sin peso no hay macros: se pide aquí mismo (gratis), nunca una pantalla sin salida.
            if let id = session.userId { MacrosWeightCard(userId: id) { await load() } }
            // Sin Plus (la RLS no deja leer el plan): lo de Plus debajo, como la web.
            if hasAccess == false { plusRow }
        } else {
            // Primero el día en un anillo; debajo, tus comidas. Sin comidas, la invitación a prepararlas.
            if showTargets {
                nutritionHero(kcal: kcal, p: p, c: c, f: f, eaten: hasMeals ? eatenToday : nil)
            } else if hasMeals {
                mealsSummary
            }
            if hasMeals {
                EmptyView()
            } else if needsSetup, session.userId != nil {
                // Primera vez con Plus: una invitación; las preguntas van en su hoja, no en medio de la pantalla.
                MealCover(title: NutritionSetupView.title, lines: [NutritionSetupView.detail],
                          action: ("Empezar", nil, { Haptics.tap(); setupOpen = true }))
            } else if hasAccess != false {
                if generating || hasAccess == nil || preparing {
                    // «Preparando…» cubre tanto la reconfirmación (ya sabíamos que es Plus por
                    // caché) como la primerísima vez sin caché: nunca una pantalla en blanco.
                    MealCover(title: Self.preparingTitle, lines: [Self.preparingDetail], loading: true)
                } else {
                    MealCover(title: Self.readyTitle, lines: [Self.readyDetail],
                              action: (Self.readyAction, nil, { Haptics.tap(); Task { await generateMeals() } }))
                }
            }
            if hasMeals && macros == nil { macroNotice }
            if hasMeals {
                if asksCount, !generating { countCard }
                mealsSection
            } else if hasAccess == false {
                // Como `NutritionPlusSection` de la web; en iOS sin enlace a pagos externos.
                plusRow
            }
            if showTargets { estimateNoteView }
        }
    }

    /// Al final de la pantalla, el aviso de que es una estimación (`NutritionEstimateNote` en la web).
    private var estimateNoteView: some View {
        Text(Self.estimateNote).font(.apFootnote).foregroundStyle(Palette.muted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
    }

    /// «···»: lo secundario de Nutrición. Con comidas va en su tarjeta; sin ellas, en la de calorías.
    private func moreMenu(meals: Bool) -> some View {
        Menu {
            if meals {
                Button { Haptics.selection(); setupOpen = true } label: {
                    Label(Self.changeMeals, systemImage: "slider.horizontal.3")
                }
                Button { Haptics.selection(); confirmingNew = true } label: {
                    Label("Regenerar comidas", systemImage: "arrow.triangle.2.circlepath")
                }
            }
            Button { openSettings() } label: {
                Label("Actualizar mis datos", systemImage: "person")
            }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Palette.muted)
                .frame(width: 44, height: 44).contentShape(Circle())
        }
        #if os(macOS)
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        #endif
        .padding(.trailing, -12)
        .tourTarget(meals ? "mealMenu" : nil)
        .accessibilityLabel(meals ? "Más opciones de las comidas" : "Más opciones")
    }

    /// Mientras se rehacen, las de antes respiran apagadas: se nota que está trabajando en ellas.
    private struct Remaking: ViewModifier {
        let on: Bool
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        func body(content: Content) -> some View {
            content.phaseAnimator(on && !reduceMotion ? [0.55, 0.25] : [on ? 0.4 : 1]) { view, opacity in view.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.9) }
                .allowsHitTesting(!on)
        }
    }

    /// Pone las comidas; si son otras de las que se veían, con su entrada y una vibración.
    private func show(_ new: [Meal]) {
        guard loaded, !meals.isEmpty, new != meals, !new.isEmpty else { meals = new; return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.45)) { meals = new }
        Haptics.success()
    }

    /// «¿Cuántas comidas quieres al día?»: un toque la guarda y rehace el día (`MealCountCard` en la web).
    private var countCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Self.countTitle).font(.apHeadline).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                ForEach(FoodPrefs.counts, id: \.self) { n in
                    Button { Task { await choose(n) } } label: {
                        Text("\(n)").font(.apHeadline.monospacedDigit()).frame(maxWidth: .infinity, minHeight: 46)
                            .background(Palette.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain).accessibilityLabel("\(n) comidas al día")
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
    }

    private func choose(_ n: Int) async {
        guard let id = session.userId else { return }
        Haptics.tap()
        withAnimation(.snappy) { asksCount = false; generatingHere = true }
        guard await FoodPrefs.saveCount(n, userId: id) else {
            Haptics.error()
            withAnimation(.snappy) { asksCount = true; generatingHere = false }
            return
        }
        await generateMeals()
    }

    /// Con comidas ya hechas, se mira una vez si alguna vez dijo cuántas quiere.
    private func checkCount(_ id: UUID) async {
        struct Prefs: Decodable { let nutrition_preferences: String? }
        guard let prefs: Prefs = try? await Backend.client.from("onboarding").select("nutrition_preferences").eq("user_id", value: id).single().execute().value else { return }
        withAnimation(.snappy) { asksCount = FoodPrefs.readCount(prefs.nutrition_preferences ?? "") == nil }
    }

    /// Comidas sin macros personalizados: aviso tranquilo con «Añadir peso» (como `QuietNotice` en la web).
    private var macroNotice: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Self.weightTitle).font(.apHeadline)
            Text(Self.weightDetail).font(.apSubhead).foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
            Button("Añadir peso") { openSettings() }
                .buttonStyle(.pillSecondary)
                .padding(.top, 12)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    /// «Comidas de hoy», en una sola tarjeta como «Tu semana»: el título con lo hecho y «···»
    /// («Regenerar comidas» y «Actualizar mis datos»), y una fila por comida.
    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 4) {
                Text("Comidas de hoy").font(.apHeadline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if !generating {
                    Text("\(doneCount) de \(meals.count)").font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                        .contentTransition(.numericText())
                }
                if generating {
                    HStack(spacing: 8) {
                        BrandLoader(size: 16)
                        Text("Regenerando…").font(.apFootnote).foregroundStyle(Palette.muted)
                    }
                    .frame(minHeight: 44)
                    .accessibilityElement(children: .combine)
                } else {
                    moreMenu(meals: true)
                }
            }
            .padding(.top, 4)
            VStack(spacing: 0) {
                let split = perMeal
                ForEach(Array(meals.enumerated()), id: \.offset) { i, meal in
                    mealRow(meal, own: split.indices.contains(i) ? split[i] : nil, last: i == meals.count - 1)
                        // Las nuevas entran una detrás de otra: se ve que han cambiado, no aparecen de golpe.
                        .id("\(i)·\(Self.dish(meal))")
                        .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)).animation(.smooth(duration: 0.45).delay(Double(i) * 0.09)), removal: .identity))
                }
            }
            .modifier(Remaking(on: generating))
            // Fotos de todas las comidas en paralelo una vez pintada la lista (antes, un bloque vacío).
            .task { await prefetchPhotos() }
            if generateFailed && !generating {
                Text(Self.regenerateFailed)
                    .font(.apFootnote).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 16)
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
        .alert("¿Regenerar tus comidas?", isPresented: $confirmingNew) {
            Button("Ahora no", role: .cancel) {}
            Button("Regenerar comidas") { Task { await generateMeals() } }
        } message: {
            Text("Recalcularemos el plan de comidas con tus datos actuales y sustituirá a las comidas guardadas cuando termine. El plan de entrenamiento no cambia.")
        }
    }

    /// Error de red: un vacío aquí parecería «no tienes plan», así que se dice con calma y se reintenta.
    private var retryCard: some View {
        RetryStateView(title: Self.loadErrorTitle, message: Self.loadErrorMessage,
                       hint: "Vuelve a pedir tu plan de comidas") {
            // Mientras se repite la petición vuelve el skeleton.
            failed = false
            Task { await load() }
        }
    }

    private var doneCount: Int { meals.filter { done.contains($0.name ?? "Comida") }.count }

    /// Lo primero de Nutrición (`NutritionHero.tsx`): el mismo anillo que en Hoy, en grande, repartido entre proteína,
    /// hidratos y grasas, y los gramos de cada uno. Con comidas, cada tramo se llena con lo que vas marcando.
    private func nutritionHero(kcal: Double, p: Double, c: Double, f: Double, eaten: MealMacros?) -> some View {
        let left = eaten.map { max(0, Int(kcal.rounded()) - $0.kcal) }
        let started = (eaten?.kcal ?? 0) > 0
        let rows: [(name: String, grams: Double, eaten: Int, energy: Double)] = [
            ("Proteína", p, eaten?.protein ?? 0, p * 4), ("Hidratos", c, eaten?.carbs ?? 0, c * 4), ("Grasas", f, eaten?.fats ?? 0, f * 9),
        ]
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 20)) : AnyLayout(HStackLayout(spacing: 24))
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Text("Calorías").font(.apHeadline).accessibilityAddTraits(.isHeader)
                Spacer()
                if let left {
                    Text(left == 0 ? "Día completo" : "Quedan \(NumberText.grouped(Double(left)))")
                        .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                        .contentTransition(.numericText()).animation(reduceMotion ? nil : .smooth(duration: 0.5), value: left)
                } else {
                    moreMenu(meals: false).padding(.vertical, -12)
                }
            }
            layout {
                ZStack {
                    let total = max(1, rows.reduce(0) { $0 + $1.energy })
                    ForEach(0..<3, id: \.self) { i in
                        let start = rows[..<i].reduce(0) { $0 + $1.energy } / total + 0.02
                        let end = max(start, start + rows[i].energy / total - 0.04)
                        let done = eaten == nil ? 1 : rows[i].grams > 0 ? min(1, Double(rows[i].eaten) / rows[i].grams) : 0
                        Circle().trim(from: start, to: end).stroke(Self.splitShades[i].opacity(0.26), style: StrokeStyle(lineWidth: 13, lineCap: .round))
                        // Siempre puesto: así el primer tramo crece en vez de aparecer lleno.
                        Circle().trim(from: start, to: start + (end - start) * max(done, 0.001)).stroke(Self.splitShades[i], style: StrokeStyle(lineWidth: 13, lineCap: .round))
                            .opacity(done > 0 ? 1 : 0)
                    }
                    .rotationEffect(.degrees(-90))
                    VStack(spacing: 3) {
                        Text(NumberText.grouped(started ? Double(eaten?.kcal ?? 0) : kcal)).font(.inter(size: 30, weight: .bold, relativeTo: .title).monospacedDigit())
                            .contentTransition(.numericText())
                        Text(started ? "de \(NumberText.grouped(kcal)) kcal" : "kcal al día").font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                    .lineLimit(1).minimumScaleFactor(0.6).padding(20)
                }
                .padding(6.5).frame(width: 148, height: 148)
                .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: eaten)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(eaten.map { "\($0.kcal) de \(Int(kcal.rounded())) kilocalorías" } ?? "Objetivo de \(Int(kcal.rounded())) kilocalorías al día")
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(0..<3, id: \.self) { i in
                        let row = rows[i], goal = NumberText.grouped(row.grams)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Circle().fill(Self.splitShades[i]).frame(width: 8, height: 8)
                                Text(row.name).font(.apFootnote).foregroundStyle(Palette.muted)
                            }
                            (started ? Text("\(row.eaten)") + Text(" de \(goal) g").font(.apSubhead).foregroundStyle(Palette.muted) : Text("\(goal) g"))
                                .font(.apTitle3).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                                .contentTransition(.numericText()).animation(reduceMotion ? nil : .smooth(duration: 0.5), value: row.eaten)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(eaten == nil ? "\(row.name): objetivo diario de \(goal) gramos" : "\(row.name): \(row.eaten) de \(goal) gramos")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Resumen de hoy")
    }

    /// Lo marcado hoy, con el reparto exacto del plan (nil sin objetivos).
    private var eatenToday: MealMacros? {
        let split = perMeal
        guard !split.isEmpty else { return nil }
        return zip(meals, split)
            .filter { done.contains($0.0.name ?? "Comida") || (tourEaten && $0.0 == meals.first) }
            .reduce(MealMacros()) { s, m in MealMacros(kcal: s.kcal + m.1.kcal, protein: s.protein + m.1.protein, carbs: s.carbs + m.1.carbs, fats: s.fats + m.1.fats) }
    }

    /// Cada macro en su color, el mismo que en Hoy (`SPLIT_SHADES` en la web).
    static let splitShades = Palette.macros

    /// Avance a todo el ancho, como los tramos de «Comidas» en Hoy.
    private func fillBar(_ ratio: Double, height: CGFloat) -> some View {
        let value = max(0, min(1, ratio))
        return GeometryReader { geo in
            Capsule().fill(Palette.secondary)
                .overlay(alignment: .leading) {
                    Capsule().fill(Palette.brandGold).frame(width: value > 0 ? max(height, geo.size.width * value) : 0)
                        .animation(reduceMotion ? nil : .snappy, value: value)
                }
        }
        .frame(height: height)
    }

    /// Comidas sin objetivos todavía: cuántas llevas y cuántas quedan, con la misma tarjeta.
    private var mealsSummary: some View {
        let remaining = meals.count - doneCount
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Text("Hoy").font(.apHeadline).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(remaining == 0 ? "Día completo" : "Te \(remaining == 1 ? "queda" : "quedan") \(remaining) \(remaining == 1 ? "comida" : "comidas")")
                    .font(.apSubhead).foregroundStyle(Palette.muted)
            }
            ProgressFigure(value: "\(doneCount)", unit: "de \(meals.count) \(meals.count == 1 ? "comida" : "comidas")")
            fillBar(Double(doneCount) / Double(max(meals.count, 1)), height: 8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(doneCount) de \(meals.count) comidas hechas hoy")
    }

    /// Línea tranquila de cada comida, detrás de sus kcal: «P 40 g · H 62 g · G 14 g» (`mealMacroDetail` en la web).
    static func macroDetail(_ m: MealMacros) -> String {
        "P \(m.protein) g · H \(m.carbs) g · G \(m.fats) g"
    }

    /// Lo mismo para VoiceOver (`mealMacroLabel` en la web).
    static func macroLabel(_ m: MealMacros) -> String {
        "\(NumberText.grouped(Double(m.kcal))) kcal: \(m.protein) g de proteína, \(m.carbs) g de hidratos y \(m.fats) g de grasas"
    }

    /// Fila de «Comidas de hoy»: abre el detalle guardado al tocar el plato y marca la comida desde
    /// el check independiente.
    private func mealRow(_ meal: Meal, own: MealMacros?, last: Bool) -> some View {
        let name = meal.name ?? "Comida"
        let isDone = done.contains(name) || (tourEaten && meal == meals.first)
        let first = meal == meals.first
        return VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Button {
                    Haptics.tap()
                    selectedMeal = OpenMeal(meal: meal, macros: own)
                } label: {
                    HStack(alignment: .center, spacing: 12) {
                        // El icono de su momento, el mismo estilo en todas: la foto del plato, dentro.
                        RoundIcon(symbol: Self.symbol(name), size: 54)
                        .opacity(isDone ? 0.5 : 1)
                        .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(name).font(.apHeadline).frame(maxWidth: .infinity, alignment: .leading)
                                if let own {
                                    Text("\(NumberText.grouped(Double(own.kcal))) kcal").font(.apSubhead.monospacedDigit()).fixedSize()
                                        .accessibilityHidden(true)
                                }
                            }
                            .foregroundStyle(isDone ? Palette.muted : Palette.foreground)
                            if let d = meal.description, !d.isEmpty {
                                Text(d).font(.apSubhead).foregroundStyle(Palette.muted).rowLine()
                            }
                            if let own {
                                Text(Self.macroDetail(own)).font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                                    .lineLimit(1).minimumScaleFactor(0.8)
                                    .accessibilityLabel(Self.macroLabel(own))
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tourTarget(first ? "meal" : nil)
                .accessibilityLabel("Ver detalle de \(name)")
                .accessibilityHint("Muestra ingredientes y valores nutricionales")

                Button { toggle(name) } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isDone ? Palette.brandGold : Palette.foreground.opacity(0.10))
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(isDone ? Palette.onGold : Palette.muted.opacity(0.6))
                    }
                    .frame(width: 30, height: 30)
                    .animation(reduceMotion ? nil : .snappy, value: isDone)
                    .accessibilityHidden(true)
                    .frame(width: 44, height: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .tourTarget(first ? "mealCheck" : nil)
                .accessibilityLabel("\(isDone ? "Desmarcar" : "Marcar") \(name) como hecha")
                .accessibilityAddTraits(isDone ? .isSelected : [])
                .accessibilityValue(isDone ? "Hecha" : "Pendiente")
            }
            .padding(.vertical, 8)
            if first, tourOpen {
                Text(Self.recipe(meal)).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 66).padding(.bottom, 12).transition(.opacity)
            }
            if !last { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 66) }
        }
    }

    /// «Pan 80 g · Huevos 120 g»: lo que enseña el recorrido al tocar una comida.
    private static func recipe(_ meal: Meal) -> String {
        let parts = (meal.ingredients ?? []).compactMap { item in item.food.map { food in (item.grams ?? 0) > 0 ? "\(food) \(Progression.kgText(item.grams ?? 0)) \(item.unit == "ml" ? "ml" : "g")" : food } }
        return parts.isEmpty ? meal.description ?? "" : parts.joined(separator: " · ")
    }

    /// Icono de cada momento del día (`mealIcon` en la web).
    private static func symbol(_ name: String) -> String {
        let n = name.lowercased()
        if n.contains("desayuno") { return "cup.and.saucer" }
        if n.contains("cena") { return "frying.pan" }
        if n.contains("merienda") || n.contains("snack") || n.contains("media") { return "carrot" }
        return "fork.knife"
    }

    private func toggle(_ name: String) {
        let wasDone = done.contains(name)
        if wasDone {
            done.remove(name)
            Haptics.selection()
        } else {
            done.insert(name)
            // Al completar todas las comidas del día, un éxito claro (como el checklist del entreno).
            if !meals.isEmpty && done.count == meals.count { Haptics.success() } else { Haptics.tap() }
        }
        if let data = try? JSONEncoder().encode(Array(done)) { UserDefaults.standard.set(data, forKey: doneKey) }
        HabitWidget.eaten(Array(done))
        remember()
        // Marcar una comida dice qué ha pasado y se puede deshacer (desmarcar ya es inmediato).
        if !wasDone { UndoCenter.shared.show("\(name) \(name.hasSuffix("o") ? "hecho" : "hecha")") { toggle(name) } }
    }

    private func load() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }

        // La memoria es de otra cuenta: se descarta y se carga como la primera vez.
        if let m = Self.memory, m.user != session.userIdString {
            Self.memory = nil; macros = nil; meals = []; done = []; loaded = false
        }
        // Lo marcado del día es local: se pinta de inmediato y no depende de la red.
        _ = HabitWidget.collectMeals(session.userIdString)
        done = HabitWidget.mealsDone(session.userIdString)
        guard let id = session.userId else { loaded = true; failed = false; return }
        if access.isOn { hasAccess = true }
        if hasAccess == nil { hasAccess = UserDefaults.standard.object(forKey: NutritionAccess.key(id)) as? Bool }

        // La última copia del plan se pinta al instante; la red la sustituye después.
        if !loaded, let cached = Snapshots.load(Row.self, Self.cacheKey(id)) {
            macros = cached.macros_json
            // Comidas guardadas solo si lo último que dijo el servidor fue Plus: sin saberlo
            // (primera apertura tras actualizar) o sin Plus, nunca asoman comidas de otra época.
            meals = hasAccess == true ? (cached.meals_json ?? []) : []
            photos = Self.cachedPhotos(meals)
            loaded = true
        }

        do {
            let row = try await fetchPlan(id)
            // Sin Plus la RLS no deja leer el plan: los macros se calculan con el onboarding
            // (misma fórmula que `resolveNutritionPreview` de la web). Los macros son siempre gratis.
            // Se calcula aparte y se publica una vez: sin un instante de «Calcula tus macros».
            var fresh = row?.macros_json
            if fresh?.protein == nil && fresh?.calories == nil { fresh = await estimatedMacros(id) }
            macros = fresh
            // Que el servidor devuelva comidas no es tener Plus: una cuenta de administrador las lee siempre. Solo lo
            // decide `NutritionAccess`.
            let plates = row?.meals_json ?? []
            if !plates.isEmpty { if access.isOn { hasAccess = true } else { await confirmAccess() } }
            show(access.isOn ? plates : [])
            if !meals.isEmpty { Task { await checkCount(id) } }
            // La copia en disco es lo que se ve ahora, también sin fila: así no reaparecen al
            // abrir comidas viejas (de cuando había Plus) que el servidor ya no devuelve.
            Snapshots.save(Row(macros_json: macros, meals_json: meals), Self.cacheKey(id))
            // Las fotos ya guardadas se pintan en el primer frame: sin parpadeo ni salto.
            photos = Self.cachedPhotos(meals)
            loaded = true
            failed = false
            remember()
            if meals.isEmpty && !accessChecked {
                // Sin comidas: con Plus se generan solas (el servidor vuelve a comprobar el acceso).
                // Lo decide el servidor: si responde «no_access», toca el aviso de Plus.
                accessChecked = true
                preparing = true
                await prepareMeals(id)
                preparing = false
                // Si se cerró a mitad (p. ej. al abrir Ajustes), se vuelve a comprobar al volver.
                if Task.isCancelled { accessChecked = false }
            }
        } catch {
            // Si la vista se cerró a mitad de la carga no hay error que enseñar.
            if Task.isCancelled { return }
            // Con datos ya cargados se mantienen; sin datos es un fallo de red real.
            if macros == nil && meals.isEmpty { failed = true } else { loaded = true }
        }
    }

    /// Copia en disco del plan por usuario (macros y comidas).
    static func cacheKey(_ id: UUID) -> String { "nutrition|\(id.uuidString.lowercased())" }

    /// «Sin acceso» también sale si la comprobación falla un instante: quien decide es `NutritionAccess`.
    private func confirmAccess() async {
        await access.refresh(session.userId)
        hasAccess = access.isOn
    }

    /// Primero el servidor confirma el acceso (sin generar nada): con Plus, si nunca dijo qué le
    /// gusta comer se le pregunta y, si ya lo dijo, se preparan las comidas.
    private func prepareMeals(_ id: UUID) async {
        struct Prefs: Decodable { let nutrition_preferences: String? }
        struct Result: Decodable { let reason: String? }
        // Las dos llamadas son independientes (el resultado de `hasPrefs` solo se usa después de
        // confirmar el acceso): en paralelo se corta a la mitad el tiempo de esta comprobación.
        async let prefsCall: Prefs? = try? await Backend.client.from("onboarding").select("nutrition_preferences")
            .eq("user_id", value: id).single().execute().value
        async let resultCall: Result? = try? await Backend.client.functions.invoke("sync-nutrition-macros", options: FunctionInvokeOptions(body: [String: String]()))
        let (prefs, result) = await (prefsCall, resultCall)
        // Sin saber cuántas comidas quiere (o qué le gusta), primero se le pregunta.
        let stored = prefs?.nutrition_preferences ?? ""
        let hasPrefs = FoodPrefs.readCount(stored) != nil && !FoodPrefs.readLikes(stored).isEmpty
        // Sin respuesta (red) no se decide nada: nunca se enseña lo de Plus a quien no lo tiene.
        guard let result else { return }
        if result.reason == "no_access" { await confirmAccess(); return }
        await confirmAccess()
        guard hasAccess == true else { return }
        guard hasPrefs else { needsSetup = true; return }
        // Una vez al día como mucho: si ya se intentó hoy, queda «Volver a intentarlo».
        if Self.claimAutoGenerate(id) { await generateMeals() } else { generateFailedHere = true }
    }

    /// Las comidas con IA cuestan dinero: la preparación automática se intenta como mucho una vez
    /// al día por cuenta (como `claimMealsAutoGenerate` en la web). Los botones no pasan por aquí.
    private static func claimAutoGenerate(_ id: UUID) -> Bool {
        let key = "meals-autogen.\(id.uuidString.lowercased())"
        let today = LocalDate.string()
        if UserDefaults.standard.string(forKey: key) == today { return false }
        UserDefaults.standard.set(today, forKey: key)
        return true
    }

    /// Comidas del día con las preferencias del onboarding (`sync-nutrition-macros`, igual que la web).
    private func generateMeals() async {
        struct Body: Encodable { let regenerate_meals = true }
        struct Result: Decodable { let meals_updated: Bool?; let reason: String? }
        generatingHere = true; generateFailedHere = false
        let result: Result? = try? await Backend.client.functions.invoke("sync-nutrition-macros", options: FunctionInvokeOptions(body: Body()))
        generatingHere = false
        if result?.reason == "no_access" { await confirmAccess(); generateFailedHere = hasAccess == true; return }
        if result != nil { await confirmAccess() }
        guard result?.meals_updated == true, let id = session.userId, let row = (try? await fetchPlan(id)) ?? nil else { generateFailedHere = true; return }
        // Copia en disco al día, como `load()`: sin red se abren las comidas nuevas, no las viejas.
        Snapshots.save(row, Self.cacheKey(id))
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { macros = row.macros_json }
        show(row.meals_json ?? [])
        photos = Self.cachedPhotos(meals)
    }

    /// Objetivo estimado con peso, sexo y objetivo del onboarding: kcal y proteína como la web;
    /// grasas al 25 % de las kcal y el resto en carbohidratos.
    private func estimatedMacros(_ id: UUID) async -> Macros? {
        guard let e = await MacroEstimate.load(userId: id) else { return nil }
        return Macros(calories: e.kcal, protein: e.p, carbs: e.c, fats: e.f)
    }

    /// Plan con reintentos y backoff: un fallo transitorio de red no debe dejar macros
    /// ni comidas vacíos para siempre.
    private func fetchPlan(_ id: UUID) async throws -> Row? {
        var lastError: Error?
        for attempt in 0..<Self.loadAttempts {
            if attempt > 0 {
                try? await Task.sleep(for: Self.retryBackoff[min(attempt - 1, Self.retryBackoff.count - 1)])
                if Task.isCancelled { throw CancellationError() }
            }
            do {
                let rows: [Row] = try await Backend.client.from("nutrition_plan").select("macros_json, meals_json")
                    .eq("user_id", value: id).limit(1).execute().value
                return rows.first
            } catch {
                lastError = error
            }
        }
        throw lastError ?? URLError(.unknown)
    }

    /// Plato de la comida: la clave de su foto.
    static func dish(_ meal: Meal) -> String { meal.description ?? meal.name ?? "Comida" }

    /// Fotos propias ya guardadas, sin red, para pintarlas en el primer frame.
    static func cachedPhotos(_ meals: [Meal]) -> [String: URL] {
        var found: [String: URL] = [:]
        for meal in meals {
            let dish = dish(meal)
            if let url = AiCover.cachedMeal(dish) { found[dish] = url }
        }
        return found
    }

    /// Fotos de las comidas a la vez; `CoverStore` garantiza una sola petición por plato.
    /// Solo se guardan las propias de cada plato: sin foto propia, la fila va sin foto.
    private func prefetchPhotos() async {
        let dishes = Set(meals.map(Self.dish).filter { photos[$0] == nil })
        guard !dishes.isEmpty else { return }
        let found = await withTaskGroup(of: (String, URL?).self, returning: [String: URL].self) { group in
            for dish in dishes {
                group.addTask { (dish, await AiCover.ownMeal(dish)) }
            }
            var found: [String: URL] = [:]
            for await (dish, url) in group { if let url { found[dish] = url } }
            return found
        }
        if !Task.isCancelled { photos.merge(found) { _, new in new } }
    }

    /// Macros de cada comida cuadrados con el objetivo (como `mealMacros.ts`); vacío sin objetivo.
    private var perMeal: [MealMacros] {
        guard !meals.isEmpty, let m = macros else { return [] }
        let p = m.protein ?? 0, c = m.carbs ?? 0, f = m.fats ?? 0
        let kcal = NutritionMath.kcal(calories: m.calories, energy: p * 4 + c * 4 + f * 9)
        guard kcal > 0 else { return [] }
        return Self.mealMacros(meals, kcal: kcal, protein: p, carbs: c, fats: f)
    }

    /// Reparte proteína, carbos y grasas entre las comidas (en la proporción de la IA o a partes
    /// iguales) y las kcal según su energía: todo suma exactamente el objetivo del día.
    static func mealMacros(_ meals: [Meal], kcal: Double, protein: Double, carbs: Double, fats: Double) -> [MealMacros] {
        let p = splitExact(protein, weights(meals) { $0.protein })
        let c = splitExact(carbs, weights(meals) { $0.carbs })
        let f = splitExact(fats, weights(meals) { $0.fats })
        let k = splitExact(kcal, meals.indices.map { Double(p[$0] * 4 + c[$0] * 4 + f[$0] * 9) })
        return meals.indices.map { MealMacros(kcal: k[$0], protein: p[$0], carbs: c[$0], fats: f[$0]) }
    }

    private static func weights(_ meals: [Meal], _ value: (Meal) -> Double?) -> [Double] {
        let own = meals.allSatisfy { value($0).map { $0.isFinite && $0 >= 0 } ?? false }
        return meals.map { own ? value($0) ?? 1 : mealShare($0.name ?? "") }
    }

    /// Peso de la comida en el día sin gramos de la IA (como `mealShare` en la web): desayuno,
    /// comida y cena llevan más que los tentempiés; antes todas salían idénticas.
    static func mealShare(_ name: String) -> Double {
        let n = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es")).lowercased()
        let has: (String) -> Bool = { n.range(of: $0, options: .regularExpression) != nil }
        if has("media manana|merienda|snack|tentempie|picoteo|recena|pre.?entreno|post.?entreno|batido") { return 1 }
        if has("almuerzo|comida") { return 3 }
        if has("desayuno|cena") { return 2.5 }
        return 1.5
    }

    /// Reparte `total` (redondeado) en enteros proporcionales a `weights` que suman exactamente `total`.
    static func splitExact(_ total: Double, _ weights: [Double]) -> [Int] {
        guard !weights.isEmpty else { return [] }
        let target = max(0, Int(total.rounded()))
        let sum = weights.reduce(0, +)
        let ws = sum > 0 ? weights : weights.map { _ in 1 }
        let wsum = sum > 0 ? sum : Double(ws.count)
        let raw = ws.map { Double(target) * $0 / wsum }
        var out = raw.map { Int($0.rounded(.down)) }
        var rest = target - out.reduce(0, +)
        // Mayor resto primero; a igualdad, la comida anterior (igual que la web).
        let order = raw.indices.sorted { a, b in
            let fa = raw[a] - raw[a].rounded(.down), fb = raw[b] - raw[b].rounded(.down)
            return fa != fb ? fa > fb : a < b
        }
        var k = 0
        while rest > 0 { out[order[k % order.count]] += 1; k += 1; rest -= 1 }
        return out
    }
}

/// Esqueleto de Nutrición mientras llega la red: resumen y comidas como bloques que laten
/// suavemente, para que la pantalla no aparezca vacía ni dé un salto al cargar.
/// Detalle de una comida usando sus datos guardados: foto, ingredientes medidos y reparto estimado
/// de macros. No ofrece edición porque el plan no guarda cantidades editables.
private struct MealDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let meal: NutritionView.Meal
    let image: URL?
    let macros: NutritionView.MealMacros?

    private var ingredients: [NutritionView.Ingredient] {
        (meal.ingredients ?? []).filter { ($0.food ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(meal.name ?? "Comida").font(.heading(32, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                            if let description = meal.description, !description.isEmpty {
                                Text(description).font(.apSubhead).foregroundStyle(Palette.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    if let image {
                        // La foto rellena un hueco ya medido: a su tamaño ensanchaba la hoja y cortaba los textos.
                        Color.clear.aspectRatio(4/3, contentMode: .fit).frame(maxWidth: .infinity)
                            .overlay {
                                CachedAsyncImage(url: image, maxSide: MediaSizing.hero) { photo in
                                    photo.resizable().scaledToFill()
                                } placeholder: { Palette.card }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    if let macros {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Estimación nutricional").font(.apHeadline).accessibilityAddTraits(.isHeader)
                            ProgressFigure(value: NumberText.grouped(Double(macros.kcal)), unit: "kcal")
                            HStack(spacing: 0) {
                                macro("Proteína", macros.protein, suffix: "g")
                                macro("Hidratos", macros.carbs, suffix: "g")
                                macro("Grasa", macros.fats, suffix: "g")
                            }
                        }
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading).surface(Radius.card)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Ingredientes").sectionKicker().accessibilityAddTraits(.isHeader)
                        if ingredients.isEmpty {
                            EmptyStateView(symbol: "fork.knife", title: "Sin ingredientes detallados",
                                           message: "Esta comida no incluye cantidades de ingredientes.")
                                .padding(.vertical, 12).surface()
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(ingredients.enumerated()), id: \.offset) { index, ingredient in
                                    HStack(spacing: 12) {
                                        Text(ingredient.food ?? "Ingrediente").font(.apBody)
                                        Spacer(minLength: 8)
                                        if let grams = ingredient.grams, grams > 0 {
                                            Text("\(Progression.kgText(grams)) \((ingredient.unit == "ml") ? "ml" : "g")")
                                                .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                                        }
                                    }
                                    .frame(minHeight: 50)
                                    if index < ingredients.count - 1 { Divider().overlay(Palette.secondary) }
                                }
                            }
                            .padding(.horizontal, 16).surface(Radius.card)
                        }
                    }
                    Text("Las cantidades y macros son las guardadas en tu plan.")
                        .font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                }
                .padding(16).padding(.bottom, 24).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .screenBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } }
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
    }

    private func macro(_ title: String, _ amount: Int, suffix: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.apFootnote).foregroundStyle(Palette.muted).rowLine()
            Text("\(amount) \(suffix)").font(.apHeadline.monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct NutritionSkeleton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulsing = false

    var body: some View {
        // La misma columna que el contenido real (resumen arriba, comidas debajo): nada salta al cargar.
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: Radius.hero, style: .continuous).fill(Palette.card).frame(height: 360)
            summarySkeleton
            mealsSkeleton
        }
        .opacity(pulsing ? 0.5 : 1)
        .task {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulsing = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cargando tu plan de comidas")
    }

    /// Fantasma del resumen: la cifra, la barra y las tres columnas.
    private var summarySkeleton: some View {
        VStack(alignment: .leading, spacing: 16) {
            bar(width: 80, height: 14)
            bar(width: 180, height: 30)
            bar(height: 8)
            HStack(spacing: 16) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: 8) { bar(width: 64, height: 16); bar(width: 48, height: 10) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    /// Fantasma de «Comidas de hoy»: el título y tres filas con foto, textos y check (como las reales).
    private var mealsSkeleton: some View {
        VStack(alignment: .leading, spacing: 16) {
            bar(width: 132, height: 14)
            ForEach(0..<3, id: \.self) { _ in
                HStack(spacing: 12) {
                    Circle().fill(Palette.secondary).frame(width: 54, height: 54)
                    VStack(alignment: .leading, spacing: 8) { bar(width: 110, height: 12); bar(height: 10) }
                    Circle().strokeBorder(Palette.secondary, lineWidth: 1.5).frame(width: 28, height: 28)
                }
            }
        }
        .padding(16)
        .surface(Radius.card)
    }

    /// Bloque gris del esqueleto; sin ancho se estira a lo disponible.
    private func bar(width: CGFloat? = nil, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: height / 2, style: .continuous)
            .fill(Palette.secondary)
            .frame(width: width, height: height)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: .leading)
    }
}

/// Foto de la tarjeta vacía: el plato del propio paquete debajo y, cuando llega, la foto
/// buena encima. Así la tarjeta nunca se queda en blanco si la red o la IA fallan.
private struct EmptyCardPhoto: View {
    let url: URL?

    var body: some View {
        ZStack {
            Image("meal-dish").resizable().scaledToFill()
            if let url {
                CachedAsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Sin peso todavía (web `BasicNutrition.tsx`): se pide aquí mismo y los macros salen al momento.
private struct MacrosWeightCard: View {
    let userId: UUID
    var onSaved: () async -> Void
    @State private var weight = ""
    @State private var saving = false
    @State private var failed = false

    private var value: Double? {
        Double(weight.replacingOccurrences(of: ",", with: ".")).flatMap { $0 > 30 && $0 <= 300 ? $0 : nil }
    }

    /// Mismos textos que `MACROS_WEIGHT_COPY` en la web.
    static let title = "Calcula tus macros"
    static let message = "Con tu peso calculamos tus calorías y tus macros del día. Gratis."

    /// Tarjeta de 28 sin borde: título, una línea, el campo y la acción dorada (sin icono suelto).
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.title).font(.apTitle2).accessibilityAddTraits(.isHeader)
                Text(Self.message)
                    .font(.apSubhead).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            PillField(label: "Tu peso en kg", text: $weight).decimalKeyboard()
            Button { Task { await save() } } label: {
                if saving { BrandLoader(color: Palette.onPrimary).accessibilityHidden(true) } else { Text("Calcular mis macros") }
            }
            .buttonStyle(.pill)
            .disabled(saving || value == nil)
            .accessibilityLabel(saving ? "Calculando" : "Calcular mis macros")
            if failed {
                Text("No se pudo guardar tu peso. Vuelve a intentarlo.").font(.apFootnote).foregroundStyle(Palette.destructive)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.hero)
    }

    private func save() async {
        guard let value, !saving else { return }
        Haptics.tap()
        saving = true
        failed = false
        defer { saving = false }
        struct Row: Encodable { let user_id: UUID; let weight: Double }
        do {
            try await Backend.client.from("onboarding").upsert(Row(user_id: userId, weight: value), onConflict: "user_id").execute()
            // Con Plus el plan recalcula sus macros con el peso nuevo (sin Plus no hace nada).
            _ = try? await Backend.client.functions.invoke("sync-nutrition-macros", options: FunctionInvokeOptions(body: [String: String]()))
            Haptics.success()
            await onSaved()
        } catch {
            failed = true
            Haptics.error()
            A11y.announce("No se pudo guardar tu peso. Vuelve a intentarlo.")
        }
    }
}

/// Portada de Nutrición (`MealCover` en la web), como la de la sesión de Hoy: la superficie de la app, el nombre,
/// una o dos líneas, el plato en redondo y el botón.
private struct MealCover: View {
    let title: String
    let lines: [String]
    var photo: URL? = nil
    var loading = false
    var onOpen: (() -> Void)? = nil
    var action: (label: String, symbol: String?, run: () -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button { onOpen?() } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.apTitle1).foregroundStyle(Palette.foreground)
                        .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, text in
                        Text(text).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    // El plato incluido en la app debajo y, cuando llega, su foto encima: nunca un hueco vacío.
                    Color.clear.frame(width: 172, height: 172)
                        .overlay { EmptyCardPhoto(url: photo) }
                        .clipShape(Circle())
                        .overlay { if loading { BrandLoader(size: 28) } }
                        .frame(maxWidth: .infinity).padding(.top, 14)
                        .accessibilityHidden(true)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(onOpen != nil)
            .accessibilityElement(children: .combine)
            .accessibilityHint(onOpen == nil ? "" : "Abre los ingredientes y sus macros")

            if let action {
                Button(action: action.run) {
                    HStack(spacing: 8) {
                        if let symbol = action.symbol { Image(systemName: symbol).font(.system(size: 14, weight: .bold)) }
                        Text(action.label).font(.apHeadline)
                    }
                    .foregroundStyle(Palette.onPrimary)
                    .frame(maxWidth: .infinity).frame(height: 50)
                    .background(GoldFill(shape: PillButtonStyle.shape))
                    .contentShape(PillButtonStyle.shape)
                }
                .buttonStyle(.pressableCard(scale: 0.95))
            }
        }
        .padding(20)
        .surface(Radius.hero)
    }
}

/// Portadas con IA de la edge function `session-cover` (como `useSessionCover.ts`): se guardan
/// por clave normalizada para que el mismo plato muestre siempre la misma foto entre recargas.
enum AiCover {
    /// Foto de plato de respaldo, la misma que usa la web (`BRAND_PHOTOS.meal`).
    static let mealFallback = URL(string: "https://autopilotplan.com/healthy_meal_plate.jpg")
    /// Antes era un único diccionario en UserDefaults; se conserva para migrar portadas ya guardadas.
    private static let legacyStore = "autopilot.aiCovers.v1"

    /// Tarjetas vacías, igual que la web: si la IA no da foto, la foto de respaldo.
    static func meal(_ dish: String) async -> URL? {
        await ownMeal(dish) ?? mealFallback
    }

    /// Foto propia del plato o nil: las filas de comidas nunca repiten el respaldo.
    /// La petición es única por plato (`CoverStore`) y se cachea en memoria y en disco.
    static func ownMeal(_ dish: String) async -> URL? {
        let text = normalized(dish)
        guard text.count >= 3 else { return nil }
        return await CoverStore.shared.cover(key: cacheKey(for: text), dish: text)
    }

    /// URL ya guardada para el plato, sin `await` ni red: así la vista pinta la foto correcta
    /// en el primer frame (lectura sincrónica de caché, sin parpadeo).
    static func cachedMeal(_ dish: String) -> URL? {
        let text = normalized(dish)
        guard text.count >= 3 else { return nil }
        let key = cacheKey(for: text)
        if let stored = UserDefaults.standard.string(forKey: key) { return URL(string: stored) }
        return migrateLegacy(text: text, key: key)
    }

    // MARK: - Claves

    /// Normaliza el nombre del plato: sin espacios sobrantes, con espacios simples y 120 caracteres.
    private static func normalized(_ dish: String) -> String {
        let text = dish.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(text.prefix(120))
    }

    /// Clave estable y corta por plato (FNV-1a de 64 bits del texto en minúsculas).
    private static func cacheKey(for text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.lowercased().utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return "autopilot.aiCover.v2.\(String(hash, radix: 16))"
    }

    /// Formato anterior: si el plato ya tenía portada, se guarda con la clave nueva para no
    /// repetir la llamada lenta a la IA tras actualizar la app.
    private static func migrateLegacy(text: String, key: String) -> URL? {
        guard let legacy = UserDefaults.standard.dictionary(forKey: legacyStore) as? [String: String],
              let stored = legacy["m:\(text.lowercased())"], let url = URL(string: stored) else { return nil }
        UserDefaults.standard.set(url.absoluteString, forKey: key)
        return url
    }

    /// Llamada real a la edge function. Devuelve nil si falla para poder mostrar `mealFallback`.
    fileprivate static func request(_ dish: String) async -> URL? {
        struct Response: Decodable { let url: String? }
        guard let response: Response = try? await Backend.client.functions.invoke(
            "session-cover", options: FunctionInvokeOptions(body: ["meal": dish])),
            let stored = response.url, let url = URL(string: stored) else { return nil }
        return url
    }
}

/// Caché de portadas compartida: memoria + persistencia por clave y una sola petición en vuelo
/// por plato, así varias peticiones del mismo plato no lanzan llamadas lentas duplicadas.
private actor CoverStore {
    static let shared = CoverStore()
    private var memory: [String: URL] = [:]
    private var inflight: [String: Task<URL?, Never>] = [:]
    /// Instante del último fallo por plato: no se reintenta durante un minuto para no castigar
    /// a la edge function (lenta) en cada redibujado.
    private var failedAt: [String: Date] = [:]

    func cover(key: String, dish: String) async -> URL? {
        if let hit = memory[key] { return hit }
        if let hit = AiCover.cachedMeal(dish) { memory[key] = hit; return hit }
        if let running = inflight[key] { return await running.value }
        if let at = failedAt[key], Date().timeIntervalSince(at) < 60 { return nil }
        let task = Task.detached(priority: .utility) { await AiCover.request(dish) }
        inflight[key] = task
        let result = await task.value
        inflight[key] = nil
        if let result {
            memory[key] = result
            failedAt[key] = nil
            UserDefaults.standard.set(result.absoluteString, forKey: key)
        } else {
            failedAt[key] = Date()
        }
        return result
    }
}

/// Entrenador: lista de clientes.
struct TrainerClientsView: View {
    @EnvironmentObject private var session: SessionModel
    @State private var clients: [Row] = []
    @State private var loaded = false
    struct Row: Decodable, Identifiable { let user_id: String; let name: String?; var id: String { user_id } }

    var body: some View {
        List(clients) { c in
            HStack(spacing: 12) {
                AvatarView(name: c.name ?? "?", url: nil, size: 36)
                Text(c.name ?? "Cliente").font(.apBody)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Cliente: \(c.name ?? "sin nombre")")
        }
        .overlay { if loaded && clients.isEmpty { EmptyStateView(symbol: "person.2", title: "Sin clientes todavía") } }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .task {
            clients = (try? await Backend.client.rpc("get_trainer_assigned_profiles").execute().value) ?? []
            loaded = true
        }
    }
}

struct TrainerProfileView: View {
    var body: some View { AccountView() }
}


/// Kcal del día: las guardadas, salvo que no cuadren con los macros (más de un 10 % de diferencia);
/// entonces mandan los macros, para que Inicio, Nutrición y el anillo digan siempre la misma cifra.
enum NutritionMath {
    static func kcal(calories: Double?, energy: Double) -> Double {
        let stored = calories ?? 0
        guard energy > 0 else { return stored }
        guard stored > 0, abs(stored - energy) <= energy * 0.1 else { return energy.rounded() }
        return stored
    }
}
