import SwiftUI
import UIKit

// Tema copiado del cotizador web (templates/layout.html, cotizador.html, historial.html).
// Cada color tiene su versión clara y oscura, igual que el modo oscuro de la web.

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// Color que cambia solo entre modo claro y oscuro.
    /// El cierre es @Sendable: SwiftUI lo resuelve fuera del hilo principal durante animaciones
    /// y, con aislamiento MainActor por defecto, Swift 6 cerraba la app.
    nonisolated init(claro: UInt32, oscuro: UInt32) {
        self.init(UIColor { @Sendable rasgos in
            let hex = rasgos.userInterfaceStyle == .dark ? oscuro : claro
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

enum Tema {
    // Marca
    static let rosa = Color(hex: 0xFF6B81)            // --sian-pink
    static let rosaBoton = Color(hex: 0xFF4757)       // botones "Buscar", "Cobrar"
    static let rosaSuave = Color(claro: 0xFFF0F3, oscuro: 0x3A2230) // --sian-pink-light
    static let turquesa = Color(hex: 0x2EC4B6)        // --sian-teal
    static let turquesaOscuro = Color(hex: 0x1F8C82)  // --sian-teal-dark
    static let verde = Color(hex: 0x198754)           // botón "+ Material" (btn-success)
    static let azul = Color(hex: 0x0D6EFD)            // total del carrito (text-primary)
    static let ambar = Color(hex: 0xF59E0B)           // "+$0.00 de tu tiempo"

    // Login (templates/partials/auth_estilos.html)
    static let coral = Color(hex: 0xE2827E)           // --rosa
    static let menta = Color(hex: 0x2F8F80)           // --menta-texto
    static let tinta = Color(claro: 0x3A3145, oscuro: 0xF8FAFC)
    static let grisAuth = Color(claro: 0x756A80, oscuro: 0x94A3B8)
    static let linea = Color(claro: 0xEFE3DE, oscuro: 0x334155)
    static let crema = Color(claro: 0xFFF8F3, oscuro: 0x0F172A)

    // Superficies
    static let fondo = Color(claro: 0xFFFDF9, oscuro: 0x0F172A)        // --sian-bg-body
    static let fondoHistorial = Color(claro: 0xF1F5F9, oscuro: 0x0F172A)
    static let tarjeta = Color(claro: 0xFFFFFF, oscuro: 0x1E293B)
    static let caja = Color(claro: 0xF8FAFC, oscuro: 0x0F172A)         // recuadros grises dentro de tarjetas
    static let borde = Color(claro: 0xE2E8F0, oscuro: 0x334155)
    static let encabezadoCarrito = Color(claro: 0x212529, oscuro: 0x020617)

    // Texto
    static let texto = Color(claro: 0x1E293B, oscuro: 0xF8FAFC)
    static let textoSuave = Color(claro: 0x64748B, oscuro: 0x94A3B8)
}

// MARK: - Apariencia (claro / oscuro), igual que el botón de luna de la web

enum Apariencia: String, CaseIterable, Identifiable {
    case sistema, claro, oscuro
    var id: String { rawValue }

    static let clave = "apariencia"

    var titulo: String {
        switch self {
        case .sistema: "Automático"
        case .claro: "Claro"
        case .oscuro: "Oscuro"
        }
    }

    var icono: String {
        switch self {
        case .sistema: "circle.lefthalf.filled"
        case .claro: "sun.max.fill"
        case .oscuro: "moon.fill"
        }
    }

    /// nil = seguir lo que tenga el iPhone.
    var esquema: ColorScheme? {
        switch self {
        case .sistema: nil
        case .claro: .light
        case .oscuro: .dark
        }
    }
}

// MARK: - Tipografía (Nunito en la web → SF Rounded, que se le parece mucho)

extension Font {
    static func nunito(_ tamano: CGFloat, _ peso: Font.Weight = .regular) -> Font {
        .system(size: tamano, weight: peso, design: .rounded)
    }
}

// MARK: - Tarjetas y recuadros

struct TarjetaModifier: ViewModifier {
    var relleno: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(relleno)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Tema.borde.opacity(0.6), lineWidth: 1))
            .shadow(color: .black.opacity(0.05), radius: 10, y: 4)
    }
}

struct CajaModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Tema.caja, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Tema.borde, lineWidth: 1))
    }
}

extension View {
    func tarjeta(relleno: CGFloat = 16) -> some View { modifier(TarjetaModifier(relleno: relleno)) }
    func caja() -> some View { modifier(CajaModifier()) }

    /// Campo de texto con borde, como los form-control de Bootstrap.
    func campo(radio: CGFloat = 10) -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Tema.tarjeta, in: .rect(cornerRadius: radio))
            .overlay(RoundedRectangle(cornerRadius: radio).stroke(Tema.borde, lineWidth: 1))
    }

    func etiquetaCampo() -> some View {
        font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
    }
}

// MARK: - Botones

struct BotonPildora: ButtonStyle {
    var fondo: Color
    var texto: Color = .white
    var sombra = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.nunito(16, .heavy))
            .foregroundStyle(texto)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(fondo, in: .capsule)
            .shadow(color: sombra ? fondo.opacity(0.35) : .clear, radius: 10, y: 5)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

struct BotonContorno: ButtonStyle {
    var color: Color = Tema.texto
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.nunito(16, .heavy))
            .foregroundStyle(color)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

// MARK: - Chips y etiquetas del historial

/// Etiqueta de PAGO: Cotización / Pagado / Anticipo / Anulada (como en historial.html).
struct ChipPago: View {
    let estado: String

    private var datos: (texto: String, icono: String, fondo: Color, color: Color, borde: Color?) {
        switch estado {
        case "pagado": ("Pagado", "checkmark.circle.fill", Color(hex: 0xD1E7DD), Color(hex: 0x0F5132), nil)
        case "anticipo": ("Anticipo", "hourglass", Color(hex: 0xFFF3CD), Color(hex: 0x664D03), nil)
        case "cancelada": ("Anulada", "xmark.circle.fill", Color(hex: 0xF8D7DA), Color(hex: 0x842029), nil)
        default: ("Cotización", "doc.text.fill", .white, Color(hex: 0x334155), Color(hex: 0xCBD5E1))
        }
    }

    var body: some View {
        Label(datos.texto, systemImage: datos.icono)
            .font(.nunito(12, .bold))
            .labelStyle(.iconoCompacto)
            .foregroundStyle(datos.color)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(datos.fondo, in: .rect(cornerRadius: 6))
            .overlay {
                if let borde = datos.borde {
                    RoundedRectangle(cornerRadius: 6).stroke(borde, lineWidth: 1)
                }
            }
    }
}

/// Píldora del estado del PEDIDO: Pendiente / En proceso / Listo / Entregado / Anulado.
struct PildoraPedido: View {
    let estado: String?

    private var datos: (String, Color, Color, Color) {
        switch estado ?? "pendiente" {
        case "en_proceso": ("En proceso", Color(hex: 0xFFEDD5), Color(hex: 0xC2410C), Color(hex: 0xF97316))
        case "listo": ("Listo", Color(hex: 0xDBEAFE), Color(hex: 0x1D4ED8), Color(hex: 0x3B82F6))
        case "entregado": ("Entregado", Color(hex: 0xDCFCE7), Color(hex: 0x166534), Color(hex: 0x22C55E))
        case "cancelado": ("Anulado", Color(hex: 0xFEE2E2), Color(hex: 0x991B1B), Color(hex: 0xEF4444))
        default: ("Pendiente", Color(hex: 0xFEF9C3), Color(hex: 0x854D0E), Color(hex: 0xEAB308))
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(datos.3).frame(width: 7, height: 7)
            Text(datos.0)
        }
        .font(.nunito(12, .bold))
        .foregroundStyle(datos.2)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity)
        .background(datos.1, in: .capsule)
    }
}

/// "Resta: $107.00" en rojo claro.
struct ChipResta: View {
    let monto: Double
    var body: some View {
        Text("Resta: \(Formato.dinero(monto))")
            .font(.nunito(12, .bold))
            .foregroundStyle(Color(hex: 0xDC2626))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color(hex: 0xFEE2E2), in: .rect(cornerRadius: 6))
    }
}

/// Encabezado con icono pequeño en mayúsculas ("PAGO", "PEDIDO", "TOTAL").
struct Rotulo: View {
    let texto: String
    var icono: String?
    var body: some View {
        HStack(spacing: 4) {
            if let icono { Image(systemName: icono).font(.system(size: 10)) }
            Text(texto.uppercased())
        }
        .font(.nunito(11, .heavy))
        .foregroundStyle(Tema.textoSuave)
    }
}

struct IconoCompactoLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.font(.system(size: 10))
            configuration.title
        }
    }
}

extension LabelStyle where Self == IconoCompactoLabelStyle {
    static var iconoCompacto: IconoCompactoLabelStyle { .init() }
}

// MARK: - Barra superior con el nombre del negocio (como el navbar de la web)

struct BarraMarca: ViewModifier {
    @Environment(Sesion.self) private var sesion
    @State private var viendoAvisos = false

    func body(content: Content) -> some View {
        content
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 8) {
                    marca
                    Text(nombreNegocio)
                        .font(.nunito(21, .heavy))
                        .foregroundStyle(Tema.rosa)
                        .lineLimit(1)
                    Spacer()
                    Button { viendoAvisos = true } label: {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(Tema.texto)
                            .frame(width: 36, height: 36)
                            .overlay(alignment: .topTrailing) {
                                if !sesion.notificaciones.isEmpty {
                                    Text("\(min(sesion.notificaciones.count, 99))")
                                        .font(.system(size: 10, weight: .heavy))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 4)
                                        .frame(minWidth: 17, minHeight: 17)
                                        .background(Color(hex: 0xDC3545), in: .capsule)
                                        .offset(x: 2, y: -1)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(sesion.notificaciones.isEmpty
                        ? "Notificaciones" : "Notificaciones, \(sesion.notificaciones.count) nuevas")
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background {
                    Tema.tarjeta
                        .ignoresSafeArea(edges: .top)
                        .shadow(color: .black.opacity(0.06), radius: 6, y: 3)
                }
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Tema.rosa.opacity(0.12)).frame(height: 2)
                }
            }
            .task { await sesion.cargarNotificaciones() }
            .sheet(isPresented: $viendoAvisos) {
                NotificacionesView()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
    }

    /// El logo del negocio o su emoji, como el navbar de la web.
    @ViewBuilder
    private var marca: some View {
        if let s = sesion.perfil?.negocio.logoUrl, !s.isEmpty, let url = URL(string: s) {
            AsyncImage(url: url) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Text(sesion.perfil?.negocio.icono ?? "🎨").font(.system(size: 20))
            }
            .frame(width: 28, height: 28)
            .clipShape(.circle)
        } else {
            Text(sesion.perfil?.negocio.icono ?? "🎨").font(.system(size: 20))
        }
    }

    private var nombreNegocio: String {
        let nombre = sesion.perfil?.negocio.nombre ?? sesion.perfil?.companyName ?? ""
        return nombre.isEmpty ? "Sianeffects" : nombre
    }
}

extension View {
    func barraMarca() -> some View { modifier(BarraMarca()) }
}

// MARK: - Campos numéricos

struct CampoNumero: View {
    let titulo: String
    @Binding var valor: Double

    var body: some View {
        HStack {
            Text(titulo).font(.nunito(15, .semibold)).foregroundStyle(Tema.texto)
            Spacer()
            TextField("0", value: $valor, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.nunito(16, .bold))
                .frame(maxWidth: 110)
                .campo()
        }
    }
}
