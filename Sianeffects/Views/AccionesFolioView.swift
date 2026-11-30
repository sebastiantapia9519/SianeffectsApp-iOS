import SwiftUI

// MARK: - Estado del pedido

/// Mismos estados que el menú de pedido de templates/historial.html.
enum EstadoPedido: String, CaseIterable, Identifiable {
    case pendiente, enProceso = "en_proceso", listo, entregado
    var id: String { rawValue }
    var titulo: String {
        switch self {
        case .pendiente: "Pendiente"
        case .enProceso: "En proceso"
        case .listo: "Listo"
        case .entregado: "Entregado"
        }
    }
    var icono: String {
        switch self {
        case .pendiente: "clock"
        case .enProceso: "hammer"
        case .listo: "checkmark.seal"
        case .entregado: "shippingbox"
        }
    }
}

/// Métodos de entrega del offcanvas "Logística y Cliente" de la web.
enum MetodoEntrega: String, CaseIterable, Identifiable {
    case ninguno = "", local = "Local", paqueteria = "Paquetería", repartidor = "Repartidor"
    var id: String { rawValue }
    var titulo: String {
        switch self {
        case .ninguno: "No especificado"
        case .local: "Recolección local"
        case .paqueteria: "Envío por paquetería"
        case .repartidor: "Didi / Uber / Repartidor"
        }
    }
}

// MARK: - Acciones del folio (debajo del ticket)

/// Lo que en la web está en el menú "⋮" de cada folio: abonar, convertir, editar, entrega, vigencia y anular.
struct AccionesFolio: View {
    @Environment(Sesion.self) private var sesion

    let d: CotizacionDetalle
    /// Se llama después de cualquier cambio, con un aviso para mostrar.
    let alCambiar: (String) -> Void
    var alEditar: ((CotizacionDetalle) -> Void)?

    @State private var abonando = false
    @State private var extendiendo = false
    @State private var editandoEntrega = false
    @State private var confirmarAnular = false
    @State private var confirmarEditar = false
    @State private var avisoPlan = false
    @State private var trabajando = false
    @State private var error: String?

    private var proActivo: Bool { sesion.perfil?.plan.proActivo != false }

    var body: some View {
        VStack(spacing: 14) {
            if !d.anulada { tarjetaPedido }
            tarjetaEntrega
            if !d.anulada { tarjetaAcciones }
            if let error {
                Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .sheet(isPresented: $abonando) {
            AbonoSheet(d: d) { r in alCambiar(r) }
        }
        .sheet(isPresented: $extendiendo) {
            VigenciaSheet(d: d) { alCambiar("Vigencia extendida.") }
        }
        .sheet(isPresented: $editandoEntrega) {
            LogisticaSheet(d: d) { alCambiar("Entrega y cliente guardados.") }
        }
        .confirmationDialog("¿Anular el folio #\(d.id)?", isPresented: $confirmarAnular, titleVisibility: .visible) {
            Button("Sí, anular folio", role: .destructive) { Task { await anular() } }
            Button("No", role: .cancel) {}
        } message: {
            Text("Ya no contará en tus ventas y no se puede deshacer. Si llevas control de inventario, el material regresa a tu stock.")
        }
        .alert("¿Editar este folio?", isPresented: $confirmarEditar) {
            Button("Sí, cargar") { alEditar?(d) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Cargaremos los productos en el cotizador. Lo que tengas en el carrito ahora se reemplazará.")
        }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes consultar tu historial. Para registrar pagos o editar folios, renueva tu plan desde tu cuenta.")
        }
    }

    // MARK: Estado del pedido

    private var tarjetaPedido: some View {
        VStack(alignment: .leading, spacing: 10) {
            Rotulo(texto: "Estado del pedido", icono: "shippingbox.fill")
            HStack(spacing: 6) {
                ForEach(EstadoPedido.allCases) { e in
                    let activo = (d.estadoPedido ?? "pendiente") == e.rawValue
                    Button {
                        guard !activo else { return }
                        Task { await cambiarEstado(e) }
                    } label: {
                        VStack(spacing: 4) {
                            Image(systemName: e.icono).font(.system(size: 15, weight: .bold))
                            Text(e.titulo).font(.nunito(11, .heavy)).lineLimit(1).minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .foregroundStyle(activo ? .white : Tema.textoSuave)
                        .background(activo ? Tema.rosa : Tema.caja, in: .rect(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(activo ? .isSelected : [])
                }
            }
            .disabled(trabajando)
        }
        .tarjeta()
    }

    // MARK: Entrega

    private var tarjetaEntrega: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Rotulo(texto: "Entrega y cliente", icono: "truck.box.fill")
                Spacer()
                Button("Editar") { editandoEntrega = true }
                    .font(.nunito(14, .heavy)).foregroundStyle(Tema.rosa)
            }
            let fecha = d.fechaEntrega.flatMap(Formato.parsear)
            fila("calendar", fecha.map { $0.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute().locale(Locale(identifier: "es_MX"))) } ?? "Sin fecha de entrega",
                 apagado: fecha == nil)
            if let m = d.metodoEntrega, !m.isEmpty {
                fila("shippingbox", MetodoEntrega(rawValue: m)?.titulo ?? m)
            }
            if let n = d.notasPedido, !n.isEmpty { fila("note.text", n) }
            if let c = d.contacto, !c.isEmpty { fila("phone", c) }
            if let p = d.plataforma, !p.isEmpty { fila("person.2", "Llegó por \(p)") }
        }
        .tarjeta()
    }

    private func fila(_ icono: String, _ texto: String, apagado: Bool = false) -> some View {
        Label {
            Text(texto).font(.nunito(14, apagado ? .regular : .semibold))
                .foregroundStyle(apagado ? Tema.textoSuave : Tema.texto)
        } icon: {
            Image(systemName: icono).foregroundStyle(Tema.textoSuave)
        }
    }

    // MARK: Pagos y edición

    private var tarjetaAcciones: some View {
        VStack(spacing: 10) {
            if d.debe > 0.5 {
                Button {
                    if proActivo { abonando = true } else { avisoPlan = true }
                } label: {
                    Label(d.esCotizacion ? "Convertir a venta" : "Registrar abono", systemImage: "dollarsign.circle.fill")
                }
                .buttonStyle(BotonPildora(fondo: Tema.verde))
            }
            VStack(spacing: 10) {
                if alEditar != nil {
                    Button {
                        if proActivo { confirmarEditar = true } else { avisoPlan = true }
                    } label: {
                        Label("Editar", systemImage: "pencil")
                    }
                    .buttonStyle(BotonContorno())
                }
                if d.esCotizacion {
                    Button {
                        if proActivo { extendiendo = true } else { avisoPlan = true }
                    } label: {
                        Label("Extender vigencia", systemImage: "calendar.badge.plus")
                    }
                    .buttonStyle(BotonContorno())
                }
            }
            Button(role: .destructive) {
                if proActivo { confirmarAnular = true } else { avisoPlan = true }
            } label: {
                if trabajando {
                    ProgressView()
                } else {
                    Label("Anular folio", systemImage: "trash")
                        .font(.nunito(14, .bold))
                        .foregroundStyle(.red)
                }
            }
            .padding(.top, 4)
            .disabled(trabajando)
        }
        .tarjeta()
    }

    // MARK: Llamadas

    private func cambiarEstado(_ e: EstadoPedido) async {
        trabajando = true
        error = nil
        defer { trabajando = false }
        do {
            let _: Vacio = try await APIClient.shared.post("cotizaciones/\(d.id)/estado-pedido", token: sesion.token,
                                                           cuerpo: ["estado_pedido": e.rawValue])
            alCambiar("Pedido marcado como \(e.titulo.lowercased()).")
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func anular() async {
        trabajando = true
        error = nil
        defer { trabajando = false }
        do {
            let _: Vacio = try await APIClient.shared.post("cotizaciones/\(d.id)/cancelar", token: sesion.token, cuerpo: Vacio())
            sesion.versionCatalogo += 1
            alCambiar("Folio anulado.")
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Abono / convertir a venta

struct AbonoSheet: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let d: CotizacionDetalle
    let alGuardar: (String) -> Void

    @State private var monto: Double?
    @State private var guardando = false
    @State private var error: String?
    @FocusState private var enfocado: Bool

    private var titulo: String { d.esCotizacion ? "Convertir a venta" : "Registrar abono" }
    private var valido: Bool { (monto ?? 0) > 0 && (monto ?? 0) <= d.debe + 0.01 }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Saldo pendiente").etiquetaCampo()
                        Text(Formato.dinero(d.debe)).font(.nunito(30, .black)).foregroundStyle(Tema.texto)
                        if (d.montoPagado ?? 0) > 0 {
                            Text("Ya abonó \(Formato.dinero(d.montoPagado)) de \(Formato.dinero(d.total)).")
                                .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .tarjeta()

                    VStack(alignment: .leading, spacing: 6) {
                        Text(d.esCotizacion ? "Anticipo recibido" : "Monto que abona el cliente").etiquetaCampo()
                        HStack(spacing: 4) {
                            Text("$").foregroundStyle(Tema.textoSuave)
                            TextField("Ej. 500.00", value: $monto, format: .number)
                                .keyboardType(.decimalPad)
                                .focused($enfocado)
                                .foregroundStyle(Tema.texto)
                        }
                        .font(.nunito(22, .bold))
                        .campo()
                        Button("Liquidar todo (\(Formato.dinero(d.debe)))") { monto = (d.debe * 100).rounded() / 100 }
                            .font(.nunito(13, .bold)).foregroundStyle(Tema.azul)
                        if let monto, monto > d.debe + 0.01 {
                            Text("El abono no puede ser mayor al saldo pendiente.")
                                .font(.nunito(12, .semibold)).foregroundStyle(.red)
                        } else if d.esCotizacion {
                            Text("La cotización pasa a venta: con anticipo si queda saldo, o pagada si cubre todo.")
                                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                        }
                    }

                    if let error {
                        Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    }

                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Label(titulo, systemImage: "checkmark.circle.fill") }
                    }
                    .buttonStyle(BotonPildora(fondo: Tema.verde))
                    .disabled(!valido || guardando)
                }
                .padding(18)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle(titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .onAppear { enfocado = true }
        }
        .presentationDetents([.medium, .large])
    }

    private struct Respuesta: Decodable {
        let estado: String
        let saldoPendiente: Double
        enum CodingKeys: String, CodingKey { case estado, saldoPendiente = "saldo_pendiente" }
    }

    private func guardar() async {
        guard let monto else { return }
        guardando = true
        error = nil
        defer { guardando = false }
        do {
            let r: Respuesta = try await APIClient.shared.post("cotizaciones/\(d.id)/abono", token: sesion.token, cuerpo: ["monto": monto])
            dismiss()
            alGuardar(r.estado == "pagado" ? "¡Listo! El folio quedó pagado."
                      : "Abono registrado. Resta \(Formato.dinero(r.saldoPendiente)).")
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Extender vigencia

struct VigenciaSheet: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let d: CotizacionDetalle
    let alGuardar: () -> Void

    @State private var fecha = Date()
    @State private var guardando = false
    @State private var error: String?

    /// Igual que la web: de mañana a un mes (hora de México).
    private static var mexico: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Mexico_City")!
        return c
    }
    private var rango: ClosedRange<Date> {
        let cal = Self.mexico
        let hoy = cal.startOfDay(for: Date())
        let manana = cal.date(byAdding: .day, value: 1, to: hoy)!
        let mes = cal.date(byAdding: .month, value: 1, to: hoy)!
        return manana...mes
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                if let vence = d.ticket?.vence, !vence.isEmpty {
                    Text("Vence actualmente: **\(vence)**").font(.nunito(14)).foregroundStyle(Tema.textoSuave)
                }
                DatePicker("Nueva fecha", selection: $fecha, in: rango, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Locale(identifier: "es_MX"))
                    .environment(\.timeZone, Self.mexico.timeZone)
                    .tint(Tema.rosa)
                Text("Puedes extenderla hasta un mes a partir de hoy. Vence al final del día elegido.")
                    .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                if let error {
                    Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                }
                Button {
                    Task { await guardar() }
                } label: {
                    if guardando { ProgressView().tint(.white) } else { Label("Guardar nueva fecha", systemImage: "calendar.badge.checkmark") }
                }
                .buttonStyle(BotonPildora(fondo: Tema.rosa))
                .disabled(guardando)
                Spacer(minLength: 0)
            }
            .padding(18)
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle("Extender vigencia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .onAppear {
                let cal = Self.mexico
                fecha = cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: Date())) ?? rango.lowerBound
            }
        }
        .presentationDetents([.large])
    }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        let f = DateFormatter()
        f.calendar = Self.mexico
        f.timeZone = Self.mexico.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        do {
            let _: Vacio = try await APIClient.shared.post("cotizaciones/\(d.id)/vencimiento", token: sesion.token,
                                                           cuerpo: ["fecha": f.string(from: fecha)])
            dismiss()
            alGuardar()
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Logística y cliente

/// Copia del offcanvas "Logística y Cliente" de la web.
struct LogisticaSheet: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let d: CotizacionDetalle
    let alGuardar: () -> Void

    @State private var cliente = ""
    @State private var contacto = ""
    @State private var plataforma = ""
    @State private var notasCliente = ""
    @State private var conFecha = false
    @State private var fecha = Date()
    @State private var metodo: MetodoEntrega = .ninguno
    @State private var notasPedido = ""
    @State private var guardando = false
    @State private var error: String?

    private static let mexico = TimeZone(identifier: "America/Mexico_City")!
    private static func formato() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = mexico
        f.dateFormat = "yyyy-MM-dd'T'HH:mm"
        return f
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Datos del cliente") {
                    TextField("Nombre del cliente", text: $cliente).textContentType(.name)
                    TextField("WhatsApp / Tel", text: $contacto).keyboardType(.phonePad)
                    TextField("Origen (ej. Instagram)", text: $plataforma)
                    TextField("Notas internas del cliente", text: $notasCliente, axis: .vertical).lineLimit(2...4)
                }
                Section("Detalles del pedido") {
                    Toggle("Fecha de entrega", isOn: $conFecha.animation()).tint(Tema.rosa)
                    if conFecha {
                        DatePicker("Entrega", selection: $fecha)
                            .environment(\.locale, Locale(identifier: "es_MX"))
                            .environment(\.timeZone, Self.mexico)
                    }
                    Picker("Método de entrega", selection: $metodo) {
                        ForEach(MetodoEntrega.allCases) { Text($0.titulo).tag($0) }
                    }
                    TextField("Notas para este pedido", text: $notasPedido, axis: .vertical).lineLimit(2...4)
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .font(.nunito(15))
            .navigationTitle("Entrega y cliente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if guardando {
                        ProgressView()
                    } else {
                        Button("Guardar") { Task { await guardar() } }.fontWeight(.bold)
                    }
                }
            }
            .onAppear(perform: llenar)
        }
    }

    private func llenar() {
        cliente = d.cliente == "Cliente General" ? "" : (d.cliente ?? "")
        contacto = d.contacto ?? ""
        plataforma = d.plataforma ?? ""
        notasCliente = d.notasCliente ?? ""
        metodo = MetodoEntrega(rawValue: d.metodoEntrega ?? "") ?? .ninguno
        notasPedido = d.notasPedido ?? ""
        if let texto = d.fechaEntregaLocal, let f = Self.formato().date(from: texto) {
            conFecha = true
            fecha = f
        } else {
            // Por defecto: mañana a las 12:00
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = Self.mexico
            let manana = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: Date()))!
            fecha = cal.date(bySettingHour: 12, minute: 0, second: 0, of: manana) ?? manana
        }
    }

    private struct Cuerpo: Encodable {
        let cliente: String
        let cliente_id: Int?
        let contacto: String
        let plataforma: String
        let notas_cliente: String
        let fecha_entrega: String
        let metodo_entrega: String
        let notas_pedido: String
    }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        let limpio = { (s: String) in s.trimmingCharacters(in: .whitespacesAndNewlines) }
        let cuerpo = Cuerpo(
            cliente: limpio(cliente),
            cliente_id: d.clienteId,
            contacto: limpio(contacto),
            plataforma: limpio(plataforma),
            notas_cliente: limpio(notasCliente),
            fecha_entrega: conFecha ? Self.formato().string(from: fecha) : "",
            metodo_entrega: metodo.rawValue,
            notas_pedido: limpio(notasPedido)
        )
        do {
            let _: Vacio = try await APIClient.shared.put("cotizaciones/\(d.id)/logistica", token: sesion.token, cuerpo: cuerpo)
            dismiss()
            alGuardar()
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}
