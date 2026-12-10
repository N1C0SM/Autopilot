import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Miniatura y animación de cada ejercicio POR APARIENCIA (12-2026), como
/// `src/shared/lib/exerciseLightMedia.ts`. Viven en `exercise_media`: `source` = 'modo-claro' o
/// 'modo-oscuro'; `kind = 'image'` es la miniatura fija (listas) y `kind = 'loop'` la animación
/// GIF/APNG (ficha y entreno). Sin versión para el modo actual se usa `exercises.image_url`.
@MainActor
final class LightMedia: ObservableObject {
    static let shared = LightMedia()
    static let lightSource = "modo-claro"
    static let darkSource = "modo-oscuro"

    struct Entry: Equatable { var image: String?; var loop: String? }
    @Published private(set) var light: [String: Entry] = [:]
    @Published private(set) var dark: [String: Entry] = [:]
    private var loaded = false

    /// Una sola consulta por sesión; sin red se reintenta en la siguiente llamada.
    func load() async {
        guard !loaded else { return }
        loaded = true
        struct Ex: Decodable { let name: String }
        struct Row: Decodable { let kind: String; let url: String; let source: String; let exercises: Ex? }
        do {
            let rows: [Row] = try await Backend.client.from("exercise_media")
                .select("kind, url, source, exercises(name)")
                .in("source", values: [Self.lightSource, Self.darkSource])
                .eq("status", value: "approved")
                .execute().value
            var nextLight: [String: Entry] = [:], nextDark: [String: Entry] = [:]
            for row in rows {
                guard let name = row.exercises?.name, !row.url.isEmpty else { continue }
                var entry = (row.source == Self.lightSource ? nextLight[name] : nextDark[name]) ?? Entry()
                if row.kind == "loop" { entry.loop = row.url } else if row.kind == "image" { entry.image = row.url } else { continue }
                if row.source == Self.lightSource { nextLight[name] = entry } else { nextDark[name] = entry }
            }
            if nextLight != light { light = nextLight }
            if nextDark != dark { dark = nextDark }
            // Vacío = la sesión aún no estaba lista (RLS): se reintenta en la próxima pantalla.
            if rows.isEmpty { loaded = false }
        } catch {
            loaded = false
        }
    }

    /// La apariencia que manda: la elegida en Ajustes de Autopilot («appearance»); solo con
    /// «Sistema» se sigue al iPhone. El entorno puede traer la del sistema aunque la app fuerce
    /// la oscura (visto en el iPhone 12-2026: fotos de fondo blanco sobre la interfaz negra).
    static func resolved(_ scheme: ColorScheme) -> ColorScheme {
        switch UserDefaults.standard.string(forKey: "appearance") ?? "dark" {
        case "light": return .light
        case "dark": return .dark
        default:
            // «Sistema»: la del iPhone de verdad. El entorno de SwiftUI a veces trae la contraria en
            // listas y tarjetas (visto 12-2026: fotos de fondo blanco con el iPhone en oscuro).
            #if os(iOS)
            let style = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.traitCollection.userInterfaceStyle }.first
            if let style, style != .unspecified { return style == .dark ? .dark : .light }
            #endif
            return scheme
        }
    }

    /// La imagen de `name` para esta apariencia: la animación en la ficha, la miniatura en listas.
    func pick(_ name: String, fallback: String?, scheme: ColorScheme, hero: Bool) -> String? {
        guard let entry = (Self.resolved(scheme) == .light ? light : dark)[name] else { return fallback }
        return (hero ? entry.loop ?? entry.image : entry.image ?? entry.loop) ?? fallback
    }

    /// ¿Hay versión propia de esta apariencia? (su fondo es negro o blanco: el hueco se pinta igual).
    func hasThemed(_ name: String, scheme: ColorScheme) -> Bool {
        (Self.resolved(scheme) == .light ? light : dark)[name] != nil
    }
}
