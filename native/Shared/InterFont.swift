import SwiftUI
import CoreText

/// Inter, la misma fuente variable que la web (`@fontsource-variable/inter`), registrada al arrancar.
enum InterFont {
    // PostScript name de InterVariable.ttf (variable font: el nombre base es «Inter»).
    static let name: String = "Inter"

    static func register() {
        guard let url = Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") else {
            print("[fonts] InterVariable.ttf no está en el bundle")
            return
        }
        var error: Unmanaged<CFError>?
        let ok = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        if !ok {
            if let e = error?.takeRetainedValue() { print("[fonts] Inter no se pudo registrar: \(e)") }
            else { print("[fonts] Inter no se pudo registrar (motivo desconocido)") }
        }
    }
}

/// Escala tipográfica (12-2026): la letra del sistema (SF Pro), como las apps de Apple. Se mantiene el nombre
/// `inter` para no tocar cada pantalla; crece con el tamaño de texto (Dynamic Type) igual que antes.
extension Font {
    static func inter(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default, relativeTo style: Font.TextStyle = .body) -> Font {
        #if canImport(UIKit)
        let scaled = UIFontMetrics(forTextStyle: style.uiTextStyle).scaledValue(for: size)
        #else
        let scaled = size
        #endif
        return .system(size: scaled, weight: weight, design: design == .monospaced ? .monospaced : .default)
    }
    static func inter(_ style: Font.TextStyle, design: Font.Design = .default) -> Font {
        if design == .monospaced { return .system(style, design: .monospaced) }
        return .system(style).weight(style == .headline ? .semibold : .regular)
    }
}

#if canImport(UIKit)
import UIKit
extension Font.TextStyle {
    var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}
#endif

/// Firma de marca: cifras protagonistas en Big Shoulders (igual que `.type-figure` en la web).
enum FigureFont {
    // El nombre de familia es «Big Shoulders», pero `Font.custom` necesita el nombre
    // PostScript, que es «BigShoulders-Bold». Por eso antes las cifras salían en Inter.
    static let name: String = "BigShoulders-Bold"

    static func register() {
        guard let url = Bundle.main.url(forResource: "BigShoulders-Bold", withExtension: "ttf") else {
            print("[fonts] BigShoulders-Bold.ttf no está en el bundle")
            return
        }
        var error: Unmanaged<CFError>?
        let ok = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        if !ok {
            if let e = error?.takeRetainedValue() { print("[fonts] BigShoulders no se pudo registrar: \(e)") }
            else { print("[fonts] BigShoulders no se pudo registrar (motivo desconocido)") }
        }
    }
}

extension Font {
    /// Cifras protagonistas (identidad 12-2026): la letra redondeada del sistema, la de Fitness y el reloj,
    /// que acompaña al AP redondeado del icono en vez de competir con él (antes, Big Shoulders estrecha).
    /// Recibe el tamaño que tenía en la estrecha y lo ajusta, porque la redondeada es más ancha.
    /// Crece con el tamaño de texto (Dynamic Type) como el resto, hasta 1,5 veces: más allá, una cifra de
    /// 60 pt ya no cabe en su tarjeta, y a esos tamaños el texto que la acompaña ya la explica.
    static func figure(size: CGFloat, relativeTo style: Font.TextStyle = .largeTitle) -> Font {
        // Las cifras grandes crecen menos: destacan sin comerse la pantalla.
        let base = (size <= 26 ? size * 0.8 : 21 + (size - 26) * 0.6).rounded()
        #if canImport(UIKit)
        let scaled = UIFontMetrics(forTextStyle: style.uiTextStyle).scaledValue(for: base)
        #else
        // En el Mac no hay Dynamic Type: la cifra va a su tamaño base.
        let scaled = base
        #endif
        return .system(size: min(scaled, base * 1.5).rounded(), weight: .bold, design: .rounded).monospacedDigit()
    }
}
