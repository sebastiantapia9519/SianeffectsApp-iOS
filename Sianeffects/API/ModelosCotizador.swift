import Foundation

// MARK: - Catálogo (GET /catalogo, GET /recetas/<id>)

struct Material: Codable, Identifiable, Hashable {
    let id: Int
    let nombre: String
    let precioUnitario: Double
    let unidad: String

    enum CodingKeys: String, CodingKey {
        case id, nombre, unidad, precioUnitario = "precio_unitario"
    }

    var unidadCorta: String { unidad == "pieza" ? "pza" : unidad }
}

struct Equipo: Codable, Identifiable, Hashable {
    let id: Int
    let nombre: String
    let costoPorUso: Double

    enum CodingKeys: String, CodingKey {
        case id, nombre, costoPorUso = "costo_por_uso"
    }
}

struct RecetaResumen: Codable, Identifiable, Hashable {
    let id: Int
    let nombre: String
}

struct Catalogo: Codable {
    let materiales: [Material]
    let equipos: [Equipo]
    let recetas: [RecetaResumen]
}

struct RecetaDetalle: Codable {
    struct Renglon: Codable { let id: Int; let cantidad: Double }
    let id: Int
    let nombre: String
    let materiales: [Renglon]
    let equipos: [Int]
}

// MARK: - Cálculo (POST /cotizaciones/calcular)

/// Un renglón de la "receta" guardada con cada producto (la web usa el mismo formato).
struct Componente: Codable, Hashable {
    var tipo: String
    var nombre: String?
    var id: String?
    var cantidad: Double?
    var costo: Double?
    var valor: Double?
}

extension Componente {
    /// La web guarda el id a veces como número y a veces como texto.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func numero(_ k: CodingKeys) -> Double? {
            if let d = try? c.decodeIfPresent(Double.self, forKey: k) { return d }
            if let s = try? c.decodeIfPresent(String.self, forKey: k) { return Double(s) }
            return nil
        }
        tipo = (try? c.decode(String.self, forKey: .tipo)) ?? ""
        nombre = try? c.decodeIfPresent(String.self, forKey: .nombre)
        if let s = try? c.decodeIfPresent(String.self, forKey: .id) {
            id = s
        } else if let n = try? c.decodeIfPresent(Int.self, forKey: .id) {
            id = String(n)
        } else {
            id = nil
        }
        cantidad = numero(.cantidad)
        costo = numero(.costo)
        valor = numero(.valor)
    }
}

struct Calculo: Codable, Equatable {
    let costoUnitario: Double
    let precioSugerido: Double
    let precioUnitario: Double
    let precioManualAplicado: Bool
    let costoManoObra: Double?
    let composicion: [Componente]

    enum CodingKeys: String, CodingKey {
        case composicion, costoManoObra = "costo_mano_obra"
        case costoUnitario = "costo_unitario", precioSugerido = "precio_sugerido"
        case precioUnitario = "precio_unitario", precioManualAplicado = "precio_manual_aplicado"
    }
}

struct PeticionCalculo: Encodable, Equatable {
    struct Renglon: Encodable, Equatable { let id: Int; let cantidad: Double }
    let materiales: [Renglon]
    let equipos: [Int]
    let manoObra: Double
    let precioManual: Double?

    enum CodingKeys: String, CodingKey {
        case materiales, equipos, manoObra = "mano_obra", precioManual = "precio_manual"
    }
}

// MARK: - Carrito y guardado (POST /cotizaciones)

struct ProductoCarrito: Identifiable, Codable, Hashable {
    var id = UUID()
    var concepto: String
    var cantidad: Double
    var precioUnitario: Double
    var costoUnitario: Double
    var composicion: [Componente]
    var esCortesia: Bool?

    var subtotal: Double { cantidad * precioUnitario }

    enum CodingKeys: String, CodingKey {
        case concepto, cantidad, composicion
        case precioUnitario = "precio_unitario", costoUnitario = "costo_unitario", esCortesia = "es_cortesia"
    }
}

struct PeticionGuardar: Encodable {
    /// Con id se edita ese folio (igual que "Editar" en el historial de la web).
    var id: Int? = nil
    var clienteId: Int? = nil
    let cliente: String
    let estado: String
    let pagoInicial: Double
    let envio: Double
    let descuentoPorcentaje: Double
    let taxPercent: Double
    let items: [ProductoCarrito]
    /// "YYYY-MM-DD" si la venta fue otro día (solo días pasados; al editar se conserva la original).
    var fechaVenta: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, cliente, estado, envio, items
        case clienteId = "cliente_id", fechaVenta = "fecha_venta"
        case pagoInicial = "pago_inicial", descuentoPorcentaje = "descuento_porcentaje", taxPercent = "tax_percent"
    }
}

struct IdRespuesta: Decodable { let id: Int }

/// Vista previa del total con la misma fórmula que el servidor (services/cotizador_service.py).
/// El total definitivo lo calcula y guarda el servidor.
struct Totales {
    let subtotal: Double
    let descuento: Double
    let envio: Double
    let impuestos: Double
    let total: Double

    init(productos: [ProductoCarrito], descuentoPct: Double, envio: Double, ivaPct: Double) {
        let sub = (productos.reduce(0) { $0 + $1.subtotal } * 100).rounded() / 100
        let desc = min((sub * descuentoPct / 100 * 100).rounded() / 100, sub)
        let base = sub - desc + envio
        let iva = base * ivaPct / 100
        subtotal = sub
        descuento = desc
        self.envio = envio
        impuestos = iva
        total = (((base + iva) * 100).rounded() / 100).rounded(.up)
    }
}

// MARK: - Detalle (GET /cotizaciones/<id>)

struct CotizacionDetalle: Decodable {
    struct Item: Decodable {
        let concepto: String
        let cantidad: Double?
        let precioUnitario: Double?
        let costoUnitario: Double?
        let subtotal: Double?
        let esCortesia: Bool
        let composicion: [Componente]

        enum CodingKeys: String, CodingKey {
            case concepto, cantidad, subtotal, composicion
            case precioUnitario = "precio_unitario", costoUnitario = "costo_unitario", esCortesia = "es_cortesia"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            concepto = try c.decode(String.self, forKey: .concepto)
            cantidad = try c.decodeIfPresent(Double.self, forKey: .cantidad)
            precioUnitario = try c.decodeIfPresent(Double.self, forKey: .precioUnitario)
            costoUnitario = try c.decodeIfPresent(Double.self, forKey: .costoUnitario)
            subtotal = try c.decodeIfPresent(Double.self, forKey: .subtotal)
            esCortesia = (try? c.decodeIfPresent(Bool.self, forKey: .esCortesia)) ?? false
            // Folios viejos pueden traer la receta en otro formato: que no impida abrir el ticket
            composicion = (try? c.decodeIfPresent([Componente].self, forKey: .composicion)) ?? []
        }
    }

    let id: Int
    let cliente: String?
    let clienteId: Int?
    let fecha: String?
    let vence: String?
    let estado: String
    let estadoPedido: String?
    let subtotal: Double?
    let envio: Double?
    let descuentoMonto: Double?
    let impuestos: Double?
    let taxPercent: Double?
    let total: Double?
    let montoPagado: Double?
    let saldoPendiente: Double?
    let descuentoPorcentaje: Double?
    let ticketUrl: String
    let ticket: TicketInfo?
    let items: [Item]
    // Logística y cliente
    let fechaEntrega: String?
    /// Hora de México "YYYY-MM-DDTHH:MM", igual que el input datetime-local de la web.
    let fechaEntregaLocal: String?
    let metodoEntrega: String?
    let notasPedido: String?
    let contacto: String?
    let plataforma: String?
    let notasCliente: String?

    enum CodingKeys: String, CodingKey {
        case id, cliente, fecha, vence, estado, subtotal, envio, impuestos, total, items, ticket
        case contacto, plataforma
        case clienteId = "cliente_id", estadoPedido = "estado_pedido", taxPercent = "tax_percent"
        case descuentoMonto = "descuento_monto", montoPagado = "monto_pagado"
        case saldoPendiente = "saldo_pendiente", ticketUrl = "ticket_url"
        case descuentoPorcentaje = "descuento_porcentaje"
        case fechaEntrega = "fecha_entrega", fechaEntregaLocal = "fecha_entrega_local"
        case metodoEntrega = "metodo_entrega", notasPedido = "notas_pedido", notasCliente = "notas_cliente"
    }

    var anulada: Bool { estado == "cancelada" }
    var esCotizacion: Bool { estado == "cotizacion" }
    var debe: Double { anulada ? 0 : max(saldoPendiente ?? 0, 0) }
}

/// Lo que pinta la página /ticket/<id> de la web: datos del negocio y fechas ya formateadas.
struct TicketInfo: Decodable {
    let fecha: String
    let vence: String
    let impuestoNombre: String?
    let negocio: String
    let slogan: String
    let website: String
    let notas: String
    let icono: String
    let logoUrl: String
    let blancoYNegro: Bool

    enum CodingKeys: String, CodingKey {
        case fecha, vence, negocio, slogan, website, notas, icono
        case impuestoNombre = "impuesto_nombre", logoUrl = "logo_url", blancoYNegro = "blanco_y_negro"
    }
}

// MARK: - Inventario y configuración (GET/POST/PUT/DELETE /materiales, /equipos, /configuracion)

struct MaterialDetalle: Codable, Identifiable, Hashable {
    let id: Int
    var nombre: String
    var precioCompra: Double
    var cantidadPaquete: Double
    var precioUnitario: Double
    var unidad: String
    var stockActual: Double
    var stockMinimo: Double

    enum CodingKeys: String, CodingKey {
        case id, nombre, unidad
        case precioCompra = "precio_compra", cantidadPaquete = "cantidad_paquete"
        case precioUnitario = "precio_unitario", stockActual = "stock_actual", stockMinimo = "stock_minimo"
    }

    var unidadCorta: String { unidad == "pieza" ? "pza" : unidad }
}

struct ListaMateriales: Decodable { let materiales: [MaterialDetalle] }
struct ListaEquipos: Decodable { let equipos: [Equipo] }

struct GastoFijo: Codable, Identifiable, Hashable {
    let id: Int
    let nombre: String
    let montoMensual: Double
    let activo: Bool

    enum CodingKeys: String, CodingKey {
        case id, nombre, activo, montoMensual = "monto_mensual"
    }
}

struct ConfiguracionNegocio: Codable, Equatable {
    var nombreEmpresa: String
    var slogan: String
    var website: String
    var notasTicket: String
    var margenGanancia: Double
    var porcentajeGastosOperativos: Double
    var manoObraActiva: Bool
    var salarioDeseado: Double
    var horasSemanales: Double
    var inventarioActivo: Bool
    var ticketBw: Bool
    var iconoEmpresa: String?
    var logoUrl: String?
    let costoPorHora: Double?
    let gastosFijos: [GastoFijo]?
    let totalGastosFijos: Double?

    enum CodingKeys: String, CodingKey {
        case slogan, website
        case nombreEmpresa = "nombre_empresa", notasTicket = "notas_ticket"
        case margenGanancia = "margen_ganancia", porcentajeGastosOperativos = "porcentaje_gastos_operativos"
        case manoObraActiva = "mano_obra_activa", salarioDeseado = "salario_deseado"
        case horasSemanales = "horas_semanales", inventarioActivo = "inventario_activo", ticketBw = "ticket_bw"
        case costoPorHora = "costo_por_hora", gastosFijos = "gastos_fijos", totalGastosFijos = "total_gastos_fijos"
        case iconoEmpresa = "icono_empresa", logoUrl = "logo_url"
    }
}

/// Solo los campos que la app manda al guardar.
struct PeticionConfiguracion: Encodable {
    let nombreEmpresa: String
    let slogan: String
    let website: String
    let notasTicket: String
    let margenGanancia: Double
    let porcentajeGastosOperativos: Double
    let manoObraActiva: Bool
    let salarioDeseado: Double
    let horasSemanales: Double
    let inventarioActivo: Bool
    let ticketBw: Bool
    let iconoEmpresa: String?

    init(_ c: ConfiguracionNegocio) {
        nombreEmpresa = c.nombreEmpresa; slogan = c.slogan; website = c.website; notasTicket = c.notasTicket
        margenGanancia = c.margenGanancia; porcentajeGastosOperativos = c.porcentajeGastosOperativos
        manoObraActiva = c.manoObraActiva; salarioDeseado = c.salarioDeseado; horasSemanales = c.horasSemanales
        inventarioActivo = c.inventarioActivo; ticketBw = c.ticketBw; iconoEmpresa = c.iconoEmpresa
    }

    enum CodingKeys: String, CodingKey {
        case slogan, website
        case nombreEmpresa = "nombre_empresa", notasTicket = "notas_ticket"
        case margenGanancia = "margen_ganancia", porcentajeGastosOperativos = "porcentaje_gastos_operativos"
        case manoObraActiva = "mano_obra_activa", salarioDeseado = "salario_deseado"
        case horasSemanales = "horas_semanales", inventarioActivo = "inventario_activo", ticketBw = "ticket_bw"
        case iconoEmpresa = "icono_empresa"
    }
}

// MARK: - Recetas (GET/POST/PUT/DELETE /recetas)

struct RecetaCompleta: Decodable, Identifiable, Hashable {
    struct MaterialReceta: Decodable, Hashable {
        let id: Int
        let nombre: String
        let unidad: String
        let cantidad: Double
        let precioUnitario: Double
        let costo: Double

        enum CodingKeys: String, CodingKey {
            case id, nombre, unidad, cantidad, costo, precioUnitario = "precio_unitario"
        }

        var unidadCorta: String { unidad == "pieza" ? "pza" : unidad }
    }

    let id: Int
    let nombre: String
    let materiales: [MaterialReceta]
    let equipos: [Equipo]
    let costoMateriales: Double
    let costoEquipos: Double
    let costoBase: Double

    enum CodingKeys: String, CodingKey {
        case id, nombre, materiales, equipos
        case costoMateriales = "costo_materiales", costoEquipos = "costo_equipos", costoBase = "costo_base"
    }

    var resumen: RecetaResumen { RecetaResumen(id: id, nombre: nombre) }
}

struct ListaRecetas: Decodable { let recetas: [RecetaCompleta] }
