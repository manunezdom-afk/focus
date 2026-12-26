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
        /// Algo más que contar, sin su propia página.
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
        Release(build: 107, note: "Cuando me pides algo, lo que enviaste se va de la barra al instante y la respuesta aparece en su lugar, sin montarse sobre lo demás: en Hoy, en Tareas, en Agenda y en la conversación. Las páginas cambian sin que sus letras se crucen. Al elegir un lugar, «Buscar otro» te deja la lista que ya había encontrado. Y con la letra grande del iPhone, el día, la hora y el aviso de un evento se leen enteros."),
        Release(build: 106, note: "Cuando algo se repite, te pregunto una vez si quieres que te avise antes, y tu respuesta vale para siempre. Si dices que no, no insisto. Para lo que se hace en el momento, como regar las plantas o pagar una cuenta, ya no lo ofrezco. Además, al bajar por una página, pasar el dedo por encima de un interruptor no lo cambia."),
        Release(build: 105, note: "Con el iPhone ocupado, un toque corto en el micrófono ya no corta tu dictado. En la conversación, la respuesta ya no sale encima de «Preparando tu respuesta…». Y con la letra grande, los títulos y los nombres de las páginas se leen enteros."),
        Release(build: 104, note: "El camino del sol y el de la luna ya no se borran al salir de Hoy y volver, y sus horas se leen mejor. Con la letra grande del iPhone, los botones se leen enteros: «Agendar» ya no se parte en dos."),
        Release(build: 103, note: "Si tienes el día libre y es el cumpleaños de alguien, el camino del sol ya no desaparece de Hoy: quedaba un espacio en blanco."),
        Release(build: 102, features: [.today, .phrases],
                note: "Los avisos cortos que salen arriba se leen completos, y duran lo que toma leerlos. Con la letra grande del iPhone, el nombre de tu sesión de foco ya no se corta. Y al elegir otra hora, la página tiene los colores del resto de Focus."),
        Release(build: 101, note: "Al cambiar el tema en Ajustes, todo lo que abras desde ahí ya sale con el nuevo. Y si tu sesión se cerró y en este iPhone no quedaba nada guardado, Hoy te dice cómo recuperar tu día en vez de quedarse cargando."),
        Release(build: 100, note: "Cuando el iPhone pasa de claro a oscuro, o lo cambias en Ajustes, el título de la página ya no se pierde en el fondo. Antes de cerrar sesión o desconectar algo, la pregunta sale al centro y siempre con «Cancelar». Y con la letra más grande del iPhone, los nombres tienen más lugar."),
        Release(build: 99, features: [.settings]),
        Release(build: 98, note: "Con la letra más grande del iPhone, los dibujos de la pestaña Focus ya no chocan con el texto. Y si lo que te averigüé no es una compra, como un arriendo o un viaje, te ofrezco agendar un rato para verlo."),
        Release(build: 97, features: [.report],
                note: "Un día sin nada en la agenda se ve más despejado, con el camino del sol y por dónde va. Y si algo no sale, te digo qué pasó y qué puedes hacer."),
        Release(build: 96, features: [.countdown]),
        Release(build: 95, note: "Si te saltaste actualizaciones, ahora te muestro todo lo que te perdiste, cada cosa con su ejemplo. Y puedes ver las novedades de siempre, una por una, en Ajustes › Novedades.", isAside: true),
        Release(build: 94, features: [.late]),
        Release(build: 93, features: [.places]),
        Release(build: 92, features: [.repeats]),
        Release(build: 91, features: [.session]),
        Release(build: 90, note: "Cada vez que Focus se actualice, lo nuevo llega así: con un ejemplo que se mueve y que puedes tocar. Y saqué la voz que leía tu día.", isAside: true),
        Release(build: 89, features: [.look]),
        Release(build: 88, note: "La barra que se mueve mientras busco algo ya no va a tirones, y el despertador que ya sonó no queda como vencido en Hoy."),
        Release(build: 87, features: [.quietDay]),
        Release(build: 86, features: [.modes]),
        Release(build: 85, features: [.errands]),
        Release(build: 84, features: [.desk]),
        Release(build: 83, features: [.birthdays]),
        Release(build: 82, features: [.topics]),
        Release(build: 81, features: [.opinions]),
        Release(build: 80, features: [.research]),
        Release(build: 79, note: "Corregí las alarmas: en algunos iPhone, la primera que me pedías no quedaba puesta. Y cuando te escribo durante el día, es con algo que puedas usar, no con datos curiosos."),
        Release(build: 78, features: [.bar]),
        Release(build: 77, note: "Las alarmas insisten hasta que respondes, y si falta el permiso para que suenen, te lo digo. Además, si no tienes nada en la agenda, Hoy te lo dice primero."),
        Release(build: 75, features: [.goals, .style],
                note: "Además, si una actividad tiene lugar, te aviso a qué hora salir según el tráfico: lo activas en Hoy. Puedes mandarme la foto de una invitación o de un horario y te propongo lo que tenga fecha. En la pantalla de bloqueo ves lo que estás haciendo y qué sigue, miro el pronóstico antes de recomendarte un día, y puedes hablarme con Siri, con el botón de acción o desde el Centro de control."),
    ]

    enum Feature: String, Hashable, Identifiable {
        case today, phrases, settings, report, countdown, late, places, repeats, session, look, quietDay, modes, errands, desk, birthdays, topics, opinions, research, bar, goals, style
        var id: String { rawValue }

        var title: String {
            switch self {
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
            case .today: return "Lo de mañana y los días que vienen está en Agenda, cada cosa en su día. Y lo que conviene decidir o preparar con tiempo, como un cumpleaños que se acerca, está en la pestaña Focus."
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

        var symbol: String {
            switch self {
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
            case .errands: return "bag"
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
        enum Place { case page, focusTab, session, lateDay, settings }
        var place: Place? {
            switch self {
            case .phrases, .places, .look, .modes, .birthdays, .topics, .goals, .style: return .page
            case .report, .errands, .desk: return .focusTab
            case .session: return .session
            case .late: return .lateDay
            case .settings: return .settings
            case .today, .countdown, .repeats, .quietDay, .opinions, .research, .bar: return nil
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
