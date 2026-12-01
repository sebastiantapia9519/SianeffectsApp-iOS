import SwiftUI

/// Configuración → Negocio de la web (templates/configuracion.html):
/// identidad, rentabilidad, mano de obra, ajustes del sistema y gastos fijos.
struct ConfiguracionView: View {
    @Environment(Sesion.self) private var sesion

    @State private var config: ConfiguracionNegocio?
    @State private var original: ConfiguracionNegocio?
    @State private var factorActivo = false
    @State private var cargando = true
    @State private var guardando = false
    @State private var error: String?
    @State private var aviso: String?
    @State private var nuevoGasto = ""
    @State private var montoGasto: Double = 0

    private var hayCambios: Bool { config != original }
    private var soloLectura: Bool { sesion.perfil?.plan.proActivo == false }

    var body: some View {
        ScrollView {
            if let binding = Binding($config) {
                formulario(binding)
            } else if cargando {
                cargandoTarjeta().padding(14)
            } else {
                mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar",
                        texto: error ?? "Intenta de nuevo.") { Task { await cargar() } }
                    .padding(14)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Configuración")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if hayCambios && !soloLectura {
                Button {
                    Task { await guardar() }
                } label: {
                    if guardando { ProgressView().tint(.white) } else { Label("Guardar cambios", systemImage: "checkmark.circle.fill") }
                }
                .buttonStyle(BotonPildora(fondo: Tema.turquesa))
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.default, value: hayCambios)
        .task { await cargar() }
        .alert("Listo", isPresented: Binding(get: { aviso != nil }, set: { if !$0 { aviso = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(aviso ?? "")
        }
    }

    private func formulario(_ c: Binding<ConfiguracionNegocio>) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if soloLectura {
                Label("Tu plan venció: puedes ver tu configuración pero no cambiarla.", systemImage: "lock.fill")
                    .font(.nunito(13, .bold))
                    .foregroundStyle(Color(hex: 0x842029))
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: 0xF8D7DA), in: .rect(cornerRadius: 12))
            }

            seccion("Identidad del Negocio", "Cómo te ven tus clientes", icono: "storefront.fill", color: Tema.rosa) {
                LogoNegocioEditor(config: c, soloLectura: soloLectura) { url in
                    // El logo ya quedó guardado en el servidor: no cuenta como cambio pendiente
                    original?.logoUrl = url
                    if url == nil { original?.iconoEmpresa = c.wrappedValue.iconoEmpresa }
                    Task { await sesion.refrescarPerfil() }
                }
                campoTexto("Nombre de la Empresa", c.nombreEmpresa, placeholder: "Mi Negocio")
                campoTexto("Slogan o Giro", c.slogan, placeholder: "Ej. Regalos personalizados")
                campoTexto("Sitio web o red social", c.website, placeholder: "instagram.com/minegocio")
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Notas del ticket").etiquetaCampo()
                        Spacer()
                        Text("\(c.wrappedValue.notasTicket.count)/150").font(.nunito(11)).foregroundStyle(Tema.textoSuave)
                    }
                    TextField("Ej. No hay devoluciones después de 7 días", text: c.notasTicket, axis: .vertical)
                        .lineLimit(2...4)
                        .font(.nunito(15))
                        .campo()
                        .onChange(of: c.wrappedValue.notasTicket) { _, nuevo in
                            if nuevo.count > 150 { c.wrappedValue.notasTicket = String(nuevo.prefix(150)) }
                        }
                }
            }

            seccion("Rentabilidad", "Cómo se calcula tu precio sugerido", icono: "chart.line.uptrend.xyaxis", color: Tema.verde) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label("Margen de Ganancia Base", systemImage: "chart.line.uptrend.xyaxis")
                            .font(.nunito(14, .bold)).foregroundStyle(Tema.verde)
                        Spacer()
                        campoPorcentaje(c.margenGanancia, color: Tema.verde)
                    }
                    Text("Multiplicador sugerido en el cotizador.").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                }
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Toggle(isOn: $factorActivo) {
                        Label("Factor Operativo", systemImage: "percent")
                            .font(.nunito(14, .bold)).foregroundStyle(Tema.azul)
                    }
                    .tint(Tema.azul)
                    .onChange(of: factorActivo) { _, activo in
                        if !activo { c.wrappedValue.porcentajeGastosOperativos = 0 }
                    }
                    if factorActivo {
                        HStack {
                            Text("Porcentaje extra").font(.nunito(14)).foregroundStyle(Tema.texto)
                            Spacer()
                            campoPorcentaje(c.porcentajeGastosOperativos, color: Tema.azul)
                        }
                    }
                    Text("% extra para cubrir renta, luz, etc.").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                }
            }

            seccion("El Valor de tu Tiempo", "Cobra por el tiempo que inviertes", icono: "clock.fill", color: Tema.ambar) {
                Toggle(isOn: c.manoObraActiva) {
                    Text("Cobrar mano de obra por minuto").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                }
                .tint(Tema.ambar)
                if c.wrappedValue.manoObraActiva {
                    CampoNumero(titulo: "Sueldo mensual deseado ($)", valor: c.salarioDeseado)
                    CampoNumero(titulo: "Horas de trabajo / semana", valor: c.horasSemanales)
                    let horasMes = c.wrappedValue.horasSemanales * 4.33
                    let porHora = horasMes > 0 ? c.wrappedValue.salarioDeseado / horasMes : 0
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("TU HORA VALE").font(.nunito(11, .heavy)).foregroundStyle(Tema.textoSuave)
                            Text(Formato.dinero(porHora)).font(.nunito(22, .heavy)).foregroundStyle(Tema.ambar)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("POR MINUTO").font(.nunito(11, .heavy)).foregroundStyle(Tema.textoSuave)
                            Text(Formato.dinero(porHora / 60)).font(.nunito(18, .heavy)).foregroundStyle(Tema.texto)
                        }
                    }
                    .padding(12)
                    .background(Tema.ambar.opacity(0.12), in: .rect(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.ambar.opacity(0.5), lineWidth: 1))
                } else {
                    Text("Apagado: en el cotizador capturas la mano de obra como un monto fijo en pesos.")
                        .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                }
            }

            seccion("Ajustes del Sistema", "Controles y preferencias", icono: "slider.horizontal.3", color: Tema.textoSuave) {
                Toggle(isOn: c.inventarioActivo) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Control de inventario").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                        Text("Descuenta materiales del stock al vender.").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                }
                .tint(Tema.turquesa)
                Toggle(isOn: c.ticketBw) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ticket en blanco y negro").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                        Text("Para impresoras térmicas.").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                }
                .tint(Tema.turquesa)
            }

            gastosFijos(c.wrappedValue)

            if let error {
                Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
            }

            Text("La app usa el modo claro u oscuro de tu iPhone (o el que elijas en Cuenta → Apariencia).")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                .padding(.bottom, 70)
        }
        .padding(14)
        .disabled(soloLectura)
    }

    private func gastosFijos(_ c: ConfiguracionNegocio) -> some View {
        seccion("Gastos Fijos Mensuales", c.totalGastosFijos.map { "Total: \(Formato.dinero($0))" } ?? "Sin gastos registrados",
                icono: "building.2.fill", color: Tema.rosa) {
            Text("Renta, luz, internet… Te ayudan a decidir tu factor operativo.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            ForEach(c.gastosFijos ?? []) { g in
                HStack {
                    Text(g.nombre).font(.nunito(15, .semibold)).foregroundStyle(Tema.texto)
                    Spacer()
                    Text(Formato.dinero(g.montoMensual)).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                    Button {
                        Task { await borrarGasto(g) }
                    } label: {
                        Image(systemName: "trash.fill").foregroundStyle(Color(hex: 0xDC3545))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Eliminar \(g.nombre)")
                }
                .padding(.vertical, 4)
                Divider()
            }
            HStack(spacing: 8) {
                TextField("Concepto", text: $nuevoGasto).font(.nunito(15)).campo()
                TextField("$/mes", value: $montoGasto, format: .number)
                    .keyboardType(.decimalPad)
                    .font(.nunito(15, .bold))
                    .multilineTextAlignment(.trailing)
                    .frame(width: 90)
                    .campo()
                Button {
                    Task { await agregarGasto() }
                } label: {
                    Image(systemName: "plus").font(.system(size: 16, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 42, height: 42).background(Tema.verde, in: .circle)
                }
                .buttonStyle(.plain)
                .disabled(nuevoGasto.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Agregar gasto")
            }
        }
    }

    // MARK: - Piezas

    private func seccion<Contenido: View>(_ titulo: String, _ subtitulo: String, icono: String, color: Color,
                                          @ViewBuilder contenido: () -> Contenido) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: icono)
                    .foregroundStyle(color)
                    .frame(width: 38, height: 38)
                    .background(color.opacity(0.14), in: .rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 1) {
                    Text(titulo).font(.nunito(17, .heavy)).foregroundStyle(Tema.texto)
                    Text(subtitulo).font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                }
            }
            contenido()
        }
        .tarjeta()
    }

    private func campoTexto(_ titulo: String, _ texto: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titulo).etiquetaCampo()
            TextField(placeholder, text: texto).font(.nunito(15)).campo()
        }
    }

    private func campoPorcentaje(_ valor: Binding<Double>, color: Color) -> some View {
        HStack(spacing: 0) {
            TextField("0", value: valor, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.center)
                .font(.nunito(17, .heavy))
                .foregroundStyle(color)
                .frame(width: 64)
                .padding(.vertical, 9)
            Text("%")
                .font(.nunito(15, .heavy))
                .foregroundStyle(.white)
                .frame(width: 34)
                .frame(maxHeight: .infinity)
                .background(color)
        }
        .fixedSize()
        .background(Tema.tarjeta)
        .clipShape(.rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(color.opacity(0.6), lineWidth: 1))
    }

    // MARK: - Datos

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            let c: ConfiguracionNegocio = try await APIClient.shared.get("configuracion", token: sesion.token)
            aplicar(c)
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func aplicar(_ c: ConfiguracionNegocio) {
        config = c
        original = c
        factorActivo = c.porcentajeGastosOperativos > 0
    }

    private func guardar() async {
        guard let config else { return }
        guardando = true
        error = nil
        defer { guardando = false }
        do {
            let nueva: ConfiguracionNegocio = try await APIClient.shared.put(
                "configuracion", token: sesion.token, cuerpo: PeticionConfiguracion(config)
            )
            aplicar(nueva)
            sesion.versionCatalogo += 1
            await sesion.refrescarPerfil()
            aviso = "Configuración guardada. El cotizador ya usa tus nuevos valores."
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private struct CuerpoGasto: Encodable { let nombre: String; let monto_mensual: Double }

    private func agregarGasto() async {
        do {
            let nueva: ConfiguracionNegocio = try await APIClient.shared.post(
                "gastos-fijos", token: sesion.token,
                cuerpo: CuerpoGasto(nombre: nuevoGasto.trimmingCharacters(in: .whitespaces), monto_mensual: montoGasto)
            )
            actualizarGastos(nueva)
            nuevoGasto = ""
            montoGasto = 0
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func borrarGasto(_ g: GastoFijo) async {
        do {
            let nueva: ConfiguracionNegocio = try await APIClient.shared.delete("gastos-fijos/\(g.id)", token: sesion.token, cuerpo: Vacio())
            actualizarGastos(nueva)
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    /// Los gastos se guardan al momento; no pisamos cambios sin guardar del resto del formulario.
    private func actualizarGastos(_ nueva: ConfiguracionNegocio) {
        guard var actual = config, var base = original else { aplicar(nueva); return }
        actual = actual.conGastos(de: nueva)
        base = base.conGastos(de: nueva)
        config = actual
        original = base
    }
}

private extension ConfiguracionNegocio {
    func conGastos(de otra: ConfiguracionNegocio) -> ConfiguracionNegocio {
        ConfiguracionNegocio(
            nombreEmpresa: nombreEmpresa, slogan: slogan, website: website, notasTicket: notasTicket,
            margenGanancia: margenGanancia, porcentajeGastosOperativos: porcentajeGastosOperativos,
            manoObraActiva: manoObraActiva, salarioDeseado: salarioDeseado, horasSemanales: horasSemanales,
            inventarioActivo: inventarioActivo, ticketBw: ticketBw, costoPorHora: costoPorHora,
            gastosFijos: otra.gastosFijos, totalGastosFijos: otra.totalGastosFijos
        )
    }
}
