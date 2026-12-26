# Brisa: plan de rediseño

Revisión de 20 críticos de interfaz sobre las capturas y el código (no manejaron la app: está controlando el ventilador real).
Maquetas: https://claude.ai/artifact/32n5To4ecU5oBkULtZzVkq

## Diagnóstico

La app enseña datos y no responde a la pregunta del usuario: **¿está bien mi Mac y tengo que hacer algo?**

- Ningún estado en palabras. Lo más grande es un ventilador y las rpm.
- Dos velocidades a la vez (4070 rpm y «Brisa pide 3744»).
- Dos mandos para lo mismo: interruptor «Controlar ventilador» y modo «macOS».
- Cuatro secciones para lo que cabe en una.
- El popover empieza por ajustes, no por el estado.

## Jerarquía propuesta

1. **Estado** con color y palabra: Todo bien / Caliente / Muy caliente.
2. **Temperatura** en grande (una sola).
3. **Quién y cómo**: «Ventilador suave», o «Lo controla macOS».
4. **Acción**: selector Auto · Silencio · Potencia · macOS.
5. **Solo si pasa algo**: causa del calor o fallo con su botón.
6. **Detalles** (plegado): punto caliente, rpm, proceso, máximo de la última hora.

Umbrales del estado (independientes del modo, con histéresis):

| Estado | Entra | Sale |
|---|---|---|
| Caliente | media suavizada ≥ 75° o punto ≥ 85° | < 70° y < 80° |
| Muy caliente | punto ≥ 95° | < 88° |

## Qué descartar

| Función | Decisión | Motivo |
|---|---|---|
| Sección Inteligencia | Eliminar | Texto fijo sin ninguna acción |
| Sección Historial y barra lateral | Eliminar; queda «máximo última hora» | No responde a ninguna pregunta |
| Interruptor «Controlar ventilador» | Eliminar; lo sustituye el modo macOS | Duplicado |
| «Brisa pide / propondría» | Eliminar | Contradice las rpm reales |
| Regla de batería | Eliminar (queda «igual que enchufado») | Cambia el modo sin que se vea |
| «Probar aviso» | Eliminar | Herramienta de desarrollo |
| Aspas grandes, anillo, malla de fondo, tinte por modo | Eliminar | Adorno que compite con el estado |
| Minigráfica, GPU, batería, barras de procesos | Fuera de la vista principal | Secundario |
| Deslizadores de curvas | A Ajustes › Avanzado, solo el modo activo | De experto |
| Aprendizaje térmico | Mantener escondido y medir si mejora algo | Dudoso, pero ya está hecho |

## Fases

### Fase 0: textos y comportamientos falsos (primero, sin rediseñar)

- [x] Sin control, los motivos dicen que Brisa actúa («Subo», «Máximo aire»). `Style.swift:31-46`
- [x] «Potencia: Máximo aire» es falso: es una curva de 42° a 75°. `Style.swift:17`
- [x] En batería puede aplicarse Silencio o Potencia mientras se marca «Inteligente». `Monitor.swift:97-104`
- [x] Instalar con el control apagado deja «Instalando…» fijo; el fallo solo se ve en Ajustes. `FanControl.swift:76-78`
- [x] «La uso» sale aunque «Usar lo aprendido» esté desmarcado. `Views.swift:262-263`
- [x] «A 95°, máximo aire» no aclara que solo vale cuando Brisa controla. `Views.swift:211`
- [x] «Olvidar lo aprendido» borra sin confirmar. `Views.swift:440`
- [x] Silencio puede pedir más aire que Inteligente en llamada a partir de unos 76° de media. `Controller.swift:139-146`

### Fase 1: popover

- [x] Estado calculado en `BrisaCore`, con pruebas.
- [x] Popover nuevo: estado, temperatura, ventilador en palabras, selector.
- [x] Modo macOS = control apagado; elegir otro modo lo activa.
- [x] Aviso condicional: causa del calor, fallo o instalación.
- [x] Icono de alerta en la barra de menús si hace mucho calor o se pierde el control.

### Fase 2: una sola ventana y Ajustes

- [x] Ventana sin barra lateral, con «Detalles» plegado.
- [x] Escena `Settings` estándar (⌘,): General y Avanzado.
- [x] Borrar `BrainView`, `HistoryView`, `FanView` y `Backdrop`.

### Fase 3: repaso

- [ ] Contraste y VoiceOver: se usan colores y controles del sistema, pero no se ha medido ni probado con VoiceOver.
- [x] Modo claro.
- [ ] Probar en uso real: probados caliente, muy caliente y macOS. Faltan sin componente, Macs Fan Control abierto, batería y llamada.

## Informes

En [`informes/`](informes/): 01 primer vistazo · 02 jerarquía · 03 barra de menús · 04 arquitectura · 05 recorte · 06 textos · 07 novato · 08 con prisa · 09 avanzado · 10 inteligencia · 11 historial · 12 ajustes · 13 estado y control · 14 primer uso y errores · 15 accesibilidad · 16 HIG · 17 estética · 18 gráficos · 19 semáforo · 20 abogado del diablo. Las capturas están en [`capturas/`](capturas/).
