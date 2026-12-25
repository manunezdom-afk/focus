# Sueño y ejercicio con Salud

**Estado:** el código está en `main`, apagado. No se compila HealthKit, no aparece en Ajustes y no se anuncia.

## Qué hace

- **Un día más liviano.** Si la persona durmió claramente menos de lo que acostumbra, Focus ofrece pasar a mañana las tareas que pueden esperar, y ese día no le propone metas ni le agenda lo que puede esperar. Es una propuesta, con «Ahora no» y «Deshacer».
- **Los entrenamientos cuentan para las metas.** «Hacer ejercicio 3 veces por semana» suma los que registró el reloj, aunque no estén en la agenda.

Se lee y se calcula en el iPhone (`HealthReader` → `RestedDay`). No se guarda, no se sincroniza y no se envía al asistente ni a OpenAI. Está apagado hasta que la persona lo enciende en Ajustes › Sueño y ejercicio.

**La conversación se le manda al asistente**, así que lo que se escribe ahí nunca dice cuánto durmió ni cuántas veces entrenó según Salud: la propuesta dice «puede esperar a mañana», y el motivo («Dormiste casi cinco horas») se calcula al mostrarlo en la pestaña Focus o al decirlo en voz alta. Lo mismo con las metas cuando la cuenta incluye algo de Salud (`Goals.Step.usesHealth`). Lo cuida `RestedDayTests`.

## Cómo se enciende

Necesita el sí del dueño: agrega un permiso a su cuenta de Apple Developer.

1. `Focus/Info.plist`: `NSHealthShareUsageDescription`, con para qué se usa.
2. `Focus/Focus.entitlements`: `com.apple.developer.healthkit` = `true`. Al firmar, Xcode agrega HealthKit al identificador `me.usefocus.app`.
3. En las dos configuraciones de la app (no en el widget): `SWIFT_ACTIVE_COMPILATION_CONDITIONS = "$(inherited) FOCUS_HEALTH"`.
4. Novedades: la entrada de la build nueva y su pantalla (`HealthView`).
5. La política de privacidad y las respuestas de App Store Connect: se lee en el iPhone y no se recopila.

Hacer los cinco juntos: una app que incluye HealthKit sin mostrarlo puede ser rechazada en la revisión.

## Cómo se prueba

`--health-preview=short|usual|empty` pone datos inventados y `--health-on` lo enciende. Pruebas: `RestedDayTests` y `HealthUITests`. Con datos de verdad hace falta un iPhone.
