# Brisa

Control inteligente del ventilador para Mac con Apple Silicon.

Brisa es una app nativa (SwiftUI) que muestra las temperaturas y la velocidad del ventilador, en una
ventana y en la barra de menús, y decide a qué velocidad debería girar según lo que estés haciendo.
No mira solo los grados: tiene en cuenta lo rápido que suben, la carga del procesador, si el
micrófono está en uso, si es de noche y si la batería se calienta al cargar.

Sin instalar nada más, solo lee los sensores y propone una velocidad. Si instalas el componente con
permisos y eliges un modo distinto de macOS, además la aplica.

## Modos

| Modo | Qué hace |
|---|---|
| Auto | Se adapta al contexto: se anticipa a los picos y baja el ruido en llamadas y de noche. |
| Silencio | Menos ruido: empieza a acelerar más tarde y también baja en llamadas y de noche. |
| Potencia | Empieza a acelerar antes. |
| macOS | No controla: manda macOS. |

Arriba se ve el estado (Todo bien, Caliente, Muy caliente) y la temperatura; debajo, el punto caliente,
las rpm, la carga, qué hace el ventilador y, en la ventana, la última hora.

## Requisitos

- Mac con Apple Silicon y ventilador (probado solo en MacBook Pro M2, macOS 27).
- macOS 26 o posterior.
- Swift 6.2 o posterior (Xcode).
- Un certificado «Apple Development» para firmar (vale el de una cuenta gratuita de Apple).

## Instalación

Compilar, probar e instalar la app en `~/Applications`:

```sh
./build.sh
```

Instalar el componente, solo si quieres que Brisa controle el ventilador:

```sh
sudo sh ~/Applications/Brisa.app/Contents/Resources/instalar.sh
```

Quitarlo:

```sh
sudo sh ~/Applications/Brisa.app/Contents/Resources/desinstalar.sh
```

Tras cambiar `BrisaHelper` o `FanGuard`, hay que recompilar y volver a instalar.

Brisa recuerda si el control estaba activado y lo recupera al abrirse. «Abrir al iniciar sesión»
se activa desde la propia app.

## Aprendizaje y ajustes

- Brisa registra cómo se calienta y enfría el Mac. Con al menos una hora de datos variados, corrige la
  curva del modo Auto, siempre dentro de un margen (−15 % / +25 %) y sin tocar las protecciones.
- Los avisos, el arranque al iniciar sesión y la curva del modo activo están en «Ajustes» (⌘,).
- Datos en `~/Library/Application Support/Brisa`; no salen del Mac.
- El icono se genera con `python3 Resources/icono.py`.

## Protecciones

Viven en el componente (`Sources/BrisaCore/FanGuard.swift`), así que valen aunque la app falle:

- Sin órdenes durante 5 s (app cerrada, colgada o Mac en reposo): vuelve a macOS.
- A 95 °C manda el máximo, pida lo que pida la app, hasta bajar de 88 °C.
- Si al activarse otro programa ya controla el ventilador, no lo toca. Si se abre Macs Fan Control, suelta.
- Ya con el mando, corrige los cambios de macOS 20 veces por segundo para que el motor no se pare.
- Al pararse, o al arrancar tras un cierre brusco, devuelve el mando.
- Solo acepta conexiones de Brisa firmada por el mismo equipo de desarrollo.

La app solo lee (`Sources/CSMC`). La escritura (`Sources/CSMCWrite`) se limita a las dos claves
del ventilador y solo la enlaza el componente.

## Estructura

- `Sources/Brisa`: la app.
- `Sources/BrisaCore`: la lógica de decisión y las protecciones, cubiertas por tests.
- `Sources/BrisaHelper`: el componente con permisos.
- `Sources/CSMC`, `Sources/CSMCWrite`: lectura y escritura del SMC.

## Aviso

Es un proyecto personal que escribe en el SMC, una interfaz que Apple no documenta. Úsalo bajo tu
responsabilidad.
