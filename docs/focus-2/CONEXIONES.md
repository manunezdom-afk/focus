# Conexiones con otras apps (build 63)

Ajustes → Conexiones. Focus **solo lee**: nunca crea, cambia ni borra nada en la otra app.

| Conexión | Cómo entra | Qué lee | Estado |
|---|---|---|---|
| Calendario (iPhone, Google, Outlook, iCloud) | Permiso del iPhone; las cuentas se agregan en Ajustes del iPhone | Eventos cercanos | Activa |
| Recordatorios | Permiso del iPhone | Lo que está sin completar | Activa |
| Todoist | Página de Todoist, permiso `data:read` | Tareas sin completar | Activa |
| Notion | Página de Notion (servidor MCP oficial) | Busca cuando la persona pregunta | Activa |
| Gmail | Página de Google, permiso `gmail.readonly` | Correos recientes | Escrita y **oculta** hasta tener el cliente de Google |

## Cómo está hecho

- `Models/Connections.swift`: qué conexiones hay, sus textos, y qué se elige para cada mensaje (`ConnectedContext`, `ConnectedQuestion`).
- `Services/ConnectorAuth.swift`: entrar con OAuth 2.1 + PKCE, sin claves secretas. Las llaves van al Llavero (`ThisDeviceOnly`).
- `Services/ConnectorReaders.swift`: leer de cada servicio.
- `State/ConnectionsStore.swift`: conexiones por cuenta de Focus, renovación de llaves y lectura. Lo leído vive en memoria.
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

## Encender Gmail

Lo hace el dueño, con su cuenta de Google:

1. En Google Cloud, crear un proyecto y activar **Gmail API**.
2. Pantalla de consentimiento: público **Externo**, permiso `gmail.readonly`, y publicar la app.
3. Crear un cliente OAuth de tipo **iOS** con el identificador `me.usefocus.app`.
4. Pasar solo el **ID de cliente** (no es secreto). Va en `FocusConfig.googleClientID`; con eso Gmail aparece en Conexiones y en las novedades.

Límites de Google: sin verificar, muestra una pantalla de advertencia y admite 100 personas en total. Para el público general hay que pasar su verificación y una auditoría de seguridad que se renueva cada año y suele costar dinero. Google además pide que, desde el 1 de febrero de 2027, los asistentes de IA externos lean Gmail con su servidor MCP.

## Fuera por ahora

- **Outlook.com** directo: necesita registrar la app en Azure. El calendario de Outlook ya entra por el iPhone.
- **WhatsApp, Telegram, Slack, Spotify, Strava**: no permiten este uso o no dejan leer lo personal.
- **Salud**: sus datos no se envían a la IA.
