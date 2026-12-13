// Ventanas de envío de recordatorios vs. período del cron.
//
// El cron (.github/workflows/notifications-cron.yml) corre cada 5 min y envía
// el aviso de un offset si `offset - maxLate <= minsLeft <= offset`. Con
// maxLate = 4 para offsets ≤ 5 min (valor anterior) había fases del cron en
// las que NINGÚN tick caía en la ventana → el aviso de "en 5 min" / "ahora"
// no salía nunca.
//
// Runner: node --test (mismo que el resto de tests/).

import assert from 'node:assert/strict'
import { readFile } from 'node:fs/promises'
import test from 'node:test'

import { maxLateMinutesForOffset, classifyMoment } from '../src/utils/smartNotifications.js'

const OFFSETS = [0, 1, 5, 10, 15, 30, 60, 120, 1440]

async function cronPeriodMinutes() {
  const workflow = await readFile(
    new URL('../.github/workflows/notifications-cron.yml', import.meta.url),
    'utf8',
  )
  const m = workflow.match(/cron:\s*['"]\*\/(\d+) \* \* \* \*['"]/)
  assert.ok(m, 'el workflow debe declarar un cron */N')
  return Number(m[1])
}

test('toda ventana tardía supera un período completo del cron (+ margen)', async () => {
  const period = await cronPeriodMinutes()
  for (const offset of OFFSETS) {
    const maxLate = maxLateMinutesForOffset(offset)
    assert.ok(
      maxLate >= period + 2,
      `offset ${offset}: ventana ${maxLate} min < período ${period} + 2 de margen`,
    )
  }
})

test('con cualquier fase del cron, cada offset tiene al menos un tick dentro de su ventana', async () => {
  const period = await cronPeriodMinutes()
  for (const offset of OFFSETS) {
    const maxLate = maxLateMinutesForOffset(offset)
    // fase en pasos de 6 s; ticks cada `period` min alrededor del evento
    for (let phase = 0; phase < period; phase += 0.1) {
      let hits = 0
      for (let minsLeft = offset + 3 * period - phase; minsLeft >= offset - maxLate - period; minsLeft -= period) {
        if (minsLeft <= offset && minsLeft >= offset - maxLate) hits += 1
      }
      assert.ok(hits >= 1, `offset ${offset}, fase ${phase.toFixed(1)}: ningún tick en la ventana`)
    }
  }
})

test('un aviso nunca sale mucho después de que el evento empezó', () => {
  for (const offset of OFFSETS) {
    // minsLeft más tardío en el que todavía se envía este offset
    const latest = offset - maxLateMinutesForOffset(offset)
    // offsets cortos: a lo sumo ~7 min pasado el inicio; los largos nunca pasan del inicio
    assert.ok(latest >= -7, `offset ${offset}: se enviaría ${-latest} min después del inicio`)
    if (offset >= 10) assert.ok(latest >= 0, `offset ${offset}: no debe enviarse con el evento ya empezado`)
  }
  // Y si sale tarde, el copy lo sabe ("empezó hace N min"), no dice "en 5 min".
  assert.equal(classifyMoment(-3), 'late')
  assert.equal(classifyMoment(2), 'imminent')
})

test('las ventanas de los offsets por defecto no cambiaron (10/30/60)', () => {
  assert.equal(maxLateMinutesForOffset(10), 8)
  assert.equal(maxLateMinutesForOffset(30), 15)
  assert.equal(maxLateMinutesForOffset(60), 25)
  assert.equal(maxLateMinutesForOffset(120), 45)
  assert.equal(maxLateMinutesForOffset(1440), 120)
})
