import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Copia de templates/ticket.html: mismo tamaño (320 pt), colores, letras y textos.
/// Siempre es blanco (es un documento), aunque la app esté en modo oscuro.
struct TicketVista: View {
    let d: CotizacionDetalle
    /// Logo del negocio ya descargado (ImageRenderer no espera a AsyncImage).
    var logo: UIImage?

    private var t: TicketInfo? { d.ticket }
    private var bn: Bool { t?.blancoYNegro ?? false }

    // Colores de la web (y su versión en blanco y negro)
    private var rosa: Color { bn ? Color(hex: 0x000000) : Color(hex: 0xFF6B81) }
    private var bordeRosa: Color { bn ? Color(hex: 0x333333) : Color(hex: 0xFF6B81) }
    private var turquesa: Color { bn ? Color(hex: 0x555555) : Color(hex: 0x2EC4B6) }
    private func color(_ hex: UInt32) -> Color { bn ? Color(hex: 0x333333) : Color(hex: hex) }

    var body: some View {
        VStack(spacing: 0) {
            marca.padding(.bottom, 15)
            tipoDocumento.padding(.bottom, 10)
            info
            tabla.padding(.bottom, 15)
            totales
            if let notas = t?.notas, !notas.isEmpty {
                VStack(spacing: 0) {
                    LineaPunteada(color: Color(hex: 0xCCCCCC), patron: [5, 3])
                    Text(notas)
                        .font(.nunito(12))
                        .foregroundStyle(Color(hex: 0x555555))
                        .multilineTextAlignment(.center)
                        .padding(.top, 10)
                }
                .padding(.top, 15)
            }
            pie.padding(.top, 20)
        }
        .padding(.vertical, 25)
        .padding(.horizontal, 20)
        .frame(width: 320)
        .background(.white, in: .rect(cornerRadius: 15))
        .overlay(
            RoundedRectangle(cornerRadius: 15)
                .strokeBorder(bordeRosa, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        )
        .environment(\.colorScheme, .light)
    }

    // MARK: Partes

    private var marca: some View {
        VStack(spacing: 0) {
            if let logo {
                Image(uiImage: logo)
                    .resizable().scaledToFill()
                    .frame(width: 60, height: 60)
                    .clipShape(.circle)
                    .padding(.bottom, 10)
                nombre(icono: "")
            } else {
                nombre(icono: t?.icono ?? "")
            }
            if let slogan = t?.slogan, !slogan.isEmpty {
                Text(slogan).font(.nunito(14.4, .bold)).foregroundStyle(turquesa)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Nunito es más angosta que SF Rounded: probamos en una línea y, si no cabe, más chica o en dos.
    private func nombre(icono: String) -> some View {
        let titulo = (t?.negocio ?? "Mi Negocio").uppercased()
        func texto(_ tam: CGFloat) -> Text {
            (icono.isEmpty ? Text("") : Text(icono + " ").font(.nunito(tam * 0.83)))
                + Text(titulo).font(.nunito(tam, .heavy))
        }
        return ViewThatFits(in: .horizontal) {
            texto(28.8).lineLimit(1).fixedSize()
            texto(25).lineLimit(1).fixedSize()
            texto(22).lineLimit(1).fixedSize()
            texto(25).multilineTextAlignment(.center)
        }
        .foregroundStyle(rosa)
    }

    private var tipoDocumento: some View {
        let (texto, fondo, letra): (String, Color, Color) = switch d.estado {
        case "cotizacion": ("COTIZACIÓN", Color(hex: 0x6C757D), .white)
        case "anticipo": ("ANTICIPO", Color(hex: 0xFFC107), Color(hex: 0x333333))
        case "pagado": ("RECIBO", Color(hex: 0x2EC4B6), .white)
        default: ("CANCELADA", Color(hex: 0x343A40), .white)
        }
        return Text(texto)
            .font(.nunito(16, .black))
            .foregroundStyle(bn ? .white : letra)
            .frame(maxWidth: .infinity)
            .padding(5)
            .background(bn ? Color(hex: 0x333333) : fondo, in: .rect(cornerRadius: 5))
    }

    private var info: some View {
        VStack(spacing: 2) {
            Text("Folio #\(String(format: "%04d", d.id))").fontWeight(.bold)
            Text((t?.fecha).flatMap { $0.isEmpty ? nil : $0 } ?? "Fecha no disponible")
            (Text("Cliente: ") + Text(d.cliente ?? "").fontWeight(.bold))
            if d.estado == "cotizacion", let vence = t?.vence, !vence.isEmpty {
                Text("Vence: \(vence)").fontWeight(.bold).foregroundStyle(color(0xDC3545))
            }
        }
        .font(.nunito(13.6))
        .foregroundStyle(Color(hex: 0x555555))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 10)
        .overlay(alignment: .bottom) {
            LineaPunteada(color: Color(hex: 0xEEEEEE), patron: [2, 3], grosor: 2)
        }
        .padding(.bottom, 15)
    }

    private var tabla: some View {
        VStack(spacing: 0) {
            HStack {
                Text("CANT.").frame(width: 42, alignment: .leading)
                Text("CONCEPTO").frame(maxWidth: .infinity, alignment: .leading)
                Text("TOTAL").frame(alignment: .trailing)
            }
            .font(.nunito(11.2, .heavy))
            .foregroundStyle(rosa)
            .padding(.bottom, 5)
            .overlay(alignment: .bottom) { Rectangle().fill(bordeRosa).frame(height: 2) }

            ForEach(Array(d.items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top) {
                    Text(Formato.cantidad((item.cantidad ?? 0).rounded(.towardZero)))
                        .fontWeight(.bold).foregroundStyle(Color(hex: 0x333333))
                        .frame(width: 42, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        if item.esCortesia {
                            Text("🎁 \(item.concepto)").fontWeight(.bold)
                            Text("CORTESÍA").font(.nunito(11.2, .heavy)).tracking(0.5).foregroundStyle(turquesa)
                        } else {
                            Text(item.concepto)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(Self.dinero(item.subtotal))
                        .fontWeight(item.esCortesia ? .bold : .regular)
                        .foregroundStyle(item.esCortesia ? turquesa : Color(hex: 0x212529))
                }
                .font(.nunito(13.6))
                .foregroundStyle(Color(hex: 0x212529))
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) { Rectangle().fill(Color(hex: 0xF9F9F9)).frame(height: 1) }
            }
        }
    }

    private var totales: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("Subtotal: \(Self.dinero(d.subtotal))").font(.nunito(13.6)).foregroundStyle(Color(hex: 0x777777))
            if (d.descuentoPorcentaje ?? 0) > 0 {
                Text("Desc (\(Formato.cantidad(d.descuentoPorcentaje ?? 0))%): -\(Self.dinero(d.descuentoMonto))")
                    .font(.nunito(13.6, .bold)).foregroundStyle(rosa)
            }
            if (d.envio ?? 0) > 0 {
                (Text(Image(systemName: "truck.box.fill")) + Text(" Envío: +\(Self.dinero(d.envio))"))
                    .font(.nunito(13.6, .bold)).foregroundStyle(color(0x6C757D))
            }
            if (d.impuestos ?? 0) > 0 {
                Text("\(t?.impuestoNombre ?? "Impuestos"): +\(Self.dinero(d.impuestos))")
                    .font(.nunito(13.6)).foregroundStyle(color(0x6C757D))
            }
            Text(Self.dinero(d.total)).font(.nunito(25.6, .black)).foregroundStyle(Color(hex: 0x333333))

            if d.estado != "pagado" && d.estado != "cancelada"
                && ((d.montoPagado ?? 0) > 0 || (d.saldoPendiente ?? 0) > 0) {
                VStack(alignment: .trailing, spacing: 2) {
                    if (d.montoPagado ?? 0) > 0 {
                        Text("Abonado: \(Self.dinero(d.montoPagado))").font(.nunito(16, .bold)).foregroundStyle(color(0x28A745))
                    }
                    if (d.saldoPendiente ?? 0) > 0 {
                        Text("Resta: \(Self.dinero(d.saldoPendiente))").font(.nunito(17.6, .black)).foregroundStyle(color(0xDC3545))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 5)
                .overlay(alignment: .top) { LineaPunteada(color: Color(hex: 0xCCCCCC), patron: [1, 2]) }
                .padding(.top, 10)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.top, 10)
        .overlay(alignment: .top) { LineaPunteada(color: Color(hex: 0xCCCCCC), patron: [5, 3], grosor: 2) }
        .padding(.top, 10)
    }

    private var pie: some View {
        VStack(spacing: 12) {
            Text(d.estado == "cotizacion" ? "Precios sujetos a cambio sin previo aviso." : "¡Gracias por tu compra!")
                .foregroundStyle(Color(hex: 0x888888))
            if let web = t?.website, !web.isEmpty {
                Text(web).fontWeight(.bold).foregroundStyle(turquesa)
            }
        }
        .font(.nunito(12))
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }

    /// Igual que la web: "$1234.50" (sin separador de miles).
    static func dinero(_ v: Double?) -> String { String(format: "$%.2f", v ?? 0) }
}

/// Línea horizontal punteada o con guiones (los border dashed/dotted de CSS).
struct LineaPunteada: View {
    var color: Color
    var patron: [CGFloat]
    var grosor: CGFloat = 1
    var body: some View {
        GeometryReader { geo in
            Path { p in
                p.move(to: CGPoint(x: 0, y: grosor / 2))
                p.addLine(to: CGPoint(x: geo.size.width, y: grosor / 2))
            }
            .stroke(color, style: StrokeStyle(lineWidth: grosor, dash: patron))
        }
        .frame(height: grosor)
    }
}

// MARK: - Imagen para compartir

/// PNG del ticket listo para WhatsApp, Mensajes, Fotos, AirDrop…
struct TicketImagen: Transferable {
    let png: Data
    let nombre: String

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .png) { imagen in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(imagen.nombre)
            try imagen.png.write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

extension TicketVista {
    /// Dibuja el ticket a 3x con el fondo gris de la web alrededor, como la "foto" que hace html2canvas.
    @MainActor
    func renderizar() -> UIImage? {
        let contenido = self
            .padding(16)
            .background(Color.white)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: contenido)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
