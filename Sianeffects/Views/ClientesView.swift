import SwiftUI

// MARK: - Modelos

struct Cliente: Decodable, Identifiable, Hashable {
    let id: Int
    let nombre: String
    let contacto: String
    let plataforma: String
    let notasCliente: String
    let fechaRegistro: String?
    let ventasCount: Int
    let ultimaVenta: String?
    var folios: [Folio]? = nil
    var totalComprado: Double? = nil

    struct Folio: Decodable, Identifiable, Hashable {
        let id: Int
        let fecha: String?
        let total: Double
        let estado: String
        let saldoPendiente: Double
        enum CodingKeys: String, CodingKey {
            case id, fecha, total, estado, saldoPendiente = "saldo_pendiente"
        }
    }

    enum CodingKeys: String, CodingKey {
        case id, nombre, contacto, plataforma, folios
        case notasCliente = "notas_cliente", fechaRegistro = "fecha_registro"
        case ventasCount = "ventas_count", ultimaVenta = "ultima_venta", totalComprado = "total_comprado"
    }

    /// Solo los dígitos del contacto, si parece teléfono (para WhatsApp y llamar).
    var telefono: String? {
        let digitos = contacto.filter(\.isNumber)
        return digitos.count >= 10 ? digitos : nil
    }
}

struct ListaClientes: Decodable { let clientes: [Cliente] }

struct DatosCliente: Encodable {
    var nombre = ""
    var contacto = ""
    var plataforma = ""
    var notas_cliente = ""
}

/// "2026-11-30 14:36" → "30 nov 2026"
private func fechaCorta(_ texto: String?) -> String {
    guard let texto, texto.count >= 10 else { return "Sin ventas" }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd"
    guard let d = f.date(from: String(texto.prefix(10))) else { return texto }
    return d.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_MX")))
}

// MARK: - Lista

/// Igual que /clientes en la web: fichas con contacto, origen y notas, ligadas a los folios.
struct ClientesView: View {
    @Environment(Sesion.self) private var sesion
    @State private var clientes: [Cliente] = []
    @State private var busqueda = ""
    @State private var cargando = true
    @State private var error: String?
    @State private var creando = false
    @State private var avisoPlan = false

    private var proActivo: Bool { sesion.perfil?.plan.proActivo != false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mis clientes").font(.nunito(26, .black)).foregroundStyle(Tema.texto)
                        Text("Fichas ligadas a tus cotizaciones e historial.")
                            .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                    }
                    Spacer()
                    Button {
                        if proActivo { creando = true } else { avisoPlan = true }
                    } label: {
                        Label("Nuevo", systemImage: "plus")
                            .font(.nunito(14, .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Tema.rosa, in: .capsule)
                    }
                }

                campoBusqueda($busqueda, placeholder: "Buscar por nombre, teléfono u origen")

                if cargando && clientes.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
                } else if let error, clientes.isEmpty {
                    mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error) {
                        Task { await cargar() }
                    }
                } else if clientes.isEmpty {
                    mensaje(icono: "person.2.fill",
                            titulo: busqueda.isEmpty ? "Aún no tienes clientes" : "Sin resultados",
                            texto: busqueda.isEmpty
                                ? "Aparecen aquí cuando cobras o cotizas con el nombre del cliente, o cuando los agregas con \"Nuevo\"."
                                : "Prueba con otro nombre, teléfono u origen.")
                } else {
                    Text("\(clientes.count) \(clientes.count == 1 ? "cliente" : "clientes")")
                        .font(.nunito(13, .bold)).foregroundStyle(Tema.textoSuave)
                    LazyVStack(spacing: 10) {
                        ForEach(clientes) { c in
                            NavigationLink {
                                ClienteDetalleView(clienteId: c.id) { await cargar() }
                            } label: { fila(c) }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(14)
        }
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Clientes")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await cargar() }
        .task(id: busqueda) {
            if !busqueda.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await cargar()
        }
        .sheet(isPresented: $creando) {
            ClienteForm(cliente: nil) { _ in await cargar() }
        }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes ver tus clientes, pero para agregarlos o cambiarlos necesitas tu plan activo.")
        }
    }

    private func fila(_ c: Cliente) -> some View {
        HStack(spacing: 12) {
            Text(String(c.nombre.prefix(1)).uppercased())
                .font(.nunito(18, .black))
                .foregroundStyle(Tema.rosa)
                .frame(width: 42, height: 42)
                .background(Tema.rosaSuave, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(c.nombre).font(.nunito(16, .heavy)).foregroundStyle(Tema.texto).lineLimit(1)
                HStack(spacing: 10) {
                    if !c.contacto.isEmpty {
                        Label(c.contacto, systemImage: "phone.fill").lineLimit(1)
                    }
                    if !c.plataforma.isEmpty {
                        Label(c.plataforma, systemImage: "megaphone.fill").lineLimit(1)
                    }
                }
                .font(.nunito(12, .semibold)).foregroundStyle(Tema.textoSuave)
                Text("Última venta: \(fechaCorta(c.ultimaVenta))")
                    .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            }
            Spacer(minLength: 4)
            VStack(spacing: 0) {
                Text("\(c.ventasCount)").font(.nunito(18, .black)).foregroundStyle(Tema.texto)
                Text(c.ventasCount == 1 ? "folio" : "folios").font(.nunito(11, .bold)).foregroundStyle(Tema.textoSuave)
            }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.textoSuave)
        }
        .tarjeta(relleno: 14)
    }

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            let q = busqueda.trimmingCharacters(in: .whitespaces)
            let r: ListaClientes = try await APIClient.shared.get(
                "clientes", token: sesion.token, query: q.isEmpty ? [:] : ["q": q])
            clientes = r.clientes
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }
}

// MARK: - Detalle

struct ClienteDetalleView: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss
    let clienteId: Int
    var alCambiar: () async -> Void

    @State private var cliente: Cliente?
    @State private var error: String?
    @State private var editando = false
    @State private var confirmarBorrar = false
    @State private var avisoPlan = false
    @State private var borrando = false

    private var proActivo: Bool { sesion.perfil?.plan.proActivo != false }

    var body: some View {
        ScrollView {
            if let c = cliente {
                VStack(alignment: .leading, spacing: 14) {
                    encabezado(c)
                    if let tel = c.telefono { botonesContacto(tel) }
                    datos(c)
                    folios(c)
                    Button(role: .destructive) {
                        if proActivo { confirmarBorrar = true } else { avisoPlan = true }
                    } label: {
                        if borrando { ProgressView() } else { Label("Eliminar cliente", systemImage: "trash") }
                    }
                    .buttonStyle(BotonContorno(color: Color(hex: 0xDC3545)))
                }
                .padding(14)
            } else if let error {
                mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error) {
                    Task { await cargar() }
                }
                .padding(.top, 60)
            } else {
                ProgressView().padding(.top, 60)
            }
        }
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Cliente")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if cliente != nil {
                Button("Editar") { if proActivo { editando = true } else { avisoPlan = true } }
            }
        }
        .refreshable { await cargar() }
        .task { await cargar() }
        .sheet(isPresented: $editando) {
            if let cliente {
                ClienteForm(cliente: cliente) { nuevo in
                    self.cliente = nuevo
                    await alCambiar()
                }
            }
        }
        .confirmationDialog("¿Eliminar este cliente?", isPresented: $confirmarBorrar, titleVisibility: .visible) {
            Button("Eliminar", role: .destructive) { Task { await borrar() } }
        } message: {
            Text("Sus folios se conservan, pero dejan de estar ligados a su ficha.")
        }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes ver tus clientes, pero para cambiarlos necesitas tu plan activo.")
        }
    }

    private func encabezado(_ c: Cliente) -> some View {
        HStack(spacing: 14) {
            Text(String(c.nombre.prefix(1)).uppercased())
                .font(.nunito(26, .black))
                .foregroundStyle(Tema.rosa)
                .frame(width: 58, height: 58)
                .background(Tema.rosaSuave, in: .circle)
            VStack(alignment: .leading, spacing: 3) {
                Text(c.nombre).font(.nunito(22, .black)).foregroundStyle(Tema.texto)
                if let r = c.fechaRegistro {
                    Text("Cliente desde \(fechaCorta(r))").font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                }
            }
            Spacer()
        }
        .tarjeta()
    }

    private func botonesContacto(_ tel: String) -> some View {
        // Números de 10 dígitos se toman como de México (+52) para WhatsApp
        let wa = tel.count == 10 ? "52\(tel)" : tel
        return HStack(spacing: 10) {
            if let url = URL(string: "https://wa.me/\(wa)") {
                Link(destination: url) {
                    Label("WhatsApp", systemImage: "message.fill")
                }
                .buttonStyle(BotonPildora(fondo: Color(hex: 0x25D366), sombra: false))
            }
            if let url = URL(string: "tel:\(tel)") {
                Link(destination: url) {
                    Label("Llamar", systemImage: "phone.fill")
                }
                .buttonStyle(BotonPildora(fondo: Tema.azul, sombra: false))
            }
        }
    }

    private func datos(_ c: Cliente) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                cifra("Folios", "\(c.ventasCount)")
                cifra("Comprado", Formato.dinero(c.totalComprado))
                cifra("Última", fechaCorta(c.ultimaVenta))
            }
            renglon("Contacto", c.contacto.isEmpty ? "Sin contacto" : c.contacto, icono: "phone.fill")
            renglon("Origen", c.plataforma.isEmpty ? "Sin origen" : c.plataforma, icono: "megaphone.fill")
            renglon("Notas", c.notasCliente.isEmpty ? "Sin notas" : c.notasCliente, icono: "note.text")
        }
        .tarjeta()
    }

    private func cifra(_ titulo: String, _ valor: String) -> some View {
        VStack(spacing: 2) {
            Text(valor).font(.nunito(15, .black)).foregroundStyle(Tema.texto)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(titulo).font(.nunito(11, .bold)).foregroundStyle(Tema.textoSuave)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Tema.caja, in: .rect(cornerRadius: 10))
    }

    private func renglon(_ titulo: String, _ valor: String, icono: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icono).foregroundStyle(Tema.rosa).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(titulo).font(.nunito(12, .bold)).foregroundStyle(Tema.textoSuave)
                Text(valor).font(.nunito(15, .semibold)).foregroundStyle(Tema.texto)
                    .textSelection(.enabled)
            }
            Spacer()
        }
    }

    @ViewBuilder
    private func folios(_ c: Cliente) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Folios").font(.nunito(17, .heavy)).foregroundStyle(Tema.texto)
            if let lista = c.folios, !lista.isEmpty {
                ForEach(lista) { f in
                    NavigationLink {
                        DetalleCotizacionView(id: f.id, alCambiar: { Task { await cargar() } })
                    } label: {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("#\(String(format: "%04d", f.id))").font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                                    .strikethrough(f.estado == "cancelada")
                                Text(fechaCorta(f.fecha)).font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(Formato.dinero(f.total)).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                                ChipPago(estado: f.estado)
                            }
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.textoSuave)
                        }
                        .padding(12)
                        .background(Tema.caja, in: .rect(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Text("Todavía no tiene folios ligados.").font(.nunito(14)).foregroundStyle(Tema.textoSuave)
            }
        }
        .tarjeta()
    }

    private func cargar() async {
        do {
            cliente = try await APIClient.shared.get("clientes/\(clienteId)", token: sesion.token)
            error = nil
        } catch is CancellationError {
        } catch {
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }

    private func borrar() async {
        borrando = true
        defer { borrando = false }
        do {
            let _: Vacio = try await APIClient.shared.delete("clientes/\(clienteId)", token: sesion.token, cuerpo: Vacio())
            await alCambiar()
            dismiss()
        } catch {
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }
}

// MARK: - Formulario

struct ClienteForm: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss
    let cliente: Cliente?
    var alGuardar: (Cliente) async -> Void

    @State private var datos = DatosCliente()
    @State private var guardando = false
    @State private var error: String?

    private let origenes = ["WhatsApp", "Instagram", "Facebook", "TikTok", "Recomendación", "Tienda"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    campo("Nombre *", texto: $datos.nombre, placeholder: "Ej. Ana López", max: 120)
                        .textContentType(.name)
                    campo("Teléfono o contacto", texto: $datos.contacto, placeholder: "Ej. 55 1234 5678", max: 60)
                        .keyboardType(.phonePad)
                    VStack(alignment: .leading, spacing: 6) {
                        campo("¿De dónde llegó?", texto: $datos.plataforma, placeholder: "Ej. Instagram", max: 80)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(origenes, id: \.self) { o in
                                    Button(o) { datos.plataforma = o }
                                        .font(.nunito(13, .bold))
                                        .foregroundStyle(datos.plataforma == o ? .white : Tema.texto)
                                        .padding(.horizontal, 12).padding(.vertical, 7)
                                        .background(datos.plataforma == o ? Tema.rosa : Tema.tarjeta, in: .capsule)
                                        .overlay(Capsule().stroke(Tema.borde, lineWidth: datos.plataforma == o ? 0 : 1))
                                }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notas").etiquetaCampo()
                        TextField("Gustos, tallas, direcciones…", text: $datos.notas_cliente, axis: .vertical)
                            .lineLimit(3...6)
                            .font(.nunito(16))
                            .padding(12)
                            .campo()
                        Text("\(datos.notas_cliente.count)/500").font(.nunito(11)).foregroundStyle(Tema.textoSuave)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    if let error {
                        Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    }
                }
                .padding(16)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle(cliente == nil ? "Nuevo cliente" : "Editar cliente")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if guardando {
                        ProgressView()
                    } else {
                        Button("Guardar") { Task { await guardar() } }
                            .disabled(datos.nombre.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onAppear {
                if let c = cliente {
                    datos = DatosCliente(nombre: c.nombre, contacto: c.contacto,
                                         plataforma: c.plataforma, notas_cliente: c.notasCliente)
                }
            }
        }
    }

    private func campo(_ titulo: String, texto: Binding<String>, placeholder: String, max: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titulo).etiquetaCampo()
            TextField(placeholder, text: texto)
                .font(.nunito(16))
                .padding(12)
                .campo()
                .onChange(of: texto.wrappedValue) { _, nuevo in
                    if nuevo.count > max { texto.wrappedValue = String(nuevo.prefix(max)) }
                }
        }
    }

    private func guardar() async {
        guardando = true
        defer { guardando = false }
        do {
            let r: Cliente
            if let c = cliente {
                r = try await APIClient.shared.put("clientes/\(c.id)", token: sesion.token, cuerpo: datos)
            } else {
                r = try await APIClient.shared.post("clientes", token: sesion.token, cuerpo: datos)
            }
            await alGuardar(r)
            dismiss()
        } catch {
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }
}
