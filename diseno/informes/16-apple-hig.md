# 16 · Human Interface Guidelines de macOS y Liquid Glass

**Veredicto:** Brisa usa controles nativos, pero los coloca como una app web de panel: cristal en todo el contenido, ajustes dentro de la barra lateral y el interruptor principal escondido abajo. Una ventana de una sola vista, una escena de Ajustes y un popover corto cumplirían las guías y quitarían casi todo el ruido.

## Hallazgos, por gravedad

### 1. No hay escena de Ajustes ni menús (alta)
- Evidencia: `BrisaApp.swift:7-12` solo declara `Window`, sin `Settings` ni `.commands`. «Ajustes» es una sección lateral (`Views.swift:6,51`). Cmd+, no abre nada y los modos no tienen menú ni atajo.
- Arreglo: `Settings { SettingsView() }` con `Form` y `.formStyle(.grouped)`, en dos pestañas (General y Curvas). Añadir `CommandMenu("Modo")` con Cmd+1 a Cmd+4 y el control del ventilador.

### 2. Liquid Glass en la capa de contenido y cristal sobre cristal (alta)
- Evidencia: `Style.swift:55-58` aplica `.glassEffect` a toda tarjeta; `Views.swift:157` al ventilador; `menubar.png` apila cinco bloques de cristal dentro de un popover que ya es cristal. Las guías reservan el cristal para navegación y controles.
- Arreglo: tarjetas de contenido con `GroupBox` o relleno `.quaternary`, o sin caja. En el popover, ninguna tarjeta: separadores y espacio. Quitar `Backdrop` (`Style.swift:62-79`) si el fondo solo existe para que el cristal refracte.

### 3. El interruptor principal está al pie de la barra lateral (alta)
- Evidencia: `Views.swift:38-40`, `ahora.png`. Las guías piden no poner acciones ni información críticas al pie de una barra lateral. Al ocultarla desaparecen el interruptor, el estado e «Instalar…». Además se mezcla con «Abrir al iniciar sesión», que es una preferencia.
- Arreglo: estado y control arriba del contenido (o en la barra de herramientas); «Abrir al iniciar sesión» a Ajustes.

### 4. «Olvidar lo aprendido» borra sin confirmar (media)
- Evidencia: `Views.swift:440` y `Monitor.swift:123-127`: un clic elimina el modelo. Está junto a «Reinstalar componente», con el mismo aspecto.
- Arreglo: `role: .destructive` con `confirmationDialog`; mover ambos a una zona «Avanzado».

### 5. El popover hace de segunda ventana (media)
- Evidencia: `menubar.png`, `Views.swift:284-331`: título vacío, preferencia de arranque, dos cifras, rejilla 2x2 propia, explicación y dos botones. La ventana usa otro control para lo mismo (`ModePicker`, `Views.swift:80-90`). «Pide: 4351» repite «4360».
- Arreglo: grados y rpm, estado en una línea, `Picker` segmentado igual que en la ventana y, abajo, «Abrir Brisa», «Ajustes…» y «Salir».

### 6. La barra lateral no se justifica (media)
- Evidencia: cuatro destinos, de los que dos no son navegación de contenido (Inteligencia es un folleto, `Views.swift:207-212`; Ajustes es preferencias).
- Arreglo: una sola vista «Ahora», con el historial debajo o en segundo segmento. Sin `NavigationSplitView`.

### 7. Jerarquía tipográfica invertida (media)
- Evidencia: `ahora.png`: el aspa y «4070 rpm» ocupan la tarjeta mayor; el estado «Brisa controla el ventilador» es un `.caption` gris (`Views.swift:351`). «Por qué» es una tarjeta casi vacía.
- Arreglo: arriba, grados grandes y una frase de estado; rpm secundarias; el porqué como subtítulo de esa frase.

### 8. Deslizadores con escalas distintas (baja)
- Evidencia: `Views.swift:462,465`: rangos 35-80 y 45-100 uno encima del otro; las posiciones no se comparan. Mover uno cambia el otro sin avisar.
- Arreglo: misma escala 35-100 en los dos.

## Errores de comportamiento y textos falsos
- `FanControl.swift:76-78`: si el control está apagado y se instala o reinstala, `status` se queda en «Instalando…» (se ve en `Views.swift:351`) hasta tocar el interruptor.
- `Views.swift:445`: el resultado de instalar solo se muestra en Ajustes; quien pulsa «Instalar…» en el popover o la barra lateral no ve el fallo.
- `Style.swift:17`: Potencia dice «Máximo aire», pero es una curva de 42° a 75° (`Controller.swift:11`).
- `Style.swift:36`: «Hay un punto a 95° o más» sigue mostrándose entre 88° y 95° (`Controller.swift:111-112`).

## Qué quitaría
- La sección Inteligencia entera (las cuatro tarjetas y el gráfico de curvas); «Aprende tu Mac» pasa a una línea en Ajustes.
- «Probar aviso» (basta con probarlo al activar la casilla), la tarjeta «Lo que más usa el procesador» (dejarla solo cuando haya calor) y «Gráfica» y «Batería» de la primera vista.
- El título «Brisa» del popover y la línea «Pide: N rpm».

## Lo único que dejaría arriba
Los grados, una frase de estado («Brisa controla el ventilador · subiendo por calor») y el selector de modo.
