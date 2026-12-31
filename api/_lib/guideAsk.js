// «¿Cómo hago para que no me escribas tanto?», «¿puedo tener esto en el calendario del trabajo?»: preguntan por la app. Sin un
// mapa, la IA inventaba rutas («Ajustes → Apariencia») o decía que no se podía algo que la app ya hace.
// Los nombres entre «» son los que se leen en el iPhone: `tests/guide.test.js` los busca en el código de la app.
const norm = text => String(text || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase()

/** La primera versión con los Ajustes de ahora: antes las páginas se llamaban de otra forma. */
const FIRST = 99

const does = '(?:hag|hac|pong|pon|cambi|sac|quit|borr|elimin|apag|prend|enciend|activ|desactiv|conect|desconect|agreg|anad|ve|edit|muev|mov|us|funciona|configur|compart|sincroni|instal|actualiz|habl|mand|envi|dict|repit|repet|deshac|deshag|recuper|logr|consig|eleg|elij|aument|agrand|achic|silenci|paus|cierr|cerr|inici|entr|dej|orden|empiez|empez|comienz|import|export|imprim|invit|contact|report|busc|crear|traig|traer|met[eo]|peg[ao]|pas[oa]|acept|rechaz|llam|marc|marq|desmarc|desmarq|complet|tach|devuelv|devolv|doy\\b|dar\\b)\\w*'
const SCREEN = '(?:app|aplicacion|pantalla|focus|inicio)', LOADED = '(?:satur|abrum|maread|marea|confus|confund|complicad|enredad|recargad|muchas cosas|demasiad)'
/** Pregunta cómo o dónde, o no lo logra. */
const HOW = new RegExp(`\\b(?:como (?:(?:se|te|me|lo|la|le|los|las|puedo|podria|puede|debo|hago para|hago que|hacer para|hacer que) )*${does}|(?:a|de|en)? ?donde\\b|no (?:entiendo|encuentro|veo|puedo|logro|se (?:como|donde|usar|ocupar)|me deja)|como se (?:si|cuando|que)\\b|${SCREEN}\\b.*\\b${LOADED}|${LOADED}.*\\b${SCREEN}\\b|no (?:me |te |se )?(?:lleg|suen|aparec|sal[eg]|funcion|sincroniz|avis|escuch)\\w*|para que sirve|como (?:llego|llegamos|llegar|me voy) (?:a|al|hasta)\\b|que (?:puedes|sabes|puede|se puede) hacer|explica\\w*|ensename|ayudame a (?:usar|entender))`)
/** Pregunta si se puede. «¿Puedo mover la reunión?» también es un pedido: solo cuenta para lo que la IA no hace por ella. */
const CAN = /\b(?:se pued[ea]n?|puedo|podria|es posible|hay (?:alguna |una )?(?:forma|manera|opcion|version|app)|existe|tienes? (?:app|version|widget)|funciona (?:en|con|sin)|(?:te|se) conectas? (?:con|a))\b/

/** Pregunta qué es, por qué, quién, cuánto o qué versión: solo para las líneas que lo contestan. */
const WHAT = /\b(?:que (?:es|son|significan?|quiere decir|version|cambio|(?:hay|trae|tiene|viene) (?:de )?nuevo)|cuanto (?:cuesta|vale|sale)|cuant[oa]s (?:mensajes|preguntas|cosas)|(?:es|eres) grat\w+|hay que pagar|se paga|(?:tienes?|hay) (?:un |algun )?limites?|(?:se )?pierd[eo]n?|para que (?:es|son|sirven?)|por que|quien(?:es)?|alguien|es segur[oa]|cuando (?:me )?(?:vas a avisar|avisas))\b|^\W*porque\b/

/** El segundo interruptor cambió de nombre en la 119: Focus ya no da consejos cuando escribe primero. */
const WRITES = daily => `Cuánto le escribes sin que te hable: Ajustes › «Cuándo te escribe» › «Cuánto», desde «Solo cuando le hablo» hasta «Hasta tres al día»; ahí también se apagan «Durante el día» y «${daily}». Ya no le mandas consejos: le preguntas algo, le ofreces ayuda o le cuentas un hecho que averiguaste. No es lo mismo que contestar más corto`

// [cuándo viene al caso, qué hay, { how: solo si pregunta cómo o dónde, what: también si pregunta qué, por qué o quién, named: además, pedido así («pon mi lista de Spotify»), since: desde qué versión, before: lo que hay en las anteriores }]
const LINES = [
  [/\bno se (?:usar|ocupar|como (?:usar|ocupar|funciona))|\b(?:como|que) (?:funciona|se usa|haces|puedes hacer|sabes hacer)\b(?! (?:el|la|los|las) )|\bno entiendo\b.{0,40}\b(?:app|aplicacion|focus|funciona|esto|nada)\b|\b(?:explica\w*|ensena\w*).{0,30}\b(?:app|aplicacion|focus|funciona|usar\w*|esto)\b|\bpara que sirve (?:esto|la app|esta app|focus)\b/,
    'En simple: te escribe o te dicta lo que tiene («mañana dentista a las 4»), tú lo anotas y le avisas a tiempo. Hoy: lo de hoy. Tareas: lo pendiente. Agenda: los demás días. Focus: tus propuestas y lo que te encarga buscar. Todo lo que hace, por temas y con un ejemplo que se toca, está en Ajustes › «Qué puede hacer Focus»; ahí también se repite la bienvenida. Explica máximo tres ideas, cortas, y termina invitándola a probar una con algo suyo',
    { since: 139, before: 'En simple: te escribe o te dicta lo que tiene («mañana dentista a las 4»), tú lo anotas y le avisas a tiempo. Hoy: lo de hoy. Tareas: lo pendiente. Agenda: los demás días. Focus: tus propuestas y lo que te encarga buscar. La bienvenida se repite en Ajustes › «Cómo funciona Focus». Explica máximo tres ideas, cortas, y termina invitándola a probar una con algo suyo', how: true }],
  [new RegExp(`${SCREEN}\\b.*\\b${LOADED}|${LOADED}.*\\b${SCREEN}\\b|\\bmas (?:simple|sencill)|\\bmenos cosas\\b`),
    'Para ver menos: Hoy muestra una sola cosa de Focus a la vez, en una línea que se abre al tocarla y se puede descartar. Con Ajustes › «Cuándo te escribe» › «Solo cuando le hablo» dejas de proponerle cosas. No hay otra forma de esconder partes de la pantalla',
    { since: 115, before: 'Para ver menos: con Ajustes › «Cuándo te escribe» › «Solo cuando le hablo» dejas de proponerle cosas. La próxima actualización de la app muestra mucho menos en Hoy' }],
  // Preguntaba si se podía, y la IA contestaba que sí, «con el botón de todo el día», que no existe.
  [/\b(?:evento|actividad|cosas?|algo|viaje|vacaciones|hotel)\b.{0,40}\b(?:todo el dia|varios dias|sin hora|sin horario|mas de un dia)\b|\b(?:opcion|boton|casilla) de todo el dia\b/,
    'Algo de todo el día o de varios días (un viaje, un hotel): una actividad de Focus necesita hora, así que te dice las fechas («hotel del 9 al 16») y tú lo dejas en Tareas, con hasta cuándo en el nombre. Sigue en Hoy hasta que termina. En Agenda no hay una opción de todo el día; lo que ya dura todo el día en el calendario del iPhone sí se ve',
    { since: 123, before: 'Algo de todo el día o de varios días (un viaje, un hotel): una actividad de Focus necesita hora, así que te dice las fechas («hotel del 9 al 16») y tú lo dejas en Tareas, con hasta cuándo en el nombre. En Agenda no hay una opción de todo el día; lo que ya dura todo el día en el calendario del iPhone sí se ve' }],
  [/\bencargos?\b/, 'Encargos, en la pestaña Focus: lo que tú buscas o comparas por ella en internet (precios, lugares, trámites) cuando te lo pide; le avisas cuando está («me pides algo, lo busco y te aviso»). No son sus tareas', { what: true }],
  [/\bpestanas?\b|\bparte de focus\b|\bseccion(?:es)?\b/, 'Pestaña Focus: arriba, lo que le propones para que decida; debajo, Encargos, Cumpleaños, Metas y Temas; y la conversación entera contigo. Las otras: Hoy (lo de hoy), Tareas (lo pendiente) y Agenda (los demás días)', { what: true }],
  // «¿Cómo hago que me organices el día?», «¿dónde veo el plan de mañana?».
  [/\b(?:arm|organi[zc]|orden|planific|planea|acomod)\w*\b.{0,24}\b(?:dia|semana|manana|horario|tareas)\b|\bplan (?:del dia|de (?:la|mi) semana|de manana|para (?:hoy|manana|la semana))\b/,
    'Ordenar el día entero: con dos o más cosas por acomodar se lo ofreces tú, en Hoy y en la pestaña Focus, y elige «Dejarlo así» o «Ajustar». Cuando quiera: Hoy › botón «+» › «Armar mi día», o te dice «organízame la semana». Ve cada cosa con su hora y cuánto toma, la cambia o la saca, y nada se agenda hasta que lo acepta',
    { since: 132, before: 'Ordenar el día entero: te lo pide aquí («organízame la semana») y le propones a qué hora hacer cada cosa' }],
  [/\blo importante\b/, '«Lo importante», en Hoy: sus tareas con fecha de hoy o atrasadas, y las de prioridad alta', { what: true }],
  [/\blo que te (?:digo|dije|cuento|escrib\w*|anot\w*|pid\w*)\b|\b(?:queda|quedo|guarda\w*) lo que\b/, 'Lo que anota queda a la vista: con hora, en Hoy o en Agenda; sin hora, en Tareas. Lo conversado, en la pestaña Focus', { how: true }],
  // Desde la 126 el aviso de lo guardado se va solo: quien no alcanzó a leerlo pregunta dónde quedó.
  [/\bno alcanc\w* (?:a )?(?:leer|ver)\w* (?:lo que|el aviso|el mensaje|tu)\b|\b(?:avis|mensaj|cartel|cuadr|recib|respuest)\w*\b.*\b(?:se (?:me )?(?:va|van|fue|cierra|borra|quita|pierde|esconde)|desaparec\w*|dur[ae]n?)\b|\b(?:desaparec\w*|dur[ae]n?|se (?:me )?(?:va|van|fue))\b.*\b(?:avis|mensaj|cartel|cuadr|recib|respuest)\w*/,
    'Al anotar o cambiar algo, tu aviso («Focus te lo agendó») dura dos o tres segundos y se va solo, para no llenar la pantalla; al tocarlo se abre la conversación. Todo queda escrito ahí, en la pestaña Focus. Lo que hay que leer o contestar no se va. No hay una opción para que dure más',
    { what: true, since: 126, before: 'Lo que anotas o cambias queda escrito en la conversación, en la pestaña Focus, aunque se cierre en Hoy' }],
  [/\bagenda\b.*\b(?:vuelv\w*|volvi\w*|regres\w*|salt\w*|parte|empieza|se (?:me )?(?:cambi\w*|muev\w*|mov\w*|va|fue))\b.*\b(?:hoy|sol[ao])\b|\b(?:vuelv\w*|volvi\w*|regres\w*|salt\w*|se (?:me )?(?:cambi\w*|muev\w*|mov\w*|va|fue))\b.*\bhoy\b.*\bagenda\b/,
    'Agenda parte en hoy cada vez que se vuelve a ella desde otra pestaña, o al tocar «Agenda» estando ahí. Para ver otro día, tocarlo en la tira de días o en «Mes»',
    { what: true, since: 126, before: 'Agenda se queda en el día que estaba mirando; para volver, tocar el de hoy en la tira de días. La próxima actualización de la app vuelve sola a hoy' }],
  [/\bavis(?!al[eo]s?\b)\w*|\bnotific\w*|\balert\w*|\brecordatorios?\b/,
    'De fábrica, toda actividad con hora avisa 10 minutos antes y a la hora, y una tarea con hora, 30 minutos antes: no digas que no tiene avisos. Se cambia para todo en Ajustes › «Avisos» › «Cuándo» («10 minutos antes y a la hora», «A la hora» o «Solo si lo pido»; para todo no hay otra). Otro aviso en una sola actividad: tocarla › «Aviso», o pedírtelo al anotarla. En «Avisos» están también «Resumen de la mañana» y «Avisarme cuándo salir»', { what: true }],
  // «¿Cómo hago que el aviso me diga qué llevar?»
  [/\b(?:avis|notific|recordatori)\w*.*\b(?:dig[ao]|dice|diga|texto|escrib\w*|recuerde|nota|mensaje|llevar)\b|\b(?:texto|nota|mensaje|dig[ao]|dice)\b.*\b(?:avis|notific|recordatori)\w*/,
    'Un aviso puede decir también qué recordar: te lo pide al anotarlo («avísame media hora antes que lleve la toalla») o después («en el aviso del yoga agrega llevar agua»). Se lee en Hoy y en Agenda, y se cambia al tocar la actividad, en «Qué recordar en el aviso»; ahí solo está si ese aviso ya dice algo',
    { since: 125, before: 'Un aviso puede decir también qué recordar: te lo pide al anotarlo («avísame media hora antes que lleve la toalla») o después («en el aviso del yoga agrega llevar agua»). Sale en la notificación' }],
  [/\bno (?:me |te |se )?(?:lleg|suen|aparec|sal[eg]|avis|funcion)\w*(?=.*\b(?:avis|notific|alert|recordatori|alarma))|\b(?:avis|notific|alert|recordatori|alarma)\w*.*\bno (?:me |te |se )?(?:lleg|suen|aparec|sal[eg]|funcion)\w*/,
    'Si no llegan: Ajustes del iPhone › Notificaciones › Focus › «Permitir notificaciones», revisar que no esté en No molestar ni en un modo de concentración, y en Focus, Ajustes › «Avisos» › «Avisarme de lo que tengo»'],
  [/\balarmas?\b|\bdespert\w*|\bdespiert\w*|\bsuene\b/,
    'Alarma, que suena aunque el iPhone esté en silencio (desde iOS 26): tocar la actividad › «Aviso» › «Que suene como alarma», o pedírtela: «despiértame a las 7»'],
  [/\bmensajes?\b|\bescrib(?:as|es|a|an|ir|irme)\b|\bmolest\w*|\bconsejos?\b|\bpropuestas?\b|\bsugerencias?\b|\bhables? tanto\b/,
    WRITES('Un aviso sobre tu día'), { what: true, since: 119, before: WRITES('Un consejo al día') }],
  [/\bacept\w*\b.*\b(?:propon\w*|propuestas?|ofrec\w*|sugier\w*|sugerencias?)\b|\bte digo que si\b|\bboton\b.*\bhazlo\b|\b(?:hazlo|ofrec\w*|propon\w*|propus\w*)\b.*\bboton\b/,
    'Lo que le ofreces en un mensaje se acepta con «Sí, hazlo»: en Hoy, en la conversación, en la pestaña Focus o en el mismo aviso. Contestarte «sí» es igual. Si la hora ya pasó, el botón no está: que te lo pida y le propones otra',
    { what: true, since: 120, before: 'Lo que le ofreces en un mensaje se acepta contestándote «sí» en la conversación' }],
  [/\btono\b|\bcomo (?:me )?(?:hablas|respondes)\b|\b(?:hables|respondas|contestes)\b|\bmas (?:cercan|seri|formal|direct|carinos|firme)\w*/, 'Cómo hablas: Ajustes › «Cómo te habla»: «Directo», «Cercano», «Exigente» o «Estratégico»'],
  [/\bcolou?r(?:es)?\b|\bicono\b|\bapariencia\b|\bmorad[oa]\b/, 'Color de la app y su ícono: Ajustes › «Color e ícono»'],
  [/\b(?:oscur|noctur)\w*|\bmodo (?:clar|noche|dia)\w*|\bfondo (?:blanc|negr|clar)\w*|\btema (?:clar|oscur|de la app)\w*/, 'Claro u oscuro: Ajustes › «Tema»'],
  [/\bwidgets?\b|\bpantalla (?:de inicio|principal)\b/,
    'Widget: mantener presionado un espacio vacío de la pantalla de inicio › «Editar» (en iPhone más antiguos, «+») › «Agregar widget» › Focus. Hay dos: «Hoy» y «Tareas», donde se marcan sin abrir la app'],
  [/\bpantalla (?:de )?bloque\w*|\bcuenta regresiva\b|\bisla\b|\bactividad(?:es)? en vivo\b/,
    'La tarjeta de la pantalla de bloqueo con lo que viene: se enciende o se apaga en Ajustes › «Avisos» › «Mostrar lo de ahora». Deslizarla hacia la izquierda la quita solo esa vez', { what: true }],
  [/\btareas?\b|\bpendientes?\b/, 'Hoy muestra solo las tareas de hoy; las demás están en Tareas, y las que no tienen día, en «Sin fecha»', { how: true, what: true }],
  [/\b(?:borr|elimin|quit|cambi|edit|muev|mov|mod|corri|correg)\w*.*\b(?:actividad|evento|reunion|cita|clase|tarea|hora|dia|aviso)\w*|\bdeshac\w*|\bdeshag\w*|\brecuper\w*/,
    'A mano: tocar la actividad o la tarea abre todo (día, hora, aviso, «Repetir») y se guarda con «Guardar». Para borrarla, deslizarla hacia la izquierda en Hoy o en Tareas › «Eliminar»; en Agenda, los tres puntos. «Deshacer» sale abajo unos segundos. También puede decírtelo y lo haces tú; lo que acabas de borrar tú vuelve como estaba si te dice «devuélvelo»',
    { how: true, since: 124, before: 'A mano: tocar la actividad o la tarea abre todo (día, hora, aviso, «Repetir») y se guarda con «Guardar». Para borrarla, deslizarla hacia la izquierda en Hoy o en Tareas › «Eliminar»; en Agenda, los tres puntos. «Deshacer» sale abajo unos segundos. También puede decírtelo y lo haces tú; para que vuelva algo que ya no está, te dice qué día y a qué hora era' }],
  [/\b(?:des)?(?:marc|marq|complet|tach)[a-z]*\b(?=.*\b(?:actividad|evento|reunion|cita|clase|tarea|pendiente|algo|agenda|hice|hech[oa]|list[oa])(?:e?s)?\b)|\b(?:da|dar|doy|pon|poner|pongo|dejar|dejo)\b.{0,40}\b(?:hech|list|completad|terminad)[oa]s?\b/,
    'Dar algo por hecho: te lo dice («ya llamé al banco») y lo marcas tú. A mano: deslizar la actividad hacia la derecha en Hoy › «Completar», o en Agenda, los tres puntos › «Completar»; una tarea, tocando su círculo. Se devuelve con «Deshacer» o, en Agenda, con «Volver a pendiente»',
    { since: 121, before: 'Una tarea se da por hecha tocando su círculo, o te lo dice. Una actividad de la agenda todavía no se marca: pasa sola al terminar, o se borra deslizándola hacia la izquierda. La próxima actualización de la app sí la marca' }],
  [/\brepit\w*|\brepet\w*|\btodas las semanas\b/, 'Que algo se repita: tocarlo › «Repetir», o decírtelo («yoga todos los martes a las 7»). Para quitar una repetición: deslizarlo hacia la izquierda en Hoy (en Agenda, los tres puntos) › «Eliminar», y elegir «Eliminar solo este día» o «Eliminar este y los que siguen»; o decírtelo («quita el yoga de los martes»)', { how: true }],
  [/\bagenda\b|\b(?:el|del) mes\b|\bvista\b|\bratos? libres?\b/, 'En Agenda, arriba, se elige «Semana», «Mes» o «Libre» (sus ratos libres)', { how: true }],
  [/\bcalendarios?\b|\bgoogle\b|\boutlook\b|\bicloud\b|\bexchange\b|\bteams\b|\bsincroni\w*|\bcompart\w*/,
    'Para ver aquí lo de su calendario: Ajustes › «Conexiones» › «Tu calendario»; Google y Outlook aparecen si esa cuenta está en el Calendario del iPhone. Para que lo que anota en Focus quede en otro calendario (el del trabajo, uno compartido): ahí mismo, «Copiar en», y se elige cuál. Se copian sus actividades, no sus tareas; lo que cambie en Focus cambia allá, y no al revés',
    { since: 115, before: 'Para ver aquí lo de su calendario: Ajustes › «Conexiones» › «Tu calendario»; Google y Outlook aparecen si esa cuenta está en el Calendario del iPhone. Copiar lo de Focus en otro calendario viene en la próxima actualización de la app' }],
  [/\bsabes? (?:de|sobre) mi\b|\brecuerdas\b|\bmemorias?\b|\bconoc(?:es|er|erme|ido)\b/, 'Lo que sabes de la persona: Ajustes › «Lo que sabe de ti»; ahí lo corrige, lo borra o te cuenta más'],
  [/\bmetas?\b|\bobjetivos?\b/, 'Metas (hacer algo varias veces por semana): Agenda › «Libre», o Ajustes › «Lo que sabe de ti» › «Tus metas»'],
  [/\btemas? (?:que|de)\b|\bseguir a (?:mi|un)\b|\bequipo\b/, 'Temas que sigues en internet (su equipo, un artista): Ajustes › «Cuándo te escribe» › «Temas que sigues»'],
  // «¿Te conectas con Waze?», «¿cómo llego a la clínica?». Llegar a fin de mes o a un acuerdo no es un viaje.
  [/\bwaze\b|\bgoogle maps\b|\buber\b|\bmoovit\b|\b(?:apple )?maps\b|\bmapas?\b(?! (?:conceptual|mental))|\bcomo (?:llego|llegamos|llegar|me voy) (?:a|al|hasta)\b(?! (?:fin|tiempo|(?:la )?hora|ser|un |una |mi meta|esa? |\d))|\bapp (?:de|para) (?:mapas|llegar|manejar)\b/,
    'Cómo llegar: en Hoy o en Agenda, tocar el lugar de la actividad (sale en azul, con una flecha) abre el camino con el destino puesto. La primera vez elige con qué, entre las que tenga en su iPhone: Waze, Google Maps, Uber, Moovit o Mapas; se cambia en Ajustes › «Avisos» › «Abrir el camino en», y dejándolo apretado salen todas. El aviso de la actividad trae «Cómo llegar». También te lo puede pedir aquí: «llévame al dentista», «pídeme un Uber a la casa»; se abre esa app y allá lo confirma la persona. Focus no lee nada de ellas',
    { since: 135, before: { since: 134, line: 'Cómo llegar: en Hoy o en Agenda, tocar el lugar de la actividad (sale en azul, con una flecha) abre el camino con el destino puesto. La primera vez elige con qué, entre las que tenga en su iPhone: Waze, Google Maps, Uber, Moovit o Mapas; se cambia en Ajustes › «Avisos» › «Abrir el camino en», y dejándolo apretado salen todas. El aviso de la actividad trae «Cómo llegar». Tú no abres otras apps desde aquí, y Focus no lee nada de ellas',
      before: 'Cómo llegar: si ya sale a qué hora salir, tocar esa línea en Hoy abre el camino en Mapas. Abrirlo en Waze, Google Maps, Uber o Moovit viene en la próxima actualización de la app' } }],
  // «¿Te conectas con Canvas?», «¿cómo agrego las fechas de la universidad?».
  [/\bcanvas\b|\bmoodle\b|\bblackboard\b|\bu-?cursos\b|\baula virtual\b|\b(?:ics|ical|icalendar)\b|\b(?:link|enlace|url|direccion)\b.{0,24}\bcalendario\b|\bcalendario\b.{0,30}\b(?:universidad|colegio|curso|ramos|link|enlace|url)\b|\b(?:agreg|anad|pon|pong|met|import|conect|tra[ei]|pas|sincroni|carg|sub)\w*\b.{0,40}\b(?:pruebas|entregas|fechas|evaluaciones|certamenes|horario)\b.{0,30}\b(?:universidad|colegio|campus)\b/,
    'Sus pruebas y entregas de la universidad: Ajustes › «Conexiones» › «Canvas, Moodle y otros», pegando el enlace de su calendario; ahí mismo, en «Dónde encontrarlo», sale cómo copiarlo en Canvas, Moodle, Blackboard, Google y Outlook. También puede pegarlo en esta conversación. Quedan en su agenda con su ramo, se ponen al día solas y avisas el día antes. Focus solo lee: no entrega trabajos ni ve notas, y si la universidad no da ese enlace, no se puede: que te mande una foto de las fechas y tú las anotas',
    { named: /^\W*(?:\w+\W+){0,3}(?:conect|sincroni|vincul|import|junt)\w*\b.{0,40}\b(?:canvas|moodle|blackboard|aula virtual)\b/, since: 136, before: 'Agregar el calendario de Canvas, de Moodle o cualquiera que dé un enlace viene en la próxima actualización de la app. Por ahora, que te mande una foto de las fechas o te las escriba, y tú las anotas' }],
  // «¿Puedes poner mi lista de Spotify cuando estudio?».
  [/\bspotify\b|\bapple music\b|\byoutube music\b|\b(?:musica|playlist|lista de canciones)\b.*\b(?:sesion|concentr\w*|estudi\w*|focus|app|foco)\b|\b(?:sesion|concentr\w*|focus|app|foco)\b.*\b(?:musica|playlist|lista de canciones)\b/,
    'Su música al concentrarse: Ajustes › «Spotify y tu música», o que te escriba «conecta Spotify» y se abre ahí mismo, con los pasos: copia el enlace de su lista de Spotify, Apple Music o YouTube Music y toca «Pegar». Desde entonces, al empezar una sesión de foco (Hoy › «+» › «Sesión de foco») Focus abre esa lista en su app; se cambia o se quita en la misma página. Focus solo la abre: no la reproduce ni la pausa, no sabe qué suena, y tú no eliges canciones',
    { since: 139, before: { since: 136, line: 'Su música al concentrarse: Hoy › «+» › «Sesión de foco» › «Tu música», pegando el enlace de su lista de Spotify, Apple Music o YouTube Music; al empezar la sesión, Focus la abre en su app. Se deja de abrir con «Abrir mi música» y se saca con «Quitarla». Focus solo la abre: no la reproduce ni la pausa, no sabe qué suena, y tú no eliges canciones',
      before: 'Abrir su lista de Spotify, Apple Music o YouTube Music al empezar una sesión de foco viene en la próxima actualización de la app. Tú no pones música' },
      named: /^\W*(?:(?:puedes|podrias|me|quiero que|oye|focus|por favor|y)\W+)*(?:pon(?:me|er|erme|gas)?|reproduc\w*|abr(?:e|ir|eme)|toca(?:r|me)?|conecta\w*)\b.{0,30}\b(?:spotify|apple music|youtube music|musica|playlist|canciones)\b/ }],
  // «¿Te conectas con WhatsApp?», «¿puedo llamar desde aquí?». «¿Puedo llamar a Ana a las 5?» es para agendarlo.
  [/\bwhats ?app\b|\bwsp\b|\bfacetime\b|\bsms\b|\bllam(?:ar|adas?|o|as)\b(?!.*\b(?:a las? \d|a la una|manana|hoy|el (?:lunes|martes|miercoles|jueves|viernes|sabado|domingo))\b)|\b(?:mand|escrib)\w* (?:un |una |le )?mensajes? (?:a|desde|por)\b/,
    'Llamar y escribir: una tarea o actividad como «Llamar a Ana» o «Escribirle a Diego» trae su botón, que llama o abre WhatsApp, FaceTime o Mensajes; la primera vez se elige el número de los contactos o se escribe, y queda solo en ese iPhone. Dejándolo apretado salen todas las formas y «Cambiar el número». También te lo puede pedir aquí: «llama a mi mamá» abre la llamada, y con «avísale a Paula que no voy» tú escribes el mensaje y sale listo, con el botón «WhatsApp». El mensaje lo manda siempre la persona, y Focus no lee sus chats. El día de un cumpleaños, «Saludar» deja el saludo escrito',
    { since: 135, before: 'Llamar o abrir WhatsApp con el mensaje escrito viene en la próxima actualización de la app. Por ahora tú escribes el texto, y la persona lo copia manteniéndolo presionado › «Copiar»' }],
  [/\bcumple\w*/, 'Cumpleaños: Ajustes › «Cumpleaños», o decírtelo'],
  [/\blugar(?:es)?\b|\bubicacion\b|\bal (?:llegar|salir)\b/, 'Avisos al llegar o al salir de un lugar: decírtelo («cuando llegue a la casa, recuérdame…»). Los lugares quedan en Ajustes › «Tus lugares»'],
  [/\b(?:mi|la|una|otra) cuenta\b(?! (?:regresiva|corriente|bancaria|del? (?:la |el )?(?:luz|agua|gas|banco|telefono|celular|internet|restaurante)))|\b(?:cerrar|iniciar|cierro|inicio) sesion\b|\bmi nombre\b|\bme llam\w+\b|\bdarme de baja\b/,
    'Su nombre, su cuenta, «Cerrar sesión» y «Eliminar cuenta» (borra todo y no se puede deshacer): Ajustes › arriba, donde sale su nombre'],
  [/\bcomputador\w*|\bcompu\b|\bpc\b|\bmac\b|\bordenador\b|\bnotebook\b|\blaptop\b|\bnavegador\b|\bweb\b|\bandroid\b|\bipad\b|\btablet\b/,
    'La app es para iPhone. En el computador, en un iPad o en un teléfono Android: usefocus.me/app en el navegador, con la misma cuenta. Ahí están su agenda y sus tareas; esta conversación y lo que sabes de la persona quedan en el iPhone'],
  [/\breloj\b|\bapple watch\b|\bwatch\b/, 'No hay app para el Apple Watch; los avisos del iPhone llegan igual al reloj'],
  // «¿Te conectas con Salud?», «¿sabes cuánto dormí?». A la IA no le llega: que no lo invente ni diga que Focus no puede.
  [/\bapple health\b|\bhealth ?kit\b|\bapp (?:de )?salud\b|\bsalud (?:del|de mi|en (?:el|mi)) (?:iphone|telefono|celular)\b|\b(?:conect|sincroni|vincul|permiso)\w*\b(?: \w+){0,3} salud\b|\b(?:reloj|watch)\b.*\b(?:entren\w*|ejercicio|sueno|dorm\w*|duermo|pasos)\b|\b(?:entren\w*|ejercicio|sueno|dorm\w*|duermo|pasos)\b.*\b(?:reloj|watch)\b|\b(?:app|focus|metas?|aqui)\b.*\b(?:entrenamientos|sueno|dormi|duermo|mis pasos)\b|\b(?:entrenamientos|sueno|dormi|duermo|mis pasos)\b.*\b(?:app|focus|metas?|aqui)\b|\bcuant[oa]s? (?:horas )?(?:he )?(?:dormi|duermo|dormido)\b/,
    'Salud: se conecta en Ajustes › «Salud» › «Conectar con Salud», o que te escriba «conecta Salud» y se abre ahí mismo, con los pasos. Hace falta que su Apple Watch, otro reloj u otra app anote el sueño en Salud. Si durmió poco, Focus le propone pasar a mañana lo que puede esperar, y los entrenamientos que anota su reloj cuentan para sus metas. Se lee solo en ese iPhone, y en esa página ve cuánto durmió: a ti no te llega cuánto durmió ni lo que anotó el reloj, así que no lo digas ni lo supongas. No mira pasos, peso ni nada más de Salud',
    { since: 139, before: { since: 138, line: 'Sueño y ejercicio: se enciende en Ajustes › «Sueño y ejercicio» › «Mirar en Salud». Si durmió poco, Focus le propone pasar a mañana lo que puede esperar, y los entrenamientos que anota su reloj cuentan para sus metas. Se lee solo en ese iPhone, y ahí mismo lo puede ver: a ti no te llega cuánto durmió ni lo que anotó el reloj, así que no lo digas ni lo supongas. No mira pasos, peso ni nada más de Salud',
      before: 'Mirar en Salud cuánto durmió y qué entrenó viene en la próxima actualización de la app. Por ahora no lo sabes: no lo supongas' },
      named: /\b(?:sabes|ves|puedes (?:ver|saber|leer|mirar|medir|contar|decirme)|me dices|dime|miras|lees|mides|cuentas?|registras?)\b.{0,20}\b(?:(?:cuanto|como|cuantas horas|si) (?:he )?(?:dormi|duermo|dormido|entrene)|mis? (?:pasos|sueno)|app (?:de )?salud)\b|^\W*(?:cuanto|cuantas horas|como) dormi\b|\b(?:entrenamientos?|ejercicio|sueno)\b.{0,20}\breloj\b|\breloj\b.{0,30}\b(?:entrenamientos?|ejercicio|sueno)\b/ }],
  [/\bsiri\b|\bboton de accion\b|\bcentro de control\b|\batajos?\b/,
    'Con Siri: «Oye Siri, dile a Focus», «Oye Siri, qué tengo hoy en Focus» u «Oye Siri, hablar con Focus». El botón de acción se explica en Ajustes › «Siri y botón de acción»'],
  [/\bdict\w*|\bmicrofono\b|\bpor voz\b|\bfotos?\b|\bcamara\b|\bimagen(?:es)?\b/, 'En la barra de abajo: el micrófono para dictarte, y la cámara para que leas una foto de un horario, una invitación o una lista'],
  [/\btemporizador\w*|\btimers?\b|\bcuenta (?:regresiva|atras)\b/, 'Temporizador: pedírtelo («pon un temporizador de 10 minutos»); al cumplirse suena como una alarma, también con el iPhone en silencio desde iOS 26', { what: true }],
  [/\bconcentr\w*|\bsesion(?:es)? de foco\b|\bpomodoro\b|\btemporizador\b|\bcronometro\b/, 'Un rato para concentrarse, con reloj: Hoy › «+» › «Sesión de foco»'],
  [/\bvacacion\w*|\bmodo (?:pruebas|examen\w*|calma|vacaciones)\b|\b(?:los|unos|esos|que) modos\b/, 'Modos, para que escribas distinto por unos días: Ajustes › «Vacaciones, pruebas o calma»', { what: true }],
  [/\bprivacidad\b|\bprivad[oa]\b|\bmis datos\b|\binteligencia artificial\b|\bes segur[oa]\b|\b(?:quien(?:es)?|alguien|otros|otras personas) (?:mas )?(?:pued\w* (?:ver|leer|mirar|saber|entrar)|ven?|leen?|miran?)\b/,
    'Lo que te escribe va a OpenAI para que puedas responder, con lo que haga falta de su agenda. La conversación y lo que sabes de la persona se guardan en su iPhone; con una cuenta, su agenda y sus tareas quedan además en ella. Nadie más que use Focus lo ve. Se apaga, y se lee completo, en Ajustes › «Privacidad»', { what: true }],
  [/\bsin (?:internet|conexion|datos|senal|wifi|red)\b|\bmodo avion\b|\boffline\b/, 'Sin internet se puede ver, anotar y cambiar todo a mano, y los avisos llegan igual; para contestar, tú necesitas internet'],
  [/\bletras?\b|\btamano\b|\bmas grande\b/, 'El tamaño de la letra es el del iPhone: Ajustes del iPhone › Pantalla y brillo › Tamaño del texto'],
  [/\bnovedades\b|\bactualiz\w*|\bversion\b(?! (?:para|web|de (?:android|ipad|computador|mac)))(?=\W*$|.*\b(?:tengo|uso|app|focus|instalad\w*|nueva|ultima)\b)|\bque (?:hay|trae|tiene|viene) (?:de )?nuevo\b(?=\W*$|.*\b(?:app|focus)\b)/,
    'Tiene la build {build}; se lee en Ajustes › «Versión». Lo nuevo de cada una: Ajustes › «Novedades». Se actualiza donde la instaló, en TestFlight o en App Store', { what: true }],
  [/\b(?:como\b.*\b(?:agreg|anad|crear|anot|pong|pon|met|ingres)|donde (?:agreg|anot))\w*\b.*\b(?:actividad|evento|reunion|cita|clase|tarea|pendiente|recordatorio)(?:e?s)?\b/,
    'Para anotar: decírtelo o escribirlo en la barra de abajo. A mano: Hoy › «+» › «Nueva tarea» o «Nuevo evento»', { how: true }],
  [/\b(?:agreg|anad|pong|pon|met|escrib|guard|ve)\w*\b.*\b(?:notas?|links?|enlaces?|url)\b/, 'Una nota, un lugar o un link: tocar la actividad › «Ubicación o link» y «Notas»; una tarea también tiene «Notas»', { how: true }],
  [/\b(?:termin|acab|dur|pong|pon|agend|anot|guard)\w*\b.*\b(?:despues de (?:la )?medianoche|pasada la medianoche|(?:al|el|hasta el) (?:otro dia|dia siguiente))\b/,
    'Una actividad puede terminar al otro día: te la dice con sus dos horas («de 10 de la noche a 4 de la mañana»), o en su ficha elige el día en «Término»',
    { since: 122, before: 'Conversando, una actividad llega por ahora hasta las 23:59 de su día; en su ficha sí se le elige otro día en «Término». La próxima actualización de la app ya lo entiende' }],
  [/\bsubtareas?\b|\bpasos\b.*\btarea\b|\btarea\b.*\bpasos\b/, 'A una tarea no se le agregan pasos: cada uno se anota como tarea, o van en sus «Notas»'],
  [/\bcolou?r(?:es)?\b.*\b(?:actividad|evento|reunion|clase|cita)\w*/, 'El color de una actividad sale del tipo que es (trabajo, estudio…): se cambia al elegir otro en ella, en «Tipo»', { how: true }],
  [/\b(?:evento|actividad|reunion|cita|clase|cosa)\w*\b.*\b(?:viej|pasad|antigu|anterior|de antes|ya (?:paso|fue))\w*/,
    'Lo que ya pasó sigue en Agenda, hacia atrás en «Semana» o en «Mes». También puede preguntarte «¿cuándo fue la última vez que…?»', { how: true }],
  [/\bresumen (?:de la manana|del dia|diario)\b|\b(?:el|del|tu) resumen\b(?=\W*$)/,
    'Resumen de la mañana, una notificación sin sonido que le cuenta su día: se enciende, se apaga y se le pone hora en Ajustes › «Avisos» › «Resumen de la mañana»', { how: true, what: true }],
  [/\bmicrofono\b.*\bno\b|\bno\b.*\bmicrofono\b|\bno me (?:escuchas|oyes|escuchaste)\b/,
    'Si el micrófono no escucha, lo más probable es que falte el permiso: al tocarlo sale «Abrir Ajustes del iPhone», y ahí se encienden Micrófono y Reconocimiento de voz', { what: true }],
  [/\binvit(?:o|ar\w*|amos)\b.*\b(?:reunion|evento|actividad|cita|alguien|gente|personas|agenda|focus|app)\b|\bmand\w* (?:una |la )?invitacion\w*/,
    'Focus no manda invitaciones ni comparte una sola actividad: se invita desde el Calendario del iPhone o el del trabajo, y si está conectado en Ajustes › «Conexiones», aparece aquí'],
  [/\b(?:export|imprim)\w*\b.*\b(?:agenda|datos|calendario|semana|mes|dia|tareas|app|focus|conversacion|todo)\b|\bexport\w*\W*$/, 'No se exporta ni se imprime desde la app. Para tener su agenda en otra parte: Ajustes › «Conexiones» › «Tu calendario» › «Copiar en»',
    { since: 115, before: 'No se exporta ni se imprime desde la app' }],
  [/\b(?:borr|elimin|limpi|vaci)\w*\b.*\b(?:conversacion|chat|historial|mensajes)\b/, 'La conversación no se puede borrar; está solo en su iPhone. Lo que sabes de la persona sí: Ajustes › «Lo que sabe de ti»'],
  [/\bsin que (?:(?:lo|la|las|los|me|te) )?(?:anot|guard|agend)\w*/, 'Una pregunta no se anota. Si algo quedó sin querer: «Deshacer», o decírtelo', { how: true }],
  [/\b(?:focus|app|aplicacion|esto)\b.*\b(?:grat\w+|cuesta|vale|pag(?:o|a|ar)|suscripcion)\b|\b(?:grat\w+|cuesta|vale|pag(?:o|a|ar)|suscripcion)\b.*\b(?:focus|app|aplicacion)\b|^\W*(?:es|eres) grat\w+\W*$/,
    'Focus es gratis, también con cuenta; dentro de la app no se paga nada', { what: true }],
  [/\blimites?\b.*\b(?:mensajes?|preguntas|uso|diario|dia|asistente|ia|focus|app)\b|\b(?:llegue|llegaste|alcance|pase)\b.*\blimite\b|\b(?:tienes?|hay) (?:un |algun )?limites?\b(?=\W*$)|\bcuant[oa]s (?:mensajes|preguntas|cosas)\b.*\b(?:mandar\w*|pedir\w*|preguntar\w*|escribir\w*|al dia|tengo al)\b|\bcuant[oa]s mensajes\b/,
    'Con la cuenta gratis son 30 mensajes al día contigo, 5 fotos y 4 encargos. Al llegar, le sale a qué hora vuelven; mientras tanto se anota a mano y los avisos llegan igual', { what: true }],
  [/\bcambi\w*\b.*\b(?:correo|mail|email)\b|\b(?:correo|mail|email)\b.*\bcuenta\b/, 'El correo de su cuenta se lee en Ajustes › arriba, donde sale su nombre. No se puede cambiar: con otro correo se abre otra cuenta, vacía', { how: true }],
  [/\bcontrasena\b|\bcodigo\b.*\b(?:lleg|entr|correo)\w*|\b(?:lleg|entr)\w*\b.*\bcodigo\b/, 'No hay contraseña: se entra con un código que llega al correo. Si no llega, mirar en spam o pedir otro', { what: true }],
  [/\b(?:otro|nuevo|cambi\w* (?:de|el)) (?:iphone|telefono|celular)\b/, 'En otro iPhone se entra con la misma cuenta y ahí están su agenda y sus tareas. La conversación y lo que sabes de la persona quedan en el de antes', { what: true }],
  [/\bidioma\b|\b(?:app|focus)\b.*\ben (?:ingles|portugues|frances)\b/, 'La app está solo en español', { how: true }],
  [/\bsoporte\b|\breport(?:o|ar|e)\b.*\b(?:error|errores|falla|fallas|problema|bug|respuesta|algo|app|focus)\b|\bquien(?:es)? (?:hizo|hace|hicieron|creo|crearon)\b.*\b(?:focus|app|aplicacion|esto)\b|\bcontact\w*\b.*\b(?:focus|ustedes|alguien)\b/,
    'Para avisar de un error, dar una idea o escribirle a quien hace Focus: usefocus.me/soporte. Una respuesta tuya que salió mal: mantenerla presionada › «Reportar respuesta»', { what: true }],
]

/** Lo que hay en esa versión. `before` puede traer a su vez su `since`: algo que creció en dos actualizaciones. */
const told = (line, only, build) => !(only?.since > build) ? line : typeof only.before === 'string' ? only.before : told(only.before.line, only.before, build)

/** Lo que hay de verdad en la app sobre lo que pregunta. En la web todo está en otra parte: ahí no se agrega. */
export const guideFor = (message, build) => {
  const text = norm(message), how = HOW.test(text), can = how || CAN.test(text), what = WHAT.test(text)
  if (!(build >= FIRST) || text.length > 400) return []
  return LINES.filter(([on, , only]) => only?.named?.test(text) || (how || can && !only?.how || what && only?.what) && on.test(text))
    .map(([, line, only]) => told(line, only, build).replace('{build}', build)).slice(0, 5)
}

/** Va justo antes del mensaje, solo si viene al caso. */
export const guideNote = (message, build) => {
  const lines = guideFor(message, build)
  return lines.length ? ` Si pregunta cómo se usa Focus, esta app, esto es lo que hay de verdad (a Ajustes se entra con el engranaje de arriba, en Hoy): ${lines.join('. ')}. Contesta solo lo que preguntó, en una o dos frases, con esos nombres tal cual, sin negritas. No inventes otra ruta ni otra opción, ni digas que no se puede algo de esta lista; lo que no esté aquí, dilo con franqueza.` : ''
}
