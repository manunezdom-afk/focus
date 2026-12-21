# Capturas de iPhone para la ficha de App Store (6,9″)

Capturas de Focus 1.0 (build 51) para App Store Connect, en [`screenshots-6.9/`](screenshots-6.9/). Son PNG de 1320 × 2868 px (iPhone 17 Pro Max, pantalla de 6,9″), planos (sin canal alfa), en español y con datos de ejemplo inventados: sin cuenta, sin llamadas a la IA y sin datos personales. La barra de estado va limpia (09:41, batería llena, cobertura completa). Se tomaron con la compilación Debug; su única marca de QA, la insignia «QA · datos locales», solo sale con las banderas `--*-preview`, que no se usaron.

| Archivo | Qué muestra | Banderas de la app |
|---|---|---|
| `01-hoy.png` | Hoy en claro con un compromiso próximo («Reunión de equipo», 11:30), el pendiente importante y lo que viene después. | `--ui-testing --appearance=light` |
| `02-pendientes.png` | **Falta.** Hay que tocar la pestaña Pendientes (ver «Qué falta»). | n/a |
| `03-agenda-semana.png` | **Falta.** Hay que tocar la pestaña Agenda; su vista inicial ya es la semana. | n/a |
| `04-propuesta.png` | Hoy con una propuesta de Focus pendiente: «Tienes libre de 10:45 a 11:15. ¿Agendo «Enviar la propuesta al cliente» en ese espacio?», con «Agendar a las 10:45» y «Ahora no». La calcula la app en el iPhone, sin IA. | `--ui-testing --hilante-initiative --appearance=light` |
| `05-hoy-oscuro.png` | Los mismos datos de la 01, en modo oscuro. | `--ui-testing --appearance=dark` |

## Qué falta

La app no tiene ninguna bandera para abrir otra pestaña al arrancar, así que Pendientes y Agenda solo se alcanzan tocándolas. Eso lo hace la herramienta de control del simulador, que no tenía el permiso del usuario para este iPhone 17 Pro Max, y no se manejó la pantalla de otra forma. Con los mismos datos de la 01, para completarlas: tocar Pendientes (02; la lista «Completadas» muestra las tres tareas hechas) y tocar Agenda (03).

## Cómo se generaron

Los datos salen de `seed-demo-data.mjs`: escribe 14 eventos y 10 tareas (3 completadas) en el almacenamiento aislado de pruebas que la app usa con `--ui-testing`. Se sembró así, y no con `--home-preview` o `--habit-preview`, porque esas banderas pintan la insignia de QA en Hoy. Por la misma razón no se usó `--reset-fixture`, que borraría lo sembrado. La app se lanzó con `SIMCTL_CHILD_TZ=Etc/GMT+12` (y el script con `TZ=Etc/GMT+12`) para que la hora local de la app fuera de mañana, como las 09:41 de la barra, aunque en el Mac fuera de noche: el saludo, la hora de la propuesta (10:45) y «lo próximo» salen de ese reloj.

```sh
UDID=<iPhone 17 Pro Max de `xcrun simctl list devices available`>
# Idioma, región y reloj de 24 h (una vez); después se reinicia el simulador
xcrun simctl spawn $UDID defaults write "Apple Global Domain" AppleLanguages -array es-CL
xcrun simctl spawn $UDID defaults write "Apple Global Domain" AppleLocale -string es_CL
xcrun simctl spawn $UDID defaults write "Apple Global Domain" AppleICUForce24HourTime -bool true
xcrun simctl shutdown $UDID && xcrun simctl boot $UDID
xcrun simctl status_bar $UDID override --time 9:41 --batteryState charged --batteryLevel 100 --cellularBars 4 --wifiBars 3
# Compilar e instalar
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus -configuration Debug \
  -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath ios-native/build/screenshots build
xcrun simctl install $UDID ios-native/build/screenshots/Build/Products/Debug-iphonesimulator/Focus.app
# Por captura: sembrar, lanzar con las banderas de la tabla y capturar
xcrun simctl terminate $UDID me.usefocus.app
TZ=Etc/GMT+12 node docs/focus-2/app-store/seed-demo-data.mjs $UDID --done=3
SIMCTL_CHILD_TZ=Etc/GMT+12 xcrun simctl launch $UDID me.usefocus.app --ui-testing --appearance=light
xcrun simctl io $UDID screenshot captura.png
```

El simulador guarda sus capturas con canal alfa (todos los píxeles opacos); se quitó sin cambiar ningún color porque App Store Connect pide imágenes planas. Los horarios de las propuestas dependen de la hora real del simulador, así que conviene capturar dentro de la misma media hora.
