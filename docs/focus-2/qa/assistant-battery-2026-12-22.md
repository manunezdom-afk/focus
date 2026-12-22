# Batería del asistente: velocidad, consejos y ajustes (2026-12-22)

50 peticiones nuevas con `gpt-5.6-luna` real y el circuito completo del servidor, con la base de datos simulada: 22 de agenda enredada, 14 consejos y 14 mensajes en 5 conversaciones. Cuesta unos US$0,02 y tarda menos de un minuto.

```sh
node docs/focus-2/qa/assistant-battery-2026-12-22/run.mjs salida.json            # las 50
node docs/focus-2/qa/assistant-battery-2026-12-22/run.mjs salida.json --only=E21,D2
```

## Resultado

| | Antes (`b79f115`) | Ahora |
|---|---|---|
| Peticiones con una sola respuesta correcta | 13 de 21 | 21 de 21 (tres vueltas seguidas) |
| Varias actividades en un mensaje, mediana | 2,98 s | 1,9 a 2,2 s |
| Un evento o un cambio, mediana | 1,78 s | 1,4 a 1,5 s |
| Consejos, mediana | 2,00 s | 1,6 a 1,8 s |
| El 10 % más lento | 3,6 s o más | 2,4 a 2,9 s o más |

Tiempos del servidor medidos desde el Mac del dueño, sin la base de datos ni la red del teléfono. Regresión de las baterías anteriores: 24 de 25 frases con varias actividades (la otra no tiene una respuesta única) y las 25 del día 21, leídas a mano.

## Qué hizo más rápida la respuesta

- **El modelo escribe menos.** Cada acción pedía 19 campos, casi todos vacíos. `NOVA_WIRE_SCHEMA` pide solo los de su tipo y `expandNovaPlan` repone los demás antes de validar con el contrato de siempre.
- **La app adelanta su consulta previa** (build 52). Antes de cada mensaje comprueba que el servidor sea el esperado; ahora lo hace mientras se escribe o se dicta. Vale para un solo mensaje, caduca a los 30 segundos y no envía nada de la persona. Ahorra unos 0,2 a 0,35 s.

Medido y no activado: el nivel rápido de OpenAI (`service_tier: "priority"`) baja entre 12 % (consejos) y 40 % (varias actividades) más, pero cobra más por mensaje. Es una decisión de gasto del dueño y obliga a cambiar `aiPricing.js` y la reserva de `novaAdmission.js`.

## Qué falló y cómo quedó

| Caso | Antes | Ahora |
|---|---|---|
| Recomienda días y horas, y la persona dice «dale, agéndalos» | «No alcancé a preparar el cambio» | Crea esos bloques. Si la recomendación no traía hora, queda como propuesta |
| «Me conviene hoy o mañana», «cuánto tiempo libre tengo» | Se equivocaba de día y calculaba mal | Recibe los huecos (`freeSlots`) y el nombre de cada día ya calculados |
| «El dentista se atrasó 20 minutos», «ahora es media hora más tarde» | Preguntaba | Lo cambia; la suma la hace el servidor |
| «Ya llamé al banco», «hazla de 2 horas» | Rechazado | Hecho |
| «Todos los martes a las 6 tengo inglés» | Preguntaba si era recurrente | Se repite 12 semanas |
| «Estudiar 2 horas antes del dentista», «a esta misma hora» | Preguntaba la hora | La calcula |
| «El 24 a las 9 de la noche cena y a las 12 los regalos» | A veces guardaba las 00:00 del 24 | Siempre las 00:00 del 25 |
| «Organízame el miércoles…» y después «ponlo más tarde», «que sean 2 horas», «mejor el jueves» | Rechazado | Ajusta la propuesta, que se sigue confirmando a mano |

Aceptar un consejo solo puede crear lo que la recomendación decía, con ese día y esa hora. No borra, no cambia lo guardado, y un segundo «sí» después del recibo no crea nada otra vez. Las pruebas están en `tests/nova-advice.test.js` y `tests/nova-compact-plan.test.js`.

## Conversaciones largas (la misma tarde)

El dueño mandó una captura: contó que le gusta ir en la mañana al Sportlife, preguntó «¿qué guardaste?» y Focus contestó «No hice cambios. Cuéntame qué necesitas». Reproducido 3 de 3 veces. El modelo había contestado bien («Guardé que prefieres ir al Sportlife por la mañana») y el servidor lo reemplazó.

```sh
node docs/focus-2/qa/assistant-battery-2026-12-22/conversaciones.mjs salida.json             # 18 conversaciones, 102 mensajes, unos US$0,07
node docs/focus-2/qa/assistant-battery-2026-12-22/conversaciones.mjs salida.json --only=V1,N3
```

Simula la app: recibos, propuestas y recuerdos entre mensaje y mensaje. Marca «REGLA» cuando el servidor cambió lo que escribió el modelo.

| | Primera vuelta | Ahora |
|---|---|---|
| V1 a V10, usadas para corregir (55 mensajes) | 12 estropeados por reglas | 0 |
| N1 a N8, escritas después (47 mensajes) | 2 | 1 |
| Mediana | 1,6 s | 1,5 s |

El que queda (N5, «el viernes viajo a La Serena») pregunta la hora, que es razonable. Son vueltas únicas de un modelo que varía: otra vuelta puede dar uno o dos casos distintos.

### Qué se perdía

| Causa | Cambio |
|---|---|
| Con 30 eventos y 15 tareas solo cabían los 2 últimos mensajes (máximo 6) | Hasta 20; entre 10 y 20 con la agenda llena |
| Los recuerdos solo viajaban si compartían una palabra con el mensaje | Van siempre, primero los relacionados. Los sensibles siguen sin salir del iPhone |
| Al guardar algo, el modelo no podía decir nada más | Sigue conversando debajo del recibo |
| «¿Qué guardaste?» se tomaba por una promesa falsa | Se contesta si hay respaldo (recibo, agenda o recuerdo); si no lo hay, se reintenta |
| «Dale agéndalo» después de otra pregunta, «y el viernes también», «no, mejor a la 1», «déjala como estaba», «y café» | Se entienden por la conversación, con la hora y el día comprobados |
| Lo que solo se entiende por el contexto | Queda como propuesta por confirmar en vez de rechazarse |

### ¿Hace falta un modelo mejor?

`gpt-5.6-terra`, medido en tres de las conversaciones (V3, V8 y V10, 16 mensajes), cuesta diez veces más y no siguió mejor el hilo que Luna; pedirle a Luna que razone más (`--effort=low`) sube la mediana de 1,7 a 2,1 s y no reduce los fallos. Se mantiene Luna sin razonamiento en el primer intento.

## Mensajes enredados, sin bloqueos por palabras (22-12, más tarde)

El dueño mandó «No te dije que tengo un partido de fútbol a las dos de la tarde y a las 12 o sea como en dos horas más tengo que seguir trabajando Focus» y recibió «No alcancé a preparar el cambio». Repetido con la IA real, el modelo había entendido las dos cosas; el servidor descartó todo porque una venía como cambio de un evento y el mensaje no traía un verbo como «mueve» o «cambia». La corrección anterior (build 53) solo cubría siete de esas reglas y solo con conversación previa.

```sh
node docs/focus-2/qa/assistant-battery-2026-12-22/enredados.mjs salida.json   # 44 mensajes, unos US$0,02
```

Además de la respuesta del servidor, comprueba que la app instalada (build 54) la aceptaría.

| Última vuelta | Resultado |
|---|---|
| Mensajes enredados | 31 de 31 con respuesta única salieron como se esperaba; los otros 13 se leyeron a mano |
| Terminaron en un error genérico | 0 de 44 |
| Rechazados por las reglas de la app | 0 de 44 |
| Conversaciones largas (102 mensajes) | 0 errores genéricos |
| Las 50 peticiones anteriores | 20 de 21 con respuesta única; la otra preguntó cuánto rato estudiar (corregido después) |
| Mediana | 1,6 s; pensar dos veces lleva unos 3 s |

La base de datos es simulada y las reglas de la app están copiadas en el probador, no ejecutadas en un iPhone. Son pocas vueltas de un modelo que varía.
