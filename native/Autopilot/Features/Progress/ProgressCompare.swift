import SwiftUI
import Charts
import Accessibility
import ImageIO
import Supabase

struct ComparePair: Identifiable, Hashable {
    let before: ProgressModel.Photo
    let after: ProgressModel.Photo
    var id: String { before.id + after.id }
}

/// Las dos fotos una encima de otra y un deslizador dorado para descubrir el «después», con la fecha
/// de cada una y un selector para elegir otras (mismo comportamiento que `BeforeAfterCompare` en la web).
struct BeforeAfterView: View {
    let photos: [ProgressModel.Photo]
    var onClose: () -> Void
    @State private var before: ProgressModel.Photo
    @State private var after: ProgressModel.Photo
    @State private var split: CGFloat = 0.5

    init(photos: [ProgressModel.Photo], initial: ComparePair, onClose: @escaping () -> Void) {
        self.photos = photos
        self.onClose = onClose
        _before = State(initialValue: initial.before)
        _after = State(initialValue: initial.after)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tu evolución").eyebrow()
                    Text("Antes y después").font(.heading(34, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                }
                Spacer()
                Button { Haptics.tap(); onClose() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(Palette.foreground)
                .accessibilityLabel("Cerrar")
            }

            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    photo(after)
                    photo(before)
                        .mask(alignment: .leading) { Rectangle().frame(width: max(0, w * split)) }
                    // Línea y tirador.
                    Rectangle().fill(Palette.gold).frame(width: 2)
                        .offset(x: w * split - 1)
                    Circle().fill(Palette.gold).frame(width: 34, height: 34)
                        .overlay(Image(systemName: "chevron.left.chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.onGold))
                        .offset(x: w * split - 17)
                        .frame(maxHeight: .infinity)
                    VStack {
                        HStack {
                            Text("Antes").eyebrow().padding(8)
                            Spacer()
                            Text("Ahora").eyebrow().padding(8)
                        }
                        Spacer()
                    }
                }
                .frame(width: w, height: geo.size.height)
                .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    split = min(1, max(0, v.location.x / max(w, 1)))
                })
                .accessibilityElement()
                .accessibilityLabel("Comparación antes y después")
                .accessibilityValue("\(Int(split * 100)) % antes")
                .accessibilityAdjustableAction { dir in
                    switch dir {
                    case .increment: split = min(1, split + 0.1)
                    case .decrement: split = max(0, split - 0.1)
                    @unknown default: break
                    }
                }
            }
            .aspectRatio(3 / 4, contentMode: .fit)

            HStack(spacing: 12) {
                picker("Antes", selection: $before)
                picker("Ahora", selection: $after)
            }
            CompareSummary(before: before, after: after)
        }
        .padding(20)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Palette.background.ignoresSafeArea())
        .wrapInScroll()
    }

    private func photo(_ p: ProgressModel.Photo) -> some View {
        Color.clear.overlay { RemoteThumb(url: p.url, maxSide: 600) { Palette.secondary } }.clipped()
    }

    private func picker(_ label: String, selection: Binding<ProgressModel.Photo>) -> some View {
        Menu {
            ForEach(photos) { p in
                Button(p.longDate) { Haptics.selection(); selection.wrappedValue = p }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).eyebrow()
                HStack(spacing: 4) {
                    Text(selection.wrappedValue.shortDate).font(.apHeadline).foregroundStyle(Palette.foreground)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(Palette.muted)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(label): \(selection.wrappedValue.longDate)")
    }
}


extension View {
    /// La comparación con su resumen no cabe en pantallas pequeñas: se desplaza.
    func wrapInScroll() -> some View { ScrollView { self } .scrollIndicators(.hidden).screenBackground() }
}

/// «Qué ha cambiado y qué mejorar»: sale de los dos scans que guardaron las fotos (`scan_history`),
/// sin IA nueva. Cambios de nota, grasa, V y grupos musculares; luego el cuello de botella y las
/// mejoras del scan más reciente.
struct CompareSummary: View {
    let before: ProgressModel.Photo
    let after: ProgressModel.Photo
    @State private var old: ScanResult?
    @State private var new: ScanResult?
    @State private var loaded = false

    private struct Row: Decodable { let id: String; let result: ScanResult? }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Resumen").sectionKicker().accessibilityAddTraits(.isHeader)
            if !loaded {
                Text("Leyendo tus scans…").font(.apSubhead).foregroundStyle(Palette.muted)
            } else if let new {
                if let old, before.scanId != after.scanId {
                    changes(old, new)
                } else {
                    Text(before.scanId == after.scanId && before.scanId != nil
                         ? "Las dos fotos son del mismo scan. Haz otro scan más adelante para ver qué ha cambiado."
                         : "Esta foto no viene de un scan: compara dos fotos de scans para ver qué ha cambiado.")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                improve(new)
            } else {
                Text("Estas fotos no tienen análisis. Haz un scan para ver qué ha cambiado y qué mejorar.")
                    .font(.apSubhead).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: "\(before.scanId ?? "-")|\(after.scanId ?? "-")") { await load() }
    }

    private func load() async {
        loaded = false
        let ids = [before.scanId, after.scanId].compactMap { $0 }
        guard !ids.isEmpty else { old = nil; new = nil; loaded = true; return }
        let rows: [Row] = (try? await Backend.client.from("scan_history").select("id, result").in("id", values: ids).execute().value) ?? []
        let byId = Dictionary(rows.map { ($0.id, $0.result) }, uniquingKeysWith: { a, _ in a })
        old = before.scanId.flatMap { byId[$0] ?? nil }
        new = after.scanId.flatMap { byId[$0] ?? nil } ?? old
        loaded = true
    }

    // MARK: Cambios

    @ViewBuilder private func changes(_ a: ScanResult, _ b: ScanResult) -> some View {
        let items = deltas(a, b)
        if items.isEmpty {
            Text("Sin cambios medibles entre los dos scans.").font(.apSubhead).foregroundStyle(Palette.muted)
        } else {
            VStack(spacing: 0) {
                ForEach(items, id: \.0) { label, value, good in
                    HStack {
                        Text(label).font(.apBody)
                        Spacer()
                        Text(value).font(.figure(size: 22)).foregroundStyle(good ? Palette.gold : Palette.muted)
                    }
                    .frame(minHeight: 44)
                    .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: 0.5) }
                }
            }
        }
    }

    private func signed(_ v: Double, decimals: Int = 1, unit: String = "") -> String {
        let s = String(format: "%.\(decimals)f", abs(v)).replacingOccurrences(of: ".", with: ",")
        return (v > 0 ? "+" : v < 0 ? "−" : "") + s + unit
    }

    /// (etiqueta, cambio, si es bueno). Solo lo que cambia de verdad.
    private func deltas(_ a: ScanResult, _ b: ScanResult) -> [(String, String, Bool)] {
        var out: [(String, String, Bool)] = []
        if let x = a.physique, let y = b.physique, abs(y - x) >= 0.1 { out.append(("Nota de físico", signed(y - x), y > x)) }
        if let x = a.body_composition?.body_fat_pct, let y = b.body_composition?.body_fat_pct, abs(y - x) >= 0.3 {
            out.append(("Grasa corporal", signed(y - x, unit: " %"), y < x))
        }
        if let x = a.body_composition?.lean_mass_kg, let y = b.body_composition?.lean_mass_kg, abs(y - x) >= 0.3 {
            out.append(("Masa magra", signed(y - x, unit: " kg"), y > x))
        }
        if let x = a.proportions?.v_taper_score, let y = b.proportions?.v_taper_score, abs(y - x) >= 0.1 {
            out.append(("Forma en V", signed(y - x), y > x))
        }
        let before = Dictionary((a.muscle_breakdown ?? []).map { ($0.group, $0.score) }, uniquingKeysWith: { x, _ in x })
        let moves = (b.muscle_breakdown ?? []).compactMap { m -> (String, Double)? in
            guard let x = before[m.group], abs(m.score - x) >= 0.2 else { return nil }
            return (m.group, m.score - x)
        }.sorted { abs($0.1) > abs($1.1) }.prefix(3)
        for (g, d) in moves { out.append((g.prefix(1).uppercased() + g.dropFirst(), signed(d), d > 0)) }
        return out
    }

    // MARK: Qué mejorar

    @ViewBuilder private func improve(_ r: ScanResult) -> some View {
        let focus = [r.bottleneck, r.proportions?.weakest_link].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let weakest = (r.muscle_breakdown ?? []).sorted { $0.score < $1.score }.prefix(2).map(\.group)
        let tips = (r.improvements ?? []).compactMap(\.label).filter { !$0.isEmpty }.prefix(3)
        if !focus.isEmpty || !weakest.isEmpty || !tips.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Qué mejorar").sectionKicker().padding(.top, 6)
                if let f = focus.first {
                    Text(f).font(.apHeadline).fixedSize(horizontal: false, vertical: true)
                }
                if !weakest.isEmpty {
                    Text("Lo más flojo ahora: \(weakest.joined(separator: " y ")).")
                        .font(.apSubhead).foregroundStyle(Palette.muted)
                }
                ForEach(Array(tips.enumerated()), id: \.offset) { i, t in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(i + 1)").font(.figure(size: 18)).foregroundStyle(Palette.muted).frame(width: 16)
                        Text(t).font(.apBody).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}
