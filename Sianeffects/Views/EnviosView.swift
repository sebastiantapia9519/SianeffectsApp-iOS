import SwiftUI
import MapKit
import CoreLocation
import UIKit

// Logística de la web (Configuración → Logística y el modal "Calcular Envío" del cotizador),
// pero eligiendo las ubicaciones en un mapa en lugar de pegar links de Google Maps.

// MARK: - Modelos (GET/PUT /logistica, POST /envios/cotizar, POST /envios/resolver)

struct Logistica: Decodable {
    struct Origen: Decodable { let direccion: String; let lat: Double?; let lng: Double? }
    struct Tarifa: Decodable, Identifiable { let id: Int; let pesoMax: Double; let precio: Double
        enum CodingKeys: String, CodingKey { case id, precio, pesoMax = "peso_max" } }
    struct Zona: Decodable, Identifiable { let id: Int; let nombre: String; let estados: [String]; let tarifas: [Tarifa] }
    struct Estado: Decodable, Identifiable, Hashable { let clave: String; let nombre: String; var id: String { clave } }

    let origen: Origen
    let tarifaBase: Double
    let costoKm: Double
    let margen: Int
    let zonas: [Zona]
    let estadosDisponibles: [Estado]

    enum CodingKeys: String, CodingKey {
        case origen, margen, zonas
        case tarifaBase = "tarifa_base", costoKm = "costo_km", estadosDisponibles = "estados_disponibles"
    }

    var coordenadaOrigen: CLLocationCoordinate2D? {
        guard let lat = origen.lat, let lng = origen.lng else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    func nombreEstado(_ clave: String) -> String {
        clave == "ALL" ? "Todo México" : estadosDisponibles.first { $0.clave == clave }?.nombre ?? clave
    }
}

struct CotizacionEnvio: Decodable {
    let tipo: String
    let costoSugerido: Double
    let distanciaKm: Double?
    let zona: String?
    let pesoCobrable: Double?

    enum CodingKeys: String, CodingKey {
        case tipo, zona
        case costoSugerido = "costo_sugerido", distanciaKm = "distancia_km", pesoCobrable = "peso_cobrable"
    }
}

/// Lo que el cotizador guarda del envío elegido.
struct EnvioElegido: Equatable {
    var descripcion: String
    var costo: Double
}

/// Un punto elegido en el mapa.
struct Lugar: Equatable {
    var coordenada: CLLocationCoordinate2D
    var direccion: String

    static func == (a: Lugar, b: Lugar) -> Bool {
        a.coordenada.latitude == b.coordenada.latitude && a.coordenada.longitude == b.coordenada.longitude && a.direccion == b.direccion
    }
}

// MARK: - Buscador de direcciones (autocompletado de Apple Maps)

@Observable
final class BuscadorLugares: NSObject, MKLocalSearchCompleterDelegate {
    var texto = "" { didSet { completer.queryFragment = texto } }
    var sugerencias: [MKLocalSearchCompletion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        // Por defecto, México
        completer.region = MKCoordinateRegion(center: .init(latitude: 23.6, longitude: -102.5),
                                              span: .init(latitudeDelta: 20, longitudeDelta: 20))
    }

    func acercarA(_ region: MKCoordinateRegion) { completer.region = region }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        // El delegado se llama en el hilo principal
        MainActor.assumeIsolated { sugerencias = Array(self.completer.results.prefix(5)) }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { sugerencias = [] }
    }

    func resolver(_ sugerencia: MKLocalSearchCompletion) async -> Lugar? {
        let busqueda = MKLocalSearch(request: MKLocalSearch.Request(completion: sugerencia))
        guard let item = try? await busqueda.start().mapItems.first else { return nil }
        let titulo = [sugerencia.title, sugerencia.subtitle].filter { !$0.isEmpty }.joined(separator: ", ")
        return Lugar(coordenada: item.placemark.coordinate, direccion: titulo)
    }
}

enum Geocodificador {
    /// Dirección legible de un punto tocado en el mapa.
    static func direccion(de c: CLLocationCoordinate2D) async -> String {
        let marcas = try? await CLGeocoder().reverseGeocodeLocation(
            CLLocation(latitude: c.latitude, longitude: c.longitude), preferredLocale: Locale(identifier: "es_MX"))
        guard let m = marcas?.first else { return String(format: "%.5f, %.5f", c.latitude, c.longitude) }
        let calle = [m.thoroughfare, m.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        return [calle, m.subLocality, m.locality].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

// MARK: - Selector de ubicación en el mapa

struct SelectorUbicacion: View {
    @Environment(Sesion.self) private var sesion
    @Binding var lugar: Lugar?
    /// Tu punto de despacho, para verlo en el mapa al elegir el destino.
    var origen: CLLocationCoordinate2D?
    var alto: CGFloat = 300

    @State private var buscador = BuscadorLugares()
    @State private var camara: MapCameraPosition = .automatic
    @State private var pegando = false
    @State private var error: String?
    @State private var zoomLejano = true
    @FocusState private var buscando: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(Tema.textoSuave)
                TextField("Busca la dirección o el lugar", text: $buscador.texto)
                    .font(.nunito(15, .semibold))
                    .autocorrectionDisabled()
                    .focused($buscando)
                    .submitLabel(.search)
                if !buscador.texto.isEmpty {
                    Button { buscador.texto = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Tema.textoSuave)
                    }
                    .accessibilityLabel("Borrar búsqueda")
                }
            }
            .campo()

            if buscando && !buscador.sugerencias.isEmpty {
                VStack(spacing: 0) {
                    ForEach(buscador.sugerencias, id: \.self) { s in
                        Button { Task { await elegir(s) } } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.title).font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                                if !s.subtitle.isEmpty {
                                    Text(s.subtitle).font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 9).padding(.horizontal, 12)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                .background(Tema.tarjeta, in: .rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1))
            }

            MapReader { proxy in
                Map(position: $camara) {
                    if let origen {
                        Annotation("Tu taller", coordinate: origen) {
                            Image(systemName: "storefront.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(7)
                                .background(Tema.turquesa, in: .circle)
                                .overlay(Circle().stroke(.white, lineWidth: 2))
                        }
                    }
                    if let lugar {
                        Marker("", systemImage: "mappin", coordinate: lugar.coordenada).tint(Tema.rosaBoton)
                        if let origen {
                            MapPolyline(coordinates: [origen, lugar.coordenada])
                                .stroke(Tema.rosa.opacity(0.7), style: StrokeStyle(lineWidth: 3, dash: [6, 5]))
                        }
                    }
                }
                .mapControls { MapCompass() }
                .onTapGesture { punto in
                    guard let c = proxy.convert(punto, from: .local) else { return }
                    buscando = false
                    Task { await poner(c) }
                }
                .onMapCameraChange(frequency: .onEnd) { contexto in
                    buscador.acercarA(contexto.region)
                    zoomLejano = contexto.region.span.latitudeDelta > 0.3
                }
            }
            .frame(height: alto)
            .clipShape(.rect(cornerRadius: 14))
            .overlay(alignment: .bottom) {
                if lugar == nil {
                    Text("Toca el mapa para poner el pin")
                        .font(.nunito(12, .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(.black.opacity(0.6), in: .capsule)
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }

            if let lugar {
                Label(lugar.direccion, systemImage: "mappin.circle.fill")
                    .font(.nunito(13, .bold)).foregroundStyle(Tema.texto)
            }

            Button { Task { await pegarLink() } } label: {
                Label(pegando ? "Leyendo link…" : "Pegar link de Google Maps", systemImage: "doc.on.clipboard")
                    .font(.nunito(13, .bold))
                    .foregroundStyle(Tema.azul)
            }
            .disabled(pegando)

            if let error {
                Text(error).font(.nunito(12, .semibold)).foregroundStyle(Color(hex: 0xDC3545))
            }
        }
        .onAppear { centrarInicial() }
        .onChange(of: origen?.latitude) {
            // El punto de despacho llega después de cargar la logística
            if lugar == nil { centrarInicial() }
        }
    }

    private func centrarInicial() {
        if let c = lugar?.coordenada ?? origen {
            camara = .region(MKCoordinateRegion(center: c, latitudinalMeters: 9000, longitudinalMeters: 9000))
        } else {
            camara = .region(MKCoordinateRegion(center: .init(latitude: 23.6, longitude: -102.5),
                                                span: .init(latitudeDelta: 18, longitudeDelta: 18)))
        }
    }

    private func mover(a c: CLLocationCoordinate2D) {
        withAnimation {
            if let origen, lugar != nil {
                // Que se vean los dos puntos
                let rect = [origen, c].map { MKMapPoint($0) }
                    .reduce(MKMapRect.null) { $0.union(MKMapRect(origin: $1, size: .init(width: 1, height: 1))) }
                camara = .rect(rect.insetBy(dx: -rect.width * 0.35 - 2500, dy: -rect.height * 0.35 - 2500))
            } else {
                camara = .region(MKCoordinateRegion(center: c, latitudinalMeters: 3000, longitudinalMeters: 3000))
            }
        }
    }

    private func elegir(_ s: MKLocalSearchCompletion) async {
        buscando = false
        error = nil
        guard let nuevo = await buscador.resolver(s) else {
            error = "No encontramos ese lugar. Prueba tocando el mapa."
            return
        }
        lugar = nuevo
        buscador.texto = ""
        mover(a: nuevo.coordenada)
    }

    private func poner(_ c: CLLocationCoordinate2D) async {
        error = nil
        lugar = Lugar(coordenada: c, direccion: "Buscando dirección…")
        // Si el mapa está muy lejos, nos acercamos para que puedan afinar el punto
        if zoomLejano { mover(a: c) }
        let texto = await Geocodificador.direccion(de: c)
        if lugar?.coordenada.latitude == c.latitude { lugar = Lugar(coordenada: c, direccion: texto) }
    }

    private func pegarLink() async {
        error = nil
        guard let texto = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !texto.isEmpty else {
            error = "Primero copia el link de Google Maps."
            return
        }
        pegando = true
        defer { pegando = false }
        struct Cuerpo: Encodable { let url: String }
        struct Respuesta: Decodable { let lat: Double; let lng: Double; let direccion: String }
        do {
            let r: Respuesta = try await APIClient.shared.post("envios/resolver", token: sesion.token, cuerpo: Cuerpo(url: texto))
            let c = CLLocationCoordinate2D(latitude: r.lat, longitude: r.lng)
            lugar = Lugar(coordenada: c, direccion: "Buscando dirección…")
            mover(a: c)
            lugar = Lugar(coordenada: c, direccion: await Geocodificador.direccion(de: c))
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// MARK: - "Calcular Envío" (desde el cotizador)

struct CotizarEnvioSheet: View {
    @Environment(Sesion.self) private var sesion
    @Environment(\.dismiss) private var cerrar
    var alElegir: (EnvioElegido) -> Void

    enum Modo: String, CaseIterable { case local = "🛵 Local", nacional = "📦 Nacional", manual = "✏️ Manual" }

    @State private var modo: Modo = .local
    @State private var logistica: Logistica?
    @State private var destino: Lugar?
    @State private var estado = "ALL"
    @State private var peso: Double = 1
    @State private var largo: Double = 10
    @State private var ancho: Double = 10
    @State private var alto: Double = 10
    @State private var descripcionManual = ""
    @State private var costoManual: Double?
    @State private var cotizando = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Picker("Tipo de envío", selection: $modo) {
                        ForEach(Modo.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    switch modo {
                    case .local: local
                    case .nacional: nacional
                    case .manual: manual
                    }

                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.nunito(13, .bold)).foregroundStyle(Color(hex: 0xDC3545))
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle("Calcular Envío")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cerrar") { cerrar() } }
            }
            .task { await cargar() }
            .onChange(of: modo) { error = nil }
        }
    }

    @ViewBuilder private var local: some View {
        if let logistica, logistica.coordenadaOrigen == nil {
            VStack(alignment: .leading, spacing: 8) {
                Label("Falta tu punto de despacho", systemImage: "storefront.fill")
                    .font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                Text("Para medir la distancia necesitamos saber desde dónde sales. Ponlo una vez y listo.")
                    .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                NavigationLink { LogisticaView() } label: {
                    Text("Configurar logística").frame(maxWidth: .infinity)
                }
                .buttonStyle(BotonPildora(fondo: Tema.azul, sombra: false))
            }
            .tarjeta()
        }
        VStack(alignment: .leading, spacing: 10) {
            Text("¿A dónde va?").etiquetaCampo()
            SelectorUbicacion(lugar: $destino, origen: logistica?.coordenadaOrigen)
        }
        .tarjeta()

        Button { Task { await cotizar(local: true) } } label: {
            Group { if cotizando { ProgressView().tint(.white) } else { Text("Calcular Tarifa Local") } }
        }
        .buttonStyle(BotonPildora(fondo: Tema.azul))
        .disabled(destino == nil || cotizando || logistica?.coordenadaOrigen == nil)
        .opacity(destino == nil ? 0.6 : 1)
    }

    private var estadosNacional: [Logistica.Estado] {
        var lista = logistica?.estadosDisponibles ?? []
        // Claves propias que la persona escribió en sus zonas (p. ej. "GDL")
        let conocidas = Set(lista.map(\.clave))
        for clave in Set((logistica?.zonas ?? []).flatMap(\.estados)) where !conocidas.contains(clave) && clave != "ALL" {
            lista.append(.init(clave: clave, nombre: clave))
        }
        return lista
    }

    @ViewBuilder private var nacional: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Estado destino").etiquetaCampo()
            Picker("Estado destino", selection: $estado) {
                Text("Resto de la República").tag("ALL")
                ForEach(estadosNacional) { Text($0.nombre).tag($0.clave) }
            }
            .pickerStyle(.menu)
            .tint(Tema.texto)
            .frame(maxWidth: .infinity, alignment: .leading)
            .campo()

            CampoNumero(titulo: "Peso (kg)", valor: $peso)
            Text("Dimensiones (cm)").etiquetaCampo()
            HStack(alignment: .top, spacing: 8) {
                CampoApilado(titulo: "Largo", valor: $largo)
                CampoApilado(titulo: "Ancho", valor: $ancho)
                CampoApilado(titulo: "Alto", valor: $alto)
            }
            if logistica?.zonas.isEmpty == true {
                Text("Aún no tienes zonas de paquetería. Créalas en Cuenta → Logística y envíos.")
                    .font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            }
        }
        .tarjeta()

        Button { Task { await cotizar(local: false) } } label: {
            Group { if cotizando { ProgressView().tint(.white) } else { Text("Cotizar Paquetería") } }
        }
        .buttonStyle(BotonPildora(fondo: Tema.azul))
        .disabled(cotizando)
    }

    @ViewBuilder private var manual: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 28)).foregroundStyle(Color(hex: 0x0DCAF0))
                .frame(width: 70, height: 70)
                .background(Color(hex: 0x0DCAF0).opacity(0.12), in: .circle)
            Text("Ingreso Manual de Costo").font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
            Text("Si ya acordaste el precio del envío con el cliente o proveedor, ingrésalo aquí directamente.")
                .font(.nunito(13)).foregroundStyle(Tema.textoSuave).multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 6) {
                Text("Descripción del Envío (Opcional)").font(.nunito(13, .bold)).foregroundStyle(Tema.textoSuave)
                TextField("Ej. DHL Express, Local con X", text: $descripcionManual).campo()
                Text("Costo del Envío").font(.nunito(13, .bold)).foregroundStyle(Tema.azul).padding(.top, 6)
                HStack {
                    Text("$").foregroundStyle(Tema.textoSuave)
                    TextField("0.00", value: $costoManual, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .font(.nunito(22, .heavy))
                }
                .campo()
            }
        }
        .tarjeta()

        Button {
            guard let costo = costoManual, costo >= 0 else { error = "Ingresa un monto válido para el envío."; return }
            let texto = descripcionManual.trimmingCharacters(in: .whitespaces)
            alElegir(EnvioElegido(descripcion: texto.isEmpty ? "Envío Manual" : texto, costo: costo))
            cerrar()
        } label: {
            Label("Aplicar Envío Manual", systemImage: "checkmark.circle.fill")
        }
        .buttonStyle(BotonPildora(fondo: Tema.verde))
    }

    private func cargar() async {
        do {
            logistica = try await APIClient.shared.get("logistica", token: sesion.token)
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func cotizar(local: Bool) async {
        error = nil
        cotizando = true
        defer { cotizando = false }
        struct Local: Encodable { let tipo = "local"; let lat: Double; let lng: Double }
        struct Nacional: Encodable { let tipo = "nacional"; let peso, largo, ancho, alto: Double; let estado: String }
        do {
            let r: CotizacionEnvio
            if local {
                guard let destino else { return }
                r = try await APIClient.shared.post("envios/cotizar", token: sesion.token,
                    cuerpo: Local(lat: destino.coordenada.latitude, lng: destino.coordenada.longitude))
                alElegir(EnvioElegido(descripcion: "Local (\(Formato.cantidad(r.distanciaKm ?? 0)) km)", costo: r.costoSugerido))
            } else {
                r = try await APIClient.shared.post("envios/cotizar", token: sesion.token,
                    cuerpo: Nacional(peso: peso, largo: largo, ancho: ancho, alto: alto, estado: estado))
                alElegir(EnvioElegido(descripcion: "Paquetería · \(r.zona ?? "Nacional") (\(Formato.cantidad(r.pesoCobrable ?? peso)) kg)",
                                      costo: r.costoSugerido))
            }
            cerrar()
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

// MARK: - Configuración → Logística (punto de despacho, tarifas y zonas)

struct LogisticaView: View {
    @Environment(Sesion.self) private var sesion

    @State private var datos: Logistica?
    @State private var origen: Lugar?
    @State private var tarifaBase: Double = 35
    @State private var costoKm: Double = 8
    @State private var margen: Double = 10
    @State private var guardando = false
    @State private var aviso: String?
    @State private var error: String?
    @State private var nuevaZona = false
    @State private var tarifaPara: Logistica.Zona?
    @State private var avisoPlan = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let datos {
                    local
                    paqueteria(datos)
                } else if let error {
                    VStack(spacing: 10) {
                        Text(error).font(.nunito(14)).foregroundStyle(Tema.textoSuave).multilineTextAlignment(.center)
                        Button("Reintentar") { Task { await cargar() } }.font(.nunito(14, .bold)).foregroundStyle(Tema.rosa)
                    }
                    .tarjeta(relleno: 24)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                }
            }
            .padding(14)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Logística")
        .navigationBarTitleDisplayMode(.inline)
        .task { await cargar() }
        .sheet(isPresented: $nuevaZona) {
            if let datos { NuevaZonaSheet(estados: datos.estadosDisponibles) { nombre, estados in
                await accion { try await APIClient.shared.post("logistica/zonas", token: sesion.token,
                    cuerpo: ["nombre": AnyEncodable(nombre), "estados": AnyEncodable(estados)]) }
            } }
        }
        .sheet(item: $tarifaPara) { zona in
            NuevaTarifaSheet(zona: zona) { peso, precio in
                await accion { try await APIClient.shared.post("logistica/zonas/\(zona.id)/tarifas", token: sesion.token,
                    cuerpo: ["peso_max": peso, "precio": precio]) }
            }
        }
        .alert("Tu plan venció", isPresented: $avisoPlan) {
            Button("Entendido", role: .cancel) {}
        } message: {
            Text("Puedes ver tu logística, pero para cambiarla necesitas renovar tu plan.")
        }
    }

    private var local: some View {
        VStack(alignment: .leading, spacing: 14) {
            encabezado("Logística Local", "Envíos en tu ciudad", icono: "mappin.and.ellipse")
            Label("Punto de Despacho", systemImage: "mappin.circle.fill")
                .font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
            SelectorUbicacion(lugar: $origen, alto: 240)

            Divider()
            Label("Calculadora de Ciudad", systemImage: "function")
                .font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
            HStack(alignment: .top, spacing: 8) {
                CampoApilado(titulo: "Banderazo", prefijo: "$", valor: $tarifaBase)
                CampoApilado(titulo: "Costo x KM", prefijo: "$", valor: $costoKm)
                CampoApilado(titulo: "Margen error", sufijo: "%", valor: $margen)
            }
            Text("Envío = (banderazo + km × costo por km) + margen de error.")
                .font(.nunito(12)).foregroundStyle(Tema.textoSuave)

            if let aviso {
                Label(aviso, systemImage: "checkmark.circle.fill").font(.nunito(13, .bold)).foregroundStyle(Tema.verde)
            }
            Button { Task { await guardarLocal() } } label: {
                Group { if guardando { ProgressView().tint(.white) } else { Label("Guardar Logística", systemImage: "square.and.arrow.down.fill") } }
            }
            .buttonStyle(BotonPildora(fondo: Tema.rosa))
            .disabled(guardando)
        }
        .tarjeta()
    }

    private func paqueteria(_ d: Logistica) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                encabezado("Paquetería Nacional", "Envíos por peso y zona", icono: "shippingbox.fill")
                Spacer()
                Button { nuevaZona = true } label: {
                    Label("Zona", systemImage: "plus").font(.nunito(13, .heavy))
                        .foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Tema.rosa, in: .capsule)
                }
            }
            if d.zonas.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "map").font(.system(size: 34)).foregroundStyle(Tema.textoSuave.opacity(0.4))
                    Text("Sin zonas configuradas").font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                    Text("Crea una zona (Ej: Nacional) para cobrar envíos foráneos por peso")
                        .font(.nunito(12)).foregroundStyle(Tema.textoSuave).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 20)
            }
            ForEach(d.zonas) { zona in
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(zona.nombre).font(.nunito(15, .heavy)).foregroundStyle(Tema.texto)
                            Text(zona.estados.map(d.nombreEstado).joined(separator: ", ").uppercased())
                                .font(.nunito(10, .bold)).foregroundStyle(Tema.textoSuave)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            Task { await accion { try await APIClient.shared.delete("logistica/zonas/\(zona.id)", token: sesion.token, cuerpo: Vacio()) } }
                        } label: { Image(systemName: "trash").foregroundStyle(Color(hex: 0xDC3545)) }
                        .accessibilityLabel("Eliminar zona \(zona.nombre)")
                    }
                    .padding(12)
                    .background(Tema.caja)

                    ForEach(zona.tarifas) { t in
                        HStack {
                            Text("Hasta \(Formato.cantidad(t.pesoMax)) kg").font(.nunito(14, .bold)).foregroundStyle(Tema.texto)
                            Spacer()
                            Text(Formato.dinero(t.precio)).font(.nunito(14, .heavy)).foregroundStyle(Tema.verde)
                            Button {
                                Task { await accion { try await APIClient.shared.delete("logistica/tarifas/\(t.id)", token: sesion.token, cuerpo: Vacio()) } }
                            } label: { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Tema.textoSuave) }
                            .accessibilityLabel("Eliminar tarifa")
                            .padding(.leading, 8)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        Divider()
                    }
                    if zona.tarifas.isEmpty {
                        Text("Agrega tarifas de peso").font(.nunito(12)).foregroundStyle(Tema.textoSuave)
                            .frame(maxWidth: .infinity).padding(10)
                    }
                    Button { tarifaPara = zona } label: {
                        Label("Agregar tarifa", systemImage: "plus.circle.fill").font(.nunito(13, .bold)).foregroundStyle(Tema.azul)
                    }
                    .padding(12)
                }
                .background(Tema.tarjeta)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Tema.borde, lineWidth: 1))
            }
        }
        .tarjeta()
    }

    private func encabezado(_ titulo: String, _ sub: String, icono: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icono).foregroundStyle(Tema.rosa)
                .frame(width: 38, height: 38).background(Tema.rosaSuave, in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 1) {
                Text(titulo).font(.nunito(17, .heavy)).foregroundStyle(Tema.texto)
                Text(sub).font(.nunito(12)).foregroundStyle(Tema.textoSuave)
            }
        }
    }

    private func aplicar(_ d: Logistica) {
        datos = d
        tarifaBase = d.tarifaBase
        costoKm = d.costoKm
        margen = Double(d.margen)
        if let c = d.coordenadaOrigen { origen = Lugar(coordenada: c, direccion: d.origen.direccion.isEmpty ? "Punto de despacho" : d.origen.direccion) }
    }

    private func cargar() async {
        do {
            let d: Logistica = try await APIClient.shared.get("logistica", token: sesion.token)
            aplicar(d)
            error = nil
        } catch is CancellationError {
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }

    private func guardarLocal() async {
        struct Cuerpo: Encodable {
            let direccion: String; let lat: Double?; let lng: Double?
            let tarifa_base: Double; let costo_km: Double; let margen: Double
        }
        guardando = true
        aviso = nil
        defer { guardando = false }
        await accion {
            try await APIClient.shared.put("logistica", token: sesion.token, cuerpo: Cuerpo(
                direccion: origen?.direccion ?? "", lat: origen?.coordenada.latitude, lng: origen?.coordenada.longitude,
                tarifa_base: tarifaBase, costo_km: costoKm, margen: margen))
        }
        if error == nil { aviso = "Logística guardada." }
    }

    /// Corre una petición que regresa la logística actualizada.
    private func accion(_ peticion: () async throws -> Logistica) async {
        do {
            let d = try await peticion()
            datos = d
            error = nil
        } catch is CancellationError {
        } catch let e as APIError where e.status == 403 {
            avisoPlan = true
        } catch {
            sesion.manejar(error)
            self.error = error.localizedDescription
        }
    }
}

/// Codifica valores de distinto tipo en un mismo diccionario.
struct AnyEncodable: Encodable {
    let valor: any Encodable
    init(_ valor: any Encodable) { self.valor = valor }
    func encode(to encoder: Encoder) throws { try valor.encode(to: encoder) }
}

struct NuevaZonaSheet: View {
    @Environment(\.dismiss) private var cerrar
    let estados: [Logistica.Estado]
    var guardar: (String, [String]) async -> Void

    @State private var nombre = ""
    @State private var elegidos: Set<String> = []
    @State private var todo = false
    @State private var guardando = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Nombre identificador") {
                    TextField("Ej. Pacífico, Norte, Todo México…", text: $nombre)
                }
                Section {
                    Toggle("Todo México (resto del territorio)", isOn: $todo).tint(Tema.rosa)
                    if !todo {
                        ForEach(estados) { e in
                            Button {
                                if elegidos.contains(e.clave) { elegidos.remove(e.clave) } else { elegidos.insert(e.clave) }
                            } label: {
                                HStack {
                                    Text(e.nombre).foregroundStyle(Tema.texto)
                                    Spacer()
                                    if elegidos.contains(e.clave) { Image(systemName: "checkmark").foregroundStyle(Tema.rosa) }
                                }
                            }
                        }
                    }
                } header: { Text("Cobertura") }
            }
            .font(.nunito(15))
            .navigationTitle("Nueva Zona de Envío")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Crear") {
                        Task {
                            guardando = true
                            await guardar(nombre.trimmingCharacters(in: .whitespaces), todo ? ["ALL"] : estados.map(\.clave).filter(elegidos.contains))
                            cerrar()
                        }
                    }
                    .disabled(nombre.trimmingCharacters(in: .whitespaces).isEmpty || (!todo && elegidos.isEmpty) || guardando)
                }
            }
        }
    }
}

struct NuevaTarifaSheet: View {
    @Environment(\.dismiss) private var cerrar
    let zona: Logistica.Zona
    var guardar: (Double, Double) async -> Void

    @State private var peso: Double = 1
    @State private var precio: Double = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text("Para paquetes de hasta cierto peso en \(zona.nombre).")
                    .font(.nunito(13)).foregroundStyle(Tema.textoSuave)
                HStack(alignment: .top, spacing: 10) {
                    CampoApilado(titulo: "Peso máximo", sufijo: "kg", valor: $peso)
                    CampoApilado(titulo: "Costo", prefijo: "$", valor: $precio)
                }
                Spacer()
            }
            .padding(16)
            .background(Tema.fondoHistorial.ignoresSafeArea())
            .navigationTitle("Nueva tarifa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { cerrar() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Agregar") { Task { await guardar(peso, precio); cerrar() } }.disabled(peso <= 0)
                }
            }
        }
        .presentationDetents([.height(260)])
    }
}

/// Campo numérico con la etiqueta arriba, para poner varios en una fila.
struct CampoApilado: View {
    let titulo: String
    var prefijo: String? = nil
    var sufijo: String? = nil
    @Binding var valor: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(titulo).font(.nunito(12, .bold)).foregroundStyle(Tema.textoSuave).lineLimit(1).minimumScaleFactor(0.8)
            HStack(spacing: 3) {
                if let prefijo { Text(prefijo).foregroundStyle(Tema.textoSuave) }
                TextField("0", value: $valor, format: .number)
                    .keyboardType(.decimalPad)
                    .font(.nunito(16, .bold))
                    .foregroundStyle(Tema.texto)
                if let sufijo { Text(sufijo).foregroundStyle(Tema.textoSuave) }
            }
            .font(.nunito(14))
            .campo()
        }
        .frame(maxWidth: .infinity)
    }
}
