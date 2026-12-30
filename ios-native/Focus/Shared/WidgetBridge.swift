import Foundation

/// Puente entre la app y sus widgets. Este archivo se compila en los dos
/// targets (Focus y FocusWidgetExtension), así el formato de lo que comparten
/// no puede desalinearse. Solo Foundation: nada de SwiftUI ni del resto de la app.
///
/// La app es la única que escribe la agenda (`WidgetSnapshot`). El widget la
/// lee, y lo único que escribe es la cola de lo que la persona marcó como
/// hecho fuera de la app (`WidgetCompletion`): un pendiente desde el widget, o
/// un pendiente o un recordatorio desde el botón de un aviso. La app aplica
/// esa cola la próxima vez que se abre.
enum WidgetBridge {
    static let appGroup = "group.me.usefocus.app"
    static let snapshotKey = "widget.snapshot.v2"
    static let completionsKey = "widget.completions.v1"
    /// Formato anterior (solo eventos de hoy). Se borra al escribir el nuevo.
    static let legacySnapshotKey = "widget.events.v1"

    static let todayKind = "FocusTodayWidget"
    static let tasksKind = "FocusTasksWidget"

    /// Un pendiente recién marcado sigue a la vista, tachado, este tiempo:
    /// confirma el toque y permite desmarcarlo si fue un error.
    static let undoWindow: TimeInterval = 8
    /// Un aviso puntual (sin hora de término) sigue a la vista este tiempo.
    static let pointInTimeGrace: TimeInterval = 15 * 60
    /// Una marca que la app nunca llegó a aplicar deja de valer pasado este tiempo.
    static let completionLifetime: TimeInterval = 30 * 86_400

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    // MARK: Enlaces del widget a la app

    /// A dónde lleva un toque en el widget. El sistema entrega estos enlaces
    /// solo a Focus: no hace falta registrar un esquema de URL público.
    enum Link: String, CaseIterable {
        case today, tasks, agenda, capture, session

        var url: URL { URL(string: "focus://widget/\(rawValue)")! }

        init?(url: URL) {
            guard url.scheme == "focus", url.host == "widget" else { return nil }
            self.init(rawValue: url.lastPathComponent)
        }
    }

    // MARK: Agenda compartida

    static func loadSnapshot(from defaults: UserDefaults?) -> WidgetSnapshot? {
        guard let data = defaults?.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Guarda la agenda. Devuelve `true` solo si cambió algo que el widget
    /// muestra: así no se le pide refrescarse por nada.
    @discardableResult
    static func save(_ snapshot: WidgetSnapshot, to defaults: UserDefaults?) -> Bool {
        guard let defaults else { return false }
        if let previous = loadSnapshot(from: defaults), previous.sameContent(as: snapshot) { return false }
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        defaults.set(data, forKey: snapshotKey)
        defaults.removeObject(forKey: legacySnapshotKey)
        return true
    }

    // MARK: Pendientes marcados desde el widget

    static func loadCompletions(from defaults: UserDefaults?) -> [WidgetCompletion] {
        guard let data = defaults?.data(forKey: completionsKey) else { return [] }
        return (try? JSONDecoder().decode([WidgetCompletion].self, from: data)) ?? []
    }

    static func saveCompletions(_ items: [WidgetCompletion], to defaults: UserDefaults?) {
        guard let defaults else { return }
        if items.isEmpty {
            defaults.removeObject(forKey: completionsKey)
        } else if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: completionsKey)
        }
    }

    /// Lo que hace el círculo de un pendiente en el widget: lo marca como
    /// hecho, o lo desmarca si se vuelve a tocar antes de que la app lo aplique.
    static func toggleCompletion(taskID: UUID, owner: String, now: Date, in defaults: UserDefaults?) {
        var items = loadCompletions(from: defaults)
        if let index = items.firstIndex(where: { $0.taskID == taskID && $0.owner == owner && !$0.isEvent }) {
            items.remove(at: index)
        } else {
            items.append(WidgetCompletion(taskID: taskID, owner: owner, at: now))
            // Sin la app abierta la cola solo crece; nunca más de lo razonable.
            if items.count > 200 { items.removeFirst(items.count - 200) }
        }
        saveCompletions(items, to: defaults)
    }

    /// Lo que hace «Hecho» o «Listo» en un aviso: deja la marca en la misma
    /// cola. No alterna: repetirlo no desmarca nada.
    static func mark(id: UUID, owner: String, isEvent: Bool, now: Date, in defaults: UserDefaults?) {
        var items = loadCompletions(from: defaults)
        guard !items.contains(where: { $0.taskID == id && $0.owner == owner && $0.isEvent == isEvent }) else { return }
        items.append(WidgetCompletion(taskID: id, owner: owner, at: now, kind: isEvent ? WidgetCompletion.eventKind : nil))
        if items.count > 200 { items.removeFirst(items.count - 200) }
        saveCompletions(items, to: defaults)
    }

    /// Reparte la cola cuando la app se abre: qué pendientes y recordatorios
    /// de esta cuenta hay que marcar como hechos y qué marcas se quedan
    /// esperando (las de otra cuenta, mientras no caduquen). Las de esta
    /// cuenta siempre salen de la cola: o se aplican, o aquello ya no existe
    /// o ya estaba hecho.
    static func resolve(_ completions: [WidgetCompletion], owner: String, pendingTaskIDs: Set<UUID>,
                        activeEventIDs: Set<UUID> = [],
                        now: Date) -> (apply: [WidgetCompletion], keep: [WidgetCompletion]) {
        var apply: [WidgetCompletion] = []
        var keep: [WidgetCompletion] = []
        for item in completions {
            if item.owner == owner {
                let waiting = item.isEvent ? activeEventIDs.contains(item.taskID) : pendingTaskIDs.contains(item.taskID)
                if waiting, !apply.contains(where: { $0.taskID == item.taskID && $0.isEvent == item.isEvent }) {
                    apply.append(item)
                }
            } else if now.timeIntervalSince(item.at) < completionLifetime {
                keep.append(item)
            }
        }
        return (apply, keep)
    }
}

/// Lo que la app deja a la vista de los widgets: actividades de los próximos
/// días y pendientes sin hacer. Sin notas, lugares ni nada más.
struct WidgetSnapshot: Codable, Equatable {
    struct Event: Codable, Hashable, Identifiable {
        var id: UUID
        var title: String
        var start: Date
        /// Hasta cuándo sigue a la vista. nil: un momento puntual (un aviso).
        var end: Date?
        /// Tipo de actividad (`EventSection.rawValue`): decide color e ícono.
        var kind: String
        /// Se muestra como un momento (solo la hora de inicio): un aviso, o
        /// una actividad cuya duración Focus supuso.
        var pointInTime: Bool
        /// Color del calendario del iPhone del que viene (hex de 6 dígitos).
        var tint: String?
    }

    struct Task: Codable, Equatable, Identifiable {
        var id: UUID
        var title: String
        /// Día en que vence, tal como lo guarda la app.
        var due: Date?
        /// Fecha y hora exactas, si además tiene hora.
        var dueAt: Date?
        /// 0 alta, 1 media, 2 baja.
        var priority: Int
        /// Sin fecha, pero espera un lugar y se pidió ese día: «cuando llegue a la casa». Vale solo ese día.
        var today: Bool
        /// Actividad de la agenda que ya lo representa.
        var linkedEvent: UUID?
        /// Dura varios días («Hotel, hasta el sábado 16»): su último día. Mientras tanto no está atrasada.
        var until: Date? = nil
        /// Cuando termina no queda nada por hacer: un viaje, no «Estudiar, hasta el viernes».
        var ends: Bool? = nil
    }

    /// Cuenta a la que pertenece: un pendiente marcado en el widget solo se
    /// aplica si la app sigue en la misma cuenta.
    var owner: String
    var generatedAt: Date
    var events: [Event]
    var tasks: [Task]
    /// Cómo quiere la persona que Focus la llame. Opcional: el saludo
    /// funciona igual sin nombre.
    var name: String?

    static func empty(owner: String = "", at date: Date = Date()) -> WidgetSnapshot {
        WidgetSnapshot(owner: owner, generatedAt: date, events: [], tasks: [], name: nil)
    }

    func sameContent(as other: WidgetSnapshot) -> Bool {
        owner == other.owner && events == other.events && tasks == other.tasks && name == other.name
    }
}

/// El saludo de Focus, igual en la app, en los widgets y en los avisos.
enum PersonalGreeting {
    enum Moment: Equatable { case morning, afternoon, evening }

    /// Mañana de 5 a 12, tarde hasta las 19 y noche después: los mismos
    /// cortes que usa Focus cuando escribe primero.
    static func moment(at date: Date, calendar: Calendar = .current) -> Moment {
        switch calendar.component(.hour, from: date) {
        case 5..<12: return .morning
        case 12..<19: return .afternoon
        default: return .evening
        }
    }

    /// «Buenos días, Martín» o, sin nombre, «Buenos días».
    static func text(name: String?, at date: Date, calendar: Calendar = .current) -> String {
        let base: String
        switch moment(at: date, calendar: calendar) {
        case .morning: base = "Buenos días"
        case .afternoon: base = "Buenas tardes"
        case .evening: base = "Buenas noches"
        }
        guard let name = preferred(name) else { return base }
        return "\(base), \(name)"
    }

    /// El nombre con que Focus llama a la persona: el que ella escribió en
    /// «Sobre ti», tal cual; si no escribió ninguno, el nombre de pila de su
    /// cuenta. `nil` si pidió que no se use nombre o si no hay ninguno.
    static func resolve(preferred: String?, account: String?) -> String? {
        if let preferred { return self.preferred(preferred) }
        return firstName(account)
    }

    /// Lo que la persona escribió, listo para una frase: sin espacios de más
    /// y con un largo razonable. `nil` si quedó vacío.
    static func preferred(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let words = raw.split(whereSeparator: { $0.isWhitespace || $0.isNewline })
        let joined = String(words.joined(separator: " ").prefix(30)).trimmingCharacters(in: .whitespaces)
        return joined.isEmpty ? nil : joined
    }

    /// El nombre de pila listo para usarse en una frase: sin espacios de más,
    /// sin apellidos y nunca un correo. `nil` si no queda nada que decir.
    static func firstName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("@") else { return nil }
        guard let first = trimmed.split(whereSeparator: { $0.isWhitespace }).first else { return nil }
        let word = String(first.prefix(24))
        guard word.contains(where: \.isLetter) else { return nil }
        // «martin» escrito en minúsculas se saluda como «Martin»; lo demás se respeta.
        return word == word.lowercased() ? word.prefix(1).uppercased() + word.dropFirst() : word
    }
}

struct WidgetCompletion: Codable, Equatable {
    static let eventKind = "event"

    /// Identificador de lo marcado: un pendiente o, si `kind` lo dice, un
    /// recordatorio de la agenda. El nombre se conserva por las marcas ya guardadas.
    var taskID: UUID
    var owner: String
    var at: Date
    /// nil: un pendiente (lo único que marcaba el build 49).
    var kind: String? = nil

    var isEvent: Bool { kind == Self.eventKind }
}

/// Qué se muestra en un momento dado. Funciones puras: el widget las evalúa
/// para cada instante de su línea de tiempo, sin la app abierta.
enum WidgetPlanner {
    struct TaskRow: Equatable, Identifiable {
        enum Status: Equatable {
            /// Vencía un día anterior.
            case overdue
            /// Vencía hoy a una hora que ya pasó.
            case overdueSince(Date)
            /// Vence hoy, con o sin hora.
            case today(Date?)
            /// Sin fecha, prioridad alta.
            case important
            /// Sin fecha, y espera un lugar desde hoy.
            case chosen
        }

        let task: WidgetSnapshot.Task
        /// Recién marcado desde el widget: se ve tachado unos segundos.
        let done: Bool
        let status: Status
        var id: UUID { task.id }

        var isOverdue: Bool {
            switch status {
            case .overdue, .overdueSince: return true
            case .today, .important, .chosen: return false
            }
        }
    }

    /// Momento en que una actividad deja de estar a la vista.
    static func visibleUntil(_ event: WidgetSnapshot.Event) -> Date {
        if let end = event.end, end > event.start { return end }
        return event.start.addingTimeInterval(WidgetBridge.pointInTimeGrace)
    }

    /// Actividades del día de `now` que todavía no terminan, en orden. Un
    /// recordatorio marcado como «Listo» desde su aviso deja de verse de
    /// inmediato, aunque la app todavía no lo haya aplicado.
    static func agenda(_ snapshot: WidgetSnapshot, completions: [WidgetCompletion] = [], now: Date,
                       calendar: Calendar = .current) -> [WidgetSnapshot.Event] {
        let dayStart = calendar.startOfDay(for: now)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else { return [] }
        let finished = Set(completions.filter { $0.isEvent && $0.owner == snapshot.owner }.map(\.taskID))
        return snapshot.events
            .filter { $0.start < dayEnd && visibleUntil($0) > now && !finished.contains($0.id) }
            .sorted(by: eventOrder)
    }

    /// La primera actividad de mañana: lo que se cuenta en un día ya libre.
    static func firstTomorrow(_ snapshot: WidgetSnapshot, now: Date, calendar: Calendar = .current) -> WidgetSnapshot.Event? {
        let dayStart = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: dayStart),
              let after = calendar.date(byAdding: .day, value: 2, to: dayStart) else { return nil }
        return snapshot.events.filter { $0.start >= tomorrow && $0.start < after }.sorted(by: eventOrder).first
    }

    /// Los pendientes de hoy, con el mismo criterio y orden que «Lo importante»
    /// de la pestaña Hoy: atrasados, los que vencen hoy, los de prioridad alta
    /// y los que esperan un lugar. Uno recién marcado en el widget sigue visible,
    /// tachado, durante `undoWindow`; después desaparece aunque la app no se
    /// haya abierto.
    static func tasks(_ snapshot: WidgetSnapshot, completions: [WidgetCompletion], now: Date,
                      calendar: Calendar = .current) -> [TaskRow] {
        let dayStart = calendar.startOfDay(for: now)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? now.addingTimeInterval(86_400)
        let represented = Set(agenda(snapshot, completions: completions, now: now, calendar: calendar).map(\.id))
        let marked = Dictionary(completions.filter { $0.owner == snapshot.owner && !$0.isEvent }.map { ($0.taskID, $0.at) },
                                uniquingKeysWith: { first, _ in first })
        struct Ranked { let row: TaskRow; let tier: Int; let date: Date }
        let ranked: [Ranked] = snapshot.tasks.compactMap { task in
            if let linked = task.linkedEvent, represented.contains(linked) { return nil }
            var done = false
            if let at = marked[task.id] {
                guard now.timeIntervalSince(at) < WidgetBridge.undoWindow else { return nil }
                done = true
            }
            func ranked(_ status: TaskRow.Status, tier: Int, date: Date) -> Ranked {
                Ranked(row: TaskRow(task: task, done: done, status: status), tier: tier, date: date)
            }
            if let due = task.due {
                guard due < dayEnd else { return nil }
                if due < dayStart, let until = task.until {
                    if until >= dayStart { return ranked(.today(nil), tier: 1, date: dayEnd) }
                    if task.ends == true { return nil }
                }
                if due < dayStart { return ranked(.overdue, tier: 0, date: due) }
                if let dueAt = task.dueAt, dueAt < now { return ranked(.overdueSince(dueAt), tier: 0, date: dueAt) }
                // La fecha sin hora da margen hasta el fin del día.
                return ranked(.today(task.dueAt), tier: 1, date: task.dueAt ?? dayEnd)
            }
            if task.priority == 0 { return ranked(.important, tier: 2, date: .distantFuture) }
            // Lo dejó así una app anterior, o es de otro día: ya no es de hoy.
            guard task.today, calendar.isDate(snapshot.generatedAt, inSameDayAs: now) else { return nil }
            return ranked(.chosen, tier: 3, date: .distantFuture)
        }
        return ranked.sorted { a, b in
            if a.tier != b.tier { return a.tier < b.tier }
            if a.date != b.date { return a.date < b.date }
            if a.row.task.priority != b.row.task.priority { return a.row.task.priority < b.row.task.priority }
            let order = a.row.task.title.localizedStandardCompare(b.row.task.title)
            if order != .orderedSame { return order == .orderedAscending }
            return a.row.task.id.uuidString < b.row.task.id.uuidString
        }.map(\.row)
    }

    // MARK: Cuánto falta

    /// Los minutos que faltan, tal como se muestran: de uno en uno los últimos
    /// diez, de 5 en 5 hasta una hora, de 15 en 15 hasta tres y por horas
    /// después. 0 significa «ahora».
    static func displayedMinutes(until start: Date, now: Date) -> Int {
        let minutes = start.timeIntervalSince(now) / 60
        if minutes <= 0.5 { return 0 }
        if minutes < 10 { return max(1, nearest(minutes, step: 1)) }
        if minutes < 60 { return nearest(minutes, step: 5) }
        if minutes < 180 { return nearest(minutes, step: 15) }
        return nearest(minutes, step: 60)
    }

    /// «Ahora», «en 7 min», «en 25 min», «en 1 h 30 min», «en 4 h».
    static func relativeLabel(to start: Date, now: Date) -> String {
        let value = displayedMinutes(until: start, now: now)
        if value == 0 { return "Ahora" }
        if value < 60 { return "en \(value) min" }
        let hours = value / 60, rest = value % 60
        return rest == 0 ? "en \(hours) h" : "en \(hours) h \(rest) min"
    }

    /// Minutos antes del inicio en que `relativeLabel` cambia de texto.
    static let relativeLabelBoundaries: [Double] = {
        var marks: [Double] = stride(from: 0.5, through: 9.5, by: 1).map { $0 }
        marks += stride(from: 12.5, through: 57.5, by: 5).map { $0 }
        marks += stride(from: 67.5, through: 172.5, by: 15).map { $0 }
        marks += stride(from: 210.0, through: 1_410, by: 60).map { $0 }
        return marks
    }()

    /// Instantes en que lo que muestra el widget cambia: empieza o termina una
    /// actividad, cambia el «en 25 min» de la siguiente, vence un pendiente,
    /// se cierra la ventana para desmarcar, o empieza otro día. Siempre
    /// incluye `now`; cubre hasta las 6 de la mañana siguiente, o hasta donde
    /// alcance `limit` (el widget pide otra línea de tiempo al llegar al final).
    static func entryDates(_ snapshot: WidgetSnapshot, completions: [WidgetCompletion], now: Date,
                           calendar: Calendar = .current, limit: Int = 80) -> [Date] {
        let dayStart = calendar.startOfDay(for: now)
        let midnight = calendar.date(byAdding: .day, value: 1, to: dayStart) ?? now.addingTimeInterval(86_400)
        let horizon = midnight.addingTimeInterval(6 * 3_600)
        var dates: Set<Date> = [now, midnight, horizon]
        let upcoming = snapshot.events
            .filter { visibleUntil($0) > now && $0.start < horizon }
            .sorted(by: eventOrder)
        // El «en 25 min» acompaña a la siguiente actividad que aún no empieza:
        // sus cambios de texto solo importan desde que empezó la anterior.
        var previousStart = now
        for event in upcoming {
            dates.insert(event.start)
            dates.insert(visibleUntil(event))
            guard event.start > now else { continue }
            for minutes in relativeLabelBoundaries {
                let mark = event.start.addingTimeInterval(-minutes * 60)
                if mark > previousStart { dates.insert(mark) }
            }
            previousStart = event.start
        }
        for task in snapshot.tasks {
            // Un segundo después: en ese instante ya cuenta como vencido.
            if let due = task.dueAt { dates.insert(due.addingTimeInterval(1)) }
        }
        for item in completions where item.owner == snapshot.owner {
            dates.insert(item.at.addingTimeInterval(WidgetBridge.undoWindow))
        }
        let window = dates.filter { $0 >= now && $0 <= horizon }.sorted()
        return Array(window.prefix(max(2, limit)))
    }

    private static func eventOrder(_ a: WidgetSnapshot.Event, _ b: WidgetSnapshot.Event) -> Bool {
        if a.start != b.start { return a.start < b.start }
        return a.id.uuidString < b.id.uuidString
    }

    /// El múltiplo de `step` más cercano. Justo a medio camino gana el menor:
    /// así, en el instante exacto de un corte (`relativeLabelBoundaries`), el
    /// texto ya es el nuevo y la entrada de ese instante no nace atrasada.
    private static func nearest(_ value: Double, step: Double) -> Int {
        Int((value / step - 0.5).rounded(.up) * step)
    }
}
