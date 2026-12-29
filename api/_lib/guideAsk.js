// «¿Cómo hago para que no me escribas tanto?», «¿puedo tener esto en el calendario del trabajo?»: preguntan por la app. Sin un
// mapa, la IA inventaba rutas («Ajustes → Apariencia») o decía que no se podía algo que la app ya hace.
// Los nombres entre «» son los que se leen en el iPhone: `tests/guide.test.js` los busca en el código de la app.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

/** La primera versión con los Ajustes de ahora: antes las páginas se llamaban de otra forma. */
const FIRST = 99

const does = '(?:hag|hac|pong|pon|cambi|sac|quit|borr|elimin|apag|prend|enciend|activ|desactiv|conect|desconect|agreg|anad|ve|edit|muev|mov|us|funciona|configur|compart|sincroni|instal|actualiz|habl|mand|envi|dict|repit|repet|deshac|deshag|recuper|logr|consig|eleg|elij|aument|agrand|achic|silenci|paus|cierr|cerr|inici|entr|dej|orden)\\w*'
const SCREEN = '(?:app|aplicacion|pantalla|focus|inicio)', LOADED = '(?:satur|abrum|maread|marea|confus|confund|complicad|enredad|recargad|muchas cosas|demasiad)'
/** Pregunta cómo o dónde, o no lo logra. */
const HOW = new RegExp(`\\b(?:como (?:(?:se|te|me|lo|la|le|los|las|puedo|podria|puede|debo|hago para|hago que|hacer para|hacer que) )*${does}|(?:a|de|en)? ?donde\\b|no (?:entiendo|encuentro|veo|puedo|logro|se (?:como|donde|usar|ocupar)|me deja)|como se (?:si|cuando|que)\\b|${SCREEN}\\b.*\\b${LOADED}|${LOADED}.*\\b${SCREEN}\\b|no (?:me |te |se )?(?:lleg|suen|aparec|sal[eg]|funcion|sincroniz|avis)\\w*|para que sirve|que (?:puedes|sabes|puede|se puede) hacer|explica\\w*|ensename|ayudame a (?:usar|entender))`)
/** Pregunta si se puede. «¿Puedo mover la reunión?» también es un pedido: solo cuenta para lo que la IA no hace por ella. */
const CAN = /\b(?:se pued[ea]n?|puedo|podria|es posible|hay (?:alguna )?(?:forma|manera|opcion)|existe|tienes? (?:app|version|widget)|funciona (?:en|con|sin))\b/

/** Pregunta qué es, por qué o quién: solo para las líneas que lo contestan. */
const WHAT = /\b(?:que (?:es|son|significan?|quiere decir)|para que (?:es|son|sirven?)|por que|quien(?:es)?|alguien|es segur[oa]|cuando (?:me )?(?:vas a avisar|avisas))\b|^\W*porque\b/

/** El segundo interruptor cambió de nombre en la 119: Focus ya no da consejos cuando escribe primero. */
const WRITES = daily => `Cuánto le escribes sin que te hable: Ajustes › «Cuándo te escribe» › «Cuánto», desde «Solo cuando le hablo» hasta «Hasta tres al día»; ahí también se apagan «Durante el día» y «${daily}». Ya no le mandas consejos: le preguntas algo, le ofreces ayuda o le cuentas un hecho que averiguaste. No es lo mismo que contestar más corto`

// [cuándo viene al caso, qué hay, { how: solo si pregunta cómo o dónde, what: también si pregunta qué, por qué o quién, since: desde qué versión, before: lo que hay en las anteriores }]
const LINES = [
  [/\bno se (?:usar|ocupar|como (?:usar|ocupar|funciona))|\b(?:como|que) (?:funciona|se usa|haces|puedes hacer|sabes hacer)\b(?! (?:el|la|los|las) )|\bno entiendo\b.{0,40}\b(?:app|aplicacion|focus|funciona|esto|nada)\b|\b(?:explica\w*|ensena\w*).{0,30}\b(?:app|aplicacion|focus|funciona|usar\w*|esto)\b|\bpara que sirve (?:esto|la app|esta app|focus)\b/,
    'En simple: te escribe o te dicta lo que tiene («mañana dentista a las 4»), tú lo anotas y le avisas a tiempo. Hoy: lo de hoy. Tareas: lo pendiente. Agenda: los demás días. Focus: tus propuestas y lo que te encarga buscar. La bienvenida se repite en Ajustes › «Cómo funciona Focus». Explica máximo tres ideas, cortas, y termina invitándola a probar una con algo suyo', { how: true }],
  [new RegExp(`${SCREEN}\\b.*\\b${LOADED}|${LOADED}.*\\b${SCREEN}\\b|\\bmas (?:simple|sencill)|\\bmenos cosas\\b`),
    'Para ver menos: Hoy muestra una sola cosa de Focus a la vez, en una línea que se abre al tocarla y se puede descartar. Con Ajustes › «Cuándo te escribe» › «Solo cuando le hablo» dejas de proponerle cosas. No hay otra forma de esconder partes de la pantalla',
    { since: 115, before: 'Para ver menos: con Ajustes › «Cuándo te escribe» › «Solo cuando le hablo» dejas de proponerle cosas. La próxima actualización de la app muestra mucho menos en Hoy' }],
  [/\bencargos?\b/, 'Encargos, en la pestaña Focus: lo que tú buscas o comparas por ella en internet (precios, lugares, trámites) cuando te lo pide; le avisas cuando está («me pides algo, lo busco y te aviso»). No son sus tareas', { what: true }],
  [/\bpestanas?\b|\bparte de focus\b|\bseccion(?:es)?\b/, 'Pestaña Focus: arriba, lo que le propones para que decida; debajo, Encargos, Cumpleaños, Metas y Temas; y la conversación entera contigo. Las otras: Hoy (lo de hoy), Tareas (lo pendiente) y Agenda (los demás días)', { what: true }],
  [/\blo importante\b/, '«Lo importante», en Hoy: sus tareas con fecha de hoy o atrasadas, y las de prioridad alta', { what: true }],
  [/\blo que te (?:digo|dije|cuento|escrib\w*|anot\w*|pid\w*)\b|\b(?:queda|quedo|guarda\w*) lo que\b/, 'Lo que anota queda a la vista: con hora, en Hoy o en Agenda; sin hora, en Tareas. Lo conversado, en la pestaña Focus', { how: true }],
  [/\bavis(?!al[eo]s?\b)\w*|\bnotific\w*|\balert\w*|\brecordatorios?\b/,
    'De fábrica, toda actividad con hora avisa 10 minutos antes y a la hora, y una tarea con hora, 30 minutos antes: no digas que no tiene avisos. Se cambia para todo en Ajustes › «Avisos» › «Cuándo» («10 minutos antes y a la hora», «A la hora» o «Solo si lo pido»; para todo no hay otra). Otro aviso en una sola actividad: tocarla › «Aviso», o pedírtelo al anotarla. En «Avisos» están también «Resumen de la mañana» y «Avisarme cuándo salir»', { what: true }],
  [/\bno (?:me |te |se )?(?:lleg|suen|aparec|sal[eg]|avis|funcion)\w*(?=.*\b(?:avis|notific|alert|recordatori|alarma))|\b(?:avis|notific|alert|recordatori|alarma)\w*.*\bno (?:me |te |se )?(?:lleg|suen|aparec|sal[eg]|funcion)\w*/,
    'Si no llegan: Ajustes del iPhone › Notificaciones › Focus › «Permitir notificaciones», revisar que no esté en No molestar ni en un modo de concentración, y en Focus, Ajustes › «Avisos» › «Avisarme de lo que tengo»'],
  [/\balarmas?\b|\bdespert\w*|\bdespiert\w*|\bsuene\b/,
    'Alarma, que suena aunque el iPhone esté en silencio (desde iOS 26): tocar la actividad › «Aviso» › «Que suene como alarma», o pedírtela: «despiértame a las 7»'],
  [/\bmensajes?\b|\bescrib(?:as|es|a|an|ir|irme)\b|\bmolest\w*|\bconsejos?\b|\bpropuestas?\b|\bsugerencias?\b|\bhables? tanto\b/,
    WRITES('Un aviso sobre tu día'), { what: true, since: 119, before: WRITES('Un consejo al día') }],
  [/\btono\b|\bcomo (?:me )?(?:hablas|respondes)\b|\b(?:hables|respondas|contestes)\b|\bmas (?:cercan|seri|formal|direct|carinos|firme)\w*/, 'Cómo hablas: Ajustes › «Cómo te habla»: «Directo», «Cercano», «Exigente» o «Estratégico»'],
  [/\bcolou?r(?:es)?\b|\bicono\b|\bapariencia\b|\bmorad[oa]\b/, 'Color de la app y su ícono: Ajustes › «Color e ícono»'],
  [/\b(?:oscur|noctur)\w*|\bmodo (?:clar|noche|dia)\w*|\bfondo (?:blanc|negr|clar)\w*|\btema (?:clar|oscur|de la app)\w*/, 'Claro u oscuro: Ajustes › «Tema»'],
  [/\bwidgets?\b|\bpantalla (?:de inicio|principal)\b/,
    'Widget: mantener presionado un espacio vacío de la pantalla de inicio › «Editar» (en iPhone más antiguos, «+») › «Agregar widget» › Focus. Hay dos: «Hoy» y «Tareas», donde se marcan sin abrir la app'],
  [/\bpantalla (?:de )?bloque\w*|\bcuenta regresiva\b|\bisla\b|\bactividad(?:es)? en vivo\b/,
    'La tarjeta de la pantalla de bloqueo con lo que viene: se enciende o se apaga en Ajustes › «Avisos» › «Mostrar lo de ahora». Deslizarla hacia la izquierda la quita solo esa vez', { what: true }],
  [/\btareas?\b|\bpendientes?\b/, 'Hoy muestra solo las tareas de hoy; las demás están en Tareas, y las que no tienen día, en «Sin fecha»', { how: true, what: true }],
  [/\b(?:borr|elimin|quit|cambi|edit|muev|mov|mod|corri|correg)\w*.*\b(?:actividad|evento|reunion|cita|clase|tarea|hora|dia|aviso)\w*|\bdeshac\w*|\bdeshag\w*|\brecuper\w*/,
    'A mano: tocar la actividad o la tarea abre todo (día, hora, aviso, «Repetir») y se guarda con «Guardar». Para borrarla, deslizarla hacia la izquierda en Hoy o en Tareas › «Eliminar»; en Agenda, los tres puntos. «Deshacer» sale abajo unos segundos. También puede decírtelo y lo haces tú', { how: true }],
  [/\brepit\w*|\brepet\w*|\btodas las semanas\b/, 'Que algo se repita: tocarlo › «Repetir», o decírtelo («yoga todos los martes a las 7»)', { how: true }],
  [/\bagenda\b|\b(?:el|del) mes\b|\bvista\b/, 'En Agenda, arriba, se elige «Semana», «Mes» o «Libre» (sus ratos libres)', { how: true }],
  [/\bcalendarios?\b|\bgoogle\b|\boutlook\b|\bicloud\b|\bexchange\b|\bteams\b|\bsincroni\w*|\bcompart\w*/,
    'Para ver aquí lo de su calendario: Ajustes › «Conexiones» › «Tu calendario»; Google y Outlook aparecen si esa cuenta está en el Calendario del iPhone. Para que lo que anota en Focus quede en otro calendario (el del trabajo, uno compartido): ahí mismo, «Copiar en», y se elige cuál. Se copian sus actividades, no sus tareas; lo que cambie en Focus cambia allá, y no al revés',
    { since: 115, before: 'Para ver aquí lo de su calendario: Ajustes › «Conexiones» › «Tu calendario»; Google y Outlook aparecen si esa cuenta está en el Calendario del iPhone. Copiar lo de Focus en otro calendario viene en la próxima actualización de la app' }],
  [/\bsabes? (?:de|sobre) mi\b|\brecuerdas\b|\bmemorias?\b|\bconoc(?:es|er|erme|ido)\b/, 'Lo que sabes de la persona: Ajustes › «Lo que sabe de ti»; ahí lo corrige, lo borra o te cuenta más'],
  [/\bmetas?\b|\bobjetivos?\b/, 'Metas (hacer algo varias veces por semana): Agenda › «Libre», o Ajustes › «Lo que sabe de ti» › «Tus metas»'],
  [/\btemas? (?:que|de)\b|\bseguir a (?:mi|un)\b|\bequipo\b/, 'Temas que sigues en internet (su equipo, un artista): Ajustes › «Cuándo te escribe» › «Temas que sigues»'],
  [/\bcumple\w*/, 'Cumpleaños: Ajustes › «Cumpleaños», o decírtelo'],
  [/\blugar(?:es)?\b|\bubicacion\b|\bal (?:llegar|salir)\b/, 'Avisos al llegar o al salir de un lugar: decírtelo («cuando llegue a la casa, recuérdame…»). Los lugares quedan en Ajustes › «Tus lugares»'],
  [/\b(?:mi|la|una|otra) cuenta\b(?! regresiva)|\b(?:cerrar|iniciar|cierro|inicio) sesion\b|\bmi nombre\b|\bme llam\w+\b|\bdarme de baja\b/,
    'Su nombre, su cuenta, «Cerrar sesión» y «Eliminar cuenta» (borra todo y no se puede deshacer): Ajustes › arriba, donde sale su nombre'],
  [/\bcomputador\w*|\bcompu\b|\bpc\b|\bmac\b|\bordenador\b|\bnotebook\b|\blaptop\b|\bnavegador\b|\bweb\b|\bandroid\b/,
    'En el computador, o en un teléfono Android: usefocus.me/app en el navegador, con la misma cuenta. Ahí están su agenda y sus tareas; esta conversación y lo que sabes de la persona quedan en el iPhone'],
  [/\breloj\b|\bapple watch\b|\bwatch\b/, 'No hay app para el Apple Watch; los avisos del iPhone llegan igual al reloj'],
  [/\bsiri\b|\bboton de accion\b|\bcentro de control\b|\batajos?\b/,
    'Con Siri: «Oye Siri, dile a Focus», «Oye Siri, qué tengo hoy en Focus» u «Oye Siri, hablar con Focus». El botón de acción se explica en Ajustes › «Siri y botón de acción»'],
  [/\bdict\w*|\bmicrofono\b|\bpor voz\b|\bfotos?\b|\bcamara\b|\bimagen(?:es)?\b/, 'En la barra de abajo: el micrófono para dictarte, y la cámara para que leas una foto de un horario, una invitación o una lista'],
  [/\bconcentr\w*|\bsesion(?:es)? de foco\b|\bpomodoro\b|\btemporizador\b|\bcronometro\b/, 'Un rato para concentrarse, con reloj: Hoy › «+» › «Sesión de foco»'],
  [/\bvacacion\w*|\bmodo (?:pruebas|examen\w*|calma|vacaciones)\b/, 'Para que escribas distinto por unos días: Ajustes › «Vacaciones, pruebas o calma»'],
  [/\bprivacidad\b|\bprivad[oa]\b|\bmis datos\b|\binteligencia artificial\b|\bes segur[oa]\b|\b(?:quien(?:es)?|alguien|otros|otras personas) (?:mas )?(?:pued\w* (?:ver|leer|mirar|saber|entrar)|ven?|leen?|miran?)\b/,
    'Lo que te escribe va a OpenAI para que puedas responder, con lo que haga falta de su agenda. La conversación y lo que sabes de la persona se guardan en su iPhone; con una cuenta, su agenda y sus tareas quedan además en ella. Nadie más que use Focus lo ve. Se apaga, y se lee completo, en Ajustes › «Privacidad»', { what: true }],
  [/\bsin (?:internet|conexion|datos|senal|wifi|red)\b|\bmodo avion\b|\boffline\b/, 'Sin internet se puede ver, anotar y cambiar todo a mano, y los avisos llegan igual; para contestar, tú necesitas internet'],
  [/\bletras?\b|\btamano\b|\bmas grande\b/, 'El tamaño de la letra es el del iPhone: Ajustes del iPhone › Pantalla y brillo › Tamaño del texto'],
  [/\bnovedades\b|\bactualiz\w*|\bversion\b/, 'Lo nuevo de cada versión: Ajustes › «Novedades»; el número está en Ajustes › «Versión»'],
]

/** Lo que hay de verdad en la app sobre lo que pregunta. En la web todo está en otra parte: ahí no se agrega. */
export const guideFor = (message, build) => {
  const text = norm(message), how = HOW.test(text), can = how || CAN.test(text), what = WHAT.test(text)
  if (!(build >= FIRST) || text.length > 400 || !can && !what) return []
  return LINES.filter(([on, , only]) => (how || can && !only?.how || what && only?.what) && on.test(text))
    .map(([, line, only]) => only?.since > build ? only.before : line).slice(0, 5)
}

/** Va justo antes del mensaje, solo si viene al caso. */
export const guideNote = (message, build) => {
  const lines = guideFor(message, build)
  return lines.length ? ` Si pregunta cómo se usa Focus, esta app, esto es lo que hay de verdad (a Ajustes se entra con el engranaje de arriba, en Hoy): ${lines.join('. ')}. Contesta solo lo que preguntó, en una o dos frases, con esos nombres tal cual, sin negritas. No inventes otra ruta ni otra opción, ni digas que no se puede algo de esta lista; lo que no esté aquí, dilo con franqueza.` : ''
}
