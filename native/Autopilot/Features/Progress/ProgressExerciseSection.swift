import SwiftUI
import Charts
import Accessibility
import ImageIO
import Supabase

/// La evolución de un ejercicio, dentro de su marca (`MarksList` + `ExerciseProgressChart.tsx` en la web).
struct ExerciseProgressSection: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let name: String
    let image: String?
    /// «80 kg × 5»; sin kilos, sus repeticiones.
    var mark: String?
    let entries: [ExerciseEntry]
    @State private var metric = 0

    private func value(_ e: ExerciseEntry) -> Double? {
        switch weighted ? metric : 2 { case 0: e.best1Rm; case 1: e.loadedSets > 0 ? e.volumeKg.rounded() : nil; default: Double(e.reps) }
    }
    /// Cifras con coma decimal y punto de miles («82,5», «2.366»), como `fmt` en la web.
    private func r(_ v: Double) -> String {
        abs(v) >= 1000 ? NumberText.grouped(v) : NumberText.decimal(v, digits: (v * 10).rounded().truncatingRemainder(dividingBy: 10) == 0 ? 0 : 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                ProgressRecordThumb(name: name, url: image, size: 72).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(name).font(.apTitle2).accessibilityAddTraits(.isHeader)
                    if let text = mark ?? entries.compactMap(\.topReps).max().map({ "\($0) reps" }) {
                        Text("Mejor marca · \(text)").font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted)
                    }
                }
                Spacer(minLength: 0)
            }
            chart(name, entries).padding(16).surface(Radius.card)
            if !entries.isEmpty { sessionsList }
        }
    }

    private var weighted: Bool { entries.contains { $0.loadedSets > 0 } }

    /// Lo que hiciste cada día, lo último primero.
    private var sessionsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Sesiones").sectionKicker().accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(Array(entries.reversed().enumerated()), id: \.offset) { i, entry in
                    HStack {
                        Text(entry.label).font(.apSubhead).foregroundStyle(Palette.muted)
                        Spacer(minLength: 12)
                        Text(entry.bestKg.map { "\(Progression.kgText($0)) kg × \(entry.bestReps ?? 0)" } ?? "\(entry.topReps ?? entry.reps) reps")
                            .font(.apHeadline.monospacedDigit())
                    }
                    .frame(minHeight: 48)
                    .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Palette.separator).frame(height: 0.5) } }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.horizontal, 16).surface(Radius.card)
        }
    }

    /// «1 sesión» / «12 sesiones».
    static func sessions(_ n: Int) -> String { "\(n) \(n == 1 ? "sesión" : "sesiones")" }

    @ViewBuilder private func chart(_ name: String, _ history: [ExerciseEntry]) -> some View {
        let data = Array(history.suffix(16))
        let values = data.compactMap(value)
        let latest = history.last.flatMap(value)
        let first = values.first
        let best = values.max()
        let change = (latest != nil && (first ?? 0) > 0) ? (latest! - first!) / first! * 100 : nil
        let unit = !weighted || metric == 2 ? "reps" : "kg"
        let hasLine = values.count > 1
        let sessions = Self.sessions(history.count)
        // El último punto con dato se resalta (halo dorado), como en la web.
        let lastIndex = data.indices.last { value(data[$0]) != nil }
        VStack(alignment: .leading, spacing: 12) {
            // Sin series con peso no se pinta «— kg»: ya lo explica el aviso de abajo.
            if !values.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    if weighted, metric == 0 { Text("Lo que podrías levantar una vez").font(.apFootnote).foregroundStyle(Palette.muted) }
                    // Cifra protagonista en Big Shoulders, con coma decimal y la unidad que nunca se separa.
                    (Text(latest.map(r) ?? "—").font(.figure(size: 32)) + Text(" \(unit)").font(.apSubhead).foregroundStyle(Palette.muted))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .snappy, value: metric)
                    // Con una sola sesión la cabecera ya lo dice.
                    if history.count > 1 {
                    HStack(spacing: 0) {
                        if hasLine, let change {
                            Text("\(change > 0 ? "+" : "")\(r(change)) %").fontWeight(change > 0 ? .semibold : .medium)
                                .foregroundStyle(change > 0 ? Palette.gold : Palette.muted)
                            Text(" · ")
                        }
                        Text(sessions)
                    }
                    .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.85)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Selector en su propia fila, como la web: «Volumen» ya no se parte en dos líneas.
            // Minimalismo (rediseño 12-2026): sin series con peso no hay volumen que elegir.
            if weighted {
                SegmentedPill(options: ["1RM", "Volumen", "Reps"], selection: $metric)
            }
            if hasLine {
                let lo = values.min() ?? 0, pad = max(1, ((best ?? 0) - lo) * 0.15)
                // Con pocas sesiones la curva suavizada inventa un arco entre puntos: tramos rectos, como Salud.
                let curve: InterpolationMethod = values.count < 5 ? .linear : .monotone
                // Línea dorada sobre un degradado, rejilla tenue, solo la primera y la última fecha y el
                // último punto resaltado (como la web).
                Chart {
                    ForEach(Array(data.enumerated()), id: \.offset) { i, e in
                        if let v = value(e) {
                            AreaMark(x: .value("Sesión", i), yStart: .value("Base", lo - pad), yEnd: .value(unit, v))
                                .foregroundStyle(LinearGradient(colors: [Palette.brandGold.opacity(0.16), Palette.brandGold.opacity(0)], startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(curve)
                            LineMark(x: .value("Sesión", i), y: .value(unit, v))
                                .foregroundStyle(Palette.brandGold).lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)).interpolationMethod(curve)
                        }
                    }
                    if let lastIndex, let v = value(data[lastIndex]) {
                        PointMark(x: .value("Sesión", lastIndex), y: .value(unit, v))
                            .symbolSize(220).foregroundStyle(Palette.brandGold.opacity(0.18))
                        PointMark(x: .value("Sesión", lastIndex), y: .value(unit, v))
                            .symbolSize(60).foregroundStyle(Palette.brandGold)
                    }
                }
                .chartYScale(domain: (lo - pad)...((best ?? 1) + pad))
                .chartXAxis {
                    AxisMarks(values: [0, data.count - 1]) { v in
                        // La primera fecha alineada al borde izquierdo y la última al derecho: nunca se cortan (como la web).
                        let i = v.as(Int.self) ?? 0
                        AxisValueLabel(anchor: i == 0 ? .topLeading : .topTrailing) { if data.indices.contains(i) { Text(data[i].label) } }
                            .font(.inter(.caption)).foregroundStyle(Palette.muted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine().foregroundStyle(Palette.foreground.opacity(0.07))
                        AxisValueLabel { if let n = v.as(Double.self) { Text(r(n)) } }
                            .font(.inter(.caption)).foregroundStyle(Palette.muted)
                    }
                }
                .frame(height: 190)
                .accessibilityLabel("Gráfica de \(name)")
                .accessibilityValue(latest.map { "Último: \(r($0)) \(unit) en \(sessions)" } ?? "Sin datos")
                // Gráficos de audio de VoiceOver: cada sesión se puede recorrer y oír como tono.
                .accessibilityChartDescriptor(ProgressChartDescriptor(
                    title: name, unit: unit,
                    points: data.compactMap { e in value(e).map { (e.label, $0) } }))
            } else if values.isEmpty && !history.isEmpty && weighted && metric != 2 {
                // Mismo estado que `ProgressInlineState` en la web: icono en su losa, Title 3 y una línea.
                VStack(spacing: 0) {
                    Text("Añade peso a tus series").font(.apTitle3)
                    Text("El volumen sale de las series con peso. En Reps ya ves tu evolución.").font(.apSubhead).foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center).padding(.top, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity).padding(.vertical, 24)
                .accessibilityElement(children: .combine)
            } else {
                // Una sola sesión: sin curva inventada, solo qué falta para ver la línea.
                VStack(alignment: .leading, spacing: 4) {
                    Text(history.count < 2 ? "Registra otra sesión de este ejercicio y aquí verás tu línea de progreso." : "Registra otra sesión con peso y aquí verás tu línea de progreso.")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                }
            }
        }
    }
}

// MARK: - Utilidades

extension String {
    /// Primera letra en mayúscula (los meses en español vienen en minúscula).
    var progressCapitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

// MARK: - Miniaturas de Progreso

/// Lado máximo (pt) de las miniaturas de la rejilla de fotos; la caché decodifica a `×3` píxeles.
let photoThumbSide: CGFloat = 200

/// Miniatura de ejercicio de la lista de récords: misma apariencia que `ExerciseThumb` (44 pt),
/// pero decodificando a tamaño de miniatura.
struct ProgressRecordThumb: View {
    let name: String
    let url: String?
    var size: CGFloat = 44

    var body: some View {
        // Nuestra figura sobre blanco roto, como en el resto de la app; sin ella, su propia imagen.
        if BundledFigure.slug(name) != nil { HueTile(exercises: [name], size: size) } else { own }
    }

    private var own: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(Color.clear)
            if let u = url.flatMap(URL.init(string:)) {
                if BundledFigure.isFigure(u) { KeyedArtwork(url: u, tile: true) { Color.clear } }
                else { RemoteThumb(url: u, maxSide: MediaSizing.thumbSide(size)) { Color.clear } }
            } else {
                Image(systemName: "dumbbell").foregroundStyle(Palette.muted)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
    }
}



// MARK: - Comparar antes y después


/// Descripción de la gráfica de un ejercicio para VoiceOver (Gráficos de audio): sesiones en el eje X,
/// la métrica elegida en el Y, una sola serie.
struct ProgressChartDescriptor: AXChartDescriptorRepresentable {
    let title: String
    let unit: String
    let points: [(String, Double)]

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = points.map(\.1)
        let lo = values.min() ?? 0, hi = values.max() ?? 1
        let x = AXCategoricalDataAxisDescriptor(title: "Sesión", categoryOrder: points.map(\.0))
        let y = AXNumericDataAxisDescriptor(title: unit, range: lo...max(hi, lo + 1), gridlinePositions: []) { "\(NumberText.decimal($0, digits: 1)) \(unit)" }
        let series = AXDataSeriesDescriptor(name: title, isContinuous: true,
                                            dataPoints: points.map { AXDataPoint(x: $0.0, y: $0.1) })
        let summary: String
        if let first = values.first, let last = values.last, values.count > 1 {
            let diff = last - first
            summary = diff == 0 ? "Estable en \(points.count) sesiones." :
                "\(diff > 0 ? "Sube" : "Baja") \(NumberText.decimal(abs(diff), digits: 1)) \(unit) en \(points.count) sesiones."
        } else {
            summary = "Una sesión registrada."
        }
        return AXChartDescriptor(title: "Gráfica de \(title)", summary: summary, xAxis: x, yAxis: y,
                                 additionalAxes: [], series: [series])
    }
}
