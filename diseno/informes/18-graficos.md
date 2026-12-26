# 18 · Visualización de datos

**Veredicto.** Hay demasiados gráficos para una sola pregunta ("¿va bien mi Mac?") y ninguno la contesta: dan forma al ruido, porcentajes sin referencia y colores que cambian de significado. Sobran las curvas, las barras de procesos y la minigráfica; el anillo se queda solo si es pequeño y con escala.

## Hallazgos, por gravedad

### 1. La gráfica de curvas no muestra lo que Brisa hace (alta)
- Evidencia: traza solo la curva base con una línea "ahora" en la media sin filtrar (`Views.swift:231-243`). La orden real usa además media suavizada, pendiente, carga, noche o micrófono, batería, aprendizaje y rampa (`Controller.swift:98-157`). El cruce que se ve a 67° no es lo que se pide.
- En batería con regla Silencio o Potencia engorda "Inteligente", porque mira `monitor.mode` y no `effectiveMode` (`Views.swift:235`, `Monitor.swift:97-104`).
- El "0 %" del eje es la velocidad mínima, no ventilador parado (`Controller.swift:153`).
- Arreglo: quitarla de Inteligencia. Si se quiere, en Ajustes junto a los deslizadores, solo el modo que se edita y con eje "Mínimo / Máximo".

### 2. Historial: líneas rotas y picos escondidos (alta)
- Evidencia: `historial.png` muestra tres huecos sin explicar en el tramo caliente; parece una avería. Un tramo de un solo minuto queda como `LineMark` de un punto y no se dibuja (`Views.swift:395-398, 406-413`).
- Se dibuja la media por minuto; el punto caliente se guarda y nunca se muestra (`Monitor.swift:169-171`), así que un minuto con 95° puede parecer tranquilo.
- Sin `chartXScale`, "1 h / 6 h / 24 h" dibujan lo mismo si hay poco dato (`Views.swift:395-401`).
- Arreglo: quitar la sección y dejar una frase, "Última hora: máximo 84°". Si se conserva: un solo gráfico de máximos, eje de tiempo fijo y huecos rotulados "En reposo o sin datos".

### 3. Barras de procesos: escala falsa (alta)
- Evidencia: el dato es % de **un núcleo** (`Environment.swift:68`) y la barra se corta en 100 (`Views.swift:195`). Un proceso al 100 % y otro al 400 % salen iguales, y una barra casi llena (86 %) parece "casi todo el procesador".
- Nombres como `assistant_service` o `flutter_tester` no dicen nada ni ofrecen acción.
- Arreglo: quitar barras y porcentajes. Solo con carga alta, una línea: "Lo que más trabaja: flutter_tester".

### 4. Minigráfica: ruido con forma de señal (media)
- Evidencia: la media en crudo, segundo a segundo (`Monitor.swift:137`), dibuja sierra entre 55 y 70 (`ahora.png`). El propio control la considera ruido (`Controller.swift:97`).
- El área arranca en 30, no en cero (`Views.swift:166, 172`): la altura rellena no representa la magnitud. Casi la mitad superior queda vacía y los ejes 40/70/100 no llevan "°".
- Arreglo: quitarla. Poner el número con una palabra ("63° · normal") y, como mucho, una flecha de tendencia.

### 5. Anillo: sin escala y compitiendo con dos cifras (media)
- Evidencia: el arco es la fracción entre mínimo y máximo (`Views.swift:140`), sin rotular ninguno; a velocidad mínima queda casi vacío (2 %) aunque el ventilador gire (`Style.swift:91`).
- Ocupa la tarjeta mayor (`ahora.png`) y debajo conviven "4070 rpm ahora" y "Brisa pide 3744". La diferencia es normal por la rampa de bajada (`Controller.swift:157`), pero parece que no obedece.
- Arreglo: anillo o aspas pequeños, con "Suave / Medio / Fuerte" y las rpm en secundario. "Brisa pide" solo en un detalle.

### 6. El color no significa nada estable (media)
- Evidencia: en Ahora la temperatura toma el color del modo (`Views.swift:167-169, 195`); en Historial la temperatura es naranja y el ventilador cian (`Views.swift:385-386`); en Curvas naranja es Potencia y cian Inteligente (`Views.swift:245`).
- Ni 63° ni 95° cambian de color.
- Arreglo: color solo para estado térmico (neutro, ámbar, rojo); el modo se marca en su selector.

## Qué quitaría
1. Gráfica "Curvas de cada modo".
2. Sección Historial (dos gráficas y selector).
3. Barras y porcentajes de procesos.
4. Minigráfica del último minuto.
5. Barra de progreso del aprendizaje (`Views.swift:271`): basta "Aprendiendo".

## Lo único que dejaría arriba
- Estado en una palabra con color y la temperatura: **"Todo bien · 63°"**.
- Debajo, una línea: "Ventilador medio · porque hace algo de calor".
- El selector de modo. Ningún gráfico.

Nota: el punto caliente (80°) es el que dispara la emergencia a 95° (`Controller.swift:111`), pero se ve en pequeño (`Views.swift:112`); la palabra de estado debe tenerlo en cuenta, no solo la media.
