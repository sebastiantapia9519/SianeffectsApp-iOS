import SwiftUI

// MARK: - Modelos

struct MovimientoInventario: Decodable, Identifiable {
    let id: Int
    let tipo: String
    let cantidad: Double
    let motivo: String
    let stockResultante: Double?
    let fecha: String?
    let materialId: Int
    let material: String
    let unidad: String

    enum CodingKeys: String, CodingKey {
        case id, tipo, cantidad, motivo, fecha, material, unidad
        case stockResultante = "stock_resultante", materialId = "material_id"
    }

    var esEntrada: Bool { tipo == "entrada" }
    var unidadCorta: String { unidad == "pieza" ? "pza" : unidad }

    var fechaTexto: String {
        guard let fecha, let d = try? Date(fecha, strategy: .iso8601) else { return "" }
        return d.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "es_MX")))
    }
}

struct ListaMovimientos: Decodable {
    let movimientos: [MovimientoInventario]
    let hayMas: Bool
    enum CodingKeys: String, CodingKey { case movimientos, hayMas = "hay_mas" }
}

/// Muestra cantidades como la web: sin decimales de más ("2", "2.5").
func cantidadTexto(_ v: Double) -> String {
    v.formatted(.number.precision(.fractionLength(0...2)).locale(Locale(identifier: "en_US")))
}

// MARK: - Registrar compra (+)

/// Igual que el modal "Registrar Compra" de la web.
struct CompraSheet: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let material: MaterialDetalle
    let alGuardar: (MaterialDetalle) -> Void

    @State private var porPaquete = true
    @State private var cantidad: Double = 1
    @State private var costo: Double = 0
    @State private var guardando = false
    @State private var error: String?

    private var tienePaquete: Bool { material.cantidadPaquete != 1 && material.cantidadPaquete > 0 }
    private var sumara: Double { porPaquete && tienePaquete ? cantidad * material.cantidadPaquete : cantidad }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(material.nombre)
                        .font(.nunito(18, .heavy)).foregroundStyle(Tema.texto)
                        .frame(maxWidth: .infinity).multilineTextAlignment(.center)

                    if tienePaquete {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Formato de compra").etiquetaCampo()
                            Picker("Formato", selection: $porPaquete) {
                                Text("Por paquete/caja").tag(true)
                                Text("Por unidades sueltas").tag(false)
                            }
                            .pickerStyle(.segmented)
                            .onChange(of: porPaquete) { _, nuevo in
                                costo = nuevo ? material.precioCompra : material.precioUnitario
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Cantidad a ingresar").etiquetaCampo()
                        SelectorCantidad(valor: $cantidad, unidad: porPaquete && tienePaquete ? "cajas/pzs" : material.unidadCorta, color: Tema.verde)
                        Group {
                            if porPaquete && tienePaquete {
                                Text("Suma **\(cantidadTexto(sumara)) \(material.unidadCorta)** al stock (\(cantidadTexto(material.cantidadPaquete)) por paquete).")
                            } else {
                                Text("Entrada directa de unidades.")
                            }
                        }
                        .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(porPaquete && tienePaquete ? "Costo pagado por paquete (opcional)" : "Costo por \(material.unidadCorta) (opcional)").etiquetaCampo()
                        HStack(spacing: 4) {
                            Text("$").foregroundStyle(Tema.textoSuave)
                            TextField("0.00", value: $costo, format: .number)
                                .keyboardType(.decimalPad)
                                .foregroundStyle(Tema.texto)
                        }
                        .font(.nunito(17, .bold))
                        .campo()
                        Text("Si cambió el precio, se actualiza en tu material y en tus próximas cotizaciones.")
                            .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }

                    if let error {
                        Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    }

                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Label("Confirmar ingreso", systemImage: "arrow.down.circle.fill") }
                    }
                    .buttonStyle(BotonPildora(fondo: Tema.verde))
                    .disabled(cantidad <= 0 || costo < 0 || guardando)
                }
                .padding(18)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle("Registrar compra")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .onAppear {
                porPaquete = tienePaquete
                costo = tienePaquete ? material.precioCompra : material.precioUnitario
            }
        }
        .presentationDetents([.large])
    }

    private struct Cuerpo: Encodable {
        let cantidad: Double
        let tipo_ingreso: String
        let nuevo_precio: Double
    }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        let cuerpo = Cuerpo(cantidad: cantidad, tipo_ingreso: porPaquete && tienePaquete ? "paquete" : "unidad", nuevo_precio: costo)
        do {
            let m: MaterialDetalle = try await APIClient.shared.post("materiales/\(material.id)/compra", token: sesion.token, cuerpo: cuerpo)
            if m.precioUnitario != material.precioUnitario { sesion.versionCatalogo += 1 }
            alGuardar(m)
            dismiss()
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Registrar merma (−)

/// Igual que el modal "Registrar Merma" de la web.
struct MermaSheet: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let material: MaterialDetalle
    let alGuardar: (MaterialDetalle) -> Void

    @State private var cantidad: Double = 1
    @State private var guardando = false
    @State private var error: String?

    private var rojo: Color { Color(hex: 0xDC3545) }
    private var excede: Bool { cantidad > material.stockActual }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(spacing: 4) {
                        Text(material.nombre).font(.nunito(18, .heavy)).foregroundStyle(Tema.texto)
                        Text("En stock: \(cantidadTexto(material.stockActual)) \(material.unidadCorta)")
                            .font(.nunito(13, .bold)).foregroundStyle(Tema.textoSuave)
                    }
                    .frame(maxWidth: .infinity).multilineTextAlignment(.center)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Cantidad a descontar").etiquetaCampo()
                        SelectorCantidad(valor: $cantidad, unidad: material.unidadCorta, color: rojo)
                        Label(excede ? "No puedes descontar más de lo que tienes." : "Esto se restará directamente de tu inventario.",
                              systemImage: "info.circle")
                            .font(.nunito(12, .semibold)).foregroundStyle(rojo.opacity(0.8))
                    }

                    if let error {
                        Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    }

                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Label("Confirmar descuento", systemImage: "arrow.up.circle.fill") }
                    }
                    .buttonStyle(BotonPildora(fondo: rojo))
                    .disabled(cantidad <= 0 || excede || guardando)
                }
                .padding(18)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle("Registrar merma")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .onAppear { cantidad = min(1, material.stockActual) }
        }
        .presentationDetents([.medium, .large])
    }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        do {
            let m: MaterialDetalle = try await APIClient.shared.post("materiales/\(material.id)/merma", token: sesion.token,
                                                                     cuerpo: ["cantidad": cantidad])
            alGuardar(m)
            dismiss()
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

/// Número grande al centro con botones − y + a los lados.
struct SelectorCantidad: View {
    @Binding var valor: Double
    let unidad: String
    let color: Color

    var body: some View {
        HStack(spacing: 10) {
            boton("minus") { valor = max(0, valor - 1) }
            TextField("0", value: $valor, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.nunito(22, .heavy))
                .foregroundStyle(color)
            Text(unidad).font(.nunito(14, .bold)).foregroundStyle(Tema.textoSuave)
            boton("plus") { valor += 1 }
        }
        .campo()
    }

    private func boton(_ icono: String, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Image(systemName: icono)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.12), in: .circle)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Historial de movimientos

/// "Registro de Movimientos" de la web. Con `material` muestra solo los de ese material.
struct MovimientosView: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    var material: MaterialDetalle? = nil

    @State private var movimientos: [MovimientoInventario] = []
    @State private var hayMas = false
    @State private var cargando = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 10) {
                    if movimientos.isEmpty && cargando {
                        cargandoTarjeta()
                    } else if let error, movimientos.isEmpty {
                        mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error) { Task { await cargar(reiniciar: true) } }
                    } else if movimientos.isEmpty {
                        mensaje(icono: "list.bullet.rectangle", titulo: "Sin movimientos",
                                texto: "Aquí verás cada compra, merma y venta que mueva tu stock.")
                    }

                    ForEach(movimientos) { fila($0) }

                    if hayMas {
                        Button {
                            Task { await cargar(reiniciar: false) }
                        } label: {
                            if cargando { ProgressView() } else { Text("Cargar más") }
                        }
                        .font(.nunito(14, .bold))
                        .foregroundStyle(Tema.rosa)
                        .padding(.vertical, 10)
                    }
                }
                .padding(14)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle(material?.nombre ?? "Movimientos")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") { dismiss() } }
            }
            .refreshable { await cargar(reiniciar: true) }
            .task { await cargar(reiniciar: true) }
        }
    }

    private func fila(_ m: MovimientoInventario) -> some View {
        let color = m.esEntrada ? Tema.verde : Color(hex: 0xDC3545)
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(m.fechaTexto).font(.nunito(12, .bold)).foregroundStyle(Tema.textoSuave)
                Spacer()
                Text(m.tipo.uppercased())
                    .font(.nunito(11, .heavy))
                    .foregroundStyle(color)
                    .padding(.horizontal, 10).padding(.vertical, 3)
                    .background(color.opacity(0.12), in: .capsule)
            }
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    if material == nil {
                        Text(m.material).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                    }
                    Text(m.motivo).font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(m.esEntrada ? "+" : "-")\(cantidadTexto(m.cantidad)) \(m.unidadCorta)")
                        .font(.nunito(16, .heavy)).foregroundStyle(color)
                    if let s = m.stockResultante {
                        Text("Quedó: \(cantidadTexto(s))").font(.nunito(11, .bold)).foregroundStyle(Tema.textoSuave)
                    }
                }
            }
        }
        .tarjeta(relleno: 14)
    }

    private func cargar(reiniciar: Bool) async {
        guard !cargando else { return }
        cargando = true
        defer { cargando = false }
        var query = ["offset": String(reiniciar ? 0 : movimientos.count), "limite": "20"]
        if let material { query["material_id"] = String(material.id) }
        do {
            let lista: ListaMovimientos = try await APIClient.shared.get("inventario/movimientos", token: sesion.token, query: query)
            movimientos = reiniciar ? lista.movimientos : movimientos + lista.movimientos
            hayMas = lista.hayMas
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}
