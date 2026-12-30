import SwiftUI
#if os(iOS)
import UIKit
#endif
import Supabase

/// «Editar sesión» desde Inicio: el nombre, el día y los ejercicios, con la misma tabla de series que
/// «Editar mi rutina» (`PlanExerciseRow`). Guardar, arriba.
struct RoutineDetailSheet: View {
    @EnvironmentObject private var session: SessionModel
    @Environment(\.dismiss) private var dismiss

    let day: DayPlan
    let plans: [DayPlan]
    var onSave: ([DayPlan]) -> Void

    @State private var name: String
    @State private var selectedDay: String
    @State private var exercises: [GymExercise]
    @State private var addingExercise = false
    @State private var saving = false
    @State private var error: String?

    init(day: DayPlan, plans: [DayPlan], onSave: @escaping ([DayPlan]) -> Void) {
        self.day = day
        self.plans = plans
        self.onSave = onSave
        _name = State(initialValue: day.routine_name ?? day.title)
        _selectedDay = State(initialValue: day.day)
        _exercises = State(initialValue: day.exercises ?? [])
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TextField("", text: $name, prompt: Text("Nombre de la sesión").foregroundStyle(Palette.muted.opacity(0.7)))
                        .font(.apTitle1).textFieldStyle(.plain).submitLabel(.done).frame(minHeight: 44)
                        .accessibilityLabel("Nombre de la sesión")
                    HStack(spacing: 4) {
                        ForEach(DayNames.all, id: \.self) { d in
                            let on = selectedDay == d
                            let taken = !on && d != day.day && plans.contains { $0.day == d }
                            Button { Haptics.selection(); selectedDay = d } label: {
                                Text(d.hasPrefix("Mi") ? "X" : String(d.prefix(1))).font(.apSubhead.weight(.semibold))
                                    .foregroundStyle(on ? Palette.foreground : Palette.muted.opacity(taken ? 0.35 : 1))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background { if on { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.accent) } }
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).disabled(taken)
                            .accessibilityLabel(d).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    if !exercises.isEmpty {
                        VStack(spacing: 0) {
                            ForEach(PlanEditorValues.keyed(exercises)) { row in
                                let index = row.index, ex = row.exercise
                                PlanExerciseRow(exercise: ex, index: index, total: exercises.count,
                                    onChange: { updated in exercises[index] = updated },
                                    onMove: { dir in
                                        let target = index + dir
                                        guard exercises.indices.contains(target) else { return }
                                        exercises.swapAt(index, target)
                                    },
                                    onRemove: { exercises.remove(at: index) })
                                if index < exercises.count - 1 { Divider().overlay(Palette.border.opacity(0.5)) }
                            }
                        }
                        .padding(.horizontal, 16).surface(Radius.card)
                    }
                    Button { Haptics.tap(); addingExercise = true } label: { Label("Añadir ejercicios", systemImage: "plus") }
                        .buttonStyle(.pillSecondary)
                    if let error { Text(error).font(.apFootnote).foregroundStyle(Palette.destructive) }
                }
                .padding(16)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .navigationTitle("Editar sesión")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() }.tint(Palette.foreground) }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "Guardando…" : "Guardar") { Task { await save() } }
                        .disabled(saving || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .sheet(isPresented: $addingExercise) {
                ExercisePickerView(existing: Set(exercises.map(\.name))) { picked in
                    exercises.append(contentsOf: picked)
                }
            }
        }
        // Alerta del sistema para quitar ejercicios.
        .irreversiblePopup()
        .presentationDetents([.large])
        .presentationBackground(Palette.background)
    }

    private func save() async {
        guard let userId = session.userId else { return }
        saving = true; defer { saving = false }
        var updated = plans
        if let idx = updated.firstIndex(where: { $0.day == day.day }) {
            updated[idx].day = self.selectedDay
            updated[idx].routine_name = name.trimmingCharacters(in: .whitespaces)
            updated[idx].exercises = exercises.isEmpty ? nil : exercises
            // Editada a mano: solo esta sesión pasa a ser tuya (el piloto automático no la sustituye).
            // El icono y la portada no cuentan: como «Personalizar» en la web, no cambian el modo del plan.
            var before = day; before.custom = nil; before.session_icon = nil; before.cover_url = nil
            var after = updated[idx]; after.custom = nil; after.session_icon = nil; after.cover_url = nil
            if before != after { updated[idx].custom = true }
        }
        let clean = updated.filter { $0.type == "actividad" || !($0.exercises ?? []).isEmpty }
            .sorted { (DayNames.all.firstIndex(of: $0.day) ?? 0) < (DayNames.all.firstIndex(of: $1.day) ?? 0) }
        struct Row: Encodable { let user_id: UUID; let workouts_json: [DayPlan]; let updated_at: String }
        do {
            try await Backend.client.from("training_plan")
                .upsert(Row(user_id: userId, workouts_json: clean, updated_at: ISO8601DateFormatter().string(from: Date())), onConflict: "user_id")
                .execute()
            TrainingRepo.storePlanLocally(userId: userId, clean)
            Haptics.success()
            onSave(clean)
            dismiss()
        } catch {
            Haptics.error()
            self.error = "No se pudo guardar. Inténtalo de nuevo."
        }
    }
}
