import SwiftUI

/// Copia de la vista móvil de templates/historial.html ("Bitácora de Ventas").
struct HistorialView: View {
    @Environment(Sesion.self) private var sesion

    @State private var cotizaciones: [CotizacionResumen] = []
    @State private var filtro: Filtro = .todas
    @State private var busqueda = ""
    @State private var pagina = 1
    @State private var totalPaginas = 1
    @State private var cargando = false
    @State private var error: String?
    @Binding var ruta: [Int]
    /// Cambia cuando el cotizador guarda algo, para recargar la lista.
    var recarga: Int = 0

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

                    if let error, cotizaciones.isEmpty {
                        vacio(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error, reintentar: true)
                    } else if cotizaciones.isEmpty && !cargando {
                        vacio(icono: "doc.text.magnifyingglass", titulo: "No hay registros",
                              texto: "No encontramos ventas o cotizaciones con esos filtros.", reintentar: false)
                    }

                    ForEach(cotizaciones) { c in
                        TarjetaVenta(cotizacion: c) { ruta.append(c.id) }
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
                .padding(.bottom, 24)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .barraMarca()
            .navigationDestination(for: Int.self) { DetalleCotizacionView(id: $0) }
            .refreshable { await cargar(desdeCero: true) }
            .task(id: recarga) { await cargar(desdeCero: true) }
        }
    }

    private var encabezado: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Bitácora de Ventas")
                .font(.nunito(26, .heavy))
                .foregroundStyle(Tema.texto)
            Text("Consulta pedidos, pagos y cotizaciones pasadas.")
                .font(.nunito(13))
                .foregroundStyle(Tema.textoSuave)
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
        var query = ["page": String(siguiente), "estado": filtro.rawValue]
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
    let onVer: () -> Void

    private var anulada: Bool { cotizacion.estado == "cancelada" }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
            }
            .foregroundStyle(Tema.texto)

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Rotulo(texto: "Pago", icono: "creditcard.fill")
                    ChipPago(estado: cotizacion.estado)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    Rotulo(texto: "Pedido", icono: "shippingbox.fill")
                    PildoraPedido(estado: anulada ? "cancelado" : cotizacion.estadoPedido)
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
