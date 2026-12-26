# 19 · Semáforo: de números a palabras

**Veredicto.** Brisa enseña siete cifras (rpm reales, rpm pedidas, media, punto caliente, gráfica, batería, % de procesos) y en ningún sitio responde "¿está bien mi Mac?". Falta una palabra de estado, igual en todas partes e independiente del modo elegido.

## El estado propuesto

| Estado | Entra si | Sale si | Señal |
|---|---|---|---|
| **Bien** | resto de casos | | verde, `checkmark.circle` |
| **Caliente** | media suavizada ≥ 75° o un punto ≥ 85° | media < 70° y punto < 80° | naranja, `thermometer.medium` |
| **Muy caliente** | un punto ≥ 95° | punto < 88° | rojo, `exclamationmark.triangle` |
| **Sin datos** | `snapshot == nil` | | gris, `questionmark.circle` |

- 95/88 son `emergencyOn/Off` (Controller.swift:58-59) y coinciden con el aviso "Tu Mac está muy caliente" (Monitor.swift:141-143).
- 85° es el punto en que Brisa deja de priorizar silencio (Controller.swift:144). 75/70/80 son propuesta mía: algo por encima del objetivo aprendido en Inteligente (72,5°, línea 135).
- Con la captura actual (63°, punto 80°) sale "Bien". Usar la media suavizada de 8 s (`smoothing`) evita que parpadee.
- Función pura en BrisaCore, calculada del `Snapshot`, con su propia histéresis. No reutilizar `controller.inEmergency`: en modo macOS siempre es `false` (Controller.swift:104-108).

**Ventilador en palabras** (fracción del recorrido): parado (< 100 rpm) · suave (< 35 %) · medio (35-75 %) · fuerte (75-95 %) · a tope (> 95 %).

**Dónde va**
1. Ahora, arriba y en grande: `● Bien` / "63° · ventilador medio" / "Lo controla Brisa" (o "Lo controla macOS").
2. Popover, primera línea, en lugar del título "Brisa" (Views.swift:287-290). Mismo bloque.
3. Barra de menús: se quedan los grados; el símbolo `wind` cambia solo en Caliente o Muy caliente (BrisaApp.swift:27), y solo al cambiar de estado.
4. Si no es "Bien", debajo una causa y una acción: "Lo que más calienta: flutter_tester". Con "Bien", la lista de procesos no se ve.

## Hallazgos por gravedad

1. **Alta. No hay estado.** El protagonista es "4070 rpm ahora" (Views.swift:143) y "63°" sin juicio (163); el popover repite dos cifras (293-294). Arreglo: el bloque de arriba sustituye a ambos.
2. **Alta. "Todo está fresco" puede ser falso.** `.comfortable` mira solo la media frente a `curve.start + 8` (Controller.swift:120). En Silencio sale hasta 73° de media aunque un punto esté a 94°; con el deslizador en 80°, hasta 88°. A 63° dice "algo de calor" en Inteligente y "fresco" en Silencio. Arreglo: el calor lo dice solo el estado; el motivo explica solo qué hace el ventilador.
3. **Alta. Texto de emergencia falso durante la histéresis.** "Hay un punto a 95° o más" (Style.swift:36) sigue visible con el punto entre 88° y 94° (Controller.swift:111-116). Arreglo: "Se ha llegado a 95°. Máximo aire hasta bajar de 88°."
4. **Media. "Añado algo de aire" aunque no añada.** `.hotBattery` se asigna siempre que carga con batería > 38°, aunque la fracción ya supere 0,35 (Controller.swift:148-151), y pisa el motivo real. Arreglo: asignarlo solo si `fraction < 0.35`.
5. **Media. Dos velocidades que compiten.** "4070 rpm ahora" y "Brisa pide: 3744 rpm" (ahora.png); 4360 y 4351 en el popover. El usuario no sabe cuál es la buena. Arreglo: quitar la pedida (Views.swift:146-149 y 317).
6. **Media. "Brisa propondría: Nada: manda macOS".** Es lo que componen las líneas 95-96 y 146 en modo macOS. Arreglo: "Lo controla macOS", una sola vez.
7. **Media. "Protecciones" promete de más.** "A 95° en cualquier punto, máximo aire" (Views.swift:211) no lo cumple Brisa en modo macOS ni con el control apagado. Arreglo: "Cuando Brisa controla, a 95°…".
8. **Baja. El color ya está ocupado.** El tinte indica el modo, y Potencia es naranja (Style.swift:21-27). Arreglo: color de estado solo en el símbolo del estado, siempre con palabra; no teñir con él fondo ni gráfica.

## Qué quitaría

- La píldora de rpm pedidas y la tarjeta "Por qué" como bloque aparte (una frase corta bajo el estado basta).
- Punto caliente, Gráfica y Batería de la vista principal: a un desplegable "Detalles". El punto caliente ya alimenta el estado.
- La gráfica del último minuto de Ahora (ya hay Historial).
- "Abrir al iniciar sesión" del popover y la barra lateral: a Ajustes.
- La pestaña Inteligencia: cuatro tarjetas de explicación y unas curvas que repiten Ajustes.

## Lo único que dejaría arriba

`● Bien — 63°` y debajo "Ventilador medio · lo controla Brisa". Después, el selector de modo. Nada más.
