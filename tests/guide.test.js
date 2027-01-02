// Quien pregunta cómo se usa la app recibe los nombres que de verdad se leen en su iPhone, no una ruta inventada.
import test from 'node:test'
import assert from 'node:assert/strict'
import { readdirSync, readFileSync } from 'node:fs'
import { aboutPrice, guideFor, guideNote } from '../api/_lib/guideAsk.js'
import { buildDateContext } from '../api/_lib/dateContext.js'
import { prepareNovaRoute, selectNovaRoutes } from '../api/_lib/novaRuntime.js'
import { sanitizeNovaRequest } from '../api/_lib/novaSafety.js'
import { __test__ } from '../api/_lib/usageLimits.js'
import { NOW } from './helpers/novaPerfect.js'

const BUILD = 148
const about = (message, build = BUILD) => guideFor(message, build).join(' · ')
const QUESTIONS = {
  '¿Puedo tener lo que anoto aquí también en mi calendario del trabajo?': /Copiar en/,
  '¿puedo compartir mi agenda con mi hermana?': /Copiar en/,
  '¿Cómo hago para que no me escribas tanto?': /Cuándo te escribe/,
  '¿Cómo apago los mensajes que me mandas durante el día?': /Durante el día/,
  '¿cómo acepto lo que me propones?': /«Sí, hazlo»/,
  '¿cómo hago para que no me escribas en la noche?': /«A qué horas».*«No me escribas después de las 9»/, '¿puedo elegir a qué hora me escribes?': /«Fines de semana»/,
  '¿cómo hago que me respondas más corto?': /«Breve», «Normal» o «Con detalle».*«Respóndeme más corto»/, '¿cómo hago que no uses emojis?': /«Sin emojis»/, '¿cómo cambio tu tono?': /«Algo más sobre cómo te habla»/,
  '¿dónde corrijo lo que sabes de mí?': /«Con eso, Focus»/, '¿cómo pongo el modo vacaciones?': /«El fin de semana», «Una semana»/,
  '¿para qué es el botón Sí, hazlo?': /«Sí, hazlo»/,
  '¿cómo hago que me organices el día?': /«Armar mi día»/, '¿dónde veo el plan de mañana?': /«Dejarlo así» o «Ajustar»/, '¿puedo ordenar mi semana con la app?': /organízame la semana/,
  'me ofreciste agendar algo y no me salió el botón, ¿por qué?': /Si la hora ya pasó/,
  '¿por qué me mandas consejos tan obvios?': /Un aviso sobre tu día.*Ya no le mandas consejos/,
  '¿Dónde cambio el color de la app?': /Color e ícono/,
  '¿hay forma de poner la app en modo oscuro?': /Tema/,
  '¿Cómo pongo el widget en la pantalla de inicio?': /Agregar widget/,
  '¿Cómo saco la cuenta regresiva de la pantalla de bloqueo?': /Avisos con tarjeta/,
  '¿Dónde veo las tareas que no tienen fecha?': /Sin fecha/,
  '¿Cómo hago para que siempre me avises media hora antes?': /Avisos/,
  'no me llegan los avisos': /Permitir notificaciones/,
  'no me suena la alarma': /Que suene como alarma/,
  '¿Cómo borro una actividad que ya no quiero?': /Eliminar/,
  '¿cómo hago que una clase se repita todas las semanas?': /Repetir/,
  'si algo se repite, ¿cómo lo borro?': /Eliminar este y los que siguen/,
  '¿Dónde veo lo que sabes de mí?': /Lo que sabe de ti/,
  '¿Dónde pongo mis metas?': /Tus metas/,
  '¿cómo borro mi cuenta?': /Eliminar cuenta/,
  '¿Se puede usar Focus en el computador?': /usefocus\.me\/app/,
  '¿tienes app para el reloj?': /No hay app/,
  '¿Cómo te hablo con Siri?': /Oye Siri/,
  '¿cómo te mando una foto?': /cámara/,
  'la letra es muy chica, ¿cómo la agrando?': /Tamaño del texto/,
  'No entiendo mucho cómo funciona esta app, ¿me explicas?': /Qué puede hacer Focus/,
  '¿para qué sirve esta app?': /En simple/,
  'no sé usar esto': /En simple/,
  '¿cómo sé si me vas a avisar?': /10 minutos antes y a la hora/,
  '¿por qué no me avisaste de la reunión?': /Avisos/,
  'porque me mandas tantos mensajes': /Cuándo te escribe/,
  '¿qué es eso de Encargos?': /en internet/,
  '¿cómo hago un encargo?': /Toca una idea/,
  '¿cómo hago una lista de compras?': /queda por pasillo/, '¿dónde anoto lo que me deben?': /«Lo que te deben»/, '¿puedo guardar dónde dejé algo?': /«¿Dónde lo dejé\?»/, '¿qué son las ayudas?': /en el día a día.*«Dividir la cuenta»/,
  '¿cómo divido la cuenta?': /divide 48 mil entre 4/, '¿se puede dividir una cuenta con propina?': /«Dividir la cuenta»/, '¿cómo busco una hora para juntarme con alguien?': /tres ratos de su agenda/,
  '¿dónde anoto qué llevar a cada cosa?': /«Qué llevar»/, '¿puedo anotar algo que vence?': /«Lo que vence»/, '¿cómo me acuerdo de decirle algo a alguien?': /«Cuando vea a…»/,
  '¿para qué sirve la pestaña Focus?': /para que decida/,
  '¿qué significa «Lo importante»?': /prioridad alta/,
  '¿por qué no aparece en Hoy la tarea de comprar pintura?': /Sin fecha/,
  '¿dónde queda lo que te digo?': /Lo conversado/,
  '¿quién puede ver lo que te escribo?': /Privacidad/,
  '¿es seguro contarte cosas?': /Privacidad/,
  'me aparecen muchas cosas en la pantalla, me satura, ¿cómo lo dejo más simple?': /una sola cosa/,
  'la app me marea': /una sola cosa/,
  '¿funciona sin internet?': /a mano/,
  '¿qué es eso que sale en la pantalla bloqueada?': /Avisos con tarjeta/,
  '¿cómo hago que los avisos salgan con mi color?': /tarjeta de Focus en el color que eligió/, '¿por qué unos avisos se ven distintos a otros?': /cinco a la vez/,
  '¿qué versión tengo?': new RegExp(`Tiene la build ${BUILD}`),
  '¿cómo marco una actividad como hecha?': /Dar algo por hecho:.*«Completar».*«Volver a pendiente»/, '¿cómo completo algo?': /Dar algo por hecho/,
  '¿qué hay de nuevo?': /Novedades/,
  '¿qué cambió en la actualización?': /Novedades/,
  '¿cuánto cuesta Focus?': /es gratis/,
  '¿es gratis?': /es gratis/,
  '¿cuántas cosas puedo pedirte al día?': /30 mensajes/,
  '¿por qué dice que llegué al límite?': /a qué hora vuelven/,
  '¿hay versión para Android?': /usefocus\.me\/app/,
  '¿puedo usar Focus en el iPad?': /usefocus\.me\/app/,
  '¿cómo agrego una actividad?': /Nuevo evento/,
  '¿cómo pongo el link de una reunión?': /Ubicación o link/,
  '¿puedo poner subtareas?': /sus «Notas»/,
  '¿cómo cambio el color de una actividad?': /«Tipo»/,
  '¿cómo busco un evento viejo?': /hacia atrás/,
  '¿cómo activo el resumen de la mañana?': /Resumen de la mañana/,
  '¿cómo empiezo una sesión de foco?': /Sesión de foco/,
  '¿qué son los modos?': /Vacaciones, pruebas o calma/,
  '¿puedo poner un temporizador?': /pon un temporizador de 10 minutos/, '¿cómo pongo un temporizador?': /suena como una alarma/,
  '¿por qué no me escucha el micrófono?': /Abrir Ajustes del iPhone/,
  '¿cómo veo mis ratos libres?': /«Libre»/,
  '¿cómo invito a alguien a una reunión?': /no manda invitaciones/,
  '¿cómo importo mi calendario de Google?': /Tu calendario/,
  '¿cómo exporto mis datos?': /No se exporta/,
  '¿cómo borro la conversación?': /no se puede borrar/,
  '¿cómo te hago una pregunta sin que anotes nada?': /no se anota/,
  '¿cómo cambio mi correo?': /otra cuenta/,
  'no me llega el código': /mirar en spam/,
  '¿cómo paso mis cosas a otro iPhone?': /la misma cuenta/,
  '¿cómo cambio el idioma?': /solo en español/,
  '¿cómo hago que un aviso me diga qué llevar?': /«Qué recordar en el aviso»/, '¿puedo ponerle un texto a un aviso?': /en el aviso del yoga agrega llevar agua/, '¿cómo le agrego una nota al aviso?': /«Qué recordar en el aviso»/,
  '¿cómo reporto un error?': /usefocus\.me\/soporte/,
  'el aviso de lo que anotaste se va muy rápido, ¿dónde lo veo?': /dos o tres segundos.*en la pestaña Focus/, 'no alcancé a leer lo que me dijiste, ¿dónde está?': /en la pestaña Focus/,
  '¿por qué desaparece tan rápido el mensaje?': /para no llenar la pantalla/, '¿cómo hago para que el aviso dure más?': /No hay una opción para que dure más/,
  '¿te conectas con Waze?': /Abrir el camino en/, '¿Focus funciona con Google Maps?': /Abrir el camino en/, '¿cómo llego a la clínica?': /tocar el lugar de la actividad abre esa app ya navegando/, '¿cómo cambio la app de mapas?': /«Abrir el camino en»/,
  '¿puedo pedir un Uber desde aquí?': /pídeme un Uber a la casa/,
  '¿te conectas con WhatsApp?': /con el botón «WhatsApp»/, '¿cómo llamo a alguien desde aquí?': /trae su botón/, '¿puedo mandar un WhatsApp desde la app?': /lo manda siempre la persona/, '¿se puede llamar desde Focus?': /Llamar y escribir/,
  '¿te conectas con Canvas?': /«Canvas, Moodle y otros»/, '¿cómo agrego el calendario de Moodle?': /pegando el enlace de su calendario/, '¿puedo pegar el link de mi calendario?': /«Dónde encontrarlo»/,
  '¿cómo meto las fechas de las pruebas de la universidad?': /no entrega trabajos ni ve notas/, '¿funciona con el aula virtual?': /Canvas, Moodle, Blackboard, Google y Outlook/,
  '¿te conectas con Spotify?': /«Spotify y tu música»/, '¿cómo pongo música cuando estudio?': /que te escriba «conecta Spotify»/, '¿se puede poner mi playlist en la sesión de foco?': /no la reproduce ni la pausa/,
  '¿puedes poner mi lista de Spotify cuando estudio?': /toca «Pegar»/, 'pon música': /«Spotify y tu música»/, 'conecta mi Canvas': /«Canvas, Moodle y otros»/, '¿puedes conectarte con Moodle?': /«Canvas, Moodle y otros»/,
  '¿te conectas con la app Salud?': /«Conectar con Salud»/, '¿sabes cuánto dormí anoche?': /a ti no te llega cuánto durmió/, '¿cuánto dormí?': /no lo digas ni lo supongas/, '¿cómo hago que mis entrenamientos del reloj cuenten en mis metas?': /cuentan para sus metas/,
  '¿puedes ver cuántas horas dormí?': /Hace falta que su Apple Watch/, '¿se puede conectar con Apple Health?': /No mira pasos/,
  '¿cómo funciona esto?': /«Qué puede hacer Focus»/, '¿qué puedes hacer?': /por temas y con un ejemplo/,
  '¿por qué la agenda siempre vuelve a hoy?': /parte en hoy/, 'estaba mirando el viernes en la agenda y se cambió a hoy, ¿por qué?': /parte en hoy/,
}

test('cada pregunta sobre la app trae lo que hay de verdad', () => {
  for (const [message, expected] of Object.entries(QUESTIONS)) assert.match(about(message), expected, message)
  assert.doesNotMatch(about('¿Cómo saco la cuenta regresiva de la pantalla de bloqueo?'), /Eliminar cuenta/)
  assert.doesNotMatch(about('¿cómo cambio lo de hoy en la agenda?'), /parte en hoy/)
})
test('lo demás sigue como estaba: ni la vida ni los pedidos preguntan por la app', () => {
  for (const message of ['¿puedo mover la reunión a las 5?', '¿puedes recordarme comprar pan?', '¿cómo hago una tortilla?', '¿dónde queda el teatro?', '¿cómo va mi semana?', 'avísame media hora antes',
    'mañana tengo reunión a las 4', '¿qué tengo hoy?', 'borra la reunión de mañana', 'no puedo ir a la reunión del jueves', '¿cómo le digo a mi jefe que no puedo ir?', '¿cómo saco una mancha de vino?',
    'no entiendo la materia de la prueba', '¿cómo bajo de peso?', '¿dónde es mi reunión de mañana?', 'explícame la fotosíntesis', '¿puedo dejar la tarea para mañana?', 'no encuentro mis llaves',
    'cuando llegue a la casa avísame que saque la ropa', 'me satura el trabajo', '¿alguien cumple años mañana?', 'no puedo ir porque tengo reunión, avísale a Ana', '¿quién viene a la reunión?', 'tengo demasiadas cosas que hacer',
    '¿por qué me siento cansado?', 'quiero una vida más simple', '¿qué hay de nuevo en el cine?', '¿cuántas cosas me quedan para hoy?', '¿cómo invito a Ana a la cena?', '¿dónde pago la cuenta del agua?',
    '¿cómo hago el resumen para mañana?', '¿dónde pongo la reunión con Ana, el martes o el jueves?', '¿cómo pongo límites en el trabajo?', '¿cuál es la fecha límite del informe?', '¿qué versión de la canción es mejor?',
    '¿es gratis el museo?', '¿cómo reporto un robo?', '¿cuántas reuniones tengo mañana?', '¿puedo imprimir el certificado en la casa?', 'no me escucha mi jefe en la reunión', '¿cómo empiezo el informe?',
    '¿puedo llamar a Ana a las 5?', '¿puedo llamar al banco mañana?', '¿cómo llego a fin de mes?', '¿cómo llego a tiempo a la reunión?', '¿cómo llego a un acuerdo con Diego?', '¿cómo hago un mapa conceptual?', 'pide un uber para las 8', '¿cómo puedo dormir mejor?', '¿cómo hago ejercicio en la casa?', 'dormí pésimo, ¿qué puedo mover?', '¿cómo mejoro mi salud?', '¿a qué hora tengo entrenamiento?', '¿cómo organizo mis ejercicios de química?',
    '¿cómo saco buenas notas en las pruebas de la universidad?', '¿dónde estudio música?', 'ponle color rojo a la tarjeta de Ana', 'avísame cuando llegue la tarjeta del banco', '¿cómo hago la entrega del informe?', '¿cuándo es la entrega del ensayo?', '¿qué música me recomiendas?', 'recuérdame poner música para la cena', 'mañana tengo que subir la tarea a Canvas', 'abre la reunión de mañana', 'tengo ensayo con la banda, llevar las canciones',
    'no alcancé a leer el capítulo, ¿cómo lo resumo?', '¿cuándo vence el arriendo?', 'la tarea vence mañana', '¿qué llevo a la cena?', 'quiero juntarme con Ana mañana', '¿cuánta propina dejo?', 'divide la tarea en partes', '¿dónde nos juntamos con Ana?', 'pídele a Ana el libro', 'mi agenda está llena, ¿qué muevo para mañana?', '¿por qué dura tanto la reunión?']) assert.equal(guideNote(message, BUILD), '', message)
})
test('los números del límite son los de la cuenta gratis', () => {
  const { nova_message, photo_analysis, errand } = __test__.LIMITS.free
  assert.ok(about('¿tienes límite de mensajes?').includes(`${nova_message.daily} mensajes al día contigo, ${photo_analysis.daily} fotos y ${errand.daily} encargos`))
  // Sin vender Focus Plus no se nombra. El día que se venda, lo que se dice son los límites que se aplican.
  assert.doesNotMatch(about('¿qué es Focus Plus?') + about('¿tienes límite de mensajes?'), /Plus/)
  const { cost: [price, only], limits: [limits] } = aboutPrice({ isOn: true, since: '2027-02-01T00:00:00Z' })
  assert.match(price, /es gratis.*50 mensajes al día.*30 encargos al mes, en vez de 10 y 3.*Ajustes › «Focus Plus»/); assert.match(only.before, /próxima actualización/)
  assert.match(limits, /^Gratis son 10 mensajes al día contigo, 5 fotos y 3 encargos al mes; con Focus Plus, 50 mensajes y 30 encargos/)
})
test('en la web y en las versiones con otros Ajustes no se agrega, y lo que una versión no tiene se dice', () => {
  const copying = '¿Puedo tener lo que anoto aquí también en mi calendario del trabajo?'
  for (const build of [null, undefined, 98]) assert.equal(guideNote(copying, build), '')
  assert.doesNotMatch(about(copying, 101), /Copiar en/)
  assert.match(about(copying, 101), /próxima actualización/)
  assert.doesNotMatch(about('la app me marea', 101), /una sola cosa/)
  assert.match(about('¿Cómo apago los mensajes que me mandas?', 117), /Un consejo al día/)
  assert.doesNotMatch(about('¿cómo hago que un aviso me diga qué llevar?', 124), /Qué recordar en el aviso/)
  assert.doesNotMatch(about('¿por qué desaparece el mensaje?', 125), /segundos/)
  assert.match(about('¿por qué la agenda no vuelve a hoy?', 125), /próxima actualización/)
  assert.doesNotMatch(about('¿cómo hago que me organices el día?', 128), /Armar mi día/)
  assert.match(about('¿te conectas con Waze?', 133), /próxima actualización/)
  assert.doesNotMatch(about('¿cómo hago un encargo?', 142), /Toca una idea/)
  assert.match(about('¿cómo hago una lista de compras?', 143), /próxima actualización/)
  assert.match(about('¿cómo divido la cuenta?', 144), /próxima actualización/)
  // Hasta la 141, Waze buscaba el nombre en vez de partir: eso no se promete ahí.
  assert.doesNotMatch(about('¿te conectas con Waze?', 141), /navegando|Ir a un lugar ahora/)
  // Creció dos veces: en la 134 se abre tocando el lugar, y desde la 135 también se pide.
  assert.match(about('¿puedo pedir un Uber desde aquí?', 134), /Tú no abres otras apps/)
  assert.match(about('¿te conectas con WhatsApp?', 134), /próxima actualización/)
  for (const message of ['¿te conectas con Salud?', '¿sabes cuánto dormí?']) { assert.match(about(message, 137), /próxima actualización/); assert.doesNotMatch(about(message, 137), /«Mirar en Salud»/); assert.match(about(message, 138), /«Mirar en Salud»/); assert.doesNotMatch(about(message, 138), /«Conectar con Salud»/) }
  // Hasta la 139 solo había una tarjeta, sin sonido, con lo de ahora.
  assert.match(about('¿cómo saco la tarjeta de la pantalla de bloqueo?', 139), /Mostrar lo de ahora/)
  // Desde la 139 tienen su página en Ajustes.
  assert.match(about('¿te conectas con Spotify?', 138), /«Abrir mi música»/)
  assert.match(about('¿cómo funciona esto?', 138), /«Cómo funciona Focus»/)
  for (const message of ['¿te conectas con Canvas?', '¿te conectas con Spotify?']) { assert.match(about(message, 135), /próxima actualización/); assert.doesNotMatch(about(message, 135), /«/) }
})
test('los nombres entre «» son los que se leen en la app', () => {
  const files = directory => readdirSync(directory, { withFileTypes: true }).flatMap(entry => entry.isDirectory() ? files(new URL(`${entry.name}/`, directory)) : entry.name.endsWith('.swift') ? [new URL(entry.name, directory)] : [])
  const app = files(new URL('../ios-native/Focus/', import.meta.url)).map(file => readFileSync(file, 'utf8')).join('\n')
  // Del propio iPhone, o ejemplos de lo que la persona puede decir.
  const others = new Set(['la oficina', 'abre Waze', 'avísame media hora antes que lleve la toalla', 'en el aviso del yoga agrega llevar agua', '+', 'Editar', 'Agregar widget', 'Permitir notificaciones', 'mañana dentista a las 4', 'despiértame a las 7', 'cuando llegue a la casa, recuérdame…', 'ya llamé al banco', 'yoga todos los martes a las 7', 'quita el yoga de los martes', 'de 10 de la noche a 4 de la mañana', 'me pides algo, lo busco y te aviso', '¿cuándo fue la última vez que…?', 'pon un temporizador de 10 minutos', 'llévame al dentista', 'pídeme un Uber a la casa', 'Escribirle a Diego', 'llama a mi mamá', 'avísale a Paula que no voy', 'conecta Spotify', 'conecta Salud', 'Pegar'])
  const names = new Set(Object.keys(QUESTIONS).concat('¿cuándo es el cumpleaños de Ana y dónde lo veo?', '¿cómo te digo un lugar?', '¿cómo te pido vacaciones?', '¿cómo hago una sesión de foco?', '¿dónde veo la privacidad?', '¿dónde veo las novedades?', '¿dónde veo la agenda?', '¿cómo hago para que hables más formal?')
    .flatMap(message => guideFor(message, BUILD)).flatMap(line => [...line.matchAll(/«([^»]+)»/g)].map(match => match[1])))
  assert.ok(names.size > 40, String(names.size))
  for (const name of names) assert.ok(others.has(name) || app.includes(`"${name}`) || app.includes(`«${name}»`), name)
})
test('va junto al mensaje, y no mientras hay una propuesta por confirmar', () => {
  const route = (message, extra = {}) => {
    const body = { ...sanitizeNovaRequest({ message, events: [], tasks: [], clientNow: NOW, clientTimezone: 'America/Santiago' }).body, iosBuild: BUILD, ...extra }
    return prepareNovaRoute(body, buildDateContext(NOW, 'America/Santiago'), selectNovaRoutes(body)[0]).reminder
  }
  assert.match(route('¿Dónde cambio el color de la app?'), /«Color e ícono»/)
  assert.doesNotMatch(route('¿qué tengo hoy?'), /esta app/)
  const pendingProposal = { mode: 'proposal', actions: [{ type: 'add_event', event: { id: 'e1', title: 'Dentista', date: '2026-12-23', time: '16:00' } }] }
  assert.doesNotMatch(route('¿cómo cambio la hora de la actividad?', { pendingProposal }), /esta app/)
})
