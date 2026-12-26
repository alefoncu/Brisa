# 15 · Accesibilidad

**Veredicto:** los números grandes se leen bien, pero casi todo lo que les da sentido (unidades, estado, pistas, ejes) es gris pequeño sobre cristal y queda por debajo de 4,5:1. Con VoiceOver la app se oye como datos sueltos y en Ajustes hay controles que no se distinguen entre sí; quitar texto es aquí la mejor mejora de accesibilidad.

Contraste: estimado muestreando los píxeles de las capturas (modo oscuro). El cristal cambia con el fondo, así que los valores son orientativos. No se ha probado en la app, ni en modo claro, ni con «Reducir transparencia» o «Aumentar contraste».

## Hallazgos por gravedad

### 1. Alta · Texto secundario ilegible sobre cristal
- Evidencia: «rpm ahora» 3,0:1, «Punto caliente»/«Batería» 3,0:1, «Último minuto» 2,9:1, «Procesador, media» 3,1:1 (`ahora.png`); «Procesador» y pistas de modo 3,1:1, y «Se adapta solo» en la tarjeta elegida 2,4:1 (`menubar.png`). Views.swift:144, 162, 176, 183, 304, 335.
- A 10 pt (`.caption`) van además el estado «Brisa controla el ventilador», «Abrir al iniciar sesión», las pistas y los títulos de lectura (Views.swift:351-354, 304, 335).
- Arreglo: nada por debajo de `.callout` (12 pt) si hay que leerlo; etiquetas en `.primary` con opacidad ≥ 0,75; bajo el texto de las tarjetas, un velo oscuro o menos tinte de `Backdrop`. Borrar las pistas en vez de agrandarlas.

### 2. Alta · El modo elegido en el popover solo se distingue por color
- Evidencia: Views.swift:311 cambia únicamente el tinte del cristal. En modo macOS el tinte es gris al 50 % sobre tarjetas grises (Style.swift:26), así que la selección casi desaparece. El título blanco sobre el cian queda en 3,9:1.
- Arreglo: marca `checkmark` más borde de 2 pt en la elegida, o el mismo `Picker` segmentado de la ventana.

### 3. Alta · VoiceOver: deslizadores y botones repetidos sin nombre de modo
- Evidencia: tres «Empieza a acelerar», tres «Llega al máximo» y tres «Restablecer» (Views.swift:459, 462-466, 476). El valor se anuncia sin grados.
- Arreglo: `.accessibilityLabel("\(mode.title): empieza a acelerar")`, `.accessibilityValue("\(Int(value)) grados")`, `.accessibilityLabel("Restablecer \(mode.title)")`. Mejor aún, dejar las curvas tras «Avanzado».

### 4. Media · Curvas distinguibles solo por color
- Evidencia: `inteligencia_arriba.png`: tres líneas continuas y leyenda de tres puntos iguales; Silencio e Inteligente son azules cercanos. Views.swift:234-245. El grosor marca el modo activo, pero no identifica los otros.
- Arreglo: eliminar la gráfica; si se queda, rotular cada línea en su extremo y usar trazos distintos.

### 5. Media · Lecturas fragmentadas, sin unidad o sin resumen
- Título y valor son elementos separados (Views.swift:142-145, 162-163, 182-185, 334-337). En el popover «Ventilador 4360» no dice rpm, ni en pantalla ni en voz (Views.swift:294).
- La gráfica del último minuto tiene etiqueta pero ningún valor o tendencia (Views.swift:175). Las barras de procesos no tienen nombre propio y repiten el porcentaje (Views.swift:193-197).
- El porcentaje del anillo solo es visual: la etiqueta dice las rpm, que se repiten justo debajo (Style.swift:99).
- Arreglo: `.accessibilityElement(children: .combine)` por tarjeta; «rpm» en el popover; valor «63 grados, estable» en la gráfica; anillo con `accessibilityValue` en % y cifra oculta duplicada.

### 6. Media · Sin atajos de teclado
- Evidencia: no hay ningún `keyboardShortcut` ni escena `Settings` (BrisaApp.swift:7-12, Views.swift), así que ⌘, no abre Ajustes. Los modos del popover usan `.buttonStyle(.plain)` (Views.swift:310): comprobar que se ve el foco.
- Arreglo: menú «Modo» con ⌘1-⌘4, ⌘, para Ajustes y anillo de foco visible.

### 7. Baja · «Reducir movimiento» solo afecta a las aspas
- Evidencia: Style.swift:95 lo respeta; el muelle con rebote, el desplazamiento entre secciones, el anillo y el fondo no (Views.swift:56, 59, 84, 300; Style.swift:76, 94).
- Arreglo: con `reduceMotion`, animación `nil` o solo fundido.

## Textos falsos (comprobados en el código)
- «Potencia · Máximo aire» (Style.swift:17): es una curva de 42° a 75° (Controller.swift:13); a 64° pide cerca del 67 %. Poner «Más aire».
- Sin controlar el ventilador, «Por qué» sigue diciendo «Subo un poco», «Bajo el ruido», «Me adelanto» (Style.swift:37-40; Views.swift:122, 318), porque el motivo no mira `control.active`.
- «Sube como máximo 600 rpm por segundo» (Views.swift:210): en emergencia salta directo al máximo (Controller.swift:113-115).

## Qué quitaría
- La sección Inteligencia entera (cuatro párrafos y la gráfica de tres colores).
- Las pistas bajo cada modo, «Abrir al iniciar sesión» del popover y de la barra lateral (va a Ajustes).
- Gráfica, Batería y la lista de procesos de la primera vista (a un «Detalles»).

## Lo único que dejaría arriba
Temperatura grande, una frase de estado en texto primario («Fresco · Brisa controla · 4.360 rpm») y el selector de modo con marca visible. Todo en 13 pt o más y leído por VoiceOver como una sola frase.
