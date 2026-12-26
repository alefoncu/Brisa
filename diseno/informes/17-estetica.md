# 17 · Dirección de arte

**Veredicto:** La app tiene acabado, pero el adorno (aspas, malla, cristal en todo) pesa más que la respuesta a «¿está bien mi Mac?». El color dice en qué modo estás, nunca si hace calor, y todas las tarjetas gritan igual.

## Hallazgos (por gravedad)

### 1. El color no informa del estado (alta)
- Evidencia: `tint` depende solo del modo (`Style.swift:21-28`) y pinta anillo, gráfica, barras, píldora y fondo. En `ahora.png` hay un punto a 80° en el mismo cian tranquilo; `NowView` no cambia nada visual en emergencia.
- Arreglo: color por estado (neutro = bien, naranja = caliente, rojo = 95°) solo en la cifra principal y su palabra («Normal», «Caliente»). El modo se ve en el selector y no necesita teñir la ventana.

### 2. El héroe es un ventilador de adorno (alta)
- Evidencia: `ahora.png`: la tarjeta de aspas y rpm es la mayor y la primera; la temperatura queda a la derecha. Las aspas giran ralentizadas (`Style.swift:81`, `186`): no permiten leer nada. El anillo es un porcentaje sin etiqueta.
- Además, «4070 rpm ahora» y «Brisa pide: 3744 rpm» compiten, y la píldora parece un botón (`Views.swift:142-149`).
- Arreglo: héroe = temperatura + estado en una frase. Ventilador en una línea: «Ventilador al 50 %». Aspas, como mucho, un icono de 32 pt. Quitar «Brisa pide».

### 3. Cristal idéntico en todo: no hay jerarquía (alta)
- Evidencia: `card()` (`Style.swift:54-59`) envuelve todo; en `ahora.png` hay 7 cajas con el mismo borde, sombra y relleno, tres de ellas para un número cada una.
- Arreglo: una sola superficie destacada por pantalla. El resto, texto y filas sin caja sobre fondo liso; «Punto caliente · Gráfica · Batería» en una línea secundaria o plegadas en «Detalles».

### 4. Huecos grandes junto a información enterrada (media)
- Evidencia: «Por qué» es una caja enorme para una frase, estirada a la altura de procesos (`Views.swift:119-128`). En `inteligencia_arriba.png` cuatro cajas de 130 pt fijos (`Views.swift:223`) medio vacías empujan «Aprende tu Mac», lo único vivo, fuera de pantalla.
- Arreglo: la frase del porqué va bajo la temperatura, sin caja. Borrar las cuatro tarjetas publicitarias.

### 5. La malla de fondo resta contraste (media)
- Evidencia: `Style.swift:66-74`, hasta 0,5 de opacidad de tinte abajo a la derecha. Los grises se apagan: «Último minuto», «Hacen falta una hora…» (`inteligencia_abajo.png`), «Restablecer» (`ajustes.png`).
- Arreglo: `.background(.background)` sin `MeshGradient`. El cristal, solo en barra y selector (lo pone el sistema).

### 6. Un color, varios significados (baja)
- Evidencia: naranja es «Potencia» en las curvas (`Views.swift:245`) y «temperatura» en Historial (`Views.swift:385`); cian es «Inteligente» y «ventilador». En `inteligencia_arriba.png` los puntos de la leyenda no igualan el tono de sus líneas.
- Arreglo: series en un solo acento; el modo activo resaltado y los demás en gris, con etiqueta junto a la línea.

## Textos falsos o imprecisos (comprobados)
- «Potencia · Máximo aire» (`Style.swift:17`, `menubar.png`): no es máximo aire; es una curva de 42° a 75° (`Controller.swift:11`). Decir «Más aire».
- «A 95° en cualquier punto, máximo aire» (`Views.swift:211`): en modo macOS se devuelve el control antes de mirar la emergencia (`Controller.swift:128-135`).
- «Sube como máximo 600 rpm por segundo» (`Views.swift:210`): en emergencia salta directo al máximo (`Controller.swift:140-143`).

## Qué quitaría
- Aspas animadas grandes y anillo sin etiqueta.
- `MeshGradient` y el tinte por modo.
- Las cuatro tarjetas de «Se anticipa», «Entiende el momento», etc. (`Views.swift:207-225`). La sección «Inteligencia» entera puede irse: curvas a Ajustes, aprendizaje en una línea.
- Gráfica de «Último minuto» en Ahora: ruido de ±7° que ya cubre Historial.
- Píldora «Brisa pide» y las tres mini tarjetas.

## Lo único que dejaría arriba
**«63° · Todo normal»** (grande, coloreado solo si algo va mal), una línea con el porqué y el selector de modo. Debajo, «Qué está calentando: assistant_service 86 %». Nada más.
