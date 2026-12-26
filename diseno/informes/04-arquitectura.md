# 04. Arquitectura de la información y navegación

**Veredicto.** Brisa es un mando con tres preguntas (¿está caliente?, ¿quién manda?, ¿qué modo?) montado como un panel de cuatro secciones, con los mismos datos y mandos repetidos. Bastan el popover, una ventana "Ahora" sin barra lateral y la ventana estándar de Ajustes (Cmd+,).

## Hallazgos, por gravedad

### 1. Dos mandos para lo mismo: interruptor "Controlar ventilador" y modo "macOS" (alta)
- Evidencia: ambos acaban en "manda macOS" (`Controller.swift` 104-107, `FanControl.swift` 35 y 126-129). Con el interruptor apagado se puede elegir Potencia y no pasa nada físico: solo cambia a "Propondría" (`Views.swift` 146 y 317). En modo macOS sale "Brisa propondría: Nada: manda macOS".
- Arreglo: un solo selector (Inteligente / Silencio / Potencia / Apagado, o "macOS"). Elegir un modo toma el control; "macOS" lo suelta. Quitar el interruptor y el estado "propondría".

### 2. El popover empieza por la configuración (alta)
- Evidencia: `menubar.png`: primero interruptor, frase de estado y "Abrir al iniciar sesión"; la temperatura va segunda y el porqué, al final. Hay dos rpm casi iguales (4360 y "Pide: 4351").
- Arreglo: 1) temperatura con una palabra de estado ("66°, normal"); 2) los modos; 3) una línea de porqué; 4) "Abrir Brisa". "Abrir al iniciar sesión" va a Ajustes. "Pide" desaparece.

### 3. "Inteligencia" es un folleto, no una sección (alta)
- Evidencia: cuatro tarjetas de texto fijo (`Views.swift` 207-212), una gráfica de tres curvas y una barra de aprendizaje; no hay nada que hacer en ella. Lo último, "Aprende tu Mac 19 %", queda fuera de la primera pantalla.
- Arreglo: eliminar la sección. Las curvas pasan a Ajustes, junto a sus deslizadores. El progreso, a una línea bajo "Usar lo aprendido". La protección de 95°, a una nota al pie.

### 4. "Historial" no merece sección propia (media)
- Evidencia: `historial.png` son dos gráficas sin conclusión y con la línea rota; "Ahora" ya tiene otra gráfica de temperatura. Un tramo de un solo punto no se ve con `LineMark` (`Views.swift` 395-398).
- Arreglo: en "Ahora", una sola gráfica con selector "1 min / 1 h / 24 h". Las rpm históricas, fuera.

### 5. Mandos globales repetidos en todas las pantallas (media)
- Evidencia: selector de modo en la barra superior (`Views.swift` 62) e interruptor, estado y arranque al pie de la lateral (38-40), en las cuatro secciones y otra vez en el popover. La lateral ocupa 220 pt para cuatro enlaces.
- Arreglo: sin lateral. Selector de modo solo en "Ahora" y en el popover.

### 6. "Ahora" no tiene un primer dato (media)
- Evidencia: `ahora.png`: 4070 rpm, "pide 3744", 63°, 80° (punto caliente), 54°, 34°, una frase y tres procesos compiten. El ventilador gigante domina y la explicación queda abajo.
- Arreglo: arriba, una frase de estado con los grados; debajo, el modo; debajo, la gráfica. Procesos: solo el primero, y solo si hay calor. Punto caliente, gráfica y batería, tras "Más detalles".

### 7. Ajustes mezcla preferencias y mantenimiento (media)
- Evidencia: seis deslizadores abiertos (`ajustes.png`); "Probar aviso", "Olvidar lo aprendido" y "Reinstalar componente" al mismo nivel. "Olvidar" borra sin confirmar (`Views.swift` 440, `Monitor.swift` 123-127).
- Arreglo: General (arranque, avisos) y Avanzado (curva de un modo cada vez, olvidar con confirmación, reinstalar). "Instalar" solo aparece cuando falta el componente.

## Errores y textos falsos (comprobados en código)
- "A 95° en cualquier punto, máximo aire" no se cumple en modo macOS (`Controller.swift` 104-108 sale antes de la emergencia) ni con el control apagado. Añadir "cuando Brisa controla".
- En batería, "Inteligente" puede estar aplicando Silencio o Potencia (`Monitor.swift` 97-104), pero selector, color y curva resaltada siguen mostrando Inteligente (`Views.swift` 235).
- "La uso... en modo Inteligente" se muestra aunque "Usar lo aprendido" esté desmarcado (`Views.swift` 262-263 frente a `Monitor.swift` 205).
- "Abrir al iniciar sesión" no se puede marcar sin el componente instalado (`Views.swift` 348-354).

## Qué quitaría
- Secciones "Inteligencia" e "Historial" y la barra lateral.
- El interruptor "Controlar ventilador" (lo sustituye el modo macOS).
- "Brisa pide / propondría" y las rpm históricas.
- Función "En batería, el modo Inteligente usa": sustituye un modo por otro sin avisar. Descartarla.
- Botón "Probar aviso": mostrar la prueba una vez al activar los avisos.
- Candidato a descartar: el historial de 24 h entero, si no se consulta.

## Lo único que dejaría arriba
**"66°. Todo normal." y el selector de modo.** Si algo falla (95°, Brisa soltó el control, falta el componente), esa misma línea lo dice y ofrece el botón para resolverlo.

## Mapa propuesto
- Barra de menús: grados.
- Popover: estado, 4 modos, porqué en una línea, Abrir / Salir.
- Ventana: estado, modos, una gráfica con rango, "Más detalles".
- Ajustes (Cmd+,): General y Avanzado.
