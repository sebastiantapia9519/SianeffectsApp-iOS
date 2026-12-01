import SwiftUI
import Charts

// MARK: - Modelos (GET /resumen)

struct ResumenFinanciero: Decodable {
    struct Kpis: Decodable {
        let cobrado, utilidad, porCobrar, totalFacturado, ventaNeta, costos: Double
        let ventas, cotizaciones, anuladas: Int
        enum CodingKeys: String, CodingKey {
            case cobrado, utilidad, costos, ventas, cotizaciones, anuladas
            case porCobrar = "por_cobrar", totalFacturado = "total_facturado", ventaNeta = "venta_neta"
        }
    }
    struct Logro: Decodable {
        let nivel, titulo, mensaje: String
        let siguienteMeta: Int?
        let total: Int
        enum CodingKeys: String, CodingKey { case nivel, titulo, mensaje, total, siguienteMeta = "siguiente_meta" }
    }
    struct Punto: Decodable, Identifiable {
        let etiqueta: String
        let cobrado, utilidad: Double
        var id: String { etiqueta }
        enum CodingKeys: String, CodingKey { case dia, mes, cobrado, utilidad }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            etiqueta = try c.decodeIfPresent(String.self, forKey: .dia) ?? c.decode(String.self, forKey: .mes)
            cobrado = try c.decode(Double.self, forKey: .cobrado)
            utilidad = try c.decode(Double.self, forKey: .utilidad)
        }
    }
    struct Producto: Decodable, Identifiable {
        let concepto: String
        let cantidad, total, utilidad: Double
        let tickets: Int
        var id: String { concepto }
    }
    struct Cliente: Decodable, Identifiable {
        let nombre: String
        let tickets: Int
        let total: Double
        var id: String { nombre }
    }
    struct Material: Decodable, Identifiable {
        let id: Int
        let nombre: String
        let stockActual, stockMinimo: Double
        let unidadMedida: String
        enum CodingKeys: String, CodingKey {
            case id, nombre, stockActual = "stock_actual", stockMinimo = "stock_minimo", unidadMedida = "unidad_medida"
        }
    }
    struct FolioDia: Decodable, Identifiable {
        let id: Int
        let cliente: String
        let total: Double
        let estado: String
    }

    let anio, mes: Int
    let periodo: String
    let kpis: Kpis
    let logro: Logro
    let diario, historico: [Punto]
    let topProductos: [Producto]
    let topClientes: [Cliente]
    let inventarioActivo: Bool
    let stockBajo: [Material]
    let calendario: [String: [FolioDia]]

    enum CodingKeys: String, CodingKey {
        case anio, mes, periodo, kpis, logro, diario, historico, calendario
        case topProductos = "top_productos", topClientes = "top_clientes"
        case inventarioActivo = "inventario_activo", stockBajo = "stock_bajo"
    }
}

// MARK: - Pantalla

/// "Tu Resumen Financiero": mismo contenido que /mi-panel en la web.
struct MiResumenView: View {
    @Environment(Sesion.self) private var sesion
    /// Abre un folio del calendario en el historial
    var abrirFolio: (Int) -> Void

    @State private var anio = Calendar.mexico.component(.year, from: .now)
    @State private var mes = Calendar.mexico.component(.month, from: .now)
    @State private var datos: ResumenFinanciero?
    @State private var cargando = false
    @State private var error: String?
    @State private var verHistorico = false
    @State private var diaElegido: String?
    @State private var descargandoExcel = false
    @State private var errorExcel: String?
    @State private var avisoPlan = false

    private static let meses = ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio",
                                "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"]

    private var esMesActual: Bool {
        let hoy = Calendar.mexico.dateComponents([.year, .month], from: .now)
        return anio == hoy.year && mes == hoy.month
    }

    var body: some View {
        ScrollViewReader { lector in
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                encabezado
                if let datos {
                    logro(datos.logro)
                    tarjetasPrincipales(datos.kpis)
                    detalle(datos.kpis)
                    grafica(datos)
                    radiografia(datos.kpis)
                    productos(datos.topProductos)
                    clientes(datos.topClientes)
                    if datos.inventarioActivo { stock(datos.stockBajo) }
                    calendario(datos)
                    botonExcel
                } else if let error {
                    ContentUnavailableView {
                        Label("No se pudo cargar", systemImage: "wifi.exclamationmark")
                    } description: { Text(error) } actions: {
                        Button("Reintentar") { Task { await cargar() } }
                    }
                    .tarjeta()
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(40)
                }
            }
            .padding(14)
            .padding(.bottom, 20)
            .opacity(cargando && datos != nil ? 0.5 : 1)
        }
        .onChange(of: diaElegido) { _, nuevo in
            guard nuevo != nil else { return }
            // Espera a que la lista del día exista antes de bajar hasta ella
            Task {
                try? await Task.sleep(for: .milliseconds(250))
                withAnimation(.snappy) { lector.scrollTo("resumenDia", anchor: .bottom) }
            }
        }
        }
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Mi Resumen")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await cargar() }
        .task(id: "\(anio)-\(mes)") { await cargar() }
    }

    // MARK: Encabezado y periodo

    private var encabezado: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tu Resumen Financiero").font(.nunito(24, .heavy)).foregroundStyle(Tema.texto)
            HStack {
                Button { moverMes(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel("Mes anterior")
                Spacer()
                Menu {
                    ForEach(Array(Self.meses.enumerated()), id: \.offset) { i, nombre in
                        Button(nombre) { mes = i + 1 }
                    }
                } label: {
                    Text("\(Self.meses[mes - 1]) \(String(anio))")
                        .font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                }
                Spacer()
                Button { moverMes(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel("Mes siguiente")
                    .disabled(esMesActual)
            }
            .font(.system(size: 16, weight: .bold))
            .tint(Tema.rosa)
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Tema.tarjeta, in: .capsule)
            .overlay(Capsule().stroke(Tema.borde, lineWidth: 1))
        }
    }

    private func moverMes(_ delta: Int) {
        var m = mes + delta, a = anio
        if m < 1 { m = 12; a -= 1 }
        if m > 12 { m = 1; a += 1 }
        mes = m; anio = a
        diaElegido = nil
    }

    // MARK: Logro

    private func logro(_ l: ResumenFinanciero.Logro) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("🏆").font(.system(size: 28))
                .frame(width: 48, height: 48)
                .background(Tema.rosaSuave, in: .rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(l.nivel.uppercased()).font(.nunito(11, .heavy)).foregroundStyle(Tema.rosa)
                Text(l.titulo).font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                Text(l.mensaje).font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                if let meta = l.siguienteMeta {
                    ProgressView(value: Double(l.total), total: Double(meta)).tint(Tema.rosa).padding(.top, 4)
                    Text("\(l.total) de \(meta) documentos para el siguiente nivel")
                        .font(.nunito(12, .semibold)).foregroundStyle(Tema.textoSuave)
                } else {
                    Text("\(l.total) documentos creados").font(.nunito(12, .semibold)).foregroundStyle(Tema.textoSuave)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .tarjeta()
    }

    // MARK: Tarjetas

    private func tarjetasPrincipales(_ k: ResumenFinanciero.Kpis) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            kpi("Cobrado", Formato.dinero(k.cobrado), "wallet.bifold.fill", Color(hex: 0x3B82F6), "Pagos recibidos.")
            kpi("Utilidad Estimada", Formato.dinero(k.utilidad), "chart.line.uptrend.xyaxis", Color(hex: 0x10B981),
                "Venta neta menos costos.", destacada: true)
            kpi("Por Cobrar", Formato.dinero(k.porCobrar), "hand.raised.fill", Color(hex: 0xF59E0B), "Saldo de anticipos.")
            kpi("Tickets Activos", "\(k.ventas)", "receipt.fill", Tema.rosa, "Pagados y anticipos.")
        }
    }

    private func kpi(_ titulo: String, _ valor: String, _ icono: String, _ color: Color, _ nota: String,
                     destacada: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icono).font(.system(size: 16, weight: .bold)).foregroundStyle(color)
                .frame(width: 36, height: 36)
                .background(color.opacity(0.12), in: .rect(cornerRadius: 10))
            Text(titulo.uppercased()).font(.nunito(11, .heavy))
                .foregroundStyle(destacada ? color : Tema.textoSuave)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(valor).font(.nunito(20, .black)).foregroundStyle(destacada ? color : Tema.texto)
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(nota).font(.nunito(11)).foregroundStyle(Tema.textoSuave).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Tema.tarjeta, in: .rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(destacada ? color : Tema.borde, lineWidth: destacada ? 2 : 1))
    }

    private func detalle(_ k: ResumenFinanciero.Kpis) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 14) {
            GridRow {
                dato("Total Ticket", Formato.dinero(k.totalFacturado), "Incluye envío e impuestos.")
                dato("Venta Neta", Formato.dinero(k.ventaNeta), "Productos menos descuentos.")
            }
            GridRow {
                dato("Costos Producto", Formato.dinero(k.costos), "Insumos, mano de obra y operativos.")
                dato("Cotizaciones / Anuladas", "\(k.cotizaciones) / \(k.anuladas)", "No suman a utilidad.")
            }
        }
        .tarjeta()
    }

    private func dato(_ titulo: String, _ valor: String, _ nota: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titulo.uppercased()).font(.nunito(10, .heavy)).foregroundStyle(Tema.textoSuave)
            Text(valor).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
            Text(nota).font(.nunito(11)).foregroundStyle(Tema.textoSuave)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Gráficas

    private func grafica(_ d: ResumenFinanciero) -> some View {
        let puntos = verHistorico ? d.historico : d.diario
        return VStack(alignment: .leading, spacing: 10) {
            titulo("Cobros y Utilidad", "chart.bar.fill")
            Picker("Periodo", selection: $verHistorico) {
                Text("Este mes").tag(false)
                Text("Últimos 6 meses").tag(true)
            }
            .pickerStyle(.segmented)
            Text("Cobrado viene de pagos recibidos. Utilidad estimada usa venta neta de productos menos costos registrados.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            if puntos.allSatisfy({ $0.cobrado == 0 && $0.utilidad == 0 }) {
                Text("Sin ventas en este periodo.").font(.nunito(14)).foregroundStyle(Tema.textoSuave)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart {
                    ForEach(puntos) { p in
                        BarMark(x: .value("Fecha", etiqueta(p.etiqueta)), y: .value("Monto", p.cobrado))
                            .foregroundStyle(by: .value("Serie", "Cobrado"))
                            .position(by: .value("Serie", "Cobrado"))
                        BarMark(x: .value("Fecha", etiqueta(p.etiqueta)), y: .value("Monto", p.utilidad))
                            .foregroundStyle(by: .value("Serie", "Utilidad"))
                            .position(by: .value("Serie", "Utilidad"))
                    }
                }
                .chartForegroundStyleScale(["Cobrado": Color(hex: 0x3B82F6), "Utilidad": Color(hex: 0x10B981)])
                .chartYAxis {
                    AxisMarks { v in
                        AxisGridLine()
                        AxisValueLabel { if let n = v.as(Double.self) { Text(n, format: .currency(code: "MXN").precision(.fractionLength(0))) } }
                    }
                }
                .chartLegend(position: .top, alignment: .leading)
                .frame(height: 230)
            }
        }
        .tarjeta()
    }

    /// "2026-11-05" → "5"; "2026-11" → "Nov"
    private func etiqueta(_ t: String) -> String {
        let partes = t.split(separator: "-")
        if partes.count == 3 { return String(Int(partes[2]) ?? 0) }
        if partes.count == 2, let m = Int(partes[1]), (1...12).contains(m) { return String(Self.meses[m - 1].prefix(3)) }
        return t
    }

    private func radiografia(_ k: ResumenFinanciero.Kpis) -> some View {
        let utilidad = max(k.utilidad, 0)
        let porciones: [(String, Double, Color)] = [
            ("Utilidad Estimada", utilidad, Color(hex: 0x10B981)),
            ("Costo de Producción", k.costos, Color(hex: 0xEF4444)),
        ]
        let total = utilidad + k.costos
        return VStack(alignment: .leading, spacing: 10) {
            titulo("Radiografía de Ingresos", "chart.pie.fill")
            Text("Venta neta de productos separada entre costos y utilidad estimada.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            if total <= 0 {
                Text("Sin ventas en este periodo.").font(.nunito(14)).foregroundStyle(Tema.textoSuave)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                HStack(spacing: 16) {
                    Chart(porciones, id: \.0) { p in
                        SectorMark(angle: .value("Monto", p.1), innerRadius: .ratio(0.62), angularInset: 2)
                            .foregroundStyle(p.2)
                    }
                    .chartBackground { _ in
                        VStack(spacing: 0) {
                            Text("Venta Neta").font(.nunito(10, .heavy)).foregroundStyle(Tema.textoSuave)
                            Text(Formato.dinero(k.ventaNeta)).font(.nunito(12, .black)).foregroundStyle(Tema.texto)
                                .minimumScaleFactor(0.6).lineLimit(1)
                        }
                        .padding(.horizontal, 22)
                    }
                    .frame(width: 140, height: 140)
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(porciones, id: \.0) { p in
                            HStack(alignment: .top, spacing: 8) {
                                Circle().fill(p.2).frame(width: 10, height: 10).padding(.top, 4)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(p.0).font(.nunito(12, .bold)).foregroundStyle(Tema.textoSuave)
                                    Text(Formato.dinero(p.1)).font(.nunito(14, .heavy)).foregroundStyle(Tema.texto)
                                    Text("\(Int((p.1 / total * 100).rounded()))%").font(.nunito(11)).foregroundStyle(Tema.textoSuave)
                                }
                            }
                        }
                    }
                }
            }
        }
        .tarjeta()
    }

    // MARK: Rankings

    private func productos(_ lista: [ResumenFinanciero.Producto]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            titulo("Productos Más Vendidos", "flame.fill", color: Color(hex: 0xEF4444))
            Text("Por unidades vendidas en tickets pagados o con anticipo del periodo.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            if lista.isEmpty { vacio("Aún no hay productos vendidos este periodo.") }
            ForEach(Array(lista.enumerated()), id: \.element.id) { i, p in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        puesto(i)
                        Text(p.concepto).font(.nunito(14, .heavy)).foregroundStyle(Tema.texto).lineLimit(1)
                        Spacer()
                        Text("\(Formato.cantidad(p.cantidad)) u.").font(.nunito(13, .heavy)).foregroundStyle(Tema.rosa)
                    }
                    HStack(spacing: 0) {
                        mini("Tickets", "\(p.tickets)")
                        mini("Vendido", Formato.dinero(p.total))
                        mini("Utilidad", Formato.dinero(p.utilidad))
                        mini("Promedio", Formato.dinero(p.cantidad > 0 ? p.total / p.cantidad : 0))
                    }
                }
                .padding(10)
                .background(Tema.caja, in: .rect(cornerRadius: 12))
            }
        }
        .tarjeta()
    }

    private func clientes(_ lista: [ResumenFinanciero.Cliente]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            titulo("Mejores Clientes", "star.fill", color: Color(hex: 0xF59E0B))
            if lista.isEmpty { vacio("Aún no hay clientes registrados este periodo.") }
            ForEach(Array(lista.enumerated()), id: \.element.id) { i, c in
                HStack {
                    puesto(i)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(c.nombre).font(.nunito(14, .heavy)).foregroundStyle(Tema.texto).lineLimit(1)
                        Text(c.tickets == 1 ? "1 ticket" : "\(c.tickets) tickets").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                    }
                    Spacer()
                    Text(Formato.dinero(c.total)).font(.nunito(14, .heavy)).foregroundStyle(Tema.verde)
                }
                .padding(10)
                .background(Tema.caja, in: .rect(cornerRadius: 12))
            }
        }
        .tarjeta()
    }

    private func stock(_ lista: [ResumenFinanciero.Material]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            titulo("Stock Bajo", "exclamationmark.triangle.fill", color: Color(hex: 0xF59E0B))
            if lista.isEmpty { vacio("Todo tu inventario está por encima del mínimo. 🎉") }
            ForEach(lista) { m in
                HStack {
                    Text(m.nombre).font(.nunito(14, .bold)).foregroundStyle(Tema.texto).lineLimit(1)
                    Spacer()
                    Text("\(Formato.cantidad(m.stockActual)) / \(Formato.cantidad(m.stockMinimo)) \(m.unidadMedida)")
                        .font(.nunito(13, .heavy))
                        .foregroundStyle(m.stockActual <= 0 ? Color(hex: 0xEF4444) : Color(hex: 0xB45309))
                }
                .padding(10)
                .background(Tema.caja, in: .rect(cornerRadius: 12))
            }
        }
        .tarjeta()
    }

    // MARK: Calendario

    /// "Descargar Excel" de la web: todas tus ventas en Resumen, Tickets y Productos.
    private var botonExcel: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                if sesion.perfil?.plan.proActivo == false { avisoPlan = true } else { Task { await descargarExcel() } }
            } label: {
                if descargandoExcel {
                    ProgressView()
                } else {
                    Label("Descargar Excel de todas mis ventas", systemImage: "tablecells")
                }
            }
            .buttonStyle(BotonContorno(color: Tema.verde))
            .disabled(descargandoExcel)
            Text("Incluye un resumen, cada ticket y cada producto vendido. Lo puedes guardar en Archivos o mandarlo por WhatsApp o correo.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            if let errorExcel {
                Text(errorExcel).font(.nunito(13, .semibold)).foregroundStyle(.red)
            }
        }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes ver tu resumen, pero para descargar el Excel necesitas tu plan activo.")
        }
    }

    private func descargarExcel() async {
        descargandoExcel = true
        errorExcel = nil
        defer { descargandoExcel = false }
        do {
            let url = try await APIClient.shared.descargarArchivo(
                "reportes/excel", token: sesion.token, nombrePorDefecto: "Reporte_Sianeffects.xlsx")
            CompartirTicket.presentarArchivo(url)
        } catch {
            sesion.manejar(error)
            errorExcel = (error as? APIError)?.mensaje ?? error.localizedDescription
        }
    }

    private func calendario(_ d: ResumenFinanciero) -> some View {
        let cal = Calendar.mexico
        let inicio = cal.date(from: DateComponents(year: d.anio, month: d.mes, day: 1)) ?? .now
        let dias = cal.range(of: .day, in: .month, for: inicio)?.count ?? 30
        let hueco = cal.component(.weekday, from: inicio) - 1   // domingo = 0, como la web
        let celdas: [Int?] = Array(repeating: nil, count: hueco) + (1...dias).map { $0 }
        let columnas = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

        return VStack(alignment: .leading, spacing: 12) {
            titulo("Calendario de Actividad", "calendar")
            LazyVGrid(columns: columnas, spacing: 6) {
                ForEach(["Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"], id: \.self) {
                    Text($0.uppercased()).font(.nunito(10, .heavy)).foregroundStyle(Tema.textoSuave)
                }
                ForEach(Array(celdas.enumerated()), id: \.offset) { _, dia in
                    if let dia {
                        let clave = String(format: "%04d-%02d-%02d", d.anio, d.mes, dia)
                        celdaDia(dia, folios: d.calendario[clave] ?? [], clave: clave)
                    } else {
                        Color.clear.frame(height: 46)
                    }
                }
            }
            HStack(spacing: 14) {
                leyenda("Venta", Self.colorEstado("pagado"))
                leyenda("Anticipo", Self.colorEstado("anticipo"))
                leyenda("Cotización", Self.colorEstado("cotizacion"))
                leyenda("Anulada", Self.colorEstado("cancelada"))
            }
            .frame(maxWidth: .infinity)

            if let diaElegido, let folios = d.calendario[diaElegido], !folios.isEmpty {
                resumenDia(diaElegido, folios)
            }
        }
        .tarjeta()
    }

    private func celdaDia(_ dia: Int, folios: [ResumenFinanciero.FolioDia], clave: String) -> some View {
        let elegido = diaElegido == clave
        return Button {
            guard !folios.isEmpty else { return }
            withAnimation(.snappy) { diaElegido = elegido ? nil : clave }
        } label: {
            VStack(spacing: 3) {
                Text("\(dia)").font(.nunito(13, folios.isEmpty ? .semibold : .heavy))
                    .foregroundStyle(elegido ? .white : (folios.isEmpty ? Tema.textoSuave : Tema.texto))
                HStack(spacing: 2) {
                    ForEach(Self.ordenEstados.filter { e in folios.contains { $0.estado == e } }, id: \.self) { e in
                        Circle().fill(elegido ? .white : Self.colorEstado(e)).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(elegido ? Tema.rosa : (folios.isEmpty ? Color.clear : Tema.caja), in: .rect(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(folios.isEmpty ? Tema.borde.opacity(0.5) : Tema.borde, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .disabled(folios.isEmpty)
        .accessibilityLabel(folios.isEmpty ? "Día \(dia), sin actividad" : "Día \(dia), \(folios.count) folios")
    }

    private func resumenDia(_ clave: String, _ folios: [ResumenFinanciero.FolioDia]) -> some View {
        let cerrado = folios.filter { $0.estado == "pagado" || $0.estado == "anticipo" }.reduce(0) { $0 + $1.total }
        let partes = clave.split(separator: "-")
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Resumen del \(partes[2])/\(partes[1])/\(partes[0])").font(.nunito(14, .heavy)).foregroundStyle(Tema.texto)
                Spacer()
                Text(Formato.dinero(cerrado)).font(.nunito(16, .black)).foregroundStyle(Tema.verde)
            }
            ForEach(folios) { f in
                Button { abrirFolio(f.id) } label: {
                    HStack(spacing: 10) {
                        Circle().fill(Self.colorEstado(f.estado)).frame(width: 8, height: 8)
                        Text("#\(String(format: "%04d", f.id))").font(.nunito(13, .heavy)).foregroundStyle(Tema.textoSuave)
                        Text(f.cliente).font(.nunito(14, .bold)).foregroundStyle(Tema.texto).lineLimit(1)
                        Spacer()
                        Text(Formato.dinero(f.total)).font(.nunito(14, .heavy))
                            .foregroundStyle(f.estado == "cancelada" ? Tema.textoSuave : Tema.texto)
                            .strikethrough(f.estado == "cancelada")
                        Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Tema.textoSuave)
                    }
                    .padding(10)
                    .background(Tema.caja, in: .rect(cornerRadius: 10))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 4)
        .id("resumenDia")
        .transition(.opacity)
    }

    static let ordenEstados = ["pagado", "anticipo", "cotizacion", "cancelada"]

    static func colorEstado(_ e: String) -> Color {
        switch e {
        case "pagado": Color(hex: 0x10B981)
        case "anticipo": Color(hex: 0xF59E0B)
        case "cancelada": Color(hex: 0xEF4444)
        default: Color(hex: 0x94A3B8)
        }
    }

    // MARK: Piezas

    private func titulo(_ texto: String, _ icono: String, color: Color = Tema.rosa) -> some View {
        Label {
            Text(texto).font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
        } icon: {
            Image(systemName: icono).foregroundStyle(color)
        }
    }

    private func puesto(_ i: Int) -> some View {
        Text("\(i + 1)").font(.nunito(12, .black)).foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(i == 0 ? Color(hex: 0xF59E0B) : Tema.textoSuave.opacity(0.6), in: .circle)
    }

    private func mini(_ titulo: String, _ valor: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(titulo.uppercased()).font(.nunito(9, .heavy)).foregroundStyle(Tema.textoSuave)
            Text(valor).font(.nunito(12, .bold)).foregroundStyle(Tema.texto).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func leyenda(_ texto: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(texto).font(.nunito(11, .bold)).foregroundStyle(Tema.textoSuave)
        }
    }

    private func vacio(_ texto: String) -> some View {
        Text(texto).font(.nunito(13)).foregroundStyle(Tema.textoSuave)
            .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, 8)
    }

    // MARK: Datos

    private func cargar() async {
        cargando = true
        defer { cargando = false }
        do {
            let r: ResumenFinanciero = try await APIClient.shared.get(
                "resumen", token: sesion.token, query: ["anio": String(anio), "mes": String(mes)])
            datos = r
            error = nil
            if let d = diaElegido, r.calendario[d] == nil { diaElegido = nil }
        } catch is CancellationError {
        } catch {
            self.error = (error as? APIError)?.mensaje ?? error.localizedDescription
            datos = nil
        }
    }
}

extension Calendar {
    /// Calendario gregoriano en hora de Ciudad de México (la zona del negocio)
    static let mexico: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Mexico_City")!
        c.locale = Locale(identifier: "es_MX")
        return c
    }()
}
