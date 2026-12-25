import Foundation

/// La hoja «Se me atrasó todo», con lo que ya se sabe al abrirla.
struct LateDayStart: Identifiable, Equatable {
    /// Cuándo la cerró sin cambiar nada: ese día Hoy no se la ofrece otra vez.
    static let closedKey = "focus.v1.lateDayClosedOn"
    let id = UUID()
    var pace = LateDay.Pace.now
    /// Lo que cambió en el mismo mensaje («…y el gimnasio a las 8»): esa hora la eligió la persona.
    var keeps: Set<UUID> = []
}

/// «Se me atrasó todo», «voy 40 minutos tarde», «me desocupo en media hora»: el servidor manda «ahora», «+40» o «en 30».
enum LateAsk {
    static func isLate(key: String) -> Bool { AboutMe.fold(key).replacingOccurrences(of: " ", with: "_").hasPrefix("dia_atrasado") }

    static func pace(_ value: String) -> LateDay.Pace {
        let text = AboutMe.fold(value).trimmingCharacters(in: .whitespaces)
        guard let minutes = Int(text.filter(\.isNumber)), (1...720).contains(minutes) else { return .now }
        return text.hasPrefix("+") ? .push(by: minutes) : .resume(after: minutes)
    }
}

extension FocusDataStore {
    /// Cómo puede quedar lo que falta de hoy.
    func lateDay(_ pace: LateDay.Pace = .now, choices: [UUID: LateDay.Choice] = [:], now: Date = NovaResponder.referenceNow) -> LateDay {
        LateDay.plan(events: agendaWithSystemEvents, about: aboutMe, pace: pace, choices: choices, doing: doing(now: now), now: now)
    }

    /// Lo que está haciendo con una sesión de foco, y cuándo termina.
    private func doing(now: Date) -> (id: UUID?, until: Date)? {
        guard let session = focusSession, !session.isOver(at: now) else { return nil }
        return (session.eventID, session.end(at: now))
    }

    /// Deja el día así. Todo vuelve atrás con un solo «Deshacer».
    @discardableResult
    func applyLateDay(_ plan: LateDay, fromAssistant: Bool = false, calendar: Calendar = .current) -> Bool {
        // Lo que ya venía repitiéndose tiene su regla antes de guardar un cambio.
        if repeatRules == nil { fillSeries(now: plan.now) }
        // Mientras la hoja estaba abierta algo pudo cambiar o borrarse en otro lado: solo se le pone su hora nueva.
        func current(_ wanted: FocusEvent, _ change: (inout FocusEvent) -> Void) -> FocusEvent? {
            guard var event = events.first(where: { $0.id == wanted.id }) else { return nil }
            change(&event)
            return event
        }
        let moved = plan.moved.compactMap { wanted in current(wanted) { ($0.startTime, $0.endTime, $0.status) = (wanted.startTime, wanted.endTime, .scheduled) } }
        let done = plan.completed.compactMap { wanted in current(wanted) { $0.status = .done } }
        let dropped = Set(plan.dropped.map(\.id)).intersection(events.map(\.id))
        guard !moved.isEmpty || !done.isEmpty || !dropped.isEmpty else { return false }
        let before = Dictionary(events.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard let change = changeSeries(repeatRules ?? [], replacing: moved + done, removing: dropped) else { return false }
        // La tarea que se hace en ese rato se va de día con él.
        var waiting: [FocusTask] = []
        for event in moved {
            guard let old = before[event.id], !calendar.isDate(old.startTime, inSameDayAs: event.startTime) else { continue }
            for task in tasks where event.linkedTaskIds.contains(task.id) && task.linkedEventId == event.id && !task.done {
                guard let due = task.dueDate, calendar.isDate(due, inSameDayAs: old.startTime) else { continue }
                var later = task
                later.dueDate = calendar.startOfDay(for: event.startTime)
                if updateTask(later) { waiting.append(task) }
            }
        }
        keepUndo("Ordené tu día", series: change, fromAssistant: fromAssistant, seconds: 20,
                 accepted: waiting.isEmpty ? nil : AcceptedProposal(id: "", tasks: waiting))
        HapticManager.shared.success()
        return true
    }

    /// Pidió conversando que se le ordene el día: se abre la hoja con la propuesta. Dice qué va a ver.
    func takeLateDay(_ value: String, now: Date = NovaResponder.referenceNow) -> String {
        let pace = LateAsk.pace(value), plan = lateDay(pace, now: now)
        guard plan.hasSomethingToMove || !plan.earlier.isEmpty else {
            return plan.today.isEmpty ? "Hoy no te queda nada en la agenda." : "Lo que te queda hoy tiene su hora: no moví nada."
        }
        lateDayAsked = LateDayStart(pace: pace)
        guard plan.hasSomethingToMove else { return "Hoy ya no te queda nada por correr. Si algo de más temprano te faltó, súmalo y le busco un rato." }
        return "Te muestro cómo puede quedar tu día. Lo dejas así con un toque."
    }
}
