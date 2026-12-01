import SwiftUI

/// Centro de Ayuda: mismos capítulos que templates/ayuda.html, explicados con los botones de la app.
struct AyudaView: View {
    struct Capitulo: Identifiable {
        let id = UUID()
        let emoji: String
        let titulo: String
        let intro: String
        let puntos: [(String, String)]
        var tip: String? = nil
    }

    private let capitulos: [Capitulo] = [
        Capitulo(emoji: "🎨", titulo: "1. Identidad y ticket",
                 intro: "Tus tickets y cotizaciones son la cara de tu negocio. Personalízalos en Cuenta → Configuración del negocio.",
                 puntos: [
                    ("Nombre y slogan", "El nombre sale en grande arriba del ticket y el slogan justo debajo."),
                    ("Sitio web", "Tu Instagram o página. Aparece al pie del ticket."),
                    ("Notas del ticket", "Tus reglas: anticipos, tiempos de entrega o devoluciones. Salen hasta abajo en todos los tickets (máx. 150 letras)."),
                    ("Blanco y negro", "Actívalo si imprimes en impresora térmica."),
                 ],
                 tip: "Tu logo o emoji se cambia en Cuenta → Configuración del negocio, arriba de todo."),
        Capitulo(emoji: "📦", titulo: "2. Inventario y equipos",
                 intro: "Antes de vender, registra tus materiales tal cual los compras en la pestaña Inventario.",
                 puntos: [
                    ("Materiales", "Precio del paquete y lo que trae. Ej. vinil de $800 que trae 10 m → la app calcula $80 por metro."),
                    ("Equipos", "Plancha, impresora, horno… con su costo por uso (desgaste, luz)."),
                    ("Recetas", "Guarda la combinación de materiales y equipos de un producto para cotizarlo en un toque con \"Usar en cotizador\"."),
                    ("Compras (+)", "Con el control de inventario activo, toca + en un material para sumar lo que compraste, por paquete o por unidades. Si pagaste otro precio, escríbelo y se actualiza."),
                    ("Merma (−)", "Toca − para descontar lo que se dañó o se perdió."),
                    ("Movimientos", "El botón del reloj muestra cada entrada y salida de stock. Filtra por Stock bajo o Agotados para saber qué resurtir."),
                 ],
                 tip: "El control de inventario se activa en Cuenta → Configuración del negocio."),
        Capitulo(emoji: "🧮", titulo: "3. El cotizador",
                 intro: "Tienes dos formas de vender en la primera pestaña.",
                 puntos: [
                    ("Armar Receta", "Elige materiales y cuánto usas, marca la maquinaria y escribe los minutos de trabajo. La app sugiere el precio con tu margen y gastos."),
                    ("Venta Rápida", "Para servicios o productos sin receta: solo concepto y precio."),
                    ("Editar precio", "Toca el precio sugerido para poner el tuyo."),
                 ]),
        Capitulo(emoji: "💸", titulo: "4. Cerrando el trato",
                 intro: "En el carrito pones el nombre del cliente, descuento, IVA y envío.",
                 puntos: [
                    ("Cobrar", "Cuando el cliente paga todo o deja anticipo. Cuenta como venta real."),
                    ("Solo cotizar", "Guarda la cotización sin sumar ventas. Vence en 48 horas."),
                    ("Anticipo", "Elige \"Solo anticipo\" y la app guarda cuánto pagó y cuánto resta."),
                    ("Venta de otro día", "¿Se te pasó registrar una venta? Prende \"La venta fue otro día\" en el carrito y elige la fecha."),
                 ]),
        Capitulo(emoji: "🧾", titulo: "5. Ticket y historial",
                 intro: "Cada venta o cotización queda en Historial con su folio.",
                 puntos: [
                    ("Compartir como imagen", "Abre el folio y toca Compartir: se manda la imagen del ticket por WhatsApp, Mensajes o AirDrop, igual que en la web."),
                    ("Imprimir", "El botón negro manda el ticket a una impresora AirPrint."),
                    ("Enviar como link", "Si prefieres, comparte el link del ticket en línea."),
                    ("Estados", "Pagado, Anticipo, Cotización o Anulada. Filtra con los botones de arriba."),
                    ("Abonos", "Abre el folio y toca \"Registrar abono\" cuando el cliente te pague otra parte. En una cotización dice \"Convertir a venta\"."),
                    ("Editar", "Carga el folio en el cotizador para cambiar productos o precios; al guardar se actualiza el mismo folio."),
                    ("Pedido y entrega", "Marca cada pedido como Pendiente, En proceso, Listo o Entregado, y guarda fecha, método de entrega y datos del cliente."),
                    ("Varios a la vez", "En el historial toca \"Seleccionar\", marca varios folios y cambia su estado de un jalón. Filtra por entregas de hoy, vencidas o sin fecha."),
                    ("Vigencia y anular", "Extiende una cotización hasta un mes más, o anula un folio (si llevas inventario, el material regresa al stock)."),
                    ("Mi Resumen", "En Historial toca \"Mi Resumen\": cobrado, utilidad estimada, por cobrar, gráficas del mes y de 6 meses, productos más vendidos, mejores clientes y stock bajo. Cambia de mes con las flechas."),
                    ("Calendario", "Al final de Mi Resumen, toca un día con puntos para ver sus folios y abrir cualquiera."),
                    ("Excel", "Hasta abajo de Mi Resumen toca \"Descargar Excel\": todas tus ventas en un archivo para guardarlo o mandarlo."),
                    ("Mis clientes", "En Cuenta → Mis clientes guarda teléfono, de dónde llegó y notas de cada cliente. Abre su ficha para ver sus folios, lo que te ha comprado y escribirle por WhatsApp."),
                    ("Cliente en el carrito", "Al escribir el nombre aparecen tus clientes guardados: toca uno para ligar la venta a su ficha y no duplicarlo."),
                 ]),
        Capitulo(emoji: "🚚", titulo: "6. Envíos y logística",
                 intro: "Configura una vez tu punto de despacho y tarifas en Cuenta → Logística y envíos.",
                 puntos: [
                    ("Punto de despacho", "Busca tu dirección o toca el mapa donde está tu taller."),
                    ("Envío local", "En el cotizador toca \"Cotizar\" junto a Envío, busca o marca en el mapa a dónde va y la app calcula: banderazo + km × costo por km + margen."),
                    ("Link de Google Maps", "¿El cliente te mandó su ubicación? Cópiala y toca \"Pegar link de Google Maps\"."),
                    ("Paquetería nacional", "Crea zonas (estados) con tarifas por peso. La app usa el peso real o el volumétrico, el que sea mayor."),
                    ("Manual", "Si ya sabes cuánto cobrar, escribe el monto directo."),
                 ],
                 tip: "El envío se suma al total antes de calcular el IVA."),
        Capitulo(emoji: "💎", titulo: "7. Tu plan",
                 intro: "Durante la prueba gratis y con plan PRO activo puedes usar todo.",
                 puntos: [
                    ("Plan vencido", "Puedes seguir viendo tu historial e inventario, pero no crear ni editar."),
                    ("Notificaciones", "La campanita de arriba te avisa del stock bajo, cuando tu plan está por vencer y de las novedades de Sianeffects. Toca un aviso de stock para ir a Inventario, o la ✕ para quitar un mensaje."),
                    ("Renovar", "La suscripción se maneja desde la web, en Cuenta → Mi Suscripción."),
                 ]),
    ]

    @State private var abierto: UUID?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("¡Bienvenido a Sianeffects!").font(.nunito(24, .black)).foregroundStyle(Tema.texto)
                    Text("Tu asistente para responder la pregunta #1 de todo emprendedor: ¿en cuánto debo vender para ganar dinero real?")
                        .font(.nunito(14)).foregroundStyle(Tema.textoSuave)
                    Text("Menos estrés, más control.").font(.nunito(14, .heavy)).foregroundStyle(Tema.rosa)
                }
                .tarjeta()

                ForEach(capitulos) { c in
                    VStack(alignment: .leading, spacing: 0) {
                        Button {
                            withAnimation(.snappy) { abierto = abierto == c.id ? nil : c.id }
                        } label: {
                            HStack(spacing: 12) {
                                Text(c.emoji).font(.system(size: 22))
                                    .frame(width: 40, height: 40)
                                    .background(Tema.rosaSuave, in: .rect(cornerRadius: 10))
                                Text(c.titulo).font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                                Spacer()
                                Image(systemName: "chevron.down")
                                    .rotationEffect(.degrees(abierto == c.id ? 180 : 0))
                                    .foregroundStyle(Tema.textoSuave)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)

                        if abierto == c.id {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(c.intro).font(.nunito(14)).foregroundStyle(Tema.textoSuave)
                                ForEach(c.puntos, id: \.0) { punto in
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(punto.0).font(.nunito(14, .heavy)).foregroundStyle(Tema.texto)
                                        Text(punto.1).font(.nunito(14)).foregroundStyle(Tema.textoSuave)
                                    }
                                    .padding(.leading, 10)
                                    .overlay(alignment: .leading) {
                                        Rectangle().fill(Tema.rosa.opacity(0.5)).frame(width: 3)
                                    }
                                }
                                if let tip = c.tip {
                                    Label(tip, systemImage: "lightbulb.fill")
                                        .font(.nunito(13, .semibold))
                                        .foregroundStyle(Color(hex: 0x856404))
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color(hex: 0xFFF3CD), in: .rect(cornerRadius: 10))
                                }
                            }
                            .padding(.top, 14)
                        }
                    }
                    .tarjeta()
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("¿Necesitas más ayuda?").font(.nunito(16, .heavy)).foregroundStyle(Tema.texto)
                    Link(destination: URL(string: "mailto:contacto@sianeffects.com")!) {
                        Label("contacto@sianeffects.com", systemImage: "envelope.fill")
                    }
                    Link(destination: APIClient.shared.web("ayuda")) {
                        Label("Manual completo en la web", systemImage: "safari.fill")
                    }
                }
                .font(.nunito(14, .bold))
                .tint(Tema.azul)
                .tarjeta()
            }
            .padding(14)
        }
        .background(Tema.fondoHistorial.ignoresSafeArea())
        .navigationTitle("Centro de Ayuda")
        .navigationBarTitleDisplayMode(.inline)
    }
}
