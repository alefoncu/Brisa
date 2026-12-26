# 20 · Abogado del diablo: Brisa mínima

**Veredicto:** Brisa es un mando de cuatro posiciones vestido de panel de instrumentos: cuatro secciones, un popover con cinco bloques y dos controles que hacen casi lo mismo. Se puede quedar en un solo popover sin que el ventilador funcione peor; lo que se pierde es sobre todo curiosidad y ajuste experto.

## Hallazgos, por gravedad

1. **Dos mandos para una sola decisión.** Interruptor "Controlar ventilador" y modo "macOS" significan "Brisa no toca". Con el interruptor apagado sigue marcado "Inteligente" (menubar.png; `Views.swift` 297-315, 349).
   Arreglo: un único selector `Auto · Silencio · Potencia · Apagado`. Apagado es el modo macOS; elegir cualquier otro toma el control.
2. **Con el control apagado, el texto afirma que actúa.** `Reason.text` dice "Máximo aire hasta bajar de 88°", "Bajo el ruido" o "Me adelanto" aunque encima ponga "Propondría" (`Style.swift` 36-40, `Views.swift` 317-318).
   Arreglo: apagado = una frase fija, "Manda macOS".
3. **En batería se puede aplicar otro modo sin avisar.** Se marca "Inteligente" y se ejecuta Silencio o Potencia; `effectiveMode` solo lo usa `tick()` (`Monitor.swift` 97-104, 206) y la curva resaltada es la de `mode` (`Views.swift` 235).
   Arreglo: quitar la opción; si se queda, escribir "Auto (Silencio por batería)".
4. **Lo primero del popover es configuración, no estado.** Interruptor, "Brisa controla el ventilador." y "Abrir al iniciar sesión" van antes que la temperatura (menubar.png; `Views.swift` 291).
   Arreglo: temperatura y estado arriba; el arranque, al menú "···".
5. **Dos cifras de rpm casi iguales que compiten.** 4360 frente a "Pide: 4351"; en Ahora, 4070 frente a 3744 (menubar.png, ahora.png). La primera además sin unidad.
   Arreglo: fuera "Pide"; el ventilador en palabras ("flojo / medio / fuerte").
6. **Si Brisa suelta el mando, la barra no cambia.** El icono solo muestra grados (`BrisaApp.swift` 41-45) y los avisos vienen apagados (`Monitor.swift` 62, 196).
   Arreglo: icono de alerta y frase roja en el popover; imprescindible en la versión mínima.
7. **Instalar desde el popover falla en silencio.** `installResult` solo se pinta en Ajustes (`Views.swift` 355-361 frente a 445-446).
   Arreglo: mostrarlo en el propio `ControlPanel`.
8. **"Potencia · Máximo aire" es falso.** Es una curva de 42° a 75°; por debajo va al mínimo (`Style.swift` 17, `Controller.swift` 11).
   Arreglo: "Enfría antes".
9. **"Aprende tu Mac" dice "la uso" aunque se haya desactivado.** No mira `usesLearning` (`Views.swift` 262-263 frente a `Monitor.swift` 205).
   Arreglo: desaparece con la sección; si no, condicionar el texto.

## La versión mínima (solo popover, 300 pt)

```
 63°  Normal                          ···
 Ventilador medio · se adelanta al calor
 [ Auto | Silencio | Potencia | Apagado ]
 (solo si hace falta) Lo que más calienta: assistant_service
 (solo si falla) Brisa ha soltado el ventilador. [Reintentar]
```
Menú "···": Abrir al iniciar sesión · Avisarme · Reinstalar componente · Salir.
Sin componente, el selector se sustituye por "Instalar…" y su resultado.

## Qué quitaría y qué se pierde de verdad

| Se quita | Pérdida real |
|---|---|
| Historial | Saber qué pasó sin estar delante. Poca hoy: la línea sale a trozos (historial.png). |
| Inteligencia (4 tarjetas, curvas, progreso) | Casi nada. La confianza la cubre la frase del motivo (p. ej. "micrófono en uso"). |
| Seis deslizadores | **La pérdida seria:** quien afinó curvas pierde el control fino. Restablecer al quitarlos, o quedarían curvas invisibles. |
| Regla de batería | Nada para la mayoría. Fijar `.same` al migrar. |
| "Usar lo aprendido" y "Olvidar" | El botón de escape si aprende mal; la corrección está acotada a 0,25. El aprendizaje sigue. |
| "Probar aviso" | Nada en el uso diario. |
| Ventilador animado, gráfica de 1 min, gráfica y batería en grados | Vistosidad; no cambian ninguna decisión. |
| Lista de 3 procesos con barras | Se conserva la única parte accionable: el primer proceso, y solo cuando hace calor. |

No se pierde: la emergencia a 95°, la anticipación, micrófono y noche, ni la vuelta a macOS: viven en `Controller.swift` y la app, no en las pantallas.

**Si no se quiere ser tan radical:** popover mínimo más una sola ventana "Avanzado" con curvas e historial, sin barra lateral y sin abrirse al lanzar la app.

## Lo único que dejaría arriba

**La temperatura con una palabra ("63° Normal") y, justo debajo, el selector de modo.** Todo lo demás, solo cuando algo va mal.
