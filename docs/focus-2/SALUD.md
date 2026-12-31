# Sueño y ejercicio con Salud

**Estado:** encendido desde la build 138 (31-12-2026), con el permiso del dueño. Para cada persona parte apagado: lo enciende en Ajustes › Sueño y ejercicio.

## Qué hace

- **Un día más liviano.** Si la persona durmió claramente menos de lo que acostumbra, Focus ofrece pasar a mañana las tareas que pueden esperar, y ese día no le propone metas ni le agenda lo que puede esperar. Es una propuesta, con «Ahora no» y «Deshacer».
- **Los entrenamientos cuentan para las metas.** «Hacer ejercicio 3 veces por semana» suma los que registró el reloj, aunque no estén en la agenda.

Se lee y se calcula en el iPhone (`HealthReader` → `RestedDay`). No se guarda, no se sincroniza y no se envía al asistente ni a OpenAI. Está apagado hasta que la persona lo enciende en Ajustes › Sueño y ejercicio.

**La conversación se le manda al asistente**, así que lo que se escribe ahí nunca dice cuánto durmió ni cuántas veces entrenó según Salud: la propuesta dice «puede esperar a mañana», y el motivo («Dormiste casi cinco horas») se calcula al mostrarlo en la pestaña Focus. Lo mismo con las metas cuando la cuenta incluye algo de Salud (`Goals.Step.usesHealth`). Lo cuida `RestedDayTests`.

## Qué lo enciende

Van juntos: una app que incluye HealthKit sin mostrarlo puede ser rechazada en la revisión.

1. `Focus/Info.plist`: `NSHealthShareUsageDescription`, con para qué se usa. También `NSHealthUpdateUsageDescription`, aunque Focus no escribe nada en Salud: App Store Connect puede rechazar la subida si falta.
2. `Focus/Focus.entitlements`: `com.apple.developer.healthkit`. HealthKit quedó agregado al identificador `me.usefocus.app` al firmar la 138 (`xcodebuild … -allowProvisioningUpdates`, una sola vez).
3. En las dos configuraciones de la app (no en el widget): `SWIFT_ACTIVE_COMPILATION_CONDITIONS = "$(inherited) FOCUS_HEALTH"`.
4. Novedades: `WhatsNew.Feature.rest`, con su ejemplo (`RestScene`) y «Probar», que abre `HealthView`.
5. La política de privacidad (`public/privacidad.html`) y la guía del asistente (`api/_lib/guideAsk.js`, `since: 138`): a la IA no le llega nada de Salud, y así lo dice si le preguntan «¿cuánto dormí?».

**App Store Connect, antes de enviar a revisión:** la descripción tiene que decir que Focus lee de Salud ([el texto](RELEASE.md)). En «Privacidad de la app» no se declara nada: los datos no salen del iPhone, así que no se recopilan.

## Cómo se prueba

`--health-preview=short|usual|empty` pone datos inventados y `--health-on` lo enciende. Pruebas: `RestedDayTests` y `HealthUITests`. El 31-12-2026 se probó con la app Salud de verdad en el simulador de iOS 26: el permiso, dos semanas de noches anotadas a la vez por el reloj y el iPhone, dos entrenamientos y la propuesta de un día más liviano. Falta un iPhone con sueño y entrenamientos propios.
