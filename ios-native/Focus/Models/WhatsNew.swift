import Foundation

/// Lo que cambió en cada actualización, contado por Focus. Se muestra una vez, al abrir la app ya
/// actualizada, a quien ya la usaba; quien recién llega ve la bienvenida. Después queda en
/// Ajustes › Novedades.
///
/// **Cada build que se reparte agrega aquí su entrada** (pedido del dueño, 24-12-2026). Si falta,
/// `testEveryBuildTellsWhatChanged` falla.
@MainActor
enum WhatsNew {
    struct Release: Identifiable {
        /// La build que lo estrena.
        let build: Int
        /// Vacío si la build solo corrige algo: lo cuenta la nota.
        var features: [Feature] = []
        /// Algo más que contar, sin su propia tarjeta.
        var note: String?
        var id: Int { build }
    }

    /// De lo más nuevo a lo más viejo.
    static let releases = [
        Release(build: 89, features: [.look]),
        Release(build: 88, features: [.voice],
                note: "Además, la barra que se mueve mientras busco algo ya no va a tirones, y el despertador que ya sonó no queda como vencido en Hoy."),
        Release(build: 87, features: [.quietDay]),
        Release(build: 86, features: [.modes]),
        Release(build: 85, features: [.errands]),
        Release(build: 84, features: [.desk]),
        Release(build: 83, features: [.birthdays]),
        Release(build: 82, features: [.topics]),
        Release(build: 81, features: [.opinions]),
        Release(build: 80, features: [.research]),
        Release(build: 79, note: "Corregí las alarmas: en algunos iPhone, la primera que me pedías no quedaba puesta. Y cuando te escribo durante el día, es con algo que puedas usar, no con datos curiosos."),
        Release(build: 78, features: [.bar],
                note: "Desde ahora te cuento qué cambió en cada actualización. También queda en Ajustes › Novedades."),
        Release(build: 77, note: "Las alarmas insisten hasta que respondes, y si falta el permiso para que suenen, te lo digo. Además, si no tienes nada en la agenda, Hoy te lo dice primero."),
        Release(build: 75, features: [.goals, .style],
                note: "Además, si una actividad tiene lugar, te aviso a qué hora salir según el tráfico: lo activas en Hoy. Puedes mandarme la foto de una invitación o de un horario y te propongo lo que tenga fecha. En la pantalla de bloqueo ves lo que estás haciendo y qué sigue, miro el pronóstico antes de recomendarte un día, y puedes hablarme con Siri, con el botón de acción o desde el Centro de control."),
    ]

    enum Feature: String, Hashable {
        case look, voice, quietDay, modes, errands, desk, birthdays, topics, opinions, research, bar, goals, style

        var title: String {
            switch self {
            case .look: return "Focus en tu color"
            case .voice: return "Tu día en voz alta"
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
            case .look: return "Siete colores para la app y los widgets, y un ícono que haga juego en tu pantalla de inicio."
            case .voice: return "En medio minuto te cuento qué tienes y qué conviene mover. Toca «Escuchar» en Hoy. En Ajustes puedes pedirme que te lo cuente al despertar."
            case .quietDay: return "Cuando no tienes nada en la agenda, Hoy te propone qué avanzar, te muestra lo que viene en la semana y te deja a un toque lo que puedes pedirme."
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
            case .look: return "paintpalette"
            case .voice: return "speaker.wave.2"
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

        /// Lo demás ya está a la vista en las pestañas: ahí no hay nada que abrir.
        var opensPage: Bool { [.look, .modes, .birthdays, .topics, .goals, .style].contains(self) }
    }

    /// La última build que tiene algo que contar.
    static var current: Int { releases.first?.build ?? 0 }
    /// La que estrenó las conexiones: a quien viene de antes también se le cuentan.
    private static let connections = 63
    private static let key = "focus.v1.newsSeen"
    /// Más tarjetas que estas no se leen: lo más viejo queda en Ajustes › Novedades.
    static let limit = 8

    /// Lo que se perdió quien vio por última vez las novedades de la build `seen`.
    static func features(since seen: Int) -> [Feature] {
        Array(releases.filter { $0.build > seen }.flatMap(\.features).prefix(limit))
    }

    static func notes(since seen: Int) -> [String] {
        let shown = features(since: seen)
        return releases.filter { $0.build > seen && $0.features.allSatisfy(shown.contains) }.compactMap(\.note)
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
