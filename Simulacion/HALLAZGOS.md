# Brisa · Hallazgos de la simulación y plan de acción

27 de diciembre de 2026. Código simulado: `148ad2a` más los cambios de esa mañana, sin commit.

## Qué se hizo

- 120 Macs ficticios, 5 años, diez tipos de usuario, con el código real de `BrisaCore`. Tres casos: Brisa, Brisa sin aprendizaje y solo macOS.
- Seis agentes buscaron fallos (reglas, seguridad, aprendizaje, personas, app, simulador) y otros seis intentaron desmentirlos.
- De 52 hallazgos, 48 se confirmaron y 4 quedaron dudosos. Varios se repiten; abajo están agrupados.

**Cuánto fiarse.** La física está ajustada con muy pocas lecturas de un solo Mac y la curva de macOS es inventada. La app, el componente y la ventana no se simulan: su bucle está copiado a mano. Los fallos de abajo se han comprobado en el código; las cifras de temperaturas y frecuencias son solo orientativas.

## Cifras

<!-- CIFRAS -->
Tanda repetida con los dos errores del simulador corregidos (batería al 3 % alternando y los tres casos viviendo vidas distintas). Código **antes** del plan de acción. 1,6 millones de horas encendidas por caso.

| | Brisa | Brisa sin aprender | Solo macOS |
|---|---|---|---|
| Temperatura media del chip | 61,3° | 61,1° | 67,7° |
| Tiempo por encima de 95° | 6,7 % | 6,7 % | 20,5 % |
| Tiempo frenado por calor | 0,86 % | 0,86 % | 3,56 % |
| Ventilador, media | 2920 rpm | 2956 rpm | 1603 rpm |
| Cambios de sentido por hora | **8,45** | 3,57 | 1,86 |

- El aprendizaje no mejoraba las temperaturas y multiplicaba por 2,4 los cambios de velocidad.
- Brisa frente a macOS: un tercio del tiempo por encima de 95° y una cuarta parte del frenado, a cambio de más ruido.
- Los avisos de atascada a apps legítimas fueron unas siete veces los acertados. La frecuencia depende de las actividades inventadas.

## Estado del plan (27 de diciembre)

| Hallazgo | Estado |
|---|---|
| A1–A4 reposo y aprendizaje | Corregidos. Además, la rebaja aprendida ya no depende de la pendiente (causaba la mayor parte de la oscilación que quedaba) |
| B1–B9 fiabilidad y avisos | Corregidos. En B8 se cambió el texto de la casilla, sin añadir otra |
| C1 ruido en llamada y de noche | Sin cambiar: tolerar más calor es decisión tuya |
| C2–C8 coherencia | Corregidos |
| D1–D5 aprendizaje a largo plazo | Corregidos de forma sencilla: caducidad por tramo y más memoria, no dos memorias |
| E1 instalador como administrador | **Pendiente**: hay que reescribir la instalación y no se puede probar sin tu contraseña |
| E2 otros programas de ventiladores | **Pendiente**: ceder el mando puede reabrir los parones del motor; hay que probarlo en el Mac |
| E3 lectura perdida, E4 ventilador atascado | Corregidos |

Falta que reinstales el componente (la app te lo pide) y comprobar en uso real reposo, videollamada, noche y avisos.

## Antes y después del plan

Mismos 120 Macs y 5 años, caso «con Brisa».

| | Antes | Después |
|---|---|---|
| Cambios de sentido del ventilador por hora | 8,45 | 4,74 (sin aprender: 3,57) |
| Avisos de «muy caliente» por hora encendida | 0,83 | 0,15 |
| Avisos de atascada a apps legítimas | 591.000 | 493.000 |
| Temperatura media, tiempo sobre 95° y frenado | 61,3° · 6,7 % · 0,86 % | 61,4° · 6,7 % · 0,86 % |

- El aprendizaje **sigue sin ganarse el sitio** en la simulación: no mejora temperaturas, baja la media solo 53 rpm y añade cambios de velocidad. Decidir con el registro real; si tampoco aporta, quitarlo.
- Los avisos a apps legítimas bajan poco: en la simulación hay muchas copias y tareas de fondo de más de 15 minutos que se siguen avisando.

## Reglas que se pisan o se bloquean

| Choque | Qué pasa | Ref. |
|---|---|---|
| Aprendizaje contra anticipación | Al calentarse se descarta lo aprendido y el ventilador frena | A4 |
| Aprendizaje contra la curva | Pide aire cuando sobra, porque no extrapola por debajo de lo visto | A2 |
| Aprendizaje contra sus propios umbrales | Escalones en `start` y en el objetivo: el ventilador sube y baja sin parar | A3 |
| Potencia contra la regla de rendimiento | Con aviso de calor de macOS, Potencia puede dar menos aire que Auto | B6 |
| Silencio de noche y llamada contra punto caliente | La rebaja de ruido casi desaparece cerca de 89° | C1 |
| Palabra «Muy caliente» contra emergencia | Una salta con 1 s a 95°, la otra exige 3 s | B3 |
| Cambio de modo contra espera de 10 s | El cambio no se nota hasta pasado un rato | C3 |
| Motivo contra rampa | El texto dice «menos ruido» con el ventilador a tope | C2 |
| App legítima contra app atascada | La más antigua tapa a las demás | B5 |

En régimen estable **no** se vio que más calor pida menos aire, que Silencio pida más que Auto, ni que con menos batería haya más aire.

## Hallazgos

### A · Lo primero (afectan a todos los días)

| Id | Gravedad | Hallazgo | Dónde | Arreglo |
|---|---|---|---|---|
| A1 | Alta | La app no se entera de que el Mac ha dormido: al despertar actúa con datos de antes (ventilador alto 1–2 min, aviso de atascada antes de tiempo). El simulador lo ocultaba. Lo vieron cuatro agentes. | `Monitor.swift` (`now = systemUptime`) | Reloj que cuente el reposo, como el componente, o reiniciar al despertar |
| A2 | Alta | Lo aprendido pide hasta ~1500 rpm de más cuando con el mínimo ya bastaba | `ThermalModel.fanNeeded` | Si basta con lo mínimo observado, la corrección nunca suma |
| A3 | Alta | Con carga constante, el ventilador oscila por culpa de lo aprendido (1272–2772 rpm) | `Controller`, bloque «Aprendido» | Corrección continua, sin escalones; prueba en lazo cerrado |
| A4 | Media | Mientras se calienta, se ignora lo aprendido y el ventilador frena | `Controller` (`reason != .anticipating`) | Al anticipar, conservar la corrección positiva |

A2–A4 aún no pasan en tu Mac: el modelo real todavía no está listo.

### B · Fiabilidad y avisos

| Id | Gravedad | Hallazgo | Dónde | Arreglo |
|---|---|---|---|---|
| B1 | Media | Un fallo de un instante deja el control apagado hasta que pulsas Reintentar (falla hacia macOS) | `FanControl` | Reintentar solo, con espera creciente |
| B2 | Media | El componente con permisos instalado es el antiguo y nada lo avisa. No protege menos | `FanControl`, `build.sh` | Reinstalar desde Ajustes; añadir comprobación de versión |
| B3 | Media | «Muy caliente» salta con un pico de 1 s y el aviso se repite cada 10 min | `Heat`, `Monitor` | Misma confirmación que la emergencia; un aviso por episodio |
| B4 | Media | El aviso de atascada salta con juegos, renders, videollamadas y copias, y te manda cerrarlos | `Runaway`, `Monitor.watch` | No avisar de la app en primer plano ni con micro; texto neutro |
| B5 | Media | Una app legítima que lleva más tiempo tapa a la atascada | `Runaway.update` | Devolver todas y avisar de la primera no avisada |
| B6 | Media | Potencia puede dar menos aire que Auto si macOS avisa de calor | `Controller` (`demanding`) | El suelo del 65 % también en Potencia |
| B7 | Baja | El aviso de atascada puede señalar procesos del sistema | `Runaway.ignored` | Ignorar lo de `/System` y `/usr/libexec` |
| B8 | Baja | La casilla de avisos no menciona el de atascada, y se da por avisada aunque estén apagados | `Monitor`, `SettingsView` | Casilla aparte; marcar solo si se envía |
| B9 | Baja | La llamada solo se detecta con el micrófono predeterminado | `Environment` | Mirar todas las entradas |

### C · Coherencia e interfaz (lo visual, antes maqueta en Claude Design)

| Id | Gravedad | Hallazgo | Dónde | Arreglo |
|---|---|---|---|---|
| C1 | Media | En llamada y de noche, Auto apenas baja el ruido si el chip ronda los 89°. Es deliberado: **decides tú** | `Controller` (peso del contexto) | Desplazar el desvanecido a 92–98°, o dejarlo |
| C2 | Baja | El motivo en pantalla contradice lo que se oye | `Controller`, `Style` | Motivo propio para «bajando poco a poco» |
| C3 | Baja | Cambiar de modo tarda en notarse (10 s y luego lento) | `Controller` | Saltar la espera al cambiar de modo |
| C4 | Media | «Lo provoca X» acusa a la primera de la lista aunque casi no gaste | `Views` (`Notice`) | Solo si gasta una parte clara y no es del sistema |
| C5 | Media | Al cerrar el panel de la barra, su contenido sigue trabajando | `BrisaApp.toggle` | Soltar el contenido al cerrarse |
| C6 | Baja | «Máximo» de la gráfica usa otra medida que la línea | `Views.HourChart` | Rotular «punto más caliente» |
| C7 | Baja | La temperatura de la cabecera y la del detalle no coinciden | `Sensors` (Tp frente a Tp+Te) | Mismos sensores |
| C8 | Baja | El escáner reinicia sus animaciones cada 2 s con el chip caliente | `Scanner` | Redondear el color |

### D · Aprendizaje a largo plazo

| Id | Gravedad | Hallazgo | Arreglo |
|---|---|---|---|
| D1 | Media | Tramos que no se visitan guardan datos de hace años y se mezclan con los nuevos | Fecha por tramo y peso que decae |
| D2 | Media | El «ambiente» sale de la carcasa templada, sube muy despacio y se hereda sin fecha | Caducar el valor; actualizar en reposo; no aprender si es dudoso |
| D3 | Baja | La memoria real es de una hora de uso: una tarde en la cama reescribe el modelo | Memoria lenta y memoria rápida |
| D4 | Baja | Aprende con el Mac aún calentándose, cargando o frenado | Ventana más larga y esas exclusiones |
| D5 | Baja | `model.json` sin versión ni validación | Versión, comprobación y copia |

### E · Protecciones y pulido

| Id | Gravedad | Hallazgo | Arreglo |
|---|---|---|---|
| E1 | Baja | El instalador se ejecuta como administrador desde un fichero que cualquier programa tuyo puede cambiar | Verificar la firma concreta sobre una copia en carpeta de root |
| E2 | Baja | Con otro programa de ventiladores que no sea Macs Fan Control, Brisa lo pisa | Ceder ante objetivos ajenos repetidos |
| E3 | Baja | Una lectura perdida borra la emergencia | Conservarla unos segundos |
| E4 | Baja | Un ventilador atascado no se detecta | Avisar si las rpm no siguen a la orden |

### Dudosos (no tocar sin más pruebas)

- La regla de batería templada pasa por encima de noche y llamada: parece deliberado.
- El componente no reintenta si arranca sin sensores: no se ha visto ocurrir.
- La curva aprendida sale torcida: en buena parte era cosa del simulador.
- Un pico de 4 s deja el ventilador a tope media hora: con lazo cerrado dura segundos.

## Plan de acción

| Fase | Qué | Cómo se comprueba |
|---|---|---|
| 1 | A1 reloj y reposo | Prueba con salto de reposo |
| 2 | A2, A3, A4 (juntos: es el mismo bloque) | Lazo cerrado sin oscilar; repetir la tanda con y sin aprendizaje |
| 3 | B1, B2, B3 | Pruebas de fallo pasajero y de pico; reinstalar el componente (pide tu contraseña) |
| 4 | B4, B5, B7, B8 | Pruebas con juego, videollamada y app atascada a la vez |
| 5 | B6, C3, C2, y tu decisión sobre C1 | Matriz de modos: Potencia nunca menos que Auto |
| 6 | C4–C8 | Maqueta primero para lo visual |
| 7 | D y E | Si tras unos días de registro el aprendizaje no mejora nada, quitarlo |

## Repetir la simulación

```sh
sh Simulacion/simular.sh /tmp/brisa-sim --macs 120 --days 1825 --out /tmp/brisa-sim/resultados
```
