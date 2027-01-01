import SwiftUI
import PhotosUI
import ImageIO
import UniformTypeIdentifiers
import Supabase
#if os(iOS)
import UIKit
typealias PlatformImage = UIImage
#else
import AppKit
typealias PlatformImage = NSImage
#endif

/// Pestaña Scan de Progreso, la referencia de la web (`ProgressScan.tsx`): foto de delante y de
/// atrás, «Tu objetivo», «Tu físico objetivo», «Cómo tomar las fotos» y «Analizar mi físico»; la
/// espera por pasos y el resultado. Usa la misma función `analyze-physique` y guarda en
/// `scan_history` y en el bucket privado `progress-photos`, como la web.
struct ScanView: View {
    @EnvironmentObject private var session: SessionModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Aviso a Progreso de que hay fotos nuevas, para refrescar «Físico» sin esperar a la caché.
    var onScanned: (() -> Void)? = nil
    /// Avisa cuando el escáner está en marcha (captura, análisis o resultado): Progreso oculta entonces
    /// «Tu evolución» y el escáner ocupa toda la pantalla.
    var onActiveChange: ((Bool) -> Void)? = nil
    /// Tus fotos guardadas: con alguna, la portada es una tarjeta corta, y una foto repetida no se guarda otra vez.
    var saved: [ProgressModel.Photo] = []
    /// La foto ya estaba en tus escáneres: se dice, sin alarma.
    @State private var notice: String?
    /// Introducción del escáner (ref. 06): se ve antes de la captura, una vez por apertura.
    @State private var started = false
    @Environment(\.tourDemo) private var demo
    @ObservedObject private var freeScan = FreeScan.shared
    @State private var plusOpen = false
    /// En el recorrido se enseña siempre abierto.
    private var nextScan: Date? { demo ? nil : freeScan.next }
    @State private var front: PlatformImage?
    @State private var back: PlatformImage?
    /// JPEG de la foto ya reducida: se reutiliza al analizar (sin recodificar en el hilo principal).
    @State private var frontJPEG: Data?
    @State private var backJPEG: Data?
    @State private var frontItem: PhotosPickerItem?
    @State private var backItem: PhotosPickerItem?
    /// Físico objetivo: una referencia del admin (`goal_physiques`) o una foto propia, como la web.
    @State private var presets: [GoalPreset] = []
    @State private var presetId: String?
    @State private var objectiveURL: URL?
    @State private var objectiveImage: PlatformImage?
    @State private var objectiveJPEG: Data?
    @State private var objectiveItem: PhotosPickerItem?
    /// Fotos que se están cargando desde la fototeca.
    @State private var loadingPhotos: Set<ImportTarget> = []
    /// Mac: la foto se elige como archivo (la fototeca puede no existir: «No Library Found»).
    @State private var importingFile = false
    @State private var importTarget: ImportTarget = .front
    @State private var goal = ""
    /// En qué punto real está el análisis (nil: formulario o resultado). Igual que la web.
    @State private var stage: ScanLoading.Stage?
    @State private var result: ScanResult?
    @State private var error: String?
    /// Aviso de guardado (el análisis se ve, pero el historial o las fotos no se pudieron guardar).
    @State private var warning: String?
    @State private var bio = Biometrics()
    /// Altura/peso/edad ya pedidos: evita analizar sin ellos si aún no habían llegado.
    @State private var bioLoaded = false

    enum ImportTarget { case front, back, objective }
    struct GoalPreset: Decodable, Identifiable, Hashable { let id: String; let name: String; let image_url: String? }

    private var active: Bool { started || stage != nil || result != nil }

    var body: some View {
        content
            .onAppear { onActiveChange?(active) }
            .onChange(of: active) { _, value in onActiveChange?(value) }
    }

    @ViewBuilder private var content: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let result {
                ScanResultView(result: result, photo: front ?? back, objectiveImage: objectiveImage,
                               objectiveURL: objectiveURL,
                               objectiveName: objectiveImage != nil && presetId == nil ? "Tu objetivo" : presets.first { $0.id == presetId }?.name) { reset() }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                if let notice { Text(notice).font(.apFootnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true) }
                // El análisis se muestra aunque el guardado haya fallado, pero se dice.
                if let warning {
                    Text(warning).font(.apFootnote).foregroundStyle(Palette.destructive)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else if let stage {
                ScanAnalyzingView(photo: front ?? back, stage: stage, saves: true,
                                  objectiveImage: objectiveImage, objectiveURL: objectiveImage == nil ? objectiveURL : nil,
                                  objectiveName: objectiveImage != nil && presetId == nil ? "tu objetivo" : presets.first { $0.id == presetId }?.name)
                    .transition(.opacity)
            } else if !started {
                if saved.isEmpty, nextScan == nil { intro } else { compactIntro }
            } else {
                header
                photos
                tipsCard
                objectivePicker
                if let error { errorNotice(error) }
                analyzeButton
                // Rediseño 12-2026: una línea bajo el botón, no un párrafo (lo de «una foto basta» ya lo
                // dice la pista de accesibilidad del botón y la insignia «Opcional»).
                privacyNote.frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .snappy, value: result != nil)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: stage)
        .onChange(of: frontItem) { _, item in Task { await pick(item, target: .front) } }
        .onChange(of: backItem) { _, item in Task { await pick(item, target: .back) } }
        .onChange(of: objectiveItem) { _, item in Task { await pick(item, target: .objective) } }
        .task { await loadBiometrics() }
        .task { await loadPresets() }
        .task(id: session.userIdString) { if !demo { await freeScan.refresh(session.userIdString) } }
        // El último ya es de hace poco: se cierra el formulario y se dice cuándo toca.
        .onChange(of: freeScan.next) { _, next in if next != nil, !demo, stage == nil, result == nil { started = false } }
        .sheet(isPresented: $plusOpen, onDismiss: { Task { await freeScan.refresh(session.userIdString) } }) { PlusView() }
        .onAppear { if demo { started = true } }
        .onTourTap(demo) { tap in
            // La tortuga pone su foto y elige la primera referencia: nada se analiza ni se sube.
            if tap == "scanFront" { withAnimation(.snappy) { front = PlatformImage(named: "cara-tortuga") } }
            if tap == "objective", let preset = presets.first { withAnimation(.snappy) { presetId = preset.id; objectiveURL = preset.image_url.flatMap(URL.init(string:)) } }
        }
        #if os(macOS)
        .fileImporter(isPresented: $importingFile, allowedContentTypes: [.image]) { result in
            let target = importTarget
            if case .success(let url) = result { Task { await pickFile(url, target: target) } }
        }
        #endif
    }

    // MARK: - Cabecera

    /// Introducción (ref. 06 · 4): la silueta, «Escáner corporal», tres ventajas y «Comenzar escáner».
    private var intro: some View {
        VStack(spacing: 16) {
            Image("pose-front").renderingMode(.template).resizable().scaledToFit()
                .foregroundStyle(LinearGradient(colors: [Palette.foreground.opacity(0.35), Palette.foreground.opacity(0.04)],
                                                startPoint: .top, endPoint: .bottom))
                .frame(height: 132).frame(maxWidth: .infinity)
                .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text("Escáner corporal").font(.apTitle1).accessibilityAddTraits(.isHeader)
                Text("Dos fotos y menos de un minuto.")
                    .font(.apBody).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Tres motivos sin caja, como las pantallas de bienvenida de Apple.
            VStack(alignment: .leading, spacing: 18) {
                introRow("figure.arms.open", "Tu físico, en una nota", "Masa muscular, grasa estimada y qué mejorar.")
                introRow("square.on.square", "Tu cambio, foto a foto", "Compara este escáner con los anteriores.")
                introRow("lock", "Solo para ti", "Tus fotos son privadas y las borras cuando quieras.")
            }
            .padding(.vertical, 4)
            Button("Comenzar escáner") { Haptics.tap(); withAnimation(reduceMotion ? nil : .snappy) { started = true } }
                .buttonStyle(.pill)
                .tourTarget("scanStart")
        }
        .frame(maxWidth: .infinity)
    }

    /// Con escáneres guardados ya sabes qué hace: título, una línea y el botón, siempre lo primero de Cuerpo.
    private var compactIntro: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(nextScan.map(FreeScan.title) ?? "Escáner corporal").font(.apTitle2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text(nextScan == nil ? "Dos fotos y menos de un minuto." : FreeScan.detail).font(.apSubhead).opacity(0.7).fixedSize(horizontal: false, vertical: true)
                if nextScan != nil {
                    Button("Ver Autopilot Plus") { Haptics.tap(); plusOpen = true }.buttonStyle(.pill).padding(.top, 12)
                } else {
                    Button("Escanear") { Haptics.tap(); withAnimation(reduceMotion ? nil : .snappy) { started = true } }
                        .buttonStyle(.pill).padding(.top, 12)
                        .tourTarget("scanStart")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image("pose-front").renderingMode(.template).resizable().scaledToFit()
                .foregroundStyle(Palette.foreground.opacity(0.75)).frame(width: 84, height: 150).accessibilityHidden(true)
        }
        .foregroundStyle(Palette.foreground)
        .padding(20)
        .background(Beige.fill, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .environment(\.colorScheme, .light)
    }

    private func introRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 18) {
            Image(systemName: symbol).font(.system(size: 28, weight: .regular)).foregroundStyle(Palette.gold).frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.apHeadline)
                Text(detail).font(.apSubhead).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    /// Captura (ref. 07 · 5): pasos arriba, «Fotos del progreso» y la frase de delante y detrás.
    private var header: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Tus fotos").font(.apTitle1).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 12)
                    // Sin esto no había forma de salir del escáner una vez abierto.
                    Button("Cancelar") { Haptics.tap(); reset(); withAnimation(reduceMotion ? nil : .snappy) { started = false } }
                        .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.foreground).buttonStyle(.plain).frame(minHeight: 44)
                }
                Text("Con una de frente basta; con las dos es más completo.")
                    .font(.apBody).foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Fotos

    private var photos: some View {
        HStack(spacing: 12) {
            photoTile(title: "Foto de delante", hint: "Cuerpo completo", badge: "Recomendada",
                      image: front, item: $frontItem, target: .front)
                .tourTarget(demo ? "scanFront" : nil)
            photoTile(title: "Foto de atrás", hint: "Cuerpo completo", badge: "Opcional",
                      image: back, item: $backItem, target: .back)
        }
    }

    // MARK: - Objetivo

    private var goalCard: some View {
        // Fila entre filos (rediseño 12-2026), como las cifras de Hoy: etiqueta y el objetivo como titular.
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Tu objetivo").eyebrow()
                Text((goal.isEmpty ? "Sin definir" : goal)).font(.heading(26, relativeTo: .title2))
                Text("Se usa para personalizar el análisis.").font(.apFootnote).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var hasObjective: Bool { objectiveURL != nil || objectiveImage != nil }

    /// «Tu físico objetivo»: subir una foto propia o elegir una referencia, en una tira horizontal
    /// (como `ScanObjectivePicker` en la web). Solo con objetivo hay similitud y meses.
    private var objectivePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tu físico objetivo").sectionKicker().accessibilityAddTraits(.isHeader)
                    Text("Elige una referencia o sube la tuya.")
                        .font(.apFootnote).foregroundStyle(Palette.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if hasObjective {
                    Button("Quitar") { Haptics.tap(); clearObjective() }
                        .font(.apSubhead.weight(.semibold)).foregroundStyle(Palette.gold)
                        .buttonStyle(.plain).frame(minHeight: 44)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ownObjectiveTile
                    ForEach(presets) { presetTile($0).tourTarget(demo && $0.id == presets.first?.id ? "objective" : nil) }
                }
                .padding(2)
            }
        }
    }

    @ViewBuilder private var ownObjectiveTile: some View {
        #if os(macOS)
        Button {
            importTarget = .objective
            importingFile = true
        } label: { ownObjectiveLabel }
        .buttonStyle(.pressableCard(scale: 0.97))
        .accessibilityLabel("Subir la foto de tu físico objetivo")
        #else
        PhotosPicker(selection: $objectiveItem, matching: .images, preferredItemEncoding: .current) { ownObjectiveLabel }
            .buttonStyle(.pressableCard(scale: 0.97))
            .accessibilityLabel("Subir la foto de tu físico objetivo")
        #endif
    }

    /// Rediseño 12-2026: la misma ficha que las referencias; sin foto, la silueta de guía.
    private var ownObjectiveLabel: some View {
        objectiveCard(name: "Tu foto", selected: objectiveImage != nil) {
            if let objectiveImage {
                Color.clear.overlay { Image(platformImage: objectiveImage).resizable().scaledToFill() }
            } else {
                ZStack {
                    Palette.card
                    Image("pose-front").renderingMode(.template).resizable().scaledToFit()
                        .foregroundStyle(Palette.foreground.opacity(0.09)).padding(.vertical, 18)
                    Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Palette.gold)
                }
            }
        }
    }

    /// Ficha de objetivo: foto de 112 × 150, el nombre debajo como antetítulo y la elegida con el
    /// contorno dorado, como en Apariencia.
    private func objectiveCard<Media: View>(name: String, selected: Bool, @ViewBuilder media: () -> Media) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            media()
                .frame(width: 112, height: 150)
                .clipShape(RoundedRectangle(cornerRadius: Radius.media, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.media, style: .continuous)
                        .strokeBorder(selected ? Palette.foreground : .clear, lineWidth: 2.5)
                }
            Text(name).font(.apFootnote.weight(.bold))
                .foregroundStyle(selected ? Palette.foreground : Palette.muted).lineLimit(1)
        }
        .frame(width: 112, alignment: .leading)
    }

    private func presetTile(_ p: GoalPreset) -> some View {
        let selected = presetId == p.id
        return Button {
            Haptics.selection()
            presetId = p.id
            objectiveURL = p.image_url.flatMap(URL.init(string:))
            objectiveImage = nil
            objectiveJPEG = nil
        } label: {
            objectiveCard(name: p.name, selected: selected) {
                Color.clear.overlay {
                    CachedAsyncImage(url: p.image_url.flatMap(URL.init(string:)), maxSide: 150) {
                        $0.resizable().scaledToFill()
                    } placeholder: { Palette.card }
                }
            }
        }
        .buttonStyle(.pressableCard(scale: 0.97))
        .accessibilityLabel("Objetivo: \(p.name)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func clearObjective() {
        presetId = nil
        objectiveURL = nil
        objectiveImage = nil
        objectiveJPEG = nil
        objectiveItem = nil
    }

    // MARK: - Consejos

    private static let tips = [
        "Usa un espacio bien iluminado.",
        "Ropa mínima y ajustada.",
        "Postura neutra y relajada.",
        "Cuerpo completo en la imagen.",
    ]

    /// «Consejos para un buen escaneo» (ref. 07): una tarjeta con su icono y cuatro líneas con check.
    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Consejos para un buen escaneo", systemImage: "info.circle")
                .font(.apHeadline).labelStyle(TipIconLabel()).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Self.tips, id: \.self) { tip in
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.gold)
                        Text(tip).font(.apSubhead)
                    }
                }
            }
            .padding(.leading, 30)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surface(Radius.card)
    }

    // MARK: - Acción

    private var analyzeButton: some View {
        Button { Haptics.tap(); Task { await analyze() } } label: {
            Text("Continuar")
        }
        .buttonStyle(.pill)
        .disabled(front == nil && back == nil)
        .accessibilityHint("Con una sola foto ya hay análisis; con las dos es más completo")
    }

    /// Aviso de error (mismos mensajes que `scanErrors.ts`), en una fila con su icono.
    private func errorNotice(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Palette.destructive).accessibilityHidden(true)
            Text(text).font(.apSubhead).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var privacyNote: some View {
        HStack(spacing: 6) {
            Image(systemName: "lock.fill").resizable().scaledToFit().frame(width: 13, height: 13).accessibilityHidden(true)
            Text(ScanFormat.keepTogether("Privado: solo para tu análisis · Menos de 1 minuto"))
        }
        .font(.apFootnote)
        .foregroundStyle(Palette.muted)
        .accessibilityElement(children: .combine)
    }

    private func photoTile(title: String, hint: String, badge: String,
                           image: PlatformImage?, item: Binding<PhotosPickerItem?>, target: ImportTarget) -> some View {
        #if os(macOS)
        Button {
            importTarget = target
            importingFile = true
        } label: { photoTileLabel(title: title, hint: hint, badge: badge, image: image) }
        .buttonStyle(.pressableCard(scale: 0.98))
        .accessibilityLabel(image == nil ? "\(title), \(hint), \(badge). Pulsa para elegir foto" : "\(title) elegida. Pulsa para cambiarla")
        .accessibilityHint("Abre una ventana para elegir el archivo de la foto")
        #else
        PhotosPicker(selection: item, matching: .images, preferredItemEncoding: .current) {
            photoTileLabel(title: title, hint: hint, badge: badge, image: image)
                .overlay {
                    if loadingPhotos.contains(target) {
                        // Solo se ve si la foto aún se está bajando de iCloud.
                        BrandLoader(size: 28)
                            .transition(.opacity)
                    }
                }
        }
        .buttonStyle(.pressableCard(scale: 0.98))
        .disabled(loadingPhotos.contains(target))
        .accessibilityLabel(image == nil ? "\(title), \(hint), \(badge). Toca para elegir foto" : "\(title) elegida. Toca para cambiarla")
        .accessibilityHint("Abre tu fototeca para elegir la foto")
        #endif
    }

    /// Tarjeta de 28 sin borde, con la profundidad de las demás: cámara dorada, título y pista; o la foto.
    private func photoTileLabel(title: String, hint: String, badge: String, image: PlatformImage?) -> some View {
        ZStack {
            Color.clear.surface(Radius.hero)
            if let image {
                // La foto entra con un muelle suave (fundido y un leve acercamiento), sin saltos.
                Color.clear.overlay { Image(platformImage: image).resizable().scaledToFill() }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
                    .transition(.asymmetric(insertion: .opacity.combined(with: .scale(scale: 1.06)), removal: .opacity))
                    .id(ObjectIdentifier(image))
            } else {
                // Guía de encuadre (rediseño 12-2026): la silueta de la pose, tenue, y el texto abajo.
                Image("pose-front").renderingMode(.template)
                    .resizable().scaledToFit()
                    .foregroundStyle(Palette.foreground.opacity(0.09))
                    .padding(.top, 34).padding(.bottom, 64)
                    .accessibilityHidden(true)
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "camera").font(.system(size: 20, weight: .medium)).foregroundStyle(Palette.foreground)
                        .frame(width: 48, height: 48).background(Circle().fill(Color.black.opacity(0.75)))
                    Text(title).font(.apFootnote.weight(.semibold)).foregroundStyle(Palette.muted).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(14)
            }

            // Insignia arriba a la derecha, sin desplazar el centro. Sobre la foto, cristal oscuro y
            // texto claro; sin foto, la píldora gris del sistema (también en modo claro), como la web.
            VStack {
                HStack {
                    Spacer()
                    Text(badge)
                        .font(.apFootnote.weight(.semibold))
                        .foregroundStyle(badge == "Recomendada" ? Palette.gold : image != nil ? Color.white.opacity(0.8) : Palette.muted)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(image != nil ? Color.black.opacity(0.45) : Palette.secondary, in: RoundedRectangle(cornerRadius: Radius.chip, style: .continuous))
                }
                Spacer()
            }
            .padding(10)

            if image != nil {
                VStack {
                    Spacer()
                    // Sobre la foto, un fundido a negro y el texto en dorado, como «Subir foto» (rediseño 12-2026).
                    Text("Cambiar foto")
                        .font(.apFootnote.weight(.semibold))
                        .foregroundStyle(Palette.gold)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                }
            }
        }
        .frame(maxWidth: .infinity).frame(height: 300)
        .contentShape(RoundedRectangle(cornerRadius: Radius.hero, style: .continuous))
    }

    // MARK: Datos

    struct Biometrics { var height: Double?; var weight: Double?; var age: Int?; var gender: String? }

    /// Vuelve al formulario limpio: antes se quedaban las fotos/JPEG del scan anterior y el
    /// siguiente envío podía llevar una foto vieja que ya no se veía en pantalla.
    private func reset() {
        if !demo { Task { await freeScan.refresh(session.userIdString) } }
        result = nil
        error = nil
        warning = nil
        front = nil
        back = nil
        frontJPEG = nil
        backJPEG = nil
        frontItem = nil
        backItem = nil
    }

    private func loadBiometrics() async {
        guard let id = session.userId else { return }
        // La pestaña se recrea en cada visita: con caché no se repite la consulta ni se ve
        // «Tu objetivo» con el valor por defecto durante un instante.
        if let cached = ScanCache.shared.biometrics(userId: id) {
            bio = cached.bio
            goal = cached.goal
            bioLoaded = true
            return
        }
        struct O: Decodable { let height: Double?; let weight: Double?; let age: Double?; let goal: String?; let sex: String? }
        guard let o: O = try? await Backend.client.from("onboarding").select("height, weight, age, goal, sex")
            .eq("user_id", value: id).single().execute().value else { return }
        let value = Biometrics(height: o.height, weight: o.weight, age: o.age.map { Int($0) }, gender: o.sex)
        // Sin objetivo conocido se deja vacío y la tarjeta dice «Sin definir» (antes se inventaba).
        // Los del configurador y los de Ajustes, como `SCAN_GOAL_LABELS` en la web.
        let target = ScanFormat.goalLabels[o.goal ?? ""] ?? ""
        bio = value
        goal = target
        bioLoaded = true
        ScanCache.shared.store(bio: value, goal: target, userId: id)
    }

    /// Físicos objetivo del admin con foto pública (los mismos que la web).
    private func loadPresets() async {
        guard presets.isEmpty else { return }
        guard let rows: [GoalPreset] = try? await Backend.client.from("goal_physiques").select("id, name, image_url")
            .order("sort_order", ascending: true).execute().value else { return }
        presets = rows.filter { ($0.image_url ?? "").lowercased().hasPrefix("http") }
    }

    /// Foto elegida: se decodifica y se reduce fuera del hilo principal. Se pide en su formato original
    /// (`.current`): convertir el HEIC a JPEG antes de enseñarla era lo que tardaba.
    private func pick(_ item: PhotosPickerItem?, target: ImportTarget) async {
        // Mientras carga, la tarjeta lo dice (una foto grande de iCloud tarda) y, si eliges otra antes
        // de que termine, solo cuenta la última: nunca aparece una foto que ya no habías elegido.
        if item != nil { _ = withAnimation(.easeOut(duration: 0.2)) { loadingPhotos.insert(target) } }
        let picked = await Self.picked(item)
        let current: PhotosPickerItem? = target == .front ? frontItem : target == .back ? backItem : objectiveItem
        guard current == item else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.86)) {
            loadingPhotos.remove(target)
            show(picked, target: target, requested: item != nil)
        }
        if picked != nil { Haptics.selection() }
        // Se suelta la selección: así volver a elegir la misma foto (tras un error) también funciona.
        if picked == nil {
            switch target { case .front: frontItem = nil; case .back: backItem = nil; case .objective: objectiveItem = nil }
        }
    }

    /// Mac: archivo elegido en el Finder; se lee y se reduce fuera del hilo principal.
    private func pickFile(_ url: URL, target: ImportTarget) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let data = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: url) }.value
        let picked = await Self.prepared(data)
        show(picked, target: target, requested: true)
    }

    private func show(_ picked: PlatformImage?, target: ImportTarget, requested: Bool) {
        switch target {
        case .front:
            front = picked
            frontJPEG = nil
        case .back:
            back = picked
            backJPEG = nil
        case .objective:
            // Sin elegir nada (p. ej. al quitar el objetivo) no se toca la referencia elegida.
            guard requested else { return }
            objectiveImage = picked
            objectiveJPEG = nil
            if picked != nil { presetId = nil; objectiveURL = nil }
        }
        // No se deja la foto anterior en pantalla si la nueva no se pudo abrir.
        if requested, picked == nil { error = "No se pudo abrir esa foto. Prueba con otra." }
        else if requested { error = nil }
    }

    private static func picked(_ item: PhotosPickerItem?) async -> PlatformImage? {
        guard let item else { return nil }
        return await prepared(try? await item.loadTransferable(type: Data.self))
    }

    /// Solo se decodifica y se reduce: la foto se ve al momento y el JPEG se hace al analizar.
    private static func prepared(_ data: Data?) async -> PlatformImage? {
        guard let data else { return nil }
        return await Task.detached(priority: .userInitiated) { PlatformImage.downscaled(from: data, maxSide: 1600) }.value
    }

    private func analyze() async {
        guard let id = session.userId else { return }
        stage = .analyzing
        error = nil
        warning = nil
        notice = nil
        defer { stage = nil }

        // Si los datos de la ficha aún no habían llegado, el análisis saldría sin altura/peso/edad.
        if !bioLoaded { await loadBiometrics() }

        // El base64 de las fotos (ya reducidas) se prepara fuera del MainActor: eran varios MB.
        let photos = (front, back, objectiveImage)
        let known = (frontJPEG, backJPEG, objectiveJPEG)
        let (frontData, backData, objectiveData) = await Task.detached(priority: .userInitiated) {
            (known.0 ?? photos.0?.jpegData(), known.1 ?? photos.1?.jpegData(), known.2 ?? photos.2?.jpegData())
        }.value
        (frontJPEG, backJPEG, objectiveJPEG) = (frontData, backData, objectiveData)
        let (frontURL, backURL, ownObjective) = await Task.detached(priority: .userInitiated) { () -> (String?, String?, String?) in
            (frontData?.dataURL, backData?.dataURL, objectiveData?.dataURL)
        }.value
        // Objetivo: la foto propia o la URL pública de la referencia (como la web).
        let objective = ownObjective ?? objectiveURL?.absoluteString

        struct Body: Encodable {
            let currentImage: String?; let backImage: String?; let objectiveImage: String?
            let height_cm: Double?; let weight_kg: Double?; let age: Int?; let gender: String?
        }
        do {
            // JSON en bruto: se guarda entero en scan_history (antes se perdía el detalle de Plus
            // al volver a codificar solo los campos que pintaba la app).
            let body = Body(currentImage: frontURL, backImage: backURL, objectiveImage: objective,
                            height_cm: bio.height, weight_kg: bio.weight, age: bio.age, gender: bio.gender)
            // Cada intento tiene un tope de 75 s: la espera nunca se queda colgada.
            let call = { () async throws -> Data in
                try await withThrowingTaskGroup(of: Data.self) { group in
                    group.addTask {
                        try await Backend.client.functions.invoke("analyze-physique", options: FunctionInvokeOptions(body: body)) { data, _ in data }
                    }
                    group.addTask { try await Task.sleep(for: .seconds(75)); throw CancellationError() }
                    let first = try await group.next()!
                    group.cancelAll()
                    return first
                }
            }
            let started = Date()
            // El Scan nunca se queda en un error: si el servidor falla, se reintenta una vez y, si
            // sigue fallando, sale la estimación con tus datos (la misma que da el servidor sin IA).
            // Solo para la falta de conexión, que el usuario sí puede resolver.
            let raw: Data
            do { raw = try await call() } catch where !ScanFallback.isHardStop(error) {
                // Un fallo rápido se reintenta; uno lento (ya se esperó mucho) va directo a la estimación.
                if Date().timeIntervalSince(started) < 20 {
                    try? await Task.sleep(for: .seconds(2))
                    do { raw = try await call() } catch where !ScanFallback.isHardStop(error) {
                        raw = ScanFallback.estimate(bio)
                    }
                } else {
                    raw = ScanFallback.estimate(bio)
                }
            }
            let r = try JSONDecoder().decode(ScanResult.self, from: raw)
            let fullResult = try JSONDecoder().decode(AnyJSON.self, from: raw)
            // Paso real: la IA ya ha respondido; ahora se guarda en el historial.
            stage = .saving
            // Igual que la web: fotos al bucket privado y el resultado a scan_history.
            let stamp = Int(Date().timeIntervalSince1970 * 1000)
            // La misma foto no entra dos veces en el historial: la que ya está guardada se reconoce por su imagen.
            let knownFront = await PhotoPrint.match(photos.0, in: saved), knownBack = await PhotoPrint.match(photos.1, in: saved)
            let repeated = (photos.0 == nil || knownFront != nil) && (photos.1 == nil || knownBack != nil)
            if repeated, !(await completes(r, knownFront ?? knownBack)) {
                guard session.userId == id else { return }
                notice = "Esta foto ya estaba en tus escáneres: no se ha guardado otra vez."
                stage = .done
                if !reduceMotion { try? await Task.sleep(for: ScanLoading.revealDelay) }
                Haptics.success()
                result = r
                return
            }
            // Las dos subidas a la vez: antes eran dos esperas en serie antes de guardar el scan.
            async let frontPath = upload(knownFront == nil ? frontData : nil, suffix: "front", userId: id, stamp: stamp)
            async let backPath = upload(knownBack == nil ? backData : nil, suffix: "back", userId: id, stamp: stamp)
            let (newFront, newBack) = await (frontPath, backPath)
            let frontPhoto = newFront ?? ProgressPhotoViewer.storagePath(knownFront?.url), backPhoto = newBack ?? ProgressPhotoViewer.storagePath(knownBack?.url)
            struct Insert: Encodable {
                let user_id: UUID; let current_photo_url: String?; let back_photo_url: String?; let result: AnyJSON
                let attractiveness: Double?; let potential: Double?; let physique: Double?; let style: Double?
                let months_with_plan: Double?; let emailed_to: String?
            }
            // El guardado en el historial ya no se traga el error: si falla, se avisa.
            let insert = Insert(
                user_id: id, current_photo_url: frontPhoto, back_photo_url: backPhoto, result: fullResult,
                attractiveness: r.attractiveness, potential: r.potential, physique: r.physique, style: r.style,
                months_with_plan: r.months_with_plan, emailed_to: session.session?.user.email)
            var saved = false
            var scanId: String?
            do {
                let row: ScanRow = try await Backend.client.from("scan_history").insert(insert)
                    .select("id").single().execute().value
                scanId = row.id
                saved = true
            } catch {
                // Si el servidor no devuelve la fila (p. ej. política de lectura), se guarda igualmente
                // sin enlazar las fotos: perder el análisis entero sería peor.
                do {
                    try await Backend.client.from("scan_history").insert(insert).execute()
                    saved = true
                } catch {
                    saved = false
                }
            }
            // Se cambió de cuenta mientras analizaba: el resultado no es de la cuenta activa.
            guard session.userId == id else { return }

            // Como la web: las fotos del scan también se guardan en «Físico» (`progress_photos`).
            // Sin esto, tras hacer un scan la pestaña «Físico» seguía vacía para siempre.
            var photosSaved = true
            if saved {
                if let scanId {
                    struct PhotoRow: Encodable {
                        let user_id: UUID; let photo_url: String; let note: String
                        let taken_at: String; let scan_history_id: String
                    }
                    var rows: [PhotoRow] = []
                    if let frontPhoto = newFront {
                        rows.append(PhotoRow(user_id: id, photo_url: frontPhoto, note: "Scan · frente",
                                             taken_at: LocalDate.string(), scan_history_id: scanId))
                    }
                    if let backPhoto = newBack {
                        rows.append(PhotoRow(user_id: id, photo_url: backPhoto, note: "Scan · espalda",
                                             taken_at: LocalDate.string(), scan_history_id: scanId))
                    }
                    // Las que ya estaban pasan a enseñar este análisis, el más completo.
                    let old = [knownFront?.id, knownBack?.id].compactMap { $0 }
                    if !old.isEmpty {
                        _ = try? await Backend.client.from("progress_photos").update(["scan_history_id": scanId]).in("id", values: old).execute()
                        if rows.isEmpty { ProgressModel.invalidatePhotoCache(userId: id); onScanned?() }
                    }
                    if !rows.isEmpty {
                        do {
                            try await Backend.client.from("progress_photos").insert(rows).execute()
                            // «Físico» tiene las fotos en caché: se olvida para que las pida de nuevo.
                            ProgressModel.invalidatePhotoCache(userId: id)
                            onScanned?()
                        } catch {
                            photosSaved = false
                        }
                    }
                } else {
                    // Sin id no se pueden enlazar: si había fotos, no se han guardado en «Físico».
                    photosSaved = frontPhoto == nil && backPhoto == nil
                }
            }

            let photosLost = (frontData != nil && frontPhoto == nil) || (backData != nil && backPhoto == nil)
            warning = !saved
                ? "El análisis no se pudo guardar en tu historial."
                : ((!photosSaved || photosLost) ? "Las fotos no se pudieron guardar en tu historial." : nil)
            // Todos los pasos marcados: el último check se ve un instante antes del resultado.
            stage = .done
            if !reduceMotion { try? await Task.sleep(for: ScanLoading.revealDelay) }
            Haptics.success()
            result = r
        } catch {
            guard session.userId == id else { return }
            #if DEBUG
            // Deja el error real en Documents para leerlo desde el Mac.
            if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                var detail = String(describing: error)
                if case let FunctionsError.httpError(code, data) = error,
                   let body = String(data: data, encoding: .utf8) {
                    detail += " code=\(code) body=\(body)"
                }
                let line = "\(Date()) analyze: \(detail)\n  localized: \(error.localizedDescription)\n"
                let url = docs.appendingPathComponent("scan-error.log")
                if let data = line.data(using: .utf8) {
                    if let handle = try? FileHandle(forWritingTo: url) {
                        handle.seekToEndOfFile(); handle.write(data); try? handle.close()
                    } else {
                        try? data.write(to: url)
                    }
                }
            }
            #endif
            Haptics.error()
            // Mismos mensajes que la web. El motivo técnico del servidor nunca se enseña tal cual:
            // solo decide el aviso («Payment Required» es el proveedor de IA sin saldo).
            var status: Int?
            var serverMessage = ""
            if case let FunctionsError.httpError(code, data) = error {
                struct E: Decodable { let error: String? }
                status = code
                serverMessage = ((try? JSONDecoder().decode(E.self, from: data))?.error ?? "").lowercased()
            }
            if serverMessage == "scan_limit" {
                self.error = FreeScan.spent
                Task { await freeScan.refresh(session.userIdString) }
            } else if status == 429 || serverMessage.contains("too many") {
                self.error = "Has hecho muchos análisis seguidos. Espera un rato y vuelve a intentarlo."
            } else if serverMessage.contains("payment") {
                self.error = "El análisis con IA está pausado: el servicio no tiene saldo. Estamos en ello; inténtalo más tarde."
            } else if error is URLError {
                self.error = "Sin conexión. Comprueba tu internet e inténtalo de nuevo."
            } else {
                self.error = "No hemos podido analizar las fotos. Inténtalo de nuevo en unos segundos."
            }
        }
    }

    /// Una foto repetida solo se vuelve a guardar si este análisis trae el detalle que al guardado le faltaba.
    private func completes(_ new: ScanResult, _ known: ProgressModel.Photo?) async -> Bool {
        guard new.basic != true, new.estimated != true, let scan = known?.scanId else { return false }
        struct Row: Decodable { let result: ScanResult? }
        let rows: [Row]? = try? await Backend.client.from("scan_history").select("result").eq("id", value: scan).limit(1).execute().value
        guard let old = rows?.first?.result else { return false }
        return old.basic == true || old.estimated == true
    }

    /// Sube una foto (ya en JPEG y reducida) al bucket privado de progreso.
    private func upload(_ data: Data?, suffix: String, userId id: UUID, stamp: Int) async -> String? {
        guard let data else { return nil }
        let path = "\(id.uuidString.lowercased())/scan_\(stamp)_\(suffix).jpg"
        do {
            try await Backend.client.storage.from("progress-photos")
                .upload(path, data: data, options: FileOptions(contentType: "image/jpeg"))
            return path
        } catch { return nil }
    }

    /// Id de la fila recién insertada en `scan_history` (para enlazar las fotos del scan).
    private struct ScanRow: Decodable { let id: String }
}

/// La huella de una foto: 24 × 24 grises. Dos fotos son la misma si casi no se diferencian, aunque se hayan
/// vuelto a comprimir (`photoPrint.ts` en la web, mismos números).
enum PhotoPrint {
    static let side = 24
    static let tolerance = 3.0

    static func of(_ image: PlatformImage) -> [UInt8]? {
        guard let cg = image.keyerCGImage else { return nil }
        var pixels = [UInt8](repeating: 0, count: side * side)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? pixels : nil
    }

    static func same(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard a.count == b.count, !a.isEmpty else { return false }
        return Double(zip(a, b).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }) / Double(a.count) <= tolerance
    }

    /// La foto guardada que es la misma que esta. Mira las 40 últimas.
    @MainActor static func match(_ image: PlatformImage?, in saved: [ProgressModel.Photo]) async -> ProgressModel.Photo? {
        guard let image, let mine = of(image) else { return nil }
        for photo in saved.prefix(40) {
            guard let url = photo.url, let other = await ImageCache.shared.load(url, maxSide: 200), let print = of(other) else { continue }
            if same(mine, print) { return photo }
        }
        return nil
    }
}

/// Etiqueta con el icono en dorado (tarjetas de consejos).
struct TipIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.foregroundStyle(Palette.gold)
            configuration.title
        }
    }
}
