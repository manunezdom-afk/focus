# Preparación de release — Focus 2.0

Actualizado el 22 de diciembre de 2026. Reemplaza la ficha antigua de App Store y el QA de Capacitor. Fuente iOS: **ios-native/Focus.xcodeproj**, scheme **Focus**. Decisiones y registro de validación: [README.md](README.md).

## Producto actual

Focus convierte lo que tienes en mente en un siguiente paso: **capturar → organizar → actuar → completar**.

- **Hoy:** captura, tareas que necesitan atención y agenda del día.
- **Tareas:** lo que hay que hacer, con prioridad y fecha/hora límite opcionales; completar, editar y eliminar.
- **Agenda:** semana, mes y tiempo libre; eventos con inicio, término opcional y avisos.
- **Focus (el asistente):** abre con lo que hay para decidir, lo que averiguó y lo que sigue de cerca; la conversación, con el mismo ejecutor que Hoy, queda a un toque.
- **Ajustes:** cómo te habla y cuándo te escribe Focus, lo que sabe de ti, avisos, conexiones, apariencia, privacidad y tu cuenta.

Se empieza sin cuenta, con listas vacías y datos en este iPhone. Los ejemplos se identifican y no se guardan automáticamente. La captura manual funciona sin IA. Las conversaciones con el asistente requieren cuenta, conexión y consentimiento para enviarse a OpenAI. El dictado exige reconocimiento disponible en el dispositivo y permite revisar el texto.

El calendario del iPhone se consulta con permiso, que se ofrece en la bienvenida, y nunca se modifica. Desde el build 55, un evento del iPhone se abre, se cambia y se elimina en Focus: lo cambiado pasa a ser un evento de Focus y el original sigue igual en Calendario. El asistente conoce esos eventos solo si la persona lo permite (título, día y hora).

Toda actividad con hora avisa 10 minutos antes y a la hora, salvo que la persona elija otra cosa en Ajustes o en la actividad. Con iOS 26 y su permiso, también puede sonar como alarma («despiértame a las 9»); no aparece en la app Reloj. Sin eso, desde el build 77 la alarma llega como una notificación con sonido largo que se repite unos 4 minutos, hasta que la persona la toca; con el iPhone en silencio o en No molestar no suena. Un pendiente con hora avisa 30 minutos antes de vencer.

Desde el build 93 también avisa al llegar a un lugar o al salir de él, si la persona lo pide; con permiso de ubicación exacta, y hasta en 15 lugares a la vez.

No anunciar voz conversacional continua, conexiones directas con Google/Outlook ni planificación autónoma.

## Borrador para App Store Connect

La versión comercial del proyecto es 1.0. Focus 2.0 identifica la etapa interna del producto. El titular aún debe confirmar el nombre y comprobar su disponibilidad.

| Campo | Propuesta |
| --- | --- |
| Nombre | Focus: agenda y asistente |
| Subtítulo | Tareas y recordatorios por voz |
| Palabras clave | planificador,calendario,pendientes,organizar,rutina,estudio,semana,asistente,ia,productividad |
| Categoría | Productividad |
| Idioma inicial | Español |
| Soporte | https://www.usefocus.me/soporte |
| Privacidad | https://www.usefocus.me/privacidad |

### Descripción

> Cuando se te ocurra algo, anótalo en Focus. Puedes empezar sin cuenta y guardar tus tareas y eventos en el iPhone.
>
> Abre Hoy para ver qué toca ahora y qué viene después. En Tareas puedes dar prioridad a una tarea, añadirle una fecha y marcarla cuando termines. En Agenda puedes ver la semana, el mes o tu tiempo libre y elegir cuándo quieres recibir un aviso.
>
> Para organizar varios planes, escribe o dicta una petición a Focus. Por ejemplo, pídele que te ayude a encontrar una hora para estudiar esta tarde. Puedes revisar su propuesta y pedirle que ajuste el horario antes de aceptarla.
>
> Si quieres, Focus también te escribe: hasta tres mensajes al día para preguntarte cómo te fue en algo, proponerte una idea para un rato libre o darte un truco para algo que haces. Puedes contestarle en el chat. Viene apagado y lo activas tú.
>
> El dictado necesita reconocimiento de voz disponible en tu dispositivo. Para conversar con el asistente y recibir sus mensajes necesitas una cuenta, conexión a internet y tu permiso para enviar los datos a OpenAI. Puedes seguir usando las herramientas manuales sin activar la IA.

### Texto promocional

> Anota lo que tienes en mente, mira tu día de un vistazo y pídele a Focus que te ayude a organizarlo. Puedes empezar sin cuenta.

### TestFlight

Descripción para quienes la prueban:

> Focus reúne tus tareas, tu agenda y un asistente que te ayuda a organizar el día. Esta es una versión de prueba: puede tener errores.

Qué probar:

> 1. Toca el micrófono y habla: lo que dices aparece en el campo mientras hablas. Escribe o dicta varios planes en un solo mensaje, con las horas como te salgan: «mañana dentista a las 4, el viernes cumpleaños de mi mamá y en una hora más tengo que salir».
> 2. En la pestaña Focus toca «Planear mi día» o «Planear mi semana», ajusta el plan hablando («el sábado no puedo») y pulsa Aplicar.
> 3. Dile «tengo que salir en 5 minutos» y revisa que llegue el aviso, con Focus abierto y cerrado.
> 4. Si tu iPhone tiene iOS 26, pídele «despiértame mañana a las 8»: suena como alarma, también en silencio.
> 5. Trae el calendario de tu iPhone y entra a una videollamada con el botón «Unirse».
> 6. Activa «¿Te escribo durante el día?» en Hoy y cuéntanos si los mensajes te sirven.
> 7. Agrega el widget de Focus a tu pantalla de inicio.
>
> Si algo falla, toma una captura y toca «Compartir comentarios beta».

### Notas para revisión

Introducir los datos de acceso solo en los campos privados de App Review tras comprobarlos en el archivo de distribución. Texto sugerido para el equipo de revisión en inglés.

> You can create tasks and events without signing in. Use Tareas (Tasks) to add a task, then Agenda to add an event. For cloud sync and the assistant, enter the supplied review email on the sign-in screen. A password field will appear for that account. Other accounts use an email code.
>
> To test the assistant, accept the AI disclosure and enter “Organiza mi tarde con una hora de estudio”. You can review the proposed time and ask for a change. Long-press a reply and choose “Reportar respuesta” to open an email draft. Daily messages are off by default. To see them, tap “Sí, escríbeme” in Hoy or open Ajustes → Mensajes del día; the first one arrives as a local notification a few minutes later during daytime. Calendar, microphone, notification and alarm permissions are optional.
>
> On iOS 26, ask “Despiértame mañana a las 8” to set an alarm (AlarmKit). iOS asks for the alarm permission the first time; without it, Focus sends a notification instead. iPhone calendar events can be opened, edited and removed inside Focus. An edited event is kept as a Focus event and the original in Calendar is never changed. The assistant only receives their title, day and time if the user allows it.

### Respuestas de privacidad (App Store Connect)

Sin rastreo y sin publicidad. Todo se declara vinculado a la cuenta y para «Funcionalidad de la app»: correo electrónico, ID de usuario, ID del dispositivo, otro contenido del usuario, interacción con el producto y, desde el build 54, **nombre** (si la persona activa los mensajes del día, el nombre con que Focus la saluda se envía a OpenAI). **Nombre** y **otro contenido del usuario** llevan además «Personalización del producto», porque esos mensajes son sugerencias hechas con lo que Focus sabe de la persona. Desde el build 55, `PrivacyInfo.xcprivacy` declara lo mismo.

Las respuestas quedaron guardadas en App Store Connect el 22-12. Publicarlas es una declaración del titular: se hace con su visto bueno.

### Precio y países (aprobado por el titular el 22-12)

Gratis, sin compras dentro de la app. Primero solo en Latinoamérica: 17 países de habla hispana. Brasil queda fuera mientras la app no esté en portugués.

### Lo que ya está cargado en App Store Connect (22-12)

- Idioma principal español (México), con nombre, subtítulo, textos y cinco capturas. Apple pide ahora las de 6,3″ (1206×2622); salen de las de `app-store/screenshots-6.9/` reducidas con `sips`.
- Inglés (EE. UU.) venía de mayo con el nombre «UseFocus». Lleva una descripción breve que avisa que la app está solo en español.
- Categoría Productividad, edad 13+ y salida **manual**: aunque Apple la apruebe, no se publica sola.
- **Build 69:** en `main` y en App Store Connect desde el 23-12-2026, instalado en el iPhone del dueño y sin repartir: las pruebas en iOS 18 encontraron una falla del dictado que corrige el 70.
- **Build 70:** instalado en el iPhone del dueño el 24-12-2026 y sin repartir: ahí se vio que las ondas del dictado no se movían con una voz de verdad, lo que corrige el 71. Contesta por lo que ya pasó («¿cuándo fue la última vez que…?»), deja quietos los íconos de actividad y trae escrita la conexión con Google Calendar, oculta hasta tener el cliente de Google: [cómo funciona](CONEXIONES.md).
- **Build 71:** instalado en el iPhone del dueño el 24-12-2026; firmado y listo para TestFlight, sin subir porque Xcode quedó sin sesión de Apple. Las ondas del dictado se ajustan al volumen de cada voz y al ruido del lugar.
- **Build 72:** en `main` desde el 24-12-2026, sin repartir. Agrega «Dónde vives» a «Que me conozcas mejor». Recomendar día, lugar y por qué es del servidor: funciona también con los builds anteriores.
- **Build 73:** instalado en el iPhone del dueño y repartido por TestFlight a «focus piloto» el 24-12-2026 a las 10:03, después de pasar las pruebas en iOS 17.5. Focus sabe la ciudad con el permiso de ubicación de Apple, sin escribirla, y se puede deshacer lo que se borra o se completa, también si lo hizo el asistente. **Antes de enviarlo a revisión del App Store** hay que agregar «Ubicación aproximada» (vinculada a la persona, sin rastreo; funcionamiento de la app y personalización) en Privacidad de la app: ya está en `PrivacyInfo.xcprivacy` y en `/privacidad`.
- **Build 101:** en `main` desde el 25-12-2026, sin subir a App Store Connect. Al elegir otro tema, lo que se abre desde Ajustes ya sale con el nuevo: «Cómo funciona Focus» aparecía con el anterior. Y con la sesión cerrada y nada guardado en el iPhone, Hoy ya no deja girando «Actualizando tu día»: dice que el día está en la cuenta y cómo traerlo. Pasaron en iOS 26.4, con la pila de un iPhone, 785 de lógica (dos se omiten) y 7 de pantalla; falta en iOS 17.5, 18.6, 26.2 y 27.2.
- **Build 100:** en `main` desde el 25-12-2026, sin subir a App Store Connect: la reemplaza la 101. Lo que apareció al revisar las capturas de la 99: al elegir otro tema, la hoja de Ajustes podía quedarse con el anterior, y en iOS 26 el título de una página bajada quedaba negro sobre oscuro, también cuando el iPhone cambia solo al anochecer; en iOS 26, «¿Cerrar sesión?» salía arriba, junto al correo y sin «Cancelar», igual que desconectar una app, cambiar algo que se repite, cerrar una respuesta a medias y recuperar datos; y con las dos letras más grandes, el dibujo de cada fila le quitaba lugar al nombre. Pasaron en iOS 26.4, con la pila de un iPhone, 785 de lógica (dos se omiten) y 9 de pantalla; arranca con 416 KB de los 1.008.
- **Build 99:** en `main` desde el 25-12-2026, sin subir a App Store Connect. Instalada en el iPhone del dueño a las 16:37, con sus datos comparados antes y después; a las 16:39 seguía abierta y sin cierres. Ajustes nuevo: cuatro grupos en vez de una lista de diecisiete partes, cada fila dice cómo está y lo que Focus escribe por su cuenta se elige en un solo lugar. En oscuro, todas las hojas usan el azul de la app en vez del gris del sistema. Cada página se llama igual que su fila. Pasaron 1.588 pruebas del servidor y, en iOS 26.4 con la pila de un iPhone, 783 de lógica y 33 de pantalla; dos fallaron por lo que esperaba la prueba y una por la pregunta de cerrar sesión, que corrige la 100. En iOS 17.5 (GitHub, iPhone SE) pasaron 867: toda la lógica, los recorridos completos, la pestaña Focus, Ajustes, el tono, los colores, los lugares, los avisos del día y la barra; solo fallaron las mismas dos de la prueba.
- **Build 98:** en `main` desde el 25-12-2026, sin subir a App Store Connect. Instalada en el iPhone del dueño a las 15:55. Cuatro detalles que aparecieron al probar la 97 en otros iPhone: con la letra más grande, el dibujo de una fila tocaba el borde y el título; en iOS 27, la pestaña Focus mostraba arriba una franja más clara sin nada debajo; un arriendo, un viaje o una investigación ofrecían «Agendar la compra»; y en el ejemplo «Pídeme algo grande» VoiceOver leía «seleccionado» en cada parte. Pasaron en iOS 26.4, con la pila de un iPhone, 783 de lógica y 22 de pantalla; arranca con 416 KB de los 1.008, igual que la 97. En iOS 27.2 pasaron 19 de 21 de pantalla: al subtítulo de la pestaña Focus le faltaba contraste en claro, corregido en la 99, y una consulta se quedó sin tiempo en ese Mac. En iOS 17.5 pasaron 802 (toda la lógica, los encargos, el escritorio y la pestaña Focus) y una falló por la prueba: con la letra más grande, la tarjeta es más alta que la pantalla. Ese Mac se cayó antes de modos, sesiones, día atrasado y novedades.
- **Build 97:** en `main` desde el 25-12-2026. **Corrige que la 96 se cerrara al abrirla en un iPhone.** Instalada en el del dueño (iPhone 16, iOS 26.7.1) a las 14:19, con sus datos comparados antes y después: abrió, mostró las novedades y siguió abierta sin cierres. Falta subirla a TestFlight: el Mac estaba bloqueado y Xcode quedó sin cuenta. Además: pedidos de hasta 12.000 letras, investigaciones completas con su propia página, errores que dicen qué pasó y una sola vez, y Hoy con el camino del sol cuando no hay nada en la agenda. Pasaron 1.588 pruebas del servidor y, en iOS 26.4, 163 de lógica y 31 de pantalla, 18 de ellas con la pila de un iPhone: la que más gasta usa 544 KB de 1.008. En iOS 17.5 (GitHub, iPhone SE) pasaron 796 y ninguna falló: toda la lógica, la barra, Hoy y el día atrasado; y, ya con la pila de un iPhone, los recorridos completos y la pestaña Focus: 51 pasaron, ninguna falló y 7 se omitieron porque necesitan avisos y alarmas de verdad. La investigación completa se lee en claro, en oscuro y con la letra más grande. En iOS 27.2, también con esa pila, pasaron 37 de pantalla (Hoy, encargos, modos, sesiones y novedades) y fallaron 5: tres por lentitud de ese Mac y un gesto corto de la prueba, corregidas, una en que el Mac no contestó con la app bien en pantalla, y el visto bueno de «Pídeme algo grande», corregido en la 98. En iOS 26.2 pasaron 24 de 25 y en iOS 18.6, 30 de 34: ninguna de las cinco es de la app (dos Mac lentos, dos pruebas mal hechas y un toque mientras la lista se movía).
- **Build 96 (no se reparte: se cierra al abrirla en un iPhone):** en `main` desde el 25-12-2026. Subida a App Store Connect a las 11:35; solo la recibió el dueño, que avisó a las 13:41. El hilo principal de un iPhone tiene 1.008 KB de pila y el del simulador, 8.176: armar la pantalla de Hoy pedía 1.120, así que pasó todas las pruebas y en un iPhone no abría. Era la primera que se subía sin haber corrido antes en uno. Desde la 97 las pruebas corren con 768 KB (`scripts/pila-de-iphone.py`). Quien la tenga vuelve a la 95 desde TestFlight, sin borrar la app. Pasada visual: una sola tarjeta y una sola línea en toda la app, títulos a la misma altura, cuánto falta o cuánto queda en Hoy, y la semana de Agenda con el día elegido que se desliza. También en rojo lo que borra al deslizar, que salía azul, y la primera letra de «privacidad» en Ajustes, que se cortaba y avisó un tester. Pasaron 1.549 pruebas del servidor y, en iOS 26.4, 775 de lógica y 37 de pantalla: Hoy, Focus, la conversación, lo que se repite, la sesión de foco y todas las novedades, en claro, en oscuro y con la letra grande. En iOS 17.5 (GitHub, iPhone SE) pasaron 814 y ninguna falló: la lógica y los 48 recorridos completos; de otras 53 de pantalla fallaron 3, las tres por la prueba (el teclado tapaba lo que buscaba y un Mac lento), corregidas en la 97.
- **Build 95 (abre por muy poco: repartir la 97 cuanto antes):** pide 992 KB de pila de los 1.008 que da un iPhone, medido en el simulador el 25-12-2026; en otro modelo u otra versión de iOS podría cerrarse. En `main` desde el 25-12-2026 y en el iPhone del dueño desde las 10:25. Subida a App Store Connect a las 10:49 y repartida por TestFlight a «focus piloto» a las 10:59, a pedido del dueño, antes de que terminara la prueba en iOS 17.5. Quien viene de una versión vieja ve todas las novedades que se perdió, cada una con su ejemplo: desde la 76, la que tienen los que prueban, son 16. Pasaron 1.549 pruebas del servidor y, en iOS 26.4, 774 de lógica y 14 de pantalla: cada ejemplo tocado, la lista para ir directo a una, cerrarlas antes, verlas todas al recién llegar, en oscuro y con la letra grande. En iOS 17.5 (GitHub, iPhone SE) pasaron las 48 que se corrieron. Al saltar a una novedad desde la lista, su página quedaba un poco chica: corregido en la 97.
- **Build 94:** en `main` desde el 25-12-2026, sin subir a App Store Connect. Se me atrasó todo: reordena lo que falta de hoy. Pasaron 1.549 pruebas del servidor y, en iOS 26.4, 773 de lógica y 15 de pantalla: desde Hoy, conversando, con la letra grande en oscuro, deshacerlo, el ejemplo de las novedades y las de Hoy. En iOS 17.5 (GitHub, iPhone SE) pasaron 785 y fallaron 3, las tres por las pruebas de lo que se repite: buscaban un día que no cabe en la tira de la semana y, en ese Mac tan lento, «Deshacer» ya se había ido. Corregidas en la 96. En iOS 26.2 el simulador no alcanzó a arrancar: no probó nada.
- **Build 93:** en `main` desde el 25-12-2026, sin subir a App Store Connect. Avisos por lugar: «cuando llegue a la casa, recuérdame sacar la ropa». Pasaron 1.540 pruebas del servidor y, en iOS 26.4, 756 de lógica y 5 de pantalla: pedirlo conversando, desde una tarea, con la letra grande en oscuro, sin permiso, y el ejemplo de las novedades. En el simulador, con el permiso, el mapa y los avisos reales de Apple y **Focus cerrado**, avisó al llegar (una sola vez) y, con «cada vez», las dos veces que se salió. En iOS 17.5 (GitHub, iPhone SE) pasaron 754 de lógica y 11 de 12 de pantalla: la que falló pasaba de largo un botón que estaba a la vista, y se corrigió. En iOS 17, una vez, el ejemplo del color de las novedades se quedó con el de antes: no se repitió en 42 intentos, y la 93 lo avisa dos veces por si acaso. Falta probar una llegada de verdad caminando con un iPhone.
- **Build 92:** en `main` desde el 25-12-2026, sin subir a App Store Connect. Lo que se repite sigue siempre, hasta que la persona lo detenga: antes se acababa a las 14 veces. Pasaron 1.532 pruebas del servidor y, en iOS 26.4, 739 de lógica y 8 de pantalla: cambiar o borrar un solo día o todos los que siguen, y las novedades. En iOS 17.5 (GitHub, ya en `main`) pasaron 739 de lógica y 7 de 11 de pantalla: de las 4 que fallaron, 3 leían mal la pantalla chica y se corrigieron, y una mostró una falla del ejemplo del color, corregida en la 93. En iOS 26.2 pasaron 48, fallaron 3 y 7 se omitieron: las tres parecen lentitud de ese Mac, sin poder asegurarlo. Falta ver en un iPhone de verdad que el aviso y la alarma de todos los días lleguen sin abrir Focus.
- **Build 91:** en `main` desde el 25-12-2026, sin subir a App Store Connect. Sesión de foco: «voy a estudiar 45 minutos», con el tiempo en la pantalla de bloqueo, descansos, y al terminar suma a la meta. Corrige tres cosas de la 90: **en iOS 17 se cerraba al elegir un color**; con la letra muy grande, en iOS 17, las novedades mostraban una página que no era; y en el ejemplo de los modos lo elegido cambiaba solo a los dos segundos. Probada en iOS 17.5 (iPhone SE, en GitHub): 711 pruebas de lógica y 28 de pantalla (sesión, día libre, encargos, color, modos y novedades). En iOS 26.4, las mismas de lógica y las de la sesión, el día libre y las novedades. El arreglo del color, también en iOS 18.6. En iOS 26.2 pasaron 24 de las otras 29 pantallas: cuatro fallas parecen lentitud de ese Mac y la quinta es de verdad, el iPhone se negó a cambiar el ícono; desde la 94 Focus insiste y dice qué hacer. Instalada en el iPhone del dueño el 25-12 a las 08:06. Falta ver los botones de la pantalla de bloqueo en un iPhone de verdad.
- **Build 90:** instalada en el iPhone del dueño el 25-12-2026 a las 4:37, con sus datos comparados antes y después; sin subir a App Store Connect. Las novedades de cada actualización salen animadas y se tocan; sale «Tu día en voz alta», a pedido del dueño; y el color elegido se ve en el momento también en iOS 17 y 18. Probada en el simulador con iOS 26.4: 697 pruebas de lógica y 12 de pantalla, también con letra grande y en oscuro. **No repartirla:** en iOS 17.5 pasaron 727 pruebas y fallaron 3, porque la app se cierra al elegir un color. Corregido en la 91.
- **Build 89:** instalada en el iPhone del dueño el 25-12-2026 a las 3:39, con sus datos comparados antes y después; sin subir a App Store Connect. Color de la app y de los widgets, e ícono, a elección. Trae también, apagado, el código de [sueño y ejercicio con Salud](SALUD.md). Probada en el simulador con iOS 26.4: 716 pruebas de lógica y 18 de pantalla; una mide en la app abierta que lo ya dibujado cambia de color al elegirlo. En iOS 17.5 no cambiaba hasta reabrir Focus: lo corrige la 90. Falta ver los widgets y el ícono en un iPhone de verdad.
- **Build 88:** instalada en el iPhone del dueño el 25-12-2026 a las 3:18, con sus datos comparados antes y después; sin subir a App Store Connect. Tu día en voz alta, la barra de carga de los encargos sin tirones (la reportó el dueño el 25-12-2026), lo que se transparentaba detrás de las pestañas y ajustes para un iPhone chico con la letra más grande. Probada en el simulador con iOS 26.4: 700 pruebas de lógica y 25 de pantalla (voz, encargos, pestaña Focus, día libre y la barra de escribir en Tareas y Agenda). En la grabación del simulador, la barra avanza en línea recta y sin repetir cuadros. Falta en iOS 17 (`ios-anteriores.yml`) y escuchar la voz en un iPhone de verdad.
- **Build 87:** instalada en el iPhone del dueño el 25-12-2026 a las 2:33, con sus datos comparados antes y después; sin subir a App Store Connect. Ideas para un día libre en Hoy. Ahí el dueño vio que la barra de carga de los encargos iba a tirones, lo que corrige la 88. Un encargo de verdad, desde su iPhone y con la clave de producción, volvió con cuatro opciones en 19 segundos.
- **Build 86 (en `main`, sin subir a App Store Connect):** modos: vacaciones, semana de pruebas y con calma. Con la semana de pruebas busca los ratos para estudiar cada una. Probada en el simulador con iOS 26.4; falta en iOS 17 (`ios-anteriores.yml`) y en un iPhone de verdad.
- **Build 85 (en `main`, sin subir a App Store Connect):** encargos: Focus busca en internet, comprueba las páginas y avisa. Probada en el simulador con iOS 26.4, también con Focus cerrado: llega el aviso y lleva al encargo. La búsqueda de verdad se probó desde el Mac, no con la clave de producción. Falta en iOS 17 (`ios-anteriores.yml`) y en un iPhone de verdad.
- **Build 84 (en `main`, sin subir a App Store Connect):** la pestaña Focus abre con «Decide», «Te averigüé» y «Sigo de cerca» en vez de una conversación vacía. Probada en el simulador con iOS 26.4; falta en iOS 17 (`ios-anteriores.yml`) y en un iPhone de verdad.
- **Build 83 (en `main`, sin subir a App Store Connect):** «Cumpleaños», en Ajustes, en «Lo que Focus sabe de ti» y hablando con Focus. Falta ver llegar uno de sus avisos en un iPhone de verdad.
- **Build 82 (en `main`, sin subir a App Store Connect):** «Temas que sigues», en Ajustes › Mensajes del día y hablando con Focus. Falta ver en un iPhone de verdad un mensaje que llegue por un tema.
- **Build 81 (en `main`, sin subir a App Store Connect):** «Más así» y «Menos así» en cada mensaje del día, también como botones de la notificación, y «Lo que te sirve y lo que no» en Ajustes. Falta tocarlos en una notificación de verdad en un iPhone.
- **Build 80 (en `main`, sin subir a App Store Connect):** los mensajes del día muestran el enlace a la página de donde salió lo que Focus averiguó en internet. La nota de privacidad y Ajustes cuentan que la búsqueda va sin nombre ni datos de la persona.
- **Build 79 (subida a App Store Connect el 24-12 a las 19:37, sin repartir):** la primera alarma. Después de aceptar el permiso, `AlarmManager.authorizationState` puede seguir en `.notDetermined`; Focus se fiaba de eso, no ponía la alarma y seguía diciendo que iba a sonar. Ahora vale lo que responde `requestAuthorization()` (`AlarmService.settled`). Y con los avisos apagados, la primera alarma pide también el permiso de notificaciones: si la pregunta de las alarmas no llega, queda la notificación que se repite. El simulador de iOS 27 no muestra esa pregunta (https://developer.apple.com/forums/thread/849449): ahí la alarma solo se puede probar en un iPhone.
- **Build 78 (subida a App Store Connect el 24-12 a las 12:16, sin repartir):** la barra para escribir, dictar o mandar una foto también está en Tareas y Agenda, y la respuesta sale ahí mismo. Al abrir Focus ya actualizado se cuenta qué cambió, solo lo que la persona no ha visto; queda en Ajustes › Novedades. El asistente no sabe qué día se está mirando: si la persona no lo dice, entiende hoy.
- **Build 77 (subida, nunca repartida):** la alarma suena también donde iOS no deja poner una de verdad (antes de iOS 26 o sin el permiso): ocho notificaciones seguidas con `alarma.caf` (28 s). La alarma de iOS lleva un respaldo un minuto después, que se quita al detenerla o posponerla (`StopFocusAlarmIntent`, `SnoozeFocusAlarmIntent`): en iOS 27 hay reportes de alarmas que llegan tarde (https://developer.apple.com/forums/thread/846063). Si falta el permiso de alarmas, una franja arriba lo dice y lleva a Ajustes. Con la agenda vacía, Hoy lo dice primero y «Lo importante» queda debajo. La meta «mi gente» pasa a llamarse «familia y amigos».
- **Build 76 («En pruebas» para «focus piloto» desde el 24-12-2026 a las 11:07):** igual a la 75, pero abre en iOS 17. **La 75 no se reparte:** se cerraba al abrirla en iOS 17.5 (`Symbol not found: ActivityKit.ActivityStyle.standard`). Apple anota ese tipo desde iOS 16.1 y en iOS 17 no existe, así que el compilador no avisa; ActivityKit queda enlazado como opcional (`OTHER_LDFLAGS = -weak_framework ActivityKit`, no quitarlo). Lo encontró `ios-anteriores.yml` antes de repartir.
- **Build 75 (en el iPhone del dueño y en App Store Connect, sin repartir):** aviso de la hora de salir, actividad en vivo en la pantalla de bloqueo y la isla dinámica, y metas con seguimiento. Cambia el texto del permiso de ubicación (`NSLocationWhenInUseUsageDescription`) y agrega `NSSupportsLiveActivities`. La ubicación va del iPhone a Apple Maps y no llega a nuestros servidores.
- **Build 74 (en `main`, sin subir a App Store Connect):** la persona elige cómo le habla Focus y cuánto le escribe; una foto pasa a la agenda (el texto se lee en el iPhone, la foto no se guarda ni se envía); Siri, Atajos, botón de acción y Centro de control; las respuestas se escriben palabra por palabra; las recomendaciones miran el pronóstico. Pide un permiso nuevo, el de la cámara (`NSCameraUsageDescription`), solo al tocar «Tomar una foto». No agrega tipos de datos a Privacidad de la app: el texto leído viaja como cualquier mensaje.
- **Build 67:** «En pruebas» en el enlace público de TestFlight desde el 23-12-2026 a las 16:38. Trae ondas con el nivel de voz al dictar y, del 65, un dibujo animado por actividad: [cómo funciona](DIBUJOS.md).
- **Build 64:** «En pruebas» en el enlace público de TestFlight desde el 23-12-2026 a las 13:48. Trae las conexiones, «Tareas», «Libre» y «Conóceme» (62 y 63, que no se distribuyeron). El 62 y el 63 se congelaban en iOS 18.6 al probarlos: [qué pasaba y cómo se comprobó](qa/voice-2026-12-22/README.md#build-64-hoy-se-congelaba-en-ios-18).
- **Build 61:** en `main` desde el 23-12-2026; en el enlace público de TestFlight desde esa mañana. Trae el dictado en vivo dentro del campo y corrige lo que encontró la revisión de iOS 17, 18 y 26, del iPhone chico y del cambio de cuenta; entre otras cosas, la app podía quedar congelada después de enviar: [detalle](qa/voice-2026-12-22/README.md). El 59 y el 60 no se distribuyeron.
- **Build 58:** subido el 22-12-2026 a las 21:46 y «En pruebas» en el enlace público desde las 22:15. Antes se repartió el 57, esa misma noche; el 55 y el 56 no se distribuyeron. Hay **dos** grupos llamados «focus piloto»: el del enlace es el externo. «Qué probar» de ese build está en español; la descripción y las notas de revisión de «Información para las pruebas» siguen siendo las del build 54: cambiarlas por las de arriba (avisos, alarmas y calendario) antes de la revisión.
- **En iOS 17 los builds hasta el 57 no pueden bajar la agenda del servidor** («No se pudo actualizar tu día»): quien tenga iOS 17 debe actualizar al 58. Lo que anotó sigue en su iPhone y al sincronizar no se borra. Antes de repartir un build, correr `gh workflow run ios-anteriores.yml` (iOS 17.5, 18.6 y 26.2; con `-f avisos=true`, los avisos y las alarmas suenan de verdad).
- Build 54 subido. TestFlight: textos para quienes prueban y notas de revisión. Se reutiliza el grupo externo «focus piloto», que ya tiene enlace público con 10 cupos.

### Preparar la cuenta sin afectar a usuarios existentes

1. Ejecutar `node scripts/create-review-account.mjs --dry-run`. Solo genera datos locales.
2. En el entorno privado del proyecto de Supabase, definir `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY` y una contraseña única de 12 a 128 caracteres en `APP_REVIEW_PASSWORD`. Evitar credenciales en la línea de comandos, en el repositorio y en capturas.
3. Solo al preparar la entrega, ejecutar `node scripts/create-review-account.mjs --apply`. Crea una cuenta nueva con acceso temporal de 120 días, seis eventos y cinco tareas de ejemplo. Si ya existe una cuenta, se interrumpe sin cambiar la contraseña.
4. Si la creación quedó incompleta, comprobar el UUID y la marca administrativa en Supabase Auth, definir `APP_REVIEW_USER_ID` y ejecutar `node scripts/create-review-account.mjs --resume`. Recupera únicamente los lotes ausentes de una cuenta verificada. Comprobar el inicio de sesión, la vigencia del plan y los datos antes de enviar.

### Capturas y decisiones previas al envío

Usar la compilación firmada y una cuenta de prueba. Capturar Hoy con un compromiso próximo, Tareas con la tarea completada, Agenda semanal, una propuesta de Focus pendiente y Hoy en modo oscuro. Evitar información personal y credenciales. Las capturas de la web no corresponden a la ficha de iPhone.

Contrastar correo, identificador de usuario, contenido del usuario, identificador del dispositivo e interacción con el producto con el manifiesto y los servicios activos. Revisar el cuestionario de edad, el copyright, los países y el precio con el titular. Verificar permisos, dictado, sincronización, avisos, eliminación de cuenta y acceso de revisión en un iPhone antes de distribuir.

## Evidencia y validación local

Inspección local: iOS mínimo 17, destino iPhone, versión **1.0 (34)**, permisos micrófono/voz/calendario, manifest de privacidad y App Group del widget. Los cinco plist de app/widget, privacidad y entitlements pasan plutil. El build 34 se compiló y firmó para desarrollo y se instaló sin borrar datos; iOS rechazó su lanzamiento porque el dispositivo estaba bloqueado. El build 33 anterior sí abrió. Esto no verifica distribución TestFlight/App Store ni dictado hablado.

Validación confirmada el 8 de septiembre: **95/95 XCTest** (`/tmp/focus-ux-native-tests-v3.log`), build físico (`/tmp/focus-ux-iphone-build-v3.log`) y **14/14 E2E Chrome** con IA simulada, más **560/560 pruebas Node** (`/tmp/focus-final-node-v17.log`). La prueba nativa de cancelar/denegar dictado pasó; borrar con swipe parcial/completo, Deshacer y relanzar pasó en claro y oscuro. Ver [evidencia y límites de UX](UX_INTELLIGENCE_PASS.md). Estos resultados locales no miden calidad ni latencia de OpenAI remoto.

QA visual web del arreglo `d627293`: selector de acceso y formulario de contraseña completos dentro de **753×657** y **390×844**, sin recortes; Volver y Cerrar operativos. El centrado usa un contenedor independiente de la animación. Se revisó el consentimiento OpenAI/chat y Anthropic/fotos en el preview, se canceló y no se envió el mensaje sintético. Las tres promesas generales de Deshacer/confirmación se sustituyeron por la distinción entre peticiones claras y propuestas que requieren revisión. Esta comprobación local no afirma que el arreglo esté publicado en producción.

Targets disponibles: FocusTests y FocusUITests. Desde el repositorio:

~~~sh
xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus \
  -destination 'platform=iOS Simulator,name=Focus 2.0 QA' test
npm run test:unit
~~~

Registrar resultado exacto, fecha, revisión y dispositivo; la existencia de un target no demuestra que pase. Evidencia de la reconstrucción: [README.md](README.md) y [qa/](qa/).

Criterios de aceptación:

- Primer inicio → Empezar → Hoy vacío, sin permisos; reinicio conserva acceso local.
- Crear/editar/completar/deshacer/eliminar tareas; comprobar persistencia tras reinicio.
- Editar evento conserva avisos, notas, subtítulo y estado. Evento 23:30–00:30 del día siguiente dura 60 minutos; término anterior al inicio no se guarda.
- Envío repetido, cancelación, propuesta, fallo de API y reintento no duplican acciones ni anuncian cambios inexistentes.
- Fallo de almacenamiento conserva formulario/borrador; eliminación fallida conserva el registro visible.
- Rechazo/revocación de consentimiento y permisos ofrecen recuperación; recuperar datos anteriores exige confirmar cantidad y destino.
- Cambio de cuenta no mezcla datos ni aplica respuestas pendientes.
- Verificar teclado, iPhone pequeño, texto grande, VoiceOver y claro/oscuro. Los controles principales siguen accesibles.

## Antes de distribuir

Pendiente de validación de distribución y recorridos externos:

1. Archivo Release firmado, entitlements efectivos de distribución y App Group/widget. Comprobar el siguiente número disponible en App Store Connect; el build 34 verificado aquí es de desarrollo.
2. OTP real: llegada, código incorrecto/expirado, reenvío, relanzamiento y renovación. No usar códigos fijos ni desactivar autenticación para revisión.
3. Cuenta de revisión válida y acceso que el titular pueda proporcionar y comprobar. El recorrido sin cuenta verifica la función local, no la IA externa.
4. Sincronización entre dispositivos, offline/reconexión y separación de cuentas. Eliminar una cuenta de prueba autorizada y confirmar el borrado.
5. Avisos locales y APNs en dispositivo: segundo plano, permisos denegados y desactivación en Ajustes. Verificar entorno APNs de distribución.
6. Política, términos y soporte disponibles; declaraciones de datos coherentes con build y proveedores.
7. Capturas reales con datos sintéticos de Hoy, Tareas, Agenda, resultado del asistente y modo oscuro. Retirar capturas antiguas.

No se certifican requisitos de Apple con estas comprobaciones locales; deben contrastarse con su documentación oficial vigente. Subir builds o publicar requiere autorización del titular.

**Con el Mac bloqueado no se sube nada.** Xcode no puede leer la clave guardada, responde «Failed to Use Accounts» y además saca la cuenta de su lista, así que el titular tiene que iniciar sesión otra vez (25-12-2026). Antes de `xcodebuild -exportArchive`, comprobar que `ioreg -n Root -d1` no diga `"CGSSessionScreenIsLocked"=Yes`. Armar la build e instalarla en un iPhone sí funcionan.

## Comprobación de distribución — 21 de diciembre de 2026 (build 51)

Hecha en el Mac del titular, sin subir nada y sin tocar la cuenta de Apple Developer.

- **Desde el 25-12-2026, archivar desde una copia limpia del commit** (`git archive <commit> ios-native | tar -x -C <carpeta>`): con Xcode abierto en la carpeta del repo, `xcodebuild` se queda esperando para siempre en esa misma carpeta.
- **Archivo Release:** `xcodebuild -project ios-native/Focus.xcodeproj -scheme Focus -configuration Release -destination "generic/platform=iOS" archive`, sin `-allowProvisioningUpdates`, termina en `ARCHIVE SUCCEEDED`. Contiene Focus 1.0 (51), solo iPhone, iOS 17.0 mínimo, 5,8 MB, el widget `FocusWidgetExtension` (51), los dos `PrivacyInfo.xcprivacy` y el App Group `group.me.usefocus.app` en la app y en el widget. Está firmado con Apple Development, como todo archivo antes de exportar: por eso muestra `aps-environment=development` y `get-task-allow=true`. Los valores de distribución solo se ven en la exportación para App Store.
- **Firma de distribución:** el Mac tiene un certificado Apple Distribution. El perfil de App Store de `me.usefocus.app` que hay en el Mac es del 5 de mayo, anterior al widget, y no incluye el App Group. No hay perfil de App Store para `me.usefocus.app.FocusWidget`. Al distribuir, Xcode tiene que regenerar el primero y crear el segundo (firma automática en «Distribute App»). Eso cambia la cuenta de Apple Developer: lo hace o lo autoriza el titular.
- **Lo que Apple revisa dentro de la app:** eliminar cuenta en Ajustes, consentimiento de IA por cuenta, «Reportar respuesta», textos de permiso de micrófono, voz y calendario, `ITSAppUsesNonExemptEncryption=false`, ícono de 1024 sin transparencia y ninguna compra ni plan de pago visible. Comprobado en el código y en el archivo, no en un recorrido de revisión.
- **Web:** soporte, privacidad y términos responden 200 en `www.usefocus.me`. `/api/focus-assistant?health=1` responde `warn` (ver [la batería del asistente](qa/assistant-battery-2026-12-21.md)). Vercel no registra errores de ejecución en los últimos siete días.
- **Asistente:** la batería de 25 peticiones reales no llegó al modelo porque OpenAI rechaza la clave local. Detalle y forma de repetirla en [qa/assistant-battery-2026-12-21.md](qa/assistant-battery-2026-12-21.md).

**Revisión final del mismo día (servidor `34e0064`, la app sigue en el build 51):**

- **IA en producción:** OpenAI acepta la clave y da acceso al modelo del chat; lo comprueba el chequeo diario sin costo. El saldo de la cuenta de OpenAI no se comprueba.
- **Mensajes por persona (decisión del titular):** 30 al día en el plan gratis, en `api/_lib/usageLimits.js`. Antes eran 20 mensajes y solo 10 con acciones; pasado ese segundo tope se pagaba al modelo y se descartaba el resultado. Al llegar al tope, la app dice cuántos eran y a qué hora vuelven: medianoche UTC, 21:00 en Chile en horario de verano. Un mensaje que falla también cuenta.
- **Costo por mensaje:** entre US$0,0004 y US$0,0009 para uno normal y cerca de US$0,002 para uno largo; para planificar, US$0,001. Sale del tamaño de las 25 peticiones de la batería, con tokens estimados por longitud, y de la [tarifa de OpenAI](https://developers.openai.com/api/docs/pricing) (US$0,20 de entrada, US$0,02 en caché y US$1,20 de salida por millón). La medición real de septiembre dio US$0,00023 a US$0,00062. La cifra anterior de US$0,002 estaba sobrestimada.
- **Tope total (aprobado por el titular el 21-12):** US$1 al día y US$15 en 30 días para todos los usuarios juntos (`api/_lib/novaAdmission.js`), cerca de 1.000 mensajes al día y 15.000 al mes. Con 30 personas son unos 16 mensajes diarios por persona durante todo el mes. Al agotarse, el asistente deja de responder para todos. Cada persona tiene además un tope de US$0,15 al día y US$1,50 al mes. El chequeo diario muestra los topes activos en producción.

| Tope diario | 30 personas, uso medio (25 % del tope) | 30 personas, todas al máximo cada día |
|---|---|---|
| 20 mensajes | US$4,50 al mes | US$18 al mes |
| **30 mensajes** | **US$6,80 al mes** | **US$27 al mes** |
| 40 mensajes | US$9 al mes | US$36 al mes |

- **Páginas públicas:** soporte ya dice que la cuenta se elimina en la app; términos ya no habla de acceso anticipado.
- **Requisito de Apple:** hoy basta el SDK de iOS 26 (Xcode 26.6 instalado); el de iOS 27 se exige [desde abril de 2027](https://developer.apple.com/support/upcoming-requirements/).
- **Nombre:** sin coincidencias visibles de «Focus: agenda y asistente» en las búsquedas de App Store de Chile, México, España y Estados Unidos. Solo App Store Connect confirma que esté libre.
- **Capturas:** las cinco de 6,9″ están en [`app-store/screenshots-6.9/`](app-store/screenshots-6.9/).

Las respuestas de privacidad se publicaron el 22-12 y el build 54 está en TestFlight con enlace público. Sigue pendiente y es del titular: los datos de contacto y la cuenta de revisión (`scripts/create-review-account.mjs`), y probar por TestFlight el inicio de sesión con código, los avisos con la app cerrada, el widget y la eliminación de una cuenta de prueba. El envío a revisión se hace solo con su visto bueno.

## Privacidad: contraste local del 7 de septiembre de 2026

- `Focus/PrivacyInfo.xcprivacy` declara `CA92.1` para UserDefaults privados y `1C8F.1` para el snapshot App Group. `FocusWidget/PrivacyInfo.xcprivacy` declara `1C8F.1` y está en Resources del widget. Apple distingue [datos privados y datos del mismo App Group](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype) y explica la [inclusión del manifiesto en el target](https://developer.apple.com/documentation/bundleresources/adding-a-privacy-manifest-to-your-app-or-third-party-sdk).
- La app declara `DeviceID` por el token APNs persistido con `user_id` en `api/push.js`, y `ProductInteraction` por las peticiones de IA persistidas con cuenta, función, modelo y uso en `api/_lib/aiUsageTracking.js`. Clasificación basada en las [categorías oficiales de datos](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatype): vinculadas a la cuenta, para funcionamiento, sin tracking. Los contadores de `FocusTelemetry` y el snapshot del widget permanecen en el dispositivo; Apple distingue ese procesamiento de la [recolección fuera del dispositivo](https://developer.apple.com/app-store/app-privacy-details/).
- La política local distingue iOS/web, modo sin cuenta, recuperación explícita, memoria local, dictado en el dispositivo, contexto enviado a IA, consentimiento revocable y el snapshot de los widgets (títulos y horarios de eventos Focus y EventKit de los próximos días, pendientes sin hacer y el nombre de saludo; build 49). El widget no hace peticiones de red; Nova no incluye los eventos EventKit en su contexto remoto actual. Modificar `public/privacidad.html` no publica la política.
- Los avisos personalizados (build 50) son notificaciones locales armadas en el iPhone. El título, la nota, el lugar, el estilo y el nombre de saludo viajan dentro de la propia notificación para que «Posponer» pueda volver a escribirla; no salen del dispositivo ni llegan al backend. El resumen de la mañana cuenta actividades de Focus y de EventKit y pendientes, y muestra el título de la primera. No cambia qué datos se recogen ni con quién se comparten, así que `public/privacidad.html` no se tocó.
- Las costumbres (build 51) se deducen en el iPhone a partir de la agenda que la app ya tiene; no se guardan aparte, no se envían al servidor y no entran en el contexto del asistente. El nombre que se pregunta en «Primeros pasos» es el mismo de Ajustes → Sobre ti y se guarda solo en el iPhone. `public/privacidad.html` no cambió: no se recoge ni se comparte nada nuevo.
- La fuente de entitlements conserva `aps-environment=development`. Verificar el valor **efectivo del archivo firmado** y el entorno comunicado al backend: Apple indica que el [perfil de distribución y TestFlight usan production](https://developer.apple.com/documentation/bundleresources/entitlements/aps-environment). El App Group coincide entre app y widget, pero aquí no se verificó su registro ni su firma.
- Antes de distribuir faltan corroborar los proveedores realmente habilitados, regiones/retención y condiciones aplicables a las cuentas de servicio, ajustes de entrenamiento o retención, logs del hosting, y las respuestas de privacidad de App Store Connect. Las afirmaciones contractuales preexistentes de la política no se certifican con una lectura de código. Validar la eliminación con una cuenta de prueba autorizada y el esquema desplegado; no se ejecutó contra una cuenta real.

## Revisión de IA y privacidad — 8 de septiembre de 2026

La migración de chat de esta rama está preparada para OpenAI exclusivamente: Luna, Terra y Sol, con Focus como nombre visible del asistente (antes Hilante). Actualizar `.env.example`, la política HTML o el consentimiento no modifica por sí solo Vercel ni publica el backend. Antes de distribuir, comprobar las migraciones de admisión y presupuestos de la versión, los secretos canónicos y el runtime efectivo en el destino. Anthropic se conserva únicamente para fotos. DeepSeek y Google/Gemini no participan en solicitudes de chat de esta versión; los adaptadores de investigación no habilitan proveedores en producción.

- Fotos web: Anthropic, con consentimiento antes del envío, vista previa y confirmación de importación; 4 imágenes y 4 millones de caracteres base64 en total. Admisión, reserva y conciliación del gasto usan el presupuesto compartido. No se guarda la foto original en la base de datos de Focus.
- La transcripción de audio del servidor permanece pausada hasta poder verificar duración y reservar su coste. El dictado nativo exige reconocimiento en el dispositivo. El dictado web usa SpeechRecognition del navegador, por lo que no se presenta como procesamiento necesariamente local.
- El servidor conserva temporalmente respuestas y propuestas para recuperar un resultado sin volver a cobrar una llamada o aplicar cambios repetidos. Esto puede incluir texto o memorias propuestas; la política ya lo distingue del historial local y del registro numérico de costes.
- El replay caduca lógicamente a las 24 horas. El borrado físico ocurre al admitir nuevas solicitudes o ejecutar `focus_ai_purge_replays()`. No hay garantía de borrado físico a las 24 horas durante periodos sin tráfico; programar/verificar la limpieza operativa antes de anunciar esa garantía.
- Las condiciones efectivas de retención, regiones y uso de datos de las cuentas de OpenAI (chat) y Anthropic (fotos) siguen pendientes de corroboración operativa. `store: false` no certifica ausencia de registros del proveedor. No se certificó cumplimiento legal ni se desplegó esta revisión mediante cambios de documentación.
- El consentimiento se presenta de nuevo con `focus_ai_consent_v2` en web y `novaAIConsent.v3` por cuenta en iOS. El aviso distingue OpenAI para chat de Anthropic para fotos web. La hoja iOS describe únicamente su chat con OpenAI y su dictado local. Los permisos anteriores se conservan en sus claves antiguas sin habilitar la nueva versión del aviso.
- El widget web aplica creaciones y ediciones validadas directamente, con comprobación del elemento vigente y recibo de persistencia local. Las propuestas explícitas, los borrados y los cambios de memoria siguen en revisión. Verificación local: `node --test tests/assistant-web-contract.test.js` (14/14) y `FOCUS_PLAYWRIGHT_CHANNEL=chrome npx playwright test tests/e2e/nova.spec.js --project=chromium-desktop --workers=1 --max-failures=1` (10/10, 49 s). Chrome instalado con perfil temporal, respuestas de IA simuladas y HTTP externo bloqueado. Incluye creación→edición directa→borrado confirmado, fallo de almacenamiento sin falso recibo y consentimiento anterior insuficiente para el nuevo aviso y rechazo del backend antiguo antes de enviar el chat; no verifica APIs remotas ni persistencia de Supabase.

Fuentes técnicas del límite de fotos y contrato de salida: [visión de Anthropic](https://platform.claude.com/docs/en/build-with-claude/vision) y [salidas estructuradas](https://platform.claude.com/docs/en/build-with-claude/structured-outputs), consultadas el 8 de septiembre de 2026. El formato estricto requiere igualmente validar fechas, tipos, número de resultados, rechazos y truncamientos en Focus.

### Consolidación de fotos y voz — decisión del 8 de septiembre de 2026

Se mantiene el análisis de fotos con `claude-haiku-4-5-20251001` y el dictado iOS en el dispositivo. Esto conserva las rutas existentes mientras se migra el chat. No se ha demostrado que una alternativa OpenAI mejore la extracción de horarios españoles ni la transcripción de voz de Focus: no se ejecutó una comparativa pagada de estas modalidades en esta revisión.

| Criterio | Fotos: Haiku actual / Luna candidata | Voz: iOS actual / transcripción OpenAI candidata |
|---|---|---|
| Capacidad | Ambas APIs admiten imágenes. Luna admite salida estructurada; esto permite evaluar el mismo contrato de vista previa, sin cambiarlo por texto libre. | Luna no admite audio. La consolidación de voz requeriría un modelo y endpoint de transcripción adicionales. |
| Calidad | Falta medir títulos, fechas, horas omitidas, texto pequeño y capturas inclinadas con las mismas imágenes sintéticas. No se deduce calidad de la marca ni del precio. | Falta medir español chileno, ruido, nombres propios y correcciones frente al reconocimiento del dispositivo. |
| Coste | Luna publica US$0,20 de entrada y US$1,20 de salida por millón de tokens de texto; la reserva de imágenes exige su cálculo de tokens específico. No es un coste medido por foto. | El dictado actual no genera llamadas pagadas de IA. OpenAI añade coste de audio y reserva por duración; no se ha calculado un ahorro frente a una ruta local. |
| Latencia y privacidad | P50/P95 no medidos. Consolidar eliminaría un destinatario de imágenes, pero exige comprobar las condiciones de la cuenta y la retención de la API. | P50/P95 no medidos. Sustituir reconocimiento local añadiría transferencia de audio y dependencia de red. |
| Complejidad y siguiente paso | Comparar Luna y Haiku con iguales límites, validador, presupuesto y corpus antes de cambiar el proveedor. Mantener consentimiento de Anthropic mientras fotos lo use. | Mantener SFSpeech con reconocimiento local obligatorio. No reabrir `/api/transcribe` hasta tener admisión, duración acotada y evidencia de utilidad. |

Fuentes oficiales consultadas: [modelo GPT-5.6 Luna](https://developers.openai.com/api/docs/models/gpt-5.6-luna), [imágenes y visión de OpenAI](https://developers.openai.com/api/docs/guides/images-vision), [GPT-4o Mini Transcribe](https://developers.openai.com/api/docs/models/gpt-4o-mini-transcribe), [controles de datos de OpenAI](https://developers.openai.com/api/docs/guides/your-data), [visión de Anthropic](https://platform.claude.com/docs/en/build-with-claude/vision) y [reconocimiento en el dispositivo de Apple](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition). Capacidad publicada no equivale a acceso de la cuenta, calidad comparada ni verificación en producción.
