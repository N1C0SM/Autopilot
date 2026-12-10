import SwiftUI
import Charts
import Accessibility
import ImageIO
import Supabase

/// «Por ejercicio» de `WorkoutProgress.tsx` + `ExerciseProgressChart.tsx`: portada con la foto del ejercicio
/// (tocable para cambiar) y la gráfica con 1RM / Volumen / Reps.
struct ExerciseProgressSection: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let history: [String: [ExerciseEntry]]
    let images: [String: String]
    /// Nombres ya ordenados por el modelo (fuera del hilo principal): la vista no reordena en cada dibujado.
    let names: [String]
    @State private var selected = ""
    @State private var metric = 0

    private func value(_ e: ExerciseEntry) -> Double? {
        switch metric { case 1: e.loadedSets > 0 ? e.volumeKg.rounded() : nil; default: Double(e.reps) }
    }
    /// Cifras con coma decimal y punto de miles («82,5», «2.366»), como `fmt` en la web.
    private func r(_ v: Double) -> String {
        abs(v) >= 1000 ? NumberText.grouped(v) : NumberText.decimal(v, digits: (v * 10).rounded().truncatingRemainder(dividingBy: 10) == 0 ? 0 : 1)
    }

    var body: some View {
        // Si el ejercicio elegido desaparece de los datos (borrado, otra cuenta…), no se queda
        // seleccionado uno que ya no existe: se cae al primero de la lista.
        let name = names.contains(selected) ? selected : (names.first ?? "")
        let entries = history[name] ?? []
        VStack(alignment: .leading, spacing: 12) {
            // Ejercicio principal: foto (o su huella), mejor marca (la serie de más 1RM) y su subida, con la gráfica en la misma tarjeta.
            // El selector de ejercicio (el `Menu` de la cabecera) es la única forma de cambiar de
            // ejercicio: sin lista de «otros ejercicios» debajo.
            VStack(alignment: .leading, spacing: 16) {
                Menu {
                    Picker("Ejercicio", selection: Binding(get: { name }, set: { Haptics.selection(); selected = $0 })) {
                        ForEach(names, id: \.self) { n in Text("\(n) · \(Self.sessions(history[n]?.count ?? 0))").tag(n) }
                    }
                } label: { header(name, entries) }
                .menuStyle(.button).buttonStyle(.plain)
                .accessibilityLabel("Cambiar de ejercicio")
                .accessibilityValue(name)
                chart(name, entries)
                statsRow(entries)
            }
            // Profundidad (12-2026): el ejercicio, su cifra y la gráfica en una tarjeta.
            .padding(16)
            .surface(Radius.card)
        }
    }

    /// «1 sesión» / «12 sesiones».
    static func sessions(_ n: Int) -> String { "\(n) \(n == 1 ? "sesión" : "sesiones")" }

    /// Récord del ejercicio y su subida en kg desde la primera sesión con peso (`exerciseRecord` de la web).
    static func record(_ entries: [ExerciseEntry]) -> (label: String?, gain: Double?) {
        let sorted = entries.sorted { $0.date < $1.date }
        let weighted = sorted.filter { $0.best1Rm != nil && $0.bestKg != nil }
        guard let first = weighted.first,
              let best = weighted.max(by: { ($0.best1Rm ?? 0) < ($1.best1Rm ?? 0) }) else { return (nil, nil) }
        // Mismo empate que la web: ante igual 1RM gana el primero.
        let top = weighted.first { $0.best1Rm == best.best1Rm } ?? best
        let kg = top.bestKg ?? 0
        let label = "\(kg.rounded() == kg ? String(Int(kg)) : String(kg).replacingOccurrences(of: ".", with: ",")) kg × \(top.bestReps ?? 0)"
        let gain = ((kg - (first.bestKg ?? 0)) * 10).rounded() / 10
        return (label, top != first && gain > 0 ? gain : nil)
    }

    /// Subida de la mejor serie desde la primera sesión, en dorado (como las mejoras del resumen del
    /// entreno); nada si no ha subido. Es `GainChip` en la web.
    @ViewBuilder private func gainChip(_ gain: Double?) -> some View {
        if let gain {
            Label("+\(r(gain)) kg", systemImage: "arrow.up")
                .font(.apFootnote.weight(.semibold).monospacedDigit())
                .foregroundStyle(Palette.gold)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Palette.gold.opacity(0.15), in: Capsule())
                .fixedSize()
                .accessibilityLabel("+\(r(gain)) kg desde tu primera sesión")
        }
    }

    /// Pie de la tarjeta: 1RM estimado (la mejor marca de siempre) y la última sesión, como la web.
    @ViewBuilder private func statsRow(_ entries: [ExerciseEntry]) -> some View {
        if let e1rm = entries.compactMap(\.best1Rm).max(), let last = entries.last {
            HStack(spacing: 0) {
                statCell("1RM estimado", "\(r(e1rm)) kg")
                    .padding(.trailing, 12)
                Rectangle().fill(Palette.separator).frame(width: 1)
                statCell("Última sesión", last.label)
                    .padding(.leading, 12)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 12)
            .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: 1) }
        }
    }

    private func statCell(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).eyebrow().lineLimit(1).minimumScaleFactor(0.8)
            Text(value).font(.figure(size: 24)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Foto del ejercicio o, sin ella, su huella de movimiento (nunca un cuadro vacío), como `ExerciseThumb` en la web.
    private func photo(_ name: String, size: CGFloat) -> some View {
        // Con su URL como identidad: nunca se queda la foto del ejercicio anterior.
        ExerciseThumb(url: images[name], size: size, name: name, moves: false)
            .id(images[name] ?? name)
            .accessibilityHidden(true)
    }

    private func header(_ name: String, _ entries: [ExerciseEntry]) -> some View {
        let best = Self.record(entries)
        return HStack(alignment: .top, spacing: 14) {
            photo(name, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: 8) {
                    Text(name).font(.heading(24, relativeTo: .title2)).foregroundStyle(Palette.foreground).lineLimit(2)
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.up.chevron.down").font(.inter(size: 14, weight: .semibold)).foregroundStyle(Palette.muted)
                }
                if let label = best.label {
                    Text("Mejor marca").eyebrow().padding(.top, 4)
                    // La cifra en Big Shoulders y nunca partida; la subida baja entera si no cabe (como la web).
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .center, spacing: 10) { bestFigure(label); gainChip(best.gain) }
                        VStack(alignment: .leading, spacing: 6) { bestFigure(label); gainChip(best.gain) }
                    }
                    .padding(.top, 2)
                } else {
                    // Sin peso no hay marca que enseñar: se dice cuántas sesiones lleva, sin guiones.
                    Text("\(entries.count) \(entries.count == 1 ? "sesión registrada" : "sesiones registradas")")
                        .font(.apSubhead.monospacedDigit()).foregroundStyle(Palette.muted).padding(.top, 2)
                }
            }
        }
        .contentShape(Rectangle())
    }

    private func bestFigure(_ label: String) -> some View {
        Text(label).font(.inter(size: 22, weight: .semibold)).monospacedDigit().foregroundStyle(Palette.foreground)
            .lineLimit(1).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private func chart(_ name: String, _ history: [ExerciseEntry]) -> some View {
        let data = Array(history.suffix(16))
        let values = data.compactMap(value)
        let latest = history.last.flatMap(value)
        let first = values.first
        let best = values.max()
        let change = (latest != nil && (first ?? 0) > 0) ? (latest! - first!) / first! * 100 : nil
        let unit = metric == 0 ? "reps" : "kg"
        let hasLine = values.count > 1
        let sessions = Self.sessions(history.count)
        // El último punto con dato se resalta (halo dorado), como en la web.
        let lastIndex = data.indices.last { value(data[$0]) != nil }
        VStack(alignment: .leading, spacing: 12) {
            // Sin series con peso no se pinta «— kg»: ya lo explica el aviso de abajo.
            if !values.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    // Cifra protagonista en Big Shoulders, con coma decimal y la unidad que nunca se separa.
                    (Text(latest.map(r) ?? "—").font(.figure(size: 40)) + Text(" \(unit)").font(.apSubhead).foregroundColor(Palette.muted))
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .snappy, value: metric)
                    HStack(spacing: 0) {
                        if hasLine, let change {
                            Text("\(change > 0 ? "+" : "")\(r(change)) %").fontWeight(change > 0 ? .semibold : .medium)
                                .foregroundStyle(change > 0 ? Palette.gold : Palette.muted)
                            Text(" · ")
                        }
                        if hasLine, let best { Text("Máximo \(r(best)) \(unit) · ") }
                        Text(sessions)
                    }
                    .font(.apFootnote.monospacedDigit()).foregroundStyle(Palette.muted)
                    .lineLimit(1).minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            // Selector en su propia fila, como la web: «Volumen» ya no se parte en dos líneas.
            // Minimalismo (rediseño 12-2026): sin series con peso no hay volumen que elegir.
            if history.contains(where: { $0.loadedSets > 0 }) {
                SegmentedPill(options: ["Reps", "Volumen"], selection: $metric)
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
                                .foregroundStyle(LinearGradient(colors: [Palette.gold.opacity(0.14), Palette.gold.opacity(0)], startPoint: .top, endPoint: .bottom))
                                .interpolationMethod(curve)
                            LineMark(x: .value("Sesión", i), y: .value(unit, v))
                                .foregroundStyle(Palette.gold).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).interpolationMethod(curve)
                            // Un punto por sesión (rediseño 12-2026): se lee como datos, no como una mancha.
                            PointMark(x: .value("Sesión", i), y: .value(unit, v))
                                .foregroundStyle(Palette.gold).symbolSize(34)
                        }
                    }
                    if let lastIndex, let v = value(data[lastIndex]) {
                        PointMark(x: .value("Sesión", lastIndex), y: .value(unit, v))
                            .symbolSize(260).foregroundStyle(Palette.gold.opacity(0.2))
                        PointMark(x: .value("Sesión", lastIndex), y: .value(unit, v))
                            .symbolSize(70).foregroundStyle(Palette.gold)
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
                .frame(height: 256)
                .accessibilityLabel("Gráfica de \(name)")
                .accessibilityValue(latest.map { "Último: \(r($0)) \(unit) en \(sessions)" } ?? "Sin datos")
                // Gráficos de audio de VoiceOver: cada sesión se puede recorrer y oír como tono.
                .accessibilityChartDescriptor(ProgressChartDescriptor(
                    title: name, unit: unit,
                    points: data.compactMap { e in value(e).map { (e.label, $0) } }))
            } else if values.isEmpty && !history.isEmpty && metric != 0 {
                // Mismo estado que `ProgressInlineState` en la web: icono en su losa, Title 3 y una línea.
                VStack(spacing: 0) {
                    IconTile(symbol: "dumbbell", size: 40)
                    Text("Añade peso a tus series").font(.apTitle3).padding(.top, 16)
                    Text("El volumen sale de las series con peso. En Reps ya ves tu evolución.").font(.apSubhead).foregroundStyle(Palette.muted)
                        .multilineTextAlignment(.center).padding(.top, 4)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity).padding(.vertical, 24)
                .accessibilityElement(children: .combine)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Canvas { ctx, size in
                        let sx = size.width / 300, sy = size.height / 120
                        for y in [30.0, 60, 90] { var p = Path(); p.move(to: CGPoint(x: 0, y: y * sy)); p.addLine(to: CGPoint(x: size.width, y: y * sy)); ctx.stroke(p, with: .color(.white.opacity(0.07)), lineWidth: 1) }
                        var c = Path(); c.move(to: CGPoint(x: 40 * sx, y: 80 * sy))
                        c.addCurve(to: CGPoint(x: 260 * sx, y: 34 * sy), control1: CGPoint(x: 110 * sx, y: 76 * sy), control2: CGPoint(x: 170 * sx, y: 58 * sy))
                        ctx.stroke(c, with: .color(Palette.gold.opacity(0.35)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 7]))
                        let p0 = CGPoint(x: 40 * sx, y: 80 * sy)
                        ctx.fill(Path(ellipseIn: CGRect(x: p0.x - 11, y: p0.y - 11, width: 22, height: 22)), with: .color(Palette.gold.opacity(0.2)))
                        ctx.fill(Path(ellipseIn: CGRect(x: p0.x - 6, y: p0.y - 6, width: 12, height: 12)), with: .color(Palette.gold))
                        let p1 = CGPoint(x: 260 * sx, y: 34 * sy)
                        ctx.stroke(Path(ellipseIn: CGRect(x: p1.x - 6, y: p1.y - 6, width: 12, height: 12)), with: .color(Palette.gold.opacity(0.4)), style: StrokeStyle(lineWidth: 2, dash: [3, 3]))
                    }
                    .frame(height: 140).accessibilityHidden(true)
                    let start = (data.first { value($0) != nil } ?? history.last)?.label
                    Text(start.map { "Punto de partida · \($0)" } ?? "Punto de partida").font(.apHeadline)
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
    let url: String?
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.chip, style: .continuous).fill(Color.clear)
            if let u = url.flatMap(URL.init(string:)) {
                RemoteThumb(url: u, maxSide: MediaSizing.thumbSide(size)) { Color.clear }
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
