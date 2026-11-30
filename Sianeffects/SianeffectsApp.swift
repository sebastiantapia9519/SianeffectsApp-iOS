import SwiftUI

@main
struct SianeffectsApp: App {
    @State private var sesion = Sesion()

    var body: some Scene {
        WindowGroup {
            Group {
                switch sesion.estado {
                case .cargando:
                    ZStack {
                        Tema.crema.ignoresSafeArea()
                        Image("Logo").resizable().scaledToFit().frame(width: 96)
                    }
                case .sinSesion:
                    LoginView()
                case .conSesion:
                    InicioView()
                }
            }
            .environment(sesion)
            .fontDesign(.rounded)
            .tint(Tema.rosa)
            .animation(.default, value: sesion.estado)
            .task { await sesion.restaurar() }
        }
    }
}
