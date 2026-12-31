import SwiftUI
import Supabase

/// Onboarding de comidas de Plus, como `NutritionSetup` de la web. El onboarding general no
/// pregunta por comidas (el plan Gratis no las incluye): se piden aquí, la primera vez que
/// alguien con Plus abre Nutrición. Guarda las mismas columnas que la web. Titular, cuatro
/// bloques en Title 3 (solo la primera en mayúscula), fichas en dorado tenue y una acción dorada.
struct NutritionSetupView: View {
    let userId: UUID
    let onDone: () -> Void

    private static let cooking: [(v: String, l: String, d: String)] = [
        ("quick", "Rápido, sin complicarme", "Recetas de menos de 15 min"),
        ("normal", "Algo de cocina", "Platos sencillos y variados"),
        ("loves", "Me gusta cocinar", "Recetas más elaboradas"),
    ]
    static let title = "Tus comidas, hechas para ti"
    static let detail = "Cuatro preguntas y te preparamos las comidas de cada día, ajustadas a tus macros."

    @Environment(\.dismiss) private var dismiss
    @State private var meals = 3
    @State private var cooking = "normal"
    @State private var likes: [String] = []
    @State private var likesDraft = ""
    /// `nil` hasta leerlas: sin leerlas y sin tocarlas no se escriben, para no borrar las que ya había.
    @State private var allergies: [String]?
    @State private var allergiesDraft = ""
    @State private var saving = false
    @State private var failed = false

    /// En su hoja: las preguntas se desplazan y la acción se queda siempre a mano, abajo.
    var body: some View {
        NavigationStack {
            ScrollView {
                questions
                    .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 24)
                    .frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .safeAreaInset(edge: .bottom) { action }
            .toolbar { ToolbarItem(placement: .cancellationAction) { SheetCloseButton { dismiss() } } }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        }
        .interactiveDismissDisabled(saving)
        .task { await loadStored() }
    }

    private var action: some View {
        VStack(spacing: 8) {
            if failed {
                Text("No se pudo guardar. Revisa tu conexión e inténtalo otra vez.").font(.apFootnote).foregroundStyle(Palette.destructive)
            }
            Button { Task { await save() } } label: {
                HStack(spacing: 8) {
                    if saving { BrandLoader(color: Palette.onPrimary).accessibilityHidden(true) }
                    Text(ready ? "Preparar mis comidas" : FoodPrefs.minimum)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill)
            .disabled(saving || !ready)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: 680).frame(maxWidth: .infinity)
        .background(Palette.background)
    }

    private var questions: some View {
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 6) {
                Text(Self.title).font(.apTitle1)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(Self.detail)
                    .font(.apSubhead).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            group("Comidas al día") {
                HStack(spacing: 8) {
                    ForEach(FoodPrefs.counts, id: \.self) { n in
                        Button { Haptics.selection(); meals = n } label: {
                            Text("\(n)").font(.apHeadline.monospacedDigit()).frame(maxWidth: .infinity, minHeight: 46)
                                .choiceFill(meals == n)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(n) comidas al día")
                        .accessibilityAddTraits(meals == n ? .isSelected : [])
                    }
                }
            }

            group("¿Te gusta cocinar?") {
                VStack(spacing: 0) {
                    ForEach(Array(Self.cooking.enumerated()), id: \.offset) { index, o in
                        if index > 0 { Divider().overlay(Palette.secondary).padding(.leading, 16) }
                        Button { Haptics.selection(); cooking = o.v } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(o.l).font(.apHeadline)
                                    Text(o.d).font(.apSubhead).foregroundStyle(Palette.muted)
                                }
                                Spacer()
                                Image(systemName: "checkmark").font(.apHeadline).foregroundStyle(Palette.gold).opacity(cooking == o.v ? 1 : 0)
                                    .accessibilityHidden(true)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 8).frame(minHeight: 50).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(cooking == o.v ? .isSelected : [])
                    }
                }
                .surface()
            }

            group("¿Qué te gusta comer?") {
                FoodPicker(options: FoodPrefs.likes, placeholder: FoodPrefs.likesPlaceholder, draft: $likesDraft, items: $likes, idle: Palette.card)
                Text(FoodPrefs.likesNote).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            group("¿Tienes alergias?") {
                FoodPicker(options: [], placeholder: FoodPrefs.allergiesPlaceholder, draft: $allergiesDraft,
                           items: Binding(get: { allergies ?? [] }, set: { allergies = $0 }), idle: Palette.card)
            }
        }
    }

    /// Bloque del cuestionario: título en Title 3 y su contenido (como `Group` en la web).
    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.apTitle3).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private var likesNow: [String] { FoodPrefs.add(likes, likesDraft, options: FoodPrefs.likes) }
    private var ready: Bool { likesNow.count >= FoodPrefs.minLikes }

    private func loadStored() async {
        struct Row: Decodable { let nutrition_preferences: String?; let allergies: String? }
        guard let row: Row = try? await Backend.client.from("onboarding").select("nutrition_preferences, allergies")
            .eq("user_id", value: userId).single().execute().value else { return }
        let stored = row.nutrition_preferences ?? ""
        if let n = FoodPrefs.readCount(stored) { meals = n }
        if let known = Self.cooking.first(where: { stored.contains("Cocina: " + $0.l) }) { cooking = known.v }
        if likes.isEmpty { likes = FoodPrefs.readLikes(row.nutrition_preferences ?? "") }
        if allergies == nil { allergies = FoodPrefs.readAllergies(row.allergies ?? "", "Le gusta: ") }
    }

    private func save() async {
        saving = true
        failed = false
        defer { saving = false }
        let cookingLabel = Self.cooking.first { $0.v == cooking }?.l ?? cooking
        likes = likesNow; likesDraft = ""
        let list = allergiesDraft.isEmpty ? allergies : FoodPrefs.add(allergies ?? [], allergiesDraft)
        let preferences = FoodPrefs.writeLikes("\(meals) comidas al día · Cocina: \(cookingLabel)", likes)

        struct Row: Decodable { let availability: [String: AnyJSON]? }
        var availability = ((try? await Backend.client.from("onboarding").select("availability").eq("user_id", value: userId).single().execute().value as Row)?.availability) ?? [:]
        availability["meals_per_day"] = .integer(meals)
        availability["cooking"] = .string(cooking)

        struct Update: Encodable { let nutrition_preferences: String; let allergies: String?; let availability: [String: AnyJSON] }
        do {
            try await Backend.client.from("onboarding")
                .update(Update(nutrition_preferences: preferences,
                               allergies: list?.joined(separator: ", "),
                               availability: availability))
                .eq("user_id", value: userId)
                .execute()
            Haptics.success()
            onDone()
        } catch {
            failed = true
        }
    }
}
