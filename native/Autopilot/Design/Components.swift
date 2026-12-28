import SwiftUI
import ImageIO
import os

/// Tarjeta tranquila de Hoy (`CalmCard` en `HomeOverview.tsx`): descanso, semana completa, plan sin sesiones
/// o un entreno hecho fuera del plan. Título grande, una línea y, detrás, la foto de marca muy tenue; sin
/// antetítulo en mayúsculas ni borde, con la profundidad de las tarjetas y la misma altura que la sesión.
struct RestCard<Action: View>: View {
    let title: String
    let message: String
    /// Hecho: el antetítulo pasa a «✓ HECHO» y no hay botón.
    var done = false
    /// Columna ancha (iPad y Mac): la cifra y los márgenes de la web ancha (`sm:`).
    var wide = false
    /// Antetítulo dorado («HOY», «TU PLAN»…), como «SESIÓN DE HOY» en la sesión.
    var kicker = "Hoy"
    /// Foto propia de la tarjeta; las tarjetas genéricas de descanso conservan su foto tranquila.
    var imageName = "rest-sunset"
    @ViewBuilder var action: Action

    var body: some View {
        // Misma tarjeta que la sesión del día (rediseño 12-2026): foto a sangre fundida a negro abajo,
        // antetítulo dorado y título condensado en mayúsculas. Descansar se ve tan de la app como entrenar.
        let shape = RoundedRectangle(cornerRadius: Radius.hero, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            // Misma estructura que la sesión del día (`sessionCard`): solo cambia el contenido.
            HStack(spacing: 8) {
                if done {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Palette.foreground.opacity(0.85))
                }
                Text((done ? "Hecho" : kicker)).font(.apFootnote.weight(.semibold))
                    .foregroundStyle(Palette.foreground.opacity(0.8))
            }
            Text(title)
                .font(.figure(size: wide ? 48 : 34, relativeTo: .largeTitle))
                .foregroundStyle(Palette.foreground)
                .lineLimit(2).minimumScaleFactor(0.8)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Text(message).font(.apSubhead).foregroundStyle(Palette.foreground.opacity(0.75))
                .fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            if !done { action.padding(.top, 16) }
        }
        .padding(wide ? 28 : 20)
        .frame(maxWidth: .infinity, minHeight: wide ? 320 : 300, maxHeight: wide ? .infinity : 300, alignment: .bottomLeading)
        .background {
            // Foto oscura de marca, fundida a negro debajo del texto y el estado.
            ZStack {
                Palette.card
                Color.clear.overlay {
                    Image(imageName).resizable().scaledToFill()
                        .brightness(0.05).contrast(0.92).saturation(1.05)
                }.clipped()
                LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.35),
                                       .init(color: .black.opacity(0.55), location: 0.65),
                                       .init(color: Palette.background.opacity(0.92), location: 1)],
                               startPoint: .top, endPoint: .bottom)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .clipShape(shape)
        .background(SurfaceBackground(shape: shape))
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
    }
}

extension RestCard where Action == EmptyView {
    init(title: String, message: String, done: Bool = false, wide: Bool = false, kicker: String = "Hoy", imageName: String = "rest-sunset") {
        self.init(title: title, message: message, done: done, wide: wide, kicker: kicker, imageName: imageName) { EmptyView() }
    }
}

/// «Hecha»: la marca tranquila de una sesión ya hecha, en el sitio del botón (check dorado, sin relleno dorado).
/// Cabecera editorial de pantalla (rediseño 12-2026), la misma voz que «HOLA, NICOLAS» en Hoy: antetítulo
/// pequeño con un dato real y el título condensado. Sustituye al título grande del sistema en las pestañas.
struct ScreenHeader: View {
    let kicker: String
    let title: String
    var body: some View {
        // Título grande nativo de iOS (34 en negrita) con su antetítulo pequeño en gris.
        VStack(alignment: .leading, spacing: 2) {
            Text(kicker).font(.subheadline).foregroundStyle(Palette.muted)
                .monospacedDigit()
            Text(title).font(.largeTitle.bold())
                .lineLimit(1).minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4).padding(.bottom, 8)
    }
}

struct DoneChip: View {
    // Rediseño 12-2026: el check cuadrado dorado de la app y «SESIÓN HECHA» como antetítulo, sin cápsula.
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13)
                .foregroundStyle(Palette.onGold)
                .frame(width: 24, height: 24)
                .background(Palette.gold, in: Circle())
            Text("Sesión hecha").font(.heading(22)).foregroundStyle(Palette.foreground)
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hecha")
    }
}

/// Sin rutina todavía (web `Dashboard.tsx`, `!hasPlan`): la misma invitación y el mismo botón,
/// que la prepara con generate-plan. Nunca una pantalla vacía sin salida.
struct StarterRoutineCard: View {
    @EnvironmentObject private var session: SessionModel
    var onReady: () async -> Void
    @State private var preparing = false
    @State private var failed = false

    var body: some View {
        VStack(spacing: 16) {
            EmptyStateView(symbol: "dumbbell", title: "Prepara tu rutina inicial gratis",
                           message: "Te la preparamos en unos segundos.")
            Button { Task { await prepare() } } label: {
                if preparing { BrandLoader(color: Palette.onGold).accessibilityHidden(true) } else { Text("Preparar mi rutina gratis") }
            }
            .buttonStyle(.pill)
            .disabled(preparing)
            .accessibilityLabel(preparing ? "Preparando…" : "Preparar mi rutina gratis")
            if failed {
                Text("No se ha podido preparar la rutina. Vuelve a intentarlo.")
                    .font(.apFootnote).foregroundStyle(Palette.destructive).multilineTextAlignment(.center)
            }
        }
    }

    private func prepare() async {
        guard !preparing, let userId = session.userId else { return }
        Haptics.tap()
        preparing = true
        failed = false
        defer { preparing = false }
        if let kept = await TrainingRepo.generateStarterPlan(userId: userId) {
            Haptics.success()
            // Como la web: si el plan ya tenía rutinas tuyas, se dice que siguen intactas.
            if kept > 0 { A11y.announce("\(PlanShield.keptTitle(kept)). \(PlanShield.description)") }
            await onReady()
        } else {
            failed = true
            Haptics.error()
            A11y.announce("No se ha podido preparar la rutina. Vuelve a intentarlo.")
        }
    }
}

/// Cabecera de la web (MobileHeader): campana y avatar en círculos de 30 pt dentro de 44 pt. En Hoy,
/// el «+» (`HomeQuickMenu`) va delante de la campana, como el `action` de `MobileHeader`.
struct HeaderButtons: View {
    let initial: String
    var quickMenu = false

    var body: some View {
        HStack(spacing: 0) {
            if quickMenu { HomeQuickMenu() }
            // Campana, como `MobileHeader` de la web. Ajustes tiene su propia pestaña.
            NotificationsBell()
        }
        .foregroundStyle(Palette.foreground)
    }
}

/// Lo que abre el «+» de Hoy. Inicio (`HomeView`) lo recibe y abre la hoja que toca o Entrenar.
enum HomeQuickAction: String {
    case emptyWorkout, newRoutine, myRoutines, editPlan, nutrition
}

extension Notification.Name {
    /// Una opción del «+» de Hoy (`HomeQuickAction` en `object`).
    static let homeQuickAction = Notification.Name("autopilot.homeQuickAction")
    /// Re-tocar la pestaña activa (`AppSection` en `object`): como iOS, vuelve arriba del todo
    /// y a la raíz de esa sección.
    static let tabReselected = Notification.Name("autopilot.tabReselected")
    /// Abrir Récords con Progreso ya visitado: su pestaña sigue viva y no vuelve a aparecer (`onAppear`).
    static let openRecords = Notification.Name("autopilot.openRecords")
}

/// El «+» redondo de la cabecera de Hoy (junto a la campana): la entrada discreta a Entrenar, que no es
/// pestaña ni fila de la barra lateral. Mismas cuatro opciones y en el mismo orden que `HomeQuickMenu`
/// en la web: «Entreno vacío», «Nueva rutina», «Mis rutinas» y «Editar plan». En el iPhone va en la
/// cabecera (`HeaderButtons`) y en el Mac y el iPad, en la barra de la ventana.
struct HomeQuickMenu: View {
    @State private var open = false

    var body: some View {
        // Rediseño 12-2026: una hoja con la voz de la app (no el menú del sistema).
        Button { Haptics.tap(); open = true } label: {
            // Icono suelto, del tamaño y grosor de la barra de pestañas, sin círculo.
            Image(systemName: "plus").resizable().scaledToFit().frame(width: 22, height: 22)
                .foregroundStyle(Palette.foreground)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityLabel("Entrenar y rutinas")
        .accessibilityHint("Entreno vacío, nueva rutina, mis rutinas, editar plan y nutrición")
        .sheet(isPresented: $open) { sheet }
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Entrenar").eyebrow()
                Text("¿Qué hacemos?").font(.heading(34, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, 16)
            VStack(spacing: 10) {
                item("Entreno vacío", detail: "Empieza ya y elige los ejercicios sobre la marcha", symbol: "play.fill", .emptyWorkout, gold: true)
                item("Nueva rutina", detail: "Crea una sesión para tu semana", symbol: "plus", .newRoutine)
                item("Mis rutinas", detail: "Las que has guardado", symbol: "list.bullet", .myRoutines)
                item("Editar plan", detail: "Ejercicios, series y descansos de cada día", symbol: "slider.horizontal.3", .editPlan)
                item("Nutrición", detail: "Tus macros y comidas del día", symbol: "fork.knife", .nutrition)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.top, 28)
        .presentationDetents([.height(470)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.background)
        .presentationCornerRadius(Radius.hero)
    }

    /// Una opción en su tarjeta (12-2026): el icono en su tesela (dorada la principal, como el icono de
    /// la app), el título, una línea y la flecha. Igual que `HomeQuickMenu` en la web.
    private func item(_ title: String, detail: String, symbol: String, _ action: HomeQuickAction, gold: Bool = false) -> some View {
        Button {
            Haptics.tap()
            open = false
            // La hoja se cierra antes de abrir la siguiente.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(350))
                NotificationCenter.default.post(name: .homeQuickAction, object: action)
            }
        } label: {
            HStack(spacing: 14) {
                // Icono en círculo teñido, como las hojas de iOS: dorado macizo solo la acción principal.
                Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(gold ? Palette.onGold : Palette.gold)
                    .frame(width: 40, height: 40)
                    .background {
                        Circle().fill(gold ? Palette.gold : Palette.gold.opacity(0.15))
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.apHeadline).foregroundStyle(Palette.foreground)
                    Text(detail).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(2)
                }
                Spacer(minLength: 8)
                DisclosureChevron().foregroundStyle(Palette.muted)
            }
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .surface(Radius.card)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressableCard(scale: 0.98))
    }
}

/// Selección dorada plana, estilo Apple: la forma elegida se rellena del dorado de marca (sin brillos
/// ni filos). El dorado macizo queda para las acciones y lo elegido, como máximo dos por pantalla.
struct GoldGlass: View {
    var cornerRadius: CGFloat = 22

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(Palette.brandGold)
            .accessibilityHidden(true)
    }
}

/// Barra de pestañas (como `FloatingMobileNav` en la web): negro puro con los iconos Phosphor
/// (normal / relleno), la pestaña activa con icono y texto en dorado e inactivas en gris.
/// Chevron de fila navegable (13 pt semibold), el mismo en todas las listas. El color lo pone quien lo usa.
struct DisclosureChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
    }
}

/// Velo de miniatura «hecha»: negro al 50 % y el check dorado (miniaturas de plan y de sesión).
struct ThumbDoneOverlay: View {
    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
            Image(systemName: "checkmark").font(.inter(.headline).weight(.bold)).foregroundStyle(Palette.gold)
        }
    }
}

/// Pulsar una pestaña: solo se atenúa, como el ítem de la barra de iOS. Sin escalar ni rebotar
/// (un muelle con overshoot hacía que el icono creciera al soltar).
struct TabPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

struct FloatingTabBar: View {
    let tabs: [AppSection]
    @Binding var selection: AppSection
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                let active = tab == selection
                Button {
                    if active {
                        Haptics.tap()
                        // Como iOS: re-tocar la pestaña activa vuelve arriba y a su raíz.
                        NotificationCenter.default.post(name: .tabReselected, object: tab)
                    } else {
                        Haptics.selection()
                        // Sin animación: la pantalla nueva aparece entera en el mismo fotograma
                        // (como la barra de pestañas de iOS), sin fundido con la anterior.
                        selection = tab
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: tab.tabSymbol(active: active))
                            .font(.system(size: 22, weight: .medium))
                            .frame(height: 26)
                        // Con letra de accesibilidad, como la barra de iOS: solo el icono.
                        if !dynamicTypeSize.isAccessibilitySize {
                            Text(tab.tabTitle).font(.caption2.weight(active ? .semibold : .regular)).lineLimit(1)
                        }
                    }
                    // Como la barra de iOS: la activa se tiñe (aquí en dorado de marca) y las demás
                    // quedan en gris. El cristal de la barra lo pone Liquid Glass, sin lentes dibujadas.
                    .foregroundStyle(active ? Palette.gold : Palette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TabPressStyle())
                .accessibilityLabel(tab.tabTitle)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(6)
        .frame(height: 72)
        // Rediseño 12-2026, como la barra de pestañas de iOS 26: una cápsula de cristal (Liquid Glass)
        // que flota sobre el contenido, con SF Symbols; el contenido pasa por debajo. Sin la respuesta
        // interactiva del cristal: al tocar, la barra no crece (solo se atenúa el ítem).
        .modifier(TabBarGlass(interactive: false))
        .frame(maxWidth: 520)
        .padding(.horizontal, 12).padding(.bottom, 2)
        .frame(maxWidth: .infinity)
        // Efecto de borde suave (como el `scrollEdgeEffect` de iOS 26): el contenido se atenúa
        // antes de pasar bajo el cristal, lo justo para que el vidrio tenga algo que desenfocar.
        .background(alignment: .bottom) {
            LinearGradient(stops: [.init(color: Palette.background.opacity(0), location: 0),
                                   .init(color: Palette.background.opacity(0.35), location: 0.5),
                                   .init(color: Palette.background.opacity(0.7), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .padding(.top, -40)
                .ignoresSafeArea(edges: .bottom)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        // La barra se lee como un grupo de pestañas (VoiceOver anuncia «pestaña, seleccionada»).
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Cápsula de Liquid Glass, la misma de la barra de pestañas (mini-reproductor del entreno, etc.).
    func capsuleGlass() -> some View { modifier(TabBarGlass()) }
}

/// Cristal de la barra de pestañas: Liquid Glass en iOS 26 y, antes, el material del sistema.
/// `interactive` deja que el cristal responda al toque (se usa donde no molesta: reproductor, etc.).
struct TabBarGlass: ViewModifier {
    var interactive = true
    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, macOS 26, *) {
            content.glassEffect(interactive ? .regular.interactive() : .regular, in: Capsule())
        } else {
            content.background(.regularMaterial, in: Capsule())
        }
        #else
        content.background(.regularMaterial, in: Capsule())
        #endif
    }
}

/// Control segmentado de la web (`TabsList`): pista en cápsula y la opción activa en una cápsula que se desliza.
/// La cápsula visible mide 32 pt (36 en dorado, como `h-11` en Progreso), pero cada opción tiene 44 pt de área táctil (mínimo de Apple).
struct SegmentedPill: View {
    let options: [String]
    @Binding var selection: Int
    /// Se mantiene por compatibilidad: la selección siempre va con la raya dorada.
    var gold = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var bar

    /// Control segmentado: pista gris y opción activa en cápsula elevada; algunas vistas usan el acento dorado.
    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                Button {
                    Haptics.selection()
                    selection = i
                } label: {
                    Text(options[i]).font(.inter(size: 15, weight: i == selection ? .semibold : .regular))
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 1)
                        .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 1 : 0.7)
                        .foregroundStyle(i == selection ? (gold ? Palette.onGold : Palette.foreground) : Palette.muted)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 36)
                        .background {
                            if i == selection {
                                Capsule(style: .continuous)
                                    .fill(gold ? Palette.gold : Palette.card)
                                    .shadow(color: Palette.shadow.opacity(0.6), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "bar", in: bar)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(options[i])
                .accessibilityAddTraits(i == selection ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Capsule(style: .continuous).fill(Palette.secondary))
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: selection)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// Anillo de progreso con icono dentro (ProgressRing).
struct ProgressRing: View {
    let value: Double
    let symbol: String
    var muted = false

    var body: some View {
        ZStack {
            Circle().stroke(Palette.secondary, lineWidth: 3.5)
            Circle().trim(from: 0, to: max(0, min(1, value / 100)))
                .stroke(muted ? Palette.muted : Palette.gold, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Group {
                if symbol.hasPrefix("lu-") || symbol.hasPrefix("ph-") { Image(symbol).renderingMode(.template).resizable().frame(width: 14, height: 14) }
                else { Image(systemName: symbol).font(.inter(size: 13, weight: .semibold)) }
            }
            .foregroundStyle(muted ? Palette.muted : Palette.gold)
        }
        .frame(width: 32, height: 32)
        .accessibilityHidden(true)
    }
}

extension AppSection {
    /// Icono de la pestaña: trazo en reposo, relleno al activarse (como la barra nativa de iOS).
    func tabSymbol(active: Bool) -> String {
        switch self {
        case .home:     return active ? "house.fill" : "house"
        case .train:    return "figure.strengthtraining.traditional"
        case .settings: return active ? "gearshape.fill" : "gearshape"
        case .progress: return active ? "chart.bar.fill" : "chart.bar"
        default:        return symbol
        }
    }
}

/// Tamaños de foto: cada miniatura y cada portada pide la foto al tamaño al que se pinta (sus
/// puntos × 3, subidos al escalón siguiente), nunca la original ni una de 1000 px para un hueco
/// de 48 pt. Los escalones hacen que la misma foto se comparta: todas las miniaturas de 32 a 64 pt
/// de un ejercicio son la misma petición (192 px) en Hoy, Entrenar y el entreno. Los mismos valores
/// que `IMAGE_SIDES` en la web (src/shared/lib/fastImage.ts).
enum MediaSizing {
    /// Lados en px que se piden al render de Supabase.
    static let sides: [CGFloat] = [96, 192, 384, 480, 640, 1000]
    /// Densidad de pantalla con la que se calcula (iPhone @3x; el Mac @2x recibe de sobra).
    static let scale: CGFloat = 3
    /// Miniaturas de ejercicio, comida y rutina (32–64 pt): 192 px.
    static let thumb: CGFloat = 64
    /// Portadas, visor del entreno y ficha a todo el ancho: 1000 px.
    static let hero: CGFloat = 400

    /// Px que se piden para algo pintado a `points`: el escalón que cubre points × 3.
    static func pixels(_ points: CGFloat) -> CGFloat {
        sides.first { $0 >= points * scale } ?? sides[sides.count - 1]
    }

    /// Una miniatura de `points` (nunca por debajo de `thumb`): así todas las de 32 a 64 pt de un
    /// ejercicio son la misma foto en memoria y en disco.
    static func thumbSide(_ points: CGFloat) -> CGFloat { max(points, thumb) }
}

/// Tiempo hasta la primera foto de una pantalla (Hoy, el entreno), para medirlo con Instruments
/// (intervalo «first-image» del subsistema `app.autopilotplan`, categoría `media`). Los signposts no
/// cuestan nada si nadie graba, y el log va en `debug` (no se guarda): no deja ruido en producción.
/// Igual que `mediaTiming.ts` en la web (`performance.measure`, solo con el modo de medida).
@MainActor
enum MediaTiming {
    private static let signposter = OSSignposter(subsystem: "app.autopilotplan", category: "media")
    private static let log = Logger(subsystem: "app.autopilotplan", category: "media")
    private static var open: [String: (state: OSSignpostIntervalState, start: Date)] = [:]

    /// Empieza a contar al abrir la pantalla (una vez por apertura).
    static func begin(_ screen: String) {
        guard open[screen] == nil else { return }
        let state = signposter.beginInterval("first-image", id: signposter.makeSignpostID(), "\(screen, privacy: .public)")
        open[screen] = (state, Date())
    }

    /// Una foto ya está en pantalla: cierra las pantallas que esperaban su primera foto.
    static func imageShown() {
        guard !open.isEmpty else { return }
        for (screen, interval) in open {
            signposter.endInterval("first-image", interval.state, "\(screen, privacy: .public)")
            let ms = Int(Date().timeIntervalSince(interval.start) * 1000)
            log.debug("first-image \(screen, privacy: .public): \(ms) ms")
        }
        open.removeAll()
    }
}

/// Imagen remota con caché en memoria y disco: no se vuelve a descargar ni decodificar en cada
/// redibujado (AsyncImage lo hace y frena los toques en listas con fotos).
@MainActor
final class ImageCache {
    static let shared = ImageCache()
    private let memory = NSCache<NSString, PlatformImage>()
    /// Una sola descarga en vuelo por URL y tamaño: varias vistas con la misma foto comparten la petición.
    private var inflight: [NSString: Task<PlatformImage?, Never>] = [:]
    private let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.urlCache = URLCache(memoryCapacity: 60_000_000, diskCapacity: 500_000_000)
        c.requestCachePolicy = .returnCacheDataElseLoad
        return URLSession(configuration: c)
    }()

    /// La clave es el escalón de tamaño (`MediaSizing`): una miniatura de 192 px no compite con la
    /// foto grande, y las miniaturas de 48 y de 64 pt comparten la misma.
    private func key(_ url: URL, _ maxSide: CGFloat) -> NSString {
        "\(url.absoluteString)|#\(Int(MediaSizing.pixels(maxSide)))" as NSString
    }

    func cached(_ url: URL, maxSide: CGFloat = MediaSizing.hero) -> PlatformImage? {
        memory.object(forKey: key(url, maxSide))
    }

    func load(_ url: URL, maxSide: CGFloat = MediaSizing.hero) async -> PlatformImage? {
        let k = key(url, maxSide)
        if let hit = memory.object(forKey: k) { return hit }
        if let running = inflight[k] { return await running.value }
        let task = Task { [weak self] () -> PlatformImage? in
            guard let self else { return nil }
            return await self.download(url, maxSide: maxSide)
        }
        inflight[k] = task
        let image = await task.value
        inflight[k] = nil
        if let image { memory.setObject(image, forKey: k) }
        return image
    }

    /// Calienta la caché con las fotos que se van a ver (rutina, sesión, próximas comidas), al tamaño
    /// al que se van a pintar. De tres en tres y con prioridad baja: lo que ya está en pantalla manda.
    func prefetch(_ urls: [URL], maxSide: CGFloat = MediaSizing.hero) {
        var seen = Set<URL>()
        let pending = Array(urls.filter { seen.insert($0).inserted && cached($0, maxSide: maxSide) == nil }.prefix(24))
        guard !pending.isEmpty else { return }
        Task(priority: .utility) { [weak self] in
            for start in stride(from: 0, to: pending.count, by: 3) {
                guard let self else { return }
                await withTaskGroup(of: Void.self) { group in
                    for url in pending[start..<min(start + 3, pending.count)] {
                        group.addTask { _ = await self.load(url, maxSide: maxSide) }
                    }
                }
            }
        }
    }

    /// Las fotos públicas de Supabase son PNG de ~2 MB: su endpoint de render las da en WebP
    /// de ~5–15 KB al tamaño de pantalla. Igual que `fastImage` en la web (src/shared/lib/fastImage.ts).
    nonisolated static func fastURL(_ url: URL, maxSide: CGFloat) -> URLRequest? {
        let object = "/storage/v1/object/public/", render = "/storage/v1/render/image/public/"
        let text = url.absoluteString
        guard url.host?.hasSuffix(".supabase.co") == true,
              let base = text.components(separatedBy: "?").first,
              let path = base.components(separatedBy: object).dropFirst().first
                ?? base.components(separatedBy: render).dropFirst().first,
              let root = base.components(separatedBy: "/storage/v1/").first else { return nil }
        // El escalón que cubre el tamaño pintado (máximo 1000 px), el mismo que pide la web.
        let side = Int(MediaSizing.pixels(maxSide))
        // Ejercicios: más calidad para fidelidad (la referencia es B/N de alta definición).
        let quality = ExerciseTint.applies(to: url) ? 80 : 55
        guard let fast = URL(string: "\(root)\(render)\(path)?width=\(side)&height=\(side)&resize=contain&quality=\(quality)") else { return nil }
        var request = URLRequest(url: fast)
        // Sin esta cabecera Supabase devuelve PNG (~500 KB) en vez de WebP.
        request.setValue("image/webp,image/*", forHTTPHeaderField: "Accept")
        return request
    }

    private func download(_ url: URL, maxSide: CGFloat) async -> PlatformImage? {
        // Ya descargada en otra sesión: no se vuelve a pedir a la red.
        if let disk = await Self.fromDisk(url, maxSide: maxSide) { return disk }
        // Imágenes de ejercicio: sin tintar/recolorear (máxima fidelidad, como la referencia B/N).
        let brand = false
        // Primero la versión reducida; si el render fallara, la original de siempre.
        if let fast = Self.fastURL(url, maxSide: maxSide),
           let (data, response) = try? await session.data(for: fast),
           (response as? HTTPURLResponse)?.statusCode ?? 200 < 400,
           let image = await Self.decode(data, maxSide: maxSide, brand: brand) {
            Self.toDisk(image, url, maxSide: maxSide)
            return image
        }
        // 3 intentos con espera corta: una red mala no debe dejar el hueco para siempre.
        for attempt in 0..<3 {
            if let (data, response) = try? await session.data(from: url),
               (response as? HTTPURLResponse)?.statusCode ?? 200 < 400,
               let image = await Self.decode(data, maxSide: maxSide, brand: brand) {
                Self.toDisk(image, url, maxSide: maxSide)
                return image
            }
            if attempt < 2 { try? await Task.sleep(nanoseconds: 250_000_000) }
        }
        return nil
    }

    /// Carpeta de las copias en disco. v3: la clave es el escalón en px (`MediaSizing`); la de v2
    /// (por puntos) se borra una vez para no dejar fotos huérfanas ocupando espacio.
    private static let diskDirectory: URL? = {
        guard let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return nil }
        let dir = base.appendingPathComponent("images-alpha-v7", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // v7 (12-2026): ejercicio sin tinte para máxima fidelidad; se descartan copias recoloreadas.
            let old = base.appendingPathComponent("images-alpha-v6", isDirectory: true)
            Task.detached(priority: .background) { try? FileManager.default.removeItem(at: old) }
        }
        return dir
    }()

    /// Copia en disco de la miniatura ya reducida: al reabrir la app las fotos salen de aquí,
    /// no de la red. PNG conserva el canal alfa de los ejercicios.
    private static func diskURL(_ url: URL, maxSide: CGFloat) -> URL? {
        guard let dir = diskDirectory else { return nil }
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in "\(url.absoluteString)|#\(Int(MediaSizing.pixels(maxSide)))".utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return dir.appendingPathComponent("\(String(hash, radix: 16)).png")
    }

    private static func fromDisk(_ url: URL, maxSide: CGFloat) async -> PlatformImage? {
        guard let file = diskURL(url, maxSide: maxSide) else { return nil }
        return await Task.detached(priority: .userInitiated) { () -> PlatformImage? in
            guard let data = try? Data(contentsOf: file) else { return nil }
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let cg = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            #if os(iOS)
            return UIImage(cgImage: cg)
            #else
            return NSImage(cgImage: cg, size: .zero)
            #endif
        }.value
    }

    private static func toDisk(_ image: PlatformImage, _ url: URL, maxSide: CGFloat) {
        guard let file = diskURL(url, maxSide: maxSide) else { return }
        Task.detached(priority: .utility) {
            #if os(iOS)
            guard let data = image.pngData() else { return }
            #else
            var rect = CGRect(origin: .zero, size: image.size)
            guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return }
            let rep = NSBitmapImageRep(cgImage: cg)
            guard let data = rep.representation(using: .png, properties: [:]) else { return }
            #endif
            try? data.write(to: file, options: .atomic)
        }
    }

    /// Reduce fuera del hilo principal: las fotos originales son muy grandes.
    private static func decode(_ data: Data, maxSide: CGFloat, brand: Bool = false) async -> PlatformImage? {
        await Task.detached(priority: .userInitiated) { () -> PlatformImage? in
            guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: MediaSizing.pixels(maxSide), kCGImageSourceCreateThumbnailWithTransform: true]
            guard var cg = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { return nil }
            if brand, let tinted = ExerciseTint.apply(cg) { cg = tinted }
            #if os(iOS)
            return UIImage(cgImage: cg)
            #else
            return NSImage(cgImage: cg, size: .zero)
            #endif
        }.value
    }
}

struct CachedAsyncImage<Content: View, Placeholder: View>: View {
    let url: URL?
    let maxSide: CGFloat
    @ViewBuilder var content: (Image) -> Content
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: PlatformImage?
    @State private var imageURL: URL?
    /// true cuando la imagen llegó de red (no de caché): se hace fade-in para suavizar la aparición.
    @State private var needsFade = false

    init(url: URL?, maxSide: CGFloat = MediaSizing.hero,
         @ViewBuilder content: @escaping (Image) -> Content,
         @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.url = url; self.maxSide = maxSide
        self.content = content; self.placeholder = placeholder
        let cached = url.flatMap { u in MainActor.assumeIsolated { ImageCache.shared.cached(u, maxSide: maxSide) } }
        _image = State(initialValue: cached)
        _imageURL = State(initialValue: cached != nil ? url : nil)
    }

    @State private var frames: AnimatedFrames?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    /// Imágenes de ejercicio: máxima fidelidad (sin tintes ni ajustes de contraste/brillo) para que
    /// coincidan con la referencia y con la Live Activity.
    var body: some View {
        Group {
            if let url, BundledFigure.isFigure(url) {
                BundledFigurePlayer(url: url, content: content)
            } else if let frames {
                if reduceMotion, let first = frames.images.first {
                    content(Image(platformImage: first))
                } else {
                    TimelineView(.animation(minimumInterval: frames.step)) { ctx in
                        content(Image(platformImage: frames.frame(at: ctx.date)))
                    }
                }
            } else if let image {
                content(Image(platformImage: image))
                    .opacity(needsFade ? 0 : 1)
                    .animation(reduceMotion ? nil : .easeIn(duration: 0.22), value: needsFade)
                    .onAppear { if needsFade { withAnimation(.easeIn(duration: 0.22)) { needsFade = false } } }
            } else {
                placeholder()
            }
        }
        .task(id: "\(url?.absoluteString ?? "")|\(Int(maxSide))") {
            guard let url, !BundledFigure.isFigure(url) else { image = nil; imageURL = nil; frames = nil; needsFade = false; return }
            if AnimatedFrames.isAnimated(url) {
                if frames?.url == url { return }
                // Primero el fotograma fijo (rápido) para no dejar el hueco vacío mientras se decodifica
                // la animación entera, que en las grandes (héroe del entreno, ficha) tarda segundos.
                if image == nil || imageURL != url {
                    if let still = ImageCache.shared.cached(url, maxSide: maxSide) {
                        image = still; imageURL = url
                    } else if let still = await ImageCache.shared.load(url, maxSide: maxSide), !Task.isCancelled {
                        image = still; imageURL = url
                    }
                }
                frames = await AnimatedFrames.load(url, maxSide: maxSide)
                if frames != nil || image != nil { return }
            } else { frames = nil }
            guard imageURL != url else { MediaTiming.imageShown(); return }
            if let hit = ImageCache.shared.cached(url, maxSide: maxSide) {
                image = hit; imageURL = url; needsFade = false
                MediaTiming.imageShown()
                return
            }
            // Viene de red: preparamos el fade-in antes de mostrarla.
            image = nil; imageURL = nil
            guard let loaded = await ImageCache.shared.load(url, maxSide: maxSide), !Task.isCancelled else { return }
            needsFade = true
            image = loaded; imageURL = url
            MediaTiming.imageShown()
        }
    }
}

/// Arte de ejercicio (ilustración con fondo quitado o animación): se enseña entero, sin recortar ni
/// ampliar sobre el hueco, como `isArtwork` en la web (`ExerciseMedia.tsx`). Una foto normal sí se
/// recorta para llenar el marco; estas se ven completas.
enum ExerciseArtwork {
    static func isArtwork(_ url: String?) -> Bool {
        guard let raw = url, !raw.isEmpty, let parsed = URL(string: raw) else { return false }
        if GymVisual.isLicensed(raw) { return true }
        return ["apng", "gif", "png"].contains(parsed.pathExtension.lowercased())
    }
}

/// Animación .apng/.gif decodificada a fotogramas (sin pasar por el render de Supabase,
/// que la congelaría en el primer fotograma). Igual que `isAnimatedImage` en la web.
final class AnimatedFrames {
    let url: URL
    let images: [PlatformImage]
    let delays: [Double]
    let total: Double
    /// El fotograma más corto: el ritmo al que hace falta redibujar (no 120 veces por segundo).
    let step: Double
    init(url: URL, images: [PlatformImage], delays: [Double]) {
        self.url = url; self.images = images; self.delays = delays
        self.total = max(delays.reduce(0, +), 0.01)
        self.step = max(delays.min() ?? 0.1, 1.0 / 60)
    }
    private static let cache = NSCache<NSURL, AnimatedFrames>()

    static func isAnimated(_ url: URL) -> Bool { BundledFigure.isFigure(url) || ["apng", "gif"].contains(url.pathExtension.lowercased()) }

    func frame(at date: Date) -> PlatformImage {
        var t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: total)
        for (i, d) in delays.enumerated() { if t < d { return images[i] }; t -= d }
        return images[images.count - 1]
    }

    /// Versión pequeña para listas (`…-thumb.apng`, la guarda el admin al animar; `animationThumb` en la web).
    static func thumbURL(_ url: URL) -> URL? {
        let s = url.absoluteString
        guard url.pathExtension.lowercased() == "apng", !s.contains("-thumb.apng"),
              let r = s.range(of: ".apng", options: [.caseInsensitive, .backwards]) else { return nil }
        return URL(string: s.replacingCharacters(in: r, with: "-thumb.apng"))
    }

    static func load(_ url: URL, maxSide: CGFloat) async -> AnimatedFrames? {
        // Miniaturas: primero la animación pequeña; si no existe, la grande.
        if maxSide <= 240, let small = thumbURL(url), let frames = await load(small, maxSide: maxSide) { return frames }
        if let hit = cache.object(forKey: url as NSURL) { return hit }
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) ?? true else { return nil }
        let result: AnimatedFrames? = await Task.detached(priority: .userInitiated) {
            guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let count = CGImageSourceGetCount(src)
            guard count > 1 else { return nil }
            let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                         kCGImageSourceThumbnailMaxPixelSize: min(maxSide * 3, 900),
                                         kCGImageSourceCreateThumbnailWithTransform: true]
            var images: [PlatformImage] = [], delays: [Double] = []
            for i in 0..<min(count, 240) {
                guard let cg = CGImageSourceCreateThumbnailAtIndex(src, i, opts as CFDictionary) else { continue }
                let props = CGImageSourceCopyPropertiesAtIndex(src, i, nil) as? [CFString: Any]
                let png = props?[kCGImagePropertyPNGDictionary] as? [CFString: Any]
                let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
                let dict = png ?? gif
                let delay = (dict?[kCGImagePropertyAPNGUnclampedDelayTime] as? Double)
                    ?? (dict?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                    ?? (dict?[kCGImagePropertyAPNGDelayTime] as? Double)
                    ?? (dict?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
                #if os(iOS)
                images.append(UIImage(cgImage: cg))
                #else
                images.append(NSImage(cgImage: cg, size: .zero))
                #endif
                delays.append(delay < 0.02 ? 0.1 : delay)
            }
            return images.count > 1 ? AnimatedFrames(url: url, images: images, delays: delays) : nil
        }.value
        if let result { cache.setObject(result, forKey: url as NSURL) }
        return result
    }
}

/// Icono sobre cuadrado redondeado tintado (`IconTile` de la web): sm 32 pt, md 40, lg 64.
struct IconTile: View {
    let symbol: String
    var size: CGFloat = 32
    var tint: Color = Palette.gold
    var body: some View {
        Group {
            if symbol.hasPrefix("lu-") || symbol.hasPrefix("ph-") {
                Image(symbol).renderingMode(.template).resizable().frame(width: size * 0.5, height: size * 0.5)
            } else {
                Image(systemName: symbol).font(.inter(size: size * 0.5625, weight: .semibold))
            }
        }
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension View {
    /// Pantalla completa en iPhone; hoja en Mac.
    @ViewBuilder func fullScreenCoverCompat<Item: Identifiable, C: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> C) -> some View {
        #if os(iOS)
        fullScreenCover(item: item, content: content)
        #else
        sheet(item: item) { content($0).frame(minWidth: 600, minHeight: 700) }
        #endif
    }
}

/// Insignia «Plus» con candado: marca una función bloqueada del plan gratis (como `PlusBadge` en la web).
struct PlusBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.fill").font(.system(size: 12, weight: .semibold))
            Text("Plus").font(.inter(size: 11, weight: .semibold))
        }
        .foregroundStyle(Palette.gold)
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(Palette.gold.opacity(0.15), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Incluido en Plus")
    }
}

/// Insignia del plan en Ajustes → Mi plan (como `SubscriptionBadge` en la web): dorada si es de pago, gris si es
/// gratis. Con `name` nil (aún no se sabe) deja un hueco del mismo tamaño para que nada se mueva.
struct SubscriptionBadge: View {
    let name: String?
    var paid = false

    var body: some View {
        Text(name ?? "Plus")
            .font(.inter(size: 12, weight: .semibold))
            .foregroundStyle(paid ? Palette.gold : Palette.muted)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(paid ? Palette.gold.opacity(0.15) : Palette.secondary, in: Capsule())
            .redacted(reason: name == nil ? .placeholder : [])
            .accessibilityLabel(name.map { "Plan \($0)" } ?? "Cargando plan")
    }
}

/// Firma de Autopilot: el monograma AP (misma geometría que `BRAND_A`/`BRAND_P` en la web).
/// Logo, marca de agua y loader. `size` es el ancho; el alto sale de su proporción (916 × 500).
/// Con `beat` la «P» late, salvo con «Reducir movimiento».
struct BrandMark: View {
    var size: CGFloat = 24
    var beat = false
    var color: Color = Palette.gold
    @State private var low = false

    var body: some View {
        ZStack {
            BrandShape(part: .a).fill(color)
            BrandShape(part: .p).fill(color)
                .opacity(low ? 0.35 : 1)
                .animation(beat ? .spring(response: 0.6, dampingFraction: 0.55).repeatForever() : nil, value: low)
        }
        .frame(width: size, height: size * 500 / 916)
        .accessibilityHidden(true)
        .onAppear { if beat && !A11y.reduceMotion { low = true } }
    }
}

/// Firma de la cabecera de Hoy (diseño de ChatGPT): el AP dorado y AUTOPILOT, como `BrandLockup` en la web.
struct BrandLockup: View {
    var body: some View {
        HStack(spacing: 8) {
            BrandMark(size: 30)
            Text("AUTOPILOT").font(.inter(size: 15, weight: .bold))
                .foregroundStyle(Palette.foreground)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Autopilot")
    }
}

/// El icono de la app (cuadro dorado y el AP negro, de scripts/gen-icon.mjs) para el
/// arranque, el acceso, el registro, la bienvenida y «¿Quién entrena?». Esquinas del iPhone (22,37 %)
/// y sombra suave; igual que `AppIconMark` en la web.
struct AppIconMark: View {
    var size: CGFloat = 64

    var body: some View {
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous))
            .shadow(color: .black.opacity(0.6), radius: size * 0.12, y: size * 0.1)
            .accessibilityHidden(true)
    }
}

/// Buscador en píldora, plano (sin relieve): lupa, texto y «Borrar» con zona táctil de 44. Lo usan
/// la biblioteca de ejercicios y los buscadores de ejercicios; es `SearchPill` en la web
/// (`search-pill.tsx`), con el mismo alto, los mismos márgenes y las mismas etiquetas.
struct SearchPill: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").resizable().frame(width: 16, height: 16).foregroundStyle(Palette.muted)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .font(.apBody).textFieldStyle(.plain).autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
                #endif
                .accessibilityLabel(prompt)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark").resizable().frame(width: 16, height: 16).foregroundStyle(Palette.muted)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel("Borrar búsqueda")
            }
        }
        .padding(.leading, 16).padding(.trailing, text.isEmpty ? 16 : 4).frame(minHeight: 44)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
    }
}

/// Carga con la firma de marca en lugar del `ProgressView` genérico. Gris por defecto; dentro de
/// un botón dorado va en el color de su texto (`Palette.background`), como `text-primary-foreground`
/// en la web. (`.tint` no le afecta: el color se pasa aquí.)
struct BrandLoader: View {
    var size: CGFloat = 20
    var color: Color = Palette.muted
    var body: some View {
        BrandMark(size: size, beat: true, color: color)
            .accessibilityElement()
            .accessibilityLabel("Cargando")
    }
}


/// Anillo pequeño con el reparto de macros (proteína, carbos, grasas) en tres tonos de dorado.
struct MacroRingSmall: View {
    let p: Double, c: Double, f: Double
    var size: CGFloat = 32
    var body: some View {
        let parts = [p * 4, c * 4, f * 9]
        let total = max(1, parts.reduce(0, +))
        let shades = [Palette.gold, Palette.gold.opacity(0.6), Palette.gold.opacity(0.32)]
        ZStack {
            Circle().stroke(Palette.secondary, lineWidth: 3.5)
            ForEach(0..<3, id: \.self) { i in
                let start = parts[..<i].reduce(0, +) / total
                Circle().trim(from: start + 0.02, to: max(start + 0.02, start + parts[i] / total - 0.02))
                    .stroke(shades[i], style: StrokeStyle(lineWidth: 3.5, lineCap: .round)).rotationEffect(.degrees(-90))
            }
            Image(systemName: "fork.knife").resizable().scaledToFit().frame(width: 14, height: 14).foregroundStyle(Palette.gold)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Macros estimados con el onboarding cuando no se puede leer el plan (sin Plus): misma fórmula
/// que `resolveNutritionPreview` de la web; grasas al 25 % de las kcal y el resto en carbohidratos.
enum MacroEstimate {
    static func load(userId: UUID) async -> (kcal: Double, p: Double, c: Double, f: Double)? {
        struct O: Decodable { let weight: Double?; let sex: String?; let goal: String? }
        guard let o: O = try? await Backend.client.from("onboarding").select("weight, sex, goal").eq("user_id", value: userId).single().execute().value,
              let w = o.weight else { return nil }
        return estimate(weight: w, sex: o.sex, goal: o.goal)
    }

    /// Como `resolveNutritionPreview` de la web: nil si el peso no es válido.
    static func estimate(weight w: Double, sex: String?, goal: String?) -> (kcal: Double, p: Double, c: Double, f: Double)? {
        guard w > 30, w <= 300 else { return nil }
        let base = sex == "female" ? w * 28 : w * 32
        let kcal = max(1200, (goal == "lose_weight" ? base - 350 : goal == "gain_muscle" ? base + 300 : base).rounded())
        let p = (w * 2).rounded(), f = (kcal * 0.25 / 9).rounded()
        return (kcal, p, max(0, ((kcal - p * 4 - f * 9) / 4).rounded()), f)
    }
}


/// Fotos de ejercicio dentro de la paleta (rediseño 12-2026): el amarillo del músculo pasa al dorado de
/// marca conservando su sombreado, y los casi negros del fondo se funden con el negro de la app. La figura
/// no cambia. Solo para `site-assets/exercise-images/`; nunca fotos de personas, comidas ni portadas.
enum ExerciseTint {
    static func applies(to url: URL) -> Bool { url.path.contains("/exercise-images/") }
    /// Versión de modo claro u oscuro (fondo blanco/negro propio).
    static func isThemed(_ url: URL) -> Bool { url.path.contains("/exercise-images/light/") || url.path.contains("/exercise-images/dark/") }

    static func apply(_ image: CGImage) -> CGImage? {
        let w = image.width, h = image.height
        guard w > 0, h > 0,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let data = ctx.data else { return nil }
        let px = data.bindMemory(to: UInt8.self, capacity: w * h * 4)
        // Dorado de marca (#D6B45B) y su luminancia, para teñir sin aplanar el volumen.
        let gold: (Float, Float, Float) = (0.839, 0.706, 0.357)
        let goldLum: Float = 0.299 * gold.0 + 0.587 * gold.1 + 0.114 * gold.2
        for i in stride(from: 0, to: w * h * 4, by: 4) {
            var r = Float(px[i]) / 255, g = Float(px[i + 1]) / 255, b = Float(px[i + 2]) / 255
            let a = Float(px[i + 3]) / 255
            // Cuánto es «amarillo pintado»: rojo y verde altos, azul bajo.
            let m = min(1, max(0, ((r + g) / 2 - b - 0.2 * a) * 4))
            if m > 0 {
                let lum = 0.299 * r + 0.587 * g + 0.114 * b
                let k = min(1.25, lum / goldLum) * 0.85
                r += (gold.0 * k - r) * m; g += (gold.1 * k - g) * m; b += (gold.2 * k - b) * m
            }
            px[i] = UInt8(min(a, r) * 255); px[i + 1] = UInt8(min(a, g) * 255); px[i + 2] = UInt8(min(a, b) * 255)
        }
        return ctx.makeImage()
    }
}


/// «‹» suelto (rediseño 12-2026): sin la burbuja de cristal de iOS 26, como el resto de iconos.
struct PlainBackButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { Haptics.tap(); dismiss() } label: {
                        Image(systemName: "chevron.left").font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(Palette.foreground)
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Atrás")
                }.withoutGlass()
            }
        #else
        content
        #endif
    }
}

extension View {
    func plainBackButton() -> some View { modifier(PlainBackButton()) }
}

#if os(iOS)
import UIKit
/// Con «‹» propio, el gesto de deslizar desde el borde para volver sigue funcionando (nativo).
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }
    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }
}
#endif


// MARK: - Deshacer

/// Aviso con «Deshacer» (premium 12-2026): toda acción importante dice qué ha pasado y se puede
/// deshacer durante unos segundos, en vez de pedir confirmación antes. Un solo aviso a la vez.
@MainActor
final class UndoCenter: ObservableObject {
    static let shared = UndoCenter()
    struct Item: Identifiable { let id = UUID(); let message: String; let undo: () -> Void }
    @Published private(set) var item: Item?
    private var hideTask: Task<Void, Never>?

    func show(_ message: String, seconds: Double = 5, undo: @escaping () -> Void) {
        hideTask?.cancel()
        let next = Item(message: message, undo: undo)
        withAnimation(.snappy) { item = next }
        A11y.announce("\(message). Puedes deshacerlo.")
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, self?.item?.id == next.id else { return }
            withAnimation(.snappy) { self?.item = nil }
        }
    }

    func performUndo() {
        guard let current = item else { return }
        hideTask?.cancel()
        Haptics.tap()
        current.undo()
        withAnimation(.snappy) { item = nil }
    }

    func dismiss() { hideTask?.cancel(); withAnimation(.snappy) { item = nil } }
}

/// La tarjeta del aviso: el texto y «Deshacer» en dorado, flotando sobre el contenido.
struct UndoToast: View {
    @ObservedObject private var center = UndoCenter.shared

    var body: some View {
        if let item = center.item {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.gold)
                    .accessibilityHidden(true)
                Text(item.message).font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button("Deshacer") { center.performUndo() }
                    .font(.apSubhead.weight(.bold)).foregroundStyle(Palette.gold)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .surface(Radius.card + 4)
            .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
            .padding(.horizontal, 12).padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .id(item.id)
        }
    }
}

// MARK: - Referencias Claude (12-2026)

/// Fila de filtros en cápsulas (Notificaciones, Récords, Biblioteca, Buscar alimentos): la activa en
/// dorado macizo con texto oscuro y las demás sobre la tarjeta. Se desplaza en horizontal si no cabe.
struct FilterChips: View {
    let options: [String]
    @Binding var selection: Int
    /// Reparte el ancho a partes iguales (Notificaciones) en vez de desplazarse.
    var fill = false

    var body: some View {
        Group {
            if fill {
                HStack(spacing: 6) { chips }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { chips }
                }
                .scrollClipDisabled()
            }
        }
    }

    @ViewBuilder private var chips: some View {
        ForEach(options.indices, id: \.self) { i in
            let on = i == selection
            Button {
                Haptics.selection()
                selection = i
            } label: {
                Text(options[i]).font(.inter(size: 15, weight: on ? .semibold : .medium)).lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(on ? Palette.onGold : Palette.foreground)
                    .padding(.horizontal, fill ? 4 : 16)
                    .frame(maxWidth: fill ? .infinity : nil)
                    .frame(height: 40)
                    .background(Capsule(style: .continuous).fill(on ? Palette.gold : Palette.card))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }
}

/// Icono fino dentro de un círculo oscuro (filas de Notificaciones y listas de Ajustes).
struct RoundIcon: View {
    let symbol: String
    var tint: Color = Palette.foreground
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.4, weight: .regular))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(Circle().fill(Palette.secondary))
            .accessibilityHidden(true)
    }
}

/// Botón redondo de la barra (campana, «···», calendario): icono sobre un círculo gris.
struct CircleIconButton: View {
    let symbol: String
    var label: String
    var dot = false
    let action: () -> Void

    var body: some View {
        Button { Haptics.tap(); action() } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.foreground)
                .frame(width: 40, height: 40)
                .background(Circle().fill(Palette.card))
                .overlay(alignment: .topTrailing) {
                    if dot { Circle().fill(Palette.gold).frame(width: 9, height: 9).offset(x: -2, y: 2) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Portadas incluidas en la app (mismo estilo: negro con luz dorada). Cada rutina o sesión sin foto
/// propia recibe siempre la misma, elegida por su nombre: ya no sale el mismo disco de 20 kg en todas.
/// Las de calistenia (barra, anillas, paralelas) van a las rutinas de calistenia.
enum CoverPhoto {
    static let gym = ["cover-1", "cover-2", "cover-3", "cover-4", "cover-5"]
    static let calisthenics = ["cover-6", "cover-7", "cover-8", "cover-9"]

    static func name(for key: String?) -> String {
        let k = (key ?? "").lowercased().folding(options: .diacriticInsensitive, locale: .current)
        let calis = ["calistenia", "dominad", "anilla", "barra fija", "street", "muscle", "planch", "lever", "fondos"].contains { k.contains($0) }
        let pool = calis ? calisthenics : gym
        guard !k.isEmpty else { return pool[0] }
        let hash = k.unicodeScalars.reduce(UInt32(5381)) { ($0 &* 33) &+ $1.value }
        return pool[Int(hash % UInt32(pool.count))]
    }
}

// MARK: - Ilustraciones de ejercicio adaptativas

/// Convierte la ilustración de un ejercicio en un PNG real con transparencia y la adapta a la apariencia,
/// como haría un diseñador con dos exportaciones: en oscuro, figura clara; en claro, figura oscura.
/// - Fondo negro o blanco → se recorta (alfa por luminancia y se «desmatiza» el color, sin halos).
/// - Ya transparente → se respeta.
/// - Foto real (fondo de color/medio) → se deja tal cual.
/// La inversión es de luminosidad conservando el tono (el dorado del músculo sigue siendo dorado)
/// y se recorta el margen vacío para que la figura llene su hueco. Se cachea por URL y apariencia.
/// Fondo de pantalla en modo claro (`Palette.background`): el visor de ejercicios se funde con él.
enum LightBackdrop { static let r: Float = 0.949, g: Float = 0.949, b: Float = 0.969 }

enum ArtworkKeyer {
    struct Result { let image: CGImage; let isArtwork: Bool }
    nonisolated(unsafe) private static let cache = NSCache<NSString, CGImageBox>()
    final class CGImageBox { let r: Result; init(_ r: Result) { self.r = r } }

    static func cached(_ key: String) -> Result? { cache.object(forKey: key as NSString)?.r }

    static func process(_ src: CGImage, dark: Bool, video: Bool = false, key: String) -> Result {
        if let hit = cached(key) { return hit }
        let r = run(src, dark: dark, video: video)
        cache.setObject(CGImageBox(r), forKey: key as NSString)
        return r
    }

    private static func smooth(_ e0: Float, _ e1: Float, _ x: Float) -> Float {
        let t = max(0, min(1, (x - e0) / (e1 - e0))); return t * t * (3 - 2 * t)
    }

    private static func run(_ src: CGImage, dark: Bool, video: Bool) -> Result {
        let w = src.width, h = src.height, N = w * h
        guard w > 2, h > 2 else { return Result(image: src, isArtwork: false) }
        var px = [UInt8](repeating: 0, count: N * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: info) else {
            return Result(image: src, isArtwork: false)
        }
        ctx.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Color sin premultiplicar, luminancia y alfa de origen.
        var r = [Float](repeating: 0, count: N), g = r, b = r, lum = r, a0 = r
        for p in 0..<N {
            let i = p * 4, a = Float(px[i + 3]) / 255
            a0[p] = a
            if a > 0 { r[p] = Float(px[i]) / 255 / a; g[p] = Float(px[i + 1]) / 255 / a; b[p] = Float(px[i + 2]) / 255 / a }
            lum[p] = 0.2126 * r[p] + 0.7152 * g[p] + 0.0722 * b[p]
        }
        // Borde: ¿transparente, negro, blanco o foto? Se decide por mayoría, no por media: una máquina
        // que toca el borde no convierte la ilustración en «foto».
        var border: [Int] = []
        for x in 0..<w { border.append(x); border.append((h - 1) * w + x) }
        for y in 0..<h { border.append(y * w); border.append(y * w + w - 1) }
        var nT = 0, nB = 0, nW = 0
        for p in border {
            if a0[p] < 0.2 { nT += 1 } else if lum[p] < 0.1 { nB += 1 } else if lum[p] > 0.9 { nW += 1 }
        }
        let n = border.count
        enum Kind { case transparent, black, white }
        let kind: Kind
        if nT * 10 >= n * 6 { kind = .transparent }
        else if nB * 10 >= n * 6 { kind = .black }
        else if nW * 10 >= n * 6 { kind = .white }
        else { return Result(image: src, isArtwork: false) }

        // 1) Máscara de fondo: relleno por inundación desde el borde (lo que está DENTRO de la figura o de
        //    la máquina, aunque sea negro o blanco, se queda), más los huecos grandes del color del fondo
        //    (entre las barras de una máquina). El borde suave sale de la luminancia (antialias sin halo).
        var al = a0
        if kind != .transparent {
            let bg: Float = kind == .black ? 0 : 1
            func dist(_ p: Int) -> Float { abs(lum[p] - bg) + 0.5 * (max(r[p], g[p], b[p]) - min(r[p], g[p], b[p])) }
            var isBG = [Bool](repeating: false, count: N)
            var stack: [Int] = []
            for p in border where dist(p) < 0.16 && !isBG[p] { isBG[p] = true; stack.append(p) }
            while let p = stack.popLast() {
                let x = p % w, y = p / w
                for q in [x > 0 ? p - 1 : -1, x < w - 1 ? p + 1 : -1, y > 0 ? p - w : -1, y < h - 1 ? p + w : -1] where q >= 0 && !isBG[q] && dist(q) < 0.16 {
                    isBG[q] = true; stack.append(q)
                }
            }
            // Huecos cerrados del color exacto del fondo y de cierto tamaño.
            var seen = isBG
            let minHole = max(24, N / 600)
            for s in 0..<N where !seen[s] && dist(s) < 0.035 {
                var comp: [Int] = [s]; seen[s] = true; var k = 0
                while k < comp.count {
                    let p = comp[k]; k += 1
                    let x = p % w, y = p / w
                    for q in [x > 0 ? p - 1 : -1, x < w - 1 ? p + 1 : -1, y > 0 ? p - w : -1, y < h - 1 ? p + w : -1] where q >= 0 && !seen[q] && dist(q) < 0.035 {
                        seen[q] = true; comp.append(q)
                    }
                }
                if comp.count >= minHole { for p in comp { isBG[p] = true } }
            }
            for p in 0..<N {
                if isBG[p] {
                    // Píxel de fondo o de borde suave: alfa por distancia al color del fondo.
                    let a = smooth(0.03, 0.16, dist(p))
                    al[p] = a
                    if a > 0.001 {  // desmatizar: quitar la mezcla con el fondo
                        r[p] = min(1, max(0, (r[p] - bg * (1 - a)) / a))
                        g[p] = min(1, max(0, (g[p] - bg * (1 - a)) / a))
                        b[p] = min(1, max(0, (b[p] - bg * (1 - a)) / a))
                    }
                } else { al[p] = 1 }
            }
        }

        // 2) Tono según la apariencia. La referencia (fondo negro) ya es «modo oscuro»; la de fondo
        //    blanco es «modo claro». Si no coincide con la pantalla, se invierte la luminosidad
        //    conservando el tono (el dorado sigue dorado).
        let sourceIsDark: Bool
        switch kind {
        case .black: sourceIsDark = true
        case .white: sourceIsDark = false
        case .transparent:
            var sl: Float = 0, sa: Float = 0
            for p in 0..<N { sl += lum[p] * al[p]; sa += al[p] }
            sourceIsDark = sa > 0 ? sl / sa > 0.5 : true   // figura clara → pensada para fondo oscuro
        }
        // Miniaturas: la versión a color (modo claro de Admin) se usa tal cual en las dos apariencias, así
        // se ven iguales en oscuro y en claro; solo una figura blanca pensada para fondo negro se pasa a
        // oscura en modo claro (si no, desaparecería). En el visor con clip, lo mismo que el vídeo.
        let invert = video ? dark != sourceIsDark : (!dark && kind == .black)

        // 3) Recorte del margen vacío.
        var x0 = w, y0 = h, x1 = 0, y1 = 0
        for y in 0..<h { for x in 0..<w where al[y * w + x] > 0.06 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        if x1 <= x0 || y1 <= y0 { return Result(image: src, isArtwork: false) }
        if video {
            // Con clip encima: el encuadre completo, idéntico al del vídeo (sin salto al arrancar).
            x0 = 0; y0 = 0; x1 = w - 1; y1 = h - 1
        } else {
            let pad = Int(Float(max(x1 - x0, y1 - y0)) * 0.06)
            x0 = max(0, x0 - pad); y0 = max(0, y0 - pad); x1 = min(w - 1, x1 + pad); y1 = min(h - 1, y1 + pad)
        }
        let ow = x1 - x0 + 1, oh = y1 - y0 + 1
        var out = [UInt8](repeating: 0, count: ow * oh * 4)
        for y in 0..<oh {
            for x in 0..<ow {
                let p = (y + y0) * w + (x + x0), o = (y * ow + x) * 4
                var cr = r[p], cg = g[p], cb = b[p]
                if invert {
                    // Igual que el clip (CIColorInvert + giro de tono de 180°): se invierte la luma y se
                    // conserva la crominancia; así miniatura y vídeo tienen exactamente los mismos colores.
                    let d = 1 - 2 * (0.299 * cr + 0.587 * cg + 0.114 * cb)
                    cr = min(1, max(0, cr + d)); cg = min(1, max(0, cg + d)); cb = min(1, max(0, cb + d))
                }
                // Rango tonal para que las piezas oscuras (o claras) de una máquina se lean sobre la tarjeta:
                // en oscuro nada baja de un gris carbón; en claro nada sube a blanco puro.
                // En el visor, el mismo tono que su clip en movimiento (sin salto al empezar el vídeo).
                if video {
                    if invert && !dark { cr *= LightBackdrop.r; cg *= LightBackdrop.g; cb *= LightBackdrop.b }
                } else if !dark && invert {
                    cr *= LightBackdrop.r; cg *= LightBackdrop.g; cb *= LightBackdrop.b
                }
                // Versión propia de la apariencia (p. ej. la de modo claro): sus colores tal cual,
                // los mismos que su animación grande.
                let a = al[p]
                out[o] = UInt8(max(0, min(255, cr * a * 255)))
                out[o + 1] = UInt8(max(0, min(255, cg * a * 255)))
                out[o + 2] = UInt8(max(0, min(255, cb * a * 255)))
                out[o + 3] = UInt8(max(0, min(255, a * 255)))
            }
        }
        guard let octx = CGContext(data: &out, width: ow, height: oh, bitsPerComponent: 8, bytesPerRow: ow * 4, space: cs, bitmapInfo: info),
              let img = octx.makeImage() else { return Result(image: src, isArtwork: false) }
        return Result(image: img, isArtwork: true)
    }
}

/// Ilustración de ejercicio con fondo transparente y adaptada a oscuro/claro (ver `ArtworkKeyer`).
/// Las fotos reales se muestran rellenando su hueco; las ilustraciones, enteras y centradas.
struct KeyedArtwork<Placeholder: View>: View {
    let url: URL
    var maxSide: CGFloat = 96
    /// Visor con clip: mismo tono que el vídeo adaptado.
    var video = false
    @ViewBuilder var placeholder: () -> Placeholder
    @Environment(\.colorScheme) private var scheme
    @State private var result: ArtworkKeyer.Result?
    @State private var shownKey: String?

    private var key: String { "\(url.absoluteString)|\(Int(maxSide))|\(scheme == .dark ? "d" : "l")\(video ? "v" : "")" }

    var body: some View {
        Group {
            if BundledFigure.isFigure(url) {
                // Figura propia: su miniatura ya viene recortada y con la luz de cada apariencia.
                Image(decorative: BundledFigure.thumbName(url, dark: LightMedia.resolved(scheme) == .dark))
                    .resizable().interpolation(.high).scaledToFit()
            } else if let result {
                Image(decorative: result.image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: result.isArtwork && !video ? .fit : .fill)
                    .transition(.opacity)
            } else {
                placeholder()
            }
        }
        .task(id: key) {
            guard !BundledFigure.isFigure(url) else { return }
            let k = key
            if let hit = ArtworkKeyer.cached(k) { result = hit; return }
            guard let img = await ImageCache.shared.load(url, maxSide: maxSide), let cg = img.keyerCGImage else { return }
            let dark = scheme == .dark, video = video
            let r = await Task.detached(priority: .userInitiated) { ArtworkKeyer.process(cg, dark: dark, video: video, key: k) }.value
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.18)) { result = r }
        }
    }
}

extension PlatformImage {
    var keyerCGImage: CGImage? {
        #if os(iOS)
        return cgImage
        #else
        return cgImage(forProposedRect: nil, context: nil, hints: nil)
        #endif
    }
}


// MARK: - Escenario de ejercicio (profundidad)

/// Escenario donde «vive» la figura del ejercicio, como en Fitness+ o Symmetry: un foco suave desde
/// arriba, el fondo que cae hacia abajo y una sombra de suelo bajo la figura. Da presencia y volumen sin
/// añadir elementos: la figura PNG flota en un espacio, no en un recuadro plano.
struct ExerciseStage: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        GeometryReader { geo in
            ZStack {
                LinearGradient(colors: dark ? [Color(white: 0.15), Color(white: 0.055)] : [.white, Color(white: 0.965)],
                               startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [dark ? Color.white.opacity(0.09) : Color.white, .clear],
                               center: UnitPoint(x: 0.5, y: 0.32), startRadius: 0, endRadius: geo.size.width * 0.6)
                // Sombra de suelo: ancla la figura.
                Ellipse()
                    .fill(Color.black.opacity(dark ? 0.6 : 0.09))
                    .frame(width: geo.size.width * 0.5, height: geo.size.height * 0.09)
                    .blur(radius: 14)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.88)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Fondo de miniatura con relieve: un degradado mínimo y un filo de luz arriba (en vez de un disco plano).
struct ArtTile<S: InsettableShape>: View {
    let shape: S
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let dark = scheme == .dark
        shape
            .fill(LinearGradient(colors: dark ? [Color(white: 0.19), Color(white: 0.11)] : [.white, Color(white: 0.94)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(dark ? 0.12 : 0.9), Color.black.opacity(dark ? 0.2 : 0.06)],
                                                       startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

// MARK: - Figuras propias incluidas en la app (12-2026)

/// Los ejercicios con animación propia (figura grafito y músculo dorado), guardados en
/// `Assets.xcassets/Figuras`: se ven sin conexión y al instante. Tienen el fondo transparente, así que la
/// misma animación vale para oscuro y claro; la miniatura (`mini-…-d` / `mini-…-l`) sí tiene una
/// versión por apariencia, con más luz en oscuro para que se distinga a 40–60 pt.
/// Se piden por nombre de ejercicio y viajan por la app como una URL propia (`apfigura://slug`).
enum BundledFigure {
    static let scheme = "apfigura"

    /// Nombre del ejercicio (sin tildes, mayúsculas ni preposiciones) → figura.
    private static let slugs: [String: String] = [
        "press banca": "press-banca",
        "press horizontal mancuernas": "press-horizontal-mancuernas",
        "press banca mancuernas": "press-horizontal-mancuernas",
        "elevacion lateral mancuernas": "elevacion-lateral-mancuernas",
        "elevaciones laterales mancuernas": "elevacion-lateral-mancuernas",
        "remo polea": "remo-unilateral-polea",
        "remo sentado polea": "remo-unilateral-polea",
        "press horizontal barra": "press-banca",
        "press horizontal maquina": "press-pecho-maquina",
        "peck deck": "pec-deck",
        "jalon pecho agarre ancho": "jalon-pecho",
        "remo pecho apoyado": "remo-maquina",
        "elevacion lateral polea": "elevacion-lateral-unilateral-polea",
        "extension triceps cuerda": "extension-triceps-polea",
        "peso muerto rumano": "peso-muerto-rumano-mancuernas",
        "gemelos": "gemelos-maquina",
        "serratus punches": "serratus-punch-polea",
        "press inclinado mancuernas": "press-inclinado-mancuernas",
        "jalon pecho": "jalon-pecho",
        "remo unilateral polea": "remo-unilateral-polea",
        "pec deck": "pec-deck",
        "elevacion lateral unilateral polea": "elevacion-lateral-unilateral-polea",
        "curl biceps polea": "curl-biceps-polea",
        "extension triceps por encima cabeza": "extension-triceps-cabeza",
        "prensa": "prensa",
        "extension cuadriceps": "extension-cuadriceps",
        "curl femoral sentado": "curl-femoral-sentado",
        "hip thrust": "hip-thrust",
        "abductores maquina": "abductores-maquina",
        "gemelos maquina": "gemelos-maquina",
        "press inclinado maquina": "press-inclinado-maquina",
        "press pecho maquina": "press-pecho-maquina",
        "aperturas polea": "aperturas-polea",
        "extension triceps polea": "extension-triceps-polea",
        "remo maquina": "remo-maquina",
        "pullover polea": "pullover-polea",
        "pajaros maquina": "pajaros-maquina",
        "pajaros polea": "pajaros-polea",
        "curl martillo": "curl-martillo",
        "peso muerto rumano mancuernas": "peso-muerto-rumano-mancuernas",
        "curl femoral": "curl-femoral",
        "curl femoral tumbado": "curl-femoral",
        "patada gluteo maquina": "patada-gluteo-maquina",
        "aductores maquina": "aductores-maquina",
        "crunch polea": "crunch-polea",
        "elevaciones piernas": "elevaciones-piernas",
        "plancha lateral": "plancha-lateral",
        "serratus punch polea": "serratus-punch-polea",
        "respiracion 90 90": "respiracion-90-90",
        "movilidad toracica": "movilidad-toracica",
        "paseo suave": "paseo-suave",
    ]
    private static let fillers: Set<String> = ["de", "del", "en", "con", "la", "el", "al", "a"]

    static func slug(_ name: String) -> String? {
        let words = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es"))
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { !fillers.contains($0) }
        return slugs[words.joined(separator: " ")]
    }

    static func url(_ name: String) -> String? { slug(name).map { "\(scheme)://\($0)" } }
    static func isFigure(_ url: URL?) -> Bool { url?.scheme == scheme }
    static func isFigure(_ url: String?) -> Bool { url?.hasPrefix(scheme + "://") == true }
    static func thumbName(_ url: URL, dark: Bool) -> String { "mini-\(url.host ?? "")-\(dark ? "d" : "l")" }
}

/// Animación `.apfig`: cabecera «APF1», nº de fotogramas, ms por fotograma, ancho y alto (u16), la longitud
/// de cada fotograma (u32) y los fotogramas en WebP con transparencia. Cada uno se decodifica solo cuando
/// toca, fuera del hilo principal: nunca está la animación entera en memoria.
struct FigurePack: Sendable {
    let data: Data
    let ranges: [Range<Int>]
    let step: Double

    static func load(_ slug: String) -> FigurePack? {
        guard let data = NSDataAsset(name: "fig-\(slug)")?.data, data.count > 12, data.prefix(4) == Data("APF1".utf8) else { return nil }
        func u16(_ i: Int) -> Int { Int(data[data.startIndex + i]) | Int(data[data.startIndex + i + 1]) << 8 }
        let count = u16(4), ms = u16(6)
        guard count > 0, data.count > 12 + count * 4 else { return nil }
        var start = 12 + count * 4
        var ranges: [Range<Int>] = []
        for i in 0..<count {
            let length = u16(12 + i * 4) | u16(14 + i * 4) << 16
            guard start + length <= data.count else { return nil }
            ranges.append((data.startIndex + start)..<(data.startIndex + start + length))
            start += length
        }
        return FigurePack(data: data, ranges: ranges, step: Double(max(ms, 20)) / 1000)
    }

    func frame(_ i: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data.subdata(in: ranges[i]) as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }
}

/// La figura en bucle, a su ritmo. Se para sola al salir de la pantalla y, con «Reducir movimiento», se
/// queda en el primer fotograma.
struct BundledFigurePlayer<Content: View>: View {
    let url: URL
    @ViewBuilder var content: (Image) -> Content
    @State private var frame: CGImage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let frame { content(Image(decorative: frame, scale: 1)) } else { Color.clear }
        }
        .task(id: "\(url.absoluteString)|\(reduceMotion)") {
            let slug = url.host ?? ""
            guard let pack = await Task.detached(priority: .userInitiated, operation: { FigurePack.load(slug) }).value else { return }
            let clock = ContinuousClock(), start = clock.now
            var tick = 0
            while !Task.isCancelled {
                let i = tick % pack.ranges.count
                let image = await Task.detached(priority: .userInitiated) { pack.frame(i) }.value
                guard !Task.isCancelled else { return }
                if let image { frame = image }
                if reduceMotion { return }
                // El fotograma lo marca el reloj: si el iPhone va cargado se salta alguno, no se ralentiza.
                let elapsed = (clock.now - start) / .seconds(1)
                tick = max(tick + 1, Int(elapsed / pack.step))
                try? await clock.sleep(until: start + .seconds(Double(tick) * pack.step))
            }
        }
    }
}
