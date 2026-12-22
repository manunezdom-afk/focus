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

## Cómo se prueba

- `scripts/voice-lab.sh largo`: pasa una grabación por el mismo código del micrófono dentro del iPhone y compara palabra por palabra. El audio no sale del teléfono.
- `scripts/account-lab.sh`: escribe y dicta en la conversación real de la cuenta abierta en el iPhone, contra producción, compara con `scripts/account-lab/casos.py` y deja la cuenta como estaba. Lleva un diario: si se corta, la siguiente vez limpia lo que quedó.
- `tests/nova-perfect-plans.test.js`, `tests/nova-perfect-changes.test.js` y `tests/nova-perfect-routines.test.js`: 297 pruebas con el plan de la IA ya bien hecho. El servidor no puede rechazarlas, cambiarlas ni pensarlas dos veces. Es gratis y encuentra los falsos rechazos.

Los dos primeros existen solo en builds Debug.
