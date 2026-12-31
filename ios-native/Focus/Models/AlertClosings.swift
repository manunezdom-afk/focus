import Foundation

/// Con qué termina cada aviso. Después de «Recuerda que tienes que ir a la casa de tu tía.» viene algo que sirve o
/// acompaña, según de qué se trata, si falta o ya es la hora, y cómo eligió la persona que le hablen. Antes había una
/// frase por tipo de actividad y todo lo personal terminaba igual: «Ve con calma.» (pedido del dueño, 25-12-2026).
///
/// Una frase nueva es corta y en «tú», sin adjetivos con género (Focus no sabe cómo tratar a cada persona), y sigue
/// siendo cierta si el título se entendió mal. Nada de datos curiosos ni de lo obvio. Un tema sin frases no compila.
///
/// **Nunca explica cómo hacer la actividad:** ni técnica, ni ejercicios, ni hábitos (pedido del dueño, 28-12-2026: a quien
/// juega fútbol, «Calienta unos minutos antes de correr» le parece obvio). Confirma algo práctico, ofrece algo que Focus
/// hace de verdad («dímelo y lo anoto») o acompaña. Si no hay nada así que decir, la lista queda vacía.
///
/// **Lo que ofrece se cumple:** la persona contesta corto («no contestan», «a las 6») y el asistente recibe el aviso
/// (`HeardAlert`) y sabe de qué le habla. Una oferta nueva se prueba así antes de agregarla (`api/_lib/nowAsk.js`).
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
            now: ["Avisa que ya vas en camino.", "Dejen fijada la próxima visita."],
            nowWarm: ["Seguro te reciben con cariño.", "Llega con un abrazo grande.", "Una visita tuya alegra el día.", "Quédate un rato más si puedes.",
                      "Buen momento para ponerse al día.", "Disfruta la visita."])
        case .family: return Bank(
            before: ["Ve cerrando lo que tengas a medias.", "Deja listo lo pendiente para ir sin apuro."],
            beforeWarm: ["Se viene un buen rato.", "Estos ratos son los que después se recuerdan."],
            now: ["Si algo cambió, dímelo y lo muevo."],
            nowWarm: ["Este rato no se repite: disfrútalo.", "Lo demás puede esperar.", "Un abrazo grande y a disfrutar.", "Que no falten las risas.", "Que lo pasen muy bien."])
        case .pickup: return Bank(
            before: ["Avisa a qué hora pasas.", "Confirma dónde se encuentran.", "Mira el tráfico antes de salir.", "Sal con unos minutos de sobra."],
            beforeWarm: ["Con margen, nadie espera de más.", "Qué bueno que puedas ir tú."],
            now: ["Avisa que ya vas en camino.", "Escribe cuando estés por llegar.", "Confirma el punto de encuentro."],
            nowWarm: ["Verte llegar alegra a cualquiera.", "El camino también es para conversar.", "Que el viaje sea corto y con buena música.",
                      "Se agradece que vayas tú."])
        case .dropOff: return Bank(
            before: ["Revisa que no falte nada antes de salir.", "Mira el tráfico antes de salir.", "Sal con unos minutos de sobra."],
            beforeWarm: ["Con margen, nadie va corriendo.", "Qué bueno que puedas ir tú."],
            now: ["Avisa que ya van en camino.", "Revisa que no se quede nada en el camino."],
            nowWarm: ["El camino también es para conversar.", "Una despedida con abrazo cambia el día.", "Que el viaje sea corto y con buena música.",
                      "Se agradece que vayas tú."])
        case .catchUp: return Bank(
            before: ["Confirma la hora y el lugar.", "Mira cuánto demora llegar.", "Avisa si vas con alguien más."],
            beforeWarm: ["Qué buen plan.", "Siempre hace bien juntarse.", "Se viene buena conversación."],
            now: ["Avisa que ya vas en camino.", "Dejen fijada la próxima."],
            nowWarm: ["Que lo pasen muy bien.", "Disfruta la conversación.", "Que no falten las risas.", "Pónganse al día sin apuro."])
        case .drinks: return Bank(
            before: ["Deja resuelta la vuelta a casa.", "Confirma la hora y el lugar."],
            beforeWarm: ["Qué buen plan.", "Te toca pasarlo bien."],
            now: ["Avisa si vas con unos minutos de retraso.", "Avisa cuando llegues a casa."],
            nowWarm: ["Que lo pasen muy bien.", "Que no falten las risas.", "Disfruta la conversación."])
        case .date: return Bank(
            before: ["Confirma la hora y el lugar.", "Revisa si hay que reservar.", "Sal con margen para no llegar corriendo."],
            beforeWarm: ["Se viene un buen rato.", "Qué bien hace un rato así."],
            now: ["Avisa si vas con unos minutos de retraso."],
            nowWarm: ["Este rato es de ustedes: disfrútenlo.", "Que lo pasen muy bien.", "Ojalá se rían mucho.", "Disfruta la conversación."])
        case .mealOut: return Bank(
            before: ["Confirma la hora y cuántos van.", "Revisa si hay que reservar.", "Pregunta si hace falta llevar algo.", "Mira cuánto demora llegar."],
            beforeWarm: ["Llega con hambre.", "Qué buen plan."],
            now: ["Avisa si vas con unos minutos de retraso."],
            nowWarm: ["Buen provecho.", "Disfruta la mesa y la conversación.", "Que lo pasen muy bien.", "Guarda espacio para el postre."])
        case .birthday: return Bank(
            before: ["Ten listo el regalo.", "Pregunta si hace falta llevar algo.", "Confirma la hora y el lugar."],
            beforeWarm: ["Un saludo tuyo le va a alegrar el día.", "Se viene una buena celebración."],
            now: ["Saluda antes de que termine el día.", "Que no falte la foto del grupo."],
            nowWarm: ["Un abrazo grande y a celebrar.", "Un saludo tuyo le va a alegrar el día.", "Que lo pasen muy bien.", "Canten fuerte."])
        case .myBirthday: return Bank(
            before: ["Decide qué te gustaría hacer ese día.", "Confirma quiénes van."],
            beforeWarm: ["Se viene tu día.", "Esta vez te toca que te celebren."],
            now: ["Deja que hoy otros se encarguen.", "Que no falte la foto del grupo."],
            nowWarm: ["Que sea un gran día.", "Hoy te toca que te celebren.", "Pide un deseo.", "Date un gusto: es tu día."])
        case .party: return Bank(
            before: ["Deja resuelta la vuelta a casa.", "Confirma la hora y el lugar.", "Carga el teléfono antes de salir."],
            beforeWarm: ["Se viene una buena celebración.", "Te toca pasarlo bien."],
            now: ["Que no falte la foto del grupo.", "Avisa cuando llegues a casa."],
            nowWarm: ["A celebrar.", "Baila aunque sea una.", "Que lo pasen muy bien.", "Que no falten las risas."])
        case .graduation: return Bank(
            before: ["Llega con tiempo para encontrar lugar.", "Carga el teléfono para las fotos.", "Revisa cuántas personas pueden entrar."],
            beforeWarm: ["Se viene un gran día."],
            now: ["Que no falte la foto del grupo.", "Reparte abrazos."],
            nowWarm: ["Costó y llegó: a celebrar.", "Disfruta cada minuto.", "Un abrazo grande y a celebrar."])
        case .lovedCall: return Bank(
            before: ["Si a esa hora no puedes, dime y lo muevo."],
            beforeWarm: ["Una llamada tuya alegra el día.", "Llamar solo para saludar también vale."],
            now: ["Si no contesta, dime y te lo recuerdo más tarde."],
            nowWarm: ["Escucharte siempre alegra.", "Una llamada vale más que diez mensajes.", "Un rato y le alegras el día.", "Llamar solo para saludar también vale.",
                      "Que no falte el abrazo al despedirse."])
        case .talkWith: return Bank(
            before: ["Confirma la hora y el lugar.", "Si quieres, te ayudo a ordenar lo que vas a decir."],
            beforeWarm: ["Ojalá se entiendan."],
            now: ["Si prefieres otro momento, dime y lo muevo."],
            nowWarm: ["Que salga una buena conversación.", "Ojalá salga mejor de lo que esperas."])
        case .message: return Bank(
            before: ["Si quieres, te ayudo a escribirlo."],
            beforeWarm: ["Con dos líneas basta."],
            now: ["Si quieres, te ayudo a escribirlo."],
            nowWarm: ["En un minuto queda enviado.", "No tiene que quedar perfecto: envíalo.", "Una línea tuya alegra a cualquiera."])

        case .meeting: return Bank(
            before: ["Ten a mano lo que vas a mostrar.", "Revisa qué quedó pendiente la vez pasada.", "Si quieres, te ayudo a prepararla."],
            beforeWarm: ["Te va a ir bien.", "Con dos ideas claras alcanza.", "Ojalá sea corta y sirva."],
            now: ["Al salir, dime lo que quedó pendiente y lo anoto.", "Si se alarga, dime cuánto y lo ajusto."],
            nowWarm: ["Te va a ir bien.", "Tu opinión importa.", "Confía en lo que preparaste.", "Ojalá sea corta y sirva.", "Que salga una buena conversación."])
        case .interview: return Bank(
            before: ["Mira cuánto demora llegar.", "Confirma si es en persona o por video.", "Si quieres, te hago preguntas para practicar."],
            beforeWarm: ["Sabes de lo que hablas.", "Te va a ir bien."],
            now: ["Cuando termine, cuéntame cómo te fue."],
            nowWarm: ["Te va a ir bien.", "Muéstrate como eres: con eso alcanza.", "Confía en lo que preparaste.", "Mucho éxito."])
        case .call: return Bank(
            before: ["Ten a mano los datos que te puedan pedir.", "Si a esa hora no puedes, dime y lo muevo."],
            beforeWarm: ["Unos minutos y queda conversado."],
            now: ["Si no contestan, dime y te lo recuerdo más tarde.", "Lo que acuerden, dímelo y lo anoto."],
            nowWarm: ["Unos minutos y queda conversado.", "Marca ahora y queda resuelto.", "Hablando se arregla más rápido."])
        case .video: return Bank(
            before: ["Ten el enlace abierto.", "Prueba el micrófono y la cámara antes."],
            beforeWarm: ["Con dos minutos de margen entras sin apuro.", "Te va a ir bien."],
            now: ["Lo que quede acordado, dímelo y lo anoto.", "Si se alarga, dime cuánto y lo ajusto."],
            nowWarm: ["Te va a ir bien.", "Ojalá hoy no falle la conexión.", "Ojalá sea corta y sirva."])
        case .present: return Bank(
            before: ["Prueba que tus archivos abran bien.", "Ten una copia por si algo falla."],
            beforeWarm: ["Conoces tu tema.", "Te va a ir bien."],
            now: ["Cuando termines, cuéntame cómo te fue."],
            nowWarm: ["Te va a ir bien.", "Confía en lo que preparaste.", "Es tu momento: disfrútalo.", "Mucho éxito."])
        case .work: return Bank(
            before: ["Si te falta un dato, pídemelo y lo busco.", "Si algo cambió, dímelo y lo muevo."],
            beforeWarm: ["Algo rico para tomar y a lo tuyo.", "Que te rinda el rato."],
            now: ["Si te falta un dato, pídemelo y lo busco.", "Si necesitas más tiempo, dime cuánto y lo alargo."],
            nowWarm: ["Lo que avances hoy ya suma.", "De a poco también se termina.", "Que te rinda el rato.", "Que fluya."])
        case .shift: return Bank(
            before: ["Revisa que lleves todo antes de salir.", "Mira cuánto demora el camino.", "Sal con un poco de margen."],
            beforeWarm: ["Que te rinda la jornada.", "Ojalá se pase rápido."],
            now: ["Lo que quede para después, dímelo y lo anoto."],
            nowWarm: ["Que sea una buena jornada.", "Que se pase rápido.", "Que te rinda la jornada."])
        case .send: return Bank(
            before: ["Revisa que vaya el archivo adjunto.", "Confirma a quién va dirigido."],
            beforeWarm: ["Se envía y se olvida."],
            now: ["Revisa el adjunto antes de enviar.", "Si quieres, te ayudo a escribirlo."],
            nowWarm: ["No tiene que quedar perfecto: envíalo.", "En cinco minutos queda enviado.", "Envíalo y olvídate."])
        case .paperwork: return Bank(
            before: ["Lleva tu documento de identidad.", "Revisa hasta qué hora atienden.", "Si quieres, averiguo qué papeles piden."],
            beforeWarm: ["Mejor ahora que a última hora.", "Ojalá te toque poca fila."],
            now: ["Guarda el comprobante.", "Si te dan un plazo, dímelo y lo anoto."],
            nowWarm: ["Hoy te lo quitas de encima.", "Con paciencia, sale.", "Después de esto, un pendiente menos."])
        case .review: return Bank(
            before: ["Ten a mano la última versión."],
            beforeWarm: ["Con la cabeza fresca se ve todo."],
            now: ["Lo que haya que cambiar, dímelo y lo anoto."],
            nowWarm: ["Una mirada atenta y queda.", "Un pendiente menos en la cabeza."])

        case .study: return Bank(
            before: ["Ten a mano tus apuntes.", "Dime qué tema te toca y te hago preguntas."],
            beforeWarm: ["Algo rico para tomar y a estudiar.", "Un rato bien hecho vale por tres."],
            now: ["Si algo no te queda claro, pregúntame.", "Dime qué tema repasas y te hago preguntas.", "Si necesitas más tiempo, dime cuánto y lo alargo."],
            nowWarm: ["Paso a paso.", "Lo que avances hoy lo agradeces mañana.", "Tú puedes con esto.", "Que te rinda el rato."])
        case .exam: return Bank(
            before: ["Revisa la sala y la hora.", "Lleva lo que te permitan usar."],
            beforeWarm: ["Lo que estudiaste está ahí.", "Te va a ir bien."],
            now: ["Cuando termine, cuéntame cómo te fue."],
            nowWarm: ["Te va a ir bien.", "Confía en lo que estudiaste.", "Mucho éxito."])
        case .lesson: return Bank(
            before: ["Revisa si había algo que entregar."],
            beforeWarm: ["Siempre queda algo que sirve.", "Ojalá hoy todo quede claro."],
            now: ["Si te dan tarea, dímela y la anoto.", "Si algo no queda claro, después pregúntame."],
            nowWarm: ["Que te sirva.", "Cada clase suma.", "Disfruta aprender algo nuevo."])
        case .language: return Bank(
            before: ["Si quieres, practicamos unas frases antes."],
            beforeWarm: ["Ojalá salga una buena conversación."],
            now: ["Si te dan tarea, dímela y la anoto.", "Si quieres practicar más, escríbeme en ese idioma."],
            nowWarm: ["Cada día entiendes un poco más.", "Equivocarse también es avanzar.", "Que te sirva."])
        case .listen: return Bank(
            before: ["Entra unos minutos antes."],
            beforeWarm: ["Ojalá salgas con una buena idea."],
            nowWarm: ["Que te sirva.", "Disfruta aprender algo nuevo.", "Ojalá salgas con una buena idea."])
        case .reading: return Bank(
            before: ["Ten el libro a mano."],
            beforeWarm: ["Qué bien viene leer un rato."],
            nowWarm: ["Un rincón cómodo y a leer.", "Que te atrape.", "Disfruta la lectura."])
        case .handIn: return Bank(
            before: ["Revisa que esté completo antes de entregar.", "Mira hasta qué hora se puede.", "Guarda una copia."],
            beforeWarm: ["Entregado y a descansar."],
            now: ["Confirma que lo recibieron.", "Guarda una copia."],
            nowWarm: ["Entrégalo y suéltalo.", "Ya queda poco."])
        case .practice: return Bank(
            before: ["Ten a mano lo que vas a practicar."],
            beforeWarm: ["Te toca un rato para ti.", "Que lo disfrutes."],
            now: ["Si quieres repetirlo otro día, dime y lo agendo."],
            nowWarm: ["Disfruta el rato.", "Que salga como te gusta."])

        case .match: return Bank(
            before: ["Confirma cuántos van.", "Confirma la cancha y la hora.", "Mira cuánto demora llegar."],
            beforeWarm: ["Ojalá sea un partidazo.", "Hoy se juega.", "Se viene un buen rato."],
            now: ["Avisa si vas con unos minutos de retraso.", "Cuando termine, cuéntame cómo salió."],
            nowWarm: ["Gane quien gane, disfrútalo.", "A disfrutar el partido.", "Que no falten las risas.", "Ojalá sea un partidazo.", "Juega con ganas."])
        case .watchMatch: return Bank(
            before: ["Confirma a qué hora empieza."],
            beforeWarm: ["Ojalá sea un partidazo.", "Algo rico para picar y a alentar."],
            now: ["Cuando termine, cuéntame cómo salió."],
            nowWarm: ["Que gane tu equipo.", "A alentar.", "Disfruta el partido."])
        case .gym: return Bank(
            before: ["Deja lista tu música.", "Si a esa hora no puedes, dime y te busco otra."],
            beforeWarm: ["Ve preparando tus cosas.", "Ojalá te acompañe el clima."],
            now: ["A moverte.", "Si hoy no alcanzas, dime y te busco otra hora."],
            nowWarm: ["Hoy también cuenta.", "Con que vayas, ya ganaste.", "Tu cuerpo te lo va a agradecer.", "Hazlo a tu ritmo.", "Disfruta moverte."])
        case .run: return Bank(
            before: ["Mira el pronóstico antes de salir.", "Si a esa hora no puedes, dime y te busco otra."],
            beforeWarm: ["Un rato de aire cambia el día."],
            now: ["Si hoy no alcanzas, dime y te busco otra hora."],
            nowWarm: ["No importa el tiempo: importa salir.", "Cada paso cuenta.", "Disfruta el aire.", "A tu ritmo."])
        case .walk: return Bank(
            before: ["Mira el pronóstico antes de salir."],
            beforeWarm: ["Caminar un rato despeja la cabeza."],
            now: ["Si hoy no alcanzas, dime y te busco otra hora."],
            nowWarm: ["Que sea un buen paseo.", "Camina a tu ritmo.", "Disfruta el aire."])
        case .bike: return Bank(
            before: ["Mira el pronóstico antes de salir.", "Revisa el aire de las ruedas."],
            beforeWarm: ["Un rato pedaleando despeja la cabeza."],
            now: ["Si hoy no alcanzas, dime y te busco otra hora."],
            nowWarm: ["Pedalea a tu ritmo.", "Disfruta el camino.", "Disfruta el aire."])
        // En un cerro sin señal, estas sí cambian algo.
        case .hike: return Bank(
            before: ["Mira el pronóstico antes de subir.", "Cuéntale a alguien qué ruta harás.", "Descarga el mapa: arriba puede no haber señal."],
            beforeWarm: ["Allá arriba todo se ve distinto."],
            now: ["Guarda batería para la vuelta.", "Calcula volver con luz de día."],
            nowWarm: ["Disfruta la vista.", "Sin prisa: el camino también es parte."])
        case .swim: return Bank(
            before: ["Revisa el horario de la piscina."],
            beforeWarm: ["Ojalá te toque una pista libre."],
            now: ["Si hoy no alcanzas, dime y te busco otra hora."],
            nowWarm: ["Disfruta el agua.", "Después se descansa mejor.", "A tu ritmo."])
        case .yoga: return Bank(
            before: ["Si a esa hora no puedes, dime y te busco otra."],
            beforeWarm: ["Un rato para bajar el ritmo."],
            now: ["Si hoy no alcanzas, dime y te busco otra hora."],
            nowWarm: ["Este rato es para ti.", "A tu ritmo."])
        case .sport: return Bank(
            before: ["Revisa que lleves todo el equipo.", "Confirma la hora y el lugar."],
            beforeWarm: ["Qué buen plan.", "Se viene un buen rato."],
            now: ["Cuando termines, cuéntame cómo te fue."],
            nowWarm: ["Que te diviertas.", "Hoy también cuenta.", "Disfruta moverte."])

        case .doctor: return Bank(
            before: ["Lleva los exámenes anteriores.", "Revisa si hay que ir en ayunas.", "Ten a mano tu documento."],
            beforeWarm: ["Cuidarte también es parte del día.", "Llega unos minutos antes y sin apuro."],
            now: ["Si hay que volver, dime cuándo y lo agendo."],
            nowWarm: ["Que salga todo bien.", "Qué bueno que te ocupes de esto."])
        case .dentist: return Bank(
            before: ["Mira cuánto demora llegar.", "Llega unos minutos antes."],
            beforeWarm: ["Es un rato y pasa rápido."],
            now: ["Si hay que volver, dime cuándo y lo agendo."],
            nowWarm: ["Es un rato y pasa rápido.", "Que salga todo bien."])
        case .vaccine: return Bank(
            before: ["Lleva el carné de vacunas.", "Revisa hasta qué hora atienden."],
            beforeWarm: ["Un pinchazo y listo."],
            now: ["Si hay otra dosis, dime cuándo y lo agendo."],
            nowWarm: ["Un segundo y listo.", "Un pinchazo y listo."])
        case .therapy: return Bank(
            before: ["Llega con unos minutos de sobra."],
            beforeWarm: ["Qué bueno que te des este espacio."],
            now: ["Si algo cambió, dímelo y lo muevo."],
            nowWarm: ["Este espacio es tuyo.", "Ve a tu ritmo.", "No hay respuestas correctas."])
        case .vet: return Bank(
            before: ["Lleva su carné de vacunas.", "Llega unos minutos antes."],
            beforeWarm: ["Que salga todo bien."],
            now: ["Si hay que volver, dime cuándo y lo agendo."],
            nowWarm: ["Que salga todo bien.", "Después, un premio."])
        case .medicine: return Bank(
            before: ["Mira si va con comida.", "Revisa cuántas dosis te quedan."],
            beforeWarm: ["Te lo digo antes para que lo tengas presente."],
            now: ["Hazlo ahora que lo tienes presente.", "Si ya lo hiciste, no repitas la dosis.", "Revisa para cuántos días te queda."],
            nowWarm: ["Un segundo y listo.", "Cuidarte también es esto.", "Que no se te pase."])
        case .water: return Bank(
            beforeWarm: ["Llena la botella y queda lista."],
            now: ["Llena la botella de una vez."],
            nowWarm: ["Un vaso y sigues.", "Tu cabeza también lo agradece.", "Salud."])

        case .arrange: return Bank(
            before: ["Ten a mano los datos que te puedan pedir.", "Revisa hasta qué hora atienden."],
            beforeWarm: ["Es algo corto y queda resuelto."],
            now: ["Apenas tengas el día y la hora, dímelo y lo agendo.", "Si no contestan, dime y te lo recuerdo más tarde."],
            nowWarm: ["Dos minutos y te lo quitas de encima.", "Mejor ahora que a última hora.", "Un pendiente menos en la cabeza."])
        case .buy: return Bank(
            before: ["Mira si lo tienen antes de ir.", "Si falta algo más, dímelo y lo anoto."],
            beforeWarm: ["Un solo viaje y queda listo."],
            now: ["Si falta algo más, dímelo y lo anoto."],
            nowWarm: ["Un rato y queda resuelto.", "Cómpralo y sácalo de la cabeza.", "Un pendiente menos en la cabeza."])
        case .shopping: return Bank(
            before: ["Dime qué falta y te armo la lista.", "Lleva bolsas."],
            beforeWarm: ["Con lista es la mitad del tiempo."],
            now: ["Si falta algo, dímelo y lo anoto."],
            nowWarm: ["Date un gusto pequeño también.", "Que no se te olvide lo tuyo.", "Ojalá te toque la fila corta."])
        case .gift: return Bank(
            before: ["Mira si alcanza a llegar a tiempo.", "Si no sabes qué regalar, te propongo ideas."],
            beforeWarm: ["Se nota cuando se elige con cariño."],
            now: ["Si no sabes qué regalar, te propongo ideas."],
            nowWarm: ["Se nota cuando se elige con cariño.", "Le va a gustar."])
        case .pay: return Bank(
            before: ["Ten a mano los datos de la cuenta.", "Mira hasta qué hora se puede."],
            beforeWarm: ["Se paga y se olvida."],
            now: ["Guarda el comprobante.", "Si falta otra cuenta, dímela y la anoto."],
            nowWarm: ["En dos minutos queda listo.", "Una cuenta menos en la cabeza."])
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
            before: ["Confirma la hora con quien ayuda.", "Dime qué falta y te armo la lista."],
            beforeWarm: ["De a una caja también se avanza."],
            now: ["Saca fotos antes de entregar las llaves."],
            nowWarm: ["Que el lugar nuevo te reciba bien.", "De a una caja también se avanza."])
        case .repair: return Bank(
            before: ["Si viene alguien, confirma la hora."],
            beforeWarm: ["Ojalá hoy quede funcionando."],
            now: ["Si falta un repuesto, dímelo y lo anoto."],
            nowWarm: ["Con paciencia, sale.", "Ojalá quede como nuevo."])
        case .cleaning: return Bank(
            beforeWarm: ["Que quede como te gusta."],
            nowWarm: ["Con poco ya cambia el lugar.", "Después se disfruta.", "Un rato y queda listo."])
        case .chore: return Bank(
            beforeWarm: ["Un rato y queda listo."],
            now: ["Hazlo de una vez y no vuelvas a pensarlo."],
            nowWarm: ["Un rato y queda listo.", "Un pendiente menos en la casa."])
        case .laundry: return Bank(
            beforeWarm: ["Ropa limpia, un pendiente menos."],
            now: ["Dime cuánto demora y te aviso cuando esté lista."],
            nowWarm: ["Ropa limpia, un pendiente menos."])
        case .trash: return Bank(
            beforeWarm: ["Un minuto y listo."],
            now: ["Saca también el reciclaje."],
            nowWarm: ["Mejor ahora que cuando pase el camión.", "Un minuto y te olvidas."])
        case .plants: return Bank(
            beforeWarm: ["Tus plantas ya te esperan."],
            nowWarm: ["Tus plantas te lo agradecen.", "Un rato verde y listo."])
        case .pet: return Bank(
            before: ["Revisa que quede alimento."],
            beforeWarm: ["Seguro ya te está mirando."],
            now: ["Si queda poco alimento, dímelo y lo anoto."],
            nowWarm: ["Te lo agradece a su manera.", "Un rato juntos les hace bien."])
        case .baby: return Bank(
            before: ["Revisa que el bolso esté completo.", "Ten los documentos a mano."],
            beforeWarm: ["Lo haces bien."],
            now: ["Tómate tu tiempo."],
            nowWarm: ["Lo estás haciendo bien.", "Disfruta el momento: crecen rápido."])
        case .cooking: return Bank(
            before: ["Revisa que tengas todos los ingredientes.", "Saca lo que haya que descongelar."],
            beforeWarm: ["Pon música y a cocinar."],
            now: ["Si te falta un ingrediente, te digo con qué cambiarlo."],
            nowWarm: ["Que quede delicioso.", "Pon música y a cocinar.", "Buen provecho."])
        case .prepare: return Bank(
            before: ["Dime qué falta y te armo la lista."],
            beforeWarm: ["Hoy lo dejas listo y después lo agradeces."],
            now: ["Dime qué falta y te armo la lista."],
            nowWarm: ["Con esto resuelto, lo demás es fácil.", "Sin apuro."])

        case .flight: return Bank(
            before: ["Lleva el documento y la tarjeta de embarque.", "Haz el check-in antes de salir.", "Revisa el peso del equipaje.", "Mira si cambió la puerta o la hora.",
                     "Sal con más margen del que crees."],
            beforeWarm: ["Documento, teléfono y cargador: lo demás se resuelve.", "Se viene un buen viaje."],
            now: ["Revisa la puerta de embarque.", "Avisa cuando aterrices."],
            nowWarm: ["Buen viaje.", "Que tengas un vuelo tranquilo."])
        case .trip: return Bank(
            before: ["Revisa que no quede nada enchufado.", "Mira el pronóstico del destino."],
            beforeWarm: ["Se viene un buen viaje."],
            now: ["Una última mirada antes de cerrar la puerta.", "Ten a mano documentos y reservas.", "Avisa cuando llegues."],
            nowWarm: ["Buen viaje.", "Disfruta el camino también.", "Desconéctate un poco."])
        case .luggage: return Bank(
            before: ["Mira el pronóstico del destino.", "Dime a dónde vas y te armo la lista."],
            beforeWarm: ["Mejor ahora que a última hora."],
            now: ["Documentos y cargadores primero.", "Dime a dónde vas y te armo la lista."],
            nowWarm: ["Lo que falte se compra allá.", "Ya empieza el viaje."])
        case .hotel: return Bank(
            before: ["Ten la reserva a mano.", "Pregunta a qué hora se entra y se sale."],
            beforeWarm: ["Que todo salga sin vueltas."],
            now: ["Ten tu documento y la reserva a mano.", "Revisa cajones y enchufes antes de irte."],
            nowWarm: ["Que todo salga sin vueltas.", "Buen viaje."])
        case .transit: return Bank(
            before: ["Ten el pasaje a mano.", "Mira si hay retrasos.", "Llega unos minutos antes."],
            beforeWarm: ["Con buena música el viaje pasa volando."],
            now: ["Que no se te quede nada en el asiento.", "Avisa cuando vayas llegando."],
            nowWarm: ["Buen viaje.", "Que el viaje sea corto y con buena música."])
        case .car: return Bank(
            before: ["Ten los documentos del vehículo a mano.", "Mira el tráfico antes de salir."],
            beforeWarm: ["Con margen se maneja mejor."],
            now: ["Si te dan una fecha, dímela y la anoto."],
            nowWarm: ["Maneja sin apuro.", "Buen viaje."])
        case .fuel: return Bank(
            before: ["Mira qué estación te queda de camino."],
            beforeWarm: ["Un tanque lleno, una cosa menos."],
            now: ["Revisa también el aire de las ruedas."],
            nowWarm: ["Así no te quedas a mitad de camino.", "Un tanque lleno, una cosa menos."])
        case .outdoors: return Bank(
            before: ["Mira el pronóstico antes de salir."],
            beforeWarm: ["Qué buen plan.", "Se viene un buen rato."],
            nowWarm: ["Disfruta el paisaje.", "Desconéctate un rato.", "Que descanses de verdad."])

        case .show: return Bank(
            before: ["Ten las entradas a mano.", "Llega con tiempo para encontrar buen lugar.", "Revisa la hora de la función."],
            beforeWarm: ["Qué buen plan."],
            now: ["Ten las entradas a mano."],
            nowWarm: ["Disfruta la función.", "Que valga la pena cada minuto.", "Que lo disfrutes."])
        case .concert: return Bank(
            before: ["Ten las entradas a mano.", "Carga el teléfono antes de salir.", "Acuerden dónde encontrarse, por si se separan."],
            beforeWarm: ["Ve calentando la voz."],
            now: ["Ten las entradas a mano.", "Deja resuelta la vuelta a casa."],
            nowWarm: ["Canta fuerte.", "Disfrútalo: se pasa volando."])
        case .museum: return Bank(
            before: ["Revisa el horario y si hay que reservar."],
            beforeWarm: ["Qué buen plan."],
            now: ["Ten las entradas a mano."],
            nowWarm: ["Déjate sorprender.", "Disfruta el recorrido."])
        case .screen: return Bank(
            before: ["Si no sabes qué ver, te propongo algo."],
            beforeWarm: ["Te toca un rato para ti."],
            now: ["Si no sabes qué ver, te propongo algo."],
            nowWarm: ["Que la disfrutes.", "Una manta, algo rico y a disfrutar."])
        case .game: return Bank(
            beforeWarm: ["Te toca un rato para ti."],
            nowWarm: ["Que te diviertas.", "Que ganes la última.", "Te toca un rato para ti."])
        case .photo: return Bank(
            before: ["Carga la batería y libera espacio."],
            beforeWarm: ["Ojalá salga una para enmarcar."],
            nowWarm: ["Ojalá salga una para enmarcar.", "Disfruta también sin la cámara."])
        case .record: return Bank(
            before: ["Carga la batería y libera espacio."],
            beforeWarm: ["Con un par de notas, lo demás sale solo."],
            nowWarm: ["Que fluya.", "Ojalá salga a la primera."])
        case .paint: return Bank(
            before: ["Ten todo a mano antes de empezar."],
            beforeWarm: ["Que lo disfrutes."],
            nowWarm: ["Que fluya.", "Disfruta el proceso.", "No tiene que quedar perfecto."])
        case .writing: return Bank(
            before: ["Si te trabas, te ayudo a empezar."],
            beforeWarm: ["Un párrafo ya es empezar."],
            now: ["Si te trabas, te ayudo a seguir."],
            nowWarm: ["Que fluya.", "No tiene que quedar perfecto."])
        case .haircut: return Bank(
            before: ["Confirma la hora.", "Llega unos minutos antes."],
            beforeWarm: ["Te toca un rato para ti."],
            nowWarm: ["Date el gusto.", "Relájate un rato.", "Que quede como quieres."])
        case .grooming: return Bank(
            before: ["Confirma la hora.", "Llega unos minutos antes."],
            beforeWarm: ["Te toca un rato para ti."],
            nowWarm: ["Date el gusto.", "Relájate un rato.", "Te toca un rato para ti."])

        case .meal: return Bank(
            before: ["Ve cerrando lo que estás haciendo.", "Si no sabes qué comer, te propongo algo."],
            beforeWarm: ["Ya te toca parar un rato."],
            now: ["Si se te corrió la hora, dime y lo muevo."],
            nowWarm: ["Buen provecho.", "Come sin apuro.", "Que lo disfrutes.", "Te lo ganaste."])
        case .rest: return Bank(
            before: ["Ve cerrando lo que estás haciendo."],
            beforeWarm: ["Te lo ganaste.", "Ya te toca parar un rato."],
            now: ["Te toca parar."],
            nowWarm: ["Suelta todo un rato.", "Descansar también es avanzar.", "Sin culpa: este rato es tuyo.", "Lo demás puede esperar."])
        case .meditate: return Bank(
            beforeWarm: ["Un rato para bajar el ritmo."],
            nowWarm: ["Este rato es para ti.", "Lo demás espera."])
        case .shower: return Bank(
            before: ["Ve cerrando lo que estás haciendo."],
            beforeWarm: ["Te toca un rato para ti."],
            nowWarm: ["Unos minutos solo para ti.", "Sin apuro."])
        case .nap: return Bank(
            before: ["Ve cerrando lo que estás haciendo."],
            beforeWarm: ["Te lo ganaste."],
            now: ["Dime a qué hora y te despierto."],
            nowWarm: ["Que descanses.", "Sin culpa: este rato es tuyo."])
        case .sleep: return Bank(
            before: ["Si mañana madrugas, dime y pongo la alarma."],
            beforeWarm: ["Mañana lo vas a agradecer.", "Ya te toca descansar."],
            now: ["Lo que quede, queda para mañana."],
            nowWarm: ["Que descanses.", "Suelta el día.", "Hoy ya hiciste lo suficiente."])
        // A quien duerme se le dice la hora y nada más.
        case .wake: return Bank()

        case .faith: return Bank(
            before: ["Revisa el horario antes de salir.", "Llega unos minutos antes."],
            beforeWarm: ["Un momento de calma en el día."],
            now: ["Date ese rato completo."],
            nowWarm: ["Que te haga bien.", "Que sea un buen momento."])
        case .farewell: return Bank(
            before: ["Confirma la hora y el lugar.", "Sal con tiempo."],
            beforeWarm: ["Tu presencia acompaña."],
            now: ["No hace falta decir mucho.", "Tu presencia acompaña más que las palabras."],
            nowWarm: ["Un abrazo dice más que cualquier frase.", "Tómate el tiempo que necesites."])

        case .focus: return Bank(
            before: ["Si algo cambió, dímelo y lo muevo."],
            beforeWarm: ["Ve cerrando lo que tengas abierto.", "Este rato es tuyo."],
            now: ["Si necesitas más tiempo, dime cuánto y lo alargo."],
            nowWarm: ["Este rato es para ti.", "Lo demás puede esperar.", "Con empezar ya tienes la mitad.", "Dale diez minutos y te enganchas."])
        case .personal: return Bank(
            before: ["Revisa que no te falte nada.", "Si hay que salir, mira cuánto demora el camino.", "Ve cerrando lo que tengas a medias.", "Si algo cambió, dímelo y lo muevo."],
            beforeWarm: ["Con un poco de margen todo sale mejor.", "Queda un rato para terminar lo que haces.", "Ve soltando lo demás.", "Ojalá te vaya muy bien."],
            now: ["Si algo cambió, dímelo y lo muevo.", "Deja lo demás para después.", "Ahora le toca a esto."],
            nowWarm: ["Que te vaya bien.", "Lo demás puede esperar.", "Que salga todo bien.", "Aquí estoy si necesitas mover algo.",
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
        case (.study, true): return ["Nada de cinco minutos más. A estudiar.", "Teléfono lejos hasta terminar.", "Hoy se estudia. Sin rodeos."]
        case (.learning, false): return ["Llega con todo preparado.", "Nada de última hora."]
        case (.learning, true): return ["Atención completa.", "Exígete un poco más que la última vez."]
        case (.body, false): return ["Ropa lista. Hoy no se falta.", "Nada de dejarlo para mañana."]
        case (.body, true): return ["Sin excusas. A entrenar.", "Hoy no se negocia.", "Un poco más que la última vez."]
        case (.health, false): return ["Esta hora no se mueve.", "No lo dejes para otro día."]
        case (.health, true): return ["Ve, aunque no tengas ganas.", "No la muevas otra vez."]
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
        case (.talks, false): return ["Entra con el punto decisivo ya pensado.", "Sal con margen: llegar bien cambia todo."]
        case (.talks, true): return ["Lo que quede decidido, dímelo y lo anoto.", "Si sale algo para después, dímelo y le pongo fecha."]
        case (.desk, false): return ["Este rato ya está reservado: lo demás espera.", "Si te queda corto, dime cuánto más y lo alargo."]
        case (.desk, true): return ["Protege este rato: vale más que el resto.", "Si no alcanzas a terminar, dime y te busco otro rato."]
        case (.study, false): return ["Este rato ya está reservado: lo demás espera.", "Si te queda corto, dime cuánto más y lo alargo."]
        case (.study, true): return ["Protege este rato: vale más que el resto.", "Al terminar, dime qué faltó y te busco hora."]
        case (.learning, false): return ["Sal con margen: llegar bien cambia todo.", "Deja resuelto lo que venga después."]
        case (.learning, true): return ["Protege este rato: vale más que el resto.", "Si queda algo para después, dímelo y le pongo fecha."]
        case (.body, false): return ["Deja el equipo a mano y sales sin vueltas.", "Protege este rato: sostiene lo demás."]
        case (.body, true): return ["Este rato sostiene el resto de la semana.", "Si hoy no alcanzas, dime y te busco otra hora."]
        case (.health, false): return ["Llega con tus preguntas anotadas.", "Sal con margen: llegar bien cambia todo."]
        case (.health, true): return ["Si hay que volver, dime cuándo y lo agendo.", "Si te dan indicaciones, dímelas y las anoto."]
        case (.errand, false): return ["Prepara lo necesario para resolverlo de una vez.", "Júntalo con otro pendiente y ganas tiempo."]
        case (.errand, true): return ["Hazlo ahora y sácalo de tu lista.", "Si ahora no puedes, dime y le busco hora."]
        case (.trip, false): return ["Suma media hora por si algo se atrasa.", "Resuelve antes lo que en el camino no tiene arreglo."]
        case (.trip, true): return ["Lo importante, siempre contigo.", "Si se atrasa, dime cuánto y lo ajusto."]
        case (.leisure, false): return ["Cierra antes lo pendiente y disfruta de verdad.", "Deja resuelto lo que venga después."]
        case (.leisure, true): return ["Desconectarte ahora te rinde después.", "Lo que disfrutas también sostiene la semana."]
        case (.pause, false): return ["Este rato también está en el plan.", "Lo que quede pendiente, dímelo y lo anoto."]
        case (.pause, true): return ["Descansar ahora te rinde después.", "Este rato también está en el plan."]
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
                        ["Decide: lo haces ahora o le das otra hora.", "Si no alcanzas, dime y te busco otro rato."])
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
        "Si mañana madrugas, dime y pongo la alarma.", "Algo rico para picar y a alentar.", "Ten el libro a mano.",
        "Ve cerrando lo que tengas a medias.", "Ten el enlace abierto.", "Algo rico para tomar y a lo tuyo.", "Algo rico para tomar y a estudiar.", "Hoy se juega.",
        "Ojalá hoy quede funcionando.", "Seguro ya te está mirando.", "Pon música y a cocinar.", "Hoy lo dejas listo y después lo agradeces.",
        "Ojalá hoy todo quede claro.", "Ya te toca parar un rato.", "Ve cerrando lo que estás haciendo.", "Te lo ganaste.", "Ya te toca descansar.",
        "Ve cerrando lo que tengas abierto.", "Queda un rato para terminar lo que haces.", "Ve soltando lo demás.",
        "Apuntes listos y teléfono lejos.", "Ropa lista. Hoy no se falta.", "Que no llegue a mañana.",
        "Cierra lo que tengas a medias y sal con margen.", "Nada de dejarlo para mañana."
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
        case (.estrategica, false): own = ["Si no alcanzas, muévelo ahora y no después.", "Si se complica, dime y le pongo otra fecha.", "Que llegue a tiempo vale más que perfecto.",
                                           "Deja lo demás en pausa hasta terminar."]
        case (.estrategica, true): own = ["Decide: terminarlo ya o darle una nueva fecha.", "Dale una fecha que sí puedas cumplir.", "Si ya no importa, sácalo de tu lista."]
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
        case (.cercana, false): return ["Que tengas un buen día.", "Aquí estoy si hay que mover algo.", "Que el día te rinda.", "Ojalá te quede un rato para ti.",
                                        "Si algo cambia, dímelo y lo ordeno.", "Lo que hoy no alcance, lo movemos.", "Ojalá hoy todo fluya.", "Aquí estoy para lo que salga."]
        case (.cercana, true): return ["Un día para ir a tu ritmo.", "Buen día para algo que te guste.", "Hoy nada te apura.", "Descansar también cuenta.",
                                       "Si se te ocurre algo, dímelo y lo anoto.", "Disfruta el espacio.", "Tienes todo el día para ti."]
        case (.estrategica, false): return ["Elige lo que no puede quedar para mañana.", "Protege una hora para lo importante.", "Si algo no cabe, dime y lo paso a otro día.",
                                            "Decide ahora qué puede esperar.", "Deja un margen entre una cosa y otra.", "Termina el día con algo cerrado."]
        case (.estrategica, true): return ["Buen día para adelantar lo que venías postergando.", "Elige una sola cosa y hazla bien.", "Buen día para pensar la semana.",
                                           "Avanza en algo importante que no sea urgente.", "Descansar hoy te rinde mañana."]
        case (.exigente, false): return ["Nada se hace solo: empieza.", "Cumple con lo primero y lo demás se ordena.", "Hoy se termina lo que se empieza.",
                                         "Nada de dejarlo para la noche.", "Que mañana no tengas que arrastrar nada."]
        case (.exigente, true): return ["Día libre no es día perdido.", "Aprovecha: saca eso que llevas semanas evitando.",
                                        "Nadie te apura: apúrate tú.", "Descansa en serio o avanza en serio. A medias, no."]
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
    private static let homework: Set<String> = ["tarea", "tareas", "guia", "guias", "ensayo", "ensayos", "ejercicios", "cuestionario"]
    static let subjects: Set<String> = [
        "historia", "lenguaje", "matematicas", "matematica", "ciencias", "biologia", "quimica", "fisica", "filosofia", "geografia", "literatura", "economia", "derecho", "estadistica",
        "contabilidad", "algebra", "calculo", "ingles", "frances", "aleman", "arte", "artes", "musica", "religion", "tecnologia", "grupal", "colegio", "universidad", "liceo",
    ]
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
        // «Tomar hora con el dentista» y «buscar una hora para el corte» es dejar la cita hecha, no ir.
        if ["tomar", "buscar", "conseguir", "obtener", "ver"].contains(verb), let next = rest.words.first(where: { !["una", "otra", "mi", "la"].contains($0) }), ["hora", "cita"].contains(next),
           !rest.has(["sol", "libre"]) { return .arrange }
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
            // La tarea y el curso se hacen; una clase o una charla se da.
            if verb == "hacer", rest.has(homework) { return .study }
            if verb == "hacer", rest.has(["curso", "cursos", "modulo", "modulos"]) { return .lesson }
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
        case .work:
            // «Trabajo de historia» se hace para una clase; «trabajo de 9 a 18» es un turno.
            if said.has(["trabajo", "trabajos"]), said.has(subjects) { return .study }
            return said.has(projects) ? .work : .shift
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
