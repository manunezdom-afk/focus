# Ficha de App Store — Focus (iOS nativo, v1.0)

Metadata lista para pegar en App Store Connect para la app nativa
`ios-native/Focus.xcodeproj`. Todo el texto visible está en español neutral
(forma "tú"). Cada afirmación de esta ficha se verificó contra el código
(`ios-native/Focus/**`, `api/**`) el 13 de diciembre de 2026.

Lo marcado **POR CONFIRMAR (dueño)** no se pudo verificar en el código o es
una decisión que solo puede tomar el titular de la cuenta de Apple Developer.
Los pasos manuales de envío están en `app-store-submission-checklist.md`.

---

## 1. Qué incluye la v1.0 (y qué no)

Esta sección es la referencia para todo lo demás: no describas en la ficha ni
muestres en capturas nada que esté en la columna "No incluye".

| Incluye | No incluye |
|---|---|
| iPhone, iOS 17.0 o posterior, solo vertical | iPad nativo (corre en modo compatibilidad), Mac, Apple Watch |
| Interfaz en español | Otros idiomas |
| Apariencia clara (la app fuerza el modo claro) | Modo oscuro |
| Pestañas: Mi día, Calendario, Nova, Ajustes | Pestaña de tareas |
| Eventos y recordatorios | Tareas (`FocusConfig.tasksEnabled = false`) |
| Calendario en vista Día, Semana y Mes | Importar/exportar `.ics`, conectar Google Calendar |
| Nova: Bandeja de sugerencias, Acciones y Chat | Nova Live (conversación por voz), importar fotos o imágenes |
| Dictado por voz (reconocimiento de voz de Apple) | Respuestas habladas de Nova |
| Notificaciones locales de recordatorio; avisos previos ("10 min antes") | Resumen diario, "sugerencias inteligentes" por notificación |
| Leer el calendario del iPhone (solo lectura, con permiso) | Editar o crear eventos en el calendario del iPhone |
| Widgets "Mi Día" (pequeño, mediano, grande y pantalla de bloqueo) y "Nova" (pequeño, mediano y pantalla de bloqueo) | Live Activities |
| Uso sin cuenta con datos de ejemplo en el dispositivo | — |
| Inicio de sesión con correo + código de 6 dígitos | Iniciar sesión con Google (desactivado), Iniciar sesión con Apple, contraseñas |
| Sincronización de eventos con la cuenta (Supabase, tabla `focus_events`) | Sincronización con la versión web (usa otras tablas: `events`/`tasks`) |
| Eliminar cuenta dentro de la app | Suscripciones, compras dentro de la app, publicidad |

Notas técnicas que afectan a la ficha:

- La app **sí enlaza un paquete SPM de terceros**: `GoogleSignIn-iOS` 7.1.0
  (con sus dependencias AppAuth, GTMAppAuth y GTMSessionFetcher), aunque el
  botón de Google está desactivado (`LoginView.isGoogleSignInEnabled = false`)
  y `Info.plist` registra su URL scheme. No hay SDK de analítica, publicidad ni
  seguimiento. Ver la decisión pendiente en la sección 12.
- Sin cuenta, Nova funciona solo con un intérprete local en el dispositivo y
  no envía nada a ningún servidor. Con sesión iniciada, los mensajes a Nova
  salen al backend únicamente después de aceptar el consentimiento de IA.
- Las notificaciones de recordatorio de la v1.0 se programan **en el
  dispositivo**. La app también registra el token de APNs de los usuarios con
  sesión (`/api/push`), pero el cron del servidor (`api/cron-notifications.js`)
  lee hoy la tabla `events` de la versión web, no `focus_events`. No prometas
  en la ficha avisos "desde la nube".

---

## 2. Datos básicos

| Campo | Valor |
|---|---|
| Nombre de la app | `Focus` — **POR CONFIRMAR (dueño)**: el nombre debe estar libre en App Store Connect; si no lo está, hay que elegir una variante |
| Subtítulo (máx. 30) | `Agenda y recordatorios con IA` (29) |
| Bundle ID | `me.usefocus.app` |
| SKU | **POR CONFIRMAR (dueño)** |
| Versión / build | `1.0` / el build que subas (el proyecto está hoy en `25`) |
| Categoría primaria | Productividad (Productivity) |
| Categoría secundaria | **POR CONFIRMAR (dueño)** — opcional; la ficha anterior proponía Estilo de vida (Lifestyle) |
| Idioma principal | Español — **POR CONFIRMAR (dueño)**: Español (México) o Español (España). El texto sirve para ambos |
| Dispositivos | Solo iPhone (`TARGETED_DEVICE_FAMILY = 1`) |
| Precio | Gratis, sin compras dentro de la app |
| Copyright | `2026 [TITULAR — POR CONFIRMAR (dueño)]` |
| Clasificación por edad | 13+ sugerido — **POR CONFIRMAR (dueño)**, ver sección 8 |

---

## 3. URLs

| Campo | Valor |
|---|---|
| URL de soporte | `https://www.usefocus.me/soporte` |
| URL de la política de privacidad | `https://www.usefocus.me/privacidad` |
| URL de marketing (opcional) | `https://www.usefocus.me` — **POR CONFIRMAR (dueño)**: hoy abre la versión web de Focus, no una página de presentación de la app de iPhone |
| Términos (EULA) | EULA estándar de Apple, o enlazar `https://www.usefocus.me/terminos` — **POR CONFIRMAR (dueño)** |

Las tres páginas (`/soporte`, `/privacidad`, `/terminos`) son las mismas que
abre la app desde Ajustes. Deben estar desplegadas con el contenido
actualizado antes de enviar a revisión.

---

## 4. Texto promocional (máx. 170, editable sin nueva revisión)

```
Escribe o dicta lo que tienes que hacer y Nova lo convierte en eventos y recordatorios que te avisan a tiempo. Tu día, claro y en un solo lugar.
```

---

## 5. Descripción (máx. 4000)

```
Focus es una agenda para iPhone hecha para organizar tu día sin esfuerzo. Escribe o dicta lo que tienes que hacer y Nova, el asistente integrado, lo convierte en eventos y recordatorios con hora.

LO QUE PUEDES HACER

• Mi día: una línea de tiempo clara con lo que tienes hoy y lo que viene.
• Calendario en vista de día, semana y mes.
• Crea eventos y recordatorios escribiendo como hablas: «dentista mañana a las 10», «recuérdame llamar a mamá en 20 minutos».
• Añade avisos a un evento que ya existe: «avísame 10 minutos antes de la reunión».
• Dictado por voz: toca el micrófono, habla, revisa el texto y envíalo.
• Notificaciones a la hora justa para que nada se te pase.
• Mira los eventos del calendario de tu iPhone junto a los de Focus. Es de solo lectura y solo si das permiso.
• Widgets para tu pantalla de inicio y de bloqueo: «Mi Día» te dice qué estás haciendo y qué viene, y «Nova» te deja hablarle o revisar sus sugerencias en un toque.

NOVA, TU ASISTENTE

Nova entiende frases naturales y, cuando algo es ambiguo, te pregunta antes de crear nada. En su bandeja encuentras sugerencias que puedes aprobar, posponer o descartar. También puedes elegir su personalidad y revisar o borrar lo que recuerda de ti.

CON O SIN CUENTA

• Sin cuenta: prueba Focus con datos de ejemplo. Todo se queda en tu iPhone.
• Con cuenta: inicia sesión con tu correo y un código de 6 dígitos, sin contraseñas. Tus eventos se guardan en la nube asociados a tu cuenta.

PRIVACIDAD

• Antes de enviar tu primer mensaje a un proveedor externo de inteligencia artificial, Focus te dice a quién se envía y te pide permiso. Puedes retirarlo cuando quieras en Ajustes.
• El dictado usa el reconocimiento de voz de Apple: el audio nunca se envía a Focus ni a los proveedores de IA.
• Sin publicidad y sin seguimiento entre apps.
• Puedes eliminar tu cuenta y tus datos desde la app, en Ajustes → Privacidad.

Nova puede equivocarse: revisa las fechas y horarios importantes.

Política de privacidad: https://www.usefocus.me/privacidad
Soporte: https://www.usefocus.me/soporte
```

---

## 6. Palabras clave (máx. 100 caracteres, separadas por coma, sin espacios)

```
agenda,calendario,recordatorios,planner,organizar,asistente,eventos,horario,rutina,avisos,dictado
```

No repitas "Focus" ni el nombre de la categoría: Apple ya los indexa.

---

## 7. Novedades de esta versión (What's New)

```
Primera versión de Focus para iPhone: Mi día, Calendario, recordatorios con notificaciones y Nova, tu asistente para organizar el día.
```

---

## 8. Clasificación por edad

Respuestas honestas según lo que hace la app. Revisa cada pregunta al
rellenarlo: el cuestionario de Apple cambia y aquí solo se listan los temas.

| Tema del cuestionario | Respuesta | Por qué |
|---|---|---|
| Violencia, contenido sexual, desnudez, lenguaje soez, terror, alcohol/tabaco/drogas, apuestas, concursos | No / Ninguno | La app es una agenda; no incluye ese contenido |
| Contenido médico o de bienestar | **POR CONFIRMAR (dueño)** | La app no ofrece funciones médicas, pero Nova conversa libremente y el backend no le impide responder a preguntas de cualquier tema |
| Asistente de IA o chatbot | **Sí** | Nova responde en lenguaje natural a texto libre del usuario mediante un modelo de IA externo. No es solo un creador de eventos: su instrucción de sistema admite conversación abierta (desahogarse, pedir consejo, preguntas generales) |
| ¿El contenido generado por la IA está filtrado o moderado? | **No hay filtro propio** | El código no incluye ningún filtro de contenido ni lista de temas bloqueados; solo existe "Reportar respuesta" (envía un correo a soporte) y lo que filtre cada proveedor de IA por su cuenta |
| Contenido generado por usuarios visible para otras personas | No | Todo es privado por cuenta; no hay perfiles públicos, mensajería ni feed |
| Mensajería o chat entre usuarios | No | Solo se conversa con Nova |
| Acceso web sin restricciones | No | La app solo abre enlaces propios (soporte, privacidad, términos) en Safari |
| Publicidad | No | No hay anuncios |
| Compras dentro de la app | No | No hay |
| Controles parentales / verificación de edad | No | La app no los implementa |

**Clasificación sugerida: 13+ como mínimo — POR CONFIRMAR (dueño).** Razón:
las respuestas de Nova las genera un modelo de IA a partir de texto libre, la
conversación no está limitada a la agenda y la app no tiene filtro de
contenido propio, así que no se puede garantizar que nunca aparezca algo
inadecuado para niños. Además, los Términos publicados exigen tener al menos
13 años. Responde el cuestionario con estos hechos y acepta la clasificación
que resulte, aunque sea más alta; no la fuerces a la baja ni declares una
moderación que el código no hace.

---

## 9. Cumplimiento de exportación (cifrado)

- `ios-native/Focus/Info.plist` **ya declara**
  `ITSAppUsesNonExemptEncryption = false`, así que la subida no debería
  preguntar por cifrado.
- Justificación: la app solo usa cifrado estándar del sistema operativo
  (HTTPS/TLS mediante `URLSession`, Llavero para guardar la sesión) y `CryptoKit`
  para funciones hash (SHA-256). No implementa algoritmos de cifrado propios.
- Si App Store Connect pregunta igualmente: "¿Tu app usa cifrado?" → solo el
  cifrado exento (el del sistema operativo / HTTPS). No requiere documentación.

---

## 10. Privacidad de la app (etiquetas de App Store Connect)

Derivado del código. "Recopilado" en el sentido de Apple: el dato sale del
dispositivo y queda accesible para Focus o sus proveedores.

### Datos recopilados

| Tipo de dato (Apple) | ¿Recopilado? | ¿Vinculado a la identidad? | ¿Seguimiento? | Propósito | De dónde sale en el código |
|---|---|---|---|---|---|
| Información de contacto → Correo electrónico | Sí | Sí | No | Funcionalidad de la app | Inicio de sesión por código (`api/auth/email/send-otp.js`, Supabase Auth) |
| Identificadores → ID de usuario | Sí | Sí | No | Funcionalidad de la app | ID de cuenta de Supabase en cada fila y petición |
| Contenido del usuario → Otro contenido del usuario | Sí | Sí | No | Funcionalidad de la app | Eventos y recordatorios sincronizados (`focus_events`); mensajes a Nova, memorias e historial reciente del chat enviados a `api/focus-assistant.js` y al proveedor de IA (se procesan, no se guardan en la base de datos de Focus) |
| Identificadores → ID de dispositivo | **POR CONFIRMAR (dueño)** — respuesta conservadora: Sí | Sí | No | Funcionalidad de la app | Token de APNs que la app sube para usuarios con sesión y notificaciones permitidas (`PushRegistrationService.swift` → `api/push.js` → tabla `native_push_tokens`) |
| Datos de uso → Interacción con el producto | **POR CONFIRMAR (dueño)** — respuesta conservadora: Sí | Sí | No | Funcionalidad de la app | Contadores de uso de IA por usuario para aplicar límites diarios (`ai_usage`, `ai_usage_events`: tipo de acción, modelo, tokens y costo; sin contenido de mensajes) |

Las dos filas POR CONFIRMAR **no están declaradas** hoy en
`ios-native/Focus/PrivacyInfo.xcprivacy` (que lista correo, ID de usuario y
otro contenido del usuario). Si decides declararlas en App Store Connect,
añádelas también al manifiesto para que ambos coincidan.

### Datos NO recopilados (responde "No")

| Tipo de dato | Por qué no |
|---|---|
| Ubicación (precisa o aproximada) | La app de iPhone no pide permiso de ubicación ni envía coordenadas |
| Audio | El audio del dictado lo procesa el reconocimiento de voz de Apple; Focus nunca lo recibe |
| Eventos del calendario del iPhone | Se leen con permiso y se quedan en el dispositivo: no se suben a Supabase ni se incluyen en el contexto que se envía a Nova (`systemEvents` es un arreglo aparte de `events`) |
| Contactos, fotos o videos, salud, datos financieros, información sensible | La app no accede a ellos |
| Historial de navegación, historial de búsqueda | No aplica |
| Compras | No hay compras |
| Diagnósticos (fallos, rendimiento) | No hay SDK de diagnósticos; los informes de fallos de Apple no cuentan como recopilación propia |
| Nombre, teléfono, dirección física | No se piden |

### Seguimiento

**No.** La app no usa datos para seguimiento, no muestra el aviso de App
Tracking Transparency y `NSPrivacyTracking` es `false`.

### Terceros que reciben datos (para tu referencia y para la política)

- **Proveedores de IA** — OpenAI (principal desde el 14 de diciembre de
  2026); DeepSeek y Anthropic solo como respaldo si OpenAI falla. Reciben el mensaje a Nova
  y el contexto (eventos de Focus de los próximos 7 días, memorias guardadas,
  historial reciente del chat, fecha y zona horaria). Solo tras el
  consentimiento dentro de la app.
- **Supabase** — cuenta, eventos y token de notificaciones.
- **Vercel** — aloja las APIs.
- **Resend** — envía el correo con el código de inicio de sesión.
- **Apple** — APNs (notificaciones) y reconocimiento de voz (dictado).

---

## 11. Capturas de pantalla

Tamaños a entregar (vertical, sin transparencia):

- **6,9"** (iPhone 16 Pro Max / 17 Pro Max): 1320×2868 px.
- **6,5"** (iPhone 11 Pro Max / XS Max): 1242×2688 px o 1284×2778 px.

Entre 3 y 10 por tamaño; se recomiendan 5 o 6. Reglas para que sean veraces:
apariencia clara, interfaz en español, solo eventos y recordatorios (sin
tareas), sin superficies "Próximamente". Los títulos sobre la imagen van en
español neutral.

| # | Pantalla | Qué debe verse | Título sugerido |
|---|---|---|---|
| 1 | Mi día | Línea de tiempo con 4–5 eventos de distintas categorías y la barra para escribirle a Nova | "Tu día, claro" |
| 2 | Mi día con respuesta de Nova | Frase escrita («dentista mañana a las 10») y la tarjeta de Nova confirmando el evento creado | "Díselo como hablas" |
| 3 | Evento con aviso | Un bloque con el chip "Aviso 10 min antes" | "Que nada se te pase" |
| 4 | Calendario → Mes | Cuadrícula mensual con puntos en los días con eventos y el detalle del día elegido | "Tu mes de un vistazo" |
| 5 | Nova → Bandeja | 2–3 sugerencias con Aprobar / Posponer / Descartar | "Tú decides, Nova propone" |
| 6 | Nova → Chat | Conversación breve en la que Nova pregunta la hora antes de crear | "Pregunta antes de adivinar" |
| 7 (opcional) | Consentimiento de IA o Ajustes → Privacidad | La hoja "Nova usa IA externa" o la sección Privacidad con "Eliminar cuenta" | "Tu privacidad, bajo tu control" |
| 8 (opcional) | Widgets "Mi Día" y "Nova" | Pantalla de inicio con el widget mediano "Mi Día" y el pequeño "Nova" | "Nova te dice qué viene, sin abrir la app" |

Cómo tomarlas: simulador con el tamaño correspondiente → `Cmd+S`. Usa datos
propios creíbles (no los nombres reales de nadie). No muestres dictado por
voz como "conversación": la app solo transcribe.

---

## 12. Decisiones pendientes que afectan a la ficha — POR CONFIRMAR (dueño)

1. **Cuenta de revisión.** Ver sección 13. Sin ella, el revisor no puede
   probar la IA en vivo, el consentimiento ni la eliminación de cuenta.
2. **Paquete GoogleSignIn-iOS.** Está enlazado al binario aunque el botón no
   se muestra. Opciones: (a) quitarlo del proyecto y quitar el URL scheme de
   `Info.plist` antes de archivar (el código compila sin él gracias a
   `#if canImport(GoogleSignIn)`), o (b) dejarlo. Si algún día se activa el
   inicio de sesión con Google, la directriz 4.8 exige ofrecer también una
   opción equivalente como Iniciar sesión con Apple.
3. **Textos de permiso en `Info.plist`.** `NSSpeechRecognitionUsageDescription`
   dice "…para convertirla en tareas, eventos y recordatorios", pero las
   tareas no existen en la v1.0. Conviene corregirlo antes de archivar.
4. **Nombres de los botones "sin cuenta".** Esta ficha usa la redacción nueva
   ("Continuar sin cuenta", "Probar sin cuenta", "Sin cuenta", "Restablecer
   datos de ejemplo"). Confirma en el build final que los botones dicen
   exactamente eso; si no, ajusta las notas de revisión.
5. **Etiquetas de privacidad.** Decide las dos filas POR CONFIRMAR de la
   sección 10.
6. **Clasificación por edad**, **idioma principal**, **categoría
   secundaria**, **copyright**, **URL de marketing** y **EULA**.
7. **Países de distribución** y estado de comerciante en la UE (ver checklist).
8. **Moderación de Nova.** Hoy Nova conversa sobre cualquier tema y no hay
   filtro de contenido propio (ver sección 8). Decide si lanzas así, con la
   clasificación por edad que corresponda, o si antes se restringe el
   asistente en el backend.
9. **Avisos desde el servidor.** La app registra el token de APNs, pero el
   cron del servidor no lee los eventos de la app nativa. Decide si se conecta
   antes del lanzamiento o si la v1.0 sale solo con notificaciones locales
   (así está descrita en esta ficha).

---

## 13. Información para App Review

### Contacto

- Nombre, teléfono y correo de contacto: **POR CONFIRMAR (dueño)**.

### Cuenta de revisión (Sign-in required) — POR CONFIRMAR (dueño)

El inicio de sesión es por correo + código de un solo uso enviado a ese
correo. **No existe en el código ninguna cuenta con código fijo ni ningún
atajo para revisores** (`api/auth/email/send-otp.js` genera siempre un código
real). Apple necesita poder entrar sin tu intervención, así que antes de
enviar debes resolver una de estas opciones y escribir los datos reales en
App Store Connect:

- **Opción A:** crear un buzón dedicado para la revisión, registrar la cuenta
  de Focus con él y dar a Apple el correo y la forma de leer ese buzón (por
  ejemplo, usuario y contraseña del webmail) en los campos de la cuenta de
  demostración y en las notas.
- **Opción B:** implementar en el backend un acceso de revisión (por ejemplo,
  un correo concreto con código fijo). Requiere cambio de código, despliegue y
  prueba antes de enviar.

No pegues credenciales en este repositorio. No envíes a revisión con el campo
vacío: la app se puede recorrer sin cuenta, pero la IA en vivo, el
consentimiento y la eliminación de cuenta solo existen con sesión iniciada.

### Notas para el revisor (en inglés; pegar en "Notes")

Sustituye los dos marcadores `[[…]]` antes de pegar.

```
Focus is a personal planner for iPhone (events and reminders) with a built-in
assistant called "Nova". The UI is in Spanish. This version has no
subscriptions, no in-app purchases and no ads.

1) USING THE APP WITHOUT AN ACCOUNT
On the login screen tap "Continuar sin cuenta" (during onboarding the same
option is labelled "Probar sin cuenta"). The app opens with sample data that
is stored only on the device. In this mode Nova uses an on-device parser and
nothing is sent to any server. Settings shows "Sin cuenta"; "Restablecer datos
de ejemplo" restores the sample data.

2) SIGNING IN
Sign-in is by email plus a 6-digit one-time code sent to that email address
(no passwords). Enter the email, tap "Enviar código", type the code and tap
"Verificar". Google sign-in is not offered in this version.

Review account: [[REVIEW EMAIL]]
How to get the code: [[HOW THE REVIEWER OBTAINS THE CODE]]

3) AI DISCLOSURE AND CONSENT (Guideline 5.1.2(i))
When signed in, Nova sends the text the user submits plus context (the user's
Focus events for the next 7 days, memories the user saved, recent chat
history, date and time zone) to our backend, which calls a third-party AI
provider. The primary provider is OpenAI; DeepSeek or Anthropic are used only
as a fallback if OpenAI is unavailable. Before the first message is
transmitted the app shows a consent sheet titled "Nova usa IA externa" that
names these providers. "Aceptar y continuar" sends the message; "Ahora no"
sends nothing and returns the text to the input field. The rest of the app
keeps working either way.
To withdraw consent: Ajustes (Settings tab) > Nova > "IA externa" >
"Retirar permiso". The app then asks again before the next message is sent.
Consent is also cleared when the user signs out or deletes the account.

4) REPORTING AI CONTENT (Guideline 1.2)
In Nova > Chat, long-press any reply from Nova and choose "Reportar
respuesta". It opens an email to our support address with the reply attached.
Support is also reachable from Ajustes > Acerca de > "Ayuda y soporte"
(https://www.usefocus.me/soporte).

5) ACCOUNT DELETION (Guideline 5.1.1(v))
Signed in: Ajustes > Privacidad > "Eliminar cuenta". Type ELIMINAR to
confirm. Deletion is immediate and permanent: the account and all its
server-side data are removed, and local data on the device is cleared. The
option is only shown when signed in (without an account there is nothing on
the server; local data can be erased in Ajustes > Datos locales).

6) PERMISSIONS
- Notifications: local reminders for the events and reminders the user
  creates. For signed-in users the app also registers for remote
  notifications (APNs).
- Microphone and Speech Recognition: optional voice dictation. Tap the
  microphone, speak, review the transcribed text and send it. Transcription
  uses Apple's speech recognition (on device when the device supports it,
  otherwise Apple's servers). Audio is never sent to our servers or to the AI
  providers; only the text the user chooses to send.
- Calendars (full access): optional, off by default. Ajustes > "Calendario
  del iPhone" > "Mostrar eventos del iPhone". The app only READS the device
  calendars to display those events next to the user's Focus events. It never
  modifies them, does not upload them to our servers and does not include
  them in the context sent to the AI provider.

7) OTHER
- Widgets: "Mi Día" (Home Screen small/medium/large and Lock Screen) shows
  the current and upcoming events; "Nova" (Home Screen small/medium and Lock
  Screen) opens Nova. Data is shared with the widgets through an App Group on
  the device; the widgets make no network requests.
- The app is iPhone-only, portrait, light appearance.
- Privacy policy: https://www.usefocus.me/privacidad
- Terms: https://www.usefocus.me/terminos
```

### Si Apple pregunta por la moderación del asistente

Hechos que puedes citar (verificados en el código): cada respuesta del chat
tiene "Reportar respuesta", que abre un correo a soporte con el texto de la
respuesta; hay límites diarios de uso por usuario (`api/_lib/usageLimits.js`);
y las respuestas solo las ve quien escribió, no otras personas.

Lo que **no** puedes afirmar porque el código no lo hace: que Nova esté
restringida a temas de organización personal (su instrucción de sistema en
`api/_lib/systemPrompt.js` y `api/_lib/openaiNova.js` admite conversación
abierta, consejo y preguntas generales) ni que exista un filtro de contenido
propio. La versión anterior de estas notas lo afirmaba; se quitó. Si quieres
poder decirlo, primero hay que implementarlo en el backend.
