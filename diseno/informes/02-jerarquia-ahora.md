# 02 · Jerarquía visual de la pantalla Ahora

**Veredicto.** La pantalla enseña datos pero no responde "¿va todo bien?": el ojo salta entre un ventilador decorativo, dos cifras gigantes y cinco tarjetas sin un orden claro. La única frase que lo explica ("Por qué") es texto pequeño abajo a la izquierda.

Orden de lectura hoy (ahora.png): dial (casi 1/3 del ancho) → 63° / 4070 → gráfica → tres temperaturas → Por qué → procesos.

## Hallazgos (por gravedad)

1. **No hay conclusión arriba.** El estado solo está en "Por qué", en `body`, al final (`Views.swift:119-125`). "Hace algo de calor" no dice si hay que hacer algo.
   Arreglo: titular de 28 pt arriba con estado y acción: "Todo normal. No tienes que hacer nada."
2. **El texto afirma que Brisa actúa aunque no controle.** `Views.swift:122` pinta `reason.text` sin mirar `control.active`; los motivos dicen "Ajusto", "Subo", "Bajo el ruido" (`Style.swift:37-44`). Con el interruptor apagado es falso; "Máximo aire hasta bajar de 88°" también.
   Arreglo: sin control, "Manda macOS" como estado y motivos en condicional.
3. **Dos rpm que se contradicen.** "4070 rpm ahora" y, debajo y destacada, "Brisa pide: 3744 rpm" (`Views.swift:143-149`). La diferencia es normal (baja a 100 rpm/s, `Controller.swift:61`), pero parece un fallo.
   Arreglo: quitar la píldora. En macOS o sin mando evitar además "Brisa propondría: Nada: manda macOS" (`Views.swift:96,146`).
4. **Dos protagonistas.** Temperatura a 52 pt y rpm a 44 pt, ambas en negrita (`Views.swift:143,163`); el dial de 210 pt gana a las dos.
   Arreglo: una sola cifra grande (temperatura); ventilador en una línea de 17 pt ("Ventilador medio · 4.070 rpm").
5. **Cuatro temperaturas.** Media 63°, punto caliente 80°, gráfica 54°, batería 34° (`Views.swift:111-115`). 63 frente a 80 confunde y no hay referencia de qué es mucho.
   Arreglo: solo la media con una palabra ("Normal / Caliente / Muy caliente"). Punto caliente solo cuando dispare el aviso (≥95°); GPU y batería, fuera.
6. **Procesos sin utilidad clara.** "assistant_service", "flutter_tester" y barras al mismo nivel que "Por qué". Son % de un núcleo (`Environment.swift:68`) y la barra se corta en 100 (`Views.swift:195`): 340 % y 100 % se ven igual.
   Arreglo: mostrarlo solo si hace calor, como una frase: "Lo que más calienta: flutter_tester".
7. **La gráfica de un minuto ocupa mucho y dice poco.** Eje 30-105 (`Views.swift:172`): línea casi plana y media caja vacía; Historial ya existe.
   Arreglo: minigráfica de 40 pt sin ejes, o quitarla.
8. **"Potencia: Máximo aire" es falso** (`Style.swift:17`; se ve en menubar.png). Es una curva de 42° a 75° (`Controller.swift:11`). Arreglo: "Más aire, antes".
9. **Controles del mismo peso repartidos.** Modo arriba a la derecha, interruptor abajo a la izquierda, "Abrir al iniciar sesión" siempre visible (`Views.swift:39,353,62`).
   Arreglo: "Abrir al iniciar sesión" a Ajustes; interruptor junto al estado.

## Wireframe propuesto

```
┌──────────┬──────────────────────────────────────────────────────┐
│ Ahora    │  Ahora            [Inteligente|Silencio|Potencia|macOS]
│ Historial│                                                      │
│ Intelig. │     ● Todo normal                          (28 pt)   │
│ Ajustes  │     No tienes que hacer nada.              (15 pt)   │
│          │                                                      │
│          │     63°                                    (72 pt)   │
│          │     Procesador · normal   ▁▂▂▃▂▂▃▂  último minuto   │
│          │                                                      │
│          │     ✻ Ventilador medio · 4.070 rpm         (17 pt)   │
│          │     Ajusto el aire a la temperatura.       (13 pt)   │
│          │                                                      │
│          │     Brisa controla el ventilador            [ ON ]   │
│          │                                                      │
│          │     ▸ Detalles  (punto caliente, GPU, batería, apps) │
└──────────┴──────────────────────────────────────────────────────┘

Con calor:      ● Muy caliente · Ventilador al máximo
                Lo que más calienta: flutter_tester
Sin control:    ○ Manda macOS · 63°           [Activar control]
```

## Qué quitaría
- La píldora "Brisa pide" y la tarjeta "Por qué" como tarjeta (pasa a ser el subtítulo).
- Las tres tarjetas pequeñas y la lista de procesos (a "Detalles", cerrado).
- El dial grande: dejar las aspas como icono de 32 pt junto a las rpm.
- Ejes y altura de la gráfica; "Abrir al iniciar sesión" de la barra lateral.

## Lo único que dejaría arriba
El estado en una frase y la temperatura: "Todo normal · 63°".
