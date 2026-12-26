# 10 · La pantalla Inteligencia

**Veredicto:** no debe existir como sección: es un folleto de la app con una gráfica técnica y una barra de progreso, sin nada que hacer. Lo poco útil (curvas y estado del aprendizaje) va a Ajustes, junto a los mandos que lo cambian.

## Valor de cada bloque

| Bloque | Valor para el usuario | Decisión |
|---|---|---|
| Se anticipa | Ninguno: "Por qué" ya lo dice cuando ocurre (`Style.swift:37`) | Eliminar |
| Entiende el momento | Bajo: ya salen los motivos de micrófono, noche y batería (`Style.swift:39-41`) | Eliminar |
| Cambia con suavidad | Nulo: "600 rpm por segundo" es un dato de ingeniería | Eliminar |
| Protecciones | Real, da confianza | Una línea en Ajustes |
| Curvas de cada modo | Solo al ajustar los deslizadores | Mover a Ajustes, plegada |
| Aprende tu Mac | Dudoso: no hay nada que hacer ni forma de ver si mejora | Una línea bajo su casilla |

## Hallazgos, por gravedad

1. **Alta · La sección entera no responde a ninguna pregunta.** Cuatro textos fijos (`Views.swift:207-212`) ocupan casi toda la primera pantalla, con media tarjeta vacía (`height: 130`, línea 223); ninguno cambia ni se puede tocar (inteligencia_arriba.png). Arreglo: quitar `.brain` y `BrainView`; la barra lateral queda en tres entradas.
2. **Alta · La protección promete más de lo que hace.** "A 95° en cualquier punto, máximo aire": en modo macOS se sale antes de la emergencia (`Controller.swift:104-116`), y solo se miran los sensores del procesador, no gráfica ni batería (`Sensors.swift:50-59`). Arreglo: "Si Brisa controla y el procesador llega a 95°, máximo aire".
3. **Alta · La gráfica no explica lo que hace el ventilador.** Cruza "ahora 64°" con una curva ideal, pero la orden usa además temperatura suavizada, anticipación, carga, aprendizaje, micrófono, noche, batería y rampa (`Controller.swift:97-158`). El usuario leerá un % que no es el real. Arreglo: fuera de la pantalla principal; en Ajustes, solo la curva del modo que se edita, sin línea "ahora" y con el título "Curva base".
4. **Media · Pide leer una gráfica técnica.** Tres líneas, dos ejes, "%", "Temperatura media (°C)" y leyenda (inteligencia_abajo.png). Además, "0 %" es la velocidad mínima, no parado (`Controller.swift:153`). Arreglo: rotular el eje "mínimo" y "máximo" en vez de 0-100.
5. **Media · El aprendizaje es opaco y está al fondo.** "19 %" mezcla dos requisitos y no dice cuál falta (`ThermalModel.swift:38-40`); la casilla y "Olvidar" viven en otra pantalla (`Views.swift:431`, `440`). Arreglo: en Ajustes, bajo "Usar lo aprendido": "Aprendiendo (19 %)" o "Activo". Sin ejemplo de 72° ni explicación.

## ¿Y la función de aprender?
Fuera de la vista, sí. Candidata a descartar: corrige como mucho -15 / +25 % (`Controller.swift:138-139`), no actúa al anticipar y después el micrófono o la noche la recortan. No he visto ninguna medida de que mejore algo. Comparar con y sin ella una semana; si no se nota, borrar modelo, casilla, "Olvidar" y tarjeta.

## Errores y textos falsos (comprobados en código)
- "A 95° en cualquier punto, máximo aire": falso en modo macOS, con el control apagado y para gráfica o batería (hallazgo 2).
- "Sube como máximo 600 rpm por segundo": en emergencia salta directo al máximo (`Controller.swift:113-116`).
- "Menos ruido con el micrófono y de noche. Más aire si la batería...": solo en Inteligente, y lo del ruido solo por debajo de 85° (`Controller.swift:144-151`). La tarjeta no lo dice.
- "La uso... en modo Inteligente": sale aunque "Usar lo aprendido" esté desmarcado (`Views.swift:262-263`, `Monitor.swift:205`) o el control apagado.
- "Mantener 72°" está fijo (`Views.swift:264`); el objetivo real es el punto medio de la curva del usuario (`Controller.swift:135`).
- En batería con regla Silencio o Potencia, la gráfica engrosa "Inteligente" aunque se aplique otra (`Views.swift:235`, `Monitor.swift:97-104`).

## Qué quitaría
- La sección Inteligencia entera y sus cuatro tarjetas.
- El ejemplo "mantener 72°" y el párrafo "Recogiendo datos...".
- La línea "ahora X°" de la gráfica.
- El aprendizaje, si la prueba de una semana no muestra mejora.

## Lo único que dejaría arriba
Nada de esta pantalla. Arriba, en "Ahora", basta la frase de "Por qué" con el motivo real: ahí es donde la inteligencia se demuestra. En Ajustes: "Protección a 95° activa cuando Brisa controla".
