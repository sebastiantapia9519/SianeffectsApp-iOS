import SwiftUI
import CoreImage.CIFilterBuiltins

/// "Generador de QR" de la web (Configuración → Herramientas): links o texto, con diseño PRO opcional.
/// Se genera en el iPhone, sin internet.
struct QRView: View {

    @State private var texto = ""
    @State private var disenoPro = false
    @State private var estilo = EstiloQR()
    @State private var aviso: String?

    private var matriz: [[Bool]]? { MatrizQR.generar(texto) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Enlace o texto").etiquetaCampo()
                    TextField("Ej. https://tu-enlace.com o texto", text: $texto, axis: .vertical)
                        .lineLimit(1...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.nunito(16)).padding(12).campo()
                    HStack(spacing: 8) {
                        // Botón de pegar de Apple: no muestra el aviso de "permitir pegar"
                        PasteButton(payloadType: String.self) { textos in
                            if let s = textos.first { texto = s }
                        }
                        .buttonBorderShape(.capsule)
                        .labelStyle(.titleAndIcon)
                        .tint(Tema.rosa)
                        if !texto.isEmpty {
                            atajo("Borrar", "xmark.circle") { texto = "" }
                        }
                    }
                }

                Toggle(isOn: $disenoPro.animation(.snappy)) {
                    Label("Diseño PRO", systemImage: "star.fill").font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                }
                .tint(Tema.rosa)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Tema.tarjeta, in: .rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1))

                if disenoPro { opcionesPro }

                vista
                    .frame(maxWidth: .infinity)
                    .padding(16)
                    .background(Tema.caja, in: .rect(cornerRadius: 16))

                if matriz != nil {
                    Button { compartir() } label: {
                        Label("Compartir o guardar", systemImage: "square.and.arrow.up")
                    }
                    .buttonStyle(BotonPildora(fondo: Tema.rosa))
                }
            }
            .padding(16)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .onChange(of: disenoPro) { _, pro in
            // Al prender "Diseño PRO" arranca con la caja con texto, como la web
            if pro && estilo.marco == nil { estilo.marco = .textoAbajo }
        }
        .navigationTitle("Generador de QR")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var vista: some View {
        if let matriz {
            TarjetaQR(matriz: matriz, estilo: disenoPro ? estilo : EstiloQR())
                .frame(maxWidth: 280)
                .shadow(color: .black.opacity(0.1), radius: 12, y: 6)
        } else {
            VStack(spacing: 8) {
                Image(systemName: "qrcode").font(.system(size: 48)).foregroundStyle(Tema.textoSuave.opacity(0.5))
                Text(texto.isEmpty ? "Escribe un enlace o texto para crear tu QR." : "Ese texto es demasiado largo para un QR.")
                    .font(.nunito(13)).foregroundStyle(Tema.textoSuave).multilineTextAlignment(.center)
            }
            .frame(minHeight: 240)
        }
    }

    private var opcionesPro: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ColorPicker("Color QR", selection: $estilo.color, supportsOpacity: false)
                ColorPicker("Fondo", selection: $estilo.fondo, supportsOpacity: false)
            }
            .font(.nunito(14, .bold))
            Picker("Marco", selection: Binding(get: { estilo.marco ?? .textoAbajo }, set: { estilo.marco = $0 })) {
                Text("Caja con texto").tag(EstiloQR.Marco.textoAbajo)
                Text("Borde simple").tag(EstiloQR.Marco.borde)
            }
            .pickerStyle(.segmented)
            HStack(spacing: 12) {
                if estilo.marco == .textoAbajo {
                    TextField("SCAN ME", text: $estilo.textoMarco)
                        .font(.nunito(15, .bold)).padding(10).campo()
                        .onChange(of: estilo.textoMarco) { _, n in
                            if n.count > 15 { estilo.textoMarco = String(n.prefix(15)) }
                        }
                }
                ColorPicker("Color del marco", selection: $estilo.colorMarco, supportsOpacity: false)
                    .font(.nunito(14, .bold))
            }
            Text("Estilo del patrón").font(.nunito(13, .heavy)).foregroundStyle(Tema.rosa)
            selector("Cuerpo", $estilo.cuerpo, EstiloQR.Cuerpo.allCases)
            selector("Marco del ojo", $estilo.ojo, EstiloQR.Ojo.allCases)
            selector("Ojo interno", $estilo.centro, EstiloQR.Centro.allCases)
        }
        .padding(14)
        .background(Tema.tarjeta, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1))
    }

    private func selector<T: Hashable & Identifiable & CustomStringConvertible>(
        _ titulo: String, _ valor: Binding<T>, _ opciones: [T]) -> some View {
        HStack {
            Text(titulo).font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
            Spacer()
            Picker(titulo, selection: valor) {
                ForEach(opciones) { Text($0.description).tag($0) }
            }
            .tint(Tema.rosa)
        }
    }

    private func atajo(_ titulo: String, _ icono: String, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Label(titulo, systemImage: icono).font(.nunito(13, .bold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Tema.tarjeta, in: .capsule)
                .overlay(Capsule().stroke(Tema.borde, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Tema.texto)
    }

    @MainActor
    private func compartir() {
        guard let matriz else { return }
        let contenido = TarjetaQR(matriz: matriz, estilo: disenoPro ? estilo : EstiloQR())
            .frame(width: 320)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: contenido)
        renderer.scale = 3
        guard let crudo = renderer.uiImage else { return }
        // sRGB de 8 bits para que WhatsApp y Fotos lo muestren bien
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = crudo.scale
        formato.preferredRange = .standard
        let imagen = UIGraphicsImageRenderer(size: crudo.size, format: formato).image { _ in
            crudo.draw(at: .zero)
        }
        CompartirTicket.presentar(imagen, titulo: "Código QR")
    }
}

// MARK: - Estilo

struct EstiloQR: Equatable {
    enum Marco: Hashable { case textoAbajo, borde }

    enum Cuerpo: String, CaseIterable, Identifiable, CustomStringConvertible {
        case cuadrados, puntos, redondeados, elegante
        var id: String { rawValue }
        var description: String {
            switch self {
            case .cuadrados: "Cuadrados"
            case .puntos: "Puntos"
            case .redondeados: "Redondeados"
            case .elegante: "Elegante"
            }
        }
    }

    enum Ojo: String, CaseIterable, Identifiable, CustomStringConvertible {
        case cuadrado, curvo, punto
        var id: String { rawValue }
        var description: String {
            switch self {
            case .cuadrado: "Cuadrado"
            case .curvo: "Curvo"
            case .punto: "Punto"
            }
        }
    }

    enum Centro: String, CaseIterable, Identifiable, CustomStringConvertible {
        case cuadrado, punto
        var id: String { rawValue }
        var description: String { self == .cuadrado ? "Cuadrado" : "Punto" }
    }

    var color = Color(hex: 0x111827)
    var fondo = Color.white
    var marco: Marco? = nil            // nil = QR básico, sin marco
    var textoMarco = "SCAN ME"
    var colorMarco = Color(hex: 0xFF4A5A)
    var cuerpo = Cuerpo.cuadrados
    var ojo = Ojo.cuadrado
    var centro = Centro.cuadrado

    init() {}
}

// MARK: - Matriz

enum MatrizQR {
    /// Módulos del QR (true = oscuro), con corrección de errores media.
    static func generar(_ texto: String) -> [[Bool]]? {
        let t = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, let datos = t.data(using: .utf8) else { return nil }
        let filtro = CIFilter.qrCodeGenerator()
        filtro.message = datos
        filtro.correctionLevel = "Q"
        guard let salida = filtro.outputImage else { return nil }
        let ctx = CIContext()
        let ancho = Int(salida.extent.width), alto = Int(salida.extent.height)
        guard ancho > 0, let cg = ctx.createCGImage(salida, from: salida.extent) else { return nil }
        var pixeles = [UInt8](repeating: 0, count: ancho * alto)
        guard let bitmap = CGContext(data: &pixeles, width: ancho, height: alto, bitsPerComponent: 8,
                                     bytesPerRow: ancho, space: CGColorSpaceCreateDeviceGray(),
                                     bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        bitmap.draw(cg, in: CGRect(x: 0, y: 0, width: ancho, height: alto))
        // CoreImage deja 1 módulo de margen alrededor; se quita
        let filas = (0..<alto).map { y in (0..<ancho).map { x in pixeles[y * ancho + x] < 128 } }
        let recorte = filas.dropFirst().dropLast().map { Array($0.dropFirst().dropLast()) }
        return recorte.isEmpty ? nil : recorte
    }
}

// MARK: - Dibujo

struct TarjetaQR: View {
    let matriz: [[Bool]]
    let estilo: EstiloQR

    var body: some View {
        let marco = estilo.marco
        VStack(spacing: 0) {
            DibujoQR(matriz: matriz, estilo: estilo)
                .aspectRatio(1, contentMode: .fit)
                .padding(18)
                .background(estilo.fondo)
            if marco == .textoAbajo {
                Text(estilo.textoMarco.isEmpty ? " " : estilo.textoMarco.uppercased())
                    .font(.system(size: 22, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(estilo.colorMarco)
            }
        }
        .clipShape(.rect(cornerRadius: marco == nil ? 12 : 18))
        .overlay {
            if marco != nil {
                RoundedRectangle(cornerRadius: 18).stroke(estilo.colorMarco, lineWidth: 8)
            }
        }
        .padding(marco != nil ? 4 : 0)
    }
}

struct DibujoQR: View {
    let matriz: [[Bool]]
    let estilo: EstiloQR

    var body: some View {
        Canvas { ctx, tam in
            let n = matriz.count
            guard n > 0 else { return }
            let m = min(tam.width, tam.height) / CGFloat(n)
            let tinta = GraphicsContext.Shading.color(estilo.color)

            func esOjo(_ f: Int, _ c: Int) -> Bool {
                (f < 7 && c < 7) || (f < 7 && c >= n - 7) || (f >= n - 7 && c < 7)
            }
            func oscuro(_ f: Int, _ c: Int) -> Bool {
                f >= 0 && c >= 0 && f < n && c < n && matriz[f][c] && !esOjo(f, c)
            }

            // Cuerpo
            for f in 0..<n {
                for c in 0..<n where oscuro(f, c) {
                    let r = CGRect(x: CGFloat(c) * m, y: CGFloat(f) * m, width: m, height: m)
                    switch estilo.cuerpo {
                    case .cuadrados:
                        ctx.fill(Path(r.insetBy(dx: -0.25, dy: -0.25)), with: tinta)
                    case .puntos:
                        ctx.fill(Path(ellipseIn: r.insetBy(dx: m * 0.08, dy: m * 0.08)), with: tinta)
                    case .redondeados:
                        ctx.fill(Path(roundedRect: r.insetBy(dx: 0.2, dy: 0.2), cornerRadius: m * 0.35), with: tinta)
                    case .elegante:
                        // Esquinas redondeadas solo donde no hay vecino: se ve como trazo continuo
                        let arriba = oscuro(f - 1, c), abajo = oscuro(f + 1, c)
                        let izq = oscuro(f, c - 1), der = oscuro(f, c + 1)
                        let radio = m * 0.5
                        let forma = UnevenRoundedRectangle(
                            topLeadingRadius: (arriba || izq) ? 0 : radio,
                            bottomLeadingRadius: (abajo || izq) ? 0 : radio,
                            bottomTrailingRadius: (abajo || der) ? 0 : radio,
                            topTrailingRadius: (arriba || der) ? 0 : radio)
                        ctx.fill(forma.path(in: r.insetBy(dx: -0.2, dy: -0.2)), with: tinta)
                    }
                }
            }

            // Ojos (los tres cuadros de las esquinas)
            for (f0, c0) in [(0, 0), (0, n - 7), (n - 7, 0)] {
                let exterior = CGRect(x: CGFloat(c0) * m, y: CGFloat(f0) * m, width: 7 * m, height: 7 * m)
                let anillo: Path
                switch estilo.ojo {
                case .cuadrado: anillo = Path(exterior.insetBy(dx: m / 2, dy: m / 2))
                case .curvo: anillo = Path(roundedRect: exterior.insetBy(dx: m / 2, dy: m / 2), cornerRadius: m * 2)
                case .punto: anillo = Path(ellipseIn: exterior.insetBy(dx: m / 2, dy: m / 2))
                }
                ctx.stroke(anillo, with: tinta, lineWidth: m)
                let centro = exterior.insetBy(dx: 2 * m, dy: 2 * m)
                switch estilo.centro {
                case .cuadrado: ctx.fill(Path(estilo.ojo == .curvo
                                              ? CGPath(roundedRect: centro, cornerWidth: m * 0.6, cornerHeight: m * 0.6, transform: nil)
                                              : CGPath(rect: centro, transform: nil)), with: tinta)
                case .punto: ctx.fill(Path(ellipseIn: centro), with: tinta)
                }
            }
        }
    }
}
