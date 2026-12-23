import Foundation

/// De qué se trata una actividad, para dibujarla: «Reunión de equipo» son tres
/// personas, «Fútbol con los del curso» es una pelota. Sale del título, en el
/// iPhone y sin IA, así que también sirve para el calendario y sin internet.
/// Se compila en la app y en los widgets: solo Foundation.
enum ActivityArt: String, CaseIterable {
    // Gente y trabajo
    case meeting, call, video, friends, family, date, work, mail, paperwork, talk
    // Estudio
    case study, exam, lesson, reading, language, graduation
    // Deporte
    case football, basketball, tennis, volleyball, rugby, baseball, golf, hockey, ski, surf, skate
    case gym, run, walk, bike, swim, yoga, boxing, hike, dance
    // Comida y celebración
    case meal, cooking, coffee, drinks, birthday, party, gift
    // Ir y venir
    case pickup, fuel, flight, luggage, hotel, bus, train, boat, camping, beach
    // Cuerpo y salud
    case doctor, dentist, medicine, vaccine, therapy, haircut, beauty, shower, water, sleep, wake
    // Casa y trámites
    case pet, baby, shopping, pay, cleaning, laundry, trash, package, repair, plants, home
    // Ocio
    case movie, theatre, museum, concert, music, game, dice, photo, record, paint, writing, faith
    // Una despedida no se dibuja saltando.
    case farewell
    // Cuando el título no dice de qué se trata, decide el tipo de actividad.
    case focus, personal, reminder, calendar

    /// Su símbolo, de línea: el mismo en la app y en los widgets. Todos existen desde iOS 17.
    var symbol: String {
        switch self {
        case .meeting, .friends: return "person.3"
        case .call: return "phone"
        case .video: return "video"
        case .family: return "figure.2.and.child.holdinghands"
        case .date: return "heart"
        case .work: return "laptopcomputer"
        case .mail: return "envelope"
        case .paperwork: return "doc.text"
        case .talk: return "music.mic"
        case .study: return "books.vertical"
        case .exam: return "pencil.and.list.clipboard"
        case .lesson, .reading: return "book"
        case .language: return "character.bubble"
        case .graduation: return "graduationcap"
        case .football: return "soccerball"
        case .basketball: return "basketball"
        case .tennis: return "tennisball"
        case .volleyball: return "volleyball"
        case .rugby: return "football"
        case .baseball: return "baseball"
        case .golf: return "figure.golf"
        case .hockey: return "hockey.puck"
        case .ski: return "figure.skiing.downhill"
        case .surf: return "figure.surfing"
        case .skate: return "skateboard"
        case .gym: return "dumbbell"
        case .run: return "figure.run"
        case .walk: return "figure.walk"
        case .bike: return "bicycle"
        case .swim: return "figure.pool.swim"
        case .yoga: return "figure.mind.and.body"
        case .boxing: return "figure.boxing"
        case .hike: return "mountain.2"
        case .dance: return "figure.dance"
        case .meal: return "fork.knife"
        case .cooking: return "frying.pan"
        case .coffee: return "cup.and.saucer"
        case .drinks: return "wineglass"
        case .birthday: return "birthday.cake"
        case .party: return "party.popper"
        case .gift: return "gift"
        case .pickup: return "car.side"
        case .fuel: return "fuelpump"
        case .flight: return "airplane"
        case .luggage: return "suitcase.rolling"
        case .hotel: return "bed.double"
        case .bus: return "bus"
        case .train: return "tram"
        case .boat: return "ferry"
        case .camping: return "tent"
        case .beach: return "beach.umbrella"
        case .doctor: return "stethoscope"
        case .dentist: return "mouth"
        case .medicine: return "pills"
        case .vaccine: return "syringe"
        case .therapy: return "brain.head.profile"
        case .haircut: return "scissors"
        case .beauty: return "sparkles"
        case .shower: return "shower"
        case .water: return "waterbottle"
        case .sleep: return "moon.zzz"
        case .wake: return "alarm"
        case .pet: return "pawprint"
        case .baby: return "stroller"
        case .shopping: return "cart"
        case .pay: return "banknote"
        case .cleaning: return "bubbles.and.sparkles"
        case .laundry: return "washer"
        case .trash: return "trash"
        case .package: return "shippingbox"
        case .repair: return "hammer"
        case .plants: return "leaf"
        case .home: return "house"
        case .movie: return "popcorn"
        case .theatre: return "theatermasks"
        case .museum: return "building.columns"
        case .concert: return "guitars"
        case .music: return "music.note"
        case .game: return "gamecontroller"
        case .dice: return "dice"
        case .photo: return "camera"
        case .record: return "mic"
        case .paint: return "paintpalette"
        case .writing: return "pencil.line"
        case .faith: return "flame"
        case .farewell: return "camera.macro"
        case .focus: return "scope"
        case .personal: return "person"
        case .reminder: return "bell"
        case .calendar: return "calendar"
        }
    }

    /// El color que acompaña al dibujo, en claro y en oscuro. `nil`: el del tipo de actividad.
    var hue: (light: UInt32, dark: UInt32)? {
        switch self {
        case .meeting, .date, .birthday, .party, .gift, .beauty, .baby: return (0x9B526F, 0xE8ACC4)
        case .work, .mail, .paperwork, .talk, .call, .video, .pickup, .fuel, .flight, .luggage, .bus, .train, .boat, .focus: return (0x3554CC, 0xA7BBFF)
        case .study, .exam, .lesson, .reading, .language, .graduation, .movie, .theatre, .museum, .concert, .music, .game, .dice, .photo,
             .record, .paint, .writing: return (0x7653A4, 0xC6ADF0)
        case .football, .basketball, .tennis, .volleyball, .rugby, .baseball, .golf, .hockey, .ski, .surf, .skate, .gym, .run, .walk, .bike,
             .yoga, .boxing, .hike, .dance, .camping, .plants: return (0x26715B, 0x8DD9B8)
        case .meal, .cooking, .coffee, .drinks, .beach, .pet: return (0xA64B16, 0xFFB48A)
        case .doctor, .dentist, .medicine, .vaccine, .therapy, .shower, .water, .swim, .cleaning, .laundry: return (0x1B708A, 0x8ED4EA)
        case .friends, .family, .shopping, .pay, .package, .wake: return (0x875607, 0xF7C56E)
        case .haircut, .sleep, .hotel, .trash, .repair, .home, .faith, .farewell: return (0x536D7A, 0xADCBD6)
        case .personal, .reminder, .calendar: return nil
        }
    }

    /// El dibujo de algo con ese nombre. `kind` es el tipo de actividad guardado
    /// (`EventSection`): decide cuando el título no alcanza.
    static func of(_ title: String, kind: String) -> ActivityArt {
        if let known = recognize(title) { return known }
        switch kind {
        case "foco": return .focus
        case "reunion": return .meeting
        case "personal": return .personal
        case "estudio": return .study
        case "descanso": return .coffee
        case "entrenamiento": return .gym
        case "reminder": return .reminder
        default: return .calendar
        }
    }

    // MARK: - Reconocer

    /// La primera palabra que dice algo concreto manda: «Clase de yoga» es yoga
    /// y «Partido de tenis» es tenis, pero «Clase» sola es una clase y «Partido»
    /// solo, fútbol. `nil` si el título no dice de qué se trata.
    static func recognize(_ text: String) -> ActivityArt? {
        lock.lock()
        defer { lock.unlock() }
        if let known = cache[text] { return known }
        let found = search(words(text))
        if cache.count > 600 { cache.removeAll(keepingCapacity: true) }
        cache[text] = .some(found)
        return found
    }

    private static let lock = NSLock()
    private static var cache: [String: ActivityArt?] = [:]

    private static func search(_ words: [String]) -> ActivityArt? {
        var hint: ActivityArt?
        var index = 0
        while index < words.count {
            var step = 1
            for length in stride(from: min(3, words.count - index), through: 1, by: -1) {
                let phrase = words[index..<index + length].joined(separator: " ")
                if let art = precise[phrase] { return art }
                if let art = vague[phrase] {
                    hint = hint ?? art
                    step = length
                    break
                }
            }
            if let art = stems.first(where: { words[index].hasPrefix($0.0) })?.1 { return art }
            index += step
        }
        return hint
    }

    /// En minúsculas, sin tildes y separado por lo que no es letra ni número.
    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
    }

    private static func table(_ entries: [(ActivityArt, String)]) -> [String: ActivityArt] {
        var result: [String: ActivityArt] = [:]
        for (art, list) in entries {
            for phrase in list.split(separator: ",") {
                result[words(String(phrase)).joined(separator: " ")] = art
            }
        }
        return result
    }

    /// Dicen por sí solas de qué se trata.
    private static let precise = table([
        (.meeting, "junta, juntas, meeting, standup, stand up, daily, retro, sprint, comité, directorio, asamblea, one on one, entrevista, entrevistas, brainstorming, networking"),
        (.friends, "junta con amigos, junta con amigas, junta de amigos, junta de amigas, juntarme, juntarnos, juntada, me junto, amigos, amigas"),
        (.call, "llamar, llamada, llamadas, llamarle, llamo, telefonear, call"),
        (.video, "videollamada, videollamadas, video llamada, videoconferencia, zoom, meet, google meet, teams, facetime, webinar"),
        (.date, "novia, novio, pareja, polola, pololo, esposa, esposo, marido, mi señora, cita romántica, san valentín, aniversario"),
        (.work, "trabajar, trabajando, trabajo, oficina, pega, laburo, programar la app, deep work, informe, informes, reporte, planilla, propuesta, presupuesto, proyecto"),
        (.mail, "correo, correos, mail, mails, email, emails"),
        (.paperwork, "trámite, trámites, contrato, contratos, firmar, firma, notaría, notario, registro civil, pasaporte, carnet, visa, abogado, abogada, formulario, papeleo"),
        (.talk, "presentación, presentaciones, exponer, disertación, charla, conferencia, seminario, ponencia, pitch, demo"),
        (.study, "estudiar, estudio, estudiando, repasar, tesis, biblioteca, universidad, la u, facultad, colegio, liceo, escuela, ensayo paes"),
        (.exam, "examen, exámenes, parcial, parciales, prueba, pruebas, certamen, solemne, quiz, paes, psu"),
        (.reading, "leer, lectura, libro, libros, club de lectura, club del libro"),
        (.language, "inglés, francés, alemán, italiano, portugués, chino, japonés, coreano, duolingo, idiomas"),
        (.graduation, "graduación, titulación, licenciatura, entrega de diplomas"),
        (.football, "fútbol, futbolito, babyfútbol, baby fútbol, pichanga, fulbito, champions, mundial"),
        (.basketball, "básquet, básquetbol, basket, basketball, baloncesto, nba"),
        (.tennis, "tenis, pádel, squash, ping pong, bádminton"),
        (.volleyball, "vóley, vóleibol, voleibol, volleyball, volley"),
        (.rugby, "rugby, fútbol americano, super bowl"),
        (.baseball, "béisbol, baseball, sóftbol"),
        (.golf, "golf"),
        (.hockey, "hockey"),
        (.ski, "esquí, esquiar, ski, snowboard"),
        (.surf, "surf, surfear"),
        (.skate, "skate, skatepark, patinar, patinaje, patines"),
        (.gym, "gym, gimnasio, pesas, crossfit, entreno, fitness, calistenia"),
        (.run, "correr, running, trotar, trote, maratón, media maratón, corrida, 5k, 10k, 21k, 42k"),
        (.walk, "caminar, caminata, trote suave"),
        (.bike, "bici, bicicleta, ciclismo, pedalear, spinning, mtb"),
        (.swim, "nadar, natación, piscina, pileta, alberca, aquagym, buceo, bucear"),
        (.yoga, "yoga, pilates, meditar, meditación, mindfulness, elongar, estirar"),
        (.boxing, "box, boxeo, boxear, kickboxing, karate, judo, taekwondo, artes marciales, mma, jiu jitsu"),
        (.hike, "trekking, trek, senderismo, hiking, cerro, escalar, escalada, montaña, excursión"),
        (.dance, "bailar, baile, danza, zumba, ballet"),
        (.meal, "almuerzo, almuerzos, almorzar, cena, cenar, comida, comer, asado, parrillada, restaurante, restorán, restaurant, sushi, pizza, hamburguesa, hamburguesas, brunch, tomar once, la once, picoteo"),
        (.cooking, "cocinar, hornear, receta, amasar"),
        (.coffee, "café, cafecito, cafetería, desayuno, desayunar, merienda, merendar, tomar té, un té, el té"),
        (.drinks, "cerveza, cervezas, chela, chelas, bar, tragos, vino, vinos, happy hour, after office, aperitivo, piscola"),
        (.birthday, "cumpleaños, cumple, cumples, torta"),
        (.party, "fiesta, fiestas, carrete, celebración, celebrar, matrimonio, boda, casamiento, bautizo, baby shower, despedida de soltero, despedida de soltera, año nuevo, inauguración, dieciocho"),
        (.gift, "regalo, regalos, amigo secreto, navidad, nochebuena"),
        (.pickup, "buscar a, buscar al, buscarlo, buscarla, buscarlos, buscarte, recoger a, recoger al, pasar a buscar, uber, taxi, cabify, didi, manejar, conducir, licencia de conducir, auto, revisión técnica, estacionamiento"),
        (.fuel, "bencina, gasolina, nafta, echar combustible, cargar combustible"),
        (.flight, "vuelo, vuelos, avión, aeropuerto, volar, embarque"),
        (.luggage, "maleta, maletas, equipaje, valija"),
        (.hotel, "hotel, airbnb, hostal, check in, check out"),
        (.bus, "bus, micro, colectivo, autobús, terminal de buses"),
        (.train, "metro, tren, tranvía"),
        (.boat, "barco, ferry, crucero, lancha, velero, navegar"),
        (.camping, "camping, acampar, campamento"),
        (.beach, "playa, vacaciones, picnic"),
        (.doctor, "doctor, doctora, médico, médica, hospital, clínica, hora médica, control médico, examen médico, exámenes médicos, examen de sangre, exámenes de sangre, pediatra, dermatólogo, dermatóloga, oftalmólogo, oftalmóloga, oculista, ginecólogo, ginecóloga, cardiólogo, traumatólogo, nutricionista, kine, kinesiólogo, kinesióloga, kinesiología, fisioterapia, resonancia, radiografía, ecografía, cirugía, operación, urgencias"),
        (.dentist, "dentista, ortodoncia, ortodoncista, odontólogo, odontóloga, muela, muelas, frenillos, dental, limpieza dental"),
        (.medicine, "pastilla, pastillas, remedio, remedios, medicamento, medicamentos, medicina, vitamina, vitaminas, antibiótico, antibióticos, farmacia"),
        (.vaccine, "vacuna, vacunas, vacunarme, vacunación, inyección"),
        (.therapy, "terapia, psicólogo, psicóloga, psiquiatra, psicopedagoga"),
        (.haircut, "peluquería, peluquero, peluquera, barbería, barbero, corte de pelo, cortarme el pelo, cortar el pelo"),
        (.beauty, "manicure, manicura, pedicure, uñas, pestañas, depilación, maquillaje, spa, masaje, masajes, facial"),
        (.shower, "ducha, ducharme, bañarme"),
        (.water, "tomar agua, beber agua"),
        (.sleep, "dormir, dormirme, siesta, acostarme, acostarse, a la cama"),
        (.wake, "despertar, despertarme, despiértame, levantarme, alarma, madrugar"),
        (.pet, "perro, perra, perros, perrito, perrita, gato, gata, gatos, gatito, mascota, veterinario, veterinaria"),
        (.baby, "bebé, guagua, pañales, jardín infantil, sala cuna, niño sano, matrona, parto"),
        (.shopping, "supermercado, al súper, el súper, mercado, feria, mall, compras, tienda, shopping"),
        (.pay, "pagar, pago, pagos, banco, impuestos, sii, transferir, transferencia, boleta, factura, facturas, arriendo, dividendo, contador, contadora, cobrar"),
        (.cleaning, "limpiar, limpieza, ordenar la casa, ordenar casa, ordenar la pieza, ordenar pieza, ordenar el clóset, aseo, aspirar, barrer, trapear, lavar los platos, lavar la loza"),
        (.laundry, "lavar ropa, lavar la ropa, lavadora, planchar, lavandería, tender la ropa, colgar la ropa"),
        (.trash, "basura, reciclaje, reciclar"),
        (.package, "paquete, paquetes, encomienda, pedido, envío, despacho, mudanza, retirar pedido"),
        (.repair, "arreglar, reparar, reparación, gásfiter, plomero, electricista, instalar, instalación, taller mecánico, taller del auto, mecánico, mantención"),
        (.plants, "plantas, regar, jardinería, huerto, jardín"),
        (.movie, "película, películas, peli, pelis, cine, netflix, serie, series, estreno"),
        (.theatre, "teatro, ópera, circo, obra de teatro, stand up comedy"),
        (.museum, "museo, exposición, galería"),
        (.concert, "concierto, recital, tocata, festival, lollapalooza, guitarra, bajo eléctrico"),
        (.music, "música, cantar, karaoke, coro, piano, batería, violín, orquesta"),
        (.game, "videojuego, videojuegos, play, playstation, ps5, xbox, nintendo, gaming"),
        (.dice, "juegos de mesa, juego de mesa, póker, jugar cartas, jugar a las cartas, bingo, casino"),
        (.photo, "foto, fotos, fotografía, sesión de fotos"),
        (.record, "grabar, grabación, podcast"),
        (.paint, "pintar, pintura, dibujar, dibujo, acuarela, cerámica"),
        (.writing, "escribir, redactar"),
        (.faith, "misa, iglesia, culto, rezar, orar, retiro espiritual"),
        (.farewell, "funeral, velorio, entierro, cementerio, condolencias, sepelio"),
        (.focus, "foco, concentrarme, concentración"),
    ])

    /// Acompañan: solo cuentan si nada más concreto aparece en el título.
    private static let vague = table([
        (.football, "partido, cancha, campeonato"),
        (.gym, "entrenar, entrenamiento, deporte, ejercicio"),
        (.lesson, "clase, clases, curso, cursos, taller, profesor, profesora, tutoría, ayudantía"),
        (.study, "tarea, tareas, entrega"),
        (.work, "turno"),
        (.meeting, "cliente, clientes, equipo, jefe, jefa"),
        (.doctor, "consulta"),
        (.exam, "test"),
        (.haircut, "pelo"),
        (.shopping, "comprar, compra"),
        (.pay, "cuenta, cuentas, tarjeta, plata, dinero"),
        (.game, "jugar"),
        (.concert, "banda"),
        (.walk, "paseo, pasear"),
        (.flight, "viaje, viajar"),
        (.pickup, "buscar, dejar a, dejar al, llevar a, llevar al, retirar"),
        (.friends, "amigo, amiga"),
        (.family, "mamá, papá, hermano, hermana, hermanos, hijo, hija, hijos, abuela, abuelo, abuelos, familia, tía, tío, prima, primo, primos, sobrino, sobrina"),
        (.home, "casa, hogar, departamento, depa"),
        (.package, "correos"),
        (.shower, "baño"),
        (.water, "agua"),
        (.sleep, "descansar, descanso"),
        (.coffee, "pausa, relajar, relajarme"),
        (.farewell, "despedida"),
    ])

    /// Comienzos que ya bastan: «reunión», «reuniones», «reunirme».
    private static let stems: [(String, ActivityArt)] = [
        ("reunion", .meeting), ("reunir", .meeting), ("futbol", .football), ("basquet", .basketball),
        ("cumplean", .birthday), ("restauran", .meal), ("peluque", .haircut), ("veterinari", .pet),
    ]
}
