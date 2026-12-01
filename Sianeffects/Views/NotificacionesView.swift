import SwiftUI

/// La campanita: mismos avisos que el menú de notificaciones de la web.
struct NotificacionesView: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var abrirURL
    @State private var cargando = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    if sesion.notificaciones.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "bell.slash").font(.system(size: 34))
                                .foregroundStyle(Tema.textoSuave.opacity(0.6))
                            Text("Sin novedades por ahora").font(.nunito(16, .bold)).foregroundStyle(Tema.texto)
                            Text("Aquí te avisamos del stock bajo, cuando tu plan esté por vencer y de las novedades de Sianeffects.")
                                .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                                .multilineTextAlignment(.center)
                        }
                        .padding(.vertical, 40)
                        .padding(.horizontal, 20)
                    } else {
                        ForEach(sesion.notificaciones) { aviso in
                            fila(aviso)
                        }
                    }
                    if let error {
                        Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    }
                }
                .padding(14)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle("Notificaciones")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
            .refreshable { await sesion.cargarNotificaciones(forzar: true) }
            .task { await sesion.cargarNotificaciones(forzar: true) }
        }
    }

    private func fila(_ a: Notificacion) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icono(a))
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(color(a.nivel))
                .frame(width: 36, height: 36)
                .background(color(a.nivel).opacity(0.14), in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(a.titulo).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                if !a.mensaje.isEmpty {
                    Text(a.mensaje).font(.nunito(14)).foregroundStyle(Tema.textoSuave)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let accion = textoAccion(a) {
                    Text(accion).font(.nunito(13, .heavy)).foregroundStyle(Tema.rosa).padding(.top, 2)
                }
            }
            Spacer(minLength: 0)
            if a.cerrable {
                Button {
                    Task { await cerrar(a) }
                } label: {
                    Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Tema.textoSuave)
                        .frame(width: 30, height: 30)
                        .background(Tema.caja, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quitar aviso")
            }
        }
        .tarjeta(relleno: 14)
        .contentShape(.rect)
        .onTapGesture { abrir(a) }
        .animation(.snappy, value: sesion.notificaciones)
    }

    private func icono(_ a: Notificacion) -> String {
        switch a.tipo {
        case "stock": return "shippingbox.fill"
        case "plan": return "clock.fill"
        case "anuncio" where a.red == nil: return "megaphone.fill"
        default:
            switch a.red {
            case "whatsapp": return "message.fill"
            case "instagram", "tiktok", "youtube": return "play.rectangle.fill"
            case "facebook": return "person.2.fill"
            case "enlace": return "arrow.up.right.square.fill"
            default: return "bell.fill"
            }
        }
    }

    private func color(_ nivel: String) -> Color {
        switch nivel {
        case "danger": Color(hex: 0xDC3545)
        case "warning": Tema.ambar
        case "success": Tema.verde
        default: Tema.azul
        }
    }

    private func textoAccion(_ a: Notificacion) -> String? {
        switch a.destino {
        case "inventario": return "Ver inventario"
        case "cuenta": return "Ver mi plan"
        default: break
        }
        guard destinoURL(a) != nil else { return nil }
        switch a.red {
        case "instagram": return "Abrir Instagram"
        case "tiktok": return "Abrir TikTok"
        case "youtube": return "Ver en YouTube"
        case "facebook": return "Abrir Facebook"
        case "whatsapp": return "Abrir WhatsApp"
        default: return "Abrir enlace"
        }
    }

    /// Enlaces completos se abren tal cual; los de la web ("/algo") se abren en sianeffects.com.
    private func destinoURL(_ a: Notificacion) -> URL? {
        guard let s = a.url?.trimmingCharacters(in: .whitespaces), !s.isEmpty, s != "#" else { return nil }
        if s.hasPrefix("http://") || s.hasPrefix("https://") { return URL(string: s) }
        if s.hasPrefix("/") { return APIClient.shared.web(String(s.dropFirst())) }
        return nil
    }

    private func abrir(_ a: Notificacion) {
        switch a.destino {
        case "inventario":
            sesion.irAPestana = .inventario
            dismiss()
        case "cuenta":
            sesion.irAPestana = .cuenta
            dismiss()
        default:
            if let url = destinoURL(a) { abrirURL(url) }
        }
    }

    private func cerrar(_ a: Notificacion) async {
        error = nil
        do {
            try await sesion.cerrarNotificacion(a)
        } catch {
            sesion.manejar(error)
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }
}
