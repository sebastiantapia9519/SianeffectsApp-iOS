import SwiftUI

/// Inventario como en el menú de la web: Materiales, Equipos y Recetas.
struct InventarioView: View {
    enum Seccion: String, CaseIterable, Identifiable {
        case materiales = "Materiales", equipos = "Equipos", recetas = "Recetas"
        var id: String { rawValue }

        var icono: String {
            switch self {
            case .materiales: "shippingbox.fill"
            case .equipos: "gearshape.2.fill"
            case .recetas: "book.closed.fill"
            }
        }
    }

    /// "Usar en cotizador" desde una receta.
    var usarReceta: (RecetaResumen) -> Void = { _ in }

    @State private var seccion: Seccion = .materiales

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ForEach(Seccion.allCases) { s in
                        let activa = s == seccion
                        Button {
                            seccion = s
                        } label: {
                            Label(s.rawValue, systemImage: s.icono)
                                .font(.nunito(14, .heavy))
                                .labelStyle(EtiquetaCompacta())
                                .foregroundStyle(activa ? .white : Tema.textoSuave)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(activa ? Tema.rosa : Tema.tarjeta, in: .capsule)
                                .overlay(Capsule().stroke(activa ? Tema.rosa : Tema.borde, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(activa ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                switch seccion {
                case .materiales: MaterialesLista()
                case .equipos: EquiposLista()
                case .recetas: RecetasLista(usarReceta: usarReceta)
                }
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .barraMarca()
        }
    }
}

/// Ícono y texto más juntos para que quepan las tres pestañas.
struct EtiquetaCompacta: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 12))
            configuration.title.lineLimit(1).minimumScaleFactor(0.85)
        }
    }
}

// MARK: - Materiales

struct MaterialesLista: View {
    @Environment(Sesion.self) private var sesion

    @State private var materiales: [MaterialDetalle] = []
    @State private var inventarioActivo = false
    @State private var busqueda = ""
    @State private var cargando = false
    @State private var error: String?
    @State private var editando: MaterialDetalle?
    @State private var creando = false
    @State private var avisoPlan = false
    @State private var comprando: MaterialDetalle?
    @State private var mermando: MaterialDetalle?
    @State private var verHistorial = false
    @State private var filtroStock: FiltroStock = .todos
    @State private var aviso: String?

    enum FiltroStock: String, CaseIterable, Identifiable {
        case todos = "Todos", bajo = "Stock bajo", agotado = "Agotados"
        var id: String { rawValue }
        var icono: String? {
            switch self {
            case .todos: nil
            case .bajo: "exclamationmark.triangle.fill"
            case .agotado: "xmark.circle.fill"
            }
        }
        var color: Color {
            switch self {
            case .todos: Tema.rosa
            case .bajo: Color(hex: 0xD97706)
            case .agotado: Color(hex: 0xDC3545)
            }
        }
    }

    private var filtrados: [MaterialDetalle] {
        let q = busqueda.trimmingCharacters(in: .whitespaces).lowercased()
        return materiales.filter { m in
            let pasaStock = switch filtroStock {
            case .todos: true
            case .bajo: m.stockActual > 0 && m.stockActual <= m.stockMinimo
            case .agotado: m.stockActual <= 0
            }
            return pasaStock && (q.isEmpty || m.nombre.lowercased().contains(q))
        }
    }

    private var bloqueado: Bool { sesion.perfil?.plan.proActivo == false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                encabezado(
                    titulo: "Mis Materiales",
                    subtitulo: "Lo que compras para fabricar. El precio por unidad se calcula solo.",
                    boton: "Nuevo material"
                ) { abrirNuevo() }

                campoBusqueda($busqueda, placeholder: "Buscar material...")

                if inventarioActivo && !materiales.isEmpty {
                    controlesStock
                }

                if materiales.isEmpty && cargando {
                    cargandoTarjeta()
                } else if let error, materiales.isEmpty {
                    mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error) { Task { await cargar() } }
                } else if materiales.isEmpty {
                    mensaje(icono: "shippingbox", titulo: "Aún no tienes materiales",
                            texto: "Agrega lo que compras (tazas, vinil, tinta…) para poder cotizar.")
                }

                if !materiales.isEmpty && filtrados.isEmpty && filtroStock != .todos {
                    mensaje(icono: "checkmark.seal", titulo: "Nada por aquí",
                            texto: filtroStock == .agotado ? "No tienes materiales agotados." : "Ningún material tiene stock bajo.")
                }

                ForEach(filtrados) { m in
                    TarjetaMaterial(
                        material: m, mostrarStock: inventarioActivo,
                        alMerma: { if bloqueado { avisoPlan = true } else { mermando = m } },
                        alCompra: { if bloqueado { avisoPlan = true } else { comprando = m } }
                    )
                    .onTapGesture { editando = m }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .overlay(alignment: .bottom) {
            if let aviso {
                Label(aviso, systemImage: "checkmark.circle.fill")
                    .font(.nunito(14, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Tema.verde, in: .rect(cornerRadius: 14))
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 90)
                    .onTapGesture { withAnimation { self.aviso = nil } }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .refreshable { await cargar() }
        .task { await cargar() }
        .sheet(isPresented: $creando) {
            MaterialForm(material: nil, mostrarStock: inventarioActivo) { await cargar() }
        }
        .sheet(item: $editando) { m in
            MaterialForm(material: m, mostrarStock: inventarioActivo) { await cargar() }
        }
        .sheet(item: $comprando) { m in
            CompraSheet(material: m) { nuevo in
                let suma = nuevo.stockActual - m.stockActual
                actualizar(nuevo, aviso: "+\(cantidadTexto(suma)) \(nuevo.unidadCorta) de \(nuevo.nombre). Ahora tienes \(cantidadTexto(nuevo.stockActual)).")
            }
        }
        .sheet(item: $mermando) { m in
            MermaSheet(material: m) { nuevo in
                let resta = m.stockActual - nuevo.stockActual
                actualizar(nuevo, aviso: "Merma de \(cantidadTexto(resta)) \(nuevo.unidadCorta) en \(nuevo.nombre). Quedan \(cantidadTexto(nuevo.stockActual)).")
            }
        }
        .sheet(isPresented: $verHistorial) { MovimientosView() }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes ver tus materiales, pero para agregar o cambiarlos necesitas tu plan activo.")
        }
    }

    private var controlesStock: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                ForEach(FiltroStock.allCases) { f in
                    let activo = f == filtroStock
                    Button {
                        withAnimation(.snappy) { filtroStock = f }
                    } label: {
                        HStack(spacing: 4) {
                            if let icono = f.icono { Image(systemName: icono).font(.system(size: 10)) }
                            Text(f.rawValue).lineLimit(1)
                        }
                        .font(.nunito(13, .heavy))
                        .foregroundStyle(activo ? .white : f.color)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(activo ? f.color : Tema.tarjeta, in: .capsule)
                        .overlay(Capsule().stroke(f.color.opacity(activo ? 1 : 0.6), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(activo ? .isSelected : [])
                }
                Spacer(minLength: 0)
                Button { verHistorial = true } label: {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Tema.textoSuave)
                        .frame(width: 36, height: 36)
                        .background(Tema.tarjeta, in: .circle)
                        .overlay(Circle().stroke(Tema.borde, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Historial de movimientos")
            }
        }
    }

    private func actualizar(_ nuevo: MaterialDetalle, aviso texto: String) {
        if let i = materiales.firstIndex(where: { $0.id == nuevo.id }) { materiales[i] = nuevo }
        withAnimation { aviso = texto }
        Task {
            try? await Task.sleep(for: .seconds(4))
            withAnimation { if aviso == texto { aviso = nil } }
        }
    }

    private func abrirNuevo() {
        if sesion.perfil?.plan.proActivo == false { avisoPlan = true } else { creando = true }
    }

    private func cargar() async {
        guard !cargando else { return }
        cargando = true
        defer { cargando = false }
        do {
            let lista: ListaMateriales = try await APIClient.shared.get("materiales", token: sesion.token)
            materiales = lista.materiales
            if let config: ConfiguracionNegocio = try? await APIClient.shared.get("configuracion", token: sesion.token) {
                inventarioActivo = config.inventarioActivo
            }
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

struct TarjetaMaterial: View {
    let material: MaterialDetalle
    let mostrarStock: Bool
    var alMerma: (() -> Void)? = nil
    var alCompra: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            fila
            if mostrarStock, let alMerma, let alCompra {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("EN STOCK").font(.nunito(10, .heavy)).tracking(0.5).foregroundStyle(Tema.textoSuave)
                        stock
                    }
                    Spacer()
                    botonStock("minus", color: Color(hex: 0xDC3545), etiqueta: "Registrar merma", accion: alMerma)
                    botonStock("plus", color: Tema.verde, etiqueta: "Registrar compra", accion: alCompra)
                }
                .padding(.top, 10)
                .overlay(alignment: .top) { Rectangle().fill(Tema.borde).frame(height: 1) }
            }
        }
        .tarjeta(relleno: 14)
        .contentShape(.rect)
    }

    private func botonStock(_ icono: String, color: Color, etiqueta: String, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            Image(systemName: icono)
                .font(.system(size: 16, weight: .heavy))
                .foregroundStyle(color)
                .frame(width: 40, height: 40)
                .background(color.opacity(0.12), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(etiqueta)
    }

    private var fila: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 18))
                .foregroundStyle(Tema.rosa)
                .frame(width: 42, height: 42)
                .background(Tema.rosaSuave, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(material.nombre).font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                Text("Paquete: \(Formato.dinero(material.precioCompra)) / \(material.cantidadPaquete.formatted()) \(material.unidadCorta)")
                    .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                if mostrarStock && alCompra == nil {
                    stock
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Formato.dinero(material.precioUnitario))
                    .font(.nunito(17, .heavy)).foregroundStyle(Tema.turquesaOscuro)
                Text("por \(material.unidadCorta)").font(.nunito(11, .bold)).foregroundStyle(Tema.textoSuave)
            }
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Tema.textoSuave.opacity(0.6))
        }
    }

    @ViewBuilder private var stock: some View {
        let s = material.stockActual
        if s <= 0 {
            Label("Agotado", systemImage: "exclamationmark.circle.fill")
                .font(.nunito(11, .heavy)).foregroundStyle(Color(hex: 0xDC2626))
        } else if s <= material.stockMinimo {
            Label("Stock bajo: \(s.formatted(.number.precision(.fractionLength(0...2)))) \(material.unidadCorta)", systemImage: "exclamationmark.triangle.fill")
                .font(.nunito(11, .heavy)).foregroundStyle(Color(hex: 0xD97706))
        } else {
            Text("\(alCompra == nil ? "Stock: " : "")\(s.formatted(.number.precision(.fractionLength(0...2)))) \(material.unidadCorta)")
                .font(.nunito(11, .bold)).foregroundStyle(Tema.verde)
        }
    }
}

struct MaterialForm: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let material: MaterialDetalle?
    let mostrarStock: Bool
    let alGuardar: () async -> Void

    @State private var nombre = ""
    @State private var precioCompra: Double = 0
    @State private var cantidadPaquete: Double = 1
    @State private var unidad = "pieza"
    @State private var stockMinimo: Double = 5
    @State private var guardando = false
    @State private var error: String?
    @State private var recetasQueLoUsan: [String] = []
    @State private var confirmarBorrar = false
    @State private var verMovimientos = false

    private let unidades: [(String, String)] = [
        ("pieza", "Pieza"), ("g", "Gramos"), ("kg", "Kilos"), ("ml", "Mililitros"), ("l", "Litros"), ("cm", "Centímetros"), ("m", "Metros"),
    ]

    private var precioUnitario: Double { cantidadPaquete > 0 ? precioCompra / cantidadPaquete : 0 }
    private var unidadCorta: String { unidad == "pieza" ? "pza" : unidad }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nombre del material").etiquetaCampo()
                        TextField("Ej. Taza blanca 11oz", text: $nombre).font(.nunito(16, .semibold)).campo()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("¿En qué unidad lo usas?").etiquetaCampo()
                        Picker("Unidad", selection: $unidad) {
                            ForEach(unidades, id: \.0) { Text($0.1).tag($0.0) }
                            if !unidades.contains(where: { $0.0 == unidad }) {
                                Text(unidad).tag(unidad)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(Tema.texto)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .campo()
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Text("¿Cómo lo compras?").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                        CampoNumero(titulo: "Precio del paquete ($)", valor: $precioCompra)
                        CampoNumero(titulo: "Trae (\(unidadCorta))", valor: $cantidadPaquete)
                        HStack {
                            Text("Precio por \(unidadCorta)").font(.nunito(15, .bold)).foregroundStyle(Tema.textoSuave)
                            Spacer()
                            Text(Formato.dinero(precioUnitario)).font(.nunito(20, .heavy)).foregroundStyle(Tema.turquesa)
                        }
                    }
                    .caja()

                    if mostrarStock {
                        VStack(alignment: .leading, spacing: 6) {
                            CampoNumero(titulo: "Avisarme cuando queden (\(unidadCorta))", valor: $stockMinimo)
                            Text("Las compras y mermas se registran con los botones + y − de cada material.")
                                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                            if material != nil {
                                Button { verMovimientos = true } label: {
                                    Label("Ver movimientos de este material", systemImage: "clock.arrow.circlepath")
                                        .font(.nunito(14, .bold))
                                }
                                .tint(Tema.azul)
                                .padding(.top, 4)
                            }
                        }
                        .caja()
                    }

                    if let error {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                            ForEach(recetasQueLoUsan, id: \.self) { Text("• \($0)").font(.nunito(13)).foregroundStyle(Tema.texto) }
                        }
                    }

                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Label("Guardar material", systemImage: "checkmark") }
                    }
                    .buttonStyle(BotonPildora(fondo: Tema.turquesa))
                    .disabled(nombre.trimmingCharacters(in: .whitespaces).isEmpty || cantidadPaquete <= 0 || guardando)

                    if material != nil {
                        Button(role: .destructive) {
                            confirmarBorrar = true
                        } label: {
                            Label("Eliminar material", systemImage: "trash.fill")
                        }
                        .buttonStyle(BotonContorno(color: Color(hex: 0xDC3545)))
                    }
                }
                .padding(16)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle(material == nil ? "Nuevo material" : "Editar material")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .alert("¿Eliminar \(material?.nombre ?? "")?", isPresented: $confirmarBorrar) {
                Button("Cancelar", role: .cancel) {}
                Button("Eliminar", role: .destructive) { Task { await eliminar() } }
            }
            .onAppear(perform: cargarValores)
            .sheet(isPresented: $verMovimientos) { MovimientosView(material: material) }
        }
    }

    private func cargarValores() {
        guard let m = material, nombre.isEmpty else { return }
        nombre = m.nombre
        precioCompra = m.precioCompra
        cantidadPaquete = m.cantidadPaquete
        unidad = m.unidad
        stockMinimo = m.stockMinimo
    }

    private struct Cuerpo: Encodable {
        let nombre: String
        let precio_compra: Double
        let cantidad_paquete: Double
        let unidad: String
        let stock_minimo: Double
    }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        let cuerpo = Cuerpo(nombre: nombre.trimmingCharacters(in: .whitespaces), precio_compra: precioCompra,
                            cantidad_paquete: cantidadPaquete, unidad: unidad, stock_minimo: stockMinimo)
        do {
            if let m = material {
                let _: MaterialDetalle = try await APIClient.shared.put("materiales/\(m.id)", token: sesion.token, cuerpo: cuerpo)
            } else {
                let _: MaterialDetalle = try await APIClient.shared.post("materiales", token: sesion.token, cuerpo: cuerpo)
            }
            sesion.versionCatalogo += 1
            await alGuardar()
            dismiss()
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func eliminar() async {
        guard let m = material else { return }
        error = nil
        do {
            let _: OkRespuesta = try await APIClient.shared.delete("materiales/\(m.id)", token: sesion.token, cuerpo: Vacio())
            sesion.versionCatalogo += 1
            await alGuardar()
            dismiss()
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
            recetasQueLoUsan = (error as? APIError)?.recetas ?? []
        }
    }
}

// MARK: - Equipos

struct EquiposLista: View {
    @Environment(Sesion.self) private var sesion

    @State private var equipos: [Equipo] = []
    @State private var cargando = false
    @State private var error: String?
    @State private var editando: Equipo?
    @State private var creando = false
    @State private var avisoPlan = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                encabezado(
                    titulo: "Maquinaria y Procesos",
                    subtitulo: "Cuánto se desgasta cada equipo por uso. Se suma al costo de tus productos.",
                    boton: "Nuevo equipo"
                ) {
                    if sesion.perfil?.plan.proActivo == false { avisoPlan = true } else { creando = true }
                }

                if equipos.isEmpty && cargando {
                    cargandoTarjeta()
                } else if let error, equipos.isEmpty {
                    mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error) { Task { await cargar() } }
                } else if equipos.isEmpty {
                    mensaje(icono: "gearshape.2", titulo: "Aún no tienes equipos",
                            texto: "Registra tu plancha, impresora o plotter para incluir su desgaste.")
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(equipos) { eq in
                        VStack(alignment: .leading, spacing: 8) {
                            Image(systemName: "gearshape.2.fill")
                                .foregroundStyle(Tema.turquesaOscuro)
                                .frame(width: 36, height: 36)
                                .background(Tema.turquesa.opacity(0.15), in: .rect(cornerRadius: 10))
                            Text(eq.nombre).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto).lineLimit(2)
                            Text("+ \(Formato.dinero(eq.costoPorUso))").font(.nunito(14, .heavy)).foregroundStyle(Tema.verde)
                            Text("por uso").font(.nunito(11)).foregroundStyle(Tema.textoSuave)
                        }
                        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
                        .tarjeta(relleno: 14)
                        .contentShape(.rect)
                        .onTapGesture { editando = eq }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .refreshable { await cargar() }
        .task { await cargar() }
        .sheet(isPresented: $creando) { EquipoForm(equipo: nil) { await cargar() } }
        .sheet(item: $editando) { eq in EquipoForm(equipo: eq) { await cargar() } }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes ver tus equipos, pero para agregar o cambiarlos necesitas tu plan activo.")
        }
    }

    private func cargar() async {
        guard !cargando else { return }
        cargando = true
        defer { cargando = false }
        do {
            let lista: ListaEquipos = try await APIClient.shared.get("equipos", token: sesion.token)
            equipos = lista.equipos
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

struct EquipoForm: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let equipo: Equipo?
    let alGuardar: () async -> Void

    @State private var nombre = ""
    @State private var costo: Double = 0
    @State private var precioEquipo: Double = 0
    @State private var usosVida: Double = 0
    @State private var guardando = false
    @State private var error: String?
    @State private var confirmarBorrar = false
    @State private var recetasQueLoUsan: [String] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nombre del equipo").etiquetaCampo()
                        TextField("Ej. Plancha para tazas", text: $nombre).font(.nunito(16, .semibold)).campo()
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        CampoNumero(titulo: "Costo por uso ($)", valor: $costo)
                        Text("Lo que se suma al costo cada vez que usas este equipo en un producto.")
                            .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                    .caja()

                    VStack(alignment: .leading, spacing: 10) {
                        Label("¿No sabes cuánto poner? Calcúlalo", systemImage: "lightbulb.fill")
                            .font(.nunito(14, .bold)).foregroundStyle(Tema.ambar)
                        CampoNumero(titulo: "Lo que te costó ($)", valor: $precioEquipo)
                        CampoNumero(titulo: "Usos que aguanta", valor: $usosVida)
                        Button {
                            if usosVida > 0 { costo = (precioEquipo / usosVida * 100).rounded() / 100 }
                        } label: {
                            Text(usosVida > 0 ? "Usar \(Formato.dinero(precioEquipo / usosVida)) por uso" : "Usar resultado")
                                .font(.nunito(14, .heavy))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Tema.ambar, in: .capsule)
                        }
                        .buttonStyle(.plain)
                        .disabled(usosVida <= 0 || precioEquipo <= 0)
                        .opacity(usosVida <= 0 || precioEquipo <= 0 ? 0.5 : 1)
                    }
                    .caja()

                    if let error {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                            ForEach(recetasQueLoUsan, id: \.self) { Text("• \($0)").font(.nunito(13)).foregroundStyle(Tema.texto) }
                        }
                    }

                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Label("Guardar equipo", systemImage: "checkmark") }
                    }
                    .buttonStyle(BotonPildora(fondo: Tema.turquesa))
                    .disabled(nombre.trimmingCharacters(in: .whitespaces).isEmpty || guardando)

                    if equipo != nil {
                        Button(role: .destructive) {
                            confirmarBorrar = true
                        } label: {
                            Label("Eliminar equipo", systemImage: "trash.fill")
                        }
                        .buttonStyle(BotonContorno(color: Color(hex: 0xDC3545)))
                    }
                }
                .padding(16)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle(equipo == nil ? "Nuevo equipo" : "Editar equipo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .alert("¿Eliminar \(equipo?.nombre ?? "")?", isPresented: $confirmarBorrar) {
                Button("Cancelar", role: .cancel) {}
                Button("Eliminar", role: .destructive) { Task { await eliminar() } }
            }
            .onAppear {
                if let e = equipo, nombre.isEmpty { nombre = e.nombre; costo = e.costoPorUso }
            }
        }
    }

    private struct Cuerpo: Encodable { let nombre: String; let costo_por_uso: Double }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        let cuerpo = Cuerpo(nombre: nombre.trimmingCharacters(in: .whitespaces), costo_por_uso: costo)
        do {
            if let e = equipo {
                let _: Equipo = try await APIClient.shared.put("equipos/\(e.id)", token: sesion.token, cuerpo: cuerpo)
            } else {
                let _: Equipo = try await APIClient.shared.post("equipos", token: sesion.token, cuerpo: cuerpo)
            }
            sesion.versionCatalogo += 1
            await alGuardar()
            dismiss()
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func eliminar() async {
        guard let e = equipo else { return }
        error = nil
        do {
            let _: OkRespuesta = try await APIClient.shared.delete("equipos/\(e.id)", token: sesion.token, cuerpo: Vacio())
            sesion.versionCatalogo += 1
            await alGuardar()
            dismiss()
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
            recetasQueLoUsan = (error as? APIError)?.recetas ?? []
        }
    }
}

// MARK: - Piezas compartidas

@MainActor
func encabezado(titulo: String, subtitulo: String, boton: String, accion: @escaping () -> Void) -> some View {
    VStack(alignment: .leading, spacing: 10) {
        Text(titulo).font(.nunito(26, .heavy)).foregroundStyle(Tema.texto)
        Text(subtitulo).font(.nunito(13)).foregroundStyle(Tema.textoSuave)
        Button(action: accion) {
            Label(boton, systemImage: "plus.circle.fill")
        }
        .buttonStyle(BotonPildora(fondo: Tema.rosa))
        .padding(.top, 4)
    }
    .padding(.top, 4)
}

@MainActor
func campoBusqueda(_ texto: Binding<String>, placeholder: String) -> some View {
    HStack(spacing: 10) {
        Image(systemName: "magnifyingglass").foregroundStyle(Tema.textoSuave)
        TextField(placeholder, text: texto).font(.nunito(16))
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .background(Tema.tarjeta, in: .rect(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Tema.borde, lineWidth: 1))
}

@MainActor
func mensaje(icono: String, titulo: String, texto: String, reintentar: (() -> Void)? = nil) -> some View {
    VStack(spacing: 8) {
        Image(systemName: icono).font(.system(size: 34)).foregroundStyle(Tema.textoSuave.opacity(0.6))
        Text(titulo).font(.nunito(16, .bold)).foregroundStyle(Tema.texto)
        Text(texto).font(.nunito(13)).foregroundStyle(Tema.textoSuave).multilineTextAlignment(.center)
        if let reintentar {
            Button("Reintentar", systemImage: "arrow.clockwise", action: reintentar)
                .font(.nunito(14, .heavy))
                .foregroundStyle(Tema.rosa)
                .padding(.top, 4)
        }
    }
    .frame(maxWidth: .infinity)
    .tarjeta(relleno: 26)
}

@MainActor
func cargandoTarjeta() -> some View {
    VStack(spacing: 10) {
        ProgressView().controlSize(.large)
        Text("Cargando…").font(.nunito(13, .semibold)).foregroundStyle(Tema.textoSuave)
    }
    .frame(maxWidth: .infinity)
    .tarjeta(relleno: 26)
}
