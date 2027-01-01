import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers
import Supabase
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Resultado, calcado en la web por `ScanResultView.tsx` y en el mismo orden: tu foto con la nota
/// de físico, Atractivo · Potencial · Estilo, el objetivo (si lo hay), el resumen, «Qué mejorar»,
/// la lectura estimada por IA (Plus), lo que desbloquea Plus, «Compartir resumen» y «Repetir el escáner».
struct ScanResultView: View {
    let result: ScanResult
    /// La foto del propio scan (delante o, si no hay, espalda).
    var photo: PlatformImage? = nil
    var objectiveImage: PlatformImage? = nil
    var objectiveURL: URL? = nil
    /// «David Laid» o «Tu objetivo»: el físico con el que te comparas.
    var objectiveName: String? = nil
    var onAgain: () -> Void
    @ObservedObject private var nutritionAccess = NutritionAccess.shared
    @State private var plusOpen = false
    @State private var shareImage: Image?
    @State private var shareOptions: [ShareOption] = []
    @State private var sharePack: SharePack?
    @State private var shareCardFailed = false
    @State private var sharedObjective: PlatformImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Resultados del escaneo").font(.heading(30, relativeTo: .title)).accessibilityAddTraits(.isHeader)
            // Con objetivo, el resultado empieza en la comparativa: sin la portada ni las tres notas.
            if hasObjective {
                versus
            } else {
                hero
                HStack(spacing: 12) {
                    ScoreTile(label: "Atractivo", value: result.attractiveness)
                    ScoreTile(label: "Potencial", value: result.potential, accent: true)
                    ScoreTile(label: "Estilo", value: result.style)
                }
            }
            if let months = ScanFormat.objectiveMonths(result) { objectiveCard(months) }
            if let s = result.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                Text(s).font(.apBody).foregroundStyle(Palette.foreground.opacity(0.85))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading).overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
            }
            if result.estimated == true, let why = result.fallback_reason, !why.isEmpty {
                Text("Motivo: \(why)").font(.apFootnote).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
            improvementsSection
            // La recomendación, antes de la lectura detallada (que es larga). Solo con Plus: sin él, ni se menciona.
            if result.basic != true, nutritionAccess.isOn { ScanApplyCard(result: result, objectiveName: hasObjective ? (objectiveName ?? "Tu objetivo") : nil) }
            if hasDetail { detail }
            if result.basic == true { plusCard }
            shareButton
            Button("Repetir el escáner") { Haptics.tap(); onAgain() }.buttonStyle(.pillSecondary)
        }
        .task { await prepareShareCard() }
        .sheet(item: $sharePack) { pack in
            WorkoutShareSheet(options: pack.options, title: "Comparte tu escáner")
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - Compartir

    @ViewBuilder private var shareButton: some View {
        if let shareImage {
            if shareOptions.isEmpty {
                ShareLink(item: shareImage, preview: SharePreview(ScanFormat.shareTitle, image: shareImage)) {
                    Label("Compartir resumen", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.pill)
            } else {
                Button { Haptics.tap(); sharePack = SharePack(options: shareOptions) } label: {
                    Label("Compartir resumen", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.pill)
            }
        } else if shareCardFailed {
            VStack(alignment: .leading, spacing: 8) {
                Text("No se pudo crear la imagen. Inténtalo de nuevo.")
                    .font(.apFootnote).foregroundStyle(Palette.muted)
                Button("Reintentar") { Task { await prepareShareCard() } }.buttonStyle(.pillSecondary)
            }
        } else {
            Button {} label: { Label("Compartir resumen", systemImage: "square.and.arrow.up") }
                .buttonStyle(.pill).disabled(true)
        }
    }

    @MainActor
    private func prepareShareCard() async {
        // La foto del objetivo elegido de la lista llega por URL: se descarga antes de dibujar.
        if objectiveImage == nil, let objectiveURL, sharedObjective == nil,
           let (data, _) = try? await URLSession.shared.data(from: objectiveURL) {
            sharedObjective = PlatformImage(data: data)
        }
        guard let image = renderShareImage() else {
            shareCardFailed = true
            return
        }
        shareCardFailed = false
        shareImage = image
        // La hoja de compartir: la historia y el sticker transparente, ya dibujados.
        let name = hasObjective ? (objectiveName ?? "Mi objetivo") : nil
        var options: [ShareOption] = []
        if let url = ShareRender.png(ScanShareCardView(result: result, photo: photo, objectivePhoto: objectiveImage ?? sharedObjective,
                                                       objectiveName: name), name: "autopilot-escaner") {
            options.append(.init(id: "story", label: "Historia", url: url, sticker: false))
        }
        if let url = ShareRender.png(scanSticker(name), name: "autopilot-escaner-sticker", transparent: true) {
            options.append(.init(id: "sticker", label: "Sticker", url: url, sticker: true))
        }
        shareOptions = options
    }

    private func scanSticker(_ name: String?) -> ShareSticker {
        let similarity = name == nil ? nil : result.similarity.flatMap { $0 > 0 ? Int($0.rounded()) : nil }
        return ShareSticker(title: name.map { "Yo vs \($0)" } ?? ScanFormat.shareTitle, date: ScanFormat.shareDate(),
                            value: similarity.map(String.init) ?? ScanFormat.score(result.physique),
                            unit: similarity != nil ? "%" : result.physique != nil ? "/10" : "",
                            stats: ScanFormat.shareStats(result).map { (value: $0.1, label: $0.0) })
    }

    /// Historia de 1080 × 1920 con la misma composición que `renderScanStory` en la web.
    @MainActor
    private func renderShareImage() -> Image? {
        let card = ScanShareCardView(result: result, photo: photo, objectivePhoto: objectiveImage ?? sharedObjective,
                                     objectiveName: hasObjective ? (objectiveName ?? "Mi objetivo") : nil)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        #if os(iOS)
        guard let image = renderer.uiImage else { return nil }
        return Image(uiImage: image)
        #else
        guard let image = renderer.nsImage else { return nil }
        return Image(nsImage: image)
        #endif
    }

    // MARK: - Tu físico

    private var hero: some View {
        let has = result.physique != nil
        let headline = result.headline_diagnosis?.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                if let photo {
                    Color.clear.frame(width: 99, height: 132)
                        .overlay { Image(platformImage: photo).resizable().scaledToFill() }
                        .clipShape(RoundedRectangle(cornerRadius: Radius.media, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 0) {
                    Text("Tu físico").eyebrow()
                    // La cifra en Big Shoulders y su «/10» siempre en la misma línea.
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(ScanFormat.score(result.physique))
                            .font(.figure(size: 64))
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .contentTransition(.numericText())
                        if has { Text("/10").font(.apTitle3).foregroundStyle(Palette.muted).fixedSize() }
                    }
                    .padding(.top, 8)
                    Text(has ? "Puntuación global de tu físico" : "Sin puntuación global")
                        .font(.apFootnote).foregroundStyle(Palette.muted)
                        .padding(.top, 6)
                }
                Spacer(minLength: 0)
            }
            if let headline, !headline.isEmpty {
                Text(headline).font(.apHeadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.hero)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tu físico: \(has ? ScanFormat.score(result.physique) + " sobre 10" : "sin puntuación global"). \(headline ?? "")")
    }

    // MARK: - Objetivo

    private var hasObjective: Bool { objectiveImage != nil || objectiveURL != nil }

    /// Tú frente a tu objetivo, como «Comparar modelos» de Apple: las dos fotos arriba y, debajo,
    /// cada medida en dos columnas (la tuya y la suya), separadas por filetes.
    private var versus: some View {
        let name = (objectiveName ?? "Tu objetivo")
        let similarity = result.similarity.flatMap { $0 > 0 ? Int($0.rounded()) : nil }
        let rows = compareRows
        return VStack(alignment: .leading, spacing: 14) {
            Text("Comparativa").sectionKicker()
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                    versusTile(label: "Tú", caption: "Ahora") {
                        if let photo { Image(platformImage: photo).resizable().scaledToFill() } else { Palette.secondary }
                    }
                    Text(myRead).font(.apFootnote).foregroundStyle(Palette.foreground.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 8) {
                    versusTile(label: name, caption: similarity.map { "\($0) % de similitud" } ?? "Objetivo", gold: true) {
                        if let objectiveImage { Image(platformImage: objectiveImage).resizable().scaledToFill() }
                        else if let objectiveURL { CachedAsyncImage(url: objectiveURL, maxSide: 600) { $0.resizable().scaledToFill() } placeholder: { Palette.secondary } }
                        else { Palette.secondary }
                    }
                    Text(theirRead).font(.apFootnote).foregroundStyle(Palette.foreground.opacity(0.85))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            VStack(spacing: 0) {
                ForEach(rows, id: \.label) { row in
                    VStack(spacing: 6) {
                        Text(row.label).font(.apFootnote).foregroundStyle(Palette.muted)
                        HStack(spacing: 10) {
                            Text(row.mine).font(.figure(size: 30)).frame(maxWidth: .infinity)
                            Text(row.theirs).font(.figure(size: 30)).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
                        }
                        .monospacedDigit()
                    }
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .bottom) { if row.label != rows.last?.label { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(row.label): tú \(row.mine), \(name) \(row.theirs)")
                }
            }
            .padding(.horizontal, rows.isEmpty ? 0 : 16)
            .background { if !rows.isEmpty { SurfaceBackground(shape: RoundedRectangle(cornerRadius: Radius.card, style: .continuous)) } }
            if rows.isEmpty {
                Text(result.basic == true ? "La comparativa medida a medida es de Plus."
                     : "La comparativa medida a medida sale con el análisis por foto.")
                    .font(.apFootnote).foregroundStyle(Palette.muted)
            }
            if let b = result.bottleneck?.trimmingCharacters(in: .whitespacesAndNewlines), !b.isEmpty {
                Text("Lo que más te separa de \(name): \(b.prefix(1).lowercased() + b.dropFirst())")
                    .font(.apSubhead).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 18)
    }

    /// Lo que se lee de ti y de tu objetivo, bajo cada foto.
    private var myRead: String {
        [result.user_read, result.headline_diagnosis, result.summary]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? ""
    }
    private var theirRead: String {
        if let s = result.objective_metrics?.summary?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { return s }
        return result.basic == true ? "Su lectura completa es de Plus." : "Su lectura sale con el análisis por foto."
    }

    private struct CompareRow { let label: String; let mine: String; let theirs: String }

    /// Las filas con dato en los dos lados: físico, % graso, proporciones y cada grupo muscular.
    private var compareRows: [CompareRow] {
        let o = result.objective_metrics
        func dec(_ v: Double?, _ digits: Int = 1) -> String? {
            v.map { String(format: "%.\(digits)f", $0).replacingOccurrences(of: ".", with: ",") }
        }
        var rows: [CompareRow] = []
        // Solo filas con las dos cifras: una columna vacía frente a la otra no compara nada.
        func add(_ label: String, _ a: String?, _ b: String?) {
            if let a, let b { rows.append(CompareRow(label: label, mine: a, theirs: b)) }
        }
        add("Físico", dec(result.physique), dec(o?.physique))
        add("Grasa corporal", result.body_composition?.body_fat_pct.map { "\(Int($0.rounded())) %" }, o?.body_fat_pct.map { "\(Int($0.rounded())) %" })
        add("Hombros / cintura", dec(result.proportions?.shoulder_to_waist_ratio, 2), dec(o?.shoulder_to_waist_ratio, 2))
        add("Forma en V", dec(result.proportions?.v_taper_score), dec(o?.v_taper_score))
        add("Simetría", dec(result.proportions?.symmetry_score), dec(o?.symmetry_score))
        for m in result.muscle_breakdown ?? [] {
            let theirs = o?.muscle_breakdown?.first { $0.group.lowercased() == m.group.lowercased() }?.score
            add(m.group, dec(m.score), dec(theirs))
        }
        return rows
    }

    private func versusTile<Media: View>(label: String, caption: String, gold: Bool = false, @ViewBuilder media: () -> Media) -> some View {
        Color.clear.aspectRatio(3 / 4, contentMode: .fit)
            .overlay { media() }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).font(.heading(22)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Text(caption).font(.apFootnote.weight(.semibold).monospacedDigit()).foregroundStyle(gold ? Palette.gold : .white.opacity(0.8))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label), \(caption)")
    }

    private func objectiveCard(_ months: (withPlan: Int, withoutPlan: Int?)) -> some View {
        let similarity = result.similarity.flatMap { $0 > 0 ? Int($0.rounded()) : nil }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 16) {
                objectiveThumb
                VStack(alignment: .leading, spacing: 0) {
                    Text("Hasta tu físico objetivo").font(.apFootnote).foregroundStyle(Palette.muted)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(NumberText.grouped(Double(months.withPlan))).font(.figure(size: 40))
                        Text(months.withPlan == 1 ? "mes" : "meses").font(.apSubhead).foregroundStyle(Palette.muted)
                    }
                    .lineLimit(1)
                    .padding(.top, 4)
                    if let without = months.withoutPlan {
                        Text("Con plan, frente a unos \(ScanFormat.months(without)) sin plan.")
                            .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 6)
                    }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            if let similarity {
                meterRow("Similitud con tu objetivo", "\(similarity) %", Double(similarity) / 100, strong: similarity >= 70, note: nil)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    @ViewBuilder private var objectiveThumb: some View {
        if let objectiveImage {
            Color.clear.frame(width: 66, height: 88)
                .overlay { Image(platformImage: objectiveImage).resizable().scaledToFill() }
                .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                .accessibilityHidden(true)
        } else if let objectiveURL {
            Color.clear.frame(width: 66, height: 88)
                .overlay {
                    CachedAsyncImage(url: objectiveURL, maxSide: 112) { $0.resizable().scaledToFill() } placeholder: { Palette.secondary }
                }
                .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    // MARK: - Plus

    /// Scan básico: lo que se desbloquea con Plus (como `ScanPlusCard` de la web), en un grupo sin
    /// borde con la insignia Plus, y el botón que abre la oferta (la compra es con Apple).
    private var plusCard: some View {
        let items = (result.locked_sections ?? []).isEmpty
            ? ["Composición corporal", "Puntuación por músculo", "Postura y proporciones", "Protocolo personalizado"]
            : (result.locked_sections ?? []).filter { !$0.contains("yo futuro") && !$0.contains("antes y después") }
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ya tienes tu nota. Falta cómo subirla").font(.apTitle3).accessibilityAddTraits(.isHeader)
                Text("Con Plus, el escáner te da además:")
                    .font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 12) {
                        Image(systemName: "lock.fill").resizable().scaledToFit().frame(width: 18, height: 18)
                            .foregroundStyle(Palette.muted).accessibilityHidden(true)
                        Text(item).font(.apSubhead.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(minHeight: 50)
                    .overlay(alignment: .top) {
                        if index > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 46) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .surface(Radius.card)
            Button("Ver Autopilot Plus") { Haptics.tap(); plusOpen = true }.buttonStyle(.pill).padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $plusOpen) { PlusView() }
    }

    // MARK: - En detalle (Plus)

    private var hasDetail: Bool {
        result.body_composition != nil || !(result.muscle_breakdown ?? []).isEmpty || result.proportions != nil
            || !(result.posture?.issues ?? []).isEmpty || result.posture?.note != nil
            || !(result.genetic_markers ?? []).isEmpty || result.protocol != nil
    }

    /// Fila de un panel (`Panel` en la web): barra con nota, dato o texto, con separador fino entre filas.
    private enum PanelRow {
        case meter(String, String, Double, Bool, String?)
        case info(String, String)
        case text(String, muted: Bool)
    }

    private var detail: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                Text("En detalle").sectionKicker().accessibilityAddTraits(.isHeader)
                Text("Estimación visual hecha con IA. No es un diagnóstico médico.").font(.apFootnote).foregroundStyle(Palette.muted)
            }
            if let bc = result.body_composition {
                block("Composición") {
                    let candidates: [(String, Double, String, Bool)?] = [
                        bc.body_fat_pct.map { ("Grasa", $0, "%", true) },
                        bc.lean_mass_kg.map { ("Masa magra", $0, "kg", false) },
                        bc.weight_kg.map { ("Peso est.", $0, "kg", false) },
                    ]
                    let tiles = candidates.compactMap { $0 }
                    if !tiles.isEmpty {
                        HStack(spacing: 12) {
                            ForEach(Array(tiles.enumerated()), id: \.offset) { _, t in
                                UnitTile(label: t.0, value: t.1, unit: t.2)
                            }
                        }
                        .padding(.horizontal, 16).surface(Radius.card)
                    }
                    let infos: [PanelRow?] = [
                        bc.somatotype.map { PanelRow.info("Tipo de cuerpo", ScanFormat.sentence($0)) },
                        bc.frame_size.map { PanelRow.info("Estructura", ScanFormat.sentence($0)) },
                        bc.fat_distribution.map { PanelRow.info("Distribución de grasa", ScanFormat.sentence($0)) },
                    ]
                    let rows = infos.compactMap { $0 }
                    if !rows.isEmpty { panel(rows) }
                }
            }
            if let groups = result.muscle_breakdown, !groups.isEmpty {
                block("Músculo a músculo") {
                    let rows: [PanelRow] = groups.map { m in
                        PanelRow.meter(ScanFormat.sentence(m.group), "\(NumberText.decimal(m.score))/10", ScanFormat.fraction(m.score), m.score >= 7,
                                       (m.verdict?.isEmpty == false) ? m.verdict : nil)
                    }
                    panel(rows)
                }
            }
            if let pr = result.proportions {
                block("Proporciones y simetría") {
                    let candidates: [PanelRow?] = [
                        pr.shoulder_to_waist_ratio.map { PanelRow.meter("Hombros frente a cintura", NumberText.decimal($0, digits: 2), ScanFormat.fraction($0, max: 1.8), $0 >= 1.5, "Ideal ~1,60") },
                        pr.v_taper_score.map { PanelRow.meter("Forma en V", "\(NumberText.decimal($0))/10", ScanFormat.fraction($0), $0 >= 7, nil) },
                        pr.symmetry_score.map { PanelRow.meter("Simetría", "\(NumberText.decimal($0))/10", ScanFormat.fraction($0), $0 >= 7, nil) },
                        pr.upper_lower_balance.map { PanelRow.info("Equilibrio", ScanFormat.sentence($0)) },
                        pr.weakest_link.map { PanelRow.info("Punto débil", ScanFormat.sentence($0)) },
                    ]
                    let rows = candidates.compactMap { $0 }
                    if !rows.isEmpty { panel(rows) }
                }
            }
            if let po = result.posture, !(po.issues ?? []).isEmpty || po.note != nil {
                block("Postura", badge: po.severity.map(ScanFormat.sentence)) {
                    let issues: [PanelRow] = (po.issues ?? []).map { PanelRow.text(ScanFormat.sentence($0), muted: false) }
                    let note: [PanelRow] = po.note.map { [PanelRow.text($0, muted: true)] } ?? []
                    panel(issues + note)
                }
            }
            if let markers = result.genetic_markers, !markers.isEmpty {
                block("Rasgos visuales que juegan a tu favor (o en contra)") {
                    let rows: [PanelRow] = markers.map { PanelRow.text(ScanFormat.sentence($0), muted: false) }
                    panel(rows)
                    Text("Señales observadas en tus fotos: no es un estudio genético.")
                        .font(.apFootnote).foregroundStyle(Palette.muted)
                }
            }
            if let pc = result.protocol {
                block("Lo que te recomiendo") {
                    let candidates: [PanelRow?] = [
                        pc.training_days_per_week.map { PanelRow.info("Días de entreno por semana", NumberText.grouped($0)) },
                        pc.weekly_sets_priority.map { PanelRow.info("Series del grupo prioritario", NumberText.grouped($0)) },
                        !nutritionAccess.isOn ? nil : pc.protein_g_per_kg.map { PanelRow.info("Proteína por kg", "\(NumberText.decimal($0)) g") },
                        !nutritionAccess.isOn ? nil : pc.calorie_adjustment_kcal.map { PanelRow.info("Calorías frente a mantenimiento", ScanFormat.signedKcal($0)) },
                        pc.cardio_minutes_per_week.map { PanelRow.info("Cardio por semana", "\(NumberText.grouped($0)) min") },
                    ]
                    let rows = candidates.compactMap { $0 }
                    if !rows.isEmpty { panel(rows) }
                    if let lifts = pc.key_lifts, !lifts.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Ejercicios clave").font(.apSubhead.weight(.semibold))
                            FlowRow(spacing: 8) {
                                ForEach(Array(lifts.enumerated()), id: \.offset) { _, lift in
                                    Text(lift).font(.apSubhead)
                                        .padding(.horizontal, 12).padding(.vertical, 6)
                                        .background(Palette.card, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                                }
                            }
                        }
                    }
                    if let avoid = pc.avoid, !avoid.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Evita").font(.apSubhead.weight(.semibold))
                            ForEach(Array(avoid.enumerated()), id: \.offset) { _, item in
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "minus").font(.inter(size: 13, weight: .bold))
                                        .foregroundStyle(Palette.muted).padding(.top, 3).accessibilityHidden(true)
                                    Text(item).font(.apSubhead).foregroundStyle(Palette.muted)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
        }
    }

    private func block<Content: View>(_ title: String, badge: String? = nil,
                                      @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Text(title).font(.apHeadline).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let badge {
                    // Gravedad de la postura: leve en gris; moderada o severa en dorado (nunca rojo de error).
                    let mild = badge.lowercased().contains("leve")
                    Text(badge).font(.apFootnote.weight(.semibold))
                        .foregroundStyle(mild ? Palette.muted : Palette.gold)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(mild ? Palette.secondary : Palette.goldTint, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                }
            }
            content()
        }
    }

    private func panel(_ rows: [PanelRow]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                Group {
                    switch row {
                    case let .meter(label, value, fraction, strong, note): meterRow(label, value, fraction, strong: strong, note: note)
                    case let .info(label, value): infoRow(label, value)
                    case let .text(text, muted):
                        Text(text).font(muted ? .apFootnote : .apSubhead)
                            .foregroundStyle(muted ? Palette.muted : Palette.foreground)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 14)
                    }
                }
                .overlay(alignment: .top) {
                    if index > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) }
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(.apSubhead)
            Spacer(minLength: 8)
            Text(value).font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted).multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    private func meterRow(_ label: String, _ value: String, _ fraction: Double, strong: Bool, note: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label).font(.apSubhead.weight(.semibold))
                Spacer(minLength: 8)
                Text(value).font(.apSubhead.weight(.semibold).monospacedDigit())
                    .foregroundStyle(strong ? Palette.gold : Palette.foreground)
                    .lineLimit(1).fixedSize()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Palette.secondary)
                    Capsule().fill(strong ? Palette.brandGold : Palette.foreground.opacity(0.4))
                        .frame(width: geo.size.width * ScanFormat.fraction(fraction, max: 1))
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)
            if let note {
                Text(note).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: - Qué mejorar

    @ViewBuilder private var improvementsSection: some View {
        let list = ScanFormat.improvements(result)
        let bottleneck = result.bottleneck?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !list.isEmpty || !bottleneck.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Qué mejorar").sectionKicker().accessibilityAddTraits(.isHeader)
                if !bottleneck.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Lo que más te frena").font(.apSubhead).foregroundStyle(Palette.muted)
                        Text(ScanFormat.sentence(bottleneck)).font(.apTitle3)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .surface(Radius.card)
                    .accessibilityElement(children: .combine)
                }
                if !list.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.offset) { index, item in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.apFootnote.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Palette.foreground)
                                    .frame(width: 28, height: 28).background(Palette.secondary, in: Circle())
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(ScanFormat.sentence(item.label)).font(.apHeadline)
                                        .fixedSize(horizontal: false, vertical: true)
                                    if let priority = item.priority {
                                        let high = ScanFormat.isHighPriority(priority)
                                        Text("Prioridad \(priority.lowercased())").font(.apSubhead)
                                            .foregroundStyle(high ? Palette.foreground : Palette.muted)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 16).padding(.vertical, 14)
                            .overlay(alignment: .top) {
                                if index > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5).padding(.leading, 56) }
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Mejora \(index + 1): \(ScanFormat.sentence(item.label))\(item.priority.map { ". Prioridad \($0.lowercased())" } ?? "")")
                        }
                    }
                    .surface(Radius.card)
                }
            }
        }
    }
}

/// Nota de 0 a 10 con su «/10» en la misma línea (nunca se parte), como `ScoreTile` en la web.
struct ScoreTile: View {
    let label: String
    let value: Double?
    var accent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(ScanFormat.score(value)).font(.figure(size: 34))
                    .foregroundStyle(accent ? Palette.gold : Palette.foreground)
                    .lineLimit(1).minimumScaleFactor(0.6)
                if value != nil { Text("/10").font(.apFootnote).foregroundStyle(Palette.muted).fixedSize() }
            }
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value.map { NumberText.decimal($0) + " sobre 10" } ?? "sin datos")")
    }
}

/// Cifra de composición con su unidad pegada («18,5 %», «62,3 kg»), como `UnitTile` en la web.
struct UnitTile: View {
    let label: String
    let value: Double
    let unit: String
    var accent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.apFootnote).foregroundStyle(Palette.muted).lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(NumberText.decimal(value)).font(.figure(size: 28))
                    .foregroundStyle(accent ? Palette.gold : Palette.foreground)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(unit).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize()
            }
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(NumberText.decimal(value)) \(unit)")
    }
}
