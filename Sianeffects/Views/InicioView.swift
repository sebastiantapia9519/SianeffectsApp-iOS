import SwiftUI

/// Mismas secciones que el menú de la web: Cotizador · Historial · Inventario · Cuenta.
struct InicioView: View {
    enum Pestana: Hashable { case cotizador, historial, inventario, cuenta }

    @State private var pestana: Pestana = .cotizador
    @State private var rutaHistorial: [Int] = []
    @State private var recargaHistorial = 0

    var body: some View {
        TabView(selection: $pestana) {
            Tab("Cotizador", systemImage: "square.grid.3x3.fill", value: .cotizador) {
                CotizadorView { folio in
                    // Igual que la web: al guardar se abre el ticket de ese folio
                    recargaHistorial += 1
                    rutaHistorial = [folio]
                    pestana = .historial
                }
            }
            Tab("Historial", systemImage: "scroll.fill", value: .historial) {
                HistorialView(ruta: $rutaHistorial, recarga: recargaHistorial)
            }
            Tab("Inventario", systemImage: "shippingbox.fill", value: .inventario) {
                InventarioView()
            }
            Tab("Cuenta", systemImage: "person.crop.circle.fill", value: .cuenta) {
                CuentaView()
            }
        }
        .tint(Tema.rosa)
    }
}
