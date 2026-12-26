# 06 · Redacción y microtextos

**Veredicto:** hay demasiada prosa que repite lo que ya dicen los números, con tres voces mezcladas ("Subo", "Brisa pide", "Se adapta solo"). Lo grave: varios textos afirman cosas que el código no hace.

## Hallazgos por gravedad

### 1. Alta · Textos falsos
| Texto | Qué pasa en el código | Arreglo |
|---|---|---|
| "Subo…", "Me adelanto…", "Bajo el ruido…", "Añado algo de aire" | `Reason.text` (Style.swift:31-46) no mira `control.active`: con el control apagado dice que actúa | Sin control: "Manda macOS" y ocultar el motivo |
| Potencia: "Máximo aire" (Style.swift:17, menubar.png) | Es una curva de 42° a 75° (Controller.swift:11); no va al máximo | "Más aire" |
| "Ya tengo una estimación… y la uso" (Views.swift:263) | No mira `usesLearning`: lo dice aunque la casilla esté desmarcada (Monitor.swift:205) | Desmarcada: "Aprendido, sin usar" |
| "A 95° en cualquier punto, máximo aire" (Views.swift:211) | En modo macOS se suelta antes de mirar la emergencia (Controller.swift:104-116); sin control tampoco actúa | "Si Brisa controla: a 95°, máximo aire" |
| "Llega al máximo" hasta 100° (Views.swift:465) | A 95° en el punto más caliente ya va al máximo; una media de 100° es inalcanzable antes | Tope del deslizador: 95° |
| "mantener 72°" (Views.swift:264-265) | 72 fijo; el objetivo real es (inicio+máximo)/2 (Controller.swift:135) y cambia con los deslizadores | Quitar el ejemplo |

### 2. Alta · Dos cifras y una etiqueta que se contradicen
- "4070 rpm ahora" junto a "Brisa pide: 3744 rpm" (ahora.png); en menubar.png, "4360" y "Pide: 4351". Nadie sabe cuál vale. Arreglo: una cifra, "4070 rpm"; quitar "pide/propondría".
- En modo macOS sale "Brisa propondría: Nada: manda macOS" (Views.swift:96,146), con doble dos puntos y condicional, aunque el interruptor esté encendido. Arreglo: "Manda macOS".
- En batería con la regla Silencio o Potencia sigue marcado "Inteligente" y ningún texto lo dice (Monitor.swift:97-104). Arreglo: "Inteligente · en batería: Silencio".

### 3. Media · Demasiada lectura
| Ahora | Propuesta |
|---|---|
| "Hace algo de calor. Ajusto el aire a la temperatura." | "Algo de calor" |
| "La temperatura está subiendo. Me adelanto antes de que llegue el pico." | "Subiendo" |
| "El procesador está muy cargado. Subo un poco antes…" | "Mucha carga" |
| "El micrófono está en uso. Bajo el ruido mientras…" | "Micrófono en uso: menos ruido" |
| "Es de noche. Priorizo el silencio mientras…" | "Noche: menos ruido" |
| "La batería está templada mientras carga. Añado algo de aire." | "Batería templada" |
| "Todo está fresco. No hace falta más ruido." | "Todo bien" (en Silencio salta hasta con 72° de media) |
| "Hay un punto a 95° o más. Máximo aire hasta bajar de 88°." | "95°: máximo aire" |
| "Ajusto según lo que he aprendido de cómo se enfría tu Mac." | "Según lo aprendido" |
| "No puedo leer los sensores, así que no propondría nada…" | "Sin sensores. Manda macOS" |
| "Brisa controla el ventilador." bajo "Controlar ventilador" | Nada; texto solo si falla |
| "En batería, el modo Inteligente usa" / "Igual que enchufado" | "Inteligente en batería" / "Igual" |
| "Avisarme si hay 95° o Brisa suelta el control" | "Avisar si hay problemas" |
| "Lo que más usa el procesador" | "Qué está calentando" |

### 4. Media · Jerga y ambigüedad
- "SMC" (Views.swift:133) → "No se pueden leer los sensores".
- "componente" (Views.swift:357,441), "no está firmada" (FanControl.swift:54), "Orden no válida" (FanControl.swift:142) → "Instalar control", "Reinstala Brisa", "Algo falló. Manda macOS".
- "Gráfica" bajo una gráfica de línea se lee como "chart" → "GPU". "Punto caliente" → "Máxima"; "Procesador, media" → "Procesador".
- "Aprende tu Mac" suena a orden al usuario → "Aprendizaje".
- "Ventilador (%)" (Views.swift:249): el 0 % es la velocidad mínima, no parado (Controller.swift:153).

### 5. Baja · Coherencia
- "control" y "mando" alternan (FanControl.swift:111 frente a Views.swift:432). Usar "control".
- Voz única: impersonal y corta. Fuera la primera persona.
- "Entiende el momento" no avisa de que es solo en Inteligente y por debajo de 85° (Controller.swift:144).

## Qué quitaría
- Las cuatro tarjetas de marketing de Inteligencia (Views.swift:207-212): 80 palabras sin ninguna acción.
- La tarjeta "Por qué": pasa a ser una línea bajo la temperatura.
- "Último minuto" visible, "rpm ahora" (basta "rpm"), "Probar aviso", el título "Comportamiento".
- La sección Inteligencia entera: el progreso de aprendizaje cabe en Ajustes.

## Lo único que dejaría arriba
**63° · Algo de calor** y debajo el selector de modo. El ventilador (4070 rpm) en pequeño. Aviso solo si algo falla.
