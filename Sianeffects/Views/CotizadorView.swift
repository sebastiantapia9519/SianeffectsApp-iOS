import SwiftUI

/// Copia del cotizador web (templates/cotizador.html), vista de celular:
/// "Armar Receta" / "Venta Rápida" arriba y el "Carrito de Venta" abajo.
/// Costo y precio los calcula el servidor (POST /cotizaciones/calcular).
struct CotizadorView: View {
    @Environment(Sesion.self) private var sesion

    /// Receta elegida con "Usar en cotizador" desde Inventario → Recetas.
    @Binding var recetaPendiente: RecetaResumen?
    /// Folio elegido con "Editar" en el historial.
    @Binding var folioParaEditar: CotizacionDetalle?
    /// Se llama con el folio recién guardado.
    let onGuardada: (Int) -> Void

    enum Modo { case receta, rapida }

    struct Renglon: Identifiable, Equatable {
        let id = UUID()
        var materialId: Int
        var cantidad: Double
    }

    @State private var catalogo: Catalogo?
    @State private var errorCatalogo: String?
    @State private var modo: Modo = .receta

    // Armar receta
    @State private var renglones: [Renglon] = []
    @State private var equipos: Set<Int> = []
    @State private var manoObra: Double = 0
    @State private var nombreProducto = ""
    @State private var cantidadProducto: Double = 1
    @State private var precioManual: Double?
    @State private var calculo: Calculo?
    @State private var calculando = false
    @State private var errorCalculo: String?

    // Venta rápida
    @State private var conceptoRapido = ""
    @State private var precioRapido: Double = 0
    @State private var cantidadRapida: Double = 1

    // Carrito
    @State private var carrito: [ProductoCarrito] = []
    @State private var descuentoPct: Double = 0
    @State private var envio: Double = 0
    @State private var descripcionEnvio: String?
    @State private var calcularEnvio = false
    @State private var conIVA = false
    @State private var ivaPct: Double = 16
    @State private var cliente = ""
    /// Folio que se está editando (al guardar se actualiza en lugar de crear uno nuevo).
    @State private var editandoId: Int?
    @State private var editandoClienteId: Int?
    /// Clientes guardados que coinciden con lo que se escribe (para ligar la ficha y no duplicarla).
    @State private var sugerenciasCliente: [Cliente] = []
    /// Nombre de la ficha ligada (editandoClienteId); si el texto cambia, se suelta.
    @State private var nombreClienteLigado: String?
    /// "Fecha de la venta (opcional)" de la web: para registrar una venta de otro día.
    @State private var otraFecha = false
    @State private var fechaVenta = Date()

    // Diálogos
    @State private var editarPrecio = false
    @State private var textoPrecio = ""
    @State private var elegirCobro = false
    @State private var pedirAnticipo = false
    @State private var textoAnticipo = ""
    @State private var avisoPlan = false
    @State private var guardando = false
    @State private var guardandoComo: String?
    @State private var errorGuardar: String?

    private var manoObraEnMinutos: Bool { sesion.perfil?.negocio.manoObraEnMinutos ?? false }

    private var peticion: PeticionCalculo {
        PeticionCalculo(
            materiales: renglones.filter { $0.cantidad > 0 }.map { .init(id: $0.materialId, cantidad: $0.cantidad) },
            equipos: equipos.sorted(),
            manoObra: manoObra,
            precioManual: precioManual
        )
    }

    private var hayReceta: Bool { !peticion.materiales.isEmpty || !equipos.isEmpty || manoObra > 0 }

    private var totales: Totales {
        Totales(productos: carrito, descuentoPct: descuentoPct, envio: envio, ivaPct: conIVA ? ivaPct : 0)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 18) {
                    tarjetaArmado
                    tarjetaCarrito.id("carrito")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }
            .onChange(of: editandoId) { _, nuevo in
                // Al cargar un folio para editar, mostrar el carrito
                guard nuevo != nil else { return }
                withAnimation(.snappy) { proxy.scrollTo("carrito", anchor: .top) }
            }
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Tema.fondo.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .barraMarca()
            .task(id: sesion.versionCatalogo) { await cargarCatalogo() }
            .task(id: peticion) { await recalcular() }
            .task(id: recetaPendiente?.id) {
                guard let receta = recetaPendiente else { return }
                modo = .receta
                if catalogo == nil { await cargarCatalogo() }
                await cargarReceta(receta)
                recetaPendiente = nil
            }
            .task(id: folioParaEditar?.id) {
                guard let folio = folioParaEditar else { return }
                cargarFolio(folio)
                folioParaEditar = nil
            }
            .alert("Precio de venta por pieza", isPresented: $editarPrecio) {
                TextField("Precio", text: $textoPrecio).keyboardType(.decimalPad)
                Button("Usar sugerido") { precioManual = nil }
                Button("Aplicar") { precioManual = Double(textoPrecio.replacingOccurrences(of: ",", with: ".")) }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Si es menor a lo que te cuesta hacerlo, se usará el sugerido.")
            }
            .confirmationDialog("¿Cómo te pagan?", isPresented: $elegirCobro, titleVisibility: .visible) {
                Button("Pago completo (\(Formato.dinero(totales.total)))") { Task { await guardar(estado: "pagado", pago: totales.total) } }
                Button("Anticipo") { textoAnticipo = ""; pedirAnticipo = true }
                Button("Cancelar", role: .cancel) {}
            }
            .alert("¿Cuánto recibes de anticipo?", isPresented: $pedirAnticipo) {
                TextField("Monto", text: $textoAnticipo).keyboardType(.decimalPad)
                Button("Guardar") {
                    let monto = Double(textoAnticipo.replacingOccurrences(of: ",", with: ".")) ?? 0
                    guard monto > 0 else { errorGuardar = "Ingresa cuánto estás recibiendo de anticipo."; return }
                    Task { await guardar(estado: monto >= totales.total ? "pagado" : "anticipo", pago: monto) }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Total: \(Formato.dinero(totales.total))")
            }
            .alert("Tu plan venció", isPresented: $avisoPlan) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("Puedes consultar tu historial. Para seguir cotizando, renueva tu plan desde tu cuenta.")
            }
        }
    }

    // MARK: - Tarjeta superior

    private var tarjetaArmado: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                pestana("Armar Receta", icono: "hammer.fill", activa: modo == .receta) { modo = .receta }
                pestana("Venta Rápida", icono: "bolt.fill", activa: modo == .rapida) { modo = .rapida }
                Spacer()
            }
            .padding(14)

            Divider()

            Group {
                if modo == .receta { armarReceta } else { ventaRapida }
            }
            .padding(16)
        }
        .background(Tema.tarjeta, in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    private func pestana(_ titulo: String, icono: String, activa: Bool, accion: @escaping () -> Void) -> some View {
        Button(action: accion) {
            HStack(spacing: 6) {
                Image(systemName: icono)
                Text(titulo)
            }
            .font(.nunito(16, .heavy))
            .foregroundStyle(activa ? .white : Tema.textoSuave)
            .padding(.horizontal, activa ? 18 : 4)
            .padding(.vertical, 11)
            .background(activa ? Tema.rosa : .clear, in: .capsule)
            .shadow(color: activa ? Tema.rosa.opacity(0.35) : .clear, radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .symbolRenderingMode(.multicolor)
    }

    // MARK: Armar receta

    private var armarReceta: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Spacer()
                Button {
                    limpiarReceta()
                } label: {
                    Label("Limpiar Todo", systemImage: "eraser.fill")
                        .font(.nunito(14, .semibold))
                        .foregroundStyle(Color(hex: 0xDC3545))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .overlay(Capsule().stroke(Color(hex: 0xDC3545), lineWidth: 1.2))
                }
                .buttonStyle(.plain)
            }

            VStack(spacing: 10) {
                Menu {
                    ForEach(catalogo?.recetas ?? []) { receta in
                        Button(receta.nombre) { Task { await cargarReceta(receta) } }
                    }
                } label: {
                    selectorFalso(texto: "📓 Cargar Receta Guardada...", negrita: true)
                }
                .disabled((catalogo?.recetas ?? []).isEmpty)

                Button {
                    if let primero = catalogo?.materiales.first {
                        renglones.append(Renglon(materialId: primero.id, cantidad: 1))
                    }
                } label: {
                    Label("Material", systemImage: "plus.circle.fill")
                        .font(.nunito(15, .heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Tema.verde, in: .capsule)
                }
                .buttonStyle(.plain)
                .disabled((catalogo?.materiales ?? []).isEmpty)
            }
            .padding(10)
            .background(Tema.caja, in: .rect(cornerRadius: 12))

            if let errorCatalogo {
                Text(errorCatalogo).font(.nunito(13)).foregroundStyle(.red)
            } else if catalogo?.materiales.isEmpty == true {
                Text("Aún no tienes materiales. Agrégalos desde la web en Inventario.")
                    .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
            }

            ForEach($renglones) { $renglon in
                filaMaterial($renglon)
            }

            if let equiposCatalogo = catalogo?.equipos, !equiposCatalogo.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text("2. Maquinaria y Procesos").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(equiposCatalogo) { equipo in
                            tileEquipo(equipo)
                        }
                    }
                }
                .caja()
            }

            VStack(alignment: .trailing, spacing: 10) {
                HStack {
                    Label {
                        Text(manoObraEnMinutos ? "Tiempo de Fabricación" : "Mano de Obra / Extra")
                    } icon: {
                        Image(systemName: manoObraEnMinutos ? "stopwatch.fill" : "hand.raised.fill")
                            .foregroundStyle(Tema.ambar)
                    }
                    .font(.nunito(14, .bold))
                    .foregroundStyle(Tema.texto)
                    Spacer()
                    HStack(spacing: 6) {
                        Image(systemName: manoObraEnMinutos ? "clock.fill" : "dollarsign.circle.fill")
                            .foregroundStyle(Tema.ambar)
                        TextField("0", value: $manoObra, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.center)
                            .font(.nunito(17, .heavy))
                            .frame(width: 60)
                        Text(manoObraEnMinutos ? "min" : "$")
                            .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                    .campo()
                }
                if manoObraEnMinutos {
                    Text("+\(Formato.dinero(calculo?.costoManoObra ?? 0)) de tu tiempo")
                        .font(.nunito(13, .heavy))
                        .foregroundStyle(Tema.ambar)
                }
            }
            .caja()

            resultadoReceta
        }
    }

    private func filaMaterial(_ renglon: Binding<Renglon>) -> some View {
        let material = catalogo?.materiales.first { $0.id == renglon.wrappedValue.materialId }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Material").etiquetaCampo()
            Menu {
                ForEach(catalogo?.materiales ?? []) { m in
                    Button(m.nombre) { renglon.wrappedValue.materialId = m.id }
                }
            } label: {
                selectorFalso(texto: material?.nombre ?? "-- Seleccionar --", negrita: true)
            }

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("$ Unit.").etiquetaCampo()
                    Text(String(format: "%.2f", material?.precioUnitario ?? 0))
                        .font(.nunito(16, .semibold))
                        .foregroundStyle(Tema.textoSuave)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.vertical, 10)
                        .background(Tema.caja, in: .rect(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Tema.borde, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Cant.").etiquetaCampo()
                    HStack(spacing: 0) {
                        TextField("0", value: renglon.cantidad, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.center)
                            .font(.nunito(16, .bold))
                            .padding(.vertical, 10)
                        Text(material?.unidadCorta ?? "pza")
                            .font(.nunito(11, .bold))
                            .foregroundStyle(Tema.textoSuave)
                            .padding(.horizontal, 6)
                            .frame(maxHeight: .infinity)
                            .background(Tema.caja)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .background(Tema.tarjeta, in: .rect(cornerRadius: 10))
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Tema.borde, lineWidth: 1))
                }
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Total").etiquetaCampo()
                    Text(Formato.dinero((material?.precioUnitario ?? 0) * renglon.wrappedValue.cantidad))
                        .font(.nunito(16, .heavy))
                        .foregroundStyle(Tema.texto)
                        .padding(.vertical, 10)
                }
                .frame(minWidth: 80, alignment: .trailing)
            }

            Button {
                renglones.removeAll { $0.id == renglon.wrappedValue.id }
            } label: {
                Label("Eliminar", systemImage: "trash.fill")
                    .font(.nunito(14, .semibold))
                    .foregroundStyle(Color(hex: 0xDC3545))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Tema.caja, in: .rect(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            Divider().padding(.top, 4)
        }
    }

    private func tileEquipo(_ equipo: Equipo) -> some View {
        let activo = equipos.contains(equipo.id)
        return Button {
            if activo { equipos.remove(equipo.id) } else { equipos.insert(equipo.id) }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: activo ? "checkmark.square.fill" : "square")
                    .foregroundStyle(activo ? Tema.turquesa : Tema.textoSuave.opacity(0.6))
                    .font(.system(size: 16))
                VStack(alignment: .leading, spacing: 2) {
                    Text(equipo.nombre)
                        .font(.nunito(14, .bold))
                        .foregroundStyle(Tema.texto)
                        .multilineTextAlignment(.leading)
                    Text("(+$\(equipo.costoPorUso.formatted(.number.precision(.fractionLength(1)))))")
                        .font(.nunito(12, .heavy))
                        .foregroundStyle(Tema.verde)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .topLeading)
            .background(activo ? Tema.turquesa.opacity(0.10) : Tema.tarjeta, in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(activo ? Tema.turquesa : Tema.borde, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var resultadoReceta: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Nombre del Producto Final").etiquetaCampo()
                TextField("Ej. Termo Mágico", text: $nombreProducto)
                    .font(.nunito(16, .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Tema.tarjeta, in: .rect(cornerRadius: 8))
            }

            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Costo Real").font(.nunito(14, .bold)).foregroundStyle(Tema.textoSuave)
                    Text(Formato.dinero(calculo?.costoUnitario ?? 0))
                        .font(.nunito(20, .heavy)).foregroundStyle(Tema.textoSuave)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 2) {
                    Text("Venta Unit.").font(.nunito(14, .bold)).foregroundStyle(Tema.textoSuave)
                    HStack(spacing: 6) {
                        if calculando && calculo == nil {
                            ProgressView()
                        } else {
                            Text(Formato.dinero(calculo?.precioUnitario ?? 0))
                                .font(.nunito(20, .heavy))
                                .foregroundStyle(precioManual != nil && calculo?.precioManualAplicado == true ? Tema.rosa : Tema.turquesa)
                        }
                    }
                    Button {
                        textoPrecio = precioManual.map { String($0) } ?? ""
                        editarPrecio = true
                    } label: {
                        Image(systemName: "pencil").font(.system(size: 18, weight: .bold)).foregroundStyle(Tema.turquesa)
                    }
                    .accessibilityLabel("Ajustar precio")
                    .disabled(calculo == nil)
                }
                Spacer()
                VStack(alignment: .center, spacing: 4) {
                    Text("Cantidad").font(.nunito(14, .bold)).foregroundStyle(Tema.turquesaOscuro)
                    TextField("1", value: $cantidadProducto, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.nunito(18, .heavy))
                        .frame(width: 70)
                        .padding(.vertical, 10)
                        .background(Tema.tarjeta, in: .rect(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Tema.turquesaOscuro, lineWidth: 2))
                }
            }

            if let calculo, precioManual != nil, !calculo.precioManualAplicado {
                Text("Tu precio es menor a lo que te cuesta hacerlo; se usa el sugerido (\(Formato.dinero(calculo.precioSugerido))).")
                    .font(.nunito(12, .semibold)).foregroundStyle(.orange)
            }
            if let errorCalculo {
                Text(errorCalculo).font(.nunito(12, .semibold)).foregroundStyle(.red)
            }

            Button {
                agregarReceta()
            } label: {
                Label("AGREGAR AL CARRITO", systemImage: "cart.fill.badge.plus")
            }
            .buttonStyle(BotonPildora(fondo: Tema.turquesa))
            .clipShape(.rect(cornerRadius: 14))
            .disabled(calculo == nil || calculando || cantidadProducto <= 0)
            .opacity(calculo == nil ? 0.6 : 1)
        }
        .caja()
    }

    // MARK: Venta rápida

    private var ventaRapida: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Agrega un producto con precio directo, sin receta.")
                .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
            VStack(alignment: .leading, spacing: 6) {
                Text("Concepto").etiquetaCampo()
                TextField("Ej. Playera estampada", text: $conceptoRapido)
                    .font(.nunito(16, .semibold))
                    .campo()
            }
            CampoNumero(titulo: "Precio por pieza ($)", valor: $precioRapido)
            CampoNumero(titulo: "Cantidad", valor: $cantidadRapida)
            Button {
                let concepto = conceptoRapido.trimmingCharacters(in: .whitespaces)
                carrito.append(ProductoCarrito(
                    concepto: concepto.isEmpty ? "Venta Rápida" : concepto,
                    cantidad: cantidadRapida, precioUnitario: precioRapido, costoUnitario: 0,
                    composicion: [Componente(tipo: "manual", nombre: "Venta Rápida")]
                ))
                conceptoRapido = ""; precioRapido = 0; cantidadRapida = 1
            } label: {
                Label("AGREGAR AL CARRITO", systemImage: "cart.fill.badge.plus")
            }
            .buttonStyle(BotonPildora(fondo: Tema.turquesa))
            .clipShape(.rect(cornerRadius: 14))
            .disabled(precioRapido <= 0 || cantidadRapida <= 0)
            .opacity(precioRapido <= 0 ? 0.6 : 1)
        }
    }

    // MARK: - Carrito

    private var tarjetaCarrito: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "cart.fill")
                Text("Carrito de Venta")
                Spacer()
            }
            .font(.nunito(19, .semibold))
            .foregroundStyle(.white)
            .padding(16)
            .background(Tema.encabezadoCarrito)

            if let editandoId {
                HStack(spacing: 10) {
                    Image(systemName: "pencil.circle.fill").font(.system(size: 20))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Editando folio #\(String(format: "%04d", editandoId))").font(.nunito(14, .heavy))
                        Text("Al guardar se actualiza ese mismo folio.").font(.nunito(12))
                    }
                    Spacer()
                    Button("Cancelar") { terminarEdicion() }
                        .font(.nunito(13, .heavy))
                }
                .foregroundStyle(Color(hex: 0x1D4ED8))
                .padding(12)
                .background(Color(claro: 0xDBEAFE, oscuro: 0x1E3A5F))
            }

            HStack {
                Text("CONCEPTO").frame(maxWidth: .infinity, alignment: .leading)
                Text("CANT.").frame(width: 50)
                Text("TOTAL").frame(width: 90, alignment: .trailing)
            }
            .font(.nunito(13, .heavy))
            .foregroundStyle(Tema.texto)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Divider()

            if carrito.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "basket.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(Tema.textoSuave.opacity(0.35))
                    Text("Tu carrito está vacío")
                        .font(.nunito(15))
                        .foregroundStyle(Tema.textoSuave)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 40)
            } else {
                ForEach(carrito) { p in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.concepto).font(.nunito(15, .bold)).foregroundStyle(Tema.texto)
                            Text(Formato.dinero(p.precioUnitario) + " c/u")
                                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(p.cantidad.formatted()).font(.nunito(15, .semibold)).frame(width: 50)
                        Text(Formato.dinero(p.subtotal)).font(.nunito(15, .heavy)).frame(width: 90, alignment: .trailing)
                    }
                    .foregroundStyle(Tema.texto)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .contextMenu {
                        Button("Quitar del carrito", systemImage: "trash", role: .destructive) {
                            carrito.removeAll { $0.id == p.id }
                        }
                    }
                    Divider().padding(.leading, 16)
                }
                Text("Mantén presionado un producto para quitarlo.")
                    .font(.nunito(11)).foregroundStyle(Tema.textoSuave)
                    .padding(.vertical, 8)
            }

            pieCarrito
        }
        .background(Tema.tarjeta)
        .clipShape(.rect(cornerRadius: 6))
        .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
    }

    private var pieCarrito: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Descuento (%)").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                HStack(spacing: 12) {
                    Slider(value: $descuentoPct, in: 0...100, step: 1).tint(Tema.azul)
                    HStack(spacing: 4) {
                        TextField("0", value: $descuentoPct, format: .number)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.center)
                            .font(.nunito(16, .bold))
                            .frame(width: 46)
                        Text("%").foregroundStyle(Tema.textoSuave)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(Tema.caja, in: .capsule)
                }
            }
            .tarjeta(relleno: 16)

            Toggle(isOn: $conIVA) {
                Text("Más Impuestos (IVA)").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
            }
            .tint(Tema.azul)
            if conIVA {
                CampoNumero(titulo: "IVA (%)", valor: $ivaPct)
            }

            filaTotal("Subtotal:", Formato.dinero(totales.subtotal))
            filaTotal("Descuento:", "-" + Formato.dinero(totales.descuento), color: Tema.verde, negritaEtiqueta: true)

            // Igual que la web: botón "Cotizar" que abre el cálculo de envío (local con mapa, nacional o manual)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("Envío", systemImage: "truck.box.fill")
                        .font(.nunito(14, .bold))
                        .foregroundStyle(Tema.textoSuave)
                    Spacer()
                    Button { calcularEnvio = true } label: {
                        Text(envio > 0 ? "Cambiar" : "Cotizar")
                            .font(.nunito(13, .heavy))
                            .foregroundStyle(Tema.azul)
                            .padding(.horizontal, 14).padding(.vertical, 6)
                            .overlay(Capsule().stroke(Tema.azul, lineWidth: 1.2))
                    }
                    .accessibilityIdentifier("botonCotizarEnvio")
                }
                if envio > 0 {
                    VStack(alignment: .trailing, spacing: 2) {
                        HStack {
                            Text(descripcionEnvio ?? "Envío").font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                            Spacer()
                            Text(Formato.dinero(envio)).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                        }
                        Button("[Quitar]") { envio = 0; descripcionEnvio = nil }
                            .font(.nunito(11, .semibold)).foregroundStyle(Color(hex: 0xDC3545))
                    }
                    .padding(8)
                    .background(Tema.caja, in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Tema.borde, lineWidth: 1))
                }
            }
            .tarjeta(relleno: 14)
            .sheet(isPresented: $calcularEnvio) {
                CotizarEnvioSheet { elegido in
                    envio = elegido.costo
                    descripcionEnvio = elegido.descripcion
                }
            }

            filaTotal("Impuestos:", "+" + Formato.dinero(totales.impuestos))

            HStack {
                Text("Total:").font(.nunito(20, .heavy)).foregroundStyle(Tema.texto)
                Spacer()
                Text(Formato.dinero(totales.total))
                    .font(.nunito(32, .heavy))
                    .foregroundStyle(Tema.azul)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 14)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 12))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    TextField("Nombre del Cliente", text: $cliente)
                        .font(.nunito(18, .bold))
                        .textContentType(.name)
                    if editandoClienteId != nil {
                        Image(systemName: "person.crop.circle.badge.checkmark")
                            .foregroundStyle(Tema.verde)
                            .accessibilityLabel("Cliente guardado")
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
                .background(Tema.tarjeta, in: .rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1))

                if !sugerenciasCliente.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(sugerenciasCliente.prefix(4)) { c in
                            Button {
                                cliente = c.nombre
                                editandoClienteId = c.id
                                nombreClienteLigado = c.nombre
                                sugerenciasCliente = []
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "person.fill").foregroundStyle(Tema.rosa)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(c.nombre).font(.nunito(15, .bold)).foregroundStyle(Tema.texto)
                                        if !c.contacto.isEmpty || !c.plataforma.isEmpty {
                                            Text([c.contacto, c.plataforma].filter { !$0.isEmpty }.joined(separator: " · "))
                                                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                                        }
                                    }
                                    Spacer()
                                    Text("\(c.ventasCount) folios").font(.nunito(11, .bold)).foregroundStyle(Tema.textoSuave)
                                }
                                .padding(.horizontal, 14).padding(.vertical, 10)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            if c.id != sugerenciasCliente.prefix(4).last?.id { Divider() }
                        }
                    }
                    .background(Tema.tarjeta, in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1))
                }
            }
            .task(id: cliente) { await buscarClientes() }

            if editandoId == nil {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $otraFecha.animation(.snappy)) {
                        Label("La venta fue otro día", systemImage: "calendar")
                            .font(.nunito(15, .bold)).foregroundStyle(Tema.texto)
                    }
                    .tint(Tema.turquesa)
                    if otraFecha {
                        DatePicker("Fecha de la venta", selection: $fechaVenta,
                                   in: Calendar.mexico.date(byAdding: .year, value: -5, to: .now)!...Date.now,
                                   displayedComponents: .date)
                            .font(.nunito(15, .semibold))
                            .environment(\.locale, Locale(identifier: "es_MX"))
                            .environment(\.timeZone, TimeZone(identifier: "America/Mexico_City")!)
                        Text("Se guarda con esa fecha en tu historial y en Mi Resumen.")
                            .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Tema.tarjeta, in: .rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1))
            }

            if let errorGuardar {
                Text(errorGuardar).font(.nunito(13, .semibold)).foregroundStyle(.red)
            }

            HStack(spacing: 10) {
                Button {
                    intentarGuardar { Task { await guardar(estado: "cotizacion", pago: 0) } }
                } label: {
                    if guardandoComo == "cotizacion" {
                        ProgressView()
                    } else {
                        Label("Solo Cotizar", systemImage: "doc.text.fill")
                    }
                }
                .buttonStyle(BotonContorno())

                Button {
                    intentarGuardar { elegirCobro = true }
                } label: {
                    if guardando && guardandoComo != "cotizacion" {
                        ProgressView().tint(.white)
                    } else {
                        Label("Cobrar", systemImage: "dollarsign")
                    }
                }
                .buttonStyle(BotonPildora(fondo: Tema.rosa))
                .clipShape(.rect(cornerRadius: 12))
            }
            .disabled(guardando)
        }
        .padding(16)
        .background(Tema.caja)
    }

    private func filaTotal(_ etiqueta: String, _ valor: String, color: Color? = nil, negritaEtiqueta: Bool = false) -> some View {
        HStack {
            Text(etiqueta)
                .font(.nunito(14, negritaEtiqueta ? .heavy : .regular))
                .foregroundStyle(color ?? Tema.textoSuave)
            Spacer()
            Text(valor)
                .font(.nunito(16, color == nil ? .heavy : .regular))
                .foregroundStyle(color ?? Tema.texto)
        }
    }

    private func selectorFalso(texto: String, negrita: Bool) -> some View {
        HStack {
            Text(texto)
                .font(.nunito(16, negrita ? .bold : .regular))
                .foregroundStyle(Tema.texto)
                .lineLimit(1)
            Spacer()
            Image(systemName: "chevron.down").font(.system(size: 13, weight: .bold)).foregroundStyle(Tema.texto)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Tema.tarjeta, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Tema.borde, lineWidth: 1))
    }

    // MARK: - Acciones

    private func limpiarReceta() {
        renglones = []
        equipos = []
        manoObra = 0
        nombreProducto = ""
        cantidadProducto = 1
        precioManual = nil
        calculo = nil
    }

    private func agregarReceta() {
        guard let calculo else { return }
        let concepto = nombreProducto.trimmingCharacters(in: .whitespaces)
        carrito.append(ProductoCarrito(
            concepto: concepto.isEmpty ? "Producto Personalizado" : concepto,
            cantidad: cantidadProducto,
            precioUnitario: calculo.precioUnitario,
            costoUnitario: calculo.costoUnitario,
            composicion: calculo.composicion
        ))
        limpiarReceta()
    }

    private func intentarGuardar(_ accion: () -> Void) {
        errorGuardar = nil
        guard !carrito.isEmpty else {
            errorGuardar = "Agrega productos antes de finalizar."
            return
        }
        guard sesion.perfil?.plan.proActivo != false else {
            avisoPlan = true
            return
        }
        accion()
    }

    /// Sugiere fichas guardadas mientras se escribe el nombre (como el autocompletado de la web).
    /// Si el nombre ya no es el de la ficha elegida, se suelta para no renombrarla por error.
    private func buscarClientes() async {
        let q = cliente.trimmingCharacters(in: .whitespaces)
        if editandoClienteId != nil {
            if nombreClienteLigado == q { sugerenciasCliente = []; return }
            editandoClienteId = nil
            nombreClienteLigado = nil
        }
        guard q.count >= 2, q.lowercased() != "cliente general" else { sugerenciasCliente = []; return }
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        do {
            let r: ListaClientes = try await APIClient.shared.get("clientes", token: sesion.token, query: ["q": q])
            guard !Task.isCancelled else { return }
            sugerenciasCliente = r.clientes
        } catch {
            sugerenciasCliente = []
        }
    }

    private func guardar(estado: String, pago: Double) async {
        guardando = true
        guardandoComo = estado
        errorGuardar = nil
        defer { guardando = false; guardandoComo = nil }
        let nombre = cliente.trimmingCharacters(in: .whitespaces)
        let cuerpo = PeticionGuardar(
            id: editandoId,
            clienteId: editandoClienteId,
            cliente: nombre.isEmpty ? "Cliente General" : nombre,
            estado: estado,
            pagoInicial: pago,
            envio: envio,
            descuentoPorcentaje: descuentoPct,
            taxPercent: conIVA ? ivaPct : 0,
            items: carrito,
            fechaVenta: (otraFecha && editandoId == nil) ? Self.diaMexico(fechaVenta) : nil
        )
        do {
            let respuesta: IdRespuesta = try await APIClient.shared.post("cotizaciones", token: sesion.token, cuerpo: cuerpo)
            terminarEdicion()
            onGuardada(respuesta.id)
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            errorGuardar = error.localizedDescription
        }
    }

    /// "YYYY-MM-DD" del día en México (lo que espera el servidor).
    static func diaMexico(_ fecha: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "America/Mexico_City")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: fecha)
    }

    /// Vacía el carrito y sale del modo edición.
    private func terminarEdicion() {
        carrito = []
        cliente = ""
        descuentoPct = 0
        envio = 0
        descripcionEnvio = nil
        conIVA = false
        editandoId = nil
        editandoClienteId = nil
        nombreClienteLigado = nil
        sugerenciasCliente = []
        otraFecha = false
        fechaVenta = Date()
        errorGuardar = nil
    }

    /// Igual que recargarCotizacion() de la web: pasa los productos y totales del folio al carrito.
    private func cargarFolio(_ d: CotizacionDetalle) {
        carrito = d.items.map { item in
            ProductoCarrito(
                concepto: item.concepto,
                cantidad: item.cantidad ?? 1,
                precioUnitario: item.precioUnitario ?? 0,
                costoUnitario: item.costoUnitario ?? 0,
                composicion: item.composicion,
                esCortesia: item.esCortesia ? true : nil
            )
        }
        cliente = d.cliente == "Cliente General" ? "" : (d.cliente ?? "")
        descuentoPct = d.descuentoPorcentaje ?? 0
        envio = d.envio ?? 0
        descripcionEnvio = nil
        let iva = d.taxPercent ?? 0
        conIVA = iva > 0
        if iva > 0 { ivaPct = iva }
        editandoId = d.id
        editandoClienteId = d.clienteId
        nombreClienteLigado = d.clienteId == nil ? nil : cliente
        errorGuardar = nil
    }

    private func cargarCatalogo() async {
        do {
            catalogo = try await APIClient.shared.get("catalogo", token: sesion.token)
            errorCatalogo = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            errorCatalogo = "No se pudo cargar tu catálogo: \(error.localizedDescription)"
        }
    }

    private func cargarReceta(_ receta: RecetaResumen) async {
        do {
            let detalle: RecetaDetalle = try await APIClient.shared.get("recetas/\(receta.id)", token: sesion.token)
            let idsValidos = Set(catalogo?.materiales.map(\.id) ?? [])
            renglones = detalle.materiales
                .filter { idsValidos.contains($0.id) }
                .map { Renglon(materialId: $0.id, cantidad: $0.cantidad) }
            equipos = Set(detalle.equipos)
            nombreProducto = detalle.nombre
            precioManual = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            errorCalculo = error.localizedDescription
        }
    }

    private func recalcular() async {
        guard hayReceta else {
            calculo = nil
            errorCalculo = nil
            return
        }
        calculando = true
        defer { calculando = false }
        try? await Task.sleep(for: .milliseconds(350))
        if Task.isCancelled { return }
        do {
            let resultado: Calculo = try await APIClient.shared.post("cotizaciones/calcular", token: sesion.token, cuerpo: peticion)
            if Task.isCancelled { return }
            calculo = resultado
            errorCalculo = nil
        } catch {
            if Task.isCancelled { return }
            sesion.manejar(error)
            errorCalculo = error.localizedDescription
        }
    }
}
