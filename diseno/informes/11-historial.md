# 11 · Historial

**Veredicto.** Historial no responde a ninguna pregunta: son dos líneas rotas que no dicen si el Mac ha ido bien, por qué se calentó ni si Brisa sirvió de algo. Eliminar la sección; como mucho, dejar en "Ahora" una línea "Última hora: máximo 80°".

## Hallazgos, por gravedad

### 1. No hay conclusión ni acción (alta)
- Evidencia: `historial.png` son dos gráficas sin resumen, máximo ni marcas. `Minute` (`Monitor.swift:7-13`) solo guarda hora, media, punto caliente y rpm: ni modo, ni quién mandaba, ni proceso causante.
- El punto caliente se guarda (`Monitor.swift:170`) y nunca se enseña. La media por minuto esconde justo los picos que preocupan.
- Arreglo: quitar la sección. Si se conserva algo: "Última hora: máximo X° (21:05)", calculado con `hottest`.

### 2. La línea rota parece una avería (alta)
- Evidencia: `historial.png`, tres huecos de varios minutos entre las 20:50 y las 21:09, justo en el tramo caliente. Ningún texto los explica.
- Código: cualquier parón de más de 5 s tira el minuto a medias (`Monitor.swift:136`) y un salto de 2 min corta la línea (`Views.swift:413`). Cerrar la app también pierde el minuto parcial. La captura no permite saber cuál fue la causa aquí.
- Posible causa sin verificar: sin control activo no hay `beginActivity` (`FanControl.swift:64-66, 135-136`) y App Nap podría retrasar las muestras.
- Arreglo (si se conserva): guardar el minuto con las muestras que haya y sombrear los huecos como "Sin datos".

### 3. El selector 1 / 6 / 24 horas puede no hacer nada visible (media)
- Evidencia: no hay `chartXScale` (`Views.swift:395-401`); el eje se ajusta a los datos que existan. Con una hora guardada, las tres opciones dibujan lo mismo, y "1 hora" con 5 minutos de datos se estira a todo el ancho.
- Arreglo: fijar el dominio a `since...ahora`, o quitar el selector.

### 4. Ejes que no ayudan (media)
- Evidencia: la temperatura arranca en 0 (un tercio inferior vacío) y "Ahora" usa 30-105 (`Views.swift:172`). No hay línea de referencia de "caliente" ni de 95°.
- Las dos gráficas no quedan alineadas: la marca 20:29 cae en x≈867 arriba y x≈861 abajo, por el ancho distinto de las etiquetas. Cuesta relacionar calor y ventilador.
- "7500 rpm" no significa nada para quien no conoce su ventilador.
- Arreglo: una sola gráfica de temperatura, eje 30-105, sin rpm.

### 5. Estados vacíos engañosos (media)
- Con datos antiguos pero ninguno en el periodo elegido (por ejemplo, tras horas de reposo) dice "Aún no hay historial" (`Views.swift:373, 381-383`), aunque "24 horas" sí los tenga.
- Un tramo de un solo punto no se dibuja con `LineMark` (`Views.swift:395-398`): ese dato desaparece y el hueco parece mayor.
- Arreglo: "Sin datos en la última hora"; marcar con punto los tramos sueltos.

### 6. Tarjetas grandes y mandos ajenos (baja)
- Evidencia: dos tarjetas enormes para dos series, y el selector de modo arriba más el panel lateral, que no afectan a lo que se ve.

## Errores de comportamiento y textos falsos
- "Aún no hay historial" es falso si hay datos de hace más de 1 o 6 horas.
- Sin lectura de ventilador se guarda 0 rpm (`Monitor.swift:171`): se dibujaría como ventilador parado.
- "Se guarda un punto por minuto mientras Brisa está abierta" no se cumple si hay parones de más de 5 s (`Monitor.swift:136`).

## ¿Debe existir?
No. "¿Está caliente ahora?" lo responden la barra de menús y "Ahora". "¿Se ha calentado hace poco?" cabe en una línea. El diagnóstico detallado es de Monitor de Actividad u otra herramienta.

Eliminarla no toca el control: el aprendizaje usa su propia ventana (`Monitor.swift:156-162`), no `minutes`.

## Qué quitaría
- La sección `HistoryView` completa y su entrada en la barra lateral.
- La gráfica de rpm y el selector 1 / 6 / 24 horas.
- `history.json` y `record()`, salvo que se quiera la línea del máximo (bastaría guardar la última hora).

## Lo único que dejaría arriba
En "Ahora", bajo los grados: **"Última hora: máximo 80°"**. Nada más.
