# 09. Usuario avanzado (viene de Macs Fan Control)

**Veredicto:** Brisa no abruma por tener muchos datos, sino por repetirlos y por mezclar manual de instrucciones con estado; los números que un usuario avanzado necesita caben arriba. Lo grave es que algunos textos prometen cosas que el código no hace, y sin confianza en eso vuelvo a Macs Fan Control.

## Hallazgos por gravedad

**1. Alta. "Potencia: Máximo aire" es falso.**
Evidencia: `Style.swift:17`; en `Controller.swift:11` es una curva 42° a 75°, no el máximo.
Arreglo: "Más aire, antes". Ofrecer "Al máximo" como acción temporal (10 min) dentro de Potencia; es lo que más se echa de menos frente a MFC.

**2. Alta. "95° en cualquier punto" solo mira la CPU.**
Evidencia: `Views.swift:211`; `Sensors.swift` calcula `cpuHottest` solo con claves `Tp*`, sin gráfica ni batería.
Arreglo: "en cualquier punto del procesador" (o incluir la gráfica en la protección).

**3. Alta. En batería, "Inteligente" puede ser en realidad Silencio o Potencia y no se ve.**
Evidencia: `Monitor.swift:97-104` cambia `effectiveMode`; selector, color y curva resaltada usan `monitor.mode`.
Arreglo: bajo el modo, "En batería: usando Silencio".

**4. Media. Con el control apagado o esperando, casi no se nota.**
Evidencia: el icono es siempre `wind` más grados (`BrisaApp.swift:27,42`); el aviso viene desactivado (`Monitor.swift:62`). Con MFC abierto el interruptor queda apagado, pero Brisa tomará el mando sola al cerrarlo (`FanControl.swift:48-51,105-108`) sin decirlo. Los modos siguen pulsables sin efecto.
Arreglo: icono distinto cuando manda macOS; texto "Tomaré el mando al cerrar Macs Fan Control", con "Cancelar".

**5. Media. "Aprende tu Mac" dice que usa lo aprendido aunque esté desmarcado.**
Evidencia: `Views.swift:262-263` no consulta `usesLearning`; `Monitor.swift:205` sí.
Arreglo: texto según el interruptor.

**6. Media. El popover gasta la mejor zona en configuración.**
Evidencia: `menubar.png`: interruptor y "Abrir al iniciar sesión" antes que los grados; "4360" sin unidad junto a "Pide: 4351 rpm".
Arreglo: 1) grados y rpm con unidad; 2) modos en una fila; 3) una línea de motivo; 4) interruptor. El arranque, a Ajustes (también fuera de la barra lateral).

**7. Media. El historial omite el dato que más interesa.**
Evidencia: `Minute.hottest` se guarda (`Monitor.swift:170`) y no se dibuja (`Views.swift:385-386`). En `historial.png` la línea sale a trozos justo en la zona caliente (causa no comprobada).
Arreglo: añadir la línea de punto caliente a la gráfica de temperatura; una sola tarjeta con ventilador debajo.

**8. Media. "Inteligencia" es un folleto.**
Evidencia: cuatro tarjetas de texto fijo (`Views.swift:207-212`) antes de las curvas; las curvas están lejos de sus deslizadores (Ajustes).
Arreglo: eliminar la sección. Curva encima de los deslizadores, con un solo modo cada vez; progreso de aprendizaje en una línea en Ajustes.

**9. Baja. "Brisa propondría: Nada: manda macOS" en modo macOS.**
Evidencia: `Views.swift:92-97,146`: en ese modo `active` es falso.
Arreglo: ocultar la cápsula en modo macOS.

## Qué quitaría
- La sección Inteligencia entera (queda la curva, en Ajustes).
- La gráfica de un minuto de Ahora: basta una mini línea; el Historial ya existe.
- La tarjeta "Por qué": una línea bajo las rpm.
- "Batería" en Ahora, salvo cuando caliente al cargar.
- "Probar aviso", "Olvidar lo aprendido" y "Reinstalar componente": a un desplegable "Avanzado".

## Lo que NO se debe recortar
- Rpm reales frente a pedidas (compactas: "4070, bajando a 3744"): así sé si me obedece.
- Media y punto caliente juntos: la media sola (63°) esconde 80°.
- Gráfica (GPU), en pequeño.
- Procesos que más CPU usan: MFC no lo da y responde "¿por qué suena?".
- Los dos deslizadores por modo y "Restablecer".
- El modo macOS, el interruptor y el aviso si Brisa suelta el control.
- Historial de 24 horas.

## Lo que echo de menos (sin ocupar la primera pantalla)
- Máximo temporal y rpm fija (dentro de "Avanzado").
- Elegir qué muestra la barra: grados, rpm o ambos.
- Mínimo y máximo del ventilador en cifras.
- Lista completa de sensores, plegada.
- Poder desactivar los recortes por noche (23 a 8 h) y por micrófono (`Controller.swift:144-147`, `Environment.swift`).

## Lo único que dejaría arriba
**Grados (media y punto caliente), rpm, quién manda y en qué modo.** Debajo, una línea con el motivo y el proceso culpable.
