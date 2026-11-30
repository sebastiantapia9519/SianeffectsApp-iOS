import SwiftUI

// MARK: - Lista (como templates/recetas.html)

struct RecetasLista: View {
    @Environment(Sesion.self) private var sesion

    /// "Usar" lleva la receta al cotizador, igual que el botón de la web.
    let usarReceta: (RecetaResumen) -> Void

    @State private var recetas: [RecetaCompleta] = []
    @State private var busqueda = ""
    @State private var cargando = false
    @State private var error: String?
    @State private var editando: RecetaCompleta?
    @State private var creando = false
    @State private var avisoPlan = false

    private var filtradas: [RecetaCompleta] {
        let q = busqueda.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? recetas : recetas.filter { $0.nombre.lowercased().contains(q) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                encabezado(
                    titulo: "Mis Recetas",
                    subtitulo: "Tus productos armados: qué materiales y equipos lleva cada uno.",
                    boton: "Nueva receta"
                ) {
                    if sesion.perfil?.plan.proActivo == false { avisoPlan = true } else { creando = true }
                }

                campoBusqueda($busqueda, placeholder: "Buscar receta...")

                if recetas.isEmpty && cargando {
                    cargandoTarjeta()
                } else if let error, recetas.isEmpty {
                    mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error) { Task { await cargar() } }
                } else if recetas.isEmpty {
                    mensaje(icono: "book.closed", titulo: "Aún no tienes recetas",
                            texto: "Guarda tus productos (taza, playera, termo…) para cotizarlos en un toque.")
                }

                ForEach(filtradas) { receta in
                    TarjetaReceta(receta: receta) { usarReceta(receta.resumen) }
                        .onTapGesture { editando = receta }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 24)
        }
        .refreshable { await cargar() }
        .task(id: sesion.versionCatalogo) { await cargar() }
        .sheet(isPresented: $creando) { RecetaForm(receta: nil) { await cargar() } }
        .sheet(item: $editando) { r in RecetaForm(receta: r) { await cargar() } }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes ver tus recetas, pero para crear o cambiarlas necesitas tu plan activo.")
        }
    }

    private func cargar() async {
        guard !cargando else { return }
        cargando = true
        defer { cargando = false }
        do {
            let lista: ListaRecetas = try await APIClient.shared.get("recetas", token: sesion.token)
            recetas = lista.recetas
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

struct TarjetaReceta: View {
    let receta: RecetaCompleta
    let usar: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "book.closed.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(Tema.rosa)
                    .frame(width: 42, height: 42)
                    .background(Tema.rosaSuave, in: .rect(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(receta.nombre).font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                    Text(detalle).font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Formato.dinero(receta.costoBase)).font(.nunito(17, .heavy)).foregroundStyle(Tema.turquesaOscuro)
                    Text("costo base").font(.nunito(11, .bold)).foregroundStyle(Tema.textoSuave)
                }
            }

            if !receta.materiales.isEmpty {
                Text(receta.materiales.map { "\($0.nombre) ×\(Formato.cantidad($0.cantidad))" }.joined(separator: " · "))
                    .font(.nunito(12))
                    .foregroundStyle(Tema.textoSuave)
                    .lineLimit(2)
            }

            HStack(spacing: 8) {
                Button(action: usar) {
                    Label("Usar en cotizador", systemImage: "arrow.right.circle.fill")
                        .font(.nunito(13, .heavy))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Tema.turquesa, in: .capsule)
                }
                .buttonStyle(.plain)
                Spacer()
                Text("Editar").font(.nunito(13, .bold)).foregroundStyle(Tema.textoSuave)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Tema.textoSuave.opacity(0.6))
            }
        }
        .tarjeta(relleno: 14)
        .contentShape(.rect)
    }

    private var detalle: String {
        let m = receta.materiales.count, e = receta.equipos.count
        var partes = ["\(m) \(m == 1 ? "material" : "materiales")"]
        if e > 0 { partes.append("\(e) \(e == 1 ? "equipo" : "equipos")") }
        return partes.joined(separator: " · ")
    }
}

// MARK: - Crear / editar (modal "Nueva receta" de la web)

struct RecetaForm: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    let receta: RecetaCompleta?
    let alGuardar: () async -> Void

    struct Renglon: Identifiable, Equatable {
        var id: Int { materialId }
        let materialId: Int
        var cantidad: Double
    }

    @State private var nombre = ""
    @State private var renglones: [Renglon] = []
    @State private var equiposElegidos: Set<Int> = []
    @State private var catalogo: Catalogo?
    @State private var errorCatalogo: String?
    @State private var guardando = false
    @State private var error: String?
    @State private var confirmarBorrar = false
    @State private var iniciado = false

    private var materialesPorId: [Int: Material] {
        Dictionary(uniqueKeysWithValues: (catalogo?.materiales ?? []).map { ($0.id, $0) })
    }
    private var disponibles: [Material] {
        let usados = Set(renglones.map(\.materialId))
        return (catalogo?.materiales ?? []).filter { !usados.contains($0.id) }
    }
    private var costoMateriales: Double {
        renglones.reduce(0) { $0 + $1.cantidad * (materialesPorId[$1.materialId]?.precioUnitario ?? 0) }
    }
    private var costoEquipos: Double {
        (catalogo?.equipos ?? []).filter { equiposElegidos.contains($0.id) }.reduce(0) { $0 + $1.costoPorUso }
    }
    private var listo: Bool {
        !nombre.trimmingCharacters(in: .whitespaces).isEmpty && !renglones.isEmpty
            && renglones.allSatisfy { $0.cantidad > 0 } && !guardando
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nombre de la receta").etiquetaCampo()
                        TextField("Ej. Taza personalizada 11oz", text: $nombre).font(.nunito(16, .semibold)).campo()
                    }

                    if let errorCatalogo {
                        mensaje(icono: "wifi.exclamationmark", titulo: "No se pudieron cargar tus materiales",
                                texto: errorCatalogo) { Task { await cargarCatalogo() } }
                    } else if catalogo == nil {
                        cargandoTarjeta()
                    } else {
                        seccionMateriales
                        seccionEquipos
                        resumen
                    }

                    if let error {
                        Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    }

                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Label("Guardar receta", systemImage: "checkmark") }
                    }
                    .buttonStyle(BotonPildora(fondo: Tema.turquesa))
                    .disabled(!listo)
                    .opacity(listo ? 1 : 0.6)

                    if receta != nil {
                        Button(role: .destructive) {
                            confirmarBorrar = true
                        } label: {
                            Label("Eliminar receta", systemImage: "trash.fill")
                        }
                        .buttonStyle(BotonContorno(color: Color(hex: 0xDC3545)))
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle(receta == nil ? "Nueva receta" : "Editar receta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
            }
            .alert("¿Eliminar \(receta?.nombre ?? "")?", isPresented: $confirmarBorrar) {
                Button("Cancelar", role: .cancel) {}
                Button("Eliminar", role: .destructive) { Task { await eliminar() } }
            } message: {
                Text("Tus cotizaciones guardadas no cambian.")
            }
            .task { await cargarCatalogo() }
        }
    }

    // MARK: Secciones

    private var seccionMateriales: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Materiales").font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)

            if renglones.isEmpty {
                Text("No has agregado materiales a la receta.")
                    .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                    .frame(maxWidth: .infinity).padding(.vertical, 6)
            }

            ForEach($renglones) { $r in
                let mat = materialesPorId[r.materialId]
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mat?.nombre ?? "Material eliminado").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                        Text("\(Formato.dinero(mat?.precioUnitario ?? 0)) / \(mat?.unidadCorta ?? "")  ·  \(Formato.dinero(r.cantidad * (mat?.precioUnitario ?? 0)))")
                            .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                    Spacer()
                    TextField("0", value: $r.cantidad, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.nunito(15, .heavy))
                        .frame(width: 64)
                        .campo()
                    Text(mat?.unidadCorta ?? "").font(.nunito(12, .bold)).foregroundStyle(Tema.textoSuave).frame(width: 28, alignment: .leading)
                    Button {
                        renglones.removeAll { $0.materialId == r.materialId }
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(Tema.textoSuave.opacity(0.7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Quitar \(mat?.nombre ?? "material")")
                }
            }

            Menu {
                ForEach(disponibles) { m in
                    Button("\(m.nombre) (\(Formato.dinero(m.precioUnitario))/\(m.unidadCorta))") {
                        renglones.append(Renglon(materialId: m.id, cantidad: 1))
                    }
                }
            } label: {
                Label(disponibles.isEmpty && renglones.isEmpty ? "Primero agrega materiales en Inventario" : "Agregar material",
                      systemImage: "plus.circle.fill")
                    .font(.nunito(14, .heavy))
                    .foregroundStyle(Tema.verde)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Tema.verde.opacity(0.1), in: .capsule)
            }
            .disabled(disponibles.isEmpty)
        }
        .caja()
    }

    @ViewBuilder private var seccionEquipos: some View {
        let equipos = catalogo?.equipos ?? []
        if !equipos.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Maquinaria que usa").font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                ForEach(equipos) { eq in
                    let activo = equiposElegidos.contains(eq.id)
                    Button {
                        if activo { equiposElegidos.remove(eq.id) } else { equiposElegidos.insert(eq.id) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: activo ? "checkmark.square.fill" : "square")
                                .font(.system(size: 20))
                                .foregroundStyle(activo ? Tema.turquesa : Tema.textoSuave)
                            Text(eq.nombre).font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                            Spacer()
                            Text("+ \(Formato.dinero(eq.costoPorUso))").font(.nunito(13, .heavy)).foregroundStyle(Tema.verde)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(activo ? .isSelected : [])
                }
            }
            .caja()
        }
    }

    private var resumen: some View {
        VStack(spacing: 8) {
            fila("Materiales", costoMateriales)
            fila("Maquinaria", costoEquipos)
            Divider()
            HStack {
                Text("Costo base").font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                Spacer()
                Text(Formato.dinero(costoMateriales + costoEquipos)).font(.nunito(20, .heavy)).foregroundStyle(Tema.turquesa)
            }
            Text("El precio de venta (con tu margen y mano de obra) lo calcula el cotizador.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .caja()
    }

    private func fila(_ texto: String, _ valor: Double) -> some View {
        HStack {
            Text(texto).font(.nunito(14, .semibold)).foregroundStyle(Tema.textoSuave)
            Spacer()
            Text(Formato.dinero(valor)).font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
        }
    }

    // MARK: Datos

    private func cargarCatalogo() async {
        do {
            catalogo = try await APIClient.shared.get("catalogo", token: sesion.token)
            errorCatalogo = nil
            if !iniciado, let r = receta {
                iniciado = true
                nombre = r.nombre
                renglones = r.materiales.map { Renglon(materialId: $0.id, cantidad: $0.cantidad) }
                equiposElegidos = Set(r.equipos.map(\.id))
            }
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            errorCatalogo = error.localizedDescription
        }
    }

    private struct Cuerpo: Encodable {
        struct M: Encodable { let id: Int; let cantidad: Double }
        let nombre: String
        let materiales: [M]
        let equipos: [Int]
    }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        let cuerpo = Cuerpo(
            nombre: nombre.trimmingCharacters(in: .whitespaces),
            materiales: renglones.map { .init(id: $0.materialId, cantidad: $0.cantidad) },
            equipos: equiposElegidos.sorted()
        )
        do {
            if let r = receta {
                let _: RecetaCompleta = try await APIClient.shared.put("recetas/\(r.id)", token: sesion.token, cuerpo: cuerpo)
            } else {
                let _: RecetaCompleta = try await APIClient.shared.post("recetas", token: sesion.token, cuerpo: cuerpo)
            }
            sesion.versionCatalogo += 1
            await alGuardar()
            dismiss()
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func eliminar() async {
        guard let r = receta else { return }
        error = nil
        do {
            let _: OkRespuesta = try await APIClient.shared.delete("recetas/\(r.id)", token: sesion.token, cuerpo: Vacio())
            sesion.versionCatalogo += 1
            await alGuardar()
            dismiss()
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}
