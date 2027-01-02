import Foundation

/// «Borra a Ana de todo» (falla que mandó el dueño, 01-01-2027): sale de la agenda, de las tareas y de lo que Focus sabe de ella. Lo busca el
/// iPhone, donde está todo, sin gastar un mensaje, y siempre se ve antes de aplicar. Las mismas frases que `api/_lib/outOfAll.js`, que atiende a
/// las versiones anteriores: si cambia una, cambia la otra.
struct LeavesAll: Equatable {
    /// Como se buscan: «ana», «ex».
    var whom: [String]
    /// «Olvida todo lo que sabes de Ana»: su agenda queda igual.
    let memoryOnly: Bool
    /// «Borra todo lo de…» puede ser el lunes o el trabajo: vale solo si es alguien.
    let isLoose: Bool

    init?(_ text: String) {
        let parts = text.components(separatedBy: CharacterSet(charactersIn: ".;,!?¡¿\n")).map(Self.plain)
            .filter { !$0.isEmpty && !["por favor", "porfa", "porfavor", "gracias", "oye", "hola", "focus", "ok", "ya"].contains($0) }
        let read = parts.compactMap { part in
            Self.groups(Self.whole, in: part).map { (part: part, who: $0[1], how: "", isWhole: true) } ?? Self.groups(Self.about, in: part).map { (part: part, who: $0[2], how: $0[1], isWhole: false) }
        }
        // Lo que pide además, en la misma frase, lo entiende el asistente.
        guard read.count == 1, let found = read.first, !parts.contains(where: { $0 != found.part && Self.groups(Self.more, in: $0) != nil }) else { return nil }
        let names = found.who.replacingOccurrences(of: " e ", with: " y ").components(separatedBy: " y ").map { Array($0.split(separator: " ").map(String.init).drop { Self.links.contains($0) }) }
        guard names.allSatisfy({ words in
            (1...4).contains(words.count) && !Self.links.contains(words.last ?? "") && !words.contains { Self.nobody.contains($0) || $0.contains(where: \.isNumber) }
        }) else { return nil }
        whom = names.map { $0.joined(separator: " ") }
        isLoose = !found.isWhole
        memoryOnly = !found.isWhole && Self.groups("^\(Self.lead)olvid", in: found.part) != nil && Self.groups("^\(Self.knows)", in: found.how) != nil
    }

    func names(_ text: String?) -> Bool {
        guard let text else { return false }
        let said = " \(Self.plain(text)) "
        return whom.contains { said.contains(" \($0) ") }
    }

    /// «Cena con Ana y Pía» sin Pía es «Cena con Ana». Si era solo con ella, `nil`: no queda nada.
    func without(_ text: String?) -> String? {
        guard let text, let regex = try? NSRegularExpression(pattern: Self.several) else { return nil }
        var left = text, changed = false
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text) else { continue }
            let all = text[range].replacingOccurrences(of: " y ", with: ", ").replacingOccurrences(of: " e ", with: ", ").components(separatedBy: ", "), others = all.filter { !names($0) }
            guard !others.isEmpty, others.count < all.count else { continue }
            left.replaceSubrange(range, with: others.formatted(.list(type: .and).locale(Locale(identifier: "es"))))
            changed = true
        }
        return changed && !names(left) ? left : nil
    }

    static let kin = #"^(?:mama|papa|madre|padre|hermano|hermana|hijo|hija|ex|novi[oa]|polol[oa]|espos[oa]|marido|pareja|amig[oa]|jef[ea]|ti[oa]|prim[oa]|abuel[oa]|suegr[oa]|cunad[oa]|soci[oa]|vecin[oa]|profe(?:sora?)?)$"#

    static func plain(_ text: String) -> String { AboutMe.fold(text).split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") }
    /// Lo que calza, con sus partes; las que no vienen, vacías.
    static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern), let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
    }

    // MARK: Frases

    private static let verb = "(?:borr[ae]|elimin[ae]|quit[ae]|saca|saque|olvid[ae])(?:r|me|te|l[oa]s?)*"
    private static let lead = "(?:(?:oye|hola|focus|ok|ya|mejor|ahora|por favor|porfa|porfavor|necesito|quiero|quisiera|puedes|podrias|me|ayudame a|hay que|que) )*"
    private static let end = "(?: (?:por favor|porfa|porfavor|gracias|ya|de una vez|focus))*"
    private static let everywhere = "(?:de|en) (?:absolutamente )?(?:todo|todos (?:los )?(?:lados|lugares|partes|sitios)|todas (?:las )?partes|toda la (?:app|aplicacion)|toda mi (?:agenda|vida)|mi vida)"
        + "|por completo|completamente|del todo|para siempre|definitivamente"
    private static let knows = #"(?:sabes|sepas|recuerd\w+|conoces)"#
    private static let has = #"(?:teng\w+ (?:algo )?(?:que ver|relacion)|(?:se )?relacion\w+|hay\w*|tengo|tienes|teng\w+|diga|mencion\w+|nombr\w+|"# + knows + ")"
    private static let whole = "^\(lead)\(verb) (?:todo (?:lo )?(?:de|del) )?(.{2,60}?) (?:\(everywhere))\(end)$"
    private static let about = "^\(lead)\(verb) (?:absolutamente )?todo (?:lo )?(?:que )?(\(has)(?: (?:guardado|anotado|agendado))? )?(?:de|del|sobre|con|a|al|acerca de|respecto a|relacionad[oa] (?:con|a)) (.{2,60}?)\(end)$"
    private static let more = #"\b(?:agend|anot|crea|cree|agreg|pon|recuerd|recorda|muev|mover|cambi|avis|program|llam|compr|mand|escrib|busc|dime|cuent)\w*|\d"#
    private static let person = #"\p{Lu}[\p{L}'’-]*(?: \p{Lu}[\p{L}'’-]*)*"#
    private static let several = "\(person)(?:(?:,| y| e) \(person))+"
    private static let links: Set<String> = ["a", "al", "la", "el", "los", "las", "mi", "mis", "tu", "tus", "su", "sus", "de", "del", "lo"]
    /// «Borra todo lo del lunes», «borra a ella de todo»: eso no nombra a nadie.
    private static let nobody = Set("""
    hoy manana ayer pasado lunes martes miercoles jueves viernes sabado domingo semana mes ano dia dias tarde noche madrugada enero febrero marzo abril mayo junio julio \
    agosto septiembre setiembre octubre noviembre diciembre agenda calendario tarea tareas pendiente pendientes lista evento eventos actividad actividades recordatorio \
    recordatorios alarma alarmas aviso avisos memoria memorias recuerdo recuerdos ti mio mia mios tuyo eso esto esa ese esos esas aquello aqui ahi alla app aplicacion focus \
    todo todos todas plan planes propuesta propuestas cosa cosas ella ellos ellas conversacion chat historial mensaje mensajes foto cuenta datos sabes hay tengo y o que no si \
    otra otro anterior
    """.split(whereSeparator: \.isWhitespace).map(String.init))
}

extension FocusDataStore {
    /// Lo que hay que borrar, una cosa a la vez para poder sacar alguna. `asked`: con los nombres que Focus le conoce (`known`).
    func whatLeaves(_ asked: LeavesAll, now: Date = NovaResponder.referenceNow) -> [BackendAction] {
        var actions: [BackendAction] = [], past: [(Date, BackendAction)] = []
        if !asked.memoryOnly {
            var series = Set<UUID>()
            for event in agendaWithSystemEvents.sorted(by: { $0.startTime < $1.startTime }) where event.status != .cancelled && (event.effectiveSource != .apple || settings.assistantUsesCalendar == true) {
                guard ([event.title, event.subtitle, event.location] + event.alertNotes).contains(where: asked.names) else { continue }
                let id = event.id.uuidString, title = asked.without(event.title), subtitle = asked.without(event.subtitle)
                let stays = (title != nil || subtitle != nil) && event.effectiveSource == .local && ![title ?? event.title, subtitle ?? event.subtitle, event.location].contains(where: asked.names)
                let updates = BackendEventUpdates(title: title, timeString: nil, endTimeString: nil, dateString: nil, location: nil, reminderOffsets: nil, reminderNotes: nil, subtitle: subtitle)
                // Lo que se repite se dice una vez; lo que ya pasó, cada vez.
                if event.startTime >= now, let rule = repeatRule(of: event) {
                    guard series.insert(rule.id).inserted else { continue }
                    actions.append(stays ? .editSeries(id: id, updates: updates, change: BackendSeriesChange(recurrence: nil, weekdays: nil, until: nil, forever: false)) : .deleteSeries(id: id))
                } else {
                    let action: BackendAction = stays ? .editEvent(id: id, updates: updates) : .deleteEvent(id: id)
                    if event.lastsUntil < now { past.append((event.startTime, action)) } else { actions.append(action) }
                }
            }
            for task in tasks where asked.names(task.title) || asked.names(task.notes) {
                let title = asked.without(task.title)
                actions.append(title != nil && !asked.names(task.notes) ? .editTask(id: task.id.uuidString, updates: BackendTaskUpdates(label: title)) : .deleteTask(id: task.id.uuidString))
            }
            actions += errands.filter { asked.names($0.title) || asked.names($0.request) }.map { .forgetMemory(key: Errands.key($0)) }
        }
        for memory in NovaMemoryStore.shared.activeMemories where !memory.isOnlyAName && (asked.names(memory.key) || asked.names(memory.value)) {
            // «Ana y Pía son tus primas» no se recuerda a medias: sin Pía ya no dice eso.
            let rest = asked.names(memory.key) || memory.value.contains(" son ") ? nil : asked.without(memory.value)
            actions.append(rest.map { .saveMemory(key: memory.key, value: $0, category: memory.category.rawValue) } ?? .forgetMemory(key: memory.key))
        }
        actions += birthdayBook.people.filter { asked.names($0.name) || asked.names($0.relation) }.map { .forgetMemory(key: $0.key) }
        return Array((actions + past.sorted { $0.0 > $1.0 }.map(\.1)).prefix(60))
    }

    /// Lo que no está en la propuesta porque solo se borra con ella: su teléfono y los lugares que llevan su nombre.
    func alsoLeaves(_ asked: LeavesAll) -> [String] {
        guard !asked.memoryOnly else { return [] }
        return [phoneBook.entries.contains { asked.names($0.name) } ? "su teléfono" : nil, placeBook.places.first { asked.names($0.name) }.map { "dónde queda «\($0.name)»" },
                handyBook.loans.contains { asked.names($0.who) } ? "lo que se deben" : nil,
                handyBook.mentions.contains { asked.names($0.who) } ? "lo que tenías que decirle" : nil,
                handyBook.meetings.contains { asked.names($0.who) } ? "las horas que le propusiste" : nil,
                handyBook.things.first { asked.names($0.name) || asked.names($0.place) }.map { "dónde quedó «\($0.name)»" }].compactMap { $0 }
    }

    /// Al aplicar: lo que solo está en este iPhone. `undo`: no pasó por una tarjeta, así que se puede deshacer.
    func forgetTheRest(_ asked: LeavesAll, undo: Bool = false) -> String? {
        let gone = alsoLeaves(asked), here = (handy: handyBook, phones: phoneBook, places: placeBook)
        // El nombre a secas lo leyó Focus en un título: se va sin contarlo.
        for memory in NovaMemoryStore.shared.activeMemories where memory.isOnlyAName && asked.names(memory.value) { NovaMemoryStore.shared.delete(id: memory.id) }
        guard !gone.isEmpty else { return nil }
        for entry in phoneBook.entries where asked.names(entry.name) { forgetPhone(of: entry.name) }
        for place in placeBook.places where asked.names(place.name) { removePlace(place.id) }
        changeHandy { book in
            book.loans.removeAll { asked.names($0.who) }
            book.things.removeAll { asked.names($0.name) || asked.names($0.place) }
            book.mentions.removeAll { asked.names($0.who) }
            book.meetings.removeAll { asked.names($0.who) }
        }
        if undo { keepUndo("Borraste \(ErrandMaker.joined(gone))", handy: here.handy, phones: here.phones, places: here.places) }
        return "Olvidé \(ErrandMaker.joined(gone))."
    }

    /// Con los nombres que Focus le conoce: «tu hermano» también es «Tomás». Con dos hermanos no se adivina cuál.
    func known(_ said: LeavesAll) -> LeavesAll? {
        var asked = said
        for who in said.whom {
            let called = NovaMemoryStore.shared.activeMemories.compactMap { memory -> String? in
                guard let name = memory.personName, let relation = memory.value.components(separatedBy: " es tu ").last else { return nil }
                return " \(LeavesAll.plain(relation)) ".hasPrefix(" \(who) ") ? LeavesAll.plain(name) : nil
            } + birthdayBook.people.filter { $0.relation.map(LeavesAll.plain) == who }.map { LeavesAll.plain($0.name) }
            let names = Set(called).subtracting(["", who])
            guard names.count < 2 else { return nil }
            asked.whom += names
        }
        guard said.isLoose, !said.whom.contains(where: { LeavesAll.groups(LeavesAll.kin, in: $0) != nil }) else { return asked }
        let isSomeone = NovaMemoryStore.shared.activeMemories.contains { ($0.personName != nil || $0.isOnlyAName || $0.category == .personAlias) && (asked.names($0.key) || asked.names($0.value)) }
            || birthdayBook.people.contains { asked.names($0.name) } || phoneBook.entries.contains { asked.names($0.name) } || handyBook.loans.contains { asked.names($0.who) }
            || events.contains { event in asked.whom.contains { " \(LeavesAll.plain(event.title)) ".contains(" con \($0) ") } }
        return isSomeone ? asked : nil
    }

    /// La respuesta, como si la hubiera armado el asistente: la misma tarjeta, con cada cambio a la vista. `nil` si no pide eso.
    func takeLeaving(_ text: String) -> NovaService.Result? {
        guard let said = LeavesAll(text), let asked = known(said) else { return nil }
        let actions = whatLeaves(asked), also = alsoLeaves(asked), isNothing = actions.isEmpty && also.isEmpty
        // «Borra todo lo de…», y no hay nada: puede ser otra cosa, y eso lo entiende el asistente.
        if isNothing, said.isLoose { return nil }
        let rest = also.isEmpty ? nil : "También voy a olvidar \(ErrandMaker.joined(also))."
        let only = actions.isEmpty ? forgetTheRest(asked, undo: true).map { "Listo. \($0)" } : nil
        return NovaService.Result(reply: isNothing ? "No encontré nada con ese nombre: ni en tu agenda, ni en tus tareas, ni en lo que sé de ti." : only ?? "", actions: [], smartActionsBlocked: false, smartActionsMessage: nil,
                                  confidence: 1, shouldAskUser: false, mode: actions.isEmpty ? .chatOnly : .proposal, proposedActions: actions, requestId: nil, followUpQuestion: rest)
    }
}
