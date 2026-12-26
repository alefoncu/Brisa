# Brisa

Control de ventiladores para Mac (probado en MacBook Pro M2, macOS 27).

La app lee sensores y propone una velocidad. Si se instala el componente y se activa
«Controlar ventilador», además la aplica.

- Compilar, probar e instalar la app en `~/Applications`: `./build.sh`
- Instalar el componente: `sudo sh ~/Applications/Brisa.app/Contents/Resources/instalar.sh`
- Quitarlo: `sudo sh ~/Applications/Brisa.app/Contents/Resources/desinstalar.sh`
- Tras cambiar `BrisaHelper` o `FanGuard`, hay que recompilar y volver a instalar.

Brisa recuerda si el control estaba activado y lo recupera al abrirse. «Abrir al iniciar sesión»
se activa desde la propia app.

## Protecciones (en el componente, `Sources/BrisaCore/FanGuard.swift`)

- Sin órdenes durante 5 s (app cerrada, colgada o Mac en reposo): vuelve a macOS.
- A 95 °C manda el máximo, pida lo que pida la app, hasta bajar de 88 °C.
- Si al activarse otro programa ya controla el ventilador, no lo toca. Si se abre Macs Fan Control, suelta.
- Ya con el mando, corrige los cambios de macOS 20 veces por segundo para que el motor no se pare.
- Al pararse, o al arrancar tras un cierre brusco, devuelve el mando.
- Solo acepta conexiones de Brisa firmada por el mismo equipo de desarrollo.

La app (`Sources/CSMC`) solo lee. La escritura (`Sources/CSMCWrite`) se limita a las dos claves
del ventilador y solo la enlaza el componente.
