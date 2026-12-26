# 07. Usuario novato (no sabe qué son las rpm ni cuántos grados son normales)

**Veredicto:** Brisa me enseña muchos números pero nunca me dice si mi Mac está bien o si tengo que hacer algo. Saldría sin saber si 63°, 80° o 4070 son mucho.

## Hallazgos (de más a menos grave)

1. **Falta la respuesta principal: "¿va todo bien?"**
   - Evidencia: `ahora.png` da 63°, 80°, 54°, 34°, 4070 y 3744 sin juicio. El eje 40/70/100 no dice qué es normal (`Views.swift:174`). "Hace algo de calor" con 63° alarma (`Style.swift:43`).
   - Arreglo: arriba, una frase grande con color: "Todo bien", "Trabajando, es normal" o "Muy caliente". Debajo, una línea: "No tienes que hacer nada".

2. **Cifras sin unidad ni traducción.**
   - Evidencia: el popover muestra "Ventilador 4360" sin unidad (`menubar.png`, `Views.swift:294`), y debajo "Pide: 4351 rpm". La ventana muestra "4070 rpm ahora" y "Brisa pide: 3744 rpm".
   - Arreglo: "Ventilador: suave / medio / fuerte" (con % si acaso). Las rpm y lo que "pide" van a un detalle técnico.

3. **Dos temperaturas del procesador que parecen contradecirse.**
   - Evidencia: "Procesador, media 63°" junto a "Punto caliente 80°". La barra y el popover usan la media (`BrisaApp.swift:42`), pero el aviso de 95° usa el punto caliente (`Monitor.swift:141`).
   - Arreglo: un solo número. El punto caliente, la gráfica y la batería, solo en detalle o cuando sean un problema.

4. **Textos falsos o sin sentido.**
   - "Potencia: Máximo aire" (`Style.swift:17`): es una curva de 42° a 75° (`Controller.swift:11`), en frío va al mínimo. Poner "Más aire antes".
   - "A 95° en cualquier punto, máximo aire" (`Views.swift:211`): en modo macOS se sale antes de mirar la emergencia (`Controller.swift:104-115`) y con el control apagado no se manda nada. Añadir "cuando Brisa controla".
   - Con el control apagado o no instalado se sigue leyendo "Ajusto...", "Me adelanto...", "Máximo aire" (`Views.swift:122,318`). Mostrar entonces "Manda macOS".
   - En modo macOS o sin datos sale "Pide: Nada: manda macOS" (`Views.swift:95,317`).
   - "Sube como máximo 600 rpm por segundo" (`Views.swift:210`): en emergencia salta directo al máximo (`Controller.swift:114`).

5. **Demasiados mandos para elegir, y no sé cuál me toca.**
   - Evidencia: 4 modos más el interruptor "Controlar ventilador". "macOS" como modo y el interruptor apagado parecen lo mismo. Con modo macOS el interruptor sigue encendido y el texto dice "Ahora manda macOS." (`FanControl.swift:138`).
   - Arreglo: "Automático (recomendado)", "Silencio", "Más frío". "Apagar Brisa" sustituye al modo macOS y al interruptor.

6. **"Lo que más usa el procesador" no me sirve para actuar.**
   - Evidencia: "assistant_service 86 %", "flutter_tester 67 %", "Claude 38 %": suman 191 % y son nombres internos.
   - Arreglo: mostrarlo solo si hace calor, como "Lo que lo calienta: flutter_tester", con nombre de app cuando exista y sin porcentajes.

7. **Ajustes es un panel de ingeniero.**
   - Evidencia: 6 deslizadores en grados (`ajustes.png`), "Reinstalar componente", "Usar lo aprendido". "Olvidar lo aprendido" borra sin confirmar (`Views.swift:440`, `Monitor.swift:123`).
   - Arreglo: arriba solo avisos, arranque y batería. El resto en "Avanzado" plegado, y confirmación al olvidar.

8. **Historial roto a la vista.**
   - Evidencia: `historial.png` tiene líneas cortadas sin explicación y yo creería que la app falla. Dos gráficas en rpm y °C sin conclusión. El corte es intencionado (`Views.swift:394`).
   - Arreglo: una frase ("Hoy no se ha recalentado") y una sola gráfica, con las pausas sombreadas como "Mac en reposo".

9. **Inteligencia es un folleto.**
   - Evidencia: cuatro párrafos, curvas con "Ventilador (%)" y una barra "19 %" (`inteligencia_*.png`). No hay nada que hacer en esa pantalla.
   - Arreglo: quitar la sección.

## Qué quitaría
- La sección Inteligencia entera (el aprendizaje queda como una línea en Avanzado).
- El gráfico de curvas.
- "Brisa pide X rpm" en ventana y popover.
- Gráfica y batería como tarjetas fijas.
- Historial como sección principal (pasarlo a "Ver detalle").
- "Probar aviso", "Reinstalar componente" y "Olvidar lo aprendido" de la vista normal.
- "Abrir al iniciar sesión" del popover y de la barra lateral (va a Ajustes).
- Los deslizadores, fuera de la vista normal.

## Lo único que dejaría arriba
1. Estado en palabras y color: "Tu Mac está bien".
2. La temperatura, pequeña, como apoyo: "63°, normal".
3. Una frase de qué hace Brisa: "Ventilador suave. No tienes que hacer nada".
4. Tres botones: Automático / Silencio / Más frío.

El popover es eso y "Abrir Brisa". Todo lo demás, a un clic.
