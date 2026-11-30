import SwiftUI
import UIKit

/// Ticket de un folio, igual que /ticket/<id> en la web, con botones para compartirlo como imagen.
struct DetalleCotizacionView: View {
    @Environment(Sesion.self) private var sesion
    let id: Int
    /// "Editar": carga el folio en el cotizador.
    var alEditar: ((CotizacionDetalle) -> Void)?
    /// Avisa al historial que algo cambió para recargar la lista.
    var alCambiar: (() -> Void)?

    @State private var detalle: CotizacionDetalle?
    @State private var aviso: String?
    @State private var logo: UIImage?
    @State private var imagen: UIImage?
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let detalle {
                VStack(spacing: 20) {
                    TicketVista(d: detalle, logo: logo)
                        .compositingGroup()
                        .shadow(color: .black.opacity(0.1), radius: 12, y: 10)
                    botones(detalle)
                    AccionesFolio(d: detalle, alCambiar: { texto in
                        Task {
                            await cargar()
                            mostrar(texto)
                            alCambiar?()
                        }
                    }, alEditar: alEditar)
                    .padding(.top, 6)
                }
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            } else if let error {
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(.system(size: 34)).foregroundStyle(Tema.textoSuave)
                    Text("No se pudo cargar").font(.nunito(16, .bold))
                    Text(error).font(.nunito(13)).foregroundStyle(Tema.textoSuave).multilineTextAlignment(.center)
                    Button("Reintentar") { Task { await cargar() } }
                        .font(.nunito(14, .bold)).foregroundStyle(Tema.rosa)
                }
                .tarjeta(relleno: 28)
                .padding(14)
            } else {
                ProgressView().padding(.top, 80)
            }
        }
        .background(Color(claro: 0xE0E0E0, oscuro: 0x0F172A).ignoresSafeArea())
        .navigationTitle(titulo)
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if let aviso {
                Label(aviso, systemImage: "checkmark.circle.fill")
                    .font(.nunito(14, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Tema.verde, in: .capsule)
                    .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .refreshable { await cargar() }
        .task { await cargar() }
    }

    private var titulo: String {
        let tipo = detalle?.estado == "cotizacion" ? "Cotización" : "Ticket"
        return "\(tipo) #\(String(format: "%04d", id))"
    }

    @ViewBuilder
    private func botones(_ d: CotizacionDetalle) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 15) {
                if let imagen, let png = imagen.pngData() {
                    ShareLink(
                        item: TicketImagen(png: png, nombre: "Ticket_\(String(format: "%04d", d.id)).png"),
                        preview: SharePreview(titulo, image: Image(uiImage: imagen))
                    ) {
                        Label("Compartir", systemImage: "square.and.arrow.up")
                            .font(.nunito(16, .heavy))
                            .foregroundStyle(.white)
                            .padding(.vertical, 15).padding(.horizontal, 25)
                            .background(
                                LinearGradient(colors: [Tema.rosa, Tema.rosaBoton], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: .capsule
                            )
                            .shadow(color: .black.opacity(0.2), radius: 7, y: 5)
                    }
                } else {
                    ProgressView().frame(height: 50)
                }

                Button { imprimir() } label: {
                    Image(systemName: "printer.fill")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 52, height: 52)
                        .background(Color(hex: 0x333333), in: .circle)
                        .shadow(color: .black.opacity(0.2), radius: 7, y: 5)
                }
                .accessibilityLabel("Imprimir")
                .disabled(imagen == nil)
            }

            if let url = URL(string: d.ticketUrl) {
                ShareLink(
                    item: url,
                    message: Text("Hola \(d.cliente ?? ""), aquí está tu \(d.estado == "cotizacion" ? "cotización" : "ticket") #\(d.id):")
                ) {
                    Label("Enviar como link", systemImage: "link")
                        .font(.nunito(14, .bold))
                        .foregroundStyle(Tema.textoSuave)
                }
            }
        }
    }

    private func mostrar(_ texto: String) {
        withAnimation(.snappy) { aviso = texto }
        Task {
            try? await Task.sleep(for: .seconds(3.5))
            withAnimation(.snappy) { if aviso == texto { aviso = nil } }
        }
    }

    private func imprimir() {
        guard let imagen else { return }
        let info = UIPrintInfo.printInfo()
        info.outputType = .photo
        info.jobName = titulo
        let control = UIPrintInteractionController.shared
        control.printInfo = info
        control.printingItem = imagen
        control.present(animated: true)
    }

    private func cargar() async {
        do {
            let d: CotizacionDetalle = try await APIClient.shared.get("cotizaciones/\(id)", token: sesion.token)
            if let texto = d.ticket?.logoUrl, !texto.isEmpty, let url = URL(string: texto),
               let (datos, _) = try? await URLSession.shared.data(from: url) {
                logo = UIImage(data: datos)
            }
            detalle = d
            error = nil
            imagen = TicketVista(d: d, logo: logo).renderizar()
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}
