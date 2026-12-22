# Dictados largos y pruebas en la cuenta real — 22 de diciembre de 2026 (build 55)

El dueño reportó: «cuando le hablo con muchas cosas, no lo manda, se queda quieto, se borra». Pidió además al menos 25 pruebas reales en su propia cuenta.

## Qué fallaba

| Dónde | Qué pasaba | Arreglo |
|---|---|---|
| iPhone | El reconocedor de Apple empieza una frase nueva en cada pausa. Focus mostraba solo la última y el resto se borraba. | `VoiceTranscript` guarda cada frase cerrada; las pausas se unen con una coma. |
| iPhone | A los pocos segundos de silencio se cerraba el micrófono, y un final vacío dejaba la hoja sin texto. | Más tiempo para pensar (10 s sin hablar, 15 s después de hablar, 5 min en total). Si el reconocedor se corta, sigue escuchando con el mismo texto. «Enviar» funciona también mientras escucha. |
| iPhone | Un solo evento con título raro botaba la lista entera. | `NovaActionValidator` ordena el título y deja fuera solo lo imposible, y lo dice. |
| Servidor | Las reglas de palabras se aplicaban al mensaje completo: una frase dudosa rechazaba las otras quince cosas. | Cada actividad se revisa contra su propia frase. |
| Servidor | «A las 4:30» (así escribe el iPhone «cuatro y media») se guardaba a las 4:30 de la madrugada. | Una hora sin AM/PM en una actividad de día es de la tarde. |
| Servidor | «Bórrala», «al final no voy», «llamé al banco» hacían pensar dos veces o preguntar. | El servidor se guía por lo que nombró la última respuesta. |
| Servidor | «Los lunes miércoles y viernes» sin comas, «el 3 de marzo es el cumpleaños de mi mamá» y «hoy a medianoche» se rechazaban aunque la IA hubiera entendido. | Se aceptan días separados solo por espacios, hechos con fecha y sin hora, y la medianoche dicha con palabras. |
| iPhone | Enviar y salir de la app, o bloquear el teléfono, congelaba la petición. | La app pide tiempo a iOS hasta recibir la respuesta. Si iOS la cierra igual, el mensaje aparece al volver con «Reintentar» y no se repite nada. |
| iPhone | Con señal débil se rendía a los 5 segundos y decía «Estamos actualizando el asistente», que no era cierto. | Reintenta el mismo envío hasta tres veces y, sin internet, lo dice con esas palabras. |
| iPhone | Tras una hora vencía el permiso y el mensaje moría con «Tu sesión expiró». | Renueva el permiso y manda el mismo mensaje, sin que la persona haga nada. |
| iPhone | Un envío cortado a la mitad dejaba ese mismo texto fallando por 24 horas. | El siguiente intento sale como un envío nuevo. |
| iPhone | Lo recién creado subía a la nube y volvía con diferencias invisibles; si justo pedías cambiarlo, decía «Los elementos cambiaron». | Solo cuenta como cambio lo que una persona vería. |
| iPhone | Tocar la X después de «Enviar» mandaba igual. | La X siempre cancela. |

## Lo que apareció el mismo día y también quedó resuelto

| Dónde | Qué pasaba | Arreglo |
|---|---|---|
| Servidor | «Cambia la reunión a las 4:30»: había dos reuniones con nombres parecidos y se cambió la de la otra semana. | Con dos que calzan, se pregunta cuál. «La de hoy» o «la del martes» se entienden solas. |
| Servidor | A los cinco mensajes seguidos decía que esperara. | Quince por minuto. Una variable de Vercel seguía imponiendo el límite viejo; el chequeo diario ahora muestra el que rige de verdad. |
| iPhone | «Tengo que… en 5 minutos» se guardaba y no avisaba: solo avisaba si el mensaje decía «recuérdame» o «avísame». | Toda actividad con hora avisa 10 minutos antes y a la hora, también con Focus abierto. Se cambia en Ajustes o en cada actividad, y el recibo dice cuándo va a avisar. |
| Servidor | «En 1 minuto», dicho a los 55 segundos, daba una hora que ya había pasado al llegar la respuesta. | Se cuenta desde el minuto más cercano. |
| Servidor | «El sábado a las 9 es el cumpleaños de mi mamá, ¿qué le regalo?» se contestaba como si estuviera guardado, sin guardarlo. | Se anota y se contesta. Si la IA solo contesta, lo piensa otra vez. |
| Servidor | Repetir algo que ya estaba guardado proponía duplicarlo. | No se duplica; lo nuevo (un aviso, una alarma, cuánto dura) se agrega a la actividad que está. |
| iPhone | Un evento del Calendario mostraba el link escrito en gris y al tocarlo mandaba al Calendario. | Se abre y se cambia en Focus, y el link es un botón («Unirse a Zoom»). |

Alarmas (nuevo): «despiértame a las 9» pone una alarma con AlarmKit, que suena con el iPhone en silencio. Necesita iOS 26 y un permiso aparte. Sin eso llega una notificación, y Focus lo dice. La alarma vive en Focus: no aparece en la app Reloj.

### Con la IA real, sin tocar cuentas

| Qué | Resultado |
|---|---|
| 18 mensajes que cuentan algo, preguntan algo o las dos cosas, seis veces cada uno | 108 de 108 |
| 25 pedidos de alarma o aviso, tres veces cada uno | 75 de 75 |
| 27 pedidos con el chat y la agenda llenos, dos veces cada uno | 54 de 54 |
| 6 cambios con dos reuniones parecidas, tres veces cada uno | 17 de 18; en el otro preguntó cuál, sin cambiar nada |

### Límites que se conocen

- Un evento que termina pasada la medianoche se guarda hasta las 23:59.
- Un evento del iPhone cambiado en Focus no sigue los cambios posteriores del original, y el aviso del Calendario suena a la hora vieja.
- El iPhone guarda una cantidad limitada de alarmas: Focus pone las 24 más próximas y las demás avisan con una notificación hasta que se vuelve a abrir la app.

## Cómo se prueba

- `scripts/voice-lab.sh largo`: pasa una grabación por el mismo código del micrófono dentro del iPhone y compara palabra por palabra. El audio no sale del teléfono.
- `scripts/account-lab.sh`: escribe y dicta en la conversación real de la cuenta abierta en el iPhone, contra producción, compara con `scripts/account-lab/casos.py` y deja la cuenta como estaba. Lleva un diario: si se corta, la siguiente vez limpia lo que quedó.
- `tests/nova-perfect-plans.test.js`, `tests/nova-perfect-changes.test.js` y `tests/nova-perfect-routines.test.js`: 297 pruebas con el plan de la IA ya bien hecho. El servidor no puede rechazarlas, cambiarlas ni pensarlas dos veces. Es gratis y encuentra los falsos rechazos.

Los dos primeros existen solo en builds Debug.
