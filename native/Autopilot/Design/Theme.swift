import SwiftUI
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Lenguaje de diseño de Autopilot (.claude/design): negro, dorado contenido,
/// tarjetas sin borde de 22/28 pt, botones y campos en píldora, cifras grandes redondeadas.
enum Palette {
    /// Color dinámico: oscuro en dark mode, claro en light mode (UIKit en iPhone, AppKit en Mac).
    private static func dynamic(dark: (CGFloat, CGFloat, CGFloat), light: (CGFloat, CGFloat, CGFloat)) -> Color {
        dynamic(dark: (dark.0, dark.1, dark.2, 1), light: (light.0, light.1, light.2, 1))
    }

    private static func dynamic(dark: (CGFloat, CGFloat, CGFloat, CGFloat), light: (CGFloat, CGFloat, CGFloat, CGFloat)) -> Color {
        #if os(macOS)
        Color(NSColor(name: nil) { appearance in
            let (r, g, b, a) = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: r, green: g, blue: b, alpha: a)
        })
        #else
        Color(UIColor { trait in
            let (r, g, b, a) = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: r, green: g, blue: b, alpha: a)
        })
        #endif
    }

    /// --background: negro puro (#000) y, en claro, el gris agrupado de iOS (#F2F2F7)
    static let background = dynamic(dark: (0, 0, 0), light: (0.949, 0.949, 0.969))
    /// --foreground (#F2F2F2)
    static let foreground = dynamic(dark: (0.949, 0.949, 0.949), light: (0.06, 0.06, 0.07))
    /// --card: la tarjeta compartida de iOS (#1C1C1E), con microrelieve neutro
    static let card = dynamic(dark: (0.110, 0.110, 0.118), light: (1, 1, 1))
    /// --secondary: relleno de controles de iOS (#2C2C2E / #E5E5EA)
    static let secondary = dynamic(dark: (0.173, 0.173, 0.180), light: (0.898, 0.898, 0.918))
    /// --muted-foreground: el gris del sistema (#8E8E93), un punto frío, no el gris apagado
    static let muted = dynamic(dark: (0.591, 0.591, 0.609), light: (0.403, 0.403, 0.42))
    /// Dorado de marca (#C6A15B)
    static let gold = dynamic(dark: (0.776, 0.631, 0.357), light: (0.541, 0.380, 0.043))
    static let destructive = Color(red: 1.0, green: 0.271, blue: 0.227)
    /// --success
    static let success = Color(red: 0.18, green: 0.82, blue: 0.34)
    /// --border: separador de iOS (#38383A / #C6C6C8)
    static let separator = dynamic(dark: (0.220, 0.220, 0.227), light: (0.776, 0.776, 0.784))
    /// --accent
    static let accent = dynamic(dark: (0.220, 0.220, 0.227), light: (0.776, 0.776, 0.784))
    /// --border (#38383A)
    static let border = dynamic(dark: (0.220, 0.220, 0.227), light: (0.776, 0.776, 0.784))

    /// Campo de entrada: más claro que secondary para contrastar sobre card (#2B2B2B en dark).
    /// Resuelve el problema de los campos invisibles en exterior (0.03 de diferencia → 0.09).
    static let fieldSurface = dynamic(dark: (0.110, 0.110, 0.118), light: (1, 1, 1))

    // Microrelieve compartido con `--surface-*` y `--control-*` de la web:
    // contraste y espacio primero; luz neutra y sombra corta, casi imperceptibles.
    static let sheen = dynamic(dark: (1, 1, 1, 0.035), light: (1, 1, 1, 0.025))
    static let edge = dynamic(dark: (1, 1, 1, 0.045), light: (0, 0, 0, 0.035))
    static let shadow = dynamic(dark: (0, 0, 0, 0.16), light: (0, 0, 0, 0.06))
    /// Extremos del degradado dorado (`--gold-sheen`), con `gold` en el centro.
    static let goldLight = dynamic(dark: (0.831, 0.722, 0.478), light: (0.704, 0.537, 0.176))
    static let goldDeep = dynamic(dark: (0.659, 0.529, 0.290), light: (0.482, 0.334, 0.078))
    /// Bajadas del dropset: el azul de información, uno solo para todas las pantallas.
    static let drop = Color(red: 0.35, green: 0.62, blue: 1)
    /// Barra de pestañas flotante (`--chrome-sheen`).
    static let chromeTop = dynamic(dark: (0.110, 0.110, 0.118, 0.94), light: (1, 1, 1, 0.94))
    static let chromeBottom = dynamic(dark: (0.110, 0.110, 0.118, 0.94), light: (1, 1, 1, 0.94))

    /// Relleno dorado de marca: el mismo en claro y oscuro, como el icono (nunca el dorado oscuro de texto).
    static let brandGoldTop = Color(red: 0.831, green: 0.722, blue: 0.478)
    static let brandGold = Color(red: 0.776, green: 0.631, blue: 0.357)
    static let brandGoldBottom = Color(red: 0.659, green: 0.529, blue: 0.290)
    /// Tinta sobre dorado: casi negro cálido, como el AP del icono. En los dos modos.
    static let onGold = Color(red: 0.07, green: 0.06, blue: 0.04)
}

/// Fondo de tarjeta estilo iOS agrupado: relleno plano y sombra corta, sin brillos ni filos.
/// (Antes llevaba microrelieve; el rediseño Apple lo aplana en toda la app.)
struct SurfaceBackground<S: InsettableShape>: View {
    let shape: S
    var fill: Color = Palette.card
    @Environment(\.colorScheme) private var scheme

    /// Profundidad (12-2026): en oscuro, la tarjeta recibe algo de luz arriba y un filo luminoso fino,
    /// como los paneles de iOS; en claro, un contorno casi invisible además de la sombra. Así las tarjetas
    /// se separan del fondo sin cajas pesadas.
    var body: some View {
        let dark = scheme == .dark
        shape.fill(fill)
            .overlay {
                if dark {
                    shape.fill(LinearGradient(colors: [Color.white.opacity(0.035), .clear], startPoint: .top, endPoint: .center))
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: dark ? [Color.white.opacity(0.10), Color.white.opacity(0.02)]
                                                : [Color.black.opacity(0.05), Color.black.opacity(0.03)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.7)
            )
            .shadow(color: Palette.shadow.opacity(0.5), radius: 8, y: 2)
    }
}

/// Superficie con Liquid Glass en iOS 26+ (el material real del sistema) y, antes, la tarjeta plana.
/// Es la pieza compartida para que el cristal sea el mismo en toda la app.
struct GlassSurface<S: InsettableShape>: View {
    let shape: S
    var interactive = false

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26, macOS 26, *) {
            Color.clear
                .glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            SurfaceBackground(shape: shape)
        }
        #else
        SurfaceBackground(shape: shape)
        #endif
    }
}

/// Relleno dorado (`.btn-gold` en la web): el dorado de marca, sin cambiar su tono.
struct GoldFill<S: InsettableShape>: View {
    let shape: S

    var body: some View {
        // El dorado de marca queda plano: la profundidad se reserva para las superficies neutras.
        shape.fill(Palette.brandGold)
    }
}

/// Control secundario estilo iOS: relleno plano del sistema, sin reflejo ni sombra.
struct RaisedFill<S: InsettableShape>: View {
    let shape: S
    var fill: Color = Palette.secondary

    var body: some View {
        shape.fill(fill)
    }
}

extension View {
    /// Tarjeta compartida de la app (sustituye a `.background(Palette.card, in: RoundedRectangle(…))`).
    func surface(_ radius: CGFloat = Radius.card) -> some View {
        background(SurfaceBackground(shape: RoundedRectangle(cornerRadius: radius, style: .continuous)))
    }
}

extension Text {
    /// Título de sección (jerarquía 12-2026): 20 pt en negrita y en el color del texto, para que cada bloque
    /// se lea de un vistazo («Comidas de hoy», «Tu fuerza», «Mi cuenta»). Antes era una etiqueta gris diminuta
    /// y todo pesaba lo mismo.
    func sectionKicker() -> some View {
        self.font(.apTitle3).foregroundStyle(Palette.foreground)
    }

    /// Antetítulo pequeño en mayúsculas espaciadas, solo encima de un título grande («TU PLAN» sobre el título).
    func eyebrow() -> some View {
        // 12-2026: como Apple, una línea pequeña en gris, sin mayúsculas ni espaciado.
        self.font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted)
    }
}

extension ToolbarContent {
    /// Sin la burbuja de cristal de iOS 26 (rediseño 12-2026): los botones de la barra van sueltos,
    /// como el resto de iconos de la app.
    @ToolbarContentBuilder func withoutGlass() -> some ToolbarContent {
        if #available(iOS 26.0, macOS 26.0, *) { self.sharedBackgroundVisibility(.hidden) } else { self }
    }
}

enum Radius {
    // Esquinas suaves y uniformes en toda la app (web, iPhone, Android y Mac): 22/28 px de tarjeta, como
    // en `.claude/design/README.md`. Un solo lenguaje de forma para que todas las pantallas encajen.
    static let chip: CGFloat = 14
    static let media: CGFloat = 16
    static let card: CGFloat = 22
    static let hero: CGFloat = 28
    /// Fichas cuadradas dentro de una tarjeta (botones de la cabecera del entreno).
    static let tile: CGFloat = 18
    /// Avisos pequeños (toast de Ajustes).
    static let small: CGFloat = 10
}

/// Escala de espaciado en pasos de 4 pt (como la escala de Tailwind de la web). Se adopta pantalla a
/// pantalla en las fases de rediseño; los valores fuera de escala (2, 6, 10, 14…) se revisan entonces.
enum Spacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
}

/// Preferencias de accesibilidad del sistema leídas de forma síncrona: `@Environment` solo
/// funciona dentro de una vista, y los `ButtonStyle` o los ayudantes estáticos no son vistas.
enum A11y {
    /// «Reducir movimiento»: las animaciones no esenciales deben quedar en cambio instantáneo.
    static var reduceMotion: Bool {
        #if os(iOS)
        UIAccessibility.isReduceMotionEnabled
        #elseif os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #else
        false
        #endif
    }

    /// VoiceOver activo: no se roba el foco (teclado, campos) al abrir una pantalla.
    static var voiceOver: Bool {
        #if os(iOS)
        UIAccessibility.isVoiceOverRunning
        #elseif os(macOS)
        NSWorkspace.shared.isVoiceOverEnabled
        #else
        false
        #endif
    }

    /// Anuncio para VoiceOver: estados que cambian sin mover el foco (error, aviso, éxito).
    static func announce(_ text: String) {
        AccessibilityNotification.Announcement(text).post()
    }
}

extension View {
    /// Anima solo si el usuario no ha pedido reducir el movimiento; con la preferencia activa el
    /// cambio de estado es instantáneo (las transiciones alternativas usan `.opacity`).
    @ViewBuilder func apAnimation<V: Equatable>(_ animation: Animation?, value: V, reduceMotion: Bool) -> some View {
        self.animation(reduceMotion ? nil : animation, value: value)
    }
}


/// Escala tipográfica de la web (`type-*`) en Inter; crece con el tamaño de texto (Dynamic Type).
extension Font {
    static let apLargeTitle = inter(size: 34, weight: .bold, relativeTo: .largeTitle)
    static let apTitle1 = inter(size: 28, weight: .bold, relativeTo: .title)
    static let apTitle2 = inter(size: 22, weight: .bold, relativeTo: .title2)
    static let apTitle3 = inter(size: 20, weight: .bold, relativeTo: .title3)
    static let apHeadline = inter(size: 17, weight: .semibold, relativeTo: .headline)
    static let apBody = inter(size: 17, relativeTo: .body)
    static let apSubhead = inter(size: 15, relativeTo: .subheadline)
    static let apFootnote = inter(size: 13, relativeTo: .footnote)
    static let apCaption = inter(size: 12, relativeTo: .caption2)
    static let apFigure = inter(size: 34, weight: .bold, relativeTo: .largeTitle).monospacedDigit()
    static let apFigureSmall = inter(size: 28, weight: .bold, relativeTo: .title).monospacedDigit()

    /// Títulos de pantalla y de sección: la letra del sistema en negrita, encajada en la escala real de
    /// iOS (34 / 28 / 22 / 20 / 17 / 15 / 13) para que todas las pantallas tengan el mismo ritmo que una
    /// app de Apple. La letra redondeada (`figure`) queda para las cifras.
    static func heading(_ figureSize: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        let scale: [CGFloat] = [34, 28, 22, 20, 17, 15, 13]
        let raw = (figureSize * 0.74).rounded()
        let snapped = scale.min { abs($0 - raw) < abs($1 - raw) } ?? raw
        return inter(size: snapped, weight: .bold, relativeTo: style)
    }
}

/// Tarjeta del sistema: sin borde, 22 pt, con la profundidad de `.surface`.
struct Card<Content: View>: View {
    var padding: CGFloat = 18
    var radius: CGFloat = Radius.card
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .surface(radius)
    }
}

/// Botón en píldora. `.primary` es la acción dorada (una por pantalla).
struct PillButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, outline, destructive }
    var kind: Kind = .primary
    var height: CGFloat = 50
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.apHeadline)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, 24)
            // Desactivado, el dorado pasa a gris (rediseño 12-2026): nunca un dorado transparente y turbio.
            .foregroundStyle(kind == .primary ? (isEnabled ? Palette.onGold : Palette.muted) : Palette.foreground)
            .background { fill }
            // Contorno claro de la portada («Ver demo», «Iniciar sesión»): acción secundaria sin relleno.
            .overlay { if kind == .outline { Capsule(style: .continuous).strokeBorder(Palette.foreground.opacity(0.3), lineWidth: 1) } }
            .opacity(isEnabled ? (configuration.isPressed ? 0.75 : 1) : (kind == .primary ? 1 : 0.4))
            // Microinteracción: la píldora se hunde un punto al pulsarla. Con «Reducir
            // movimiento» solo cambia la opacidad (que ya es instantánea, sin animación).
            .scaleEffect(configuration.isPressed && !A11y.reduceMotion ? 0.97 : 1)
            .animation(A11y.reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
            .contentShape(Capsule(style: .continuous))
    }

    /// Dorado y secundario con relieve, como `.btn-gold` y `.btn-raised` en la web.
    @ViewBuilder private var fill: some View {
        switch kind {
        case .primary:
            if isEnabled { GoldFill(shape: Capsule(style: .continuous)) }
            else { Capsule(style: .continuous).fill(Palette.secondary) }
        case .secondary: RaisedFill(shape: Capsule(style: .continuous))
        case .destructive: Capsule(style: .continuous).fill(Palette.destructive)
        case .outline: Color.clear
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var pillSecondary: PillButtonStyle { PillButtonStyle(kind: .secondary) }
    static var pillOutline: PillButtonStyle { PillButtonStyle(kind: .outline) }
    static var pillDestructive: PillButtonStyle { PillButtonStyle(kind: .destructive) }
}

/// Botón-tarjeta: además de abrir, se hunde de forma imperceptible al pulsarlo. Es el feedback
/// táctil que espera cualquiera al tocar una tarjeta grande (Inicio, Ajustes). Con «Reducir
/// movimiento» solo cambia la opacidad.
struct PressableCardStyle: ButtonStyle {
    var scale: CGFloat = 0.985
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !A11y.reduceMotion ? scale : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.93 : 1) : 0.4)
            .animation(A11y.reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableCardStyle {
    static var pressableCard: PressableCardStyle { PressableCardStyle() }
    static func pressableCard(scale: CGFloat) -> PressableCardStyle { PressableCardStyle(scale: scale) }
}

/// Respuesta al toque de una fila que no es un `Button` (una tarjeta con controles dentro): se
/// hunde al tocar como una celda de iOS y se cancela al arrastrar (scroll). Solo es feedback
/// visual: la acción la sigue llevando el gesto de la fila.
struct PressFeedback: ViewModifier {
    @GestureState private var pressed = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(pressed && !A11y.reduceMotion ? 0.985 : 1)
            .opacity(pressed ? 0.9 : 1)
            .animation(A11y.reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.8), value: pressed)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .updating($pressed) { value, state, _ in
                        state = abs(value.translation.width) < 10 && abs(value.translation.height) < 10
                    }
            )
    }
}

extension View {
    /// Se hunde al tocar, como una celda de iOS (para filas que ya tienen su propio gesto).
    func pressFeedback() -> some View { modifier(PressFeedback()) }
}

/// Campo en píldora con etiqueta accesible. Con `icon` lleva un SF Symbol gris a la izquierda y, si es `secure`, un ojo para mostrar la contraseña: igual que `AuthFieldRow` en la web.
struct PillField: View {
    let label: String
    @Binding var text: String
    var secure = false
    var contentType: TextContentTypeCompat = .none
    var icon: String? = nil
    @State private var reveal = false

    var body: some View {
        HStack(spacing: 12) {
            // Rediseño 12-2026: sin iconos del sistema dentro del campo; el texto basta.
            if let icon, false {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .regular))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 22)
                    .accessibilityHidden(true)
            }
            Group {
                if secure && !reveal {
                    SecureField(label, text: $text)
                } else {
                    TextField(label, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.apBody)
            .textContentTypeCompat(contentType)
            .accessibilityLabel(label)
            if secure {
                Button { Haptics.selection(); reveal.toggle() } label: {
                    Image(systemName: reveal ? "eye.slash" : "eye")
                        .font(.system(size: 17))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(reveal ? "Ocultar contraseña" : "Mostrar contraseña")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, secure ? 4 : 16)
        .frame(minHeight: 52)
        .background(Palette.fieldSurface, in: RoundedRectangle(cornerRadius: Radius.media, style: .continuous))
    }
}

enum TextContentTypeCompat { case none, username, password, email }

extension View {
    @ViewBuilder func textContentTypeCompat(_ type: TextContentTypeCompat) -> some View {
        #if os(iOS)
        switch type {
        case .username: self.textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
        case .password: self.textContentType(.password)
        case .email: self.textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        case .none: self
        }
        #else
        switch type {
        case .username: self.textContentType(.username).autocorrectionDisabled()
        case .password: self.textContentType(.password)
        case .email: self.textContentType(.username).autocorrectionDisabled()
        case .none: self
        }
        #endif
    }

    /// Fondo negro de pantalla completa.
    func screenBackground() -> some View {
        background(Palette.background.ignoresSafeArea())
    }
}

/// Título de sección único (como `SectionHeader` en la web).
struct SectionTitle: View {
    let title: String
    var hint: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.apTitle3).accessibilityAddTraits(.isHeader)
            if let hint { Text(hint).font(.apFootnote).foregroundStyle(Palette.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Cifra con etiqueta y contexto (KPI).
struct FigureTile: View {
    let label: String
    let value: String
    var hint: String?
    var accent = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.apFootnote).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.75)
                // Cifra en Big Shoulders 800 con dígitos tabulares, como `.type-figure` en la web.
                Text(value).font(.figure(size: 28, relativeTo: .title)).foregroundStyle(accent ? Palette.gold : Palette.foreground)
                    // Los dígitos ruedan al cambiar la cifra (sin animación con Reducir movimiento).
                    .contentTransition(.numericText())
                    .lineLimit(1).minimumScaleFactor(0.6)
                if let hint {
                    Text(hint).font(.apFootnote).foregroundStyle(Palette.muted)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .apAnimation(.snappy(duration: 0.25), value: value, reduceMotion: reduceMotion)
    }
}

/// Estado vacío común, igual que `EmptyState` en la web: icono gris y fino (el dorado queda para la
/// acción), título en Title 2 y una línea en gris de lectura cómoda.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    var message: String?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.system(size: 28, weight: .light)).foregroundStyle(Palette.muted)
                .padding(.bottom, 14)
                .accessibilityHidden(true)
            Text(title).font(.apTitle2).multilineTextAlignment(.center).accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
            if let message {
                Text(message).font(.apSubhead).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                    .frame(maxWidth: 320).fixedSize(horizontal: false, vertical: true)
            }
        }
        // Margen lateral: dentro de una tarjeta el texto no toca los bordes.
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .accessibilityElement(children: .combine)
    }
}

/// Error de red común (`EmptyState` + «Reintentar» en la web): qué ha pasado, qué hacer y un único botón.
/// Lo usan todas las pantallas que cargan datos, para que el error se vea y se lea igual en toda la app.
struct RetryStateView: View {
    var symbol = "wifi.exclamationmark"
    let title: String
    var message = "Revisa tu conexión y vuelve a intentarlo."
    var hint: String? = nil
    /// El texto del botón (siempre «Reintentar», como en la web).
    var button = "Reintentar"
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            EmptyStateView(symbol: symbol, title: title, message: message)
            Button(button) { Haptics.tap(); retry() }
                .buttonStyle(.pillSecondary).fixedSize()
                .accessibilityHint(hint ?? "Vuelve a cargar")
        }
        .frame(maxWidth: .infinity)
    }
}

/// Números en español: 49,6 · 2.366
enum NumberText {
    static func decimal(_ value: Double, digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(Locale(identifier: "es_ES")))
    }
    static func integer(_ value: Int) -> String {
        value.formatted(.number.locale(Locale(identifier: "es_ES")))
    }
    /// Entero con punto de miles siempre («2.366»; el formato de es_ES no agrupa cuatro cifras).
    /// Igual que `groupedInt` en la web (`workoutSummaryFormat.ts`).
    static func grouped(_ value: Double) -> String {
        let n = Int(abs(value).rounded())
        var digits = Array(String(n))
        var i = digits.count - 3
        while i > 0 { digits.insert(".", at: i); i -= 3 }
        return (value < 0 && n != 0 ? "−" : "") + String(digits)
    }
}

/// Interruptor a la derecha de su texto, como las filas de la web (en Mac el `.switch` se pega al texto).
struct TrailingSwitchStyle: ToggleStyle {
    /// Rediseño 12-2026: el check cuadrado de las series y las comidas en lugar del interruptor de iOS; una
    /// sola forma de activar algo en toda la app. Toda la fila es el botón (44 pt o más).
    func makeBody(configuration: Configuration) -> some View {
        Button {
            Haptics.selection()
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    if configuration.isOn {
                        Circle().fill(Palette.gold)
                        Image(systemName: "checkmark").resizable().scaledToFit().frame(width: 13, height: 13)
                            .foregroundStyle(Palette.onGold)
                    } else {
                        Circle().strokeBorder(Palette.muted.opacity(0.5), lineWidth: 1.5)
                    }
                }
                .frame(width: 24, height: 24)
                .animation(A11y.reduceMotion ? nil : .snappy(duration: 0.18), value: configuration.isOn)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "Activado" : "Desactivado")
        .accessibilityAddTraits(.isToggle)
    }
}
