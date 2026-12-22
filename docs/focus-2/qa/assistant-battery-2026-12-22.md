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
