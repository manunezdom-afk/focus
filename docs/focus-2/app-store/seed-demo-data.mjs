#!/usr/bin/env node
// Siembra datos de ejemplo (sintéticos) en el almacenamiento de pruebas de la
// app Debug del simulador, para las capturas de App Store. No toca el código
// de la app, ni cuentas, ni la red.
//
// Uso (la app debe estar cerrada):
//   TZ=Etc/GMT+12 node seed-demo-data.mjs <udid-del-simulador> [--done=1] [--undated=2]
//
// --done=N      tareas completadas que se siembran (0 a 3).
// --undated=N   tareas «Sin fecha» que se siembran (0 a 2). Con 0 la lista de
//               Pendientes cabe entera sobre la barra de pestañas.
//
// El almacenamiento de pruebas es el que usa la app con `--ui-testing`:
//   <contenedor>/Library/Application Support/Focus/UITests/guest/focus.v1.{events,tasks}.json
// Las fechas van en ISO 8601 sin fracciones (lo que espera `.iso8601` de Swift).

import { randomUUID } from 'node:crypto'
import { execFileSync } from 'node:child_process'
import { mkdirSync, rmSync, writeFileSync } from 'node:fs'
import { join } from 'node:path'

const udid = process.argv[2]
if (!udid) { console.error('Falta el UDID del simulador'); process.exit(2) }
const doneCount = Number((process.argv.find((a) => a.startsWith('--done=')) ?? '--done=1').split('=')[1])
const undatedCount = Number((process.argv.find((a) => a.startsWith('--undated=')) ?? '--undated=2').split('=')[1])

const now = new Date()
const iso = (d) => d.toISOString().replace(/\.\d{3}Z$/, 'Z')
// Hora local de la zona con la que corre este script (TZ) y la app (SIMCTL_CHILD_TZ).
function at(dayOffset, hh, mm = 0) {
  const d = new Date(now)
  d.setDate(d.getDate() + dayOffset)
  d.setHours(hh, mm, 0, 0)
  return d
}
const pad = (n) => String(n).padStart(2, '0')
console.log(`Hora local de siembra: ${pad(now.getHours())}:${pad(now.getMinutes())} (UTC${-now.getTimezoneOffset() / 60 >= 0 ? '+' : ''}${-now.getTimezoneOffset() / 60})`)

function event(dayOffset, start, end, title, section, extra = {}) {
  const [sh, sm = 0] = start
  const [eh, em = 0] = end
  return {
    id: randomUUID(), title, startTime: iso(at(dayOffset, sh, sm)), endTime: iso(at(dayOffset, eh, em)),
    section, status: 'scheduled', featured: false, linkedTaskIds: [], ...extra,
  }
}

const events = [
  // Hoy
  event(0, [11, 30], [12, 30], 'Reunión de equipo', 'reunion'),
  event(0, [13, 30], [14, 30], 'Almuerzo', 'descanso'),
  event(0, [18, 0], [19, 0], 'Entrenar', 'entrenamiento'),
  // Próximos días
  event(1, [9, 0], [10, 0], 'Clase de inglés', 'estudio'),
  event(1, [12, 0], [13, 0], 'Cita con el dentista', 'personal'),
  event(2, [10, 0], [12, 0], 'Bloque de foco', 'foco', { subtitle: 'Propuesta' }),
  event(2, [19, 30], [21, 0], 'Cena con amigos', 'personal'),
  event(3, [11, 0], [12, 0], 'Reunión con el cliente', 'reunion'),
  event(3, [18, 0], [19, 0], 'Entrenar', 'entrenamiento'),
  event(5, [10, 0], [11, 0], 'Entrenar', 'entrenamiento'),
  event(6, [13, 0], [15, 0], 'Almuerzo familiar', 'personal'),
  event(7, [9, 30], [10, 30], 'Reunión de equipo', 'reunion'),
  event(8, [9, 0], [10, 0], 'Clase de inglés', 'estudio'),
  event(9, [10, 0], [12, 0], 'Bloque de foco', 'foco', { subtitle: 'Informe mensual' }),
]

function task(title, priority, category, due, done = false, extra = {}) {
  const t = { id: randomUUID(), title, done, priority, category, subtasks: [], ...extra }
  if (due) {
    t.dueDate = iso(at(due.day, 0, 0))
    if (due.time) t.dueTime = iso(at(due.day, due.time[0], due.time[1] ?? 0))
  }
  return t
}

const tasks = [
  task('Enviar la propuesta al cliente', 'alta', 'hoy', { day: 0, time: [17, 0] }),
  task('Revisar el presupuesto del mes', 'alta', 'semana', { day: 1 }),
  task('Preparar la presentación', 'media', 'semana', { day: 2, time: [9, 0] }),
  task('Pedir hora en la peluquería', 'media', 'semana', { day: 3 }),
  task('Comprar los regalos', 'media', 'semana', { day: 4 }),
  task('Devolver los libros a la biblioteca', 'baja', 'semana', { day: 5 }),
  ...[
    task('Renovar el seguro del auto', 'baja', 'algun_dia', null),
    task('Ordenar el escritorio', 'baja', 'algun_dia', null),
  ].slice(0, undatedCount),
  // Completadas (las más recientes primero en la lista «Completadas»)
  ...[
    ['Pagar la cuenta de la luz', 'media', { day: 0 }, 9, 12],
    ['Responder el correo del proveedor', 'media', { day: 0 }, 8, 40],
    ['Reservar la sala de reuniones', 'baja', { day: -1 }, 17, 5],
  ].slice(0, doneCount).map(([title, priority, due, h, m]) =>
    task(title, priority, 'hoy', due, true, { doneAt: iso(at(0, h, m)) })),
]

const container = execFileSync('xcrun', ['simctl', 'get_app_container', udid, 'me.usefocus.app', 'data'], { encoding: 'utf8' }).trim()
const root = join(container, 'Library', 'Application Support', 'Focus', 'UITests')
rmSync(root, { recursive: true, force: true })
const guest = join(root, 'guest')
mkdirSync(guest, { recursive: true })
writeFileSync(join(guest, 'focus.v1.events.json'), JSON.stringify(events))
writeFileSync(join(guest, 'focus.v1.tasks.json'), JSON.stringify(tasks))
console.log(`Sembrados ${events.length} eventos y ${tasks.length} tareas (${tasks.filter((t) => t.done).length} completadas) en ${guest}`)
