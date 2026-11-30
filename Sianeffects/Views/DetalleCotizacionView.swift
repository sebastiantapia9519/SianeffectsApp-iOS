import SwiftUI

/// Detalle de un folio con el estilo del ticket y las tarjetas del historial.
struct DetalleCotizacionView: View {
    @Environment(Sesion.self) private var sesion
    let id: Int

    @State private var detalle: CotizacionDetalle?
    @State private var error: String?

    var body: some View {
        ScrollView {
            if let detalle {
                contenido(detalle)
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
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Folio #\(id)")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await cargar() }
        .task { await cargar() }
    }

    private func contenido(_ d: CotizacionDetalle) -> some View {
        let anulada = d.estado == "cancelada"
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("#\(d.id)").font(.nunito(22, .heavy)).strikethrough(anulada)
                    Text(d.cliente ?? "Cliente General").font(.nunito(18, .heavy))
                    Text(Formato.fecha(d.fecha)).font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                }
                .foregroundStyle(Tema.texto)

                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Rotulo(texto: "Pago", icono: "creditcard.fill")
                        ChipPago(estado: d.estado)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if d.estado == "cotizacion", let vence = d.vence {
                        VStack(alignment: .leading, spacing: 6) {
                            Rotulo(texto: "Expira", icono: "clock.fill")
                            Text(Formato.fecha(vence)).font(.nunito(13, .bold)).foregroundStyle(Color(hex: 0xDC3545))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                .background(Tema.caja, in: .rect(cornerRadius: 12))
            }
            .tarjeta()

            VStack(spacing: 0) {
                HStack {
                    Text("CONCEPTO").frame(maxWidth: .infinity, alignment: .leading)
                    Text("CANT.").frame(width: 50)
                    Text("TOTAL").frame(width: 90, alignment: .trailing)
                }
                .font(.nunito(12, .heavy))
                .foregroundStyle(.white)
                .padding(14)
                .background(Tema.encabezadoCarrito)

                ForEach(Array(d.items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.concepto).font(.nunito(15, .bold))
                            Text(Formato.dinero(item.precioUnitario) + " c/u")
                                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text((item.cantidad ?? 0).formatted()).font(.nunito(15)).frame(width: 50)
                        Text(item.esCortesia ? "Cortesía" : Formato.dinero(item.subtotal))
                            .font(.nunito(15, .heavy)).frame(width: 90, alignment: .trailing)
                    }
                    .foregroundStyle(Tema.texto)
                    .padding(14)
                    Divider()
                }

                VStack(spacing: 10) {
                    fila("Subtotal:", Formato.dinero(d.subtotal))
                    if (d.descuentoMonto ?? 0) > 0 {
                        fila("Descuento:", "-" + Formato.dinero(d.descuentoMonto), color: Tema.verde)
                    }
                    if (d.envio ?? 0) > 0 { fila("Envío:", Formato.dinero(d.envio)) }
                    if (d.impuestos ?? 0) > 0 { fila("Impuestos:", "+" + Formato.dinero(d.impuestos)) }
                    HStack {
                        Text("Total:").font(.nunito(20, .heavy))
                        Spacer()
                        Text(Formato.dinero(d.total)).font(.nunito(30, .heavy))
                            .foregroundStyle(Tema.azul).strikethrough(anulada)
                    }
                    .padding(.vertical, 6)
                    if (d.montoPagado ?? 0) > 0 { fila("Pagado:", Formato.dinero(d.montoPagado), color: Tema.verde) }
                    if (d.saldoPendiente ?? 0) > 0.05 && !anulada {
                        HStack { Spacer(); ChipResta(monto: d.saldoPendiente ?? 0) }
                    }
                }
                .foregroundStyle(Tema.texto)
                .padding(16)
                .background(Tema.caja)
            }
            .background(Tema.tarjeta)
            .clipShape(.rect(cornerRadius: 10))
            .shadow(color: .black.opacity(0.06), radius: 10, y: 4)

            if let url = URL(string: d.ticketUrl) {
                ShareLink(
                    item: url,
                    message: Text("Hola \(d.cliente ?? ""), aquí está tu \(d.estado == "cotizacion" ? "cotización" : "ticket") #\(d.id):")
                ) {
                    Label("Compartir ticket", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(BotonPildora(fondo: Tema.turquesa))

                Link(destination: url) {
                    Label("Ver / Imprimir Ticket", systemImage: "printer.fill")
                }
                .buttonStyle(BotonContorno())
            }
        }
        .padding(14)
    }

    private func fila(_ etiqueta: String, _ valor: String, color: Color? = nil) -> some View {
        HStack {
            Text(etiqueta).font(.nunito(14, color == nil ? .regular : .heavy)).foregroundStyle(color ?? Tema.textoSuave)
            Spacer()
            Text(valor).font(.nunito(16, .heavy)).foregroundStyle(color ?? Tema.texto)
        }
    }

    private func cargar() async {
        do {
            detalle = try await APIClient.shared.get("cotizaciones/\(id)", token: sesion.token)
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}
