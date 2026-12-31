# Conexiones con otras apps (builds 63 y 68)

Ajustes → Conexiones. Focus **lee**: nunca cambia ni borra lo que la persona tiene en la otra app. Solo en el calendario del iPhone puede agregar algo, y solo si la persona elige uno: [sus actividades de Focus](#lo-de-focus-en-otro-calendario).

| Conexión | Cómo entra | Qué lee | Estado |
|---|---|---|---|
| Calendario (iPhone, Google, Outlook, iCloud) | Permiso del iPhone; las cuentas se agregan en Ajustes del iPhone | Eventos cercanos, lo que dura todo el día y las invitaciones | Activa |
| Google Calendar, directo | Página de Google, permisos `calendar.events.readonly` y `calendar.calendarlist.readonly` | Eventos de ayer a 45 días más; hasta 4 años atrás si preguntan por algo que ya pasó | Escrita y **oculta** hasta tener el cliente de Google |
| Recordatorios | Permiso del iPhone | Lo que está sin completar | Activa |
| Todoist | Página de Todoist, permiso `data:read` | Tareas sin completar | Activa |
| Notion | Página de Notion (servidor MCP oficial) | Busca cuando la persona pregunta | Activa |
| Gmail | Página de Google, permiso `gmail.readonly` | Correos recientes | Escrita y **oculta** hasta tener el cliente de Google |

## Cómo está hecho

- `Models/Connections.swift`: qué conexiones hay, sus textos, y qué se elige para cada mensaje (`ConnectedContext`, `ConnectedQuestion`).
- `Services/ConnectorAuth.swift`: entrar con OAuth 2.1 + PKCE, sin claves secretas. Las llaves van al Llavero (`ThisDeviceOnly`).
- `Services/ConnectorReaders.swift`: leer de cada servicio.
- `Services/GoogleCalendarReader.swift`: Google Calendar. Sus eventos se ven en la agenda igual que los del iPhone (`source: .google`), sin repetirse si están en los dos lados.
- `Models/PastSearch.swift`: «¿cuándo fue la última vez que…?».
- `State/ConnectionsStore.swift`: conexiones por cuenta de Focus, renovación de llaves y lectura. Lo leído vive en memoria, salvo lo próximo de Google Calendar, que se guarda en el iPhone para que la agenda no quede vacía al abrir o sin internet. Se borra al desconectar y nunca se sincroniza.
- `Views/ConnectionsView.swift` y `Views/WhatsNewView.swift`: la pantalla y los mensajes que anuncian la novedad.
- Servidor: `api/_lib/novaConnected.js` limpia lo que llega y lo pone en el prompt como información, nunca como instrucción.
- Web: `public/conexiones/focus-ios.json` es la ficha pública de Focus (Todoist y Notion la leen: su dirección es el `client_id`) y `public/conectar.html` devuelve a la persona a la app. **No moverlos ni renombrarlos**: se romperían las conexiones. `tests/connections-web.test.js` lo cuida.

## Reglas

- Una sola renovación de llave a la vez: cada una invalida la anterior.
- Sin internet no se pierde la conexión ni lo último que se leyó. Solo un rechazo del servicio pide conectar de nuevo.
- Notion recibe solo preguntas sobre Notion. Un mensaje corto hereda la app anterior si se refiere a ella («¿y la segunda?»), nunca si pide otra cosa (`ConnectedQuestion.refersBack`).
- Focus propone sumar algo con lo recién leído, y deja de proponerlo si allá se hizo, cambió de hora o se desconectó.
- La dirección de vuelta (`/conectar`) no se cambia: Todoist guarda la ficha y rechaza por un tiempo la que no conoce (comprobado el 23-12-2026).
- Con cada mensaje viajan como máximo 12 elementos. Lo que no se pudo leer se dice; nunca «no tienes nada».
- Los correos con códigos o cambios de contraseña no se envían al asistente.
- Lo que se crea a partir de otra app es una propuesta que la persona confirma.
- No mostrar filas de «Próximamente»: App Review las rechaza (2.1).

## Lo de Focus en otro calendario

Desde el build 115. Para quien también lleva otro calendario, como el del trabajo: lo elige en Ajustes › Conexiones › Tu calendario › Copiar en, y sus actividades de Focus quedan ahí. Viene apagado.

- **Un solo sentido.** Manda lo que dice Focus: crear, mover o borrar una actividad hace lo mismo con su copia. Lo que se cambie allá no vuelve.
- **Qué se copia.** Las actividades desde hoy, con título, horas, lugar, notas y enlace, o solo «Ocupado». No van las tareas, los recordatorios, las alarmas para despertar ni lo que ya viene de otro calendario. Las copias no llevan aviso: el aviso lo da Focus.
- **Qué no se toca.** Cada copia lleva su código al pie de las notas («Copiado desde Focus · 1A2B3C4D»). Focus nunca cambia ni borra un evento sin su código, ni una copia a la que alguien le sumó invitados. Si la actividad ya estaba anotada allá con el mismo nombre y hora, no la repite.
- **Si la persona borra una copia allá,** no vuelve a aparecer hasta que esa actividad cambie en Focus.
- **Al dejar de copiar** se pregunta si también se quita lo que ya está allá. Al borrar los datos o la app, las copias quedan.
- **Límites.** Se copia con Focus abierto o recién cambiada la actividad, y cada iPhone elige el suyo. Lo sube a internet el propio iPhone, con la cuenta de ese calendario.

Las reglas están en `CalendarCopies.swift` y lo que escribe en el calendario, en `CalendarCopier.swift`. `PhoneCalendarTests` lo prueba con el calendario de un simulador; no se prueba en el de una persona.

**Lo que dura todo el día.** Un feriado, un viaje o un retiro sale en una línea en Hoy y en Agenda. Si la persona dejó que el asistente use su calendario, le llega cuando pregunta por sus días o pide un plan, con la fecha en que empieza y hasta cuándo dura: lo nombra y lo tiene en cuenta, sin volver a crearlo.

**Invitaciones.** Las que llegan al calendario del iPhone aparecen solas en Focus. Las que faltan por contestar dicen «Invitación sin responder»; las rechazadas y lo cancelado no salen. Apple no deja contestarlas desde otra app.

## Preguntas por lo que ya pasó (build 68)

Pedido del dueño (23-12-2026), por un amigo suyo que tiene todo en Google Calendar: «¿cuándo fue mi última vez de…?». Antes el asistente solo recibía los eventos de hoy en adelante.

1. `PastQuestion` decide en el iPhone si el mensaje mira hacia atrás («última vez», «hace cuánto», «cuántas veces», «¿qué hice ayer?») y saca las palabras y el período. No interpreta la pregunta: eso es de la IA. Si se equivoca, solo falta o sobra contexto; nunca rechaza un mensaje.
2. Se busca en Focus, en las tareas hechas, en el calendario del iPhone (si el asistente puede usarlo) y en Google Calendar (si está conectado), hasta cuatro años atrás, que es el máximo de EventKit.
3. `PastContext` junta lo que se repite y manda título, fechas y cuántas veces. Si nada calza, van los nombres de otras actividades (30 como máximo) por si ahí se llama distinto: «peluquería» y «Corte con Nico». El lugar y las notas sirven para buscar, pero no se envían.
4. `api/_lib/novaPast.js` lo limpia, le agrega «hace 3 semanas» y las reglas para contestar. No dice «fuiste»: que esté en la agenda no prueba que haya ido.

## Encender Google Calendar

El cliente OAuth de iOS ya existe («Focus iOS», 12-05-2026), en el proyecto de Google Cloud que usa el «Entrar con Google» de la web. Revisado el 23-12-2026, falta, con el visto bueno del dueño:

1. Activar **Google Calendar API**: está apagada.
2. En la marca, cambiar el nombre, que todavía es «kairos», por Focus y poner la página, la privacidad y las condiciones de `usefocus.me`. Es lo que ve la persona al dar permiso, también al entrar en la web.
3. Sumar los dos permisos de la tabla.
4. Publicar la app. Hoy está en «Prueba»: solo entran las cuentas anotadas ahí, también en la web, y la conexión se cae cada 7 días.
5. Poner el ID de cliente (no es secreto) en `FocusConfig.googleClientID`; con eso aparece en Conexiones. Probarlo con una cuenta real, subir `WhatsNew.current` y repartir un build.

Sin verificar, Google muestra una pantalla de advertencia y admite 100 personas en total. La verificación de estos permisos (son «sensibles», no «restringidos») pide el dominio en Search Console, la política de privacidad, un video de la app y el motivo de cada permiso; Google dice que puede tomar hasta 10 días y no pide auditoría.

**Mientras tanto ya se puede:** en el iPhone, Ajustes → Apps → Calendario → Cuentas → Añadir cuenta → Google. Sus eventos llegan a Focus por el calendario del iPhone.

## Encender Gmail

Lo hace el dueño, con su cuenta de Google:

1. En el mismo proyecto de Google Cloud, activar **Gmail API**.
2. Sumar el permiso `gmail.readonly` a la pantalla de consentimiento.
3. Poner `FocusConfig.gmailEnabled` en `true`; usa el mismo cliente. Con eso Gmail aparece en Conexiones y en las novedades.

Límites de Google: sin verificar, muestra una pantalla de advertencia y admite 100 personas en total. Para el público general hay que pasar su verificación y una auditoría de seguridad que se renueva cada año y suele costar dinero. Google además pide que, desde el 1 de febrero de 2027, los asistentes de IA externos lean Gmail con su servidor MCP.

## Apps que Focus abre

No son conexiones: Focus no entra a ellas ni recibe nada, solo las abre con algo ya puesto. No piden cuenta, clave ni registro. `RouteApp` arma los enlaces y `tests` (`RouteAppTests`) los cuida.

| App | Enlace | Fuente oficial |
|---|---|---|
| Mapas | `https://maps.apple.com/?daddr=…&dirflg=d\|r\|w` | Apple, Map Links |
| Google Maps | `comgooglemaps://?daddr=…&directionsmode=driving\|transit\|walking` | [iOS URL scheme](https://developers.google.com/maps/documentation/urls/ios-urlscheme) |
| Waze | `https://waze.com/ul?q=…`, o `?ll=lat,lon&navigate=yes` si se sabe el punto | [Deep links](https://developers.google.com/waze/deeplinks) |
| Uber | `uber://?action=setPickup&pickup=my_location&dropoff[latitude]=…&dropoff[longitude]=…&dropoff[nickname]=…&dropoff[formatted_address]=…` | [Deep links](https://developer.uber.com/docs/riders/ride-requests/tutorials/deep-links/introduction) |
| Moovit | `moovit://directions?dest_lat=…&dest_lon=…&dest_name=…&auto_run=true&partner_id=Focus` | [Deep linking](https://moovit.com/developers/deeplinking/) |
| WhatsApp | `https://wa.me/<número con código de país>?text=…`, o `https://wa.me/?text=…` para elegir la conversación allá | [Click to chat](https://faq.whatsapp.com/5913398998672934) |
| Teléfono, FaceTime, Mensajes | `tel:`, `facetime:`, `sms:<número>&body=…` | Apple, URL Scheme Reference |

Cabify no publica un enlace así. En el simulador no están estas apps: se prueban en un iPhone. WhatsApp solo deja el mensaje escrito: lo manda la persona, y ninguna app puede leer sus conversaciones. Un asistente de uso general dentro de WhatsApp no está permitido desde el 15-01-2026.

## Fuera por ahora

- **Outlook.com** directo: necesita registrar la app en Azure. El calendario de Outlook ya entra por el iPhone.
- **Leer WhatsApp, Telegram, Slack, Spotify o Strava**: no permiten este uso o no dejan leer lo personal. WhatsApp solo se abre con algo escrito.
- **Salud**: sus datos no se envían a la IA.
