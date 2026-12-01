import Foundation

/// Error que se le muestra al usuario. El servidor responde {"error": "...", "code": "..."}.
struct APIError: LocalizedError {
    let mensaje: String
    let code: String?
    let status: Int
    /// Recetas que usan un material/equipo (cuando no se puede borrar).
    var recetas: [String]? = nil

    var errorDescription: String? { mensaje }

    /// El token ya no sirve: hay que volver a iniciar sesión.
    var requiereLogin: Bool { status == 401 && code != "CREDENCIALES" }
}

private struct ErrorBody: Decodable {
    let error: String
    let code: String?
    let recetas: [String]?
}

/// Habla con la API de Flask (/api/v1). La dirección sale de Info.plist (APIBaseURL):
/// en Debug es tu servidor local, en Release es sianeffects.com.
struct APIClient {
    static let shared = APIClient()

    let baseURL: URL

    static let produccion = URL(string: "https://sianeffects.com/api/v1")!

    init() {
        #if targetEnvironment(simulator)
        // Simulador: tu Flask local (Debug) o producción (Release), según Info.plist
        let texto = Bundle.main.object(forInfoDictionaryKey: "APIBaseURL") as? String
        baseURL = URL(string: texto ?? "") ?? Self.produccion
        #else
        // iPhone real: 127.0.0.1 sería el propio celular, así que siempre producción
        baseURL = Self.produccion
        #endif
    }

    /// Página de la web (misma dirección que la API sin "/api/v1"), p. ej. web("registro").
    func web(_ ruta: String) -> URL {
        let base = baseURL.absoluteString.replacingOccurrences(of: "/api/v1", with: "")
        return URL(string: base + "/" + ruta)!
    }

    func get<T: Decodable>(_ ruta: String, token: String?, query: [String: String] = [:]) async throws -> T {
        try await enviar(ruta, metodo: "GET", token: token, query: query, cuerpo: Optional<Vacio>.none)
    }

    func post<T: Decodable, B: Encodable>(_ ruta: String, token: String?, cuerpo: B) async throws -> T {
        try await enviar(ruta, metodo: "POST", token: token, cuerpo: cuerpo)
    }

    func put<T: Decodable, B: Encodable>(_ ruta: String, token: String?, cuerpo: B) async throws -> T {
        try await enviar(ruta, metodo: "PUT", token: token, cuerpo: cuerpo)
    }

    func delete<T: Decodable, B: Encodable>(_ ruta: String, token: String?, cuerpo: B) async throws -> T {
        try await enviar(ruta, metodo: "DELETE", token: token, cuerpo: cuerpo)
    }

    /// Descarga un archivo (p. ej. el Excel) y lo deja en una carpeta temporal con su nombre.
    func descargarArchivo(_ ruta: String, token: String?, nombrePorDefecto: String) async throws -> URL {
        var peticion = URLRequest(url: baseURL.appending(path: ruta))
        peticion.timeoutInterval = 60
        if let token { peticion.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let datos: Data
        let respuesta: URLResponse
        do {
            (datos, respuesta) = try await URLSession.shared.data(for: peticion)
        } catch {
            throw APIError(mensaje: "No hay conexión con el servidor. Revisa tu internet.", code: "SIN_CONEXION", status: 0)
        }
        let http = respuesta as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let cuerpo = try? JSONDecoder().decode(ErrorBody.self, from: datos)
            throw APIError(mensaje: cuerpo?.error ?? "Ocurrió un error (\(status)). Intenta de nuevo.",
                           code: cuerpo?.code, status: status, recetas: nil)
        }
        // Nombre que manda el servidor en Content-Disposition (filename=...)
        var nombre = nombrePorDefecto
        if let disp = http?.value(forHTTPHeaderField: "Content-Disposition"),
           let r = disp.range(of: "filename=") {
            let n = disp[r.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "\"; "))
            if !n.isEmpty, !n.contains("/") { nombre = n }
        }
        let carpeta = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: carpeta, withIntermediateDirectories: true)
        let url = carpeta.appending(path: nombre)
        try datos.write(to: url, options: .atomic)
        return url
    }

    /// Sube un archivo como multipart/form-data (p. ej. el logo del negocio).
    func subirArchivo<T: Decodable>(_ ruta: String, token: String?, campo: String, nombre: String,
                                    tipo: String, datos archivo: Data) async throws -> T {
        let limite = "Sian-\(UUID().uuidString)"
        var cuerpo = Data()
        cuerpo.append(Data("--\(limite)\r\n".utf8))
        cuerpo.append(Data("Content-Disposition: form-data; name=\"\(campo)\"; filename=\"\(nombre)\"\r\n".utf8))
        cuerpo.append(Data("Content-Type: \(tipo)\r\n\r\n".utf8))
        cuerpo.append(archivo)
        cuerpo.append(Data("\r\n--\(limite)--\r\n".utf8))
        return try await enviar(ruta, metodo: "POST", token: token, cuerpo: Optional<Vacio>.none,
                                crudo: (cuerpo, "multipart/form-data; boundary=\(limite)"))
    }

    private func enviar<T: Decodable, B: Encodable>(
        _ ruta: String, metodo: String, token: String?, query: [String: String] = [:], cuerpo: B?,
        crudo: (Data, String)? = nil
    ) async throws -> T {
        var componentes = URLComponents(url: baseURL.appending(path: ruta), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            componentes.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        }

        var peticion = URLRequest(url: componentes.url!)
        peticion.httpMethod = metodo
        peticion.timeoutInterval = 15
        peticion.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token {
            peticion.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let cuerpo {
            peticion.setValue("application/json", forHTTPHeaderField: "Content-Type")
            peticion.httpBody = try JSONEncoder().encode(cuerpo)
        }
        if let crudo {
            peticion.setValue(crudo.1, forHTTPHeaderField: "Content-Type")
            peticion.httpBody = crudo.0
            peticion.timeoutInterval = 60
        }

        let datos: Data
        let respuesta: URLResponse
        do {
            (datos, respuesta) = try await URLSession.shared.data(for: peticion)
        } catch let error as URLError where error.code == .cancelled {
            // La pantalla se cerró o cambió antes de que llegara la respuesta: no es un error real
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .timedOut {
            throw APIError(mensaje: "El servidor tardó demasiado en responder. Intenta de nuevo.", code: "SIN_CONEXION", status: 0)
        } catch {
            throw APIError(mensaje: "No hay conexión con el servidor. Revisa tu internet.", code: "SIN_CONEXION", status: 0)
        }

        let status = (respuesta as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let cuerpoError = try? JSONDecoder().decode(ErrorBody.self, from: datos)
            // 404 sin JSON = el servidor todavía no tiene esta ruta (falta subir la versión nueva del backend)
            let porDefecto = status == 404
                ? "Esta sección todavía no está disponible en el servidor."
                : "Ocurrió un error (\(status)). Intenta de nuevo."
            throw APIError(
                mensaje: cuerpoError?.error ?? porDefecto,
                code: cuerpoError?.code,
                status: status,
                recetas: cuerpoError?.recetas
            )
        }

        do {
            return try JSONDecoder().decode(T.self, from: datos)
        } catch {
            throw APIError(mensaje: "Respuesta inesperada del servidor.", code: "DECODIFICACION", status: status)
        }
    }
}

struct Vacio: Codable {}
