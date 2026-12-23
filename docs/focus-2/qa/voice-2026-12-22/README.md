# Dictados largos, avisos, planes y pruebas en la cuenta real — 22 de diciembre de 2026 (builds 55 a 58)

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
| iPhone | La pestaña Focus abría arriba de la conversación, no en lo último, y no se distinguía de Hoy. | Abre siempre en lo último y ofrece planes de un toque. La propuesta se lee como la agenda, por día (build 56). |
| iPhone | Un segundo después de abrir, preparar el dictado ocupaba el hilo de la pantalla y podía estorbar al primer toque. | Se prepara aparte (build 56). |
| Servidor | «Ya lo compré», «y también una hora antes», «cámbiale el nombre» o «todos los meses», dicho después, cambiaba otra cosa o volvía a preguntar. | Se entiende con lo que se acaba de hablar. |
| Servidor | Ajustar un plan («mañana no puedo», «y el jueves tampoco», «ok») hacía dudar, duplicaba tareas o preguntaba de nuevo. | El plan se corre, no pierde nada y se guarda con un «ok». |
| Servidor y iPhone | Sin pendientes anotados, «Preparar mañana» respondía sobre «tus pendientes» y no servía de nada. Lo encontró el dueño en su primer uso real. | Focus pregunta qué hay que hacer y, con lo que se le cuente, arma el plan con horas (build 57 y servidor). |
| Servidor | En un plan, dos bloques podían quedar encima; «listo» no siempre lo guardaba; «alárgala media hora» podía dejarla en media hora. | El bloque se corre al hueco más cercano, «listo» guarda y la media hora se suma. |
| Servidor | Un dictado largo (más de dos minutos, o menos dentro de un plan) no llegaba a la IA: el servidor contaba cada letra como si fuera una palabra y lo rechazaba. En la app parecía que el mensaje se borraba. | Caben hasta 4.000 caracteres con la conversación anterior, dentro del mismo tope de gasto. |
| Servidor | Con un plan en pantalla, «también tengo que lavar el auto» preguntaba «¿a qué hora más o menos?» y se perdía. | Se suma al plan, con su día y su hora. |
| Servidor | Preparar una prueba podía proponer bloques después de la prueba, y «¿qué hago ahora?» contestaba con lo conversado y no con la agenda. | Lo que prepara algo queda antes de que empiece, y se decide con la agenda. |
| Laboratorio | La prueba en la cuenta se abrió mientras el dueño usaba Focus: le cerró la app y, al cortarse, dejó un recordatorio y dos mensajes. | No arranca si la persona escribió hace menos de 5 minutos, el script pide confirmar que el iPhone está libre y lo que deje una prueba cortada se borra solo al abrir Focus (build 57). |

| iPhone | **En iOS 17 Focus no podía bajar nada del servidor** («No se pudo actualizar tu día»), en todos los builds. El servidor manda las fechas con microsegundos y el lector de fechas de iOS 17 no las acepta. No se vio antes porque todo se probó en iOS 26. Lo reportó el dueño por una persona con iPhone SE. | Las fechas se leen igual en todas las versiones, una fila ilegible no frena las demás, un corte de conexión ya no tapa el día guardado y hay una corrida en iOS 17 y 18 en GitHub (`ios-anteriores.yml`) (build 58). |
| iPhone | Antes de iOS 26, al deslizar en Hoy el saludo se veía a través de la barra de arriba. | La barra tiene fondo en esas versiones (build 58). |
| Servidor | Una hora sin día que ya había pasado («definir las vacaciones a las 10:30», dicho de noche) no quedaba en la agenda, o quedaba en el pasado. | Es la próxima que viene: esas 10:30 son las de mañana. |
| Servidor | Un compromiso sin hora («mañana tengo universidad y almuerzo, y a las 6 dentista») quedaba como pendiente suelto o tomaba la hora de otro. | Guarda lo que tiene hora y pregunta por los demás, cada uno por su nombre. |
| Servidor | En un dictado largo con una sola hora, esa actividad podía perderse. | Si una hora dicha no quedó en nada, la IA lo mira otra vez. |
| iPhone | Los consejos venían apagados, sin sonido, y con Focus abierto no se veían. | Consejos, mensajes del día y resumen de la mañana llegan solos, también con Focus abierto, y nombran lo que la persona tiene (build 58). |

Alarmas (nuevo): «despiértame a las 9» pone una alarma con AlarmKit, que suena con el iPhone en silencio. Necesita iOS 26 y un permiso aparte. Sin eso llega una notificación, y Focus lo dice. La alarma vive en Focus: no aparece en la app Reloj.

### Con la IA real, sin tocar cuentas

| Qué | Resultado |
|---|---|
| 18 mensajes que cuentan algo, preguntan algo o las dos cosas, seis veces cada uno | 108 de 108 |
| 25 pedidos de alarma o aviso, tres veces cada uno | 75 de 75 |
| 27 pedidos con el chat y la agenda llenos, dos veces cada uno | 54 de 54 |
| 6 cambios con dos reuniones parecidas, tres veces cada uno | 17 de 18; en el otro preguntó cuál, sin cambiar nada |
| Los 33 casos de la prueba en la cuenta, con el teléfono simulado | 33 de 33 en la tarde. Con el código final, ya de noche, 30 de 33: en dos la hora que dice el caso ya había pasado, y en un dictado de 17 cosas la IA dejó fuera una |
| 49 conversaciones de varios mensajes, con el código publicado al final | 48 de 49; en la otra «gimnasio a las 7» quedó a las 7:00 y se corrigió al decir «de la tarde». 1,8 s de promedio |
| Los pedidos de un toque de la pestaña Focus (13 conversaciones), en la mañana, la tarde y la noche | Todos dan un plan o una respuesta útil |
| Planear la semana, dejar fuera uno o dos días y guardar con «ok» o «guárdalo», cinco veces | Las cinco guardaron el plan completo |
| Planear sin tener nada anotado: contar qué hay que hacer, ajustar y guardar, a dos horas distintas del día | 12 conversaciones; todas terminan con su plan |
| Sumar algo con el plan ya en pantalla («también tengo que lavar el auto»), tres conversaciones a dos horas del día, tres veces cada una | 18 de 18 |
| Dictados de 971 y 1.942 caracteres | Llegan enteros a la IA. En un plan, las 14 cosas quedaron con hora; sueltos, guardó 11 y dejó fuera una |
| Una hora sin día que ya pasó («definir las vacaciones a las 10:30», dicho de noche) y variantes | 18 de 18 |
| Compromisos sin hora, y un dictado largo con una sola hora, con el código publicado | 12 de 12 y 3 de 3 |
| Los 33 casos otra vez, con el código publicado al final | 33 de 33 |

### En el simulador

| Qué | Resultado |
|---|---|
| Un aviso real de iOS con Focus abierto y otro con Focus cerrado | Llegaron los dos |
| Una alarma real (AlarmKit) con Focus cerrado | Sonó |
| Pruebas de la app, build 57 | 327 pasan, 2 se omiten y ninguna falla |
| Pruebas de pantalla, build 57 | Pestaña Focus 8 de 8; conversación, propuestas y Hoy 24 pasan y 1 se omite; recorrido básico, consejos, prioridades y micrófono 22 pasan y 3 se omiten; ninguna falla |
| Pruebas de la app, build 58 | 337 pasan |
| Un consejo entregado por iOS con Focus abierto, build 58 | Llegó, arriba y en el centro de notificaciones |

La app de los amigos (build 54) no trae los avisos nuevos, así que el servidor se los pone: «tengo que… en 5 minutos» les avisa a la hora sin actualizar.

### Límites que se conocen

- Un evento que termina pasada la medianoche se guarda hasta las 23:59.
- Un evento del iPhone cambiado en Focus no sigue los cambios posteriores del original, y el aviso del Calendario suena a la hora vieja.
- Lo que se repite cada mes o cada 15 días se guarda en sus próximas 6 fechas.
- El iPhone guarda una cantidad limitada de alarmas: Focus pone las 24 más próximas y las demás avisan con una notificación hasta que se vuelve a abrir la app.

## Cómo se prueba

- `scripts/voice-lab.sh largo`: pasa una grabación por el mismo código del micrófono dentro del iPhone y compara palabra por palabra. El audio no sale del teléfono.
- `scripts/account-lab.sh`: escribe y dicta en la conversación real de la cuenta abierta en el iPhone, contra producción, compara con `scripts/account-lab/casos.py` y deja la cuenta como estaba. Lleva un diario: si se corta, la siguiente vez limpia lo que quedó.
- `tests/nova-perfect-plans.test.js`, `tests/nova-perfect-changes.test.js` y `tests/nova-perfect-routines.test.js`: 297 pruebas con el plan de la IA ya bien hecho. El servidor no puede rechazarlas, cambiarlas ni pensarlas dos veces. Es gratis y encuentra los falsos rechazos.

Los dos primeros existen solo en builds Debug.
