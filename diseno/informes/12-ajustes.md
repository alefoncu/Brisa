# 12 · La pantalla Ajustes

**Veredicto:** Ajustes está al revés: abre con seis deslizadores de experto y deja al final lo único que casi cualquiera querría tocar (avisos). Las acciones de mantenimiento, una de ellas destructiva, son botones normales, pegados y sin explicación ni confirmación.

## Hallazgos por gravedad

1. **Alta · "Olvidar lo aprendido" borra sin preguntar.** Botón sin rol destructivo ni confirmación, pegado a "Reinstalar componente" (ajustes.png; `Views.swift:440-443`). `forgetLearning()` sobrescribe `model.json` (`Monitor.swift:123-127`): se pierde al menos una hora de datos si ya había estimación, y en Ajustes no se ve ningún cambio.
   Arreglo: llevarlo a "Avanzado", con `role: .destructive`, confirmación ("Se borrará lo aprendido. Tardará al menos una hora de uso en recuperarse") y texto de "Borrado".
2. **Alta · Un deslizador mueve el otro sin decirlo.** Subir "Empieza" puede empujar "Llega" (`Controller.swift:26`); bajar "Llega" baja "Empieza" (`Views.swift:466`). Cada uno usa además una escala distinta, 35-80 y 45-100 (`Views.swift:462,465`): las posiciones de ajustes.png no se pueden comparar. El cambio se aplica al ventilador real mientras se arrastra (`Monitor.swift:112`).
   Arreglo: un solo control de rango por modo, con una escala, y "de 55° a 90°".
3. **Alta · Seis deslizadores arriba del todo.** Tres tarjetas iguales ocupan más de la mitad de la ventana (ajustes.png; `Views.swift:423-425`). Nada dice cuál es el modo activo y macOS no tiene tarjeta.
   Arreglo: una fila "Curva: De fábrica" plegada (`DisclosureGroup` "Avanzado"), que muestre solo el modo activo, con un "Restablecer" visible solo si se cambió.
4. **Media · Valores por defecto y estado del aviso.** El aviso de 95° y de control soltado viene apagado (`Monitor.swift:62`, `bool` sin valor guardado). Si macOS niega el permiso, la casilla sigue marcada y, tras reabrir, no hay mensaje hasta pulsar "Probar aviso" (`Monitor.swift:68,177-182`).
   Arreglo: ofrecerlo al instalar el componente (ahí pedir el permiso); comprobar el permiso al abrir Ajustes y mostrar "Desactivado por macOS · Abrir Ajustes del Sistema". Quitar "Probar aviso".
5. **Media · "Comportamiento" es un cajón.** Mezcla batería, aprendizaje, avisos y mantenimiento (`Views.swift:426-448`), mientras "Abrir al iniciar sesión", que sí es un ajuste, vive en la barra lateral y el popover (`Views.swift:353`; ajustes.png, menubar.png). "Reinstalar componente" no dice para qué sirve.
   Arreglo: "General" (abrir al iniciar sesión, avisos) y "Avanzado" plegado (curvas, batería, aprendizaje, reparar). "Reparar componente" solo destacado si no responde.

## Qué quitaría
- "Probar aviso".
- La regla de batería (`Views.swift:428`): cambia el comportamiento y la pantalla sigue marcando "Inteligente".
- "Usar lo aprendido": decisión interna; hoy sale marcada con el aprendizaje al 19 % (inteligencia_abajo.png), sin indicar que todavía no hace nada.
- El selector de modos de la barra superior, en esta pantalla: no cambia nada de lo que se ve salvo el fondo, y se confunde con las tres tarjetas del mismo nombre.

## Lo único que dejaría arriba
1. Abrir al iniciar sesión.
2. Avisarme si hay problemas.
3. "Avanzado" (plegado).

## Errores de comportamiento y textos falsos
- **"Llega al máximo 90°" y "Empieza a acelerar 55°" no son literales en Inteligente:** la subida rápida y la carga suman hasta unos 15° ficticios, noche y micrófono recortan el ventilador al 75 % o 60 %, y la batería caliente fuerza al menos un 35 % (`Controller.swift:122-151`). Decir "aproximadamente" o "curva base".
- **Las curvas de Inteligente cambian también el objetivo del aprendizaje** (punto medio, `Controller.swift:135`) sin que se diga; la tarjeta de Inteligencia sigue hablando de 72° fijos (`Views.swift:264`).
- **La curva de "Inteligente" no se usa en batería** si la regla es Silencio o Potencia (`Monitor.swift:97-104`), y su tarjeta no lo avisa.
- **Los modos se pueden cruzar:** Potencia admite 80-100° y Silencio 35-45° (`Views.swift:462-466`), con lo que "Potencia" sopla menos que "Silencio". Limitar rangos por modo o avisar.
