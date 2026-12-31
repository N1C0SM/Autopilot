import SwiftUI
import AVFoundation
import UniformTypeIdentifiers
import UserNotifications
#if os(iOS)
import UIKit
import AudioToolbox
#endif

/// Respuesta táctil del sistema. En el Mac no hace nada.
enum Haptics {
    static func tap() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }
    static func selection() {
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }
    /// Firma de Autopilot («Ritmo» 2-1-2): fuerte, suave, fuerte. Igual que `hapticSignature` en la web.
    static func signature() {
        #if os(iOS)
        let heavy = UIImpactFeedbackGenerator(style: .heavy), light = UIImpactFeedbackGenerator(style: .light)
        heavy.impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { light.impactOccurred() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { heavy.impactOccurred() }
        #endif
    }
    static func success() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }
    static func warning() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }
    static func error() {
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        #endif
    }
}

// MARK: - Final del descanso

/// El reproductor, entero en su propia cola: encender el audio, sonar y apagarlo puede tardar, y en el hilo de la pantalla daba un tirón.
private final class RestRinger: @unchecked Sendable {
    private let queue = DispatchQueue(label: "app.autopilotplan.audio", qos: .userInitiated)
    /// Solo se toca dentro de `queue`.
    private var player: AVAudioPlayer?

    func play(_ url: URL) {
        queue.async { [self] in
            player?.stop()
            guard let next = try? AVAudioPlayer(contentsOf: url) else { player = nil; return }
            #if os(iOS)
            try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers, .duckOthers])
            try? AVAudioSession.sharedInstance().setActive(true)
            #endif
            player = next
            next.play()
            queue.asyncAfter(deadline: .now() + next.duration + 0.2) { [self] in if player === next { finish() } }
        }
    }

    func stop() { queue.async { [self] in finish() } }

    private func finish() {
        guard player != nil else { return }
        player?.stop(); player = nil
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}

/// Lo que suena y vibra al acabar el descanso (`restAlarm.ts` en la web): se elige en Ajustes → Tu forma de entrenar.
/// Los sonidos son nuestros (`scripts/gen-rest-sounds.py`) y viven en `Library/Sounds`, donde también los toma el aviso
/// del sistema con la app cerrada.
@MainActor enum RestAlarm {
    static let sounds: [(id: String, title: String)] = [("campana", "Campana"), ("pitido", "Pitido"), ("silbato", "Silbato"), ("gong", "Gong"), ("subida", "Subida"),
                                                        ("boxeo", "Campana de boxeo"), ("ballena", "Ballena"), ("despertador", "Despertador"), ("campanadas", "Campanadas")]
    static let header = "Al acabar el descanso"
    static let footer = "Toca un sonido para oírlo. El tuyo puede ser cualquier canción que tengas como archivo: suenan los primeros 15 segundos."
    static let failed = "No se pudo usar ese archivo. Prueba con otro, en MP3 o M4A."
    static let soundKey = "rest-sound", vibrateKey = "rest-vibrate", ownNameKey = "rest-own-name"
    private static let ownFile = "rest-propio.caf"

    private static var folder: URL { FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Sounds", isDirectory: true) }
    static var ownName: String? {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent(ownFile).path) ? UserDefaults.standard.string(forKey: ownNameKey) ?? "Tu sonido" : nil
    }
    /// «ninguno», «propio» o uno de `sounds`.
    static var sound: String {
        let value = UserDefaults.standard.string(forKey: soundKey) ?? "campana"
        if value == "ninguno" || sounds.contains(where: { $0.id == value }) { return value }
        return value == "propio" && ownName != nil ? value : "campana"
    }
    static var vibrates: Bool { UserDefaults.standard.object(forKey: vibrateKey) as? Bool ?? true }

    /// El archivo de un sonido, copiado del catálogo la primera vez.
    private static func file(_ id: String) -> String? {
        if id == "propio" { return ownName == nil ? nil : ownFile }
        let name = "rest-\(id).wav", url = folder.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: url.path) { return name }
        guard let data = NSDataAsset(name: "rest-\(id)")?.data else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return (try? data.write(to: url)) == nil ? nil : name
    }

    /// El del aviso con la app cerrada. Sin sonido pero con vibración, un silencio: el iPhone solo vibra si el aviso «suena».
    static var notificationSound: UNNotificationSound? {
        let id = sound == "ninguno" ? (vibrates ? "silencio" : nil) : sound
        #if os(iOS)
        return id.flatMap(file).map { UNNotificationSound(named: UNNotificationSoundName($0)) }
        #else
        return id == nil || id == "silencio" ? nil : .default
        #endif
    }

    private static let ringer = RestRinger()
    private static var lastRing = Date.distantPast

    /// Se oye por encima de tu música, que baja un momento, y también con el iPhone en silencio, como un temporizador.
    static func play(_ id: String) {
        guard id != "ninguno", let name = file(id) else { ringer.stop(); return }
        ringer.play(folder.appendingPathComponent(name))
    }

    static func stop() { ringer.stop() }

    /// Se acabó el descanso, con la app abierta. Lo pueden decir la pantalla del entreno y el aviso: suena una vez.
    static func ring() {
        guard Date().timeIntervalSince(lastRing) > 4 else { return }
        lastRing = Date()
        play(sound)
        guard vibrates else { return }
        #if os(iOS)
        Task {
            for _ in 0..<3 { AudioServicesPlaySystemSound(kSystemSoundID_Vibrate); try? await Task.sleep(for: .milliseconds(600)) }
        }
        #endif
    }

    /// Tu canción: los primeros 15 segundos, guardados solo en este dispositivo.
    static func importOwn(_ source: URL) async -> Bool {
        let secured = source.startAccessingSecurityScopedResource()
        defer { if secured { source.stopAccessingSecurityScopedResource() } }
        let target = folder.appendingPathComponent(ownFile)
        let done = await Task.detached(priority: .userInitiated) { () -> Bool in
            do {
                let input = try AVAudioFile(forReading: source), format = input.processingFormat
                let frames = AVAudioFrameCount(min(Double(input.length), format.sampleRate * 15))
                guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return false }
                try input.read(into: buffer, frameCount: frames)
                // Se apaga en el último instante, sin corte.
                let fade = min(Int(buffer.frameLength), Int(format.sampleRate * 0.8)), start = Int(buffer.frameLength) - fade
                if let channels = buffer.floatChannelData, !format.isInterleaved {
                    for channel in 0..<Int(format.channelCount) { for i in 0..<fade { channels[channel][start + i] *= 1 - Float(i) / Float(fade) } }
                }
                try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: target)
                let output = try AVAudioFile(forWriting: target, settings: [
                    AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: format.sampleRate, AVNumberOfChannelsKey: format.channelCount,
                    AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false,
                ], commonFormat: format.commonFormat, interleaved: format.isInterleaved)
                try output.write(from: buffer)
                return true
            } catch { return false }
        }.value
        guard done else { return false }
        UserDefaults.standard.set(String(source.deletingPathExtension().lastPathComponent.prefix(60)), forKey: ownNameKey)
        UserDefaults.standard.set("propio", forKey: soundKey)
        return true
    }
}

/// Ajustes → Tu forma de entrenar: el sonido del final del descanso (`RestSoundSettings` en la web).
struct RestSoundRows: View {
    /// El logro que falta para un sonido: se oye, no se elige.
    var locked: (String) -> HabitRules.Achievement? = { _ in nil }
    @State private var sound = RestAlarm.sound
    @State private var vibrate = RestAlarm.vibrates
    @State private var own = RestAlarm.ownName
    @State private var choosing = false
    @State private var failed = false

    var body: some View {
        Group {
            row("ninguno", "Sin sonido")
            ForEach(RestAlarm.sounds, id: \.id) { row($0.id, $0.title) }
            if let own { row("propio", own) }
            Button { Haptics.selection(); choosing = true } label: {
                HStack { Text("Tu sonido").font(.apBody).foregroundStyle(Palette.foreground); Spacer(minLength: 12); Text("Elegir archivo").font(.apBody).foregroundStyle(Palette.muted) }
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fileImporter(isPresented: $choosing, allowedContentTypes: [.audio]) { result in
                guard case .success(let url) = result else { return }
                Task {
                    guard await RestAlarm.importOwn(url) else { failed = true; Haptics.error(); return }
                    own = RestAlarm.ownName; sound = "propio"
                    RestAlarm.play("propio")
                }
            }
            #if os(iOS)
            Toggle(isOn: Binding(get: { vibrate }, set: { vibrate = $0; UserDefaults.standard.set($0, forKey: RestAlarm.vibrateKey); Haptics.selection() })) { Text("Vibrar").font(.apBody) }
                .tint(Palette.gold).frame(minHeight: 44)
            #endif
        }
        .onDisappear { RestAlarm.stop() }
        .alert(RestAlarm.failed, isPresented: $failed) { Button("Entendido", role: .cancel) {} }
    }

    private func row(_ id: String, _ title: String) -> some View {
        let goal = sound == id ? nil : locked(id)
        return Button {
            Haptics.selection()
            guard goal == nil else { RestAlarm.play(id); return }
            sound = id
            UserDefaults.standard.set(id, forKey: RestAlarm.soundKey)
            RestAlarm.play(id)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.apBody).foregroundStyle(goal == nil ? Palette.foreground : Palette.muted).lineLimit(1)
                    if let goal { Text("Se gana con «\(goal.title)»").font(.apFootnote).foregroundStyle(Palette.muted) }
                }
                .padding(.vertical, goal == nil ? 0 : 8)
                Spacer(minLength: 12)
                if goal != nil { Image(systemName: "lock.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Palette.muted).accessibilityLabel("Bloqueado") }
                if sound == id { Image(systemName: "checkmark").font(.system(size: 16, weight: .semibold)).foregroundStyle(Palette.brandGold) }
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(sound == id ? .isSelected : [])
    }
}
