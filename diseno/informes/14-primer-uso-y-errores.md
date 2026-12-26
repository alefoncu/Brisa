# 14. Primer uso, instalación, estados vacíos, errores y avisos

**Veredicto:** Brisa está diseñada para cuando todo va bien: en el primer uso y en los fallos no dice claramente qué pasa ni qué hacer. El estado más importante (¿controla Brisa el ventilador?) es un texto gris pequeño, y varios textos son falsos cuando no controla.
Estados leídos en el código (las capturas solo muestran el control activo); no se ha ejecutado nada.

## Hallazgos por gravedad

### Alta
1. **Tras instalar, se queda en «Instalando…».** `install()` pone ese estado (FanControl:77); en un usuario nuevo `wanted` es falso, así que nada lo cambia: el interruptor sale apagado y debajo «Instalando…». Igual al reinstalar con el control apagado, aunque se cancele.
   *Arreglo:* al terminar bien, activar el control (`set(true)`); si falla, volver a «Manda macOS».
2. **Cancelar o fallar la instalación no dice nada.** `installResult` solo se pinta en Ajustes (Views:445); el botón de la barra lateral y del popover (Views:355-360) no muestra ni resultado ni estado.
   *Arreglo:* mostrar el resultado junto al botón, con «Reintentar».
3. **Sin controlar, los textos dicen que actúa.** «Subo un poco…», «Añado algo de aire», «Máximo aire hasta bajar de 88°» (Style:36-41) salen en solo lectura o con el interruptor apagado. La emergencia es el caso peligroso.
   *Arreglo:* sin control, una sola frase: «Brisa no está controlando. Manda macOS.» con el botón «Activar».
4. **Perder el control casi no se ve.** El interruptor se apaga solo y queda una línea gris (Views:351); el icono de la barra no cambia (BrisaApp:41-45) y los avisos vienen apagados (Monitor:62). No hay «Reintentar».
   *Arreglo:* banda arriba en Ahora y popover (qué pasó + un botón), icono de alerta en la barra, y ofrecer los avisos al activar el control.
5. **Mac sin ventilador: texto falso.** «No puedo leer los sensores» (Controller:85-88) aunque las temperaturas se ven. Además se ofrecen Instalar, modos y curvas.
   *Arreglo:* razón propia «Este Mac no tiene ventilador» y ocultar control, modos y curvas.

### Media
6. **Macs Fan Control abierto: el interruptor rebota.** `start()` deja `enabled` falso y `pending` cierto (FanControl:48-51): se activará solo al cerrarlo, no lo avisa y no se puede cancelar desde la interfaz.
   *Arreglo:* interruptor encendido «en espera»: «Se activará al cerrar Macs Fan Control».
7. **Sin sensores estando activo, no hay aviso.** Se manda `releaseFan`, el estado pasa a «Ahora manda macOS.» con el interruptor encendido y no se notifica, pese a «Avisarme si… Brisa suelta el control» (Views:432).
   *Arreglo:* tratarlo como los demás fallos (banda y aviso).
8. **«La uso» aunque no la use.** «Ya tengo una estimación… y la uso» (Views:263) no mira `usesLearning` ni si hay control.
   *Arreglo:* «Aprendido. Activado/desactivado».
9. **El primer paso está escondido.** «Instalar…» está abajo a la izquierda en letra pequeña, mientras los cuatro modos destacan arriba sin efecto real.
   *Arreglo:* en el primer uso, tarjeta única arriba: «Brisa solo está mirando. [Activar control]. macOS pedirá tu contraseña. Puedes quitarlo cuando quieras.»
10. **Errores en jerga y sin salida.** «Orden no válida», «El componente no responde», «Esta copia de Brisa no está firmada», «no puede leer el SMC» (FanControl:54,118,142; Views:133).
    *Arreglo:* «No he podido controlar el ventilador. macOS se encarga. [Reintentar] [Reparar]».
11. **No se puede desinstalar desde la app** (solo `desinstalar.sh` con sudo), pese a haber instalado con un botón.
    *Arreglo:* «Quitar componente» en Ajustes.

### Baja
12. «Abrir al iniciar sesión» no existe en solo lectura (Views:353); su error, además, lo pisa el estado al segundo (FanControl:42).
13. Permiso de avisos denegado: tras reiniciar, la casilla sigue marcada sin advertencia (`notificationStatus` empieza vacío, Monitor:68).
14. «Aún no hay historial» no dice cuánto falta (unos 2 minutos), y los huecos de la gráfica (historial.png) no se explican.
15. «Olvidar lo aprendido» borra sin confirmar y está junto a «Reinstalar componente» (Views:439-443).

## Qué quitaría
- «Probar aviso» (probar solo al marcar la casilla).
- «Reinstalar componente» y «Olvidar lo aprendido» de la vista normal (a «Avanzado»; reparar aparece cuando falla).
- La casilla «Abrir al iniciar sesión» del popover y de la barra lateral (a Ajustes).
- Con modo sin control: «Propondría: X rpm» y el «Por qué» en condicional.

## Lo único que dejaría arriba
Una línea de estado con color, siempre en el mismo sitio, con los grados y como mucho un botón:
- «Brisa controla el ventilador · 63°»
- «Solo mirando · 63° · [Activar control]»
- «No puedo controlarlo, manda macOS · [Reintentar]»
- «Muy caliente: 96° · ventilador al máximo» (la segunda parte solo si de verdad controla)
