import Foundation

/// La segunda tanda de ayudas: lo que se lee en la agenda y en sus avisos, y lo que queda agendado.
extension FocusDataStore {
    // MARK: Qué llevar y qué decirle a quien va a ver

    /// Lo que Focus le agrega a esa actividad: «Lleva toalla y lentes».
    func companions(of event: FocusEvent) -> [HandyBook.Companion] {
        guard event.status == .scheduled || event.status == .inProgress else { return [] }
        return handyBook.companions(to: [event.title, event.subtitle].compactMap { $0 }.joined(separator: " "), isReminder: event.isReminder == true)
    }

    /// Las mismas actividades, cada una con lo que su aviso tiene que decir. Solo para programarlos: la agenda no cambia.
    func companioned(_ events: [FocusEvent]) -> [FocusEvent] {
        guard hasCompanions else { return events }
        // Lo que se repite está muchas veces: cada nombre se mira una.
        var known: [String: [HandyBook.Companion]] = [:]
        return events.map { event in
            let key = "\(event.title)|\(event.subtitle ?? "")|\(event.isReminder == true)|\(event.status.rawValue)", all = known[key] ?? companions(of: event)
            known[key] = all
            return all.isEmpty ? event : inTime(event, with: all)
        }
    }

    var hasCompanions: Bool { !(handyBook.kits.isEmpty && handyBook.mentions.isEmpty) }

    /// Lo del calendario del iPhone o de Google lo avisa esa app. Si hay algo que llevar o que decir, Focus agrega solo eso.
    var companionsElsewhere: [FocusEvent] {
        guard hasCompanions, settings.remindersEnabled else { return [] }
        let own = Set(events.map(\.calendarDuplicateKey))
        return companioned(systemEvents.filter { Self.isAlertedElsewhere($0) && !own.contains($0.calendarDuplicateKey) }).filter { $0.toTake != nil || $0.extra != nil }
    }

    private static func isAlertedElsewhere(_ event: FocusEvent) -> Bool { [.apple, .google].contains(event.effectiveSource) }

    /// Diez minutos antes ya se salió de la casa: con algo que llevar, avisa también una hora antes, y si los avisos son solo los que
    /// pide, este lo pidió. Con «Sin aviso» en esa actividad, nada.
    private func inTime(_ event: FocusEvent, with all: [HandyBook.Companion]) -> FocusEvent {
        func text(_ some: [HandyBook.Companion]) -> String? { some.isEmpty ? nil : some.map(\.text).joined(separator: "\n") }
        var new = event
        (new.toTake, new.extra) = (text(all.filter(\.isToTake)), text(all.filter { !$0.isToTake }))
        if Self.isAlertedElsewhere(event) {
            (new.reminderOffsets, new.reminderNotes) = ((new.toTake == nil ? [] : [60]) + (new.extra == nil ? [] : [10]), nil)
            return new
        }
        guard event.reminderOffsets?.isEmpty != true, event.alarm != true else { return new }
        var leads = event.alertOffsets(standard: settings.eventAlerts.offsets)
        if new.toTake != nil, !leads.contains(where: { $0 >= Self.inTimeToPack }) { leads.insert(60, at: 0) } else if leads.isEmpty { leads = [10] } else { return new }
        new.reminderNotes = event.alertNotes.isEmpty ? nil : leads.map { lead in event.reminderOffsets?.firstIndex(of: lead).flatMap(event.reminderNote(at:)) ?? "" }
        new.reminderOffsets = leads
        return new
    }

    /// Con menos que esto ya no alcanza a echarlo.
    private static let inTimeToPack = 45

    /// Cuánto antes le dice qué llevar: «una hora antes», o con el aviso que eligió para eso. `nil`: ya no queda uno con tiempo.
    func packingLead(for event: FocusEvent, now: Date = NovaResponder.referenceNow) -> String? {
        var book = HandyBook()
        book.pack(event.title, ["eso"], at: now)
        let leads = inTime(event, with: book.companions(to: event.title)).alertOffsets(standard: []).filter { $0 >= Self.inTimeToPack && event.startTime.addingTimeInterval(TimeInterval(-$0 * 60)) > now }
        return leads.min().map { $0 == 60 ? "una hora antes" : "\(FocusEvent.leadLabel($0)) antes" }
    }

    /// Cuándo se lo va a decir: al anotarlo, y en la página.
    func packingPromise(_ what: String, now: Date = NovaResponder.referenceNow) -> String {
        guard let event = coming(what, now: now), let lead = packingLead(for: event, now: now) else { return "Te lo digo una hora antes, cada vez que lo tengas en tu agenda." }
        return NotificationCopy.closed("Te lo digo \(lead). La próxima es \(moment(of: event, now: now))")
    }

    func companioned(_ rules: [RepeatRule]) -> [RepeatRule] {
        rules.map { rule in
            var rule = rule
            rule.model = companioned([rule.model])[0]
            return rule
        }
    }

    /// Lo próximo de eso en la agenda: en su aviso se dirá qué llevar.
    func coming(_ what: String, now: Date = NovaResponder.referenceNow) -> FocusEvent? {
        var book = HandyBook()
        book.pack(what, ["eso"], at: now)
        return first(after: now, with: book)
    }

    /// La próxima vez que se ven.
    func meeting(with who: String, now: Date = NovaResponder.referenceNow) -> FocusEvent? {
        var book = HandyBook()
        book.mentions = [.init(who: who, what: "Eso", at: now)]
        return first(after: now, with: book)
    }

    /// La misma regla con que se decide qué aviso lo lleva: lo que se promete es lo que llega.
    private func first(after now: Date, with book: HandyBook) -> FocusEvent? {
        agendaWithSystemEvents.filter { event in
            event.status == .scheduled && event.startTime > now && !book.companions(to: [event.title, event.subtitle].compactMap { $0 }.joined(separator: " "), isReminder: event.isReminder == true).isEmpty
        }.min { $0.startTime < $1.startTime }
    }

    /// Lo de las próximas dos semanas, cada nombre una vez.
    private func fortnight(_ now: Date) -> [FocusEvent] {
        let end = now.addingTimeInterval(14 * 86_400)
        return agendaWithSystemEvents.filter { $0.status == .scheduled && $0.isReminder != true && $0.startTime > now && $0.startTime < end }.sorted { $0.startTime < $1.startTime }
    }

    /// A quién va a ver, y cuándo: «Ana», «El jueves a las 18:00».
    func peopleAhead(now: Date = NovaResponder.referenceNow) -> [ErrandMaker.Choice] {
        var people: [ErrandMaker.Choice] = []
        for event in fortnight(now) {
            for name in Handy.people(in: event.title) where people.count < 4 && !people.contains(where: { Handy.isSame($0.label, name) }) {
                guard meeting(with: name, now: now) != nil else { continue }
                people.append(ErrandMaker.person(Handy.title(Handy.mine(name)), symbol: "person", note: Handy.title(moment(of: event, now: now))))
            }
        }
        return people
    }

    /// Lo que viene y suele llevar cosas: natación, clases, un ensayo. Con su nombre corto, para que sirva cada vez.
    func whatIsAhead(now: Date = NovaResponder.referenceNow) -> [ErrandMaker.Choice] {
        fortnight(now).compactMap { Packing.subject(of: $0.title) }.reduce(into: [String]()) { all, name in
            if !all.contains(where: { Handy.isSame($0, name) }), !handyBook.kits.contains(where: { Handy.isSame($0.what, name) }) { all.append(name) }
        }.prefix(4).map { .init($0, symbol: "calendar") }
    }

    /// «mañana a las 9:00», «el jueves a las 18:00».
    func moment(of event: FocusEvent, now: Date = NovaResponder.referenceNow) -> String {
        "\(FocusStarterPlanner.dayName(event.startTime, now: now, calendar: .current)) \(NotificationCopy.atClock(event.startTime))"
    }

    // MARK: Juntarse

    private func meetingSlots(_ plan: String, when: Meetup.When, skipping: Set<Date> = [], now: Date) -> [Date] {
        let calendar = Calendar.current
        let days = FreeTime.days(events: agendaWithSystemEvents, tasks: [], about: aboutMe, now: now, calendar: calendar, count: 16)
        return Meetup.slots(days, for: Meetup.plan(plan), when: when, now: now, calendar: calendar, skipping: skipping)
    }

    /// Hasta tres horas en que puede. Si para cuando lo pidió ya no queda un rato, los días que siguen: `when` dice cuáles son.
    func meetingTimes(_ plan: String, when: Meetup.When, now: Date = NovaResponder.referenceNow) -> (when: Meetup.When, slots: [Date])? {
        let options: [Meetup.When] = when == .week ? [.week, .soon, .nextWeek] : when == .soon ? [.soon, .nextWeek] : [when]
        for option in options {
            let slots = meetingSlots(plan, when: option, now: now)
            if !slots.isEmpty { return (option, slots) }
        }
        return nil
    }

    /// Busca tres horas en que puede y las deja listas para mandarlas. `nil`: no le queda un rato.
    @discardableResult
    func propose(_ who: String, plan: String, when: Meetup.When, now: Date = NovaResponder.referenceNow) -> HandyBook.Meeting? {
        guard let (found, slots) = meetingTimes(plan, when: when, now: now) else { return nil }
        let meeting = HandyBook.Meeting(who: Handy.title(Handy.yours(who)), plan: plan, slots: slots, at: now, when: found, shown: slots)
        guard changeHandy("Busqué horas para verte con \(Handy.inside(meeting.who))", { $0.meetings.insert(meeting, at: 0) }) else { return nil }
        return meeting
    }

    /// Ninguna le sirvió: otras tres. `false`: no quedan.
    @discardableResult
    func moreSlots(for meeting: HandyBook.Meeting, now: Date = NovaResponder.referenceNow) -> Bool {
        let shown = Set((meeting.shown ?? []) + meeting.slots)
        // Si ya no quedan para cuando lo pidió, las que siguen.
        for when in [meeting.when ?? .soon, .soon, .nextWeek] {
            let slots = meetingSlots(meeting.plan, when: when, skipping: shown, now: now)
            guard !slots.isEmpty else { continue }
            return changeHandy("Busqué otras horas") { book in
                guard let index = book.meetings.firstIndex(where: { $0.id == meeting.id }) else { return }
                book.meetings[index].slots = slots
                book.meetings[index].shown = Array(shown) + slots
            }
        }
        return false
    }

    /// Lo que hay ahora a esa hora, si se agendó después de proponerla.
    func clash(at slot: Date, plan: String) -> FocusEvent? {
        let end = slot.addingTimeInterval(TimeInterval(Meetup.plan(plan).minutes * 60))
        return agendaWithSystemEvents.first { $0.status == .scheduled && $0.isReminder != true && $0.startTime < end && $0.lastsUntil > slot }
    }

    /// Le contestaron: queda en la agenda y deja de esperar.
    @discardableResult
    func agree(_ meeting: HandyBook.Meeting, on slot: Date) -> Bool {
        let plan = Meetup.plan(meeting.plan), before = handyBook
        let event = FocusEvent(title: Meetup.title(meeting.plan, with: meeting.who), startTime: slot, endTime: slot.addingTimeInterval(TimeInterval(plan.minutes * 60)),
                               section: plan.title == "Reunión" ? .reunion : .personal)
        guard addEvent(event) else { return false }
        changeHandy { $0.meetings.removeAll { $0.id == meeting.id } }
        keepUndo("Agendé «\(event.title)»", handy: before, accepted: AcceptedProposal(id: "", createdEvents: [event.id]))
        return true
    }

    // MARK: Lo que vence

    /// Lo anota y deja su recordatorio en la agenda, con el tiempo que hace falta para eso. `nil`: no se pudo guardar.
    @discardableResult
    func keepExpiry(_ what: String, day: Date, isMonth: Bool = false, now: Date = NovaResponder.referenceNow) -> (expiry: HandyBook.Expiry, alert: Date?)? {
        let calendar = Calendar.current, name = Handy.title(Handy.yours(what)), before = handyBook
        let old = handyBook.expiries.first { Handy.isSame($0.what, name) }, oldEvent = old.flatMap(reminder)
        var expiry = HandyBook.Expiry(what: name, day: calendar.startOfDay(for: day), isMonth: isMonth ? true : nil, at: now), created: [UUID] = []
        let alert = Expiring.alert(for: name, day: day, now: now, calendar: calendar)
        if let alert {
            var event = FocusEvent(title: Expiring.chore(name), startTime: alert, section: .reminder)
            event.isReminder = true
            event.notes = "Vence \(Expiring.date(day, isMonth: isMonth, now: now, calendar: calendar))"
            guard addEvent(event) else { return nil }
            expiry.event = event.id
            created = [event.id]
        }
        let kept = changeHandy { book in
            book.expiries.removeAll { $0.id == old?.id }
            book.expiries.append(expiry)
            book.expiries.sort { $0.day < $1.day }
        }
        guard kept else {
            for id in created { deleteEvent(id) }
            return nil
        }
        if let oldEvent { deleteEvent(oldEvent.id) }
        keepUndo("Anoté cuándo vence \(Handy.inside(name))", events: [oldEvent].compactMap { $0 }, handy: before,
                 accepted: created.isEmpty ? nil : AcceptedProposal(id: "", createdEvents: created))
        return (expiry, alert)
    }

    /// Ya lo renovó, o no le interesa: se va con su recordatorio.
    func dropExpiry(_ expiry: HandyBook.Expiry) {
        let before = handyBook, event = reminder(of: expiry)
        guard changeHandy(nil, { $0.expiries.removeAll { $0.id == expiry.id } }) else { return }
        if let event { deleteEvent(event.id) }
        keepUndo("Quité \(Handy.inside(expiry.what))", events: [event].compactMap { $0 }, handy: before)
    }

    /// Su recordatorio, si sigue en la agenda.
    func reminder(of expiry: HandyBook.Expiry) -> FocusEvent? { expiry.event.flatMap { id in events.first { $0.id == id && $0.status == .scheduled } } }

    // MARK: Conversando

    /// Lo que pidió de estas ayudas, hecho, y cómo se lo cuenta. `nil`: no era eso, o Focus no sabe de qué habla.
    func takePlan(_ text: String, now: Date) -> String? {
        let calendar = Calendar.current, region = ErrandMaker.Known().region
        guard let ask = PlanAsk(text, now: now, region: region, calendar: calendar) else { return nil }
        let full = "No me queda espacio en este iPhone para anotarlo."
        switch ask {
        case .split(let split):
            doorAsked = .help(.split(split))
            guard let split, split.total > 0 else { return "Dime cuánto fue, y te digo cuánto pone cada uno." }
            return "Son \(split.told(region: region))."

        case .meet(let who, let plan, let when):
            guard let meeting = propose(who, plan: plan, when: when, now: now) else {
                return "\(when == .weekend ? "Este fin de semana" : when == .nextWeek ? "La próxima semana" : "Estos días") no te queda un rato libre para eso. Dime otra semana y busco ahí."
            }
            doorAsked = .help(.page(.meet))
            return (meeting.when == when ? "" : "\(when == .week ? "Esta semana" : "Estos días") ya no te queda un rato para eso. ") + NotificationCopy.closed("Puedes \(Meetup.or(meeting.slots.map { Meetup.told($0) }))") + " Te dejé el mensaje listo para mandárselo."

        case .mention(let who, let what):
            let mention = HandyBook.Mention(who: Handy.title(who), what: what, at: now), name = Handy.inside(mention.who), isFirst = handyBook.mentions.isEmpty
            guard changeHandy("Anoté qué tienes pendiente con \(name)", { $0.mentions.insert(mention, at: 0) }) else { return full }
            if let event = meeting(with: mention.who, now: now) { return NotificationCopy.closed("Anotado. Te lo recuerdo en el aviso de «\(event.title)», \(moment(of: event, now: now))") }
            return "Anotado. Cuando agendes algo con \(name), te lo recuerdo en ese aviso." + (isFirst ? " También puedes preguntarme «¿qué tengo pendiente con \(name)?»." : "")
        case .mentions(let who):
            let found = handyBook.mentions(for: who)
            guard !found.isEmpty else { return nil }
            return "Con \(Handy.inside(found[0].who)) tienes pendiente \(Handy.and(found.map { Handy.lower($0.what) }))."

        case .kit(let what, let things):
            guard changeHandy("Anoté qué llevas a \(Handy.lower(what))", { $0.pack(what, things, at: now) }), let kit = handyBook.kits.first(where: { Handy.isSame($0.what, what) }) else { return full }
            return "Anotado: para \(Handy.lower(what)) llevas \(Handy.and(kit.things.map(Handy.lower)))."
                + " " + packingPromise(kit.what, now: now)
        case .carry(let what):
            let things = handyBook.carried(to: what)
            return things.isEmpty ? nil : "Para \(Handy.lower(what)) llevas \(Handy.and(things.map(Handy.lower)))."

        case .expires(let what, let day, let isMonth):
            guard let (expiry, alert) = keepExpiry(what, day: day, isMonth: isMonth, now: now) else { return full }
            let name = Handy.inside(expiry.what)
            guard let alert else { return "Anotado: \(name) \(Expiring.left(expiry.day, now: now, calendar: calendar))." }
            return "Anotado: \(name) \(Handy.isMany(expiry.what) ? "vencen" : "vence") \(Expiring.date(expiry.day, isMonth: isMonth, now: now, calendar: calendar)). Te aviso \(Expiring.date(alert, now: now, calendar: calendar))."
        case .whenExpires(let what):
            guard let what else {
                let coming = handyBook.expiries.filter { $0.day >= calendar.startOfDay(for: now) }
                guard !coming.isEmpty else { return nil }
                doorAsked = .help(.page(.expiries))
                return coming.prefix(4).map { "\($0.what), \(Expiring.date($0.day, isMonth: $0.isMonth == true, now: now, calendar: calendar))" }.joined(separator: "; ") + "."
            }
            guard let found = handyBook.expiries(like: what).first else { return nil }
            let left = Expiring.left(found.day, now: now, calendar: calendar)
            guard found.day >= calendar.startOfDay(for: now) else { return "\(found.what) \(left)." }
            return "\(found.what) \(Handy.isMany(found.what) ? "vencen" : "vence") \(Expiring.date(found.day, isMonth: found.isMonth == true, now: now, calendar: calendar))\(left.hasPrefix("en ") ? ", \(left)" : "")."
        case .renewed(let what):
            guard let found = handyBook.expiries(like: what).first else { return nil }
            dropExpiry(found)
            return "Bien, ya no te aviso de ese. Dime hasta cuándo vale el nuevo, por ejemplo «\(Handy.inside(found.what)) vence en enero de \(calendar.component(.year, from: now) + 5)», y te aviso con tiempo."
        }
    }
}
