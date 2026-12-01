import SwiftUI
import PhotosUI

// MARK: - Mi perfil

struct DatosPerfil: Codable, Equatable {
    var username: String
    var email: String
    var telefono: String
    var countryCode: String
    enum CodingKeys: String, CodingKey {
        case username, email, telefono, countryCode = "country_code"
    }
}

private struct PeticionPerfil: Encodable {
    let username: String
    let email: String
    let telefono: String
    let country_code: String
    let password_actual: String?
}

/// Configuración → Mi Perfil de la web: usuario, correo, teléfono y país.
struct PerfilView: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss

    @State private var datos: DatosPerfil?
    @State private var original: DatosPerfil?
    @State private var passwordActual = ""
    @State private var guardando = false
    @State private var error: String?
    @State private var listo = false

    static let paises: [(String, String)] = [
        ("MX", "🇲🇽 México (+52)"), ("US", "🇺🇸 Estados Unidos (+1)"), ("CA", "🇨🇦 Canadá (+1)"),
        ("CO", "🇨🇴 Colombia (+57)"), ("AR", "🇦🇷 Argentina (+54)"), ("CL", "🇨🇱 Chile (+56)"),
        ("PE", "🇵🇪 Perú (+51)"), ("EC", "🇪🇨 Ecuador (+593)"), ("VE", "🇻🇪 Venezuela (+58)"),
        ("GT", "🇬🇹 Guatemala (+502)"), ("CR", "🇨🇷 Costa Rica (+506)"), ("PA", "🇵🇦 Panamá (+507)"),
        ("UY", "🇺🇾 Uruguay (+598)"), ("PY", "🇵🇾 Paraguay (+595)"), ("ES", "🇪🇸 España (+34)"),
    ]

    private var cambiaCorreo: Bool {
        guard let datos, let original else { return false }
        return datos.email.trimmingCharacters(in: .whitespaces).lowercased() != original.email.lowercased()
    }

    var body: some View {
        ScrollView {
            if let binding = Binding($datos) {
                VStack(alignment: .leading, spacing: 16) {
                    campo("Nombre de usuario", binding.username, placeholder: "minegocio")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    campo("Correo", binding.email, placeholder: "tu@correo.com")
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if cambiaCorreo {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Contraseña actual").etiquetaCampo()
                            SecureField("Para confirmar el cambio de correo", text: $passwordActual)
                                .textContentType(.password)
                                .font(.nunito(16)).padding(12).campo()
                            Text("Con el correo nuevo es con el que entrarás a la app y a la web.")
                                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Teléfono").etiquetaCampo()
                        HStack(spacing: 8) {
                            Menu {
                                Picker("País", selection: binding.countryCode) {
                                    ForEach(Self.paises, id: \.0) { Text($0.1).tag($0.0) }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(Self.paises.first { $0.0 == binding.wrappedValue.countryCode }
                                        .map { String($0.1.split(separator: " ").first ?? "") + " " + ($0.1.split(separator: "(").last.map { "(" + $0 } ?? "") }
                                        ?? binding.wrappedValue.countryCode)
                                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                                }
                                .font(.nunito(16, .semibold))
                                .foregroundStyle(Tema.texto)
                                .fixedSize()
                                .padding(12)
                                .campo()
                            }
                            .accessibilityLabel("País")
                            TextField("10 dígitos", text: binding.telefono)
                                .keyboardType(.phonePad)
                                .textContentType(.telephoneNumber)
                                .font(.nunito(16)).padding(12).campo()
                        }
                    }
                    if let error {
                        Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
                    }
                    Button {
                        Task { await guardar() }
                    } label: {
                        if guardando { ProgressView().tint(.white) } else { Label("Guardar", systemImage: "checkmark.circle.fill") }
                    }
                    .buttonStyle(BotonPildora(fondo: Tema.turquesa))
                    .disabled(datos == original || guardando || (cambiaCorreo && passwordActual.isEmpty))
                    .opacity(datos == original ? 0.5 : 1)
                }
                .padding(16)
            } else if let error {
                mensaje(icono: "wifi.exclamationmark", titulo: "No se pudo cargar", texto: error) {
                    Task { await cargar() }
                }
                .padding(16)
            } else {
                ProgressView().padding(.top, 60)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Mi perfil")
        .navigationBarTitleDisplayMode(.inline)
        .task { await cargar() }
        .alert("Perfil actualizado", isPresented: $listo) {
            Button("OK") { dismiss() }
        }
    }

    private func campo(_ titulo: String, _ texto: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titulo).etiquetaCampo()
            TextField(placeholder, text: texto).font(.nunito(16)).padding(12).campo()
        }
    }

    private func cargar() async {
        do {
            let d: DatosPerfil = try await APIClient.shared.get("perfil", token: sesion.token)
            datos = d
            original = d
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }

    private func guardar() async {
        guard let datos else { return }
        guardando = true
        error = nil
        defer { guardando = false }
        do {
            let nuevo: DatosPerfil = try await APIClient.shared.put("perfil", token: sesion.token, cuerpo: PeticionPerfil(
                username: datos.username, email: datos.email, telefono: datos.telefono,
                country_code: datos.countryCode, password_actual: cambiaCorreo ? passwordActual : nil))
            self.datos = nuevo
            original = nuevo
            passwordActual = ""
            await sesion.refrescarPerfil()
            listo = true
        } catch {
            sesion.manejar(error)
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }
}

// MARK: - Cambiar contraseña

struct CambiarPasswordView: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var dismiss
    @State private var actual = ""
    @State private var nueva = ""
    @State private var repetir = ""
    @State private var guardando = false
    @State private var error: String?
    @State private var listo = false

    private var problema: String? {
        if nueva.isEmpty { return nil }
        if nueva.count < 6 { return "Mínimo 6 caracteres." }
        if !repetir.isEmpty && repetir != nueva { return "Las contraseñas no coinciden." }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                secreto("Contraseña actual", $actual, contenido: .password)
                secreto("Contraseña nueva", $nueva, contenido: .newPassword)
                secreto("Repite la contraseña nueva", $repetir, contenido: .newPassword)
                if let aviso = problema ?? error {
                    Text(aviso).font(.nunito(13, .semibold)).foregroundStyle(.red)
                }
                Text("Al cambiarla se cierra tu sesión en otros dispositivos con la app. En este iPhone sigues dentro.")
                    .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                Button {
                    Task { await guardar() }
                } label: {
                    if guardando { ProgressView().tint(.white) } else { Label("Cambiar contraseña", systemImage: "lock.rotation") }
                }
                .buttonStyle(BotonPildora(fondo: Tema.rosa))
                .disabled(actual.isEmpty || nueva.count < 6 || nueva != repetir || guardando)
            }
            .padding(16)
        }
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Contraseña")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Contraseña actualizada", isPresented: $listo) {
            Button("OK") { dismiss() }
        } message: {
            Text("Usa la nueva la próxima vez que entres, también en la web.")
        }
    }

    private func secreto(_ titulo: String, _ texto: Binding<String>, contenido: UITextContentType) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(titulo).etiquetaCampo()
            SecureField("••••••", text: texto)
                .textContentType(contenido)
                .font(.nunito(16)).padding(12).campo()
        }
    }

    private struct Cuerpo: Encodable { let actual: String; let nueva: String }
    private struct Respuesta: Decodable { let ok: Bool }

    private func guardar() async {
        guardando = true
        error = nil
        defer { guardando = false }
        do {
            let _: Respuesta = try await APIClient.shared.post("perfil/password", token: sesion.token,
                                                               cuerpo: Cuerpo(actual: actual, nueva: nueva))
            actual = ""; nueva = ""; repetir = ""
            listo = true
        } catch {
            sesion.manejar(error)
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }
}

// MARK: - Logo o emoji del negocio

/// Igual que "Identidad" en Mi Negocio de la web: logo subido o un emoji.
struct LogoNegocioEditor: View {
    @Environment(Sesion.self) private var sesion
    @Binding var config: ConfiguracionNegocio
    var soloLectura: Bool
    /// Avisa a la pantalla que el logo cambió en el servidor (ya guardado).
    var alCambiar: (String?) -> Void

    @State private var foto: PhotosPickerItem?
    @State private var subiendo = false
    @State private var error: String?
    @State private var eligiendoEmoji = false

    static let emojis = ["🎨", "🍔", "🧵", "👗", "💻", "📸", "🪴", "☕", "💅", "🔨", "🚗", "📱", "🎮", "📚", "🛒"]

    private var logo: URL? {
        guard let s = config.logoUrl, !s.isEmpty else { return nil }
        return URL(string: s)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Logo o emoji").etiquetaCampo()
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(Tema.caja)
                    if let logo {
                        AsyncImage(url: logo) { img in
                            img.resizable().scaledToFit()
                        } placeholder: { ProgressView() }
                        .padding(6)
                    } else {
                        Text(config.iconoEmpresa ?? "🎨").font(.system(size: 34))
                    }
                    if subiendo {
                        RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.35))
                        ProgressView().tint(.white)
                    }
                }
                .frame(width: 72, height: 72)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Tema.borde, lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    PhotosPicker(selection: $foto, matching: .images) {
                        Label(logo == nil ? "Subir logo" : "Cambiar logo", systemImage: "photo.on.rectangle")
                            .font(.nunito(14, .heavy))
                    }
                    .tint(Tema.rosa)
                    Button {
                        eligiendoEmoji.toggle()
                    } label: {
                        Label(logo == nil ? "Cambiar emoji" : "Usar emoji en su lugar", systemImage: "face.smiling")
                            .font(.nunito(14, .heavy))
                    }
                    .tint(Tema.textoSuave)
                }
                Spacer()
            }
            if eligiendoEmoji {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 8) {
                    ForEach(Self.emojis, id: \.self) { e in
                        Button {
                            Task { await usarEmoji(e) }
                        } label: {
                            Text(e).font(.system(size: 26))
                                .frame(maxWidth: .infinity, minHeight: 46)
                                .background(e == config.iconoEmpresa && logo == nil ? Tema.rosaSuave : Tema.caja,
                                            in: .rect(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .stroke(e == config.iconoEmpresa && logo == nil ? Tema.rosa : Tema.borde, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text("Sale arriba de tus tickets y cotizaciones. PNG o JPG, de preferencia cuadrado.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            if let error {
                Text(error).font(.nunito(13, .semibold)).foregroundStyle(.red)
            }
        }
        .disabled(soloLectura || subiendo)
        .onChange(of: foto) { _, item in
            guard let item else { return }
            Task { await subir(item) }
        }
    }

    /// Reduce la foto a 1024 px como máximo y la manda en PNG (conserva el fondo transparente).
    private func preparar(_ datos: Data) -> Data? {
        guard let imagen = UIImage(data: datos) else { return nil }
        let lado = max(imagen.size.width, imagen.size.height)
        let escala = min(1, 1024 / lado)
        let tam = CGSize(width: (imagen.size.width * escala).rounded(), height: (imagen.size.height * escala).rounded())
        let formato = UIGraphicsImageRendererFormat()
        formato.scale = 1
        formato.preferredRange = .standard
        let lista = UIGraphicsImageRenderer(size: tam, format: formato).image { _ in
            imagen.draw(in: CGRect(origin: .zero, size: tam))
        }
        return lista.pngData()
    }

    private struct RespuestaLogo: Decodable {
        let logoUrl: String?
        enum CodingKeys: String, CodingKey { case logoUrl = "logo_url" }
    }

    private func subir(_ item: PhotosPickerItem) async {
        subiendo = true
        error = nil
        defer { subiendo = false; foto = nil }
        do {
            guard let crudo = try await item.loadTransferable(type: Data.self), let png = preparar(crudo) else {
                error = "No se pudo leer esa imagen."
                return
            }
            let r: RespuestaLogo = try await APIClient.shared.subirArchivo(
                "configuracion/logo", token: sesion.token, campo: "logo", nombre: "logo.png", tipo: "image/png", datos: png)
            config.logoUrl = r.logoUrl
            eligiendoEmoji = false
            alCambiar(r.logoUrl)
        } catch {
            sesion.manejar(error)
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }

    private struct CuerpoEmoji: Encodable { let icono_empresa: String }

    private func usarEmoji(_ e: String) async {
        error = nil
        subiendo = true
        defer { subiendo = false }
        do {
            if logo != nil {
                let _: RespuestaLogo = try await APIClient.shared.delete(
                    "configuracion/logo", token: sesion.token, cuerpo: CuerpoEmoji(icono_empresa: e))
                config.logoUrl = nil
                config.iconoEmpresa = e
                alCambiar(nil)
            } else {
                config.iconoEmpresa = e   // se guarda con "Guardar cambios"
            }
            eligiendoEmoji = false
        } catch {
            sesion.manejar(error)
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }
}
