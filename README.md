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

Los tres datos se pueden pulsar:

| Dato | Qué abre |
|---|---|
| Punto caliente | Temperatura de cada componente, sensor a sensor |
| Ventilador | Escáner térmico: el Mac por dentro (esquema orientativo) con el aire en movimiento |
| Procesador | Las apps y tareas que más lo cargan |

## Touch Bar

Con Brisa en primer plano (ventana, popover o Ajustes), la Touch Bar muestra temperatura y estado,
los cuatro modos, las rpm y la carga. Los datos abren su desglose (con «Atrás» para volver) y, si
falta el componente o algo falla, aparece el botón para arreglarlo.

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

## Cómo se adapta

Cada segundo busca el menor aire que basta para la situación, partiendo de la curva del modo:

| Situación | Qué hace (Auto y Silencio) |
|---|---|
| En calma un minuto | Suelta el ventilador: macOS puede pararlo |
| Trabajo exigente y macOS avisando de calor | Auto pone al menos el 65 % para que no llegue a frenar |
| Batería por encima del 50 % | Tolera 2° más; tope 85 % |
| Batería entre 20 y 50 % | Tolera 5° más; tope 70 % |
| Batería por debajo del 20 % o bajo consumo | Tolera 8° más; tope 55 % |

Mira la carga del procesador **y de la gráfica**. Además sube si la temperatura sube, añade aire si el
calor no se va, baja el ruido en llamadas y de noche, y espera 10 s antes de frenar.

Los topes de batería dejan de valer si un punto del chip se acerca a 95° o macOS empieza a frenar.
Potencia no ahorra ni suelta.

## Aprendizaje y ajustes

- Cuando la temperatura lleva dos minutos estable, Brisa apunta cuántos grados por vatio deja cada
  velocidad del ventilador. Con dos velocidades bien conocidas, corrige la curva del modo Auto según
  los vatios que gasta el Mac, antes de que suban los grados. Siempre dentro de un margen
  (−15 % / +25 %) y sin tocar las protecciones.
- Si una app lleva un cuarto de hora cargando el procesador y eso calienta el Mac, avisa (con los
  avisos activados). No avisa de la que tienes delante, ni durante una llamada, ni de procesos del sistema.
- La temperatura de alrededor se estima con los sensores de la carcasa: es una aproximación.
- Con la pantalla bloqueada o apagada, de día y enchufado, el modo Auto adelanta la curva 4°. Una app
  atascada se avisa a los 10 minutos si llevas 5 sin tocar el Mac.
- `registro.jsonl`, en la carpeta de datos, guarda una línea por minuto con lo que Brisa vio y decidió
  (como mucho unos dos meses, para poder ajustar sus reglas).
- Los avisos, el arranque al iniciar sesión y la curva del modo activo están en «Ajustes» (⌘,).
- Datos en `~/Library/Application Support/Brisa`; no salen del Mac.
- El icono se genera con `python3 Resources/icono.py`.

## Protecciones

Viven en el componente (`Sources/BrisaCore/FanGuard.swift`), así que valen aunque la app falle:

- Sin órdenes durante 5 s (app cerrada, colgada o Mac en reposo): vuelve a macOS.
- Con un punto (procesador o gráfica) a 100 °C, o a 95 °C durante 3 s, manda el máximo, pida lo que pida la app, hasta bajar de 88 °C.
- Si al activarse otro programa ya controla el ventilador, no lo toca. Si se abre Macs Fan Control, suelta.
- Un fallo pasajero (una lectura perdida, el componente reiniciándose) se reintenta solo tres veces.
- Si el componente instalado es de otra versión, la app pide reinstalarlo.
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
