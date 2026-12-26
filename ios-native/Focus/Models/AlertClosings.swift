import Foundation

/// Con qué termina cada aviso. Después de «Recuerda que tienes que ir a la casa de tu tía.» viene algo que sirve o
/// acompaña, según de qué se trata, si falta o ya es la hora, y cómo eligió la persona que le hablen. Antes había una
/// frase por tipo de actividad y todo lo personal terminaba igual: «Ve con calma.» (pedido del dueño, 25-12-2026).
///
/// Una frase nueva es corta y en «tú», sin adjetivos con género (Focus no sabe cómo tratar a cada persona), y sigue
/// siendo cierta si el título se entendió mal. Nada de datos curiosos ni de lo obvio. Un tema sin frases no compila.
enum AlertTheme: String, CaseIterable {
    // Con gente
    case visit, family, pickup, dropOff, catchUp, drinks, date, mealOut, birthday, myBirthday, party, graduation, lovedCall, talkWith, message
    // Trabajo
    case meeting, interview, call, video, present, work, shift, send, paperwork, review
    // Aprender
    case study, exam, lesson, language, listen, reading, handIn, practice
    // Moverse
    case match, watchMatch, gym, run, walk, bike, hike, swim, yoga, sport
    // Salud
    case doctor, dentist, vaccine, therapy, vet, medicine, water
    // La casa y los encargos
    case arrange, buy, shopping, gift, pay, bring, package, moving, repair, cleaning, chore, laundry, trash, plants, pet, baby, cooking, prepare
    // Ir y venir
    case flight, trip, luggage, hotel, transit, car, fuel, outdoors
    // Por gusto
    case show, concert, museum, screen, game, photo, record, paint, writing, haircut, grooming
    // Parar
    case meal, rest, meditate, shower, nap, sleep, wake
    // Con respeto
    case faith, farewell
    // El título no dice de qué se trata
    case focus, personal, reminder
}

// MARK: - Las frases

extension AlertTheme {
    /// Las que sirven a todos los estilos, y las que solo dice el cercano. Antes de la hora y cuando ya es la hora.
    struct Bank {
        var before: [String] = [], beforeWarm: [String] = []
        var now: [String] = [], nowWarm: [String] = []
    }

    var bank: Bank {
        switch self {
        case .visit: return Bank(
            before: ["Avisa a qué hora llegas.", "Mira cuánto demora el camino.", "Pregunta si hace falta llevar algo.", "Sal con un poco de margen."],
            beforeWarm: ["Seguro ya te esperan con ganas.", "Estos ratos son los que después se recuerdan.", "Algo rico para compartir siempre cae bien."],
            now: ["Avisa que ya vas en camino.", "Deja el teléfono guardado un rato.", "Pregunta en qué puedes ayudar.", "Dejen fijada la próxima visita."],
            nowWarm: ["Seguro te reciben con cariño.", "Llega con un abrazo grande.", "Una visita tuya alegra el día.", "Quédate un rato más si puedes.",
                      "Buen momento para ponerse al día.", "Disfruta la visita."])
        case .family: return Bank(
            before: ["Ve cerrando lo que tengas a medias.", "Deja listo lo pendiente para ir sin apuro."],
            beforeWarm: ["Se viene un buen rato.", "Estos ratos son los que después se recuerdan."],
            now: ["Deja el teléfono guardado un rato.", "Haz una sola cosa: estar ahí.", "Pregunta cómo estuvo la semana."],
            nowWarm: ["Este rato no se repite: disfrútalo.", "Lo demás puede esperar.", "Un abrazo grande y a disfrutar.", "Que no falten las risas."])
        case .pickup: return Bank(
            before: ["Avisa a qué hora pasas.", "Confirma dónde se encuentran.", "Mira el tráfico antes de salir.", "Sal con unos minutos de sobra."],
            beforeWarm: ["Con margen, nadie espera de más.", "Qué bueno que puedas ir tú."],
            now: ["Avisa que ya vas en camino.", "Escribe cuando estés por llegar.", "Confirma el punto de encuentro.", "Si manejas, deja el teléfono guardado."],
            nowWarm: ["Verte llegar alegra a cualquiera.", "El camino también es para conversar.", "Que el viaje sea corto y con buena música.",
                      "Se agradece que vayas tú."])
        case .dropOff: return Bank(
            before: ["Revisa que no falte nada antes de salir.", "Mira el tráfico antes de salir.", "Sal con unos minutos de sobra."],
            beforeWarm: ["Con margen, nadie va corriendo.", "Qué bueno que puedas ir tú."],
            now: ["Avisa que ya van en camino.", "Si manejas, deja el teléfono guardado.", "Revisa que no se quede nada en el camino."],
            nowWarm: ["El camino también es para conversar.", "Una despedida con abrazo cambia el día.", "Que el viaje sea corto y con buena música.",
                      "Se agradece que vayas tú."])
        case .catchUp: return Bank(
            before: ["Confirma la hora y el lugar.", "Mira cuánto demora llegar.", "Avisa si vas con alguien más."],
            beforeWarm: ["Qué buen plan.", "Siempre hace bien juntarse.", "Se viene buena conversación."],
            now: ["Avisa que ya vas en camino.", "Deja el teléfono guardado un rato.", "Dejen fijada la próxima."],
            nowWarm: ["Que lo pasen muy bien.", "Disfruta la conversación.", "Que no falten las risas.", "Pónganse al día sin apuro."])
        case .drinks: return Bank(
            before: ["Deja resuelta la vuelta a casa.", "Come algo antes de salir.", "Confirma la hora y el lugar."],
            beforeWarm: ["Qué buen plan.", "Te toca pasarlo bien."],
            now: ["Si vas a tomar, no manejes.", "Toma agua entre medio.", "Avisa cuando llegues a casa."],
            nowWarm: ["Que lo pasen muy bien.", "Que no falten las risas.", "Disfruta la conversación."])
        case .date: return Bank(
            before: ["Confirma la hora y el lugar.", "Revisa si hay que reservar.", "Un detalle pequeño suma.", "Sal con margen para no llegar corriendo."],
            beforeWarm: ["Ponte algo que te guste.", "Qué bien hace un rato así."],
            now: ["Deja el teléfono guardado.", "Pregunta por su día antes de contar el tuyo.", "Avisa si vas con unos minutos de retraso."],
            nowWarm: ["Este rato es de ustedes: disfrútenlo.", "Que lo pasen muy bien.", "Ojalá se rían mucho.", "Di eso que siempre piensas y no dices."])
        case .mealOut: return Bank(
            before: ["Confirma la hora y cuántos van.", "Revisa si hay que reservar.", "Pregunta si hace falta llevar algo.", "Mira cuánto demora llegar."],
            beforeWarm: ["Llega con hambre.", "Qué buen plan."],
            now: ["Avisa si vas con unos minutos de retraso.", "Deja el teléfono fuera de la mesa.", "Prueba algo que no hayas probado."],
            nowWarm: ["Buen provecho.", "Disfruta la mesa y la conversación.", "Que lo pasen muy bien.", "Guarda espacio para el postre."])
        case .birthday: return Bank(
            before: ["Ten listo el regalo.", "Pregunta si hace falta llevar algo.", "Escribe una tarjeta corta.", "Confirma la hora y el lugar."],
            beforeWarm: ["Los detalles se recuerdan.", "Un saludo tuyo le va a alegrar el día."],
            now: ["Saluda antes de que termine el día.", "Un mensaje de voz vale más que un emoji.", "Que no falte la foto del grupo."],
            nowWarm: ["Un abrazo grande y a celebrar.", "Dile algo que le guste escuchar.", "Que lo pasen muy bien.", "Canten fuerte."])
        case .myBirthday: return Bank(
            before: ["Decide qué te gustaría hacer ese día.", "Confirma quiénes van."],
            beforeWarm: ["Se viene tu día.", "Esta vez te toca que te celebren."],
            now: ["Deja que hoy otros se encarguen.", "Que no falte la foto del grupo."],
            nowWarm: ["Que sea un gran día.", "Hoy te toca que te celebren.", "Pide un deseo.", "Date un gusto: es tu día."])
        case .party: return Bank(
            before: ["Deja resuelta la vuelta a casa.", "Confirma la hora y el lugar.", "Carga el teléfono antes de salir.", "Come algo antes de ir."],
            beforeWarm: ["Se viene una buena celebración.", "Te toca pasarlo bien."],
            now: ["Si vas a tomar, no manejes.", "Saca una foto y guarda el teléfono.", "Avisa cuando llegues a casa."],
            nowWarm: ["A celebrar.", "Baila aunque sea una.", "Que lo pasen muy bien.", "Que no falten las risas."])
        case .graduation: return Bank(
            before: ["Llega con tiempo para encontrar lugar.", "Carga el teléfono para las fotos.", "Revisa cuántas personas pueden entrar."],
            beforeWarm: ["Se viene un gran día."],
            now: ["Saca fotos, pero también mira.", "Reparte abrazos."],
            nowWarm: ["Costó y llegó: a celebrar.", "Disfruta cada minuto."])
        case .lovedCall: return Bank(
            before: ["Busca un rato sin interrupciones.", "Piensa en algo bueno para contar."],
            beforeWarm: ["Una llamada tuya alegra el día.", "Llamar solo para saludar también vale."],
            now: ["Pregunta cómo ha estado todo.", "Cuenta algo bueno de tu semana.", "Que no sea solo un minuto."],
            nowWarm: ["Escucharte siempre alegra.", "Una llamada vale más que diez mensajes.", "Que no falte el abrazo al despedirse.", "Llamar solo para saludar también vale."])

        case .talkWith: return Bank(
            before: ["Piensa qué quieres que quede claro.", "Elige un buen lugar para hablar.", "Anota lo que no quieres olvidar decir."],
            beforeWarm: ["Con cariño se dice mejor."],
            now: ["Escucha primero y habla después.", "Di lo importante al principio.", "Deja el teléfono guardado."],
            nowWarm: ["Hablar las cosas siempre ayuda.", "Que salga una buena conversación.", "Di lo que piensas, sin apuro."])
        case .message: return Bank(
            before: ["Piensa en una línea qué quieres decir."],
            beforeWarm: ["Con dos líneas basta."],
            now: ["Di primero lo que necesitas.", "Si es largo, mejor llama.", "Revisa a quién se lo mandas."],
            nowWarm: ["En un minuto queda enviado.", "No tiene que quedar perfecto: envíalo.", "Escríbelo como lo dirías.", "Una línea tuya alegra a cualquiera."])

        case .meeting: return Bank(
            before: ["Repasa lo clave antes de entrar.", "Ten a mano lo que vas a mostrar.", "Anota dos preguntas que quieras hacer.",
                     "Revisa qué quedó pendiente la vez pasada.", "Ten claro qué necesitas que se decida."],
            beforeWarm: ["Una pasada rápida a lo importante y llegas con calma.", "Toma agua, respira y entra.", "Con dos ideas claras alcanza."],
            now: ["Entra con lo clave en mente.", "Anota los acuerdos y quién hace qué.", "Antes de cerrar, confirma los próximos pasos.",
                  "Empieza por lo que hay que decidir.", "Si se alarga, propón seguir otro día."],
            nowWarm: ["Te va a ir bien.", "Tu opinión importa: dila.", "Confía en lo que preparaste.", "Escucha primero: ayuda más de lo que parece.",
                      "Si algo no se entiende, pregunta sin miedo."])
        case .interview: return Bank(
            before: ["Repasa lo que quieres contar.", "Ten lista una buena pregunta.", "Prueba la conexión o la ruta con tiempo.", "Ten un par de ejemplos concretos."],
            beforeWarm: ["Respira hondo: sabes de lo que hablas.", "Llega unos minutos antes y toma agua."],
            now: ["Escucha la pregunta completa antes de responder.", "Tómate un segundo antes de contestar.", "Cierra preguntando por los próximos pasos."],
            nowWarm: ["Te va a ir bien.", "Muéstrate como eres: con eso alcanza.", "Confía en lo que preparaste."])
        case .call: return Bank(
            before: ["Anota lo que no quieres olvidar decir.", "Ten a mano los datos que te puedan pedir.", "Busca un lugar sin ruido."],
            beforeWarm: ["Con lo principal claro, sale rápido."],
            now: ["Empieza por lo importante.", "Si no contestan, deja un mensaje corto.", "Anota lo que acuerden.", "Si no contestan, prueba en un rato."],
            nowWarm: ["Unos minutos y queda conversado.", "Marca ahora y queda resuelto.", "Hablando se arregla más rápido."])
        case .video: return Bank(
            before: ["Prueba el micrófono y la cámara antes.", "Ten el enlace abierto.", "Cierra lo que no quieras mostrar en pantalla.", "Busca un lugar con buena señal."],
            beforeWarm: ["Deja un vaso de agua cerca.", "Con dos minutos de margen entras sin apuro."],
            now: ["Silencia el micrófono cuando no hables.", "Si falla el audio, sal y vuelve a entrar.", "Anota lo que quede acordado.", "Cierra las demás pestañas."],
            nowWarm: ["Te va a ir bien.", "Mira a la cámara: se siente más cerca.", "Ojalá hoy no falle la conexión."])
        case .present: return Bank(
            before: ["Repasa el comienzo en voz alta.", "Prueba que tus archivos abran bien.", "Ten una copia por si algo falla.", "Ten claro con qué quieres cerrar."],
            beforeWarm: ["Respira hondo: conoces tu tema.", "Los nervios son energía: úsalos."],
            now: ["Habla más lento de lo que te sale natural.", "Mira a la gente, no a la pantalla.", "Una pausa a tiempo vale más que un «eh»."],
            nowWarm: ["Te va a ir bien.", "Confía en lo que preparaste.", "Es tu momento: disfrútalo."])
        case .work: return Bank(
            before: ["Ten claro por dónde vas a empezar.", "Deja abierto solo lo que vas a usar.", "Decide qué quieres dejar terminado."],
            beforeWarm: ["Con el primer paso decidido, lo demás fluye.", "Algo rico para tomar y a lo tuyo."],
            now: ["Empieza por lo que más pesa.", "Termina una cosa antes de abrir otra.", "Silencia los avisos que no vengan al caso.", "Al terminar, anota dónde quedaste."],
            nowWarm: ["Un borrador feo es mejor que nada.", "Lo que avances hoy ya suma.", "Dale media hora y mira cómo va.", "De a poco también se termina."])
        case .shift: return Bank(
            before: ["Revisa que lleves todo antes de salir.", "Mira cuánto demora el camino.", "Sal con un poco de margen."],
            beforeWarm: ["Que te rinda la jornada."],
            now: ["Empieza por lo que no puede esperar.", "Acuérdate de tomar tus pausas.", "Anota lo que quede para después."],
            nowWarm: ["Que sea una buena jornada.", "Que se pase rápido.", "Una cosa a la vez."])
        case .send: return Bank(
            before: ["Relee una vez antes de enviar.", "Revisa que vaya el archivo adjunto.", "Confirma a quién va dirigido."],
            beforeWarm: ["Corto y claro es mejor.", "Con dos líneas claras basta."],
            now: ["Di primero lo que necesitas.", "Revisa el adjunto antes de enviar.", "Una lectura rápida y envía.", "Que el asunto diga de qué se trata."],
            nowWarm: ["No tiene que quedar perfecto: envíalo.", "En cinco minutos queda enviado.", "Envíalo y olvídate."])
        case .paperwork: return Bank(
            before: ["Lleva tu documento de identidad.", "Revisa hasta qué hora atienden.", "Junta los papeles en una sola carpeta.", "Averigua si hay que pedir cita."],
            beforeWarm: ["Mejor ahora que a última hora.", "Lleva algo para la espera."],
            now: ["Pide un comprobante y guárdalo.", "Lee todo antes de firmar.", "Saca una foto de cada documento.", "Pregunta cuánto demora la respuesta."],
            nowWarm: ["Hoy te lo quitas de encima.", "Con paciencia, sale.", "Después de esto, un pendiente menos."])
        case .review: return Bank(
            before: ["Ten a mano la última versión."],
            beforeWarm: ["Con la cabeza fresca se ve todo."],
            now: ["Empieza por lo que más te preocupa.", "Anota lo que encuentres.", "Decide qué se cambia y qué se queda."],
            nowWarm: ["Una mirada atenta y queda.", "Un pendiente menos en la cabeza."])

        case .study: return Bank(
            before: ["Ten a mano tus apuntes.", "Elige un solo tema para empezar.", "Deja el teléfono lejos de la mesa.", "Decide hasta dónde quieres llegar."],
            beforeWarm: ["Un rato bien hecho vale por tres.", "Algo rico para tomar y a estudiar."],
            now: ["Sin distracciones.", "Empieza por lo que más te cuesta.", "Explícalo en voz alta: así se queda.", "Ponte a prueba sin mirar los apuntes.",
                  "Haz una pausa corta cada media hora.", "Resuelve un ejercicio antes de leer más."],
            nowWarm: ["Paso a paso.", "Lo que avances hoy lo agradeces mañana.", "Empieza por cinco minutos: lo demás sale solo.", "Tú puedes con esto."])
        case .exam: return Bank(
            before: ["Un último vistazo a lo principal y basta.", "Revisa la sala y la hora.", "Lleva lo que te permitan usar.", "Come algo antes de entrar."],
            beforeWarm: ["Respira hondo: lo que estudiaste está ahí.", "Llega con tiempo para sentarte sin apuro."],
            now: ["Lee todo antes de responder.", "Empieza por las que sabes.", "Si una te frena, sáltala y vuelve después.", "Deja unos minutos para revisar."],
            nowWarm: ["Te va a ir bien.", "Confía en lo que estudiaste.", "Una pregunta a la vez."])
        case .lesson: return Bank(
            before: ["Repasa lo último que vieron.", "Revisa si había algo que entregar.", "Lleva dónde anotar.", "Anota lo que no te quedó claro la vez pasada."],
            beforeWarm: ["Siempre queda algo que sirve.", "Ojalá hoy todo quede claro."],
            now: ["Si algo no se entiende, pregunta ahí mismo.", "Guarda el teléfono y rinde más.", "Marca lo que tengas que repasar después."],
            nowWarm: ["Que te sirva.", "Cada clase suma.", "Disfruta aprender algo nuevo."])
        case .language: return Bank(
            before: ["Repasa cinco palabras antes de empezar.", "Escucha algo en ese idioma mientras tanto."],
            beforeWarm: ["Poco a poco se suelta la lengua."],
            now: ["Habla aunque te equivoques: así se aprende.", "Anota las palabras nuevas.", "Arma una frase con cada palabra nueva."],
            nowWarm: ["Cada día entiendes un poco más.", "Equivocarse también es avanzar.", "Que te sirva."])
        case .listen: return Bank(
            before: ["Ten dónde anotar.", "Entra unos minutos antes.", "Piensa una pregunta que quieras hacer."],
            beforeWarm: ["Ojalá salgas con una buena idea."],
            now: ["Anota solo lo que vas a usar.", "Si algo no queda claro, pregunta.", "Quédate con una idea para esta semana."],
            nowWarm: ["Que te sirva.", "Disfruta aprender algo nuevo.", "Ojalá salgas con una buena idea."])
        case .reading: return Bank(
            before: ["Deja el teléfono en otra parte.", "Busca un lugar con buena luz."],
            beforeWarm: ["Qué bien viene leer un rato."],
            now: ["Diez páginas ya es avanzar.", "Marca lo que quieras recordar.", "Sin teléfono cerca se lee mejor."],
            nowWarm: ["Un rincón cómodo y a leer.", "Que te atrape.", "Disfruta la lectura."])
        case .handIn: return Bank(
            before: ["Revisa que esté completo antes de entregar.", "Mira hasta qué hora se puede.", "Guarda una copia."],
            beforeWarm: ["Entregado y a descansar."],
            now: ["Relee el principio y el final, y entrega.", "Confirma que lo recibieron.", "Guarda una copia."],
            nowWarm: ["Mejor entregado que perfecto.", "Entrégalo y suéltalo."])
        case .practice: return Bank(
            before: ["Ten a mano lo que vas a practicar.", "Busca un rato sin interrupciones."],
            beforeWarm: ["Un poco cada vez y se nota."],
            now: ["Empieza lento y después sube la velocidad.", "Repite lo difícil por partes.", "Grábate una vez y escúchate."],
            nowWarm: ["Equivocarse es parte de practicar.", "Disfruta la música.", "Un poco cada vez y se nota."])

        case .match: return Bank(
            before: ["Confirma cuántos van.", "Confirma la cancha y la hora.", "Come algo liviano antes de jugar.", "Lleva agua y ropa para cambiarte."],
            beforeWarm: ["Ojalá sea un partidazo.", "Hoy se juega."],
            now: ["Calienta unos minutos antes de correr.", "Toma agua en cada pausa.", "Habla en la cancha: ayuda a todos.", "Estira al terminar."],
            nowWarm: ["Gane quien gane, disfrútalo.", "A disfrutar el partido.", "Que no falten las risas.", "Juega con ganas y cuídate."])
        case .watchMatch: return Bank(
            before: ["Revisa dónde lo dan.", "Prepara algo para picar."],
            beforeWarm: ["Ojalá sea un partidazo."],
            now: ["Apaga los avisos para que no te cuenten el gol.", "Ten algo rico a mano."],
            nowWarm: ["Que gane tu equipo.", "A alentar.", "Disfruta el partido."])
        case .gym: return Bank(
            before: ["Ropa y agua a mano.", "Come algo liviano antes.", "Decide qué vas a entrenar antes de llegar.", "Deja lista tu música."],
            beforeWarm: ["Ve preparando tus cosas: te va a hacer bien.", "Lo más difícil es salir: después fluye."],
            now: ["A moverte.", "Empieza suave y sube de a poco.", "Cuida la postura antes que el peso.", "Toma agua entre series.", "Deja unos minutos para estirar."],
            nowWarm: ["Hoy también cuenta.", "Con que vayas, ya ganaste.", "Tu cuerpo te lo va a agradecer.", "Hazlo a tu ritmo.", "Disfruta moverte."])
        case .run: return Bank(
            before: ["Mira el pronóstico antes de salir.", "Elige la ruta antes de salir.", "Toma agua un rato antes."],
            beforeWarm: ["Un rato de aire cambia el día."],
            now: ["Empieza lento: el ritmo llega solo.", "Si te falta el aire, camina un minuto y sigue.", "Estira al terminar, aunque sea poco."],
            nowWarm: ["No importa el tiempo: importa salir.", "Cada paso cuenta.", "Disfruta el aire."])
        case .walk: return Bank(
            before: ["Elige por dónde quieres ir.", "Ponte zapatos cómodos."],
            beforeWarm: ["Caminar un rato despeja la cabeza."],
            now: ["Guarda el teléfono y mira alrededor.", "Toma un camino distinto esta vez.", "Lleva agua si vas lejos."],
            nowWarm: ["Un rato afuera siempre hace bien.", "Camina a tu ritmo.", "Disfruta el aire."])
        case .bike: return Bank(
            before: ["Revisa el aire de las ruedas.", "Lleva casco y luces.", "Elige la ruta antes de salir."],
            beforeWarm: ["Un rato pedaleando despeja la cabeza."],
            now: ["Ponte el casco, aunque sea cerca.", "Atención en los cruces.", "Lleva agua y algo para el camino."],
            nowWarm: ["Pedalea a tu ritmo.", "Disfruta el camino."])
        case .hike: return Bank(
            before: ["Mira el pronóstico antes de subir.", "Cuéntale a alguien qué ruta harás.", "Descarga el mapa: arriba puede no haber señal.", "Lleva agua de sobra."],
            beforeWarm: ["Allá arriba todo se ve distinto."],
            now: ["Guarda batería para la vuelta.", "Calcula volver con luz de día.", "Trae de vuelta tu basura."],
            nowWarm: ["Disfruta la vista.", "Sin prisa: el camino también es parte."])
        case .swim: return Bank(
            before: ["Lleva toalla y sandalias.", "Revisa el horario de la piscina."],
            beforeWarm: ["El agua relaja más de lo que parece."],
            now: ["Empieza con un par de largos suaves.", "Toma agua aunque no sientas sed."],
            nowWarm: ["Disfruta el agua.", "Después se descansa mejor."])
        case .yoga: return Bank(
            before: ["Ropa cómoda y teléfono en silencio.", "Busca un rincón tranquilo."],
            beforeWarm: ["Un rato para bajar el ritmo."],
            now: ["Llega hasta donde tu cuerpo quiera.", "Respira lento, sin apuro.", "Pon el teléfono en silencio."],
            nowWarm: ["Este rato es para ti.", "Suelta los hombros y respira."])
        case .sport: return Bank(
            before: ["Revisa que lleves todo el equipo.", "Confirma la hora y el lugar.", "Come algo liviano antes."],
            beforeWarm: ["Qué buen plan."],
            now: ["Calienta unos minutos primero.", "Toma agua en las pausas.", "Estira al terminar."],
            nowWarm: ["Que te diviertas.", "Hoy también cuenta.", "Disfruta moverte."])

        case .doctor: return Bank(
            before: ["Lleva los exámenes anteriores.", "Anota lo que quieres preguntar.", "Lleva anotados los medicamentos.", "Revisa si hay que ir en ayunas.", "Ten a mano tu documento."],
            beforeWarm: ["Cuidarte también es parte del día.", "Llega unos minutos antes y sin apuro."],
            now: ["Pregunta todo lo que no entiendas.", "Pide las indicaciones por escrito.", "Si hay que volver, deja pedida la próxima cita."],
            nowWarm: ["Que salga todo bien.", "Cuenta todo, aunque parezca menor.", "Qué bueno que te ocupes de esto."])
        case .dentist: return Bank(
            before: ["Anota qué te molesta y desde cuándo.", "Cepíllate antes de salir.", "Llega unos minutos antes."],
            beforeWarm: ["Es un rato y pasa rápido."],
            now: ["Si algo duele, levanta la mano.", "Pregunta cuándo toca volver."],
            nowWarm: ["Respira lento: pasa rápido.", "Que salga todo bien."])
        case .vaccine: return Bank(
            before: ["Lleva el carné de vacunas.", "Usa una manga fácil de subir.", "Come algo antes."],
            beforeWarm: ["Un pinchazo y listo."],
            now: ["Quédate unos minutos por si acaso.", "Pregunta si hay otra dosis y cuándo."],
            nowWarm: ["Mira para otro lado y respira.", "Un segundo y listo."])
        case .therapy: return Bank(
            before: ["Anota lo que quieras hablar.", "Busca un lugar tranquilo si es en línea.", "Llega con unos minutos de sobra."],
            beforeWarm: ["Qué bueno que te des este espacio."],
            now: ["Empieza por lo que más te dio vueltas.", "Después, anota lo que te haya quedado."],
            nowWarm: ["Este espacio es tuyo.", "Ve a tu ritmo.", "No hay respuestas correctas."])
        case .vet: return Bank(
            before: ["Lleva su carné de vacunas.", "Anota lo que le has notado.", "Llega unos minutos antes."],
            beforeWarm: ["Lleva su juguete o su manta: ayuda."],
            now: ["Pregunta todo lo que no entiendas.", "Pide las indicaciones por escrito."],
            nowWarm: ["Que salga todo bien.", "Después, un premio."])
        case .medicine: return Bank(
            before: ["Ten agua a mano.", "Mira si va con comida.", "Revisa cuántas dosis te quedan."],
            beforeWarm: ["Te lo digo antes para que lo tengas presente."],
            now: ["Con un vaso de agua y listo.", "Hazlo ahora que lo tienes presente.", "Si ya lo hiciste, no repitas la dosis.", "Revisa para cuántos días te queda."],
            nowWarm: ["Un segundo y listo.", "Cuidarte también es esto.", "Que no se te pase."])
        case .water: return Bank(
            before: ["Deja la botella a la vista."],
            beforeWarm: ["Llena la botella y queda lista."],
            now: ["Un vaso completo, no un sorbo.", "Llena la botella de una vez.", "Deja la botella a la vista."],
            nowWarm: ["Un vaso y sigues.", "Tu cabeza también lo agradece.", "Salud."])

        case .arrange: return Bank(
            before: ["Ten a mano los datos que te puedan pedir.", "Revisa hasta qué hora atienden."],
            beforeWarm: ["Es algo corto y queda resuelto."],
            now: ["Te toma un par de minutos.", "Guarda la confirmación.", "Anota con quién hablaste.", "Si no contestan, prueba en un rato."],
            nowWarm: ["Dos minutos y te lo quitas de encima.", "Mejor ahora que a última hora.", "Un pendiente menos en la cabeza."])
        case .buy: return Bank(
            before: ["Revisa si falta algo más y haces un solo viaje.", "Mira si lo tienen antes de ir.", "Anota la marca o la medida, si importa."],
            beforeWarm: ["Un solo viaje y queda listo."],
            now: ["Guarda el comprobante por si hay que cambiarlo.", "Mira el total antes de pagar.", "Piensa si falta algo más."],
            nowWarm: ["Un rato y queda resuelto.", "Cómpralo y sácalo de la cabeza.", "Un pendiente menos en la cabeza."])
        case .shopping: return Bank(
            before: ["Haz la lista antes de salir.", "Revisa qué falta en la cocina.", "Lleva bolsas.", "Come algo antes: con hambre se compra de más."],
            beforeWarm: ["Con lista es la mitad del tiempo."],
            now: ["Deja lo congelado para el final.", "Revisa las fechas de vencimiento.", "Sigue la lista y sales rápido.", "Compara el precio por kilo."],
            nowWarm: ["Date un gusto pequeño también.", "Que no se te olvide lo tuyo.", "Ojalá te toque la fila corta."])
        case .gift: return Bank(
            before: ["Fija un monto antes de mirar.", "Averigua qué le hace falta.", "Mira si alcanza a llegar a tiempo."],
            beforeWarm: ["Se nota cuando se elige con cariño."],
            now: ["Pide que se pueda cambiar.", "Quítale el precio antes de envolverlo.", "Súmale una tarjeta corta."],
            nowWarm: ["Elige algo que diga «pensé en ti».", "Una tarjeta a mano vale tanto como el regalo."])
        case .pay: return Bank(
            before: ["Ten a mano los datos de la cuenta.", "Mira hasta qué hora se puede.", "Revisa el monto antes de pagar."],
            beforeWarm: ["Se paga y se olvida."],
            now: ["Guarda el comprobante.", "Revisa el monto y a quién va.", "Hazlo ahora y evitas el recargo.", "Si se puede, déjalo en pago automático."],
            nowWarm: ["En dos minutos queda listo.", "Una cuenta menos en la cabeza.", "Págalo y respira."])
        case .bring: return Bank(
            before: ["Déjalo junto a la puerta para no olvidarlo.", "Revisa hasta qué hora atienden.", "Confirma que haya alguien para recibirte."],
            beforeWarm: ["Un viaje corto y queda resuelto."],
            now: ["Revisa que vaya completo.", "Avisa que ya vas en camino."],
            nowWarm: ["Sales de eso y sigues con tu día.", "Una vuelta rápida y listo."])
        case .package: return Bank(
            before: ["Ten a mano el número del pedido.", "Revisa hasta qué hora atienden.", "Lleva tu documento."],
            beforeWarm: ["Un viaje corto y queda resuelto."],
            now: ["Revisa que esté completo antes de irte.", "Guarda el comprobante."],
            nowWarm: ["Una vuelta rápida y listo.", "Sales de eso y sigues con tu día."])
        case .moving: return Bank(
            before: ["Rotula las cajas por habitación.", "Deja una caja con lo del primer día.", "Confirma la hora con quien ayuda."],
            beforeWarm: ["De a una caja también se avanza."],
            now: ["Lo frágil, contigo y no en el camión.", "Saca fotos antes de entregar las llaves.", "Deja a mano agua y algo para comer."],
            nowWarm: ["Que el lugar nuevo te reciba bien.", "De a una caja también se avanza."])
        case .repair: return Bank(
            before: ["Saca una foto antes de tocar nada.", "Pregunta el precio antes de empezar.", "Despeja el lugar para trabajar bien."],
            beforeWarm: ["Ojalá hoy quede funcionando."],
            now: ["Corta la luz o el agua antes, si hace falta.", "Prueba que funcione antes de dar por terminado.", "Pide la garantía por escrito."],
            nowWarm: ["Con paciencia, sale.", "Ojalá quede como nuevo."])
        case .cleaning: return Bank(
            before: ["Elige un solo lugar para empezar.", "Ten una bolsa para lo que se va."],
            beforeWarm: ["Quince minutos y ya se nota."],
            now: ["Empieza por lo que más se ve.", "De arriba hacia abajo rinde más.", "Pon un temporizador de 20 minutos.", "Un lugar a la vez."],
            nowWarm: ["Pon música y se hace corto.", "Con poco ya cambia el lugar.", "Después se disfruta."])
        case .chore: return Bank(
            before: ["Ten todo a mano y lo haces de una vez.", "Júntalo con otra cosa de la casa."],
            beforeWarm: ["Un rato y queda listo."],
            now: ["Hazlo de una vez y no vuelvas a pensarlo.", "Pon un temporizador y termina antes.", "Deja todo guardado al terminar."],
            nowWarm: ["Pon música y se hace corto.", "Un rato y queda listo.", "Un pendiente menos en la casa."])
        case .laundry: return Bank(
            before: ["Junta todo de una vez."],
            beforeWarm: ["Ropa limpia, un pendiente menos."],
            now: ["Revisa los bolsillos primero.", "Separa lo claro de lo oscuro.", "Pídeme que te avise cuando esté lista."],
            nowWarm: ["Pon música y se hace corto.", "Ropa limpia, un pendiente menos."])
        case .trash: return Bank(
            before: ["Junta la de toda la casa antes."],
            beforeWarm: ["Un minuto y listo."],
            now: ["Saca también el reciclaje.", "Cierra bien la bolsa.", "Deja puesta una bolsa nueva."],
            nowWarm: ["Mejor ahora que cuando pase el camión.", "Un minuto y te olvidas."])
        case .plants: return Bank(
            before: ["Mira cuáles lo necesitan más."],
            beforeWarm: ["Un rato verde hace bien."],
            now: ["Toca la tierra: si está húmeda, espera.", "Moja la tierra, no las hojas.", "Quita las hojas secas de paso."],
            nowWarm: ["Tus plantas te lo agradecen.", "Un rato con ellas también relaja."])
        case .pet: return Bank(
            before: ["Revisa que quede alimento.", "Ten todo a mano antes de empezar."],
            beforeWarm: ["Seguro ya te está mirando."],
            now: ["Revisa que tenga agua fresca.", "Si salen, lleva bolsas y agua.", "Juega un rato: también le hace falta."],
            nowWarm: ["Te lo agradece a su manera.", "Un rato juntos les hace bien."])
        case .baby: return Bank(
            before: ["Revisa que el bolso esté completo.", "Lleva una muda extra.", "Ten los documentos a mano."],
            beforeWarm: ["Lo haces bien."],
            now: ["Tómate tu tiempo.", "Pide ayuda si la necesitas."],
            nowWarm: ["Lo estás haciendo bien.", "Disfruta el momento: crecen rápido."])
        case .cooking: return Bank(
            before: ["Revisa que tengas todos los ingredientes.", "Lee la receta completa antes de empezar.", "Saca lo que haya que descongelar."],
            beforeWarm: ["Pon música y a cocinar."],
            now: ["Deja todo picado antes de prender el fuego.", "Prueba la sal antes de servir.", "Ve lavando mientras se cocina."],
            nowWarm: ["Que quede delicioso.", "Haz un poco más y guardas para mañana.", "Pon música y a cocinar."])
        case .prepare: return Bank(
            before: ["Haz una lista corta de lo que falta.", "Junta todo en un solo lugar."],
            beforeWarm: ["Hoy lo dejas listo y después lo agradeces."],
            now: ["Empieza por lo que más tarda.", "Haz una lista y ve tachando.", "Deja a mano lo que vas a usar."],
            nowWarm: ["Con esto resuelto, lo demás es fácil.", "Sin apuro: una cosa a la vez."])

        case .flight: return Bank(
            before: ["Lleva el documento y la tarjeta de embarque.", "Haz el check-in antes de salir.", "Revisa el peso del equipaje.", "Mira si cambió la puerta o la hora.",
                     "Sal con más margen del que crees."],
            beforeWarm: ["Documento, teléfono y cargador: lo demás se resuelve.", "Se viene un buen viaje."],
            now: ["Revisa la puerta de embarque.", "Descarga algo para ver sin conexión.", "Avisa cuando aterrices."],
            nowWarm: ["Buen viaje.", "Que tengas un vuelo tranquilo."])
        case .trip: return Bank(
            before: ["Revisa que no quede nada enchufado.", "Deja las llaves con alguien de confianza.", "Mira el pronóstico del destino."],
            beforeWarm: ["Se viene un buen viaje."],
            now: ["Una última mirada antes de cerrar la puerta.", "Ten a mano documentos y reservas.", "Avisa cuando llegues."],
            nowWarm: ["Buen viaje.", "Disfruta el camino también.", "Desconéctate un poco."])
        case .luggage: return Bank(
            before: ["Mira el pronóstico del destino.", "Haz una lista y ve tachando."],
            beforeWarm: ["Mejor ahora que a última hora."],
            now: ["Documentos y cargadores primero.", "Deja espacio para la vuelta.", "Una muda en el bolso de mano, por si acaso."],
            nowWarm: ["Menos es más: después la cargas tú.", "Pon música y se hace corto."])
        case .hotel: return Bank(
            before: ["Ten la reserva a mano.", "Pregunta a qué hora se entra y se sale."],
            beforeWarm: ["Que todo salga sin vueltas."],
            now: ["Ten tu documento y la reserva a mano.", "Revisa cajones y enchufes antes de irte."],
            nowWarm: ["Que todo salga sin vueltas.", "Buen viaje."])
        case .transit: return Bank(
            before: ["Ten el pasaje a mano.", "Mira si hay retrasos.", "Llega unos minutos antes.", "Lleva algo para el camino."],
            beforeWarm: ["Con buena música el viaje pasa volando."],
            now: ["Confirma que sea el correcto antes de subir.", "Que no se te quede nada en el asiento.", "Avisa cuando vayas llegando."],
            nowWarm: ["Buen viaje.", "Aprovecha el trayecto para descansar."])
        case .car: return Bank(
            before: ["Ten los documentos del vehículo a mano.", "Mira el tráfico antes de salir.", "Revisa combustible y luces."],
            beforeWarm: ["Con margen se maneja mejor."],
            now: ["Guarda el teléfono mientras manejas.", "Que no quede nada a la vista al estacionar."],
            nowWarm: ["Maneja sin apuro.", "Buen viaje."])
        case .fuel: return Bank(
            before: ["Mira qué estación te queda de camino."],
            beforeWarm: ["Un tanque lleno, una cosa menos."],
            now: ["Revisa también el aire de las ruedas.", "Guarda el comprobante."],
            nowWarm: ["Así no te quedas a mitad de camino.", "Un tanque lleno, una cosa menos."])
        case .outdoors: return Bank(
            before: ["Mira el pronóstico antes de salir.", "Lleva protector solar, aunque esté nublado.", "Lleva agua y algo para la sombra."],
            beforeWarm: ["Qué buen plan."],
            now: ["Ponte protector de nuevo cada dos horas.", "Toma agua aunque no sientas sed.", "Trae de vuelta tu basura."],
            nowWarm: ["Disfruta el paisaje.", "Desconéctate un rato.", "Que descanses de verdad."])

        case .show: return Bank(
            before: ["Ten las entradas a mano.", "Llega con tiempo para encontrar buen lugar.", "Revisa la hora de la función."],
            beforeWarm: ["Qué buen plan."],
            now: ["Pon el teléfono en silencio.", "Compra algo rico antes de entrar."],
            nowWarm: ["Disfruta la función.", "Que valga la pena cada minuto."])
        case .concert: return Bank(
            before: ["Ten las entradas a mano.", "Carga el teléfono antes de salir.", "Acuerden dónde encontrarse, por si se separan."],
            beforeWarm: ["Ve calentando la voz."],
            now: ["Graba una canción y disfruta el resto.", "Deja resuelta la vuelta a casa."],
            nowWarm: ["Canta fuerte.", "Disfrútalo: se pasa volando."])
        case .museum: return Bank(
            before: ["Revisa el horario y si hay que reservar.", "Elige qué quieres ver primero."],
            beforeWarm: ["Qué buen plan."],
            now: ["Elige pocas salas y míralas sin apuro.", "Quédate con una obra favorita."],
            nowWarm: ["Déjate sorprender.", "Disfruta el recorrido."])
        case .screen: return Bank(
            before: ["Elige qué ver antes de sentarte.", "Prepara algo para picar."],
            beforeWarm: ["Te toca un rato para ti."],
            now: ["Decide cuántos capítulos y cumple.", "Baja las luces y guarda el teléfono."],
            nowWarm: ["Que la disfrutes.", "Una manta, algo rico y a disfrutar."])
        case .game: return Bank(
            before: ["Ponte una hora para parar."],
            beforeWarm: ["Te toca un rato para ti."],
            now: ["Descansa la vista cada tanto.", "Ponte una hora para parar."],
            nowWarm: ["Que te diviertas.", "Que ganes la última."])
        case .photo: return Bank(
            before: ["Carga la batería y libera espacio.", "Busca buena luz."],
            beforeWarm: ["Ojalá salga una para enmarcar."],
            now: ["Limpia el lente antes de empezar.", "Saca varias y elige después."],
            nowWarm: ["Ojalá salga una para enmarcar.", "Disfruta también sin la cámara."])
        case .record: return Bank(
            before: ["Busca un lugar sin ruido.", "Carga la batería y libera espacio."],
            beforeWarm: ["Con un par de notas, lo demás sale solo."],
            now: ["Haz una prueba de diez segundos primero.", "Apaga lo que haga ruido.", "Pon el teléfono en silencio."],
            nowWarm: ["Habla como si fuera una conversación.", "Que fluya."])
        case .paint: return Bank(
            before: ["Ten todo a mano antes de empezar.", "Ponte ropa que se pueda ensuciar."],
            beforeWarm: ["Un rato con las manos ocupadas hace bien."],
            now: ["Empieza por lo grande y termina con los detalles.", "Aléjate un poco y míralo de lejos."],
            nowWarm: ["Que fluya.", "Disfruta el proceso.", "No tiene que quedar perfecto."])
        case .writing: return Bank(
            before: ["Decide qué quieres decir en una frase.", "Cierra lo que no vas a usar."],
            beforeWarm: ["Un párrafo ya es empezar."],
            now: ["Escribe sin corregir los primeros diez minutos.", "Empieza por la parte que tengas más clara."],
            nowWarm: ["Un borrador feo es mejor que nada.", "Que fluya."])
        case .haircut: return Bank(
            before: ["Lleva una foto de lo que quieres.", "Confirma la hora.", "Llega unos minutos antes."],
            beforeWarm: ["Un gusto de vez en cuando hace bien."],
            now: ["Di claro cuánto quieres cortar.", "Si algo no te convence, dilo antes."],
            nowWarm: ["Date el gusto.", "Relájate un rato."])
        case .grooming: return Bank(
            before: ["Confirma la hora.", "Llega unos minutos antes."],
            beforeWarm: ["Un gusto de vez en cuando hace bien."],
            now: ["Di lo que te gusta y lo que no.", "Deja el teléfono guardado un rato."],
            nowWarm: ["Date el gusto.", "Relájate un rato."])

        case .meal: return Bank(
            before: ["Ve cerrando lo que estás haciendo.", "Decide ahora qué vas a comer.", "Saca lo que haya que descongelar."],
            beforeWarm: ["Ya te toca parar un rato."],
            now: ["Come sin pantalla, aunque sea un rato.", "Deja el trabajo fuera de la mesa.", "Siéntate a comer, no de pie."],
            nowWarm: ["Buen provecho.", "Come sin apuro.", "Que lo disfrutes.", "Te lo ganaste."])
        case .rest: return Bank(
            before: ["Ve cerrando lo que estás haciendo.", "Deja anotado en qué quedaste.", "Avisa que no vas a contestar un rato."],
            beforeWarm: ["Te lo ganaste.", "Ya te toca parar un rato."],
            now: ["Te toca parar.", "Levántate de la silla un rato.", "Sin pantalla se descansa mejor.", "Estira el cuello y los hombros."],
            nowWarm: ["Suelta todo un rato y respira.", "Descansar también es avanzar.", "Sin culpa: este rato es tuyo.", "Lo demás puede esperar."])
        case .meditate: return Bank(
            before: ["Busca un rincón tranquilo.", "Deja el teléfono en silencio."],
            beforeWarm: ["Un rato para bajar el ritmo."],
            now: ["Respira lento, sin apuro.", "Si la cabeza se va, vuelve a la respiración.", "Pon el teléfono en silencio."],
            nowWarm: ["Este rato es para ti.", "Cinco minutos ya hacen la diferencia.", "Suelta los hombros y respira."])
        case .shower: return Bank(
            before: ["Ve cerrando lo que estás haciendo."],
            beforeWarm: ["Te toca un rato para ti."],
            now: ["Deja la ropa lista antes de entrar.", "Pon música y sin apuro."],
            nowWarm: ["Unos minutos de agua y cambia el ánimo.", "Suelta los hombros y respira."])
        case .nap: return Bank(
            before: ["Ve cerrando lo que estás haciendo."],
            beforeWarm: ["Te lo ganaste."],
            now: ["Pon una alarma de 20 minutos.", "Teléfono lejos y menos luz."],
            nowWarm: ["Que descanses.", "Sin culpa: este rato es tuyo."])
        case .sleep: return Bank(
            before: ["Ve bajando las luces.", "Deja listo lo de mañana y olvídate.", "Deja el teléfono fuera de la cama."],
            beforeWarm: ["Mañana lo vas a agradecer.", "Ya te toca descansar."],
            now: ["Teléfono lejos y luz apagada.", "Lo que quede, queda para mañana.", "Anota lo que te da vueltas y suéltalo."],
            nowWarm: ["Que descanses.", "Suelta el día.", "Hoy ya hiciste lo suficiente."])
        // A quien duerme se le dice la hora y nada más.
        case .wake: return Bank()

        case .faith: return Bank(
            before: ["Revisa el horario antes de salir.", "Llega unos minutos antes."],
            beforeWarm: ["Un momento de calma en el día."],
            now: ["Pon el teléfono en silencio.", "Date ese rato completo."],
            nowWarm: ["Que te haga bien.", "Que sea un buen momento."])
        case .farewell: return Bank(
            before: ["Confirma la hora y el lugar.", "Sal con tiempo."],
            beforeWarm: ["Tu presencia acompaña."],
            now: ["No hace falta decir mucho.", "Tu presencia acompaña más que las palabras."],
            nowWarm: ["Un abrazo dice más que cualquier frase.", "Tómate el tiempo que necesites."])

        case .focus: return Bank(
            before: ["Deja a mano lo que vas a necesitar.", "Cierra las pestañas que no vas a usar.", "Avisa que no vas a contestar un rato."],
            beforeWarm: ["Ve cerrando lo que tengas abierto.", "Un rato sin interrupciones rinde el doble."],
            now: ["Silencia lo demás.", "Una sola cosa a la vez.", "Anota lo que te distraiga y sigue."],
            nowWarm: ["Este rato es para ti.", "Lo demás puede esperar.", "Con empezar ya tienes la mitad.", "Dale diez minutos y te enganchas."])
        case .personal: return Bank(
            before: ["Revisa que no te falte nada.", "Si hay que salir, mira cuánto demora el camino.", "Ve cerrando lo que tengas a medias.", "Si algo cambió, dímelo y lo muevo."],
            beforeWarm: ["Con un poco de margen todo sale mejor.", "Queda un rato para terminar lo que haces.", "Ve soltando lo demás.", "Ya casi: respira y sigue."],
            now: ["Si algo cambió, dímelo y lo muevo.", "Deja lo demás para después.", "Una cosa a la vez: ahora esta."],
            nowWarm: ["Que te vaya bien.", "Lo demás puede esperar.", "Que salga todo bien.", "Respira, y a lo que vas.", "Aquí estoy si necesitas mover algo.",
                      "Hoy le toca a esto.", "Ojalá salga mejor de lo que esperas.", "Cuéntame después cómo te fue."])
        case .reminder: return Bank(
            before: ["Déjalo a la vista para no olvidarlo.", "Si puedes hacerlo ahora, mejor."],
            beforeWarm: ["Te aviso con tiempo.", "Te lo digo antes para que lo tengas presente."],
            now: ["Hazlo ahora que lo tienes presente.", "Si no puedes ahora, posponlo desde aquí.", "Márcalo como listo cuando termines."],
            nowWarm: ["Que no se te pase.", "Un momento y listo.", "Un pendiente menos en la cabeza.", "Mejor ahora que después."])
        }
    }

    /// Lo que se parece comparte lo que agregan el estilo exigente y el estratégico.
    enum Family {
        case people, talks, desk, study, learning, body, health, errand, trip, leisure, pause, respect, open
    }

    var family: Family {
        switch self {
        case .visit, .family, .pickup, .dropOff, .catchUp, .drinks, .date, .mealOut, .birthday, .party, .graduation, .lovedCall, .talkWith: return .people
        case .meeting, .interview, .call, .video, .present: return .talks
        case .work, .shift, .send, .review, .handIn, .writing, .focus: return .desk
        case .study: return .study
        case .exam, .lesson, .language, .listen, .reading, .practice: return .learning
        case .match, .gym, .run, .walk, .bike, .hike, .swim, .yoga, .sport: return .body
        case .doctor, .dentist, .vaccine, .therapy, .vet: return .health
        case .message, .paperwork, .arrange, .buy, .shopping, .gift, .pay, .bring, .package, .moving, .repair, .cleaning, .chore, .laundry, .trash,
             .plants, .pet, .cooking, .prepare, .fuel, .reminder: return .errand
        case .flight, .trip, .luggage, .hotel, .transit, .car, .outdoors: return .trip
        case .watchMatch, .show, .concert, .museum, .screen, .game, .photo, .record, .paint, .haircut, .grooming, .myBirthday: return .leisure
        case .meal, .rest, .meditate, .shower, .nap, .sleep: return .pause
        // Nadie apura ni posterga una dosis por cómo le hablan.
        case .faith, .farewell, .baby, .wake, .medicine, .water: return .respect
        case .personal: return .open
        }
    }
}

extension AlertTheme.Family {
    /// El estilo exigente.
    func firm(go: Bool) -> [String] {
        switch (self, go) {
        case (.people, false): return ["Sal a tiempo: que nadie te espere.", "No lo canceles a última hora."]
        case (.people, true): return ["Es ahora. Deja lo demás.", "Llega y quédate de verdad, sin teléfono."]
        case (.talks, false): return ["No entres sin saber qué quieres lograr.", "Ten tu punto en una sola frase."]
        case (.talks, true): return ["Entra con todo listo.", "Directo a lo importante.", "No cierres sin una decisión."]
        case (.desk, false): return ["Decide ahora qué vas a terminar.", "Nada de empezar tarde."]
        case (.desk, true): return ["Empieza ya. Lo demás espera.", "Una sola cosa, hasta el final.", "Sin mirar mensajes hasta terminar."]
        case (.study, false): return ["Apuntes listos y teléfono lejos.", "Nada de empezar tarde."]
        case (.study, true): return ["Nada de cinco minutos más. A estudiar.", "Teléfono lejos hasta terminar.", "Primero lo difícil. Sin rodeos."]
        case (.learning, false): return ["Llega con todo preparado.", "Nada de última hora."]
        case (.learning, true): return ["Atención completa.", "Exígete un poco más que la última vez."]
        case (.body, false): return ["Ropa lista. Hoy no se falta.", "Nada de dejarlo para mañana."]
        case (.body, true): return ["Sin excusas. A entrenar.", "Hoy no se negocia.", "Un poco más que la última vez."]
        case (.health, false): return ["Esta hora no se mueve.", "No lo dejes para otro día."]
        case (.health, true): return ["Ve, aunque no tengas ganas.", "Pregunta hasta que te quede claro."]
        case (.errand, false): return ["No lo dejes pasar.", "Que no llegue a mañana."]
        case (.errand, true): return ["Hazlo ahora, no después.", "Termínalo y sigue.", "Sin vueltas: cinco minutos y fuera."]
        case (.trip, false): return ["Sal antes de lo que crees.", "Documentos primero. Después, lo demás."]
        case (.trip, true): return ["Revisa todo una vez y sal.", "Es ahora. Deja lo demás."]
        case (.leisure, false): return ["Lo que te gusta también se cumple.", "No lo canceles por trabajo."]
        case (.leisure, true): return ["Este rato es tuyo: defiéndelo.", "Es ahora. Deja lo demás."]
        case (.pause, false): return ["Descansar también se cumple.", "Corta a la hora. El resto espera."]
        case (.pause, true): return ["Suelta el trabajo. Va en serio.", "Para de verdad, no a medias."]
        case (.respect, _): return []
        case (.open, false): return ["Sal a tiempo. No lo dejes para el último minuto.", "Nada de última hora."]
        case (.open, true): return ["Es ahora.", "Deja lo demás y ve.", "Primero esto."]
        }
    }

    /// El estilo estratégico: el porqué, o qué decidir.
    func planned(go: Bool) -> [String] {
        switch (self, go) {
        case (.people, false): return ["Cierra lo pendiente y ve con la cabeza libre.", "Sal con margen: llegar bien cambia todo."]
        case (.people, true): return ["Llegar a tiempo también es parte del plan.", "La gente que quieres también va en la agenda."]
        case (.talks, false): return ["Entra con el punto decisivo ya pensado.", "Define qué tendría que quedar resuelto."]
        case (.talks, true): return ["Abre con lo que necesitas resolver.", "Cierra con responsables y fechas."]
        case (.desk, false): return ["Define qué quieres tener terminado al salir.", "Empieza por lo que destraba lo demás."]
        case (.desk, true): return ["Una sola meta para este bloque: empieza por lo más difícil.", "Lo que destraba lo demás va primero.", "Protege este rato: vale más que el resto."]
        case (.study, false): return ["Elige el tema que más te rinde hoy.", "Define qué quieres saber al terminar."]
        case (.study, true): return ["Empieza por lo que más pesa.", "Más ejercicios y menos relectura.", "Cierra anotando qué te falta."]
        case (.learning, false): return ["Ten claro qué quieres sacar de esto.", "Llega con una pregunta pensada."]
        case (.learning, true): return ["Anota lo que vas a usar: el resto se olvida.", "Lo que repites seguido es lo que queda."]
        case (.body, false): return ["Hidrátate y deja el equipo a mano.", "Protege este rato: sostiene lo demás."]
        case (.body, true): return ["La constancia suma más que la intensidad.", "Lo que haces seguido pesa más que lo perfecto."]
        case (.health, false): return ["Llega con tus preguntas anotadas.", "Prevenir cuesta menos que arreglar."]
        case (.health, true): return ["Sal sabiendo cuál es el próximo paso.", "Pide todo por escrito."]
        case (.errand, false): return ["Prepara lo necesario para resolverlo de una vez.", "Júntalo con otro pendiente y ganas tiempo."]
        case (.errand, true): return ["Hazlo ahora y sácalo de tu lista.", "Lo corto, de inmediato: así no se acumula."]
        case (.trip, false): return ["Suma media hora por si algo se atrasa.", "Resuelve antes lo que en el camino no tiene arreglo."]
        case (.trip, true): return ["Lo importante, siempre contigo.", "Ten un plan B para el trayecto."]
        case (.leisure, false): return ["Cierra antes lo pendiente y disfruta de verdad.", "Deja resuelto lo que venga después."]
        case (.leisure, true): return ["Desconectarte ahora te rinde después.", "Lo que disfrutas también sostiene la semana."]
        case (.pause, false): return ["Cierra el punto en que estás para descansar de verdad.", "Anota lo pendiente y sales con la cabeza libre."]
        case (.pause, true): return ["Descansar ahora te rinde después.", "Una pausa a tiempo evita dos horas lentas."]
        case (.respect, _): return []
        case (.open, false): return ["Cierra lo que tengas a medias y sal con margen.", "Decide qué puede esperar hasta la vuelta."]
        case (.open, true): return ["Llegar a tiempo también es parte del plan.", "Primero esto; lo demás después."]
        }
    }
}

extension AlertTheme {
    /// Un aviso que se pospuso, cuando la hora ya pasó: no es lo mismo si alguien espera, si es algo por hacer o si
    /// es un rato propio.
    private func late(_ style: NovaPersonality) -> [String] {
        func told(_ common: [String], _ warm: [String], _ firm: [String], _ planned: [String]) -> [String] {
            switch style {
            case .focus: return common
            case .cercana: return Self.shuffled(warm, common)
            case .exigente: return firm + common
            case .estrategica: return planned + common
            }
        }
        switch self {
        case .visit, .pickup, .dropOff, .catchUp, .drinks, .date, .mealOut, .birthday, .party, .graduation, .talkWith, .meeting, .interview, .present, .shift, .exam, .lesson, .language,
             .listen, .match, .doctor, .dentist, .vaccine, .therapy, .vet, .haircut, .grooming, .show, .concert, .bring:
            return told(["Avisa que vas en camino.", "Escribe que llegas en unos minutos.", "Si ya no alcanzas, avisa y dime para cuándo lo muevo."],
                        ["Le pasa a cualquiera: avisa y ve.", "Llegar tarde es mejor que no llegar."],
                        ["Avisa ahora, no cuando llegues.", "Avisa y ve ya."],
                        ["Decide: vas ahora o lo mueves.", "Avisa primero: eso cambia todo."])
        case .video:
            return told(["Entra ahora y pide que te pongan al día.", "Escribe que te conectas en un minuto."],
                        ["Le pasa a cualquiera: entra igual."], ["Conéctate ya."], ["Entra directo a lo que falta decidir."])
        case .medicine:
            return ["Si ya lo hiciste, márcalo como listo.", "Si se te pasó, revisa las indicaciones y no dobles la dosis."]
        case .call, .lovedCall, .message, .send, .review, .handIn, .paperwork, .water, .arrange, .buy, .shopping, .gift, .pay, .package, .moving, .repair, .cleaning, .chore, .laundry,
             .trash, .plants, .pet, .cooking, .prepare, .fuel, .luggage, .reminder:
            return told(["Si ya lo hiciste, márcalo como listo.", "Si ahora no puedes, dale otra hora."],
                        ["Todavía se puede: es un momento.", "Sin culpa: hazlo ahora o dale otra hora."],
                        ["Hazlo ahora: ya esperó bastante.", "Ciérralo de una vez."],
                        ["Decide: lo haces ya o le das otra hora.", "Si no era tan importante, sácalo de tu lista."])
        case .family, .work, .study, .reading, .practice, .writing, .focus, .gym, .run, .walk, .bike, .hike, .swim, .yoga, .sport, .watchMatch, .museum, .screen, .game,
             .photo, .record, .paint, .meal, .rest, .meditate, .shower, .nap, .sleep, .outdoors, .myBirthday:
            return told(["Empieza igual, aunque sea más corto.", "Todavía puedes rescatar una parte."],
                        ["Un rato corto también vale.", "Si hoy no se puede, dime y lo muevo."],
                        ["Aunque sea la mitad, pero hoy.", "Empieza ya. Nada de mañana."],
                        ["Haz la parte que más pesa y deja el resto.", "Decide: lo haces ahora o le das otra hora."])
        case .flight, .trip, .hotel, .transit, .car:
            return ["Mira si todavía alcanzas.", "Si lo perdiste, busca el siguiente.", "Avisa si te esperan."]
        case .personal:
            return told(["Si alguien te espera, avisa.", "Si ya no alcanzas, dime para cuándo lo muevo."],
                        ["Le pasa a cualquiera: todavía puedes ir.", "Si hoy no se puede, dime y lo muevo."],
                        ["Todavía estás a tiempo: ve.", "Es ahora o ponle otra hora."],
                        ["Decide: vas ahora o lo mueves."])
        case .baby, .faith, .farewell, .wake: return []
        }
    }
}

extension AlertTheme {
    /// Todas las que le sirven a un aviso, de la primera que se dice a la última. Vacía: ese aviso no lleva ninguna.
    func closings(_ moment: NotificationCopy.Moment, style: NovaPersonality) -> [String] {
        if moment == .late { return late(style) }
        let go = moment == .start, bank = bank
        let useful = go ? bank.now : bank.before
        let lines: [String]
        switch style {
        // El directo no agrega nada que no sirva.
        case .focus: lines = (self == .personal && go) || self == .reminder ? [] : useful
        case .cercana: lines = Self.shuffled(go ? bank.nowWarm : bank.beforeWarm, useful)
        case .exigente: lines = Self.shuffled(family.firm(go: go), useful)
        case .estrategica: lines = Self.shuffled(family.planned(go: go), useful)
        }
        var seen = Set<String>()
        let fitting = lines.filter { seen.insert($0).inserted && (moment != .far || !Self.onlyMinutesBefore.contains($0)) }
        guard moment == .far, style != .focus, fitting.count < 3, family != .respect else { return fitting }
        return fitting + ["Te aviso con tiempo.", "Si algo cambió, dímelo y lo muevo."].filter { !fitting.contains($0) }
    }

    /// Un aviso puede llegar un día antes. Estas solo tienen sentido cuando quedan minutos, o hablan de «hoy».
    static let onlyMinutesBefore: Set<String> = [
        "Ve cerrando lo que tengas a medias.", "Toma agua, respira y entra.", "Deja un vaso de agua cerca.", "Ten el enlace abierto.", "Cierra lo que no quieras mostrar en pantalla.",
        "Algo rico para tomar y a lo tuyo.", "Deja abierto solo lo que vas a usar.", "Algo rico para tomar y a estudiar.", "Deja el teléfono lejos de la mesa.", "Deja el teléfono en otra parte.",
        "Hoy se juega.", "Ropa cómoda y teléfono en silencio.", "Ten agua a mano.", "Ojalá hoy quede funcionando.", "Seguro ya te está mirando.", "Pon música y a cocinar.",
        "Hoy lo dejas listo y después lo agradeces.", "Ojalá hoy todo quede claro.", "Cierra lo que no vas a usar.", "Ya te toca parar un rato.", "Ve cerrando lo que estás haciendo.", "Te lo ganaste.",
        "Deja anotado en qué quedaste.", "Avisa que no vas a contestar un rato.", "Deja el teléfono en silencio.", "Ve bajando las luces.", "Ya te toca descansar.",
        "Deja el teléfono fuera de la cama.", "Ve cerrando lo que tengas abierto.", "Cierra las pestañas que no vas a usar.", "Queda un rato para terminar lo que haces.", "Ve soltando lo demás.",
        "Ya casi: respira y sigue.", "Apuntes listos y teléfono lejos.", "Ropa lista. Hoy no se falta.", "Que no llegue a mañana.", "Elige el tema que más te rinde hoy.",
        "Cierra el punto en que estás para descansar de verdad.", "Cierra lo que tengas a medias y sal con margen.", "Nada de dejarlo para mañana."
    ]

    /// Una tarea que está por vencer: cuánto queda, y lo que sirve para hacerla ahora si el título dice de qué se trata.
    static func closings(due title: String, _ moment: NotificationCopy.Moment, style: NovaPersonality) -> [String] {
        let go = [.start, .late].contains(moment), own: [String]
        switch (style, go) {
        case (.focus, _): own = []
        case (.cercana, false): own = ["Todavía estás a tiempo.", "Un empujón y queda.", "Si lo haces ahora, te olvidas.", "Si necesitas más plazo, dime y lo muevo.",
                                       "Un rato y te lo quitas de encima.", "Mejor ahora que corriendo al final."]
        case (.cercana, true): own = ["Si no alcanzaste, dale otra fecha sin culpa.", "Si ya está, márcalo como hecho.", "Dime y le busco otra hora.",
                                      "Si falta poco, termínalo y listo.", "Mejor tarde que nunca."]
        case (.estrategica, false): own = ["Si no alcanzas, muévelo ahora y no después.", "Haz primero la parte que no puede faltar.", "Que llegue a tiempo vale más que perfecto.",
                                           "Deja lo demás en pausa hasta terminar."]
        case (.estrategica, true): own = ["Decide: terminarlo ya o darle una nueva fecha.", "Dale una fecha que sí puedas cumplir.", "Si ya no importa, sácalo de tu lista.",
                                          "Mira qué lo frenó antes de moverlo."]
        case (.exigente, false): own = ["Empieza ya: todavía llegas.", "Nada más hasta terminar esto.", "Sin vueltas: termínalo.", "Que no se te pase por minutos."]
        case (.exigente, true): own = ["Termínalo hoy o ponle fecha ahora mismo.", "Ciérralo antes de abrir otra cosa.", "Hazlo ya y deja de pensarlo.", "Nada de mañana: ahora."]
        }
        let theme = read(title), useful = moment == .late || theme == .farewell ? [] : theme?.bank.now ?? []
        var seen = Set<String>()
        return shuffled(own, useful).filter { seen.insert($0).inserted }
    }

    /// Cómo cierra el resumen de la mañana.
    static func closings(ofDay style: NovaPersonality, isEmpty: Bool) -> [String] {
        switch (style, isEmpty) {
        case (.focus, _): return []
        case (.cercana, false): return ["Que tengas un buen día.", "Aquí estoy si hay que mover algo.", "Que el día te rinda.", "Guarda un rato para ti.",
                                        "Acuérdate de parar a comer.", "Lo que hoy no alcance, lo movemos.", "Ojalá hoy todo fluya.", "Una cosa a la vez."]
        case (.cercana, true): return ["Un día para ir a tu ritmo.", "Buen día para algo que te guste.", "Un rato al aire libre caería bien.", "Descansar también cuenta.",
                                       "Si se te ocurre algo, dímelo y lo anoto.", "Buen día para llamar a alguien que echas de menos.", "Disfruta el espacio."]
        case (.estrategica, false): return ["Elige lo que no puede quedar para mañana.", "Protege una hora para lo importante.", "Haz primero lo que destraba lo demás.",
                                            "Decide ahora qué puede esperar.", "Deja un margen entre una cosa y otra.", "Termina el día con algo cerrado."]
        case (.estrategica, true): return ["Buen día para adelantar lo que venías postergando.", "Elige una sola cosa y hazla bien.", "Buen día para pensar la semana.",
                                           "Avanza en algo importante que no sea urgente.", "Descansar hoy te rinde mañana."]
        case (.exigente, false): return ["Parte por lo que menos ganas te da.", "Cumple con lo primero y lo demás se ordena.", "Hoy se termina lo que se empieza.",
                                         "Nada de dejarlo para la noche.", "Una cosa a la vez, pero hasta el final.", "Que mañana no tengas que arrastrar nada."]
        case (.exigente, true): return ["Día libre no es día perdido: elige una cosa y termínala.", "Aprovecha: saca eso que llevas semanas evitando.",
                                        "Muévete, aunque sea media hora.", "Ordena algo hoy y mañana partes mejor.", "Descansa en serio o avanza en serio. A medias, no."]
        }
    }

    /// Una y una: la cálida y la que sirve.
    private static func shuffled(_ first: [String], _ second: [String]) -> [String] {
        (0..<max(first.count, second.count)).flatMap { index in
            [first, second].compactMap { $0.indices.contains(index) ? $0[index] : nil }
        }
    }
}

// MARK: - De qué se trata

extension AlertTheme {
    /// Lo dice el título; si no alcanza, el tipo de actividad.
    init(title: String, section: EventSection, isReminder: Bool = false) {
        if let known = Self.read(title) { self = known; return }
        if isReminder { self = .reminder; return }
        switch section {
        case .foco: self = .focus
        case .reunion: self = .meeting
        case .personal: self = .personal
        case .estudio: self = .study
        case .descanso: self = .rest
        case .entrenamiento: self = .gym
        case .reminder: self = .reminder
        }
    }

    /// Se hace donde uno esté y sin prepararse: que avise media hora antes no ayuda, basta con que avise a la hora.
    var isOnTheSpot: Bool {
        switch self {
        case .lovedCall, .message, .work, .send, .review, .medicine, .water, .arrange, .pay, .cleaning, .chore, .laundry, .trash, .plants, .pet, .cooking,
             .prepare, .luggage, .screen, .reading, .writing, .meal, .rest, .meditate, .shower, .nap, .sleep, .wake, .reminder: return true
        default: return false
        }
    }

    /// Con cuántos minutos sirve avisar antes. Para un vuelo, media hora es tarde.
    func lead(usual: Int) -> Int {
        switch self {
        case .flight: return max(usual, 180)
        case .transit: return max(usual, 60)
        default: return usual
        }
    }

    /// Las palabras del título, en minúsculas y sin tildes.
    private struct Said {
        let words: [String]
        init(_ text: String) {
            words = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es")).lowercased()
                .split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        func has(_ list: Set<String>) -> Bool { words.contains(where: list.contains) }
        func has(_ one: String) -> Bool { words.contains(one) }
        /// «a Diego», «a la abuela»; no «a comprar».
        var someone: Bool {
            guard let first = words.first, ["a", "al"].contains(first), words.count > 1 else { return false }
            return !AlertTheme.isVerb(words[1])
        }
    }

    /// Terminan como un verbo y no lo son.
    private static let notVerbs: Set<String> = [
        "taller", "mujer", "hogar", "lugar", "ayer", "celular", "bazar", "altar", "omar", "edgar", "oscar", "cesar", "javier", "xavier", "walter", "esther", "ester",
        "vladimir", "jennifer", "oliver", "alexander", "baltazar",
    ]
    private static func isVerb(_ word: String) -> Bool {
        word.count > 3 && ["ar", "er", "ir"].contains(where: word.hasSuffix) && !notVerbs.contains(word)
    }

    /// Sin el pronombre pegado: «llamarla» es llamar.
    private static func bare(_ verb: String) -> String {
        for ending in ["selo", "sela", "telo", "tela", "los", "las", "les", "nos", "te", "lo", "la", "le", "se", "me"] where verb.hasSuffix(ending) {
            let base = String(verb.dropLast(ending.count))
            if isVerb(base) || ["ver", "dar", "ir"].contains(base) { return base }
        }
        return verb
    }

    private static let relatives: Set<String> = [
        "mama", "papa", "mami", "papi", "mamas", "papas", "madre", "padre", "padres", "hermano", "hermana", "hermanos", "hermanas", "hijo", "hija", "hijos", "hijas",
        "abuela", "abuelo", "abuelos", "abuelas", "abuelita", "abuelito", "tata", "nana", "tia", "tio", "tios", "tias", "prima", "primo", "primos", "primas", "sobrino",
        "sobrina", "sobrinos", "nieto", "nieta", "nietos", "suegra", "suegro", "suegros", "cunada", "cunado", "familia", "ninos", "ninas",
    ]
    private static let company = relatives.union(["amigo", "amiga", "amigos", "amigas", "novia", "novio", "pareja", "esposa", "esposo", "marido", "polola", "pololo", "vecina", "vecino"])
    private static let animals: Set<String> = ["perro", "perra", "perros", "perrito", "perrita", "gato", "gata", "gatos", "gatito", "gatita", "mascota", "mascotas"]
    private static let vets: Set<String> = ["veterinario", "veterinaria", "vet", "vacuna", "vacunas", "control"]
    private static let vehicles: Set<String> = ["auto", "autos", "carro", "coche", "moto", "camioneta", "bici", "bicicleta"]
    private static let documents: Set<String> = [
        "correo", "correos", "mail", "mails", "email", "emails", "informe", "informes", "reporte", "documento", "documentos", "archivo", "archivos", "propuesta",
        "cotizacion", "presupuesto", "contrato", "curriculum", "cv", "carta", "invitacion", "invitaciones", "foto", "fotos", "factura", "resumen", "presentacion",
        "formulario", "planilla",
    ]
    private static let papers: Set<String> = ["licencia", "pasaporte", "carnet", "carne", "cedula", "visa", "permiso", "patente", "beca", "certificado"]
    private static let schoolwork: Set<String> = ["tarea", "tareas", "trabajo", "trabajos", "informe", "proyecto", "ensayo", "guia", "tesis"]
    private static let projects: Set<String> = ["informe", "informes", "reporte", "planilla", "propuesta", "presupuesto", "proyecto", "programar", "codigo", "deep"]
    private static let gifts: Set<String> = ["regalo", "regalos"]
    private static let tickets: Set<String> = ["entrada", "entradas", "pasaje", "pasajes", "boleto", "boletos", "ticket", "tickets"]
    private static let appointments: Set<String> = ["hora", "cita", "turno", "numero", "reserva", "reunion"]
    private static let clothes: Set<String> = ["ropa", "sabanas", "toallas", "cortinas", "zapatillas", "uniforme"]
    private static let packing: Set<String> = ["maleta", "maletas", "equipaje", "valija"]
    private static let classes: Set<String> = ["clase", "clases", "curso", "cursos", "ayudantia", "tutoria"]

    /// Con quién o dónde: el almuerzo de todos los días no lleva ninguna.
    private static let outing: Set<String> = [
        "con", "en", "donde", "familiar", "equipo", "trabajo", "oficina", "curso", "empresa", "restaurante", "restaurant", "restoran", "asado", "parrillada", "brunch",
        "sushi", "navidad", "despedida",
    ]

    private static func read(_ title: String) -> AlertTheme? {
        let spoken = SpokenTitle(title)
        if spoken.wakesUp { return .wake }
        let said = Said(title), art = ActivityArt.recognize(title)
        // Aquí no cabe ni un «sin excusas», se trate de lo que se trate lo demás.
        if art == .farewell { return .farewell }
        if case .action(let text) = spoken, let known = doing(Said(text).words, art: art, said: said) { return known }
        if said.has(animals) { return said.has(vets) ? .vet : .pet }
        return about(art, said)
    }

    /// Qué hay que hacer manda sobre aquello de lo que trata: «Cancelar la hora del dentista» no es ir al dentista.
    private static func doing(_ words: [String], art: ActivityArt?, said: Said) -> AlertTheme? {
        var words = words
        // «Ir a comprar pan», «pasar a buscar a Ana»: manda el segundo verbo.
        while words.count > 2, ["ir", "irte", "pasar", "salir", "volver"].contains(words[0]), words[1] == "a", isVerb(bare(words[2])) || words[2] == "ver" { words.removeFirst(2) }
        guard let first = words.first else { return nil }
        let verb = bare(first), rest = Said(words.dropFirst().joined(separator: " "))
        let toSomeone = rest.someone || first != verb
        switch verb {
        // Hablar con alguien
        case "avisar", "preguntar", "decir", "contar", "escribir", "responder", "contestar", "invitar", "agradecer":
            if art == .mail || rest.has(documents) && !rest.has(projects) { return .send }
            if verb == "escribir", !toSomeone { return rest.has(["mensaje", "mensajes", "whatsapp"]) ? .message : .writing }
            return .message
        case "enviar", "mandar", "reenviar":
            if art == .package { return .package }
            return rest.has(documents) ? .send : .message
        case "llamar", "telefonear": return rest.has(company) ? .lovedCall : .call
        case "saludar", "felicitar": return .lovedCall
        case "hablar", "conversar", "charlar", "platicar": return art == .meeting ? .meeting : .talkWith
        // Dejar algo resuelto
        case "cancelar", "anular", "confirmar", "pedir", "agendar", "reservar", "coordinar", "cotizar", "averiguar", "cobrar", "reclamar", "consultar", "contratar", "activar",
             "reagendar", "reprogramar":
            return .arrange
        case "renovar", "solicitar", "inscribir", "postular", "registrar", "matricular", "tramitar": return verb == "tramitar" || rest.has(papers) ? .paperwork : .arrange
        case "cambiar", "mover":
            if rest.has(appointments) { return .arrange }
            if rest.has(clothes) { return .laundry }
            return rest.has(vehicles) ? .car : art == .baby ? .baby : .chore
        case "sacar" where rest.has(appointments) || rest.has(tickets): return .arrange
        case "programar": return art == .work ? .work : .arrange
        case "pagar", "transferir", "depositar", "abonar": return .pay
        case "comprar":
            if rest.has(gifts) { return .gift }
            if rest.has(tickets) { return .arrange }
            return rest.has(["supermercado", "super", "mercado", "feria"]) ? .shopping : .buy
        case "preparar", "alistar", "armar", "empacar", "organizar", "planificar", "planear":
            if rest.has(packing) { return .luggage }
            if art == .exam || art == .study { return .study }
            return verb == "preparar" && [.meal, .cooking, .coffee].contains(art) ? .cooking : .prepare
        case "hacer", "dar":
            if rest.has(animals) { return .pet }
            if [.talk, .lesson, .language].contains(art) { return .present }
            return verb == "hacer" && [.meal, .cooking].contains(art) && !rest.has(outing) ? .cooking : nil
        case "revisar", "corregir", "chequear", "verificar": return .review
        case "entregar": return rest.has(schoolwork) || rest.has(documents) ? .handIn : .bring
        case "devolver": return .bring
        // Llevar y traer, a alguien o algo
        case "llevar", "dejar", "traer", "buscar", "recoger", "retirar", "acompanar":
            if rest.has(animals) { return rest.has(vets) ? .vet : .pet }
            if verb == "dejar", rest.words.first == "de" { return nil }
            let fetches = ["buscar", "recoger", "retirar"].contains(verb)
            if rest.someone || first != verb && ["buscar", "recoger", "acompanar"].contains(verb) {
                // Llevar a alguien al médico es ir al médico.
                switch art {
                case .doctor: return .doctor
                case .dentist: return .dentist
                case .vaccine: return .vaccine
                case .therapy: return .therapy
                default: return fetches ? .pickup : .dropOff
                }
            }
            if rest.has(vehicles) { return .car }
            // «Llevar la ropa a la lavandería».
            if let art, [.repair, .laundry, .fuel, .haircut].contains(art) { return about(art, said) }
            if !fetches { return .bring }
            // «Buscar trabajo» no es ir a retirarlo.
            let named = rest.words.first.map { ["el", "la", "los", "las", "mi", "tu", "un", "una"].contains($0) } ?? false
            return verb == "buscar" && !named && art != .package && !rest.has(clothes) ? .work : .package
        case "visitar", "ver":
            if rest.has(animals) { return .pet }
            if verb == "visitar", art == .museum { return .museum }
            if rest.someone { return art == .doctor ? .doctor : .visit }
            if verb == "visitar", rest.has(company) { return .visit }
            if verb == "ver", let art, sports.contains(art) { return .watchMatch }
            return verb == "ver" && rest.has(company) && art == .family ? .visit : nil
        case "juntar", "encontrar", "reunir": return art == .meeting && !rest.has(company) ? .meeting : verb == "encontrar" && !rest.has("con") ? nil : .catchUp
        case "salir":
            let next = rest.words.dropFirst().first ?? ""
            return rest.words.first == "con" && !["tiempo", "margen", "cuidado", "paraguas", "abrigo", "calma"].contains(next) && [nil, .friends, .family].contains(art) ? .catchUp : nil
        case "tomar": return rest.words.first == "algo" ? .drinks : nil
        case "escuchar", "oir": return art == .talk ? .listen : .rest
        // La casa
        case "limpiar", "ordenar", "barrer", "aspirar", "trapear": return .cleaning
        case "lavar":
            if rest.has(clothes) { return .laundry }
            return rest.has(["dientes", "pelo", "cabello", "manos", "cara"]) ? .shower : .chore
        case "tender", "colgar", "doblar", "planchar": return .laundry
        case "cocinar", "hornear": return .cooking
        case "cuidar", "banar", "alimentar": return rest.has(animals) ? .pet : art == .baby ? .baby : rest.has(relatives) ? .family : nil
        // Por gusto o para aprender
        case "jugar":
            if rest.has(relatives) { return .family }
            if let art, sports.contains(art) || [.tennis, .golf, .boxing].contains(art) { return about(art, said) }
            return .game
        case "practicar", "ensayar":
            switch art { case .language, .yoga, .boxing, .swim, .tennis, .dance: return about(art, said); case .talk: return .present; default: return .practice }
        case "leer": return .reading
        default: return nil
        }
    }

    private static let sports: Set<ActivityArt> = [.football, .basketball, .volleyball, .rugby, .baseball, .hockey]
    /// Lo que un hijo juega o ensaya y la persona va a ver.
    private static let performed: Set<ActivityArt> = sports.union([.tennis, .golf, .surf, .skate, .boxing, .dance, .swim, .yoga, .run, .bike, .lesson, .music])
    /// Una clase «de» esto se aprende haciéndolo: lo que sirve es lo de la actividad. Las demás son una clase.
    private static let learnedByDoing: Set<ActivityArt> = sports.union([
        .language, .tennis, .golf, .ski, .surf, .skate, .gym, .run, .bike, .swim, .yoga, .boxing, .hike, .dance, .cooking, .concert, .music, .photo, .paint, .writing,
    ])

    private static func about(_ art: ActivityArt?, _ said: Said) -> AlertTheme? {
        if said.has("ajedrez") { return .game }
        guard let art else { return nil }
        if said.has(relatives), performed.contains(art), !said.has("con") { return .family }
        if said.has(classes), !learnedByDoing.contains(art), art != .exam { return .lesson }
        if said.has("entrega"), [.study, .work, .lesson].contains(art) { return .handIn }
        switch art {
        case .meeting:
            if said.has(["entrevista", "entrevistas"]) { return .interview }
            return said.has(["junta", "juntas"]) && (said.has(company) || said.has("casa")) ? .catchUp : .meeting
        case .call: return said.has(company) ? .lovedCall : .call
        case .video: return said.has("webinar") ? .listen : .video
        case .friends: return .catchUp
        case .family: return said.has(["ir", "visita", "visitar", "donde", "casa"]) ? .visit : .family
        case .home: return said.has(company) || followed(said, "casa", by: "de") ? .visit : nil
        case .date: return .date
        case .work: return said.has(projects) ? .work : .shift
        case .mail: return .send
        case .paperwork: return .paperwork
        case .talk:
            if followed(said, "charla", by: "con") { return .talkWith }
            return said.has(["presentacion", "presentaciones", "exponer", "disertacion", "ponencia", "pitch", "demo"]) ? .present : .listen
        case .study: return said.has(["universidad", "facultad", "colegio", "liceo", "escuela", "u"]) && !said.has(["estudiar", "estudio", "repasar"]) ? .lesson : .study
        case .exam: return .exam
        case .lesson: return .lesson
        case .reading: return .reading
        case .language: return .language
        case .graduation: return .graduation
        case .football, .basketball, .volleyball, .rugby, .baseball, .hockey: return said.has(["ver", "mirar", "champions", "mundial", "estadio", "bowl", "nba"]) ? .watchMatch : .match
        case .tennis, .golf, .ski, .surf, .skate, .boxing, .dance: return .sport
        case .gym: return .gym
        case .run: return .run
        case .walk: return .walk
        case .bike: return said.has("spinning") ? .gym : .bike
        case .swim: return .swim
        case .yoga: return said.has(["meditar", "meditacion", "mindfulness"]) ? .meditate : .yoga
        case .hike: return .hike
        case .meal: return said.has(outing) || said.has(company) ? .mealOut : .meal
        case .cooking: return .cooking
        case .coffee:
            if said.has("con") || said.has(company) { return .catchUp }
            return said.has(["desayuno", "desayunar", "merienda", "merendar"]) ? .meal : .rest
        case .drinks: return .drinks
        case .birthday: return followed(said, "mi", by: "cumple") || followed(said, "mi", by: "cumpleanos") ? .myBirthday : .birthday
        case .party: return said.has(["bautizo", "comunion"]) ? .family : .party
        case .gift: return said.has(gifts) ? .gift : said.has(["navidad", "nochebuena"]) ? .family : .party
        case .pickup:
            if said.has(["uber", "taxi", "cabify", "didi"]) { return .transit }
            if said.has(papers) || said.has(["seguro", "multa", "multas"]) { return .paperwork }
            if said.has(vehicles) || said.has(["manejar", "conducir", "revision", "estacionamiento"]) { return .car }
            if ["dejar", "llevar"].contains(where: { followed(said, $0, by: "a") || followed(said, $0, by: "al") }) { return .dropOff }
            return ["buscar", "recoger"].contains { followed(said, $0, by: "a") || followed(said, $0, by: "al") } ? .pickup : nil
        case .fuel: return .fuel
        case .flight: return said.has(["vuelo", "vuelos", "avion", "aeropuerto", "volar", "embarque"]) ? .flight : .trip
        case .luggage: return .luggage
        case .hotel: return .hotel
        case .bus, .train, .boat: return .transit
        case .camping: return .outdoors
        case .beach: return said.has("vacaciones") ? .trip : .outdoors
        // «Turno con el doctor» es una hora; «turno en el hospital», un trabajo.
        case .doctor: return said.has(["turno", "guardia"]) && said.has(["hospital", "clinica"]) && !said.has("con") ? .shift : .doctor
        case .dentist: return .dentist
        case .medicine: return said.has("farmacia") ? .buy : .medicine
        case .vaccine: return .vaccine
        case .therapy: return .therapy
        case .haircut: return .haircut
        case .beauty: return .grooming
        case .shower: return .shower
        case .water: return .water
        case .sleep: return said.has("siesta") ? .nap : said.has(["descansar", "descanso"]) ? .rest : .sleep
        case .wake: return .wake
        case .pet: return .vet
        case .baby: return .baby
        case .shopping: return .shopping
        case .pay: return said.has(["banco", "impuestos", "sii", "contador", "contadora"]) ? .paperwork : .pay
        case .cleaning: return .cleaning
        case .laundry: return .laundry
        case .trash: return .trash
        case .package: return said.has("mudanza") ? .moving : .package
        case .repair: return said.has(vehicles) || said.has(["mecanico", "taller"]) ? .car : .repair
        case .plants: return .plants
        case .movie: return said.has(["cine", "estreno"]) ? .show : .screen
        case .theatre: return .show
        case .museum: return .museum
        case .concert: return said.has(["guitarra", "bajo", "ensayo", "tocar"]) ? .practice : .concert
        case .music: return said.has("karaoke") ? .party : .practice
        case .game, .dice: return .game
        case .photo: return .photo
        case .record: return .record
        case .paint: return .paint
        case .writing: return .writing
        case .faith: return .faith
        case .farewell: return .farewell
        case .focus: return .focus
        case .personal, .reminder, .calendar: return nil
        }
    }

    private static func followed(_ said: Said, _ first: String, by second: String) -> Bool {
        zip(said.words, said.words.dropFirst()).contains { $0 == first && $1 == second }
    }
}

// MARK: - Que no se repitan

/// Qué frase le tocó a cada aviso. El mismo aviso dice lo mismo mientras espera su hora, y ninguna frase vuelve hasta
/// que salieron las demás que sirven para lo mismo. Guarda identificadores y frases, nada de lo que la persona escribió.
struct ClosingBook: Codable, Equatable {
    struct Given: Codable, Equatable {
        let alert: String, line: String
        let at: Date
    }

    /// Un aviso que espera su frase: cuándo suena y entre cuáles se elige, de la primera que se dice a la última.
    struct Waiting {
        let alert: String
        let at: Date
        let lines: [String]
    }

    /// Las que ya sonaron que se recuerdan. Son varias semanas.
    static let remembered = 240
    private(set) var given: [Given] = []

    /// Una frase para cada aviso. Lo que todavía no suena conserva la suya; lo nuevo, y lo que se repite y ya sonó, toma
    /// una que no se haya usado o, si se usaron todas, la que queda más lejos en el tiempo.
    mutating func hand(to alerts: [Waiting], now: Date) -> [String: String] {
        let past = given.filter { $0.at <= now }.suffix(Self.remembered)
        let kept = Dictionary(given.filter { $0.at > now }.map { ($0.alert, $0.line) }, uniquingKeysWith: { _, last in last })
        var used = Dictionary(grouping: past, by: \.line).mapValues { $0.map(\.at) }
        var result: [String: String] = [:], next: [Given] = []
        func give(_ line: String, to alert: Waiting) {
            result[alert.alert] = line
            used[line, default: []].append(alert.at)
            // El archivo guarda segundos enteros: con decimales parecería que siempre cambió.
            next.append(Given(alert: alert.alert, line: line, at: Date(timeIntervalSince1970: alert.at.timeIntervalSince1970.rounded(.up))))
        }
        for alert in alerts { if let line = kept[alert.alert], alert.lines.contains(line) { give(line, to: alert) } }
        for alert in alerts.sorted(by: { $0.at < $1.at }) where result[alert.alert] == nil {
            var best: (line: String, gap: TimeInterval)?
            for line in alert.lines {
                let gap = used[line]?.map { abs($0.timeIntervalSince(alert.at)) }.min() ?? .infinity
                if best == nil || gap > best!.gap { best = (line, gap) }
            }
            if let best { give(best.line, to: alert) }
        }
        given = Array(past) + next.sorted { ($0.at, $0.alert) < ($1.at, $1.alert) }
        return result
    }

    /// Para un aviso suelto, como uno que se pospone: siempre la misma para la misma hora, y otra para la siguiente.
    static func pick(_ lines: [String], for id: UUID, at date: Date) -> String? {
        guard !lines.isEmpty else { return nil }
        var mix: UInt64 = 14_695_981_039_346_656_037
        for byte in "\(id.uuidString)-\(Int(date.timeIntervalSince1970 / 60))".utf8 { mix = (mix ^ UInt64(byte)) &* 1_099_511_628_211 }
        return lines[Int((mix >> 17) % UInt64(lines.count))]
    }
}
