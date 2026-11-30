import SwiftUI

/// Copia de la vista móvil de templates/historial.html ("Bitácora de Ventas").
struct HistorialView: View {
    @Environment(Sesion.self) private var sesion

    @State private var cotizaciones: [CotizacionResumen] = []
    @State private var filtro: Filtro = .todas
    @State private var entrega: FiltroEntrega = .todas
    @State private var seleccionando = false
    @State private var seleccion: Set<Int> = []
    @State private var aviso: String?
    @State private var cambiando = false
    @State private var busqueda = ""
    @State private var pagina = 1
    @State private var totalPaginas = 1
    @State private var cargando = false
    @State private var error: String?
    @Binding var ruta: [Int]
    /// Cambia cuando el cotizador guarda algo, para recargar la lista.
    var recarga: Int = 0
    /// "Editar" en un folio: lo carga en el cotizador.
    var alEditar: ((CotizacionDetalle) -> Void)? = nil

    /// Mismos filtros de entrega que la web (?entrega=...).
    enum FiltroEntrega: String, CaseIterable, Identifiable {
        case todas = "all", hoy = "today", manana = "tomorrow", semana = "week", proximos = "next7"
        case vencidas = "overdue", sinProgramar = "unscheduled"
        var id: String { rawValue }
        var titulo: String {
            switch self {
            case .todas: "Todas las entregas"
            case .hoy: "Entregas de hoy"
            case .manana: "Entregas de mañana"
            case .semana: "Esta semana"
            case .proximos: "Próximos 7 días"
            case .vencidas: "Entregas vencidas"
            case .sinProgramar: "Sin fecha de entrega"
            }
        }
    }

    enum Filtro: String, CaseIterable, Identifiable {
        case todas = "all", pagado, anticipo, cotizacion, cancelada
        var id: String { rawValue }
        var titulo: String {
            switch self {
            case .todas: "Todas"
            case .pagado: "Pagadas"
            case .anticipo: "Con Anticipo"
            case .cotizacion: "Cotizaciones"
            case .cancelada: "Anuladas"
            }
        }
        /// Color del filtro activo (.btn-filter.active[data-filter=...])
        var color: Color {
            switch self {
            case .todas: Color(hex: 0x64748B)
            case .pagado: Color(hex: 0x10B981)
            case .anticipo: Color(hex: 0xF59E0B)
            case .cotizacion: Color(hex: 0x3B82F6)
            case .cancelada: Color(hex: 0xEF4444)
            }
        }
    }

    var body: some View {
        NavigationStack(path: $ruta) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    encabezado
                    buscador
                    filtros
                    controlesEntrega

                    if let error, cotizaciones.isEmpty {
                        vacio(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error, reintentar: true)
                    } else if cotizaciones.isEmpty && !cargando {
                        vacio(icono: "doc.text.magnifyingglass", titulo: "No hay registros",
                              texto: "No encontramos ventas o cotizaciones con esos filtros.", reintentar: false)
                    }

                    ForEach(cotizaciones) { c in
                        TarjetaVenta(
                            cotizacion: c,
                            seleccionado: seleccionando ? seleccion.contains(c.id) : nil,
                            onVer: {
                                if seleccionando {
                                    guard c.estado != "cancelada" else { return }
                                    if seleccion.contains(c.id) { seleccion.remove(c.id) } else { seleccion.insert(c.id) }
                                } else {
                                    ruta.append(c.id)
                                }
                            },
                            onEstado: seleccionando ? nil : { e in Task { await cambiarEstado([c.id], e) } }
                        )
                            .onAppear {
                                if c.id == cotizaciones.last?.id && pagina < totalPaginas {
                                    Task { await cargar(desdeCero: false) }
                                }
                            }
                    }

                    if cargando {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, seleccionando ? 110 : 24)
            }
            .overlay(alignment: .bottom) {
                if seleccionando {
                    barraSeleccion
                } else if let aviso {
                    Label(aviso, systemImage: "checkmark.circle.fill")
                        .font(.nunito(14, .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                        .background(Tema.verde, in: .capsule)
                        .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .barraMarca()
            .navigationDestination(for: Int.self) { folio in
                if folio == Self.rutaResumen {
                    MiResumenView { ruta.append($0) }
                } else {
                    DetalleCotizacionView(id: folio, alEditar: alEditar) {
                        Task { await cargar(desdeCero: true) }
                    }
                }
            }
            .refreshable { await cargar(desdeCero: true) }
            .task(id: recarga) { await cargar(desdeCero: true) }
        }
    }

    /// La ruta del historial es de folios (Int); este valor abre Mi Resumen (como el botón Dashboard de la web)
    static let rutaResumen = -1

    private var encabezado: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Bitácora de Ventas")
                    .font(.nunito(26, .heavy))
                    .foregroundStyle(Tema.texto)
                Text("Consulta pedidos, pagos y cotizaciones pasadas.")
                    .font(.nunito(13))
                    .foregroundStyle(Tema.textoSuave)
            }
            Spacer(minLength: 0)
            Button { ruta.append(Self.rutaResumen) } label: {
                Label("Mi Resumen", systemImage: "chart.pie.fill")
                    .font(.nunito(13, .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(Tema.azul, in: .capsule)
                    .shadow(color: Tema.azul.opacity(0.3), radius: 6, y: 3)
            }
            .fixedSize()
        }
        .padding(.top, 8)
    }

    private var buscador: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(Tema.textoSuave)
                TextField("Buscar por Folio o Nombre del Cliente...", text: $busqueda)
                    .font(.nunito(16))
                    .submitLabel(.search)
                    .onSubmit { Task { await cargar(desdeCero: true) } }
                if !busqueda.isEmpty {
                    Button {
                        busqueda = ""
                        Task { await cargar(desdeCero: true) }
                    } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Tema.textoSuave)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Tema.borde, lineWidth: 1))

            Button("Buscar") { Task { await cargar(desdeCero: true) } }
                .font(.nunito(16, .heavy))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Tema.rosaBoton, in: .rect(cornerRadius: 10))
        }
    }

    private var filtros: some View {
        FlujoHorizontal(espacio: 8) {
            ForEach(Filtro.allCases) { f in
                let activo = f == filtro
                Button {
                    filtro = f
                    Task { await cargar(desdeCero: true) }
                } label: {
                    Text(f.titulo)
                        .font(.nunito(13, .bold))
                        .foregroundStyle(activo ? .white : Tema.textoSuave)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(activo ? f.color : Tema.tarjeta, in: .capsule)
                        .overlay(Capsule().stroke(activo ? f.color : Tema.borde, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var controlesEntrega: some View {
        HStack(spacing: 10) {
            Menu {
                Picker("Entrega", selection: $entrega) {
                    ForEach(FiltroEntrega.allCases) { Text($0.titulo).tag($0) }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "truck.box.fill")
                    Text(entrega.titulo).lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
                }
                .font(.nunito(13, .bold))
                .foregroundStyle(entrega == .todas ? Tema.textoSuave : .white)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(entrega == .todas ? Tema.tarjeta : Tema.azul, in: .capsule)
                .overlay(Capsule().stroke(entrega == .todas ? Tema.borde : Tema.azul, lineWidth: 1))
            }
            .onChange(of: entrega) { Task { await cargar(desdeCero: true) } }

            Spacer()

            Button {
                withAnimation(.snappy) {
                    seleccionando.toggle()
                    seleccion = []
                }
            } label: {
                Text(seleccionando ? "Cancelar" : "Seleccionar")
                    .font(.nunito(13, .heavy))
                    .foregroundStyle(Tema.rosa)
            }
            .disabled(cotizaciones.isEmpty && !seleccionando)
        }
    }

    private var barraSeleccion: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(seleccion.count) seleccionado\(seleccion.count == 1 ? "" : "s")").font(.nunito(15, .heavy))
                Text("Cambia el estado del pedido a todos.").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            }
            Spacer()
            Menu {
                ForEach(EstadoPedido.allCases) { e in
                    Button(e.titulo, systemImage: e.icono) {
                        Task { await cambiarEstado(Array(seleccion), e) }
                    }
                }
            } label: {
                if cambiando {
                    ProgressView().tint(.white).frame(width: 90)
                } else {
                    Text("Cambiar estado")
                        .font(.nunito(14, .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 11)
                        .background(seleccion.isEmpty ? Tema.textoSuave : Tema.rosa, in: .capsule)
                }
            }
            .disabled(seleccion.isEmpty || cambiando)
        }
        .foregroundStyle(Tema.texto)
        .padding(16)
        .background(Tema.tarjeta, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Tema.rosa, lineWidth: 1.5))
        .shadow(color: .black.opacity(0.25), radius: 14, y: 4)
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func mostrar(_ texto: String) {
        withAnimation(.snappy) { aviso = texto }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.snappy) { if aviso == texto { aviso = nil } }
        }
    }

    private struct RespuestaVarios: Decodable { let actualizadas: Int }

    private func cambiarEstado(_ ids: [Int], _ e: EstadoPedido) async {
        guard !ids.isEmpty else { return }
        cambiando = true
        defer { cambiando = false }
        do {
            if ids.count == 1, !seleccionando {
                let _: Vacio = try await APIClient.shared.post("cotizaciones/\(ids[0])/estado-pedido", token: sesion.token,
                                                               cuerpo: ["estado_pedido": e.rawValue])
                mostrar("#\(ids[0]) ahora está \(e.titulo.lowercased()).")
            } else {
                struct Cuerpo: Encodable { let ids: [Int]; let estado_pedido: String }
                let r: RespuestaVarios = try await APIClient.shared.post("cotizaciones/estado-pedido", token: sesion.token,
                                                                         cuerpo: Cuerpo(ids: ids, estado_pedido: e.rawValue))
                withAnimation(.snappy) { seleccionando = false; seleccion = [] }
                mostrar("\(r.actualizadas) pedido\(r.actualizadas == 1 ? "" : "s") \(e.titulo.lowercased())\(r.actualizadas == 1 ? "" : "s").")
            }
            for i in cotizaciones.indices where ids.contains(cotizaciones[i].id) && cotizaciones[i].estado != "cancelada" {
                cotizaciones[i].estadoPedido = e.rawValue
            }
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func vacio(icono: String, titulo: String, texto: String, reintentar: Bool) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icono).font(.system(size: 36)).foregroundStyle(Tema.textoSuave.opacity(0.6))
            Text(titulo).font(.nunito(16, .bold)).foregroundStyle(Tema.texto)
            Text(texto).font(.nunito(13)).foregroundStyle(Tema.textoSuave).multilineTextAlignment(.center)
            if reintentar {
                Button("Reintentar") { Task { await cargar(desdeCero: true) } }
                    .font(.nunito(14, .bold)).foregroundStyle(Tema.rosa).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .tarjeta(relleno: 28)
    }

    private func cargar(desdeCero: Bool) async {
        if cargando && !desdeCero { return }
        cargando = true
        defer { cargando = false }
        let siguiente = desdeCero ? 1 : pagina + 1
        var query = ["page": String(siguiente), "estado": filtro.rawValue, "entrega": entrega.rawValue]
        let q = busqueda.trimmingCharacters(in: .whitespaces)
        if !q.isEmpty { query["q"] = q }

        do {
            let respuesta: ListaCotizaciones = try await APIClient.shared.get("cotizaciones", token: sesion.token, query: query)
            cotizaciones = desdeCero ? respuesta.cotizaciones : cotizaciones + respuesta.cotizaciones
            pagina = respuesta.pagina
            totalPaginas = max(respuesta.totalPaginas, 1)
            error = nil
        } catch is CancellationError {
            return
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

/// Tarjeta .mobile-venta-card
struct TarjetaVenta: View {
    let cotizacion: CotizacionResumen
    /// nil = no se está seleccionando; true/false = casilla marcada o no.
    var seleccionado: Bool? = nil
    let onVer: () -> Void
    /// Cambio rápido del estado del pedido (como el menú de la píldora en la web).
    var onEstado: ((EstadoPedido) -> Void)? = nil

    private var anulada: Bool { cotizacion.estado == "cancelada" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("#\(cotizacion.id)")
                    .font(.nunito(18, .heavy))
                    .strikethrough(anulada)
                Text(cotizacion.cliente ?? "Cliente General")
                    .font(.nunito(16, .heavy))
                    .strikethrough(anulada)
                    .foregroundStyle(anulada ? Tema.textoSuave : Tema.texto)
                Text(fechaCorta)
                    .font(.nunito(12))
                    .foregroundStyle(Tema.textoSuave)
                if let entrega = fechaEntregaTexto {
                    Label(entrega, systemImage: "calendar")
                        .font(.nunito(12, .bold))
                        .foregroundStyle(entregaVencida ? Color.red : Tema.azul)
                        .padding(.top, 2)
                }
            }
            .foregroundStyle(Tema.texto)
                Spacer()
                if let seleccionado {
                    Image(systemName: seleccionado ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 24))
                        .foregroundStyle(anulada ? Tema.borde : (seleccionado ? Tema.rosa : Tema.textoSuave))
                }
            }

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Rotulo(texto: "Pago", icono: "creditcard.fill")
                    ChipPago(estado: cotizacion.estado)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    Rotulo(texto: "Pedido", icono: "shippingbox.fill")
                    if let onEstado, !anulada {
                        Menu {
                            ForEach(EstadoPedido.allCases) { e in
                                Button(e.titulo, systemImage: e.icono) { onEstado(e) }
                            }
                        } label: {
                            PildoraPedido(estado: cotizacion.estadoPedido)
                        }
                        .accessibilityLabel("Cambiar estado del pedido")
                    } else {
                        PildoraPedido(estado: anulada ? "cancelado" : cotizacion.estadoPedido)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
            .background(Tema.caja, in: .rect(cornerRadius: 12))

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Rotulo(texto: "Total")
                    Text(Formato.dinero(cotizacion.total))
                        .font(.nunito(20, .heavy))
                        .strikethrough(anulada)
                        .foregroundStyle(Tema.texto)
                }
                Spacer()
                if let saldo = cotizacion.saldoPendiente, saldo > 0.05, !anulada {
                    ChipResta(monto: saldo)
                }
            }
            .padding(12)
            .background(Tema.caja, in: .rect(cornerRadius: 12))

            Divider()

            Button(action: onVer) {
                Label("Ver", systemImage: "eye.fill")
                    .font(.nunito(14, .bold))
                    .foregroundStyle(Tema.texto)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Tema.tarjeta, in: .rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Tema.borde, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .background(anulada ? Color(claro: 0xFDF2F2, oscuro: 0x2A1E2A) : Tema.tarjeta, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(anulada ? Color(claro: 0xFECACA, oscuro: 0x4C2A35) : Tema.borde, lineWidth: 1))
        .shadow(color: .black.opacity(0.04), radius: 8, y: 3)
        .contentShape(.rect)
        .onTapGesture(perform: onVer)
    }

    private var fechaEntregaDate: Date? { cotizacion.fechaEntrega.flatMap(Formato.parsear) }
    private var fechaEntregaTexto: String? {
        guard !anulada, let f = fechaEntregaDate else { return nil }
        return "Entrega: " + f.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(Locale(identifier: "es_MX")))
    }
    private var entregaVencida: Bool {
        guard let f = fechaEntregaDate else { return false }
        return f < Date() && cotizacion.estadoPedido != "entregado"
    }

    private var fechaCorta: String {
        guard let texto = cotizacion.fecha, let fecha = Formato.parsear(texto) else { return "" }
        return fecha.formatted(.dateTime.day(.twoDigits).month(.twoDigits).year().locale(Locale(identifier: "es_MX")))
    }
}

/// Acomoda los botones en renglones, como flex-wrap en la web.
struct FlujoHorizontal: Layout {
    var espacio: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ancho = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, altoFila: CGFloat = 0, maxX: CGFloat = 0
        for vista in subviews {
            let tam = vista.sizeThatFits(.unspecified)
            if x + tam.width > ancho, x > 0 {
                x = 0; y += altoFila + espacio; altoFila = 0
            }
            x += tam.width + espacio
            maxX = max(maxX, x - espacio)
            altoFila = max(altoFila, tam.height)
        }
        return CGSize(width: maxX, height: y + altoFila)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, altoFila: CGFloat = 0
        for vista in subviews {
            let tam = vista.sizeThatFits(.unspecified)
            if x + tam.width > bounds.maxX, x > bounds.minX {
                x = bounds.minX; y += altoFila + espacio; altoFila = 0
            }
            vista.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(tam))
            x += tam.width + espacio
            altoFila = max(altoFila, tam.height)
        }
    }
}
