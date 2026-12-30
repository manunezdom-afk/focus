import Foundation

/// En qué se va a concentrar: algo que escribe, una tarea o lo que ya tiene en la agenda.
struct SessionDraft: Equatable, Identifiable {
    enum Source: Equatable { case free, event(UUID), task(UUID) }

    let id = UUID()
    var title = ""
    var source = Source.free
    /// `nil`: lo que eligió la última vez.
    var minutes: Int?
    var rests: Bool?

    private static let minutesKey = "focus.v2.sessionMinutes", restsKey = "focus.v2.sessionRests"
    /// Lo que eligió la última vez.
    static var usual: (minutes: Int, rests: Bool) {
        get {
            let known = UserDefaults.standard
            return ((known.object(forKey: minutesKey) as? Int) ?? FocusSession.usual, (known.object(forKey: restsKey) as? Bool) ?? true)
        }
        set {
            UserDefaults.standard.set(newValue.minutes, forKey: minutesKey)
            UserDefaults.standard.set(newValue.rests, forKey: restsKey)
        }
    }
}

/// La sesión de foco y la agenda. El rato queda reservado desde que empieza, y al terminar queda como de verdad fue.
extension FocusDataStore {
    var sessions: FocusSessionCenter { .shared }

    /// La que está corriendo, detenida o recién terminada, si la empezó esta cuenta.
    var focusSession: FocusSession? { sessions.session.flatMap { $0.owner == widgetOwner && !$0.isClosed ? $0 : nil } }

    /// `nil`: no se pudo guardar. Si había otra corriendo, esa termina ahora.
    @discardableResult
    func startSession(_ draft: SessionDraft, minutes: Int, rests: Bool, now: Date = Date()) -> FocusSession? {
        if sessions.session != nil {
            sessions.change(.close, now: now)
            settleSession(now: now)
        }
        let agenda = agendaWithSystemEvents, title = Self.sessionTitle(draft.title)
        let session: FocusSession
        if case .event(let id) = draft.source, let event = agenda.first(where: { $0.id == id }) {
            // Ese rato ya está en su agenda: no se le agrega otro ni se le cambia la hora.
            session = FocusSession(owner: widgetOwner, title: event.title, kind: event.section.rawValue, startedAt: now,
                                   parts: FocusSession.split(minutes, rests: rests), eventID: id)
        } else {
            let task: UUID? = if case .task(let id) = draft.source { id } else { nil }
            let section = NovaResponder.guessSection(for: title) ?? .foco
            var new = FocusSession(owner: widgetOwner, title: title, kind: section.rawValue, startedAt: now,
                                   parts: FocusSession.split(minutes, rests: rests), taskID: task)
            let event = FocusEvent(title: title, startTime: Self.wholeMinute(now), endTime: Self.wholeMinute(new.end(at: now)), section: section,
                                   linkedTaskIds: task.map { [$0] } ?? [], reminderOffsets: [])
            guard addEvent(event) else { return nil }
            (new.eventID, new.ownsEvent) = (event.id, true)
            session = new
        }
        var ready = session
        ready.progress = sessionProgress(session, now: now)
        let end = ready.end(at: now)
        let next = WidgetFeed.activity(agendaWithSystemEvents).filter { $0.id != ready.eventID && $0.start >= Self.wholeMinute(end) && $0.start.timeIntervalSince(end) < 12 * 3600 }
            .min { $0.start < $1.start }
        sessions.start(ready, next: next, onLockScreen: settings.liveActivityOn)
        syncWidgetSnapshot()
        return ready
    }

    /// Deja la agenda como fue la sesión: si la detuvo, terminó más tarde; si la cortó, antes; y si fueron un par de minutos,
    /// no pasó. Se llama con cada cambio y al volver a Focus: pudo terminar desde la pantalla de bloqueo.
    func settleSession(now: Date = Date()) {
        sessions.catchUp(now: now)
        guard let session = sessions.session, session.owner == widgetOwner else { return }
        if session.ownsEvent, let event = events.first(where: { $0.id == session.eventID }), abs(event.startTime.timeIntervalSince(session.startedAt)) < 60 {
            if session.endedAt != nil, session.elapsed(at: now) < FocusSession.least {
                deleteEvent(event.id)
            } else if !session.isPaused {
                let end = max(Self.wholeMinute(session.end(at: now)), event.startTime.addingTimeInterval(60))
                if event.endTime != end {
                    var event = event
                    event.endTime = end
                    updateEvent(event)
                }
            }
        }
        if session.isClosed { sessions.forget() }
        syncWidgetSnapshot()
    }

    /// Al seguir una que ya había terminado, su rato vuelve a la agenda si se había ido.
    func continueSession(extraMinutes: Int = 0, now: Date = Date()) {
        guard let session = focusSession, session.endedAt != nil else { return }
        if extraMinutes > 0 { sessions.extend(by: extraMinutes, now: now) } else { sessions.reopen(now: now) }
        if let session = focusSession, session.ownsEvent, !events.contains(where: { $0.id == session.eventID }) {
            let event = FocusEvent(title: session.title, startTime: Self.wholeMinute(session.startedAt), endTime: Self.wholeMinute(session.end(at: now)),
                                   section: EventSection(rawValue: session.kind) ?? .foco, linkedTaskIds: session.taskID.map { [$0] } ?? [], reminderOffsets: [])
            if addEvent(event) { sessions.note { $0.eventID = event.id } }
        }
        settleSession(now: now)
    }

    /// Otra cuenta en este iPhone: sus avisos y su lugar en la pantalla de bloqueo no son de quien entra.
    func leaveSession() {
        guard let session = sessions.session, session.owner != widgetOwner else { return }
        sessions.forget()
    }

    // MARK: Su meta

    /// La meta que avanza con esta sesión, y cuántas veces lleva contándola.
    func sessionGoal(_ session: FocusSession, now: Date = Date()) -> (progress: Goals.Progress, count: Int)? {
        goalProgress(now: now).lazy.compactMap { item in
            if item.done.contains(where: { $0.id == session.eventID }) { return (item, item.done.count) }
            return item.planned.contains { $0.id == session.eventID } ? (item, item.done.count + 1) : nil
        }.first
    }

    private func sessionProgress(_ session: FocusSession, now: Date) -> String? {
        sessionGoal(session, now: now).map { Self.sessionProgress($0.count, of: $0.progress.goal.perWeek) }
    }

    static func sessionProgress(_ count: Int, of target: Int) -> String {
        if count == target { return "Cumpliste tu meta de la semana: \(count) de \(target)." }
        return count > target ? "Llevas \(count) esta semana, y tu meta era \(target)." : "Llevas \(count) de \(target) esta semana."
    }

    // MARK: Detalles

    static func sessionTitle(_ text: String) -> String {
        let clean = text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        guard !clean.isEmpty else { return FocusSession.untitled }
        return String((clean.prefix(1).uppercased() + clean.dropFirst()).prefix(80))
    }

    /// La agenda va en minutos: con los segundos, la sesión chocaría con lo que empieza justo cuando termina.
    private static func wholeMinute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }

    /// Lo que se le ofrece al abrir la hoja: lo que ya tiene a esta hora, sus metas y sus tareas, primero las de hoy.
    func sessionIdeas(now: Date = Date()) -> [SessionDraft] {
        var ideas: [SessionDraft] = [], seen = Set<String>()
        func add(_ title: String, _ source: SessionDraft.Source) {
            guard seen.insert(PersonalHabits.normalized(title)).inserted else { return }
            ideas.append(SessionDraft(title: title, source: source))
        }
        let current = agendaWithSystemEvents.filter { $0.status != .done && $0.status != .cancelled && $0.isReminder != true && $0.startTime <= now && $0.lastsUntil > now }
            .max { $0.startTime < $1.startTime }
        if let current { add(current.title, .event(current.id)) }
        for item in goalProgress(now: now).sorted(by: { $0.missing > $1.missing }).prefix(2) where [.foco, .estudio, .entrenamiento].contains(item.goal.section) {
            add(item.goal.block.replacingOccurrences(of: "Avanzar: ", with: ""), .free)
        }
        let calendar = Calendar.current
        let mine = tasks.filter { !$0.done && $0.parentTaskId == nil && ($0.dueDate == nil || $0.isForToday(now, calendar: calendar)) && $0.lastDay(calendar: calendar) == nil }
            .sorted { ($0.dueDate ?? .distantFuture, $0.priority == .alta ? 0 : 1) < ($1.dueDate ?? .distantFuture, $1.priority == .alta ? 0 : 1) }
        for task in mine.prefix(3) { add(task.title, .task(task.id)) }
        return Array(ideas.prefix(5))
    }
}

/// Lo que pidió conversando: «voy a estudiar 45 minutos», «pausa», «10 minutos más». El servidor lo manda como «45 | Estudiar»,
/// «pausa», «sigue», «termina» o «+10» (`sessionAsk.js`).
enum SessionAsk: Equatable {
    /// Sin minutos, los de siempre.
    case start(minutes: Int?, title: String)
    case step(SessionStep)
    case extend(Int)

    static func isSession(key: String) -> Bool { AboutMe.fold(key).replacingOccurrences(of: " ", with: "_").hasPrefix("sesion_foco") }

    init?(_ value: String) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch text {
        case "pausa": self = .step(.pause)
        case "sigue": self = .step(.resume)
        case "termina": self = .step(.finish)
        default:
            if text.hasPrefix("+") {
                guard let more = Int(text.dropFirst()), more > 0 else { return nil }
                self = .extend(more)
                return
            }
            let parts = text.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            guard let first = parts.first, let minutes = Int(first), minutes >= 0 else { return nil }
            self = .start(minutes: minutes == 0 ? nil : minutes, title: parts.count > 1 ? parts[1] : "")
        }
    }

    var label: String {
        switch self {
        case .start(let minutes, let title): return [minutes.map { "Empezar \(FocusSession.say($0))" } ?? "Empezar una sesión de foco", title.isEmpty ? nil : title].compactMap { $0 }.joined(separator: ": ")
        case .step(.pause): return "Detener la sesión de foco"
        case .step(.resume): return "Seguir la sesión de foco"
        case .step: return "Terminar la sesión de foco"
        case .extend(let more): return "Agregar \(FocusSession.say(more)) a la sesión"
        }
    }
}

extension FocusDataStore {
    /// Lo hace y dice cómo quedó. `nil`: no se pudo.
    func takeSession(_ ask: SessionAsk, now: Date = Date()) -> String? {
        settleSession(now: now)
        switch ask {
        case .start(let minutes, let title):
            let usual = SessionDraft.usual
            let asked = min(max(minutes ?? usual.minutes, FocusSession.lengths.lowerBound), FocusSession.lengths.upperBound)
            // Lo que ya tiene a esta hora con ese nombre es eso mismo.
            let current = sessionIdeas(now: now).first { idea in
                if case .free = idea.source { return false }
                return !title.isEmpty && PersonalHabits.normalized(idea.title) == PersonalHabits.normalized(title)
            }
            guard let session = startSession(current ?? SessionDraft(title: title), minutes: asked, rests: usual.rests, now: now) else { return nil }
            let rests = session.restsLine(at: now).map { ", con \($0)" } ?? ""
            let name = session.title == FocusSession.untitled ? "" : " de «\(session.title)»"
            return FocusSession.closed("Empezaron tus \(FocusSession.say(session.minutes))\(name). Terminas a \(FocusSession.at(session.end(at: now)))\(rests)")
        case .extend(let more):
            guard let session = focusSession else { return nil }
            if session.endedAt != nil { continueSession(extraMinutes: more, now: now) } else { sessions.extend(by: more, now: now); settleSession(now: now) }
            return focusSession.map { FocusSession.closed("Agregué \(FocusSession.say(more)). \($0.isPaused ? "Te quedan \(FocusSession.say(Self.minutesLeft($0, now: now)))" : "Terminas a \(FocusSession.at($0.end(at: now)))")") }
        case .step(let step):
            guard let session = focusSession else { return nil }
            switch step {
            case .pause:
                guard session.endedAt == nil else { return "Esa sesión ya había terminado." }
                sessions.change(.pause, now: now)
                settleSession(now: now)
                return "La detuve. Te quedan \(FocusSession.say(Self.minutesLeft(session, now: now))): sigue cuando quieras."
            case .resume:
                if session.endedAt != nil { continueSession(extraMinutes: session.elapsed(at: now) < session.length - 30 ? 0 : 10, now: now) } else { sessions.change(.resume, now: now); settleSession(now: now) }
                return focusSession.map { FocusSession.closed("Seguimos. Terminas a \(FocusSession.at($0.end(at: now)))") }
            case .finish, .close:
                sessions.change(.finish, now: now)
                settleSession(now: now)
                guard let ended = focusSession else { return "Listo, la terminé." }
                guard ended.elapsed(at: now) >= FocusSession.least else { return "Listo, la terminé. Fue corta, así que no quedó en tu agenda." }
                return ["Terminaste: \(FocusSession.say(ended.worked))\(ended.title == FocusSession.untitled ? "" : " de «\(ended.title)»").", sessionGoal(ended, now: now).map { Self.sessionProgress($0.count, of: $0.progress.goal.perWeek) }].compactMap { $0 }.joined(separator: " ")
            }
        }
    }

    private static func minutesLeft(_ session: FocusSession, now: Date) -> Int { max(Int((session.remaining(at: now) / 60).rounded(.up)), 1) }

    /// Lo que el asistente sabe de la sesión: con eso contesta cuánto queda, la detiene o la alarga.
    func sessionLines(now: Date = Date()) -> [String] {
        guard let session = focusSession else { return [] }
        let name = session.title == FocusSession.untitled ? "" : " («\(session.title.prefix(60))»)", length = FocusSession.say(session.minutes)
        if session.isOver(at: now) { return ["sesion_foco: Terminó una sesión de foco\(name) de \(FocusSession.say(max(Int((session.elapsed(at: now) / 60).rounded()), 1)))."] }
        let left = "Le quedan \(FocusSession.say(Self.minutesLeft(session, now: now)))"
        if session.isPaused { return ["sesion_foco: Tiene detenida una sesión de foco\(name) de \(length). \(left)."] }
        let rest = session.stretch(at: now)?.isBreak == true ? " Está en un descanso." : ""
        return [FocusSession.closed("sesion_foco: Está en una sesión de foco\(name) de \(length) que termina a \(FocusSession.at(session.end(at: now)))") + " \(left).\(rest)"]
    }
}
