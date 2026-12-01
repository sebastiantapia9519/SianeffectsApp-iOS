import SwiftUI

/// Mismas secciones que el menú de la web: Cotizador · Historial · Inventario · Cuenta.
struct InicioView: View {
    enum Pestana: Hashable { case cotizador, historial, inventario, cuenta }

    @Environment(Sesion.self) private var sesion
    @Environment(\.scenePhase) private var scenePhase
    @State private var pestana: Pestana = .cotizador
    @State private var rutaHistorial: [Int] = []
    @State private var recargaHistorial = 0
    @State private var recetaParaCotizar: RecetaResumen?
    @State private var folioParaEditar: CotizacionDetalle?

    var body: some View {
        TabView(selection: $pestana) {
            Tab("Cotizador", systemImage: "square.grid.3x3.fill", value: .cotizador) {
                CotizadorView(recetaPendiente: $recetaParaCotizar, folioParaEditar: $folioParaEditar) { folio in
                    // Igual que la web: al guardar se abre el ticket de ese folio
                    recargaHistorial += 1
                    rutaHistorial = [folio]
                    pestana = .historial
                }
            }
            Tab("Historial", systemImage: "scroll.fill", value: .historial) {
                HistorialView(ruta: $rutaHistorial, recarga: recargaHistorial) { folio in
                    folioParaEditar = folio
                    pestana = .cotizador
                }
            }
            Tab("Inventario", systemImage: "shippingbox.fill", value: .inventario) {
                InventarioView { receta in
                    // Igual que "Usar" en la web: abre el cotizador con la receta cargada
                    recetaParaCotizar = receta
                    pestana = .cotizador
                }
            }
            Tab("Cuenta", systemImage: "person.crop.circle.fill", value: .cuenta) {
                CuentaView()
            }
        }
        .tint(Tema.rosa)
        .onChange(of: sesion.irAPestana) { _, destino in
            if let destino { pestana = destino; sesion.irAPestana = nil }
        }
        .onChange(of: scenePhase) { _, fase in
            if fase == .active { Task { await sesion.cargarNotificaciones() } }
        }
    }
}
