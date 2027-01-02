import Foundation

/// Lo que cambió en cada actualización. Se muestra una vez, al abrir la app ya actualizada, a quien ya la
/// usaba, con un ejemplo que se mueve y se toca por cada novedad (`NewsScenes.swift`). Quien se saltó versiones
/// las ve todas, no solo las últimas (pedido del dueño, 25-12-2026). Quien recién llega ve la bienvenida, y las
/// tiene en los primeros pasos. Después quedan en Ajustes › Novedades.
///
/// **Cada build que se reparte agrega aquí su entrada** (pedido del dueño, 24-12-2026). Si falta,
/// `testEveryBuildTellsWhatChanged` falla. Una novedad nueva trae su propio ejemplo: sin él, `NewsScene` no compila.
@MainActor
enum WhatsNew {
    struct Release: Identifiable {
        /// La build que lo estrena.
        let build: Int
        /// Vacío si la build solo corrige algo: lo cuenta la nota.
        var features: [Feature] = []
        /// Algo más que contar, sin su propia página. Una o dos frases: a quien se saltó varias builds se le juntan todas.
        var note: String?
        /// La nota habla de las novedades mismas: a quien tiene otras por ver no hace falta contárselo.
        var isAside = false
        var id: Int { build }
    }

    /// De lo más nuevo a lo más viejo.
    static let releases: [Release] = {
        #if DEBUG
        // `--whats-new-until=90`: como si esa build fuera la última.
        if let last = CommandLine.arguments.first(where: { $0.hasPrefix("--whats-new-until=") })?.split(separator: "=").last.flatMap({ Int($0) }) { return all.filter { $0.build <= last } }
        #endif
        return all
    }()

    private static let all = [
        Release(build: 149, note: "En un iPhone chico, los ejemplos de Novedades se ven enteros. Y en iOS 17, borrar deslizando es más seguro."),
        Release(build: 148, note: "En iOS 17, Focus se quedaba pegado al decirme desde la barra cosas como «divide la cuenta». Ya no."),
        Release(build: 147, note: "En un iPhone chico, la hoja donde armas un encargo o una ayuda se abre más alta, y se lee entera."),
        Release(build: 146, note: "Si se acaban tus mensajes del día, te digo cuándo vuelven. Lo que ibas a pedirme queda como tarea con un toque."),
        Release(build: 145, features: [.shifts, .kits, .mentions, .meet, .split, .expiries], note: "Son diez ayudas, en la pestaña Focus. La nota de un aviso ya se lee en su tarjeta, y a mis preguntas respondes con un toque."),
        Release(build: 144, features: [.things, .shopping, .car, .loans, .spare],
                note: "Todo está en «Ayudas», en la pestaña Focus. O dímelo desde cualquier parte. Queda guardado solo en tu iPhone."),
        Release(build: 143, features: [.tapped], note: "Cuando me falte un dato para tu encargo, también lo eliges con un toque. Y si no era eso, tocas qué le cambio."),
        Release(build: 142, features: [.waze], note: "Si me pides «borra a Ana de todo», te muestro dónde está (agenda, tareas y lo que sé de ella) y lo borro de una vez."),
        Release(build: 141, features: [.manner, .hours, .portrait], note: "«Vacaciones, pruebas o calma» se elige con un toque: el fin de semana, una semana o lo que dure tu viaje."),
        Release(build: 140, features: [.alerts], note: "Cuando el iPhone pregunte por las actividades de Focus, toca «Permitir» y después «Permitir siempre»: así llegan de esta forma."),
        Release(build: 139, features: [.apps], note: "En Ajustes › «Qué puede hacer Focus» está todo por temas, con un ejemplo para tocar. Y conectar Salud es más claro."),
        Release(build: 138, features: [.rest], note: "Al cerrar una hoja que me pediste, como el plan del día, el teclado ya no se abre solo."),
        Release(build: 137, note: "Las tareas que me pides quedan con su nombre completo. Antes, «llamar a Ana para pedir la receta» se podía cortar."),
        Release(build: 136, features: [.school, .music], note: "El enlace de tu calendario de Google, Outlook o Blackboard también sirve. Se pega en Ajustes › Conexiones."),
        Release(build: 135, features: [.reach], note: "También me lo puedes pedir: «llama a mi mamá», «avísale a Paula que no voy» o «llévame al dentista»."),
        Release(build: 134, features: [.routes], note: "Al volver de vacaciones, Hoy te ofrece primero repartir lo que te esperó. Y en una tarea entiendo «tres cuartos de hora»."),
        Release(build: 133, note: "Te armo el día más rápido y calculo mejor: «Leer dos horas» ocupa dos horas, y «Tomar hora al dentista», un momento."),
        Release(build: 132, features: [.dayPlan], note: "Si te propongo varias cosas en la conversación, toca la que no quieras y aplico el resto."),
        Release(build: 131, note: "Si dictas «entre una y dos», queda de 1 a 2. Antes se podía anotar a la 1:02. También si escribes con el micrófono del teclado."),
        Release(build: 130, note: "Los avisos se van hacia el lado de forma fluida, sin saltos, aunque Focus esté guardando algo en ese momento."),
        Release(build: 129, note: "Las respuestas cortas se van solas a los 4 segundos. Y en Cumpleaños eliges a cualquier contacto: si no tiene fecha, se la pones."),
        Release(build: 128, note: "Se ve más ordenado: Agenda es una sola lista, las horas se leen mejor y los íconos quedaron más finos."),
        Release(build: 127, note: "Al volver a Agenda la ves desde arriba, aunque antes hubieras bajado en la lista."),
        Release(build: 126, features: [.notice], note: "Cada vez que vuelves a Agenda, partes en hoy. También si tocas «Agenda» estando ahí."),
        Release(build: 125, features: [.noted], note: "Si dices «mejor despiértame a las 6 y media», muevo la alarma que ya tenías. Y si hay dos ese día, te pregunto cuál."),
        Release(build: 124, note: "Si Focus borra algo que no era, dile «devuélvelo» y vuelve con su día y su hora. Y al dictar, el cursor queda donde tocas."),
        Release(build: 123, features: [.together], note: "Un viaje de varios días sigue en Hoy hasta que termina: ya no queda como atrasado ni te ofrezco agendarlo a una hora."),
        Release(build: 122, features: [.overnight]),
        Release(build: 121, features: [.done],
                note: "Si algo queda para otro mes, te digo cuál. Y al cambiar una tarea de día, te cuento para cuándo quedó."),
        Release(build: 120, note: "Cuando te ofrezca algo, dime que sí con un toque: en Hoy, en la conversación o desde el aviso."),
        Release(build: 119, note: "Ya no te doy consejos, tampoco en los avisos. Y si le contestas corto a uno, como «no contestan», sé de qué me hablas."),
        Release(build: 117, note: "Si me cuentas lo que tienes que hacer, lo anoto y no repito lo que ya estaba. Y lo que abres en Hoy queda a la vista."),
        Release(build: 116, note: "Si dices que tienes que llegar antes, la actividad queda a su hora y la pantalla de bloqueo cuenta hasta que empieza."),
        Release(build: 115, features: [.simple, .lockScreen, .copies],
                note: "En Hoy salen solo las tareas de hoy: las que no tienen fecha están en Tareas. Y sale lo que dura todo el día, como un feriado."),
        Release(build: 114, note: "Cada día nuevo, las pestañas parten desde arriba y el saludo de la conversación queda a la vista."),
        Release(build: 113, note: "Al abrir Focus en un día nuevo, la agenda, las tareas y la conversación parten en hoy."),
        Release(build: 112, note: "Con letra grande o en un iPhone chico, los nombres se leen enteros. Y en Hoy, el lugar y el aviso quedan alineados."),
        Release(build: 111, note: "Las horas que escribe Focus siguen el reloj de tu iPhone. Y en Agenda, los nombres largos se leen enteros."),
        Release(build: 110, note: "La hora sale como en tu iPhone, de 12 o 24 horas, en más lugares. Y en un iPhone chico, los botones se leen enteros."),
        Release(build: 109, note: "Los nombres largos se leen enteros en «Lo importante» y en Tareas, con cualquier tamaño de letra."),
        Release(build: 108, note: "Cuando algo cambia en la pantalla, lo anterior se va primero: los textos ya no se ven encimados."),
        Release(build: 107, note: "La respuesta aparece en su lugar, sin tapar nada. Y con la letra grande, los botones y las fechas se leen enteros."),
        Release(build: 106, note: "Si algo se repite, te pregunto una sola vez si quieres que te avise antes. Tu respuesta vale para todas las veces."),
        Release(build: 105, note: "Un toque corto en el micrófono ya no corta tu dictado."),
        Release(build: 104, note: "El camino del sol y el de la luna siguen en Hoy al salir y volver."),
        Release(build: 103, note: "El camino del sol sale también en el cumpleaños de alguien."),
        Release(build: 102, features: [.today, .phrases],
                note: "Los avisos cortos de arriba se leen completos y duran lo que toma leerlos."),
        Release(build: 101, note: "Si tu sesión se cerró, Hoy te dice cómo recuperar tu día."),
        Release(build: 100, note: "Antes de cerrar sesión o desconectar algo, te lo pregunto y puedes cancelar."),
        Release(build: 99, features: [.settings]),
        Release(build: 98, note: "Si lo que te averigüé no es una compra, como un arriendo, te ofrezco agendar un rato para verlo."),
        Release(build: 97, features: [.report],
                note: "Un día libre se ve más despejado, con el camino del sol. Y si algo no sale, te digo qué pasó y qué puedes hacer."),
        Release(build: 96, features: [.countdown]),
        Release(build: 95, note: "Si te saltaste actualizaciones, te muestro todo lo que te perdiste. Queda en Ajustes › Novedades.", isAside: true),
        Release(build: 94, features: [.late]),
        Release(build: 93, features: [.places]),
        Release(build: 92, features: [.repeats]),
        Release(build: 91, features: [.session]),
        Release(build: 90, note: "Cada novedad llega con un ejemplo que se mueve y que puedes tocar. Y saqué la voz que leía tu día.", isAside: true),
        Release(build: 89, features: [.look]),
        Release(build: 88, note: "La barra de avance ya no va a tirones, y el despertador que ya sonó no queda como vencido."),
        Release(build: 87, features: [.quietDay]),
        Release(build: 86, features: [.modes]),
        Release(build: 85, features: [.errands]),
        Release(build: 84, features: [.desk]),
        Release(build: 83, features: [.birthdays]),
        Release(build: 82, features: [.topics]),
        Release(build: 81, features: [.opinions]),
        Release(build: 80, features: [.research]),
        Release(build: 79, note: "Corregí las alarmas: la primera que me pedías no siempre quedaba puesta. Y te escribo solo con algo que te sirva."),
        Release(build: 78, features: [.bar]),
        Release(build: 77, note: "Las alarmas insisten hasta que respondes, y si falta el permiso para que suenen, te lo digo."),
        Release(build: 75, features: [.goals, .style],
                note: "Te aviso a qué hora salir según el tráfico, leo la foto de una invitación y miro el pronóstico. También me hablas con Siri."),
    ]

    enum Feature: String, Hashable, Identifiable {
        case shifts, kits, mentions, meet, split, expiries
        case things, car, shopping, loans, spare, tapped, waze, manner, hours, portrait, alerts, apps, rest, school, music, reach, routes, dayPlan, notice, noted, together, overnight, done, simple, lockScreen, copies, today, phrases, settings, report, countdown, late, places, repeats, session, look, quietDay, modes, errands, desk, birthdays, topics, opinions, research, bar, goals, style
        var id: String { rawValue }

        var title: String {
            switch self {
            case .shifts: return "Tus turnos, desde una foto"
            case .kits: return "Sal con todo lo que llevas"
            case .mentions: return "Lo que tienes que decirle"
            case .meet: return "¿Cuándo nos vemos?"
            case .split: return "La cuenta, dividida"
            case .expiries: return "Que no te pille vencido"
            case .things: return "¿Dónde lo dejé? Pregúntame"
            case .car: return "Te llevo de vuelta al auto"
            case .shopping: return "Las compras, por pasillo"
            case .loans: return "Lo que te deben, anotado"
            case .spare: return "¿Tienes un rato? Aprovéchalo"
            case .tapped: return "Encárgame algo sin escribir"
            case .waze: return "Waze, directo al lugar"
            case .manner: return "Te hablo a tu manera"
            case .hours: return "Te escribo solo a tus horas"
            case .portrait: return "Así te veo yo"
            case .alerts: return "Tus avisos, con tu color"
            case .apps: return "Tus otras apps, a la vista"
            case .rest: return "¿Dormiste poco? Un día más liviano"
            case .school: return "Tus pruebas, solas en tu agenda"
            case .music: return "Tu música al concentrarte"
            case .reach: return "Llama y escribe con un toque"
            case .routes: return "Llega con tu app favorita"
            case .dayPlan: return "Te armo el día completo"
            case .notice: return "Te lo digo y me hago a un lado"
            case .noted: return "Avisos que dicen qué llevar"
            case .together: return "Dilo todo junto"
            case .overnight: return "Lo que termina de madrugada"
            case .done: return "Cuéntame lo que ya hiciste"
            case .simple: return "Una cosa a la vez"
            case .lockScreen: return "Cuánto falta para empezar"
            case .copies: return "Lo mismo en tu otro calendario"
            case .today: return "Hoy es solo hoy"
            case .phrases: return "Avisos que no se repiten"
            case .settings: return "Ajustes, por fin en orden"
            case .report: return "Pídeme algo grande"
            case .countdown: return "Cuánto falta, de un vistazo"
            case .late: return "Se me atrasó todo"
            case .places: return "Te aviso cuando llegues"
            case .repeats: return "Lo que repites ya no se acaba"
            case .session: return "Concéntrate conmigo"
            case .look: return "Focus en tu color"
            case .quietDay: return "Ideas para un día libre"
            case .modes: return "Vacaciones o semana de pruebas"
            case .errands: return "Encárgame algo"
            case .desk: return "La pestaña Focus es nueva"
            case .birthdays: return "Me acuerdo de los cumpleaños"
            case .topics: return "Sigo temas por ti"
            case .opinions: return "Dime qué te sirve"
            case .research: return "Investigo antes de escribirte"
            case .bar: return "Escríbeme desde cualquier pestaña"
            case .goals: return "Te ayudo con tus metas"
            case .style: return "Elige cómo te hablo"
            }
        }

        var detail: String {
            switch self {
            case .shifts: return "Mándame la foto de la tabla y dime de quién: «los de Ana». Agendo solo esos, con sus fechas y horas. También leo horarios, invitaciones y calendarios de pruebas."
            case .kits: return "Dime una vez «para natación siempre llevo toalla y lentes». Te lo digo una hora antes, con tiempo para juntarlo, y también lo ves en tu agenda."
            case .mentions: return "Dime «cuando vea a Ana, recuérdame devolverle el libro». Te lo recuerdo en el aviso de lo próximo que tengan juntos, justo antes de verse."
            case .meet: return "Dime «busca una hora para un café con Ana». Encuentro tres ratos en tu agenda y te dejo el mensaje escrito. Cuando te conteste, tocas la que eligió y queda agendada."
            case .split: return "Dime «divide 48 mil entre 4 con propina» o hazlo tocando. Si pagaste tú, anoto cuánto te debe cada uno; si no, lo mandas al grupo."
            case .expiries: return "Dime «mi pasaporte vence en marzo» y te aviso con el tiempo que hace falta: dos meses para un pasaporte, cinco días para un cupón, uno para la leche."
            case .things: return "Dime «dejé el pasaporte en el cajón». Cuando no lo encuentres, pregúntame «¿dónde dejé el pasaporte?» y te respondo al instante, aunque no tengas internet."
            case .car: return "Al bajarte, dime «estacioné aquí» o «estacioné en el piso menos 2». Guardo el punto en tu iPhone, y para volver te abro el camino a pie."
            case .shopping: return "Díctamelo todo junto: «agrega leche, pan y dos kilos de tomates a las compras». Lo ordeno por pasillo, con lo frío al final, y recuerdo lo que compras siempre."
            case .loans: return "Dime «le presté 5 mil a Ana» y queda anotado. Cuando quieras pedirlo de vuelta, te dejo escrito un mensaje amable para mandarlo por WhatsApp."
            case .spare: return "Dime «tengo 20 minutos» y te muestro qué alcanzas a hacer antes de lo próximo de tu agenda. Eliges, y empezamos."
            case .tapped: return "Toca una idea y elige: para quién, hasta cuánto, para cuándo. La frase se arma sola, y lo que ya sé de esa persona queda puesto. También me lo puedes decir con tu voz."
            case .waze: return "Toca el lugar de una actividad y Waze parte navegando, sin que busques nada. Si hay varios con ese nombre, te pregunto cuál una sola vez. O escríbeme «llévame al Café Central»."
            case .manner: return "Además del tono, eliges cuánto me extiendo y agregas lo que quieras: con humor, sin exclamaciones. O escríbeme «respóndeme más corto» y lo cambio."
            case .hours: return "Elige desde y hasta qué hora te escribo, y si dejo libres sábado y domingo. O dime «no me escribas después de las 9». Tus recordatorios y alarmas llegan igual."
            case .portrait: return "En «Lo que sabe de ti» leo de corrido lo que me has contado y te digo para qué me sirve. Lo que no sea así, lo corriges o lo borras ahí mismo."
            case .alerts: return "De un vistazo ves qué es y cuánto falta. Cuando llega la hora lo marcas ahí mismo, sin abrir Focus. El color es el que elegiste en Ajustes."
            case .apps: return "Spotify, Salud, Waze y las demás están juntas en Ajustes, en «Tus otras apps», cada una con sus pasos. O escríbeme «conecta Spotify» y te llevo."
            case .rest: return "Si me dejas mirar en Salud, después de una mala noche te propongo pasar a mañana lo que puede esperar. Y tus entrenamientos cuentan para tus metas. Todo se lee en tu iPhone y no sale de ahí."
            case .school: return "Pega el enlace del calendario de Canvas o Moodle, y tus pruebas y entregas aparecen solas, con su aviso el día antes. En semana de pruebas también cuentan para repartir tus ratos de estudio."
            case .music: return "Pega el enlace de tu lista de Spotify, Apple Music o YouTube Music, y se abre cuando empiezas una sesión de foco."
            case .reach: return "En «Llamar a Ana», toca el teléfono. Y dejo escrito el saludo de cumpleaños, o que vas tarde, para mandarlo por WhatsApp."
            case .routes: return "Toca el lugar de una actividad y se abre el camino, con el destino ya puesto, en Waze, Google Maps, Uber, Moovit o Mapas. También desde el aviso."
            case .dayPlan: return "Junto todo lo que tienes por hacer y le pongo su hora, según lo que toma y lo que ya tienes. Lo ves en Hoy o en la pestaña Focus, cambias lo que quieras y lo dejas así de un toque. También mañana y la semana: dime «organízame la semana»."
            case .notice: return "Cuando agendo, anoto o cambio algo, el aviso se queda un par de segundos y se va deslizándose. Si trae algo que tienes que leer, como que no podré avisarte, se queda. Y todo sigue en la conversación."
            case .noted: return "Pídeme «avísame media hora antes que lleve la toalla» y ese aviso te lo recuerda. Lo ves en Hoy y en Agenda, y lo cambias al abrir la actividad."
            case .together: return "Contesta lo que te propongo y pide algo más en el mismo mensaje: «aplícala y anota comprar leche». Si algo se me queda fuera, te digo qué faltó."
            case .overnight: return "Una fiesta de 10 a 4, un turno de noche o un vuelo quedan enteros, hasta el otro día. Y pasada la medianoche siguen en Hoy, con cuánto les queda."
            case .done: return "Dime «ya llamé al banco» y lo marco en tu agenda: sale de Hoy y ya no te aviso de eso. También puedes deslizar la actividad hacia la derecha. Si fue sin querer, toca «Deshacer»."
            case .simple: return "Hoy muestra tu día y, abajo, una sola cosa mía: tócala si te interesa. En la pestaña Focus te pregunto de a una, y lo demás sigue ahí, cada cosa en su página."
            case .lockScreen: return Self.lockScreenDetail
            case .copies: return "Si también llevas el calendario del trabajo, copio ahí tus actividades, con su nombre o solo como «Ocupado». Lo que ya tienes ahí no lo toco."
            case .today: return "Lo de otros días está en Agenda, y las tareas sin fecha, en Tareas: desliza una hacia la derecha y pasa a hoy. Lo que conviene preparar con tiempo, como un cumpleaños, está en la pestaña Focus."
            case .phrases: return "Cada aviso termina con algo que viene al caso: no es lo mismo visitar a alguien que pagar la luz. Hay cientos de frases, y ninguna vuelve mientras quede otra que sirva. Cambian según cómo elegiste que te hable."
            case .settings: return "Ahora son cuatro grupos, y cada opción te dice cómo está sin tener que abrirla. Lo que te escribo por mi cuenta estaba repartido: quedó junto en «Cuándo te escribe»."
            case .report: return "Escribe o dicta todo lo que necesites, hasta unas cuatro páginas. Lo complejo lo piensa una IA más avanzada, y si hay que investigar, te llega la respuesta completa, por partes y con sus páginas."
            case .countdown: return "Lo que viene te dice cuánto falta, y lo que está pasando, cuánto le queda. En Agenda, los puntos muestran qué días están más cargados. Y toda la app quedó más limpia y pareja."
            case .late: return "Dímelo así, o «corre todo una hora», y te muestro cómo puede quedar tu día: muevo lo tuyo, respeto lo que tiene su hora y lo que no alcance pasa a otro día. Nada cambia hasta que lo aceptas."
            case .places: return "Dime «cuando llegue a la casa, recuérdame sacar la ropa» y te aviso en la puerta, sin hora. También al salir de un lugar, o cada vez. Dónde queda se guarda solo en este iPhone."
            case .repeats: return "«Todos los días» sigue hasta que me digas que pare, también en lo que ya tenías. Dime «los martes y jueves», «día por medio» o «hasta marzo». Y cuando lo cambies, elige si es solo ese día o también los que siguen."
            case .session: return "Dime «voy a estudiar 45 minutos» y llevo el tiempo, con sus descansos. Lo ves en la pantalla de bloqueo, y al terminar queda en tu agenda y suma a tu meta. También está en Hoy, en el botón +."
            case .look: return "Siete colores para la app y los widgets, y un ícono que haga juego en tu pantalla de inicio."
            case .quietDay: return "Cuando no tienes nada en la agenda, Hoy te propone qué avanzar y te deja a un toque lo que puedes pedirme."
            case .modes: return "Elige un modo por unos días y cambio cuánto te escribo, a qué hora y sobre qué. Antes de tus pruebas te busco los ratos para estudiar. Está en Hoy, en el botón +, o dime «estoy de vacaciones hasta el domingo»."
            case .errands: return "Un regalo, un precio, un trámite: lo busco en internet, reviso cada página y te aviso cuando esté. También puedo avisarte si algo cambia. Está en la pestaña Focus, o me lo pides conversando."
            case .desk: return "Abre con lo que tengo para ti: lo que hay para decidir, lo que te averigüé y lo que sigo de cerca. Aceptas con un toque, y la conversación está al lado."
            case .birthdays: return "Elige los que te importan desde tus contactos, o dime «mi hermana cumple el 12 de enero». Te aviso antes, con ideas para el regalo, y ese día."
            case .topics: return "Tu equipo, un artista, un juego: los miro en internet y te escribo solo cuando viene o pasa algo. Elígelos aquí, o dime «sigue a…»."
            case .opinions: return "Cada vez que te escribo durante el día puedes tocar «Más así» o «Menos así», también desde la notificación. Con eso elijo mejor qué contarte y a qué hora."
            case .research: return "Cuando te escribo durante el día, primero averiguo en internet algo que te sirva para lo que tienes por delante. Te dejo el enlace, y busco sin tu nombre ni tus datos."
            case .bar: return "La barra para escribir o hablar ahora también está en Tareas y Agenda. Te respondo ahí mismo, mientras miras tu día."
            case .goals: return "Cada semana te propongo ratos concretos para lo que quieres lograr, y el domingo te cuento cómo te fue."
            case .style: return "Directo, cercano, exigente o estratégico. Y cuánto te escribo."
            }
        }

        /// Antes de iOS 26 el iPhone no deja programarla: aparece solo si Focus se abrió hace poco.
        private static var lockScreenDetail: String {
            if #available(iOS 26.0, *) {
                return "Media hora antes de tu próxima actividad, la pantalla de bloqueo cuenta lo que falta, aunque no abras Focus. Cuando empieza, te dice hasta qué hora va."
            }
            return "Si abres Focus en la hora anterior a una actividad, la pantalla de bloqueo cuenta lo que falta. Cuando empieza, te dice hasta qué hora va."
        }

        var symbol: String {
            switch self {
            case .shifts: return "camera"
            case .kits: return "bag"
            case .mentions: return "quote.bubble"
            case .meet: return "person.2"
            case .split: return "divide"
            case .expiries: return "calendar.badge.exclamationmark"
            case .things: return "key"
            case .car: return "car"
            case .shopping: return "cart"
            case .loans: return "arrow.left.arrow.right"
            case .spare: return "hourglass"
            case .tapped: return "hand.tap"
            case .waze: return "location"
            case .manner: return "quote.bubble"
            case .hours: return "clock"
            case .portrait: return "person.text.rectangle"
            case .alerts: return "bell.badge"
            case .apps: return "square.grid.2x2"
            case .rest: return "bed.double"
            case .school: return "graduationcap"
            case .music: return "music.note"
            case .reach: return "phone"
            case .routes: return "arrow.triangle.turn.up.right.diamond"
            case .dayPlan: return "calendar.day.timeline.left"
            case .notice: return "wind"
            case .noted: return "text.bubble"
            case .together: return "bubble.left.and.bubble.right"
            case .overnight: return "moon.stars"
            case .done: return "checkmark.circle"
            case .simple: return "1.circle"
            case .lockScreen: return "lock"
            case .copies: return "calendar.badge.plus"
            case .today: return "sun.max"
            case .phrases: return "bell"
            case .settings: return "gearshape"
            case .report: return "doc.text.magnifyingglass"
            case .countdown: return "hourglass"
            case .late: return "clock.arrow.circlepath"
            case .places: return "location"
            case .repeats: return "repeat"
            case .session: return "timer"
            case .look: return "paintpalette"
            case .quietDay: return "sun.horizon"
            case .modes: return "beach.umbrella"
            case .errands: return "magnifyingglass"
            case .desk: return "square.stack"
            case .birthdays: return "gift"
            case .topics: return "star"
            case .opinions: return "hand.thumbsup"
            case .research: return "magnifyingglass"
            case .bar: return "square.and.pencil"
            case .goals: return "flag"
            case .style: return "text.bubble"
            }
        }

        /// Qué se puede hacer con su ejemplo.
        var hint: String {
            switch self {
            case .shifts: return "Toca otro nombre"
            case .kits: return "Toca otra actividad"
            case .mentions: return "Toca qué recordar"
            case .meet: return "Toca el que eligió"
            case .split: return "Suma a alguien"
            case .expiries: return "Toca otra cosa"
            case .things: return "Pregunta por otra"
            case .car: return "Toca para volver"
            case .shopping: return "Toca lo que falta"
            case .loans: return "Toca para pedirlo"
            case .spare: return "Elige cuánto tienes"
            case .tapped: return "Elige o toca la frase"
            case .waze: return "Toca el otro"
            case .manner: return "Pide otra cosa"
            case .hours: return "Toca otro horario"
            case .portrait: return "Toca un dato"
            case .alerts: return "Toca el botón o un color"
            case .apps: return "Toca otra app"
            case .rest: return "Toca otra noche"
            case .school: return "Elige de dónde"
            case .music: return "Elige dónde la escuchas"
            case .reach: return "Elige una forma"
            case .routes: return "Elige una app"
            case .dayPlan: return "Toca una para sacarla"
            case .together: return "Toca otra respuesta"
            case .notice, .noted, .overnight, .done: return "Toca otra"
            case .simple: return "Toca la línea"
            case .lockScreen: return "Toca para adelantar la hora"
            case .copies: return "Toca para moverla"
            case .today: return "Toca un día"
            case .phrases: return "Toca para ver otro"
            case .settings: return "Toca un grupo"
            case .report: return "Toca una parte"
            case .countdown: return "Toca para adelantar la hora"
            case .late: return "Toca para atrasarte más"
            case .places: return "Toca para salir y volver"
            case .repeats: return "Toca los días"
            case .session: return "Toca para detenerla"
            case .look: return "Toca un color"
            case .quietDay: return "Elige una"
            case .modes: return "Toca un modo"
            case .errands: return "Elige una opción"
            case .desk: return "Decide tú"
            case .birthdays: return "Toca el regalo"
            case .topics: return "Elige qué seguir"
            case .opinions: return "Dime qué te pareció"
            case .research: return "Toca para ver otro"
            case .bar: return "Cambia de pestaña"
            case .goals: return "Marca los que hiciste"
            case .style: return "Elige uno"
            }
        }

        /// Dónde se prueba de verdad. Lo demás ya está a la vista en las pestañas.
        var help: Handy.Page? { Handy.Page(rawValue: rawValue) }

        enum Place { case page, focusTab, session, lateDay, dayPlan, settings, help, photo }
        var place: Place? {
            switch self {
            case .waze, .manner, .hours, .portrait, .alerts, .apps, .rest, .school, .music, .routes, .reach, .copies, .phrases, .places, .look, .modes, .birthdays, .topics, .goals, .style: return .page
            case .report, .errands, .tapped, .desk: return .focusTab
            case .things, .car, .shopping, .loans, .spare, .kits, .mentions, .meet, .split, .expiries: return .help
            case .shifts: return .photo
            case .session: return .session
            case .late: return .lateDay
            case .dayPlan: return .dayPlan
            case .settings: return .settings
            case .notice, .noted, .together, .overnight, .done, .simple, .lockScreen, .today, .countdown, .repeats, .quietDay, .opinions, .research, .bar: return nil
            }
        }
    }

    /// Todas, de lo más nuevo a lo más viejo.
    static var features: [Feature] { releases.flatMap(\.features) }

    /// La última build que tiene algo que contar.
    static var current: Int { releases.first?.build ?? 0 }
    /// La que estrenó las conexiones: a quien viene de antes también se le cuentan.
    private static let connections = 63
    private static let key = "focus.v1.newsSeen"

    /// Todo lo que se perdió quien vio por última vez las novedades de la build `seen`, lo más nuevo primero.
    static func features(since seen: Int) -> [Feature] { releases.filter { $0.build > seen }.flatMap(\.features) }

    static func notes(since seen: Int) -> [String] {
        let isAlone = features(since: seen).isEmpty
        return releases.filter { $0.build > seen && (isAlone || !$0.isAside) }.compactMap(\.note)
    }

    /// En la página «Y además» van las últimas. A quien se saltó diez builds le salía un muro de texto; el resto queda en
    /// Ajustes › Novedades.
    static let mostNotes = 3

    static func isPending(seen: Int) -> Bool { seen < current }

    /// Al abrir la app, antes de mostrar nada. Quien todavía no pasó por la bienvenida no viene de otra versión.
    static func prepare(defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: "focus.v1.hasSeenOnboarding") else { return }
        defaults.set(current, forKey: key)
    }

    static func includesConnections(seen: Int) -> Bool { seen < connections }

    /// Las últimas novedades que vio. Se pregunta antes de darlas por vistas.
    static func seen(defaults: UserDefaults = .standard) -> Int {
        #if DEBUG
        // `--whats-new=77`: como quien viene de esa build.
        if let flag = CommandLine.arguments.first(where: { $0.hasPrefix("--whats-new") }) {
            if CommandLine.arguments.contains("--connections-preview") { return connections - 1 }
            return flag.split(separator: "=").last.flatMap { Int($0) } ?? connections
        }
        #endif
        return defaults.integer(forKey: key)
    }

    static func isPending(defaults: UserDefaults = .standard) -> Bool {
        #if DEBUG
        let arguments = CommandLine.arguments
        if arguments.contains(where: { $0.hasPrefix("--whats-new") }) { return !shownInThisRun }
        if arguments.contains("--ui-testing") || AccountLab.requested { return false }
        #endif
        return isPending(seen: defaults.integer(forKey: key))
    }

    static func markSeen(defaults: UserDefaults = .standard) {
        #if DEBUG
        shownInThisRun = true
        #endif
        defaults.set(current, forKey: key)
    }

    #if DEBUG
    private static var shownInThisRun = false
    #endif
}
