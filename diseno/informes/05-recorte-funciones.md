# 05 · Auditoría de funciones: mantener, esconder, eliminar

**Veredicto:** Brisa es un interruptor con cuatro modos envuelto en cuatro pantallas, más de diez cifras y un folleto sobre sí misma. Con una ventana de una sola pantalla y unos Ajustes cortos se pueden quitar unas 400 líneas (unas 250 si se conserva el aprendizaje), sin contar la animación, y casi nada de utilidad.

## Hallazgos por gravedad

1. **Alta · Textos que no son ciertos** (lista al final). Arreglar antes de recortar.
2. **Alta · Dos cifras de rpm que compiten.** "4070 rpm ahora" y "Brisa pide: 3744 rpm" (ahora.png); 4360 y 4351 (menubar.png). Arreglo: una sola, la real, o mejor una frase ("Ventilador medio").
3. **Alta · Dos controles para lo mismo.** Interruptor "Controlar ventilador" y modo "macOS" (`Views.swift:349`, `Controller.swift:104`). Arreglo: elegir macOS suelta el control y elegir otro modo lo activa; el interruptor desaparece (queda "Instalar…" si falta el componente).
4. **Alta · "Inteligencia" es un folleto.** Cuatro tarjetas de texto fijo, una gráfica de curvas y una barra de 19 % (inteligencia_*.png). No hay nada que hacer en ella. Arreglo: eliminar la sección.
5. **Media · El popover pide leer demasiado.** Cinco bloques; "Abrir al iniciar sesión" ocupa la parte de arriba (`Views.swift:291`, `353`). Arreglo: grados, una frase de estado y cuatro modos sin subtítulo.
6. **Media · Historial no responde a nada.** Líneas rotas y eje desde 0 (historial.png); no dice si algo va mal ni ofrece acción.
7. **Media · Ajustes pone lo experto primero.** Seis deslizadores antes de "Avisarme" (ajustes.png, `Views.swift:423`).

## Función por función

Líneas aproximadas, contadas sobre el código actual, sin tests salvo indicación.

| Función | Decisión | Ahorro |
|---|---|---|
| Modos Inteligente, Silencio, Potencia, macOS | Mantener | 0 |
| Protección 95°, suelta de control, instalar componente | Mantener | 0 |
| Anticipación, carga, micrófono, noche, batería caliente | Mantener, invisible | 0 |
| Aviso de 95° o control soltado | Mantener, en Ajustes | 0 |
| Abrir al iniciar sesión | Esconder en Ajustes | 0 |
| "Por qué" | Mantener como una línea, sin tarjeta propia | ~5 |
| Procesos que más usan la CPU | Esconder: una línea y solo si hace calor | ~10 (~50 si se elimina) |
| Gráfica del último minuto | Eliminar | ~18 |
| Punto caliente, gráfica, batería | Eliminar de la vista (el control los sigue usando) | ~15 |
| Sección Inteligencia: 4 tarjetas y gráfica de curvas | Eliminar | ~55 |
| Sección Historial y `history.json` | Eliminar | ~75 |
| Aprendizaje (`ThermalModel`, tarjeta, casilla, "Olvidar") | Eliminar, salvo que se demuestre que mejora algo | ~150 (+~60 de tests) |
| Deslizadores de curvas | Esconder en "Avanzado"; eliminar si nadie los usa | 0 (~50) |
| Regla "En batería usa…" | Eliminar | ~30 |
| "Probar aviso" | Eliminar; mostrar solo el error de permiso | ~17 |
| "Reinstalar componente" | Esconder en "Avanzado" | 0 |
| Barra lateral (queda una pantalla y Ajustes) | Eliminar | ~35 |
| Ventilador animado (`Style.swift:81-191`) | Opcional, es decoración; como mínimo, mucho más pequeño | 0 (~110) |

Sobre el aprendizaje: su corrección está acotada a -15 / +25 % (`Controller.swift:138-139`), necesita una hora de datos (19 % en la captura) y el usuario no puede saber si acierta. No he medido su beneficio.

## Qué quitaría primero
Inteligencia, Historial, regla de batería, "Probar aviso" y las tres temperaturas pequeñas. Son unas 190 líneas sin tocar el control del ventilador.

## Lo único que dejaría arriba
1. Los grados, grandes.
2. Una frase: "Todo bien · Brisa controla el ventilador" (o qué pasa y qué hacer).
3. Los cuatro modos.

Debajo, y solo si hace calor: "Lo causa: assistant_service".

## Errores de comportamiento y textos falsos

- **"Potencia · Máximo aire"** (`Style.swift:17`): es una curva de 42° a 75° (`Controller.swift:11`); por debajo de 75° de media normalmente no va al máximo. Poner "Más aire".
- **Modo macOS:** el popover puede leer "Propondría: Nada: manda macOS", porque `active` queda en falso (`FanControl.swift:137`, `Views.swift:317`).
- **Sin controlar**, los motivos siguen en primera persona: "Bajo el ruido", "Máximo aire hasta bajar de 88°" (`Style.swift:36-39`), aunque Brisa no hace nada.
- **"La uso… en modo Inteligente"** se muestra aunque "Usar lo aprendido" esté desmarcado (`Views.swift:262-263`, `Monitor.swift:205`).
- **En batería** con regla Silencio o Potencia se sigue marcando "Inteligente" y nada lo avisa (`Monitor.swift:97-104`).
- **"Mantener 72°"** está fijo (`Views.swift:264`); el objetivo real es el punto medio de la curva, que el usuario puede cambiar (`Controller.swift:135`).
