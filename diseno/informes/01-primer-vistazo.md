# 01. Primer vistazo: pantalla Ahora (regla de los 5 segundos)

**Veredicto.** En 5 segundos se entiende que hay un ventilador girando y muchos números, pero no si el Mac está bien ni si hay que hacer algo. La respuesta existe, pero está en letra normal abajo a la izquierda ("Por qué") y en un pie gris de la barra lateral.

## Hallazgos (por gravedad)

### 1. Con el control apagado, "Por qué" afirma que Brisa actúa (ALTA, texto falso)
- Evidencia: `Reason.text` (Style.swift 31-45) no depende de `control.active`: "Me adelanto", "Subo un poco", "Bajo el ruido", "Ajusto el aire". `NowView` lo pinta siempre (Views.swift 122); solo la pastilla cambia a "propondría" (146).
- Arreglo: sin control, una sola frase: "Brisa no está controlando el ventilador. Manda macOS." Con control, el motivo.

### 2. No hay veredicto de estado, ni siquiera en emergencia (ALTA)
- Evidencia: ahora.png muestra 4070, 3744, 63°, 80°, 54° y 34° sin un "bien / caliente". `NowView` no trata `.emergency` de forma especial: a 95° solo cambia la frase de "Por qué". En modo macOS la razón es `.systemMode` y la pantalla no avisa de nada.
- Arreglo: titular arriba, grande: "Todo bien · 63°" / "Trabajando: algo caliente" / "Muy caliente: máximo aire" (naranja o rojo), con la causa en una línea debajo.

### 3. Lo más grande es lo menos comprensible (ALTA)
- Evidencia: el dial y "4070 rpm ahora" ocupan la tarjeta mayor (Views.swift 137-158). El anillo no tiene etiqueta y las rpm no le dicen nada a casi nadie.
- Arreglo: el titular de estado y los grados pasan a ser lo grande. El ventilador queda pequeño: "Ventilador: medio (50 %)"; las rpm, solo como detalle.

### 4. Dos velocidades distintas a la vez (ALTA)
- Evidencia: "4070 rpm ahora" junto a "Brisa pide: 3744 rpm"; parece un fallo. Es normal porque la orden baja 100 rpm/s (Controller.swift 61) y el ventilador tarda en responder.
- Arreglo: quitar "Brisa pide" de Ahora y del popover.

### 5. Con el control activo y modo macOS sale un texto absurdo (MEDIA)
- Evidencia: al soltar, `active = false` (FanControl.swift 137), así que la pastilla dice "Brisa propondría: Nada: manda macOS" (Views.swift 93-97 y 146).
- Arreglo: en modo macOS, sin pastilla; titular "Manda macOS".

### 6. En batería puede aplicarse otro modo sin que se vea (MEDIA)
- Evidencia: `effectiveMode` (Monitor.swift 97-104) usa Silencio o Potencia en batería, pero el selector y el color siguen en "Inteligente".
- Arreglo: junto al motivo, "En batería: usando Silencio".

### 7. La lista de procesos confunde (MEDIA)
- Evidencia: "assistant_service 86 %" bajo "Lo que más usa el procesador". Es el % de un núcleo (Environment.swift 70), no del procesador; puede pasar de 100 y la barra se corta en 100 (Views.swift 195). Ocupa media fila con nombres técnicos.
- Arreglo: ocultarla. Solo si hace calor, una línea: "Lo que más calienta ahora: flutter_tester".

### 8. Dos temperaturas del mismo procesador (MEDIA)
- Evidencia: "Procesador, media 63°" y "Punto caliente 80°". Los 80° asustan y no hay escala que diga que el límite es 95°.
- Arreglo: una sola temperatura arriba; punto caliente, gráfica y batería en "Más detalles".

### 9. Quién manda está casi escondido (MEDIA)
- Evidencia: "Brisa controla el ventilador." es un pie gris en la esquina inferior (Views.swift 351). Además hay dos formas de no intervenir: el interruptor y el modo "macOS".
- Arreglo: el estado de control va en el titular. A futuro, una sola forma de devolver el mando.

### 10. Modos sin explicación y gráfica sobredimensionada (BAJA)
- Evidencia: el selector (Views.swift 80-89) no muestra los `hint` que sí tiene el popover. La gráfica de 1 minuto (164-176) ocupa un cuarto de la pantalla y ya existe Historial.
- Arreglo: el hint del modo elegido bajo el titular; gráfica fuera o en miniatura sin ejes.

## Qué quitaría de Ahora
- "Brisa pide / propondría: N rpm".
- La gráfica del último minuto (queda Historial).
- Punto caliente, Gráfica y Batería (a "Más detalles").
- La lista de procesos permanente (solo cuando hace calor).
- "Abrir al iniciar sesión" de la barra lateral (a Ajustes).

## Lo único que dejaría arriba
1. Estado en una frase con color: "Todo bien" / "Caliente".
2. La temperatura, grande.
3. Una línea de causa: quién manda y por qué ("Brisa sube el aire porque el Mac trabaja mucho").
4. Los modos, con su explicación corta.
