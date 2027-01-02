#!/usr/bin/env node
// Siembra datos de ejemplo (sintéticos) en el almacenamiento de pruebas de la
// app Debug del simulador, para las capturas de App Store. No toca el código
// de la app, ni cuentas, ni la red.
//
// Uso (la app debe estar cerrada): node seed-demo-data.mjs <udid-del-simulador>
//
// Todo queda para el próximo martes, un día cualquiera de trabajo: `Capturas.swift`
// abre la app en ese día (`--home-day`) y a las 9:41 (`--home-hour`).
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
const now = new Date()
// El próximo martes, igual que en `Capturas.swift`.
const ahead = [1, 2, 3, 4, 5, 6, 7].find((n) => new Date(now.getFullYear(), now.getMonth(), now.getDate() + n).getDay() === 2)
const iso = (d) => d.toISOString().replace(/\.\d{3}Z$/, 'Z')
function at(dayOffset, hh, mm = 0) {
  const d = new Date(now)
  d.setDate(d.getDate() + ahead + dayOffset)
  d.setHours(hh, mm, 0, 0)
  return d
}
function event(dayOffset, start, end, title, section, extra = {}) {
  const [sh, sm = 0] = start
  const [eh, em = 0] = end
  return {
    id: randomUUID(), title, startTime: iso(at(dayOffset, sh, sm)), endTime: iso(at(dayOffset, eh, em)),
    section, status: 'scheduled', featured: false, linkedTaskIds: [], ...extra,
  }
}

const events = [
  // El día de la captura
  event(0, [11, 30], [12, 30], 'Reunión de equipo', 'reunion'),
  event(0, [13, 30], [14, 30], 'Almuerzo con Ana', 'personal'),
  event(0, [18, 0], [19, 0], 'Natación', 'entrenamiento'),
  // Los que siguen
  event(1, [9, 0], [10, 0], 'Clase de inglés', 'estudio'),
  event(1, [16, 0], [17, 0], 'Dentista', 'personal'),
  event(2, [10, 0], [12, 0], 'Terminar la propuesta', 'foco'),
  event(2, [20, 0], [21, 30], 'Cena con amigos', 'personal'),
  event(3, [11, 0], [12, 0], 'Reunión con el cliente', 'reunion'),
  event(3, [18, 0], [19, 0], 'Yoga', 'entrenamiento'),
  event(4, [10, 0], [12, 0], 'Paseo en bicicleta', 'entrenamiento'),
  event(5, [13, 0], [15, 0], 'Almuerzo familiar', 'personal'),
  event(7, [11, 30], [12, 30], 'Reunión de equipo', 'reunion'),
  event(8, [9, 0], [10, 0], 'Clase de inglés', 'estudio'),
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
  task('Comprar el regalo de Paula', 'alta', 'hoy', { day: 0 }),
  task('Revisar el presupuesto del mes', 'media', 'semana', { day: 1 }),
  task('Preparar la presentación', 'media', 'semana', { day: 2, time: [9, 0] }),
  task('Pedir hora en la peluquería', 'media', 'semana', { day: 3 }),
  task('Devolver los libros a la biblioteca', 'baja', 'semana', { day: 5 }),
  task('Renovar el seguro del auto', 'baja', 'algun_dia', null),
]

const container = execFileSync('xcrun', ['simctl', 'get_app_container', udid, 'me.usefocus.app', 'data'], { encoding: 'utf8' }).trim()
const root = join(container, 'Library', 'Application Support', 'Focus', 'UITests')
rmSync(root, { recursive: true, force: true })
const guest = join(root, 'guest')
mkdirSync(guest, { recursive: true })
writeFileSync(join(guest, 'focus.v1.events.json'), JSON.stringify(events))
writeFileSync(join(guest, 'focus.v1.tasks.json'), JSON.stringify(tasks))
console.log(`Sembrados ${events.length} eventos y ${tasks.length} tareas para el ${at(0, 0).toLocaleDateString('es-CL')} en ${guest}`)
