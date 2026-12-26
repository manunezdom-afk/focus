import AppIntents
import Foundation

// Lo que se le puede pedir a Focus sin abrirlo: con Siri, desde Atajos, con el botón de acción
// o desde el Centro de control. Se compila en la app y en la extensión de widgets, que dibuja el control.

/// Un pedido hecho desde fuera, esperando que la app esté lista para atenderlo.
enum FocusAsk: Equatable {
    /// Enviarlo tal cual.
    case say(String)
    /// Abrir Hoy y empezar a escuchar.
    case listen
    /// Abrir la sesión de foco: la que está corriendo, o la hoja para empezar una.
    case session
}

@MainActor
final class FocusAskInbox: ObservableObject {
    static let shared: FocusAskInbox = {
        let inbox = FocusAskInbox()
        #if DEBUG
        // `--ask-preview=listen` o `--ask-preview=<pedido>`: como si viniera de Siri.
        if CommandLine.arguments.contains("--ui-testing"),
           let ask = CommandLine.arguments.first(where: { $0.hasPrefix("--ask-preview=") })?.dropFirst(14) {
            inbox.receive(ask == "listen" ? .listen : ask == "session" ? .session : .say(ask.precomposedStringWithCanonicalMapping))
        }
        #endif
        return inbox
    }()
    @Published private(set) var pending: FocusAsk?
    private var receivedAt = Date.distantPast

    func receive(_ ask: FocusAsk, at date: Date = Date()) {
        receivedAt = date
        pending = ask
    }

    /// Se atiende una sola vez. Uno viejo, que esperó a que la persona entrara a su cuenta, ya no viene al caso.
    func take(now: Date = Date()) -> FocusAsk? {
        defer { pending = nil }
        return now.timeIntervalSince(receivedAt) < 600 ? pending : nil
    }
}

struct TellFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Dile algo a Focus"
    static let description: IntentDescription? = IntentDescription("Dile lo que tienes que hacer, pregúntale algo o pídele un plan. Focus se abre con tu pedido ya enviado.")
    static let openAppWhenRun: Bool = true

    @Parameter(title: "Mensaje", description: "Lo que quieres decirle.", requestValueDialog: "¿Qué le digo a Focus?")
    var message: String

    init() {}
    init(message: String) { self.message = message }

    static var parameterSummary: some ParameterSummary { Summary("Decirle a Focus \(\.$message)") }

    @MainActor
    func perform() async throws -> some IntentResult {
        let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
        FocusAskInbox.shared.receive(text.isEmpty ? .listen : .say(String(text.prefix(2_000))))
        return .result()
    }
}

struct TalkToFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Hablar con Focus"
    static let description: IntentDescription? = IntentDescription("Abre Focus y empieza a escuchar, para dictarle lo que quieras.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        FocusAskInbox.shared.receive(.listen)
        return .result()
    }
}

struct StartSessionIntent: AppIntent {
    static let title: LocalizedStringResource = "Empezar una sesión de foco"
    static let description: IntentDescription? = IntentDescription("Abre Focus con todo listo para concentrarte un rato: eliges en qué y cuánto, y empieza.")
    static let openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        FocusAskInbox.shared.receive(.session)
        return .result()
    }
}

struct TodayInFocusIntent: AppIntent {
    static let title: LocalizedStringResource = "Qué tengo hoy"
    static let description: IntentDescription? = IntentDescription("Te dice lo que te queda de hoy en tu agenda y tus tareas.")
    static let openAppWhenRun: Bool = false
    /// Con el iPhone bloqueado, tu día no se le lee a cualquiera.
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let defaults = WidgetBridge.defaults
        let text = SpokenDay.text(WidgetBridge.loadSnapshot(from: defaults), completions: WidgetBridge.loadCompletions(from: defaults), now: Date())
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

/// Lo que queda de hoy, dicho en voz alta. Lee lo mismo que los widgets.
enum SpokenDay {
    /// Más cosas que estas no se retienen de oído.
    private static let limit = 5

    static func text(_ snapshot: WidgetSnapshot?, completions: [WidgetCompletion] = [], now: Date, calendar: Calendar = .current) -> String {
        guard let snapshot else { return "Abre Focus una vez para que pueda leer tu día." }
        let agenda = WidgetPlanner.agenda(snapshot, completions: completions, now: now, calendar: calendar)
        let running = agenda.filter { $0.start <= now }, next = agenda.filter { $0.start > now }
        let tasks = WidgetPlanner.tasks(snapshot, completions: completions, now: now, calendar: calendar).filter { !$0.done }
        var parts: [String] = []
        if let current = running.last {
            let end = current.end.flatMap { $0 > now && !current.pointInTime ? ", hasta \(clock($0, calendar))" : nil } ?? ""
            parts.append(closed("Ahora tienes \(current.title)\(end)"))
        }
        if !next.isEmpty {
            let names = next.prefix(limit).map { "\($0.title) a \(clock($0.start, calendar))" }
            let rest = next.count - names.count
            parts.append(closed("\(running.isEmpty ? "Hoy te queda" : "Después te queda")\(next.count == 1 ? "" : "n") \(list(names, rest: rest))"))
        }
        if !tasks.isEmpty {
            let names = tasks.prefix(3).map(\.task.title)
            parts.append("\(parts.isEmpty ? "No te queda nada en la agenda, pero tienes" : "Además, tienes") \(tasks.count == 1 ? "una tarea" : "\(tasks.count) tareas"): \(list(names, rest: tasks.count - names.count)).")
        }
        if parts.isEmpty { parts.append("No te queda nada para hoy.") }
        if next.isEmpty, let tomorrow = WidgetPlanner.firstTomorrow(snapshot, now: now, calendar: calendar) {
            parts.append(closed("Mañana partes con \(tomorrow.title) a \(clock(tomorrow.start, calendar))"))
        }
        return parts.joined(separator: " ")
    }

    /// «p. m.» ya trae su punto.
    private static func closed(_ text: String) -> String { text.hasSuffix(".") ? text : text + "." }

    private static func list(_ names: [String], rest: Int) -> String {
        if rest > 0 { return names.joined(separator: ", ") + " y \(rest) más" }
        guard let last = names.last, names.count > 1 else { return names.first ?? "" }
        // «Leer e ir a clases»: la y cambia antes de una i.
        let and = last.range(of: "^(?:i|hi(?!e))", options: [.regularExpression, .caseInsensitive]) == nil ? "y" : "e"
        return names.dropLast().joined(separator: ", ") + " \(and) \(last)"
    }

    /// «las 9:30» o «la 1:15», con el reloj de 12 o 24 horas del iPhone.
    static func clock(_ date: Date, _ calendar: Calendar) -> String {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = calendar.timeZone
        if let locale = calendar.locale { style.locale = locale }
        let text = date.formatted(style)
        let hour = text.prefix(while: \.isNumber)
        return (hour == "1" || hour == "01" ? "la " : "las ") + text
    }
}

#if !FOCUS_WIDGET_EXTENSION
/// Lo que Siri y Atajos ofrecen solos, sin que la persona tenga que armar nada.
struct FocusShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TellFocusIntent(),
                    phrases: ["Dile a \(.applicationName)", "Pídele a \(.applicationName)", "Pregúntale a \(.applicationName)",
                              "Anota en \(.applicationName)", "Agenda en \(.applicationName)"],
                    shortTitle: "Dile algo", systemImageName: "text.bubble")
        AppShortcut(intent: TalkToFocusIntent(),
                    phrases: ["Hablar con \(.applicationName)", "Habla con \(.applicationName)", "Quiero hablar con \(.applicationName)"],
                    shortTitle: "Hablar", systemImageName: "mic")
        AppShortcut(intent: StartSessionIntent(),
                    phrases: ["Empieza una sesión de foco en \(.applicationName)", "Quiero concentrarme con \(.applicationName)", "Sesión de foco en \(.applicationName)"],
                    shortTitle: "Sesión de foco", systemImageName: "timer")
        AppShortcut(intent: TodayInFocusIntent(),
                    phrases: ["Qué tengo hoy en \(.applicationName)", "Qué me queda hoy en \(.applicationName)", "Mi día en \(.applicationName)"],
                    shortTitle: "Qué tengo hoy", systemImageName: "calendar")
    }
}
#endif
