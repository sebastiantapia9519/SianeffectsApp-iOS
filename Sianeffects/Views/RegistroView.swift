import SwiftUI

/// Crear cuenta desde la app: mismos campos que templates/registro.html.
/// Después pide el código de 6 dígitos que llega al correo (VerificarCorreoView).
struct RegistroView: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar

    @State private var datos = Sesion.DatosRegistro()
    @State private var confirmar = ""
    @State private var verPassword = false
    @State private var conCodigo = false
    @State private var enviando = false
    @State private var error: String?
    @State private var ruta: [String] = []
    @FocusState private var campo: Campo?

    private enum Campo: Hashable { case usuario, marca, email, telefono, password, confirmar, codigo }

    private var problema: String? {
        if datos.username.trimmingCharacters(in: .whitespaces).count < 3 { return "Escribe un usuario (mínimo 3 letras)." }
        if datos.companyName.trimmingCharacters(in: .whitespaces).isEmpty { return "Escribe el nombre de tu marca." }
        if !datos.email.contains("@") || !datos.email.contains(".") { return "Escribe un correo válido." }
        let digitos = datos.telefono.filter(\.isNumber)
        if !digitos.isEmpty && digitos.count < 10 { return "El teléfono debe tener al menos 10 dígitos." }
        if datos.password.count < 6 { return "La contraseña debe tener al menos 6 caracteres." }
        if datos.password != confirmar { return "Las contraseñas no coinciden." }
        if !datos.aceptaTerminos { return "Acepta los términos para continuar." }
        return nil
    }

    var body: some View {
        NavigationStack(path: $ruta) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Image("LogoHorizontal")
                        .resizable().scaledToFit()
                        .frame(height: 40)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 18)
                        .accessibilityHidden(true)

                    Text("Crea tu cuenta")
                        .font(.nunito(30, .black))
                        .foregroundStyle(Tema.tinta)
                    Text("Prueba gratis. Sin tarjeta.")
                        .font(.nunito(16, .bold))
                        .foregroundStyle(Tema.grisAuth)
                        .padding(.top, 4)
                        .padding(.bottom, 22)

                    VStack(spacing: 12) {
                        HStack(spacing: 10) {
                            TextField("Usuario", text: $datos.username)
                                .textContentType(.username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .focused($campo, equals: .usuario)
                                .submitLabel(.next).onSubmit { campo = .marca }
                                .campoAuth(activo: campo == .usuario)
                            TextField("Tu marca", text: $datos.companyName)
                                .textContentType(.organizationName)
                                .focused($campo, equals: .marca)
                                .submitLabel(.next).onSubmit { campo = .email }
                                .campoAuth(activo: campo == .marca)
                        }
                        TextField("Correo electrónico", text: $datos.email)
                            .textContentType(.emailAddress)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($campo, equals: .email)
                            .submitLabel(.next).onSubmit { campo = .telefono }
                            .campoAuth(activo: campo == .email)
                        TextField("Teléfono / WhatsApp (opcional)", text: $datos.telefono)
                            .textContentType(.telephoneNumber)
                            .keyboardType(.phonePad)
                            .focused($campo, equals: .telefono)
                            .campoAuth(activo: campo == .telefono)
                        campoClave("Contraseña", texto: $datos.password, foco: .password)
                        campoClave("Confirmar contraseña", texto: $confirmar, foco: .confirmar)
                    }

                    Toggle(isOn: $datos.aceptaTerminos) {
                        Text("Acepto los [Términos y Condiciones](\(APIClient.shared.web("terminos").absoluteString)) y el [Aviso de Privacidad](\(APIClient.shared.web("privacidad").absoluteString)).")
                            .font(.nunito(13, .semibold))
                            .foregroundStyle(Tema.grisAuth)
                            .tint(Tema.menta)
                    }
                    .toggleStyle(CasillaAuth())
                    .padding(.top, 16)

                    DisclosureGroup(isExpanded: $conCodigo) {
                        TextField("Ej. SIAN123", text: $datos.codigoEmbajadora)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .focused($campo, equals: .codigo)
                            .campoAuth(activo: campo == .codigo)
                            .padding(.top, 8)
                    } label: {
                        Text("¿Tienes código de embajadora?")
                            .font(.nunito(14, .heavy))
                            .foregroundStyle(Tema.menta)
                    }
                    .tint(Tema.menta)
                    .padding(.top, 14)

                    if let error {
                        Label(error, systemImage: "exclamationmark.circle.fill")
                            .font(.nunito(14, .bold))
                            .foregroundStyle(Color(hex: 0xC0392B))
                            .padding(.top, 14)
                    }

                    Button { Task { await crear() } } label: {
                        Group {
                            if enviando { ProgressView().tint(.white) } else { Text("Crear cuenta gratis") }
                        }
                    }
                    .buttonStyle(BotonPildora(fondo: problema == nil ? Tema.coral : Tema.coral.opacity(0.55)))
                    .allowsHitTesting(!enviando)
                    .padding(.top, 20)
                    .accessibilityIdentifier("botonRegistrar")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 28)
                .background(Tema.tarjeta, in: .rect(cornerRadius: 24))
                .overlay(RoundedRectangle(cornerRadius: 24).stroke(Tema.linea, lineWidth: 1))
                .shadow(color: Color(hex: 0x3A3145).opacity(0.08), radius: 24, y: 12)
                .padding(18)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Tema.crema.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { cerrar() }.font(.nunito(16, .bold)).tint(Tema.tinta)
                }
            }
            .navigationDestination(for: String.self) { email in
                VerificarCorreoView(email: email)
            }
        }
    }

    private func campoClave(_ titulo: String, texto: Binding<String>, foco: Campo) -> some View {
        HStack {
            Group {
                if verPassword { TextField(titulo, text: texto) } else { SecureField(titulo, text: texto) }
            }
            .textContentType(.newPassword)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($campo, equals: foco)
            Button { verPassword.toggle() } label: {
                Image(systemName: verPassword ? "eye.slash.fill" : "eye.fill")
                    .foregroundStyle(Tema.grisAuth.opacity(0.7))
            }
            .accessibilityLabel(verPassword ? "Ocultar contraseña" : "Mostrar contraseña")
        }
        .campoAuth(activo: campo == foco)
    }

    private func crear() async {
        if let problema { error = problema; return }
        enviando = true
        error = nil
        defer { enviando = false }
        var limpio = datos
        limpio.email = datos.email.trimmingCharacters(in: .whitespaces).lowercased()
        limpio.username = datos.username.trimmingCharacters(in: .whitespaces)
        do {
            try await sesion.registrar(limpio)
            ruta.append(limpio.email)
        } catch let e as APIError where e.code == "EMAIL_NO_VERIFICADO" {
            ruta.append(limpio.email)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Casilla redonda con palomita, como el checkbox de términos de la web.
struct CasillaAuth: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button { configuration.isOn.toggle() } label: {
                Image(systemName: configuration.isOn ? "checkmark.square.fill" : "square")
                    .font(.system(size: 22))
                    .foregroundStyle(configuration.isOn ? Tema.coral : Tema.grisAuth.opacity(0.6))
            }
            .accessibilityLabel("Aceptar términos")
            .accessibilityValue(configuration.isOn ? "Sí" : "No")
            configuration.label
        }
    }
}

/// Pide el código de 6 dígitos. Al verificar, la sesión se abre sola.
struct VerificarCorreoView: View {
    @Environment(Sesion.self) private var sesion
    let email: String
    var reenviarAlAbrir = false

    @State private var codigo = ""
    @State private var enviando = false
    @State private var mensaje: String?
    @State private var error: String?
    @State private var espera = 0
    @FocusState private var enfocado: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Image(systemName: "envelope.badge.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Tema.coral)
                    .padding(.top, 8)
                Text("Revisa tu correo")
                    .font(.nunito(28, .black))
                    .foregroundStyle(Tema.tinta)
                (Text("Te mandamos un código de 6 dígitos a\n") + Text(email).fontWeight(.heavy))
                    .font(.nunito(15, .semibold))
                    .foregroundStyle(Tema.grisAuth)
                    .multilineTextAlignment(.center)

                TextField("000000", text: $codigo)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 34, weight: .heavy, design: .monospaced))
                    .tracking(8)
                    .focused($enfocado)
                    .campoAuth(activo: enfocado)
                    .onChange(of: codigo) { _, nuevo in
                        let limpio = String(nuevo.filter(\.isNumber).prefix(6))
                        if limpio != nuevo { codigo = limpio }
                        if limpio.count == 6 { Task { await verificar() } }
                    }
                    .accessibilityIdentifier("campoCodigo")

                if let error {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.nunito(14, .bold)).foregroundStyle(Color(hex: 0xC0392B))
                }
                if let mensaje {
                    Label(mensaje, systemImage: "checkmark.circle.fill")
                        .font(.nunito(14, .bold)).foregroundStyle(Tema.menta)
                }

                Button { Task { await verificar() } } label: {
                    Group { if enviando { ProgressView().tint(.white) } else { Text("Verificar y entrar") } }
                }
                .buttonStyle(BotonPildora(fondo: codigo.count == 6 ? Tema.coral : Tema.coral.opacity(0.55)))
                .disabled(codigo.count != 6)
                .allowsHitTesting(!enviando)

                Button { Task { await reenviar() } } label: {
                    Text(espera > 0 ? "Reenviar código en \(espera) s" : "No me llegó, reenviar código")
                        .font(.nunito(15, .heavy))
                        .foregroundStyle(espera > 0 ? Tema.grisAuth : Tema.menta)
                }
                .disabled(espera > 0)

                Text("El código vence en 10 minutos. Revisa también la carpeta de spam.")
                    .font(.nunito(13)).foregroundStyle(Tema.grisAuth)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 28)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Tema.linea, lineWidth: 1))
            .padding(18)
        }
        .background(Tema.crema.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .task {
            enfocado = true
            if reenviarAlAbrir { await reenviar() } else { await contar() }
        }
    }

    private func verificar() async {
        guard codigo.count == 6, !enviando else { return }
        enviando = true
        error = nil
        defer { enviando = false }
        do {
            try await sesion.verificar(email: email, codigo: codigo)
        } catch {
            self.error = error.localizedDescription
            codigo = ""
        }
    }

    private func reenviar() async {
        error = nil
        do {
            try await sesion.reenviarCodigo(email: email)
            mensaje = "Te mandamos un código nuevo."
        } catch let e as APIError where e.status == 429 {
            // Ya hay uno reciente: está bien, solo esperamos
        } catch {
            self.error = error.localizedDescription
        }
        await contar()
    }

    private func contar() async {
        espera = 60
        while espera > 0 {
            try? await Task.sleep(for: .seconds(1))
            if Task.isCancelled { return }
            espera -= 1
        }
    }
}
