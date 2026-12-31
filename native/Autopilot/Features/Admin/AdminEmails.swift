import SwiftUI
import WebKit
import Supabase

/// Emails, calcado de `EmailTemplatesEditor.tsx`: plantilla, personalización activa, asunto, variables,
/// HTML y vista previa. Guarda en `email_template_overrides`; el diseño por defecto llega de `render-email-template`.
struct AdminEmailsView: View {
    private static let templates: [(name: String, label: String, placeholders: [String])] = [
        ("scan-diagnosis", "Resultado del escáner", ["name", "headline", "summary", "monthsWithPlan", "monthsWithoutPlan", "SCAN_IMAGE_URL", "cardImageUrl", "photoUrl", "reportUrl"]),
        ("mini-plan", "Plan gratis", ["insight", "mistake", "action", "ctaUrl"]),
        ("payment-reminder", "Recordatorio de pago", ["name", "customMessage", "checkoutUrl"]),
        ("renewal-no-answer", "Renovación sin respuesta", ["name", "cycleEndDate", "manageUrl"]),
    ]

    @State private var selected = "scan-diagnosis"
    @State private var subject = ""
    @State private var html = ""
    @State private var enabled = true
    @State private var hasOverride = false
    @State private var loading = true
    @State private var failed = false
    @State private var saving = false
    @State private var showPreview = false
    @State private var confirmReset = false
    @State private var confirmDefault = false
    @State private var toast: String?

    private var current: (name: String, label: String, placeholders: [String]) { Self.templates.first { $0.name == selected } ?? Self.templates[0] }

    var body: some View {
        ScrollView {
            if loading {
                AdminLoadingView(message: "Cargando la plantilla de email")
            } else if failed {
                AdminErrorCard(message: "No se pudo cargar la plantilla. Comprueba la conexión y vuelve a intentarlo.") {
                    Task { await load() }
                }
                .padding(20)
            } else {
                VStack(alignment: .leading, spacing: 24) {
                    AdminPaneHeader("Personaliza el asunto y el HTML de cada email transaccional. Si está desactivado, se usa el diseño por defecto.")
                    AdminRows {
                        HStack(spacing: 12) {
                            Text("Plantilla").font(.apBody).lineLimit(1)
                            Spacer(minLength: 12)
                            Picker("Plantilla", selection: $selected) {
                                ForEach(Self.templates, id: \.name) { Text($0.label).tag($0.name) }
                            }
                            .labelsHidden().pickerStyle(.menu).tint(Palette.gold)
                            .accessibilityLabel("Plantilla de email")
                        }
                        .rowStyle(first: true)
                    }

                    AdminRows {
                        Toggle(isOn: $enabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Personalización activa").font(.apBody)
                                Text(hasOverride ? "Estás usando una versión personalizada" : "Sin personalizar (se usa el diseño por defecto)")
                                    .font(.apFootnote).foregroundStyle(Palette.muted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .tint(Palette.gold).padding(.vertical, 10).rowStyle(first: true)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Asunto").font(.apFootnote).foregroundStyle(Palette.muted)
                        PillField(label: "Asunto del email", text: $subject)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Variables").font(.apFootnote).foregroundStyle(Palette.muted)
                        // En una sola fila que se desliza hasta el borde de la pantalla.
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(current.placeholders, id: \.self) { p in
                                    AdminChip(title: "{{\(p)}}", monospaced: true) {
                                        html += "{{\(p)}}"; Haptics.tap()
                                    }
                                    .fixedSize()
                                    .accessibilityLabel("Insertar la variable \(p)")
                                }
                            }
                        }
                        .scrollIndicators(.hidden).contentMargins(.horizontal, 20, for: .scrollContent).padding(.horizontal, -20)
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("HTML").font(.apFootnote).foregroundStyle(Palette.muted)
                        TextEditor(text: $html)
                            .font(.inter(.caption, design: .monospaced))
                            .adminEditorBox(minHeight: 360)
                            .accessibilityLabel("HTML del email")
                    }
                    AdminRows {
                        actionRow("Previsualizar", systemImage: "eye", first: true) { showPreview = true }
                        actionRow("Cargar HTML por defecto", systemImage: "arrow.down.doc") { confirmDefault = true }
                        if hasOverride { actionRow("Restaurar por defecto", systemImage: "arrow.counterclockwise", destructive: true) { confirmReset = true } }
                    }
                    Button { Task { await save() } } label: { if saving { BrandLoader().tint(.black) } else { Text("Guardar") } }
                        .buttonStyle(.pill).frame(maxWidth: 320).disabled(saving)
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .screenBackground()
        .overlay(alignment: .top) { ToastView(text: toast) }
        .task(id: selected) { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $showPreview) {
            NavigationStack {
                HTMLView(html: html).navigationTitle(subject)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") { showPreview = false } } }
            }
            .frame(minWidth: 640, minHeight: 720)
        }
        .confirmationDialog("¿Restaurar la plantilla por defecto?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Restaurar", role: .destructive) { Task { await reset() } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Se borrará tu personalización.") }
        .confirmationDialog("¿Cargar el HTML por defecto?", isPresented: $confirmDefault, titleVisibility: .visible) {
            Button("Cargar") { Task { await loadDefault() } }
            Button("Cancelar", role: .cancel) {}
        } message: { Text("Se sobrescribirá lo que tengas escrito en el editor. No se guardará hasta que pulses Guardar.") }
    }

    private func actionRow(_ title: String, systemImage: String, destructive: Bool = false, first: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label {
                Text(title).font(.apBody).lineLimit(1).minimumScaleFactor(0.85)
            } icon: {
                Image(systemName: systemImage).font(.inter(.footnote).weight(.semibold))
            }
            .foregroundStyle(destructive ? Palette.destructive : Palette.gold)
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain).rowStyle(first: first)
    }

    private struct Rendered: Decodable { let subject: String?; let html: String? }

    private func load() async {
        loading = true; defer { loading = false }
        struct O: Decodable { let subject: String; let html: String; let enabled: Bool }
        do {
            let rows: [O] = try await Backend.client.from("email_template_overrides")
                .select("subject, html, enabled").eq("template_name", value: selected).limit(1).execute().value
            if let o = rows.first {
                subject = o.subject; html = o.html; enabled = o.enabled; hasOverride = true
                failed = false
            } else if let d: Rendered = try? await Backend.client.functions.invoke("render-email-template", options: FunctionInvokeOptions(body: ["templateName": selected])) {
                subject = d.subject ?? ""; html = d.html ?? ""; enabled = true; hasOverride = false
                failed = false
            } else {
                failed = true
            }
        } catch {
            failed = true
        }
    }

    private func loadDefault() async {
        if let d: Rendered = try? await Backend.client.functions.invoke("render-email-template", options: FunctionInvokeOptions(body: ["templateName": selected])) {
            subject = d.subject ?? ""; html = d.html ?? ""; show("HTML por defecto cargado")
        } else { show("Error al cargar el HTML por defecto") }
    }

    private func save() async {
        guard !subject.trimmingCharacters(in: .whitespaces).isEmpty, !html.trimmingCharacters(in: .whitespaces).isEmpty else { show("Asunto y HTML son obligatorios"); return }
        saving = true; defer { saving = false }
        struct U: Encodable { let template_name: String; let subject: String; let html: String; let enabled: Bool }
        do {
            try await Backend.client.from("email_template_overrides")
                .upsert(U(template_name: selected, subject: subject.trimmingCharacters(in: .whitespaces), html: html, enabled: enabled), onConflict: "template_name").execute()
            hasOverride = true; Haptics.success(); show("Plantilla guardada")
        } catch { Haptics.error(); show("No se pudo guardar") }
    }

    private func reset() async {
        do {
            try await Backend.client.from("email_template_overrides").delete().eq("template_name", value: selected).execute()
            show("Restaurada"); await load()
        } catch { show("Error al restaurar") }
    }

    private func show(_ t: String) { toast = t; Task { try? await Task.sleep(for: .seconds(2.5)); toast = nil } }
}

/// Muestra HTML (vista previa de emails).
struct HTMLView {
    let html: String
}

#if os(iOS)
extension HTMLView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { WKWebView() }
    func updateUIView(_ view: WKWebView, context: Context) { view.loadHTMLString(html, baseURL: nil) }
}
#else
extension HTMLView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { WKWebView() }
    func updateNSView(_ view: WKWebView, context: Context) { view.loadHTMLString(html, baseURL: nil) }
}
#endif
