# Las láminas de la ficha del App Store

Son siete, de enero de 2027: cada una es una captura de la app con su frase, y las órbitas de Focus siguen de una a la siguiente. En [`laminas/`](laminas/) están en chico, para verlas aquí. Las que se suben son PNG de 1206 × 2622 px (el iPhone de 6,3″, que es lo que pide App Store Connect), sin canal alfa.

| Lámina | Frase | Qué muestra |
|---|---|---|
| `01-hoy` | Tu día, claro y en orden | Hoy: lo próximo, lo importante y lo que viene. |
| `02-conversacion` | Dilo como te salga | Tres cosas en una frase, cada una con su día y su hora, por aplicar. |
| `03-turnos` | Una foto y tus turnos quedan agendados | Los turnos de una persona, y encima la foto de la tabla de donde salieron. |
| `04-agenda` | Tu semana, de un vistazo | Agenda. |
| `05-encargos` | Pídele que averigüe por ti | Un encargo resuelto, con sus opciones, sus precios y de dónde salieron. |
| `06-ayudas` | Mucho más que una agenda | Las ayudas de la pestaña Focus. |
| `07-oscuro` | Claro de día, oscuro de noche | Hoy, en modo oscuro. |

Todo lo que se ve es inventado: sin cuenta, sin llamadas a la IA y sin datos de nadie. Con `--store-pictures` la app no pinta la insignia «QA · datos locales», aunque use las banderas de ejemplo.

## Cómo se hacen

Lo toma una prueba (`Capturas.swift`) y lo arma un programa chico (`ficha.swift`, con las frases en `lista.json`). La prueba no es parte del proyecto: se suma en una copia.

```sh
UDID=<un iPhone 16 o 17 de `xcrun simctl list devices available`, en español>
COPIA=$(mktemp -d)
rsync -a --exclude build --exclude xcuserdata ios-native/ "$COPIA/ios/"
sed 1d docs/focus-2/app-store/Capturas.swift >> "$COPIA/ios/FocusUITests/LookUITests.swift"
(cd "$COPIA/ios" && xcodebuild -project Focus.xcodeproj -scheme Focus -destination "id=$UDID" -derivedDataPath "$COPIA/dd" build-for-testing)
docs/focus-2/app-store/capturas.sh "$UDID" "$COPIA/dd" "$COPIA/ficha"
open "$COPIA/ficha/laminas"
```

`capturas.sh` deja el simulador a las 9:41, con la batería llena y el reloj de 24 horas, y al final lo devuelve como estaba. `seed-demo-data.mjs` escribe el día de ejemplo en el almacenamiento aislado de las pruebas: el próximo martes, para que siempre sea un día de trabajo cualquiera.

- La de los turnos no usa otro día: los nombres para contestar con un toque salen solo si lo que preguntó Focus es de hoy.
- El tamaño de las láminas se puede cambiar: `ficha` recibe el ancho y el alto al final.
- Una lámina puede llevar una foto suelta encima del teléfono: `loose`, en `lista.json`, dice de qué captura sale, qué trozo, dónde va y cuánto se gira.
- App Store Connect ordena las láminas según se suben: se suben de la 01 a la 07.

[`screenshots-6.9/`](screenshots-6.9/) tiene las cinco capturas anteriores, de la build 51. Ya no se usan.
