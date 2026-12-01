import Foundation

// Estructuras que corresponden a las respuestas de /api/v1 (ver routes/api_v1.py)

struct Plan: Codable, Hashable {
    let proActivo: Bool
    let diaDeGracia: Bool
    let estado: String?
    let vence: String?

    enum CodingKeys: String, CodingKey {
        case proActivo = "pro_activo", diaDeGracia = "dia_de_gracia", estado, vence
    }
}

struct Usuario: Codable, Hashable {
    let id: Int
    let username: String
    let email: String
    let companyName: String?
    let plan: Plan

    enum CodingKeys: String, CodingKey {
        case id, username, email, plan, companyName = "company_name"
    }
}

struct Negocio: Codable, Hashable {
    let nombre: String?
    let logoUrl: String?
    let icono: String?
    let manoObraEnMinutos: Bool

    enum CodingKeys: String, CodingKey {
        case nombre, icono, logoUrl = "logo_url", manoObraEnMinutos = "mano_obra_en_minutos"
    }
}

/// GET /notificaciones: stock bajo, plan por vencer, mensajes y anuncios (como la campanita de la web).
struct Notificacion: Codable, Identifiable, Hashable {
    let id: String
    let tipo: String          // stock · plan · mensaje · anuncio
    let nivel: String         // danger · warning · info · success
    let titulo: String
    let mensaje: String
    let url: String?
    let red: String?          // instagram, tiktok, whatsapp… (para el ícono)
    let destino: String?      // inventario · cuenta
    let cerrable: Bool
    let fecha: String?
}

struct ListaNotificaciones: Codable {
    let notificaciones: [Notificacion]
}

/// Respuesta de GET /me
struct Perfil: Codable {
    let id: Int
    let username: String
    let email: String
    let companyName: String?
    let plan: Plan
    let negocio: Negocio

    enum CodingKeys: String, CodingKey {
        case id, username, email, plan, negocio, companyName = "company_name"
    }

    var usuario: Usuario { Usuario(id: id, username: username, email: email, companyName: companyName, plan: plan) }
}

struct LoginRespuesta: Decodable {
    let token: String
    let usuario: Usuario
}

struct CotizacionResumen: Codable, Identifiable, Hashable {
    let id: Int
    let cliente: String?
    let fecha: String?
    let total: Double?
    let estado: String
    var estadoPedido: String?
    let saldoPendiente: Double?
    let vence: String?
    var fechaEntrega: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, cliente, fecha, total, estado, vence
        case estadoPedido = "estado_pedido", saldoPendiente = "saldo_pendiente", fechaEntrega = "fecha_entrega"
    }
}

struct ListaCotizaciones: Decodable {
    let pagina: Int
    let totalPaginas: Int
    let total: Int
    let cotizaciones: [CotizacionResumen]

    enum CodingKeys: String, CodingKey {
        case pagina, total, cotizaciones, totalPaginas = "total_paginas"
    }
}

struct OkRespuesta: Decodable {
    let ok: Bool
}

// MARK: - Formato

enum Formato {
    static func dinero(_ valor: Double?) -> String {
        (valor ?? 0).formatted(.currency(code: "MXN").locale(Locale(identifier: "es_MX")))
    }

    /// 1, 2.5, 0.25 (sin ceros de más).
    static func cantidad(_ valor: Double) -> String {
        valor.formatted(.number.precision(.fractionLength(0...2)))
    }

    /// El servidor manda fechas ISO, con o sin zona horaria (las sin zona son UTC).
    static func fecha(_ texto: String?) -> String {
        guard let texto, let fecha = parsear(texto) else { return "" }
        return fecha.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "es_MX")))
    }

    static func parsear(_ texto: String) -> Date? {
        let conZona = ISO8601DateFormatter()
        conZona.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = conZona.date(from: texto) { return d }
        conZona.formatOptions = [.withInternetDateTime]
        if let d = conZona.date(from: texto) { return d }

        let sinZona = DateFormatter()
        sinZona.locale = Locale(identifier: "en_US_POSIX")
        sinZona.timeZone = TimeZone(identifier: "UTC")
        for formato in ["yyyy-MM-dd'T'HH:mm:ss.SSSSSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            sinZona.dateFormat = formato
            if let d = sinZona.date(from: texto) { return d }
        }
        return nil
    }
}
