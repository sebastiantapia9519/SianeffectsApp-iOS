import SwiftUI

struct CuentaView: View {
    @Environment(Sesion.self) private var sesion
    @State private var confirmarSalir = false
    @AppStorage(Apariencia.clave) private var apariencia: Apariencia = .sistema

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mi Cuenta").font(.nunito(26, .heavy)).foregroundStyle(Tema.texto)
                        Text("Tu perfil, plan y seguridad.").font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                    }
                    .padding(.top, 8)

                    if let perfil = sesion.perfil {
                        NavigationLink { PerfilView() } label: {
                        VStack(alignment: .leading, spacing: 14) {
                            HStack(spacing: 14) {
                                Text(String(perfil.username.prefix(1)).uppercased())
                                    .font(.nunito(22, .heavy))
                                    .foregroundStyle(.white)
                                    .frame(width: 52, height: 52)
                                    .background(Tema.rosa, in: .circle)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(perfil.username).font(.nunito(18, .heavy)).foregroundStyle(Tema.texto)
                                    Text(perfil.email).font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                                }
                                Spacer()
                                Text("Editar").font(.nunito(13, .heavy)).foregroundStyle(Tema.rosa)
                                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Tema.textoSuave)
                            }
                            if let negocio = perfil.negocio.nombre ?? perfil.companyName, !negocio.isEmpty {
                                Divider()
                                dato("Negocio", negocio)
                            }
                        }
                        .tarjeta()
                        }
                        .buttonStyle(.plain)

                        VStack(alignment: .leading, spacing: 10) {
                            Rotulo(texto: "Plan", icono: "star.fill")
                            HStack {
                                Text(perfil.plan.proActivo ? "PRO activo" : "Plan vencido")
                                    .font(.nunito(14, .heavy))
                                    .foregroundStyle(perfil.plan.proActivo ? Color(hex: 0x0F5132) : Color(hex: 0x842029))
                                    .padding(.horizontal, 12).padding(.vertical, 6)
                                    .background(perfil.plan.proActivo ? Color(hex: 0xD1E7DD) : Color(hex: 0xF8D7DA), in: .capsule)
                                Spacer()
                                if let vence = perfil.plan.vence {
                                    Text("Vence \(Formato.fecha(vence))").font(.nunito(14, .semibold)).foregroundStyle(Tema.textoSuave)
                                }
                            }
                            if !perfil.plan.proActivo {
                                // Apple no permite enlaces ni botones de compra fuera de su sistema de pagos.
                                Text("Puedes consultar tu historial. Para seguir cotizando, renueva tu plan desde tu cuenta.")
                                    .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                            }
                        }
                        .tarjeta()
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        Rotulo(texto: "Apariencia", icono: "paintbrush.fill")
                        HStack(spacing: 8) {
                            ForEach(Apariencia.allCases) { opcion in
                                let activa = opcion == apariencia
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) { apariencia = opcion }
                                } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: opcion.icono).font(.system(size: 18))
                                        Text(opcion.titulo).font(.nunito(13, .heavy))
                                    }
                                    .foregroundStyle(activa ? .white : Tema.textoSuave)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(activa ? Tema.rosa : Tema.caja, in: .rect(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(activa ? Tema.rosa : Tema.borde, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(activa ? .isSelected : [])
                            }
                        }
                        Text(apariencia == .sistema ? "Sigue el modo claro u oscuro de tu iPhone." : "Se queda así aunque cambie tu iPhone.")
                            .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                    .tarjeta()

                    NavigationLink {
                        ConfiguracionView()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "gearshape.fill")
                                .foregroundStyle(Tema.rosa)
                                .frame(width: 38, height: 38)
                                .background(Tema.rosaSuave, in: .rect(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Configuración del negocio").font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                                Text("Margen, mano de obra, ticket y gastos fijos").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(Tema.textoSuave)
                        }
                        .tarjeta()
                    }
                    .buttonStyle(.plain)

                    enlace("Contraseña", "Cámbiala cuando quieras", icono: "lock.fill") {
                        CambiarPasswordView()
                    }
                    enlace("Mis clientes", "Fichas con contacto, origen, notas y sus folios", icono: "person.2.fill") {
                        ClientesView()
                    }
                    if sesion.perfil?.plan.proActivo == false {
                        HStack(spacing: 12) {
                            Image(systemName: "qrcode").foregroundStyle(Tema.textoSuave)
                                .frame(width: 38, height: 38)
                                .background(Tema.caja, in: .rect(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Generador de QR").font(.nunito(16, .heavy)).foregroundStyle(Tema.textoSuave)
                                Text("Disponible con tu plan activo").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                            }
                            Spacer()
                            Image(systemName: "lock.fill").foregroundStyle(Tema.textoSuave)
                        }
                        .tarjeta()
                    } else {
                        enlace("Generador de QR", "Para tus links, redes sociales o textos", icono: "qrcode") {
                            QRView()
                        }
                    }
                    enlace("Logística y envíos", "Punto de despacho, tarifas por km y paquetería", icono: "truck.box.fill") {
                        LogisticaView()
                    }
                    enlace("Ayuda", "Guía rápida del cotizador", icono: "questionmark.circle.fill") {
                        AyudaView()
                    }

                    Button {
                        confirmarSalir = true
                    } label: {
                        Label("Cerrar sesión", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(BotonContorno(color: Tema.rosa))

                    NavigationLink {
                        EliminarCuentaView()
                    } label: {
                        HStack {
                            Label("Eliminar mi cuenta", systemImage: "trash.fill")
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        .font(.nunito(15, .bold))
                        .foregroundStyle(Color(hex: 0xDC3545))
                        .tarjeta()
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
            }
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .barraMarca()
            .refreshable { await sesion.refrescarPerfil() }
            .confirmationDialog("¿Cerrar sesión?", isPresented: $confirmarSalir, titleVisibility: .visible) {
                Button("Cerrar sesión", role: .destructive) { Task { await sesion.cerrarSesion() } }
            }
        }
    }

    private func enlace<Destino: View>(_ titulo: String, _ sub: String, icono: String, @ViewBuilder destino: @escaping () -> Destino) -> some View {
        NavigationLink {
            destino()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: icono)
                    .foregroundStyle(Tema.rosa)
                    .frame(width: 38, height: 38)
                    .background(Tema.rosaSuave, in: .rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text(titulo).font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                    Text(sub).font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Tema.textoSuave)
            }
            .tarjeta()
        }
        .buttonStyle(.plain)
    }

    private func dato(_ etiqueta: String, _ valor: String) -> some View {
        HStack {
            Text(etiqueta).font(.nunito(14, .bold)).foregroundStyle(Tema.textoSuave)
            Spacer()
            Text(valor).font(.nunito(15, .semibold)).foregroundStyle(Tema.texto)
        }
    }
}

/// Igual que la "Zona de peligro" de Configuración → Seguridad en la web.
struct EliminarCuentaView: View {
    @Environment(Sesion.self) private var sesion

    @State private var password = ""
    @State private var confirmacion = ""
    @State private var preguntar = false
    @State private var enviando = false
    @State private var error: String?

    private var listo: Bool {
        !password.isEmpty && confirmacion.trimmingCharacters(in: .whitespaces).uppercased() == "ELIMINAR" && !enviando
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: "trash.fill").foregroundStyle(Color(hex: 0xDC3545))
                    VStack(alignment: .leading) {
                        Text("Eliminar mi cuenta").font(.nunito(18, .heavy)).foregroundStyle(Color(hex: 0xDC3545))
                        Text("Esta acción es permanente").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                }
                Text("Se borrarán para siempre tu cuenta y todos tus datos: cotizaciones, ventas, clientes, materiales, recetas, equipos, configuración y logo. Si tienes una suscripción activa, se cancelará de inmediato y no se te volverá a cobrar.")
                    .font(.nunito(14)).foregroundStyle(Tema.texto)
                Text("No se puede deshacer.").font(.nunito(14, .heavy)).foregroundStyle(Color(hex: 0xDC3545))

                VStack(alignment: .leading, spacing: 6) {
                    Text("Tu contraseña actual").etiquetaCampo()
                    SecureField("", text: $password).textContentType(.password).campo()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Escribe ELIMINAR para confirmar").etiquetaCampo()
                    TextField("ELIMINAR", text: $confirmacion)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .campo()
                }
                if let error {
                    Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                }
                Button {
                    preguntar = true
                } label: {
                    if enviando { ProgressView() } else { Label("Eliminar mi cuenta para siempre", systemImage: "trash.fill") }
                }
                .buttonStyle(BotonContorno(color: Color(hex: 0xDC3545)))
                .disabled(!listo)
                .opacity(listo ? 1 : 0.5)
            }
            .padding(18)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(hex: 0xDC3545), lineWidth: 1))
            .padding(14)
        }
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Eliminar cuenta")
        .navigationBarTitleDisplayMode(.inline)
        .alert("¿Seguro?", isPresented: $preguntar) {
            Button("Cancelar", role: .cancel) {}
            Button("Eliminar", role: .destructive) { Task { await eliminar() } }
        } message: {
            Text("Tu cuenta y todos tus datos se borrarán para siempre.")
        }
    }

    private func eliminar() async {
        enviando = true
        error = nil
        defer { enviando = false }
        do {
            try await sesion.eliminarCuenta(password: password)
        } catch {
            self.error = error.localizedDescription
        }
    }
}
