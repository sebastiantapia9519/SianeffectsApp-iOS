import SwiftUI

/// Copia del login web (templates/login.html + partials/auth_estilos.html).
struct LoginView: View {
    @Environment(Sesion.self) private var sesion

    @State private var email = ""
    @State private var password = ""
    @State private var verPassword = false
    @State private var enviando = false
    @State private var error: String?
    @State private var registro = false
    @State private var porVerificar: String?
    @FocusState private var campo: Campo?

    private enum Campo { case email, password }

    private var camposCompletos: Bool { email.contains("@") && !password.isEmpty }
    private var listo: Bool { camposCompletos && !enviando }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Image("LogoHorizontal")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 46)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 22)
                    .accessibilityLabel("Sianeffects Cotizador")

                Text("Qué gusto verte")
                    .font(.nunito(32, .black))
                    .foregroundStyle(Tema.tinta)
                Text("Entra a tu cotizador.")
                    .font(.nunito(16, .bold))
                    .foregroundStyle(Tema.grisAuth)
                    .padding(.top, 4)
                    .padding(.bottom, 26)

                VStack(spacing: 14) {
                    TextField("Correo electrónico", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($campo, equals: .email)
                        .submitLabel(.next)
                        .onSubmit { campo = .password }
                        .campoAuth(activo: campo == .email)

                    HStack {
                        Group {
                            if verPassword {
                                TextField("Contraseña", text: $password)
                            } else {
                                SecureField("Contraseña", text: $password)
                            }
                        }
                        .textContentType(.password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($campo, equals: .password)
                        .submitLabel(.go)
                        .onSubmit { Task { await entrar() } }

                        Button {
                            verPassword.toggle()
                        } label: {
                            Image(systemName: verPassword ? "eye.slash.fill" : "eye.fill")
                                .foregroundStyle(Tema.grisAuth.opacity(0.7))
                        }
                        .accessibilityLabel(verPassword ? "Ocultar contraseña" : "Mostrar contraseña")
                    }
                    .campoAuth(activo: campo == .password)
                }

                HStack {
                    Spacer()
                    Link("¿Olvidaste tu contraseña?", destination: APIClient.shared.web("forgot-password"))
                        .font(.nunito(14, .heavy))
                        .foregroundStyle(Tema.menta)
                }
                .padding(.top, 14)

                if let error {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(.nunito(14, .bold))
                        .foregroundStyle(Color(hex: 0xC0392B))
                        .padding(.top, 14)
                        .accessibilityIdentifier("errorLogin")
                }

                Button {
                    Task { await entrar() }
                } label: {
                    Group {
                        if enviando { ProgressView().tint(.white) } else { Text("Entrar") }
                    }
                }
                .buttonStyle(BotonPildora(fondo: camposCompletos ? Tema.coral : Tema.coral.opacity(0.55)))
                .disabled(!camposCompletos)
                .allowsHitTesting(!enviando)
                .padding(.top, 22)
                .accessibilityIdentifier("botonEntrar")

                HStack(spacing: 12) {
                    Rectangle().fill(Tema.linea).frame(height: 1)
                    Text("¿Todavía no tienes cuenta?")
                        .font(.nunito(14, .bold))
                        .foregroundStyle(Tema.grisAuth)
                        .fixedSize()
                    Rectangle().fill(Tema.linea).frame(height: 1)
                }
                .padding(.vertical, 22)

                Button { registro = true } label: {
                    Text("Crear cuenta gratis")
                        .font(.nunito(16, .heavy))
                        .foregroundStyle(Tema.tinta)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity)
                        .overlay(Capsule().stroke(Tema.linea, lineWidth: 2))
                }
                .accessibilityIdentifier("botonCrearCuenta")
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 32)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(Tema.linea, lineWidth: 1))
            .shadow(color: Color(hex: 0x3A3145).opacity(0.08), radius: 24, y: 12)
            .padding(.horizontal, 18)
            .padding(.vertical, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tema.crema.ignoresSafeArea())
        .sheet(isPresented: $registro) { RegistroView() }
        .sheet(item: Binding(get: { porVerificar.map(CorreoPendiente.init) }, set: { porVerificar = $0?.id })) { pendiente in
            NavigationStack { VerificarCorreoView(email: pendiente.id, reenviarAlAbrir: true) }
        }
        #if DEBUG
        .onAppear {
            // Solo desarrollo: rellena el login con SIAN_DEV_EMAIL / SIAN_DEV_PASSWORD
            let env = ProcessInfo.processInfo.environment
            if email.isEmpty, let e = env["SIAN_DEV_EMAIL"] { email = e }
            if password.isEmpty, let p = env["SIAN_DEV_PASSWORD"] { password = p }
        }
        #endif
    }

    private func entrar() async {
        guard listo else { return }
        enviando = true
        error = nil
        defer { enviando = false }
        do {
            try await sesion.iniciarSesion(email: email.trimmingCharacters(in: .whitespaces), password: password)
        } catch let error as APIError where error.code == "EMAIL_NO_VERIFICADO" {
            // Se registró pero no puso el código: lo llevamos directo a verificar
            porVerificar = email.trimmingCharacters(in: .whitespaces).lowercased()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct CorreoPendiente: Identifiable { let id: String }

extension View {
    func campoAuth(activo: Bool) -> some View {
        font(.nunito(17, .semibold))
            .foregroundStyle(Tema.tinta)
            .padding(.horizontal, 18)
            .padding(.vertical, 18)
            .background(Tema.tarjeta, in: .rect(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(activo ? Color(hex: 0xF4A3A0) : Tema.linea, lineWidth: 2)
            )
    }
}

#Preview {
    LoginView().environment(Sesion())
}
