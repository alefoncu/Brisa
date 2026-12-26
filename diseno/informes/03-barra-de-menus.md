# 03 · La barra de menús como producto principal

**Veredicto:** hoy el popover es la ventana en miniatura: seis bloques (unos 510 pt) y lo primero que se lee son ajustes, no el estado del Mac. No se resuelve en 2 segundos, y con el control apagado afirma cosas que Brisa no está haciendo.

## Hallazgos (por gravedad)
1. **ERROR, texto falso con el control apagado.** El motivo dice "Me adelanto", "Subo un poco", "Bajo el ruido", "Añado algo de aire" aunque Brisa no mande (`Style.swift` 36-44; `Views.swift` 318 no mira `control.active`). Debajo de "Propondría: …" se lee que ya está actuando.
   Arreglo: sin control, no mostrar motivo; solo "Manda macOS" y el botón "Activar".
2. **ERROR, "Potencia: Máximo aire" es falso.** Es una curva de 42° a 75° (`Controller.swift` 11), no el máximo: a 50° pide cerca del 24 %. (`Style.swift` 17.)
   Arreglo: "Más aire".
3. **ERROR, instalar desde el popover puede fallar en silencio.** Sin componente, `ControlPanel` no muestra `status` ni `installResult` (`Views.swift` 355-361); el resultado solo sale en Ajustes (445).
   Arreglo: mostrar `installResult` bajo el botón "Instalar…".
4. **En batería el popover puede marcar un modo que no se aplica.** Se resalta "Inteligente" aunque la regla de batería aplique Silencio o Potencia (`Monitor.swift` 97-104; `Views.swift` 311).
   Arreglo: una línea "En batería: usando Silencio", solo cuando ocurra.
5. **Jerarquía invertida.** Arriba van el interruptor, su estado y "Abrir al iniciar sesión" (`Views.swift` 291; `menubar.png`). Los grados quedan en segundo lugar y nada dice si van bien o mal.
   Arreglo: primero grados más una palabra (Fresco / Templado / Muy caliente).
6. **Lo mismo dicho varias veces.** Interruptor azul + "Brisa controla el ventilador." + "Pide: 4351 rpm" junto a "Ventilador 4360" (`menubar.png`). En modo macOS: "Ahora manda macOS." + "Nada: manda macOS" + "El ventilador lo controla macOS".
   Arreglo: una sola frase de estado. Quitar "Pide".
7. **Dos controles para lo mismo.** El interruptor apagado y el modo "macOS" dejan el ventilador a macOS; además se puede tener el interruptor encendido con "Ahora manda macOS" (`FanControl.swift` 137-138). Con el interruptor apagado, el modo elegido sigue tintado como si actuara.
   Arreglo: un selector de 4 segmentos; "macOS" es el apagado. Elegir otro modo activa el control (hay que enlazarlo con `setControl(true)`).
8. **La emergencia no salta a la vista.** Salta por el punto más caliente (`Controller.swift` 111), pero popover e icono enseñan solo la media (`Views.swift` 293; `BrisaApp.swift` 42): se puede leer "70°" con "Hay un punto a 95°". El aviso va al final, con el mismo estilo que "Todo está fresco".
   Arreglo: banda roja arriba con el punto caliente, e icono de alerta en la barra.
9. **Los fallos se ven como letra pequeña gris.** "Cierra Macs Fan Control primero." o "El componente no responde" usan el mismo `.caption` secundario que el estado normal (`Views.swift` 351).
   Arreglo: si hay fallo, ocupa la línea principal, en naranja y con una acción.
10. **Peso mal repartido.** Cuatro tarjetas grandes con subtítulo para elegir modo, y "Salir" al mismo nivel que "Abrir Brisa" (`Views.swift` 297-326).
    Arreglo: selector segmentado; "Salir" dentro de un menú "…".

## Wireframe nuevo (320 pt, unos 180 pt de alto)

```
NORMAL
+----------------------------------------+
|  66°  Templado                         |
|  Brisa controla · ventilador 4360 rpm  |
|                                        |
| [ Auto ]  Silencio  Potencia   macOS   |
|                                        |
|  Abrir Brisa                      ...  |  ... = Ajustes, Salir
+----------------------------------------+

MUY CALIENTE                              APAGADO (modo macOS)
+----------------------------------------+  +---------------------------+
| !! 97° en un punto                     |  |  66°  Templado            |
|  Ventilador al máximo                  |  |  Manda macOS              |
|  Lo que más usa: flutter_tester        |  |  Auto Silencio Potencia   |
| [Auto] Silencio Potencia macOS         |  |        [macOS]            |
+----------------------------------------+  +---------------------------+

SIN COMPONENTE:  66° Templado / Solo lectura  [ Activar control… ] + error si falla
FALLO:           66° / (naranja) Cierra Macs Fan Control primero
```
"Ventilador al máximo" solo si Brisa manda; en modo macOS, "Manda macOS". El proceso aparece solo en caliente: es la única explicación que permite hacer algo (ya se calcula, `Monitor.swift` 147-148).
## Qué quitaría del popover
- El título "Brisa".
- "Abrir al iniciar sesión" (a Ajustes: se toca una vez).
- "Pide / Propondría: X rpm" (también la función de "propuesta" en la interfaz).
- El párrafo del motivo en situación normal (queda en la ventana, "Por qué").
- Los subtítulos de los modos (pasan a ayuda al pasar el ratón).
- El interruptor "Controlar ventilador" (lo sustituye el selector).
## Lo único que dejaría arriba
**Los grados y una palabra: "66° Templado".** Debajo, quién manda. Nada más antes del selector.
