# App de iOS — Sianeffects

App nativa en SwiftUI que usa la API de Flask (`/api/v1`). El backend vive en su propio repo
(CotizadorSianeffects, archivo `routes/api_v1.py`); esta app solo habla con él por HTTP.

## Correrla

1. Levanta el Flask local (`127.0.0.1:5000`) desde el repo del backend.
2. Abre `Sianeffects.xcodeproj` en Xcode.
3. Arriba elige un simulador (por ejemplo iPhone 18 Pro) y presiona ▶️ (Cmd + R).

- En un **iPhone real** siempre usa `https://sianeffects.com/api/v1` (127.0.0.1 sería el propio celular).
- **Debug** en el simulador usa `http://127.0.0.1:5000/api/v1` y tu BD de desarrollo.
- **Release** (App Store / TestFlight) usa `https://sianeffects.com/api/v1`.

La dirección se cambia en Build Settings → `API_BASE_URL`.

### Rellenar el login (solo Debug)

En Xcode: Product → Scheme → Edit Scheme… → Run → Arguments → Environment Variables,
agrega `SIAN_DEV_EMAIL` y `SIAN_DEV_PASSWORD` con una cuenta de tu BD de desarrollo.
En Release esto no existe.

## Estructura

- `Sianeffects/API/` — cliente HTTP, modelos, sesión y token en el Llavero (Keychain).
- `Sianeffects/Views/` — pantallas: login, cotizador, historial, inventario, configuración y cuenta.

Las carpetas están sincronizadas con Xcode: un archivo `.swift` nuevo dentro de
`Sianeffects/` se agrega solo al proyecto.

## Pendiente

- Pantalla para crear cotizaciones (usa `POST /cotizaciones/calcular` y `POST /cotizaciones`).
- Detalle de cotización y compartir ticket por WhatsApp.
- Ícono definitivo en 1024×1024 (el actual está escalado desde 180×180).
