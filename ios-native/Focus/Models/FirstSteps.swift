import Foundation

/// Los primeros pasos de quien llega a Focus: una lista corta que se tacha
/// sola. No guarda progreso propio; cada paso se lee del estado real de la
/// app, así nunca queda marcado algo que no pasó.
struct FirstSteps: Equatable {
    enum Step: String, CaseIterable, Identifiable {
        /// Guardar la primera tarea o actividad, por cualquier vía.
        case capture
        /// Decirle a Focus cómo llamarla (o que prefiere que no use nombre).
        case name
        /// Contestar un par de preguntas para que Focus la conozca.
        case know
        /// Ver el calendario del iPhone junto a lo de Focus.
        case calendar
        /// Dejar que el iPhone avise antes de cada actividad.
        case reminders
        /// Ver, con sus ejemplos, todo lo que hace Focus.
        case tour
        /// Crear la cuenta que enciende la conversación con Focus.
        case account

        var id: String { rawValue }
    }

    /// Con esto Focus ya propone distinto. El resto se contesta cuando quiera.
    static let enoughTopics = 3

    /// Pasos que aplican a esta persona, en el orden en que se muestran.
    let steps: [Step]
    private let done: Set<Step>

    /// `asksName`: el nombre es un paso solo si la cuenta no trae uno.
    /// `nameAnswered`: la persona ya dijo cómo llamarla o que prefiere que no
    /// se use nombre.
    init(hasSavedSomething: Bool, calendarConnected: Bool, remindersReady: Bool, hasAccount: Bool,
         asksName: Bool = false, nameAnswered: Bool = false, topicsAnswered: Int? = nil, tourSeen: Bool? = nil) {
        var steps: [Step] = [.capture, .calendar, .reminders]
        // Va después de guardar lo primero: antes de pedir nada, que pruebe la app.
        if asksName { steps.insert(.name, at: 1) }
        // Con la memoria apagada no se ofrece.
        if topicsAnswered != nil { steps.insert(.know, at: asksName ? 2 : 1) }
        if tourSeen != nil { steps.append(.tour) }
        // La cuenta solo es un paso para quien empezó sin ella, y va al final:
        // acaba de elegir no crearla y lo primero es que pruebe la app.
        if !hasAccount { steps.append(.account) }
        self.steps = steps
        var done: Set<Step> = []
        if nameAnswered { done.insert(.name) }
        if let topicsAnswered, topicsAnswered >= Self.enoughTopics { done.insert(.know) }
        if hasSavedSomething { done.insert(.capture) }
        if calendarConnected { done.insert(.calendar) }
        if remindersReady { done.insert(.reminders) }
        if tourSeen == true { done.insert(.tour) }
        self.done = done
    }

    var completedCount: Int { steps.filter(done.contains).count }
    var isComplete: Bool { completedCount == steps.count }
    /// El primer paso sin hacer: es el único que se muestra desplegado.
    var next: Step? { steps.first { !done.contains($0) } }

    func isDone(_ step: Step) -> Bool { done.contains(step) }
}

/// Dónde se recuerda si la lista se muestra. Es del iPhone, no de la cuenta:
/// quien ya la ocultó no la vuelve a ver al iniciar sesión.
enum FirstStepsStorage {
    static let activeKey = "focus.v1.firstSteps.active"
    static let hiddenKey = "focus.v1.firstSteps.hidden"
    /// Ya vio pasar las novedades una por una.
    static let tourKey = "focus.v1.firstSteps.tour"

    /// Se llama al terminar la bienvenida (la primera vez o al repetirla).
    static func activate(in defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: activeKey)
        defaults.set(false, forKey: hiddenKey)
    }
}

/// Frases de ejemplo que enseñan cómo hablarle a Focus. Cada una muestra un
/// tipo distinto de cosa: una actividad con hora, un pendiente con plazo y un
/// aviso. Llevan la hora completa para que no dependan de una aclaración.
enum FocusExamples {
    static let prompts = [
        "Mañana tengo fútbol a las 8 de la noche",
        "El viernes entrego el informe",
        "Acuérdame llamar a mi mamá a las 6 de la tarde",
    ]
}
