import SwiftUI
#if os(iOS)
import UIKit
#endif

/// Miniatura y animación de cada ejercicio POR APARIENCIA (12-2026), como
/// `src/shared/lib/exerciseLightMedia.ts`. Viven en `exercise_media`: `source` = 'modo-claro' o
/// 'modo-oscuro'; `kind = 'image'` es la miniatura fija (listas) y `kind = 'loop'` la animación
/// GIF/APNG (ficha y entreno). Sin versión para el modo actual manda la única ('transparente') y,
/// sin ningún medio, `exercises.image_url`.
@MainActor
final class LightMedia: ObservableObject {
    static let shared = LightMedia()
    static let lightSource = "modo-claro"
    static let darkSource = "modo-oscuro"
    /// Versión única (imagen transparente + GIF) para las dos apariencias, como `PLAIN_MEDIA_SOURCE` en la web.
    static let plainSource = "transparente"

    struct Entry: Equatable { var image: String?; var loop: String?; var fresh = false }
    /// Las figuras de la app sustituyen a lo que había en Admin; lo que se suba desde esta fecha manda sobre ellas
    /// (`REPLACES_FIGURES_SINCE` en la web).
    static let replacesFigures = "2026-12-29T20:00:00"
    @Published private(set) var light: [String: Entry] = [:]
    @Published private(set) var dark: [String: Entry] = [:]
    @Published private(set) var plain: [String: Entry] = [:]
    private var syncedAt: Date?
    /// Un minuto: alternar entre pantallas no repite la consulta; volver a la app sí la relee.
    static let staleAfter: TimeInterval = 60

    /// Una sola consulta por visita; sin red se reintenta en la siguiente llamada.
    func load() async {
        guard syncedAt == nil else { return }
        await refresh(force: true)
    }

    /// Relee `exercise_media` (Admin → Ejercicios) sin reinstalar la app: lo cambiado o quitado se
    /// aplica al volver a la app, y mientras llega se sigue viendo lo anterior.
    func refresh(force: Bool = false) async {
        if !force, let syncedAt, Date().timeIntervalSince(syncedAt) < Self.staleAfter { return }
        syncedAt = Date()
        struct Ex: Decodable { let name: String }
        struct Row: Decodable { let created_at: String?; let kind: String; let url: String; let source: String; let exercises: Ex? }
        do {
            let rows: [Row] = try await Backend.client.from("exercise_media")
                .select("kind, url, source, created_at, exercises(name)")
                .in("source", values: [Self.lightSource, Self.darkSource, Self.plainSource])
                .eq("status", value: "approved")
                .execute().value
            var nextLight: [String: Entry] = [:], nextDark: [String: Entry] = [:], nextPlain: [String: Entry] = [:]
            for row in rows {
                guard let name = row.exercises?.name, !row.url.isEmpty else { continue }
                if row.source == Self.plainSource {
                    var entry = nextPlain[name] ?? Entry()
                    if row.kind == "loop" { entry.loop = row.url } else if row.kind == "image" { entry.image = row.url } else { continue }
                    if (row.created_at ?? "") >= Self.replacesFigures { entry.fresh = true }
                    nextPlain[name] = entry
                    continue
                }
                var entry = (row.source == Self.lightSource ? nextLight[name] : nextDark[name]) ?? Entry()
                if row.kind == "loop" { entry.loop = row.url } else if row.kind == "image" { entry.image = row.url } else { continue }
                if (row.created_at ?? "") >= Self.replacesFigures { entry.fresh = true }
                if row.source == Self.lightSource { nextLight[name] = entry } else { nextDark[name] = entry }
            }
            if nextLight != light { light = nextLight }
            if nextDark != dark { dark = nextDark }
            if nextPlain != plain { plain = nextPlain }
            // Vacío = la sesión aún no estaba lista (RLS): se reintenta en la próxima pantalla.
            if rows.isEmpty { syncedAt = nil }
        } catch {
            syncedAt = nil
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

    /// La imagen de `name` para esta apariencia: la animación en la ficha y la miniatura en listas
    /// (si no hay miniatura, la animación). Manda la versión de la apariencia actual y, si no hay,
    /// la única; sin ningún medio, `fallback`.
    /// La figura propia incluida en la app va siempre por delante; `bundled: false` la salta (la Live
    /// Activity necesita una imagen descargable).
    func pick(_ name: String, fallback: String?, scheme: ColorScheme, hero: Bool, bundled: Bool = true) -> String? {
        let entry = (Self.resolved(scheme) == .light ? light : dark)[name] ?? plain[name]
        if bundled, entry?.fresh != true, let own = BundledFigure.url(name) { return own }
        if let entry {
            return (hero ? entry.loop ?? entry.image : entry.image ?? entry.loop) ?? fallback
        }
        return fallback
    }

    /// Lo que se ha subido en Admin para sustituir a la figura de un ejercicio (`replacementFigure` en la web).
    func replacement(_ name: String) -> String? {
        guard let entry = [plain[name], dark[name], light[name]].compactMap({ $0 }).first(where: \.fresh) else { return nil }
        return entry.loop ?? entry.image
    }

    /// Miniatura a color, la misma en las dos apariencias: la versión de modo claro (o la única) si la
    /// hay; si no, `fallback`.
    func colorThumb(_ name: String, fallback: String?) -> String? {
        if replacement(name) == nil, let own = BundledFigure.url(name) { return own }
        guard let entry = light[name] ?? plain[name] else { return fallback }
        return entry.image ?? entry.loop ?? fallback
    }

    /// Animación a color para el visor: la única (transparente) en las dos apariencias y, en claro, la de
    /// modo claro si la hay. `whiteBackground` indica que es la de fondo blanco (va en su tarjeta blanca).
    func colorHero(_ name: String, lightMode: Bool) -> (url: String, whiteBackground: Bool)? {
        if replacement(name) == nil, let own = BundledFigure.url(name) { return (own, false) }
        if lightMode, let e = light[name], let u = e.loop ?? e.image { return (u, true) }
        if let e = plain[name], let u = e.loop ?? e.image { return (u, false) }
        return nil
    }

    /// ¿Hay versión propia de esta apariencia? (su fondo es negro o blanco: el hueco se pinta igual).
    func hasThemed(_ name: String, scheme: ColorScheme) -> Bool {
        (Self.resolved(scheme) == .light ? light : dark)[name] != nil
    }

    /// ¿Tiene versión única (transparente)? En ese caso manda su GIF en la ficha y no la figura 3D.
    func hasPlain(_ name: String) -> Bool { plain[name] != nil || BundledFigure.slug(name) != nil }
}
