# 13. Estado del control: modo, interruptor y rpm

**Veredicto.** La pregunta básica, "¿quién manda en el ventilador y con qué modo?", se contesta con cinco piezas (selector, interruptor, frase de estado, "pide/propondría" y "Por qué") que pueden contradecirse. Hay dos mandos para lo mismo y varios textos afirman cosas que no están pasando.

## Hallazgos (por gravedad)

### 1. Alta. Con el interruptor apagado, la app dice que actúa
- Evidencia: el motivo sale del cálculo teórico sin mirar si Brisa manda (Monitor.swift:206; Views.swift:122 y 318). Los textos van en primera persona y presente: "Ajusto el aire", "Me adelanto", "Bajo el ruido", "Máximo aire hasta bajar de 88°" (Style.swift:36-43).
- Caso peor: interruptor apagado y un punto a 95°. Se lee "Máximo aire" y Brisa no está moviendo nada.
- Arreglo: si no manda Brisa, no mostrar motivo ni "propondría". Solo "Manda macOS" y el botón para activar.

### 2. Alta. Dos mandos para lo mismo: interruptor y modo "macOS"
- Evidencia: el selector ofrece macOS (Views.swift:84-87) y además existe "Controlar ventilador" (Views.swift:349). Los dos acaban en "manda macOS" (FanControl.swift:35; Controller.swift:104-108).
- Estado absurdo posible: interruptor encendido y modo macOS. Se lee "Controlar ventilador: sí", "Ahora manda macOS.", "Propondría: Nada: manda macOS" y "Brisa solo observa".
- Al revés: interruptor apagado y "Inteligente" resaltado, como si estuviera aplicado.
- Arreglo: un solo selector "macOS | Inteligente | Silencio | Potencia". Elegir macOS apaga el control; elegir otro lo enciende (conservando el reinicio de rampa de `setControl`). Sin componente, elegir un modo ofrece instalar. Si falla (Macs Fan Control abierto, etc.), aviso naranja con la causa junto al selector.

### 3. Alta. En batería el modo mostrado puede no ser el aplicado
- Evidencia: `effectiveMode` cambia Inteligente por Silencio o Potencia (Monitor.swift:97-104), pero selector, color y botones usan `monitor.mode` (Views.swift:84, 311). Ningún motivo menciona la batería como causa del cambio.
- Arreglo: en la línea de estado, "Inteligente · en batería usa Silencio". O eliminar la opción (ver abajo).

### 4. Media. "4070 rpm ahora" frente a "Brisa pide: 3744 rpm"
- Evidencia: ahora.png muestra 326 rpm de diferencia sin explicación; Views.swift:143-149. La orden es una rampa y el motor la sigue con retraso, algo que al usuario no le sirve.
- Induce a pensar que algo falla, y la píldora destacada compite con la cifra real.
- Arreglo: quitar "pide/propondría" de Ahora y del popover. Una sola cifra: la real.

### 5. Media. "Potencia: Máximo aire" es falso
- Evidencia: Style.swift:17. Potencia es una curva de 42° a 75° (Controller.swift:11); a 58° pide cerca de la mitad.
- Arreglo: "Más fresco".

### 6. Media. El popover abre por lo que menos importa
- Evidencia: menubar.png y Views.swift:291-320. Primero interruptor, frase y "Abrir al iniciar sesión"; la temperatura llega después y el motivo al final. "Abrir al iniciar sesión" no es estado.
- "Ventilador 4360" no lleva unidad (Views.swift:294); "Pide:" no dice quién (Views.swift:317).
- Arreglo: 1) estado y grados, 2) selector, 3) "4360 rpm" pequeño. El arranque al iniciar sesión, a Ajustes.

### 7. Media. El mismo estado se repite y aun así no se ve de un vistazo
- Evidencia: ahora.png tiene el modo arriba a la derecha, el estado en gris pequeño abajo a la izquierda (Views.swift:351) y el motivo en una tarjeta grande casi vacía. El icono de la barra no cambia mande quien mande (BrisaApp.swift:27, 41-45).
- Arreglo: una frase grande arriba, "Brisa controla · Inteligente", con el motivo como subtítulo. Icono distinto o atenuado cuando manda macOS.

### 8. Baja. Promesas de protección sin condición
- Evidencia: "A 95°... máximo aire" (Views.swift:211) solo es cierto si Brisa manda; en modo macOS se sale antes de mirar la emergencia (Controller.swift:104-108).
- Arreglo: "Mientras Brisa controla, a 95°...".

## Qué quitaría
- El interruptor "Controlar ventilador" (lo sustituye el selector).
- "Brisa pide / propondría" y con ello todo el modo hipotético y el texto "Nada: manda macOS".
- La frase "Brisa controla el ventilador." bajo el interruptor y la tarjeta "Por qué" como bloque propio.
- "En batería, el modo Inteligente usa": Inteligente debería decidirlo solo; así desaparece el hallazgo 3.
- "Se adapta solo / Menos ruido / Sin intervenir": como mucho una línea, la del modo elegido.

## Lo único que dejaría arriba
1. Quién manda y con qué modo, en una frase: "Brisa · Inteligente" o "Manda macOS" (o el fallo, en naranja).
2. La temperatura, grande.
3. El selector de cuatro opciones.

Debajo, en pequeño: rpm reales y el motivo, solo cuando Brisa manda.
