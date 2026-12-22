import test from 'node:test'
import assert from 'node:assert/strict'
import { relativeTimeEvidence } from '../api/_lib/novaTemporalEvidence.js'
import {validateNovaPlan,relativeDepartureSchedule} from '../api/_lib/novaContract.js'
import {buildDateContext} from '../api/_lib/dateContext.js'
import {wireAction,wirePlan} from './helpers/novaFixtures.js'
const context=buildDateContext(Date.parse('2026-09-10T13:13:00Z'),'America/Santiago')
const cases=[
 ['Hoy día como dos horas más tengo que salir a jugar fútbol','Jugar fútbol',120],
 ['en dos horas tengo fútbol','Fútbol',120],
 ['como en dos horas salgo a jugar','Salir a jugar',120],
 ['dos horas más y tengo que salir','Salir',120],
 ['en una hora más me voy','Irse',60],
 ['como media hora más tengo que salir','Salir',30],
 ['tipo en 20 minutos me voy','Salir',20],
 ['dentro de cuarenta y cinco minutos tengo reunión','Reunión',45],
 ['en unas tres horas tengo que buscar a Ana','Buscar a Ana',180],
 ['en una hora y media tengo fútbol','Fútbol',90],
 ['en cuarenta minutos tengo futbl','Fútbol',40],
]
function result(message,title,time,date=context.todayISO,changes={}) {
 return validateNovaPlan({userMessage:message,dateContext:context,payload:wirePlan([wireAction({type:'create_event',title,sourceText:message,dateISO:date,time,...changes})])})
}
for(const [message,title,minutes] of cases)test(`relative event: ${message}`,()=>{
 const expected=buildDateContext(Date.parse(context.nowISO)+minutes*60000,context.tz)
 assert.equal(relativeTimeEvidence(message)?.minutes,minutes)
 const out=result(message,title,expected.currentTime24)
 assert.equal(out.validation.ok,true,JSON.stringify(out.validation))
 assert.equal(out.mode,'chat_with_action');assert.equal(out.actions.length,1)
 assert.equal(out.actions[0].event.date,expected.todayISO)
 assert.equal(out.actions[0].event.endTime,null)
 // La suma la hace el servidor: un error de cálculo del modelo no llega a la persona.
 for(const slip of ['15:00',expected.currentTime24.slice(0,3)+'00']){
  const fixed=result(message,title,slip)
  assert.equal(fixed.validation.ok,true,JSON.stringify(fixed.validation))
  assert.deepEqual(fixed.actions,out.actions)
 }
})
// Dicho casi al cambiar el minuto, «en 1 minuto» no puede quedar para una hora que ya pasó cuando llega la respuesta.
for(const [second,minutes,expected] of [[55,1,'10:15'],[20,1,'10:14'],[50,5,'10:19'],[10,5,'10:18']])test(`relative event: en ${minutes} min a los ${second} segundos`,()=>{
 const now=buildDateContext(Date.parse(`2026-09-10T13:13:${second}Z`),'America/Santiago'),message=`en ${minutes} minutos tengo que sacar la comida del horno`
 const out=validateNovaPlan({userMessage:message,dateContext:now,payload:wirePlan([wireAction({type:'create_event',title:'Sacar la comida del horno',sourceText:message,dateISO:now.todayISO,time:'10:13'})])})
 assert.equal(out.validation.ok,true,JSON.stringify(out.validation))
 assert.equal(buildDateContext(Date.parse(`2026-09-10T${expected}:00-03:00`),'America/Santiago').currentTime12.replace(/^0/,'').slice(0,5),out.actions[0].event.time.slice(0,5))
})
for(const [message,time,date] of [['hoy más rato como a las 5 salgo','17:00',context.todayISO],['mañana como a las 8 tengo fútbol','20:00',context.tomorrow]])test(message,()=>{
 const out=result(message,message.includes('fútbol')?'Fútbol':'Salir',time,date)
 assert.equal(out.validation.ok,true,JSON.stringify(out.validation));assert.equal(out.actions[0].event.date,date)
})
test('relative evidence does not turn duration, vagueness, quantities or alternatives into a start',()=>{
 for(const message of ['jugar fútbol dos horas más','estudiar por dos horas más','hace dos horas salí','en un rato salgo',
  'voy a pagar en 20 cuotas','salgo en dos horas o tres horas','en dos horas salgo y en 40 minutos vuelvo',
  'en dos horas después del almuerzo salgo','no salgo en dos horas','quizás salgo en dos horas','¿salgo en dos horas?']) {
  assert.equal(relativeDepartureSchedule(message,context),null,message)
 }
})
test('today relative time can cross midnight without silently changing elapsed time',()=>{
 const late=buildDateContext(Date.parse('2026-09-11T02:13:00Z'),'America/Santiago')
 const message='hoy como dos horas más tengo que salir'
 const out=validateNovaPlan({userMessage:message,dateContext:late,payload:wirePlan([wireAction({type:'create_event',title:'Salir',sourceText:message,dateISO:'2026-09-11',time:'01:13'})])})
 assert.equal(out.validation.ok,true,JSON.stringify(out.validation));assert.equal(out.mode,'chat_with_action')
})
test('missing time asks specifically, while unrelated schema failures never invent missing information',()=>{
 const message='tengo que salir más rato'
 assert.equal(result(message,'Salir','17:00').reply,'¿A qué hora más o menos?')
 const invalid=validateNovaPlan({payload:{},userMessage:message,dateContext:context})
 assert.equal(invalid.actions.length,0);assert.doesNotMatch(invalid.reply,/seguridad|detalle|a qué hora/i)
})

test('an approximate time-only answer uses the pending conversation without inventing an activity',()=>{
 const history=[{role:'user',content:'tengo que salir a jugar fútbol'}, {role:'assistant',content:'¿A qué hora?'}]
 const message='como dos horas más'
 const payload=wirePlan([wireAction({type:'create_event',title:'Jugar fútbol',sourceText:message,dateISO:context.todayISO,time:'12:13'})])
 const out=validateNovaPlan({userMessage:message,history,payload,dateContext:context})
 assert.equal(out.validation.ok,true,JSON.stringify(out.validation));assert.equal(out.actions.length,1)
 assert.equal(validateNovaPlan({userMessage:message,payload,dateContext:context}).actions.length,0)
})
