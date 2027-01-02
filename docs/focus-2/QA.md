# Validación de Focus 2.0

Fecha: 2026-09-07. La evidencia corresponde al código local hasta `93563cc`, sobre `fc09049`, en `focus-os-dev`. No se desplegaron APIs, políticas ni migraciones, y no se publicaron builds.

## Resultados

| Verificación | Resultado y alcance |
|---|---|
| Backend | 248/248 pruebas Node. Incluye contratos, acciones inválidas, errores de proveedores, presupuestos, concurrencia de contadores y eliminación de cuenta simulada. |
| Lógica iOS | 42/42 XCTest en iPhone 17, iOS 26.4.1: 15 datos/sync, 19 ejecución de Nova y 8 ciclo de dictado. |
| Interfaz iPhone 17 | 7 recorridos aprobados entre las ejecuciones `ui-3` y `ui-4`. Captura e historial compartido; onboarding vacío; validación de correo y modo local; eventos; tareas; teclado/Ajustes; eliminación persistente. |
| Interfaz iPhone SE 3 | Los mismos 7 recorridos aprobados entre `small-ui-2` y `login-final`. El primer entorno se reinició al quedar detenido en instalación antes de ejecutar tests. |
| Revisión manual | Computer Use: onboarding, tarea manual, navegación, teclado, modo oscuro, Dynamic Type accessibility-large, rechazo real de voz y notificaciones, persistencia del aviso al relanzar. |
| Web | `npm run build` correcto. El frontend web conserva su recorrido existente. |
| Release iPhone | Compilación sin firma de distribución verificada. No equivale a un archivo firmado, validación de App Store ni prueba en hardware. |

Los primeros recorridos UI detectaron selectores de prueba que resolvían un contenedor de toolbar o buscaban texto donde iOS expone un botón. Se corrigieron los selectores tras comprobar la jerarquía de accesibilidad y el guardado real. La prueba de correo inválido ahora comprueba su error inline al enviar, que es el comportamiento del formulario.

Las pruebas de Nova también detectaron dos errores de producto corregidos: una frase hipotética creaba un elemento y una cita médica sin hora perdía su seguimiento. Las pruebas de datos verifican fallos de disco con rollback, reinicio offline, cambios durante una subida, respuestas de otra sesión, campos nulos y fechas civiles en Chile/Nueva Zelanda. Recuperar los mismos datos en cuentas distintas genera identificadores propios y conserva sus relaciones.

En el SE el teclado ocultaba el botón de acceso y el error quedaba fuera de vista: se redujo el encabezado y el envío cierra el teclado para mostrar la validación. El recorrido corregido pasa. Tras denegar notificaciones, un aviso persistente explica que no llegarán alertas y ofrece Ajustes; se verificó que conserva la navegación y permanece tras reinicio. La pantalla de dictado se abre completa para mostrar la recuperación sin recortar el mensaje en el SE. El snapshot final de lógica vuelve a aprobar 42/42 en `final-check`; los últimos cambios de presentación pasan build Debug/Release y revisión visual.

## Reproducir

```sh
npm run test:unit
npm run build
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus \
  -destination 'platform=iOS Simulator,name=Focus 2.0 QA' \
  -parallel-testing-enabled NO test
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

Los argumentos `--ui-testing`, `--reset-fixture` y `--onboarding` solo funcionan en Debug. Los tests usan datos sintéticos y almacenamiento temporal; el reset de fixture requiere explícitamente `--ui-testing`. No hay códigos OTP fijos ni bypass de autenticación en Release.

Primera entrada (build 48): `--onboarding` abre la bienvenida de cuatro pantallas como alguien que llega por primera vez y, al terminarla, deja activa la lista «Primeros pasos» de Hoy. `--first-steps` muestra esa lista sin pasar por la bienvenida (como alguien sin cuenta) y `--first-steps=account` la muestra como a alguien con cuenta; es solo presentación y no crea ninguna sesión. Sin esas banderas, `--ui-testing` deja la lista apagada para que el resto de las pruebas vea Hoy como siempre.

Widgets (build 49): `--widget-preview` abre, en lugar de la app, una galería con todos los tamaños de los widgets Hoy y Pendientes y los de la pantalla de bloqueo, dibujados con las mismas vistas que usa la extensión y con datos de ejemplo. `--widget-preview=now` muestra una actividad en curso, un pendiente atrasado y otro recién marcado; `--widget-preview=empty`, el día sin nada; `--widget-preview=real`, lo que la app dejó de verdad en el grupo de aplicaciones. La galería solo existe en Debug y no sustituye mirar el widget real: la extensión (lectura del grupo, botón de marcar, enlaces) se comprueba agregando el widget a la pantalla de inicio. Con `--ui-testing` o bajo XCTest la app no escribe en el grupo de aplicaciones, así que las pruebas nunca cambian lo que muestran los widgets.

Costumbres (build 51): `--ui-testing --reset-fixture --habit-preview --hilante-initiative` arranca con tres semanas de dos costumbres de muestra («Entrenar», el día de hoy dos horas más tarde, y «Sacar al perro», mañana a las 7:30), para ver la propuesta en Hoy y la sección «Tus costumbres» de Ajustes sin esperar tres semanas. Con `--first-steps` se ve además el paso del nombre. Solo existe en Debug y solo siembra datos si la agenda de prueba está vacía.

Batería final del asistente (21 de diciembre): 25 peticiones reales escritas para confundirlo. **No llegó al modelo:** OpenAI rechaza la clave local (`401 invalid_api_key`), gasto US$0. Se repite con `node docs/focus-2/qa/assistant-battery-2026-12-21/run.mjs <salida.json>` cuando haya una clave válida en `.env.local`. Sin costo, `node docs/focus-2/qa/assistant-battery-2026-12-21/guardrails.mjs` simula la peor respuesta del modelo en 20 casos: el servidor frena 13. Las peticiones, lo que se espera de cada una y los 7 casos sin freno están en [qa/assistant-battery-2026-12-21.md](qa/assistant-battery-2026-12-21.md).

Se me atrasó todo (build 94): `--home-preview=late` deja un día en que son las 10:00 y lo de las 8:30 sigue sin partir, con una reunión que no se mueve y algo en la noche que ya no alcanza. `LateDayTests` cubre el orden; `LateDayUITests` recorre el botón de Hoy, la hoja, conversarlo y deshacerlo.

Avisos por lugar (build 93): `--place-preview` prueba el recorrido sin GPS ni internet; `--place-preview=ask|denied|approximate` parte sin permiso, con el permiso negado o con la ubicación aproximada. La llegada de verdad se ve en el simulador con `--real-alerts` y sin `--place-preview`: aceptar los permisos, guardar el lugar con «Estoy ahí ahora», cerrar Focus, ir lejos con `xcrun simctl location <simulador> set <lat>,<lon>` y volver de a poco con `printf -- '<lat>,<lon>\n<lat>,<lon>\n' | xcrun simctl location <simulador> start --speed=50 --interval=1 -` (escritas en el comando, las latitudes negativas las toma por opciones). En un iPhone hay que caminar: más de 150 metros afuera y volver.

Lo que se repite (build 92): `RepeatRuleTests` abre Focus una vez por semana durante dos años y revisa que no falte ni sobre un día, también con el cambio de hora de Chile. `RepeatUITests` recorre la hoja, «solo este día / este y los que siguen», el borrado y meses de la Agenda. `node --test tests/repeats.test.js` cubre lo que entiende el servidor. En un iPhone hay que dejar pasar dos días sin abrir Focus y ver que el aviso y la alarma lleguen igual.

Avisos con tarjeta (build 140): `--settings-preview=alerts` abre Ajustes › Avisos, con el ejemplo arriba y «Enviarme uno de prueba», que llega en unos segundos de verdad. Con `--real-alerts` llegan los de la agenda de ejemplo. Lo que se comprobó en el simulador de iOS 26 y conviene saber antes de tocar `DayActivityWidget`:

- En una actividad en vivo avanzan solos los textos de reloj, no un texto con `.components(…)`. «En 9 min» es `SystemFormatStyle.DateOffset` sobre `.currentDate`, con una configuración regional vacía **puesta en el `Text`**: puesta en el formato, el iPhone la cambia por la suya y escribe «minutos».
- Terminada (`end`) ya no se puede volver a dibujar, pero su botón sigue funcionando. Por eso el botón es un `Toggle` con estilo propio: el iPhone trae dibujado el «✓ Hecho» y lo muestra apenas se toca.
- Programar una exige Focus a la vista; con Focus atrás solo se pueden cambiar o terminar. La sexta falla, y ese aviso llega como notificación.
- El primer toque sobre varias tarjetas apiladas solo las separa.
- **iOS no avisa si dejó una tarjeta en blanco**: para la app está «activa» igual. La única forma de saberlo es que lo anote la extensión al dibujarla (`DrawnCards`), ya terminado el dibujo (`DispatchQueue.main.async`): si se cayera al hacerlo, no quedaría anotada. Programarla no la dibuja; la dibuja al llegar, entre 1,4 y 4,5 segundos después, también con otra app delante y con el iPhone bloqueado. Lo que la extensión escribe en el grupo compartido la app lo lee en menos de un segundo.
- La extensión ve y puede quitar los avisos pendientes de la app. Apple no lo dice, así que la app también lo hace: en un iPhone de verdad falta comprobarlo.
- Para reproducir un iPhone que no dibuja tarjetas: borrar `PlugIns/FocusWidgetExtension.appex` de una copia de la app, firmarla de nuevo (`codesign --force --sign - --preserve-metadata=entitlements,identifier`) e instalarla. El 1-01-2027 así no aparecía nada y el respaldo se retiraba igual: el aviso se perdía. Ahora llega como los de siempre unos 10 segundos después de la hora, con otra app delante, bloqueado o con Focus cerrado, uno o cinco a la vez, y una sola vez cada uno. Al volver a instalarla completa y abrir Focus, las tarjetas vuelven solas en un segundo.
- Qué pasó con cada tarjeta queda anotado. En el grupo compartido, `focus.cards.drawn`: la build y su identificador si se dibujó, y «respaldo retirado» si lo quitó la extensión. En la app, `focus.v2.cardsLeftBlank`: las que salieron en blanco, cuándo y con qué iOS. Es lo primero que se mira si alguien cuenta que un aviso llegó dos veces o tarde.
- `--cards-blank` muestra Ajustes › Avisos como queda en ese caso.
- Al llegar una tarjeta, iOS abre Focus atrás unos segundos, aunque la persona lo haya cerrado deslizándolo. Ahí no se pueden poner otras: las que siguen y todavía sirven se dejan como están. Para saber si sirven se compara con un segundo de margen, porque la agenda guardada pierde las décimas.
- El simulador de iOS 26 no dibuja la imagen chica de ninguna notificación, tampoco las de otras apps (falla su generador de miniaturas): se ve solo al mantenerla apretada. La chica se mira en iOS 17.5 o en un iPhone. No usar `UNNotificationAttachmentOptionsThumbnailClippingRectKey`: en iOS 17 sale un pedazo borroso de otra parte.
- El iPhone simulado de GitHub con iOS 27.2 no contesta cuando una app pide permiso: la pregunta aparece minutos después o nunca, así que ahí los avisos de verdad (`avisos=true`) fallan siempre y eso no dice nada de Focus. Se comprueban en iOS 17.5, 26.2 o en un iPhone.
- Las pruebas internas corren con Focus abierta de verdad: al terminar de abrir ordena su cola de avisos y saca los que puso una prueba. En un Mac lento eso cae a mitad de la prueba (iOS 26.2, 1-01-2027). Un aviso de prueba que sale de la cola antes de su hora se vuelve a poner; uno que esperó hasta su hora y no llegó sí es una falla de Focus.
- Lo que tarda un aviso en quedar puesto se mide, no se supone. Hasta la build 140 pasaban unos 400 ms en este simulador, 250 de ellos esperando a que se dibujara la confirmación, y en un Mac lento (iOS 17.5) cerrar Focus enseguida lo perdía. Desde la 141 son entre 12 y 32 ms. Se comprueba matando la app 3 ms después de guardar: el aviso tiene que llegar igual, y una sola vez.
- En las pruebas de pantalla (`--ui-testing`) las tarjetas están apagadas (`showsLiveActivities`): ahí, con Focus cerrada, lo esperado es la notificación de siempre, también en iOS 26. Las tarjetas se miran con `--live-preview` o con la app abierta sin esa marca.
- Con el Mac muy cargado el simulador pierde toques (GitHub, iOS 27.2, 1-01-2027: dos seguidos). Los que solo navegan o abren el teclado se repiten (`openTab`, `openKeyboard`); los que cambian datos, nunca.
- Lo que pasa solo y se va (un aviso que se hace a un lado) se mira con `--notice-seconds=12`: en iOS 27.2 cada mirada tardó siete segundos y el ejemplo de Novedades, que lo muestra 2,5, ya no estaba. Si en cambio se corta con «Timed out while evaluating UI query», se ve en `pegada*.txt` qué hacía Focus: esperando (`mach_msg`) es la herramienta de Apple la que se quedó, y se repite. **Trabajando, con el procesador cerca del 100 % y `_layout` una y otra vez, es Focus que se congeló de verdad**: no se repite, se busca (02-01-2027, iOS 17.5). «Deshacer» dura diez segundos: las pruebas que lo tocan abren Focus con `--notice-seconds=90` (`openWithTimeToUndo`), porque en iOS 27.2 cada mirada tardó cuatro.
- **Cada página se prueba por todas las puertas por las que se abre.** Hasta la 147 las ayudas se probaban entrando por la pestaña Focus; la hoja que sale al pedirlas desde la barra estuvo congelada en iOS 17 desde la 144 y ninguna prueba lo vio.
- Al dictar, una palabra que lleva un segundo sin cambiar se afirma sola. Una prueba que mira palabras en gris pone `service.quietBeforeSettling = 60`: en un Mac lento, al mirarlas ya estaban firmes. Y con iOS 27.2 muy cargado, el iPhone simulado pierde la conexión con su teclado y lo cierra él (`_UIRemoteKeyboards queue_failedConnection`): no lo cerró Focus.
- En «Focus en iOS 17, 18, 26 y 27» (`ios-anteriores.yml`), `iphone` elige el modelo: iOS 17.5 parte en un iPhone SE, y `iPhone 15` dice si una falla es del tamaño o del sistema.
- El ejemplo del dictado (`--voice-preview`) espera dos minutos de silencio antes de cerrarse, no 15 segundos: con el Mac de GitHub muy cargado, la prueba tocaba «Cancelar» cuando Focus ya había dejado de escuchar, como corresponde.
- Una medida larga se parte en pruebas cortas: una sola de 45 minutos dejó sin conexión al Mac de GitHub y se perdió su registro. Y si Focus está detenida con 0 % de procesador en `CARenderServerSnapshot`, o la prueba dice «Timed out while requesting screenshot», el que no contesta es el dibujante del iPhone simulado, no Focus.
- Al comparar dos copias de la app con `rsync -a`, dos archivos con la misma hora hacen que Xcode no compile de nuevo y pruebe la anterior: se les cambia la hora con `touch`.
- Waze, Google Maps, Uber y Moovit no están en el simulador. Con `--outside-apps=waze` Focus hace como si estuvieran y deja en la marca de QA el enlace que habría abierto: eso es lo que se comprueba. Qué hace Waze con ese enlace sale de su documentación (`ll` + `navigate=yes` parte; `q` solo busca) y se mira en un iPhone. Lo que contesta Apple Maps sí se puede preguntar desde el Mac, con un programa chico que use `MKLocalSearch`: así se supo que «Universidad de Valparaíso» trae una avenida, que «El Jumbo» trae primero los de calles que empiezan con «El», y que «bomba de bencina» trae una sola, aunque haya otras más cerca (01-01-2027).
- En iOS 17, al volver de «¿Permitir notificaciones?» se cae la pieza que Xcode mete en la app para probarla (en un iPhone no existe). La prueba de los avisos reales pide el permiso primero, con una actividad lejana, y vuelve a abrir Focus. Lo que tumba esa pieza se repite y **tiene que pasar**, también con `veces` mayor que 1: el 1-01-2027 una corrida quedó en verde sin que la prueba hubiera pasado ninguna vez. Un trabajo en verde se lee por dentro (`pasan · fallan`) antes de darlo por bueno.
- Lo que una prueba dicta no compite con un plazo: si dice las últimas palabras ella misma, primero llama a `waitsForTheEnd()`.
- El 1 de enero y el 25 de diciembre Focus no propone nada, a propósito (`DayOff.isFeast`). Una prueba que espera una idea para el día mira otro: `--home-day=1` muestra la misma pantalla un día después, y `QuietDayUITests` lo usa solo en esas fechas. El 1-01-2027 cinco pruebas fallaron por eso, no por la app.
- Si quedaron tarjetas puestas en el simulador, iOS abre Focus por su cuenta al encenderlo y choca con las pruebas («test runner hung before establishing connection»). Con el simulador ya encendido pasan.

Sesión de foco (build 91): `--session-preview=running|rest|paused|done` deja una de 45 minutos andando, en el descanso, detenida o recién terminada. Con `--live-preview` además sale en la pantalla de bloqueo del simulador, y con `--real-alerts` avisa de verdad.

Avisos (build 50): `--alert-preview` programa, a los pocos segundos de abrir la app, cuatro avisos de muestra con los textos y los botones reales: un recordatorio al que le llegó la hora, una reunión en 10 minutos con lugar, un pendiente que vence en 30 minutos y el resumen de la mañana. Pide el permiso de notificaciones si falta, no toca la agenda ni los pendientes y solo existe en Debug. `--alert-preview=clear` quita esos avisos de muestra (las dos pruebas de `AdviceNotificationCenterTests`, que usan la cola real del sistema, se saltan si la cola del simulador no está vacía). El resumen es silencioso y no muestra tira con la app abierta: se ve en la pantalla de bloqueo o en el centro de notificaciones. Los textos (frases, estilos, reloj de 12 y 24 horas, títulos escritos de muchas formas) se cubren con `NotificationCopyTests`. Los botones de la notificación (posponer, listo, hecho) y la entrega con la app cerrada solo se comprueban en un iPhone: en el simulador no se llegó a abrir la vista ampliada de un aviso.

Capturas reales del simulador: [onboarding](qa/onboarding.png), [Hoy vacío](qa/home-empty.png), [captura](qa/capture-result.png), [Nova con teclado](qa/nova-keyboard.png), [formulario de evento](qa/event-edit.png), [Ajustes](qa/settings.png). Los `.xcresult` y logs completos de esta sesión se conservan en `/tmp/focus-2-*`; las capturas seleccionadas quedan versionadas aquí.

Pantalla pequeña: [teclado](qa/small-nova-keyboard.png), [correo inválido](qa/small-login-error.png), [modo oscuro](qa/small-dark.png), [texto grande](qa/small-large-text.png), [voz denegada](qa/voice-denied.png), [notificaciones denegadas](qa/notifications-denied.png).

### Mirar un movimiento cuadro por cuadro

Una prueba que pasa no ve dos textos encimados durante un cuarto de segundo. Para verlos se graba el simulador mientras una prueba de pantalla hace el gesto (con `typeText`: escribiendo desde fuera, el teclado en pantalla no sale) y se miran los cuadros:

```bash
# En otra terminal, mientras corre la prueba. Se termina con Ctrl-C.
xcrun simctl io <udid> recordVideo --codec h264 gesto.mov
# Cuándo cambia algo.
ffmpeg -i gesto.mov -vf "select='gt(scene,0.0012)',showinfo" -f null - 2>&1 | grep -oE "pts_time:[0-9.]+"
# Todos los cuadros de ese rato en una imagen.
ffmpeg -i gesto.mov -vf "select='between(t,24.3,25.3)',scale=170:-1,tile=12x4" -fps_mode passthrough -frames:v 1 cuadros.png
```

Con `-ss` los cuadros salen corridos: los tiempos de esas grabaciones a veces retroceden, y a veces falta un cuadro. Si algo parece salir de golpe, se confirma desde dentro de la app: un `CADisplayLink` que en cada cuadro lee la opacidad de las capas (`layer.presentation()`) dice si hubo un fundido o no. Así se supo que una hoja abierta desde una pestaña no anima lo que entra. Conviene mirar cada gesto dos veces seguidas, la segunda con algo ya en pantalla: así aparecieron los de la build 107.

## Límites comprobados y pendientes externos

- La cola de sincronización y el borrado de cuenta se probaron con transportes/servidores simulados. Falta validar con cuentas de prueba autorizadas y el esquema desplegado.
- No se enviaron peticiones pagadas a modelos. La lógica local, validadores, contratos y fallos de proveedores sí se probaron; la precisión y latencia de los modelos reales requieren un recorrido remoto autorizado.
- Los avisos usan una ventana de las próximas 64 notificaciones, descontando otros avisos de la app. Se rellena al activar, editar o recibir una notificación en foreground. iOS no garantiza ejecutar Focus para rellenarla mientras permanece cerrada. El cron APNs existente consulta eventos web; no es respaldo de los eventos nativos. Desde el build 50 esa ventana se reparte por fecha entre los avisos de actividades y los de pendientes con hora, reserva hasta tres resúmenes de la mañana y conserva un aviso pospuesto mientras su actividad o su pendiente siga vigente.
- El dictado exige un modelo local disponible. Se probaron denegación/cancelación/continuaciones tardías mediante inyección; el audio y su precisión requieren hardware real.
- La migración opcional `020_atomic_ai_usage.sql` no está aplicada. El fallback de contadores evita pérdidas habituales mediante compare-and-swap, pero comprobar una cuota y registrar consumo no reserva cuota para peticiones simultáneas.
- Firma, OTP real, sincronización entre dispositivos, entrega real de notificaciones, accesibilidad con VoiceOver en hardware y condiciones de proveedores se detallan en [RELEASE.md](RELEASE.md). No se certifican como terminados.
