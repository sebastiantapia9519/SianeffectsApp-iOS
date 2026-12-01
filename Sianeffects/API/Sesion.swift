import Foundation
import Observation
import UIKit

/// Estado de la sesión: ¿hay usuario? Toda la app lo lee desde el environment.
@Observable
final class Sesion {
    enum Estado {
        case cargando      // revisando si hay un token guardado
        case sinSesion
        case conSesion
    }

    private(set) var estado: Estado = .cargando
    private(set) var perfil: Perfil?
    private(set) var token: String?
    /// Sube cuando cambian materiales, equipos o configuración, para que el cotizador recargue.
    var versionCatalogo = 0
    /// Lo que muestra la campanita de arriba.
    private(set) var notificaciones: [Notificacion] = []
    private var ultimaCargaAvisos: Date?
    /// Una pantalla pide cambiar de pestaña (p. ej. un aviso de stock abre Inventario).
    var irAPestana: InicioView.Pestana?

    private let api = APIClient.shared

    /// Al abrir la app: si hay token guardado, comprobamos que siga sirviendo.
    func restaurar() async {
        guard let guardado = Keychain.leerToken() else {
            estado = .sinSesion
            return
        }
        token = guardado
        do {
            perfil = try await api.get("me", token: guardado)
            estado = .conSesion
        } catch let error as APIError where error.requiereLogin {
            cerrarLocal()
        } catch {
            // Sin internet: dejamos entrar con el token; las pantallas mostrarán el error
            estado = .conSesion
        }
    }

    func iniciarSesion(email: String, password: String) async throws {
        struct Cuerpo: Encodable { let email: String; let password: String; let dispositivo: String }
        let respuesta: LoginRespuesta = try await api.post(
            "auth/login", token: nil,
            cuerpo: Cuerpo(email: email, password: password, dispositivo: UIDevice.current.name)
        )
        Keychain.guardarToken(respuesta.token)
        token = respuesta.token
        perfil = try? await api.get("me", token: respuesta.token)
        estado = .conSesion
    }

    // MARK: Registro (POST /auth/registro → código al correo → POST /auth/verificar)

    struct DatosRegistro: Encodable {
        var username = ""
        var email = ""
        var password = ""
        var companyName = ""
        var telefono = ""
        var codigoEmbajadora = ""
        var aceptaTerminos = false

        enum CodingKeys: String, CodingKey {
            case username, email, password, telefono
            case companyName = "company_name", codigoEmbajadora = "codigo_embajadora", aceptaTerminos = "acepta_terminos"
        }
    }

    func registrar(_ datos: DatosRegistro) async throws {
        let _: OkRespuesta = try await api.post("auth/registro", token: nil, cuerpo: datos)
    }

    /// Si el código es correcto la cuenta queda activa y entra directo.
    func verificar(email: String, codigo: String) async throws {
        struct Cuerpo: Encodable { let email: String; let codigo: String; let dispositivo: String }
        let respuesta: LoginRespuesta = try await api.post(
            "auth/verificar", token: nil,
            cuerpo: Cuerpo(email: email, codigo: codigo, dispositivo: UIDevice.current.name)
        )
        Keychain.guardarToken(respuesta.token)
        token = respuesta.token
        perfil = try? await api.get("me", token: respuesta.token)
        estado = .conSesion
    }

    func reenviarCodigo(email: String) async throws {
        struct Cuerpo: Encodable { let email: String }
        let _: OkRespuesta = try await api.post("auth/reenviar-codigo", token: nil, cuerpo: Cuerpo(email: email))
    }

    func refrescarPerfil() async {
        guard let token else { return }
        if let nuevo: Perfil = try? await api.get("me", token: token) {
            perfil = nuevo
        }
    }

    /// Recarga la campanita; `forzar` ignora el tope de una vez cada 60 s.
    func cargarNotificaciones(forzar: Bool = false) async {
        guard let token else { return }
        if !forzar, let ultima = ultimaCargaAvisos, Date().timeIntervalSince(ultima) < 60 { return }
        ultimaCargaAvisos = Date()
        if let r: ListaNotificaciones = try? await api.get("notificaciones", token: token) {
            notificaciones = r.notificaciones
        }
    }

    func cerrarNotificacion(_ aviso: Notificacion) async throws {
        let r: ListaNotificaciones = try await api.post("notificaciones/\(aviso.id)/cerrar", token: token, cuerpo: Vacio())
        notificaciones = r.notificaciones
    }

    func cerrarSesion() async {
        if let token {
            let _: OkRespuesta? = try? await api.post("auth/logout", token: token, cuerpo: Vacio())
        }
        cerrarLocal()
    }

    func eliminarCuenta(password: String) async throws {
        struct Cuerpo: Encodable { let password: String; let confirmacion: String }
        let _: OkRespuesta = try await api.delete(
            "cuenta", token: token, cuerpo: Cuerpo(password: password, confirmacion: "ELIMINAR")
        )
        cerrarLocal()
    }

    /// Para cuando una pantalla recibe 401: el token caducó o se cerró en otro lado.
    func manejar(_ error: Error) {
        if let error = error as? APIError, error.requiereLogin {
            cerrarLocal()
        }
    }

    private func cerrarLocal() {
        Keychain.borrarToken()
        token = nil
        perfil = nil
        notificaciones = []
        ultimaCargaAvisos = nil
        estado = .sinSesion
    }
}
