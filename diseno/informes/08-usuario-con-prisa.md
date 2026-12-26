# 08 · Persona en videollamada con el Mac sonando

**Veredicto.** Llegar al botón cuesta 2 clics (icono y "Silencio"), pero el botón no garantiza menos ruido y en caliente puede dar más que "Inteligente". Después no hay ninguna señal de "hecho": el ventilador baja poco a poco y la app no dice cuánto falta ni si va a callarse.

## Recorrido real
1. Clic en los grados de la barra. Lo primero que sale es el interruptor y "Abrir al iniciar sesión" (menubar.png).
2. Saltar ese bloque y las cifras, y pulsar "Silencio" (tercer bloque).
3. Leer "4360", "Pide: 4351 rpm" y una frase sobre temperatura. Nada dice "silenciado".
4. Esperar. A 100 rpm/s (`Controller.swift:61`), pasar de 4360 a unas 1400 rpm tarda cerca de 30 s.

## Hallazgos por gravedad

**1. ALTA. "Silencio" puede hacer más ruido que no tocar nada.**
La rebaja por micrófono solo existe en Inteligente (`Controller.swift:144-145`, `smart && ...`). Cálculo con las curvas de fábrica, sin carga alta ni aprendizaje: a 80° de media en llamada, Inteligente pide 43 % y Silencio 50 %; el cruce está hacia 76°. Quien pulsa "Silencio" pierde la detección de llamada.
Arreglo: Silencio nunca debe pedir más que Inteligente en la misma situación (tomar el mínimo de ambos) y aplicar siempre la rebaja de llamada.

**2. ALTA. No hay confirmación de que ha funcionado.**
"Pide" muestra el paso de la rampa, no el destino (`Controller.swift:156-159`), así que es casi igual a la velocidad actual (4351 frente a 4360). La frase sigue hablando de calor, e incluso puede decir "Me adelanto antes de que llegue el pico" (`Style.swift:37`) justo tras pedir silencio.
Arreglo: un único estado grande: "Bajando el ruido · unos 30 s" y luego "Silencio conseguido". Si no puede bajar: "No puedo bajar más: hace demasiado calor".

**3. ALTA. Sin control activo, los botones parecen funcionar y no hacen nada.**
Las cuatro tarjetas no se desactivan y se resaltan igual (`Views.swift:298-314`); solo cambia "Pide" por "Propondría" (`Views.swift:317`).
Arreglo: con el control apagado o sin instalar, sustituir los modos por un aviso y un botón "Activar".

**4. MEDIA. El popover empieza por lo que menos prisa tiene.**
Orden actual: interruptor, texto de estado, arranque, cifras, modos, explicación (`Views.swift:291-320`). El interruptor azul de arriba invita además a apagarlo "para que calle", lo que solo devuelve el mando a macOS.
Arreglo: arriba el estado de ruido y un botón "Silencio". Control y arranque, a Ajustes; en el popover solo si el control está apagado.

**5. MEDIA. Silencio es permanente y la barra no lo refleja.**
El modo se guarda (`Monitor.swift:53-54`) y el icono es siempre el mismo con los grados (`BrisaApp.swift:27, 41-45`). Tras la llamada se queda en Silencio sin que se note, y para comprobarlo hay que reabrir el popover.
Arreglo: "Silencio 1 h" que vuelve solo a Inteligente, con icono distinto mientras dure.

## Errores de comportamiento y textos falsos
- "Silencio · Menos ruido" (`Style.swift:16`): no siempre es cierto (hallazgo 1).
- "Potencia · Máximo aire" (`Style.swift:17`): falso; es una curva de 42° a 75° (`Controller.swift:11`), a 50° pide cerca del 24 %.
- "Menos ruido con el micrófono en uso y de noche" (`Views.swift:209`): omite que solo ocurre en Inteligente y con el punto más caliente por debajo de 85° (`Controller.swift:144`). La captura ya marca 80°.
- En batería con la regla "Silencio" o "Potencia", sigue marcado "Inteligente" pero se aplica el otro modo y se pierde la detección de llamada (`Monitor.swift:97-104`, `Controller.swift:118`).
- Cargando con batería a más de 38°, Inteligente fuerza al menos un 35 % aunque haya llamada (`Controller.swift:148-151`).

## Qué quitaría (del popover)
- "Abrir al iniciar sesión" y el texto "Brisa controla el ventilador." cuando todo va bien.
- "Pide: N rpm" y la cifra de rpm sin unidad: cambiarlas por "Ruidoso / Se oye / En silencio".
- El modo "macOS" como cuarta tarjeta: duplica apagar "Controlar ventilador". Dejar solo una de las dos vías.
- "Salir" como botón destacado: a un menú secundario.
- Los subtítulos de los modos, una vez que los nombres se entiendan solos.

## Lo único que dejaría arriba
Una línea de estado, "Se oye bastante · Procesador 66°", y debajo un botón ancho **"Silencio 1 h"** que al pulsarlo pase a "Bajando, unos 30 s" y termine en "En silencio". La protección a 95° sigue mandando y, si salta, lo dice en esa misma línea.
