import Foundation

/// Lo que se abre al pedirlo conversando: «estacioné aquí», «tengo 20 minutos», «¿qué tengo que comprar?».
enum HelpDoor: Equatable {
    case page(Handy.Page)
    /// La página del auto guarda el punto apenas se abre.
    case park(String?)
    case toCar
    case spare(Int?)
    /// Con lo que haya dicho: cuánto, entre cuántos y la propina.
    case split(Split?)
}

/// «Ayudas»: lo que Focus le lleva a la persona en el día a día. Todo queda en este iPhone, y todo se deshace.
extension FocusDataStore {
    /// `undo`: lo que dice la franja de «Deshacer». `false`: no cupo en el iPhone.
    @discardableResult
    func changeHandy(_ undo: String? = nil, _ edit: (inout HandyBook) -> Void) -> Bool {
        let before = handyBook
        var book = before
        edit(&book)
        guard book != before else { return true }
        guard saveHandy(book) else { return false }
        if let undo { keepUndo(undo, handy: before) }
        return true
    }

    /// Los anotó sin cuenta y acaba de entrar: siguen con ella.
    func receiveHandy(_ guest: HandyBook) {
        guard !guest.isEmpty else { return }
        changeHandy { book in
            for thing in guest.things.reversed() where !book.things.contains(where: { Handy.isSame($0.name, thing.name) }) { book.keep(thing) }
            book.car = book.car ?? guest.car
            for item in guest.items where !book.items.contains(where: { Handy.isSame($0.name, item.name) }) { book.items.append(item) }
            book.bought.merge(guest.bought) { max($0, $1) }
            book.loans += guest.loans.filter { loan in !book.loans.contains { $0.id == loan.id } }
            for kit in guest.kits { book.pack(kit.what, kit.things, at: kit.at) }
            book.mentions += guest.mentions.filter { mention in !book.mentions.contains { $0.id == mention.id } }
            book.meetings += guest.meetings.filter { meeting in !book.meetings.contains { $0.id == meeting.id } }
            book.expiries += guest.expiries.filter { expiry in !book.expiries.contains { Handy.isSame($0.what, expiry.what) } }
        }
    }

    // MARK: Conversando

    /// Lo que pidió, hecho, y cómo se lo cuenta. `nil`: no era eso, o Focus no sabe de qué habla, y lo conversa el asistente.
    func takeHandy(_ text: String, now: Date = NovaResponder.referenceNow) -> String? {
        guard let ask = HandyAsk(text) else { return takePlan(text, now: now) }
        let full = "No me queda espacio en este iPhone para anotarlo."
        switch ask {
        case .left(let what, let place, let isSure):
            guard isSure || !handyBook.things(like: what).isEmpty else { return nil }
            let isFirst = handyBook.things.isEmpty, thing = HandyBook.Thing(name: Handy.title(what), place: place, at: now)
            guard changeHandy("Anoté dónde \(Handy.isMany(what) ? "están" : "está")", { $0.keep(thing) }) else { return full }
            return "Anotado: \(Handy.inside(what)) \(Handy.isMany(what) ? "están" : "está") \(place)." + (isFirst ? " Cuando no \(Handy.it(what)) encuentres, pregúntame." : "")
        case .find(let what):
            let found = handyBook.things(like: what)
            guard let first = found.first else { return nil }
            guard found.count == 1 else { return found.prefix(4).map { "\($0.name), \($0.place)" }.joined(separator: "; ") + "." }
            let isOld = now.timeIntervalSince(first.at) > 60 * 86_400
            return "\(first.name) \(Handy.isMany(first.name) ? "están" : "está") \(first.place). Me lo dijiste \(Handy.ago(first.at, now: now))\(isOld ? ": si ya no es así, dime dónde." : ".")"

        case .parked(let note, let isHere):
            guard isHere else {
                guard changeHandy("Anoté dónde está el auto", { $0.car = .init(note: note, at: now) }) else { return full }
                return "Anotado: tu auto está \(Handy.at(note ?? "ahí"))."
            }
            doorAsked = .help(.park(note))
            return "Veo dónde estás para guardarlo. Cuando quieras volver, dime «llévame al auto»."
        case .whereCar, .toCar:
            guard let car = handyBook.car else { return "No me dijiste dónde quedó. La próxima vez dime «estacioné aquí» y después te llevo." }
            let place = [car.address, car.note].compactMap { $0 }.joined(separator: ", "), when = Handy.ago(car.at, now: now)
            guard car.hasPoint else { return "Me dijiste que está \(Handy.at(car.note ?? "ahí")). Fue \(when)." }
            doorAsked = .help(ask == .toCar ? .toCar : .page(.car))
            return "Lo dejaste \(when)\(place.isEmpty ? "" : ": \(place)")." + (ask == .toCar ? " Te abro el camino a pie." : "")
        case .foundCar:
            guard handyBook.car != nil, changeHandy("Olvidé dónde estaba el auto", { $0.car = nil }) else { return nil }
            return "Listo, ya no lo guardo."

        case .buy(let said):
            let items = ShoppingWords.items(in: said), had = handyBook.items.filter { !$0.isTaken }.count
            guard !items.isEmpty, changeHandy(items.count == 1 ? "Agregué \(Handy.inside(items[0].name))" : "Agregué \(items.count) cosas", { $0.add(items, at: now) }) else { return full }
            let left = handyBook.items.filter { !$0.isTaken }.count, names = Handy.list(items.map(\.name))
            if left == had { return "\(names.prefix(1).uppercased() + names.dropFirst()) ya \(items.count == 1 && !Handy.isMany(items[0].name) ? "estaba" : "estaban") en tu lista." }
            return "Agregué \(names) a tus compras." + (left > items.count ? " Llevas \(left) cosas." : "")
        case .list:
            let left = handyBook.items.filter { !$0.isTaken }
            doorAsked = .help(.page(.shopping))
            return left.isEmpty ? "Tu lista está vacía. Dime qué falta: «agrega leche y pan a las compras»."
                : left.count == 1 ? "Te falta \(Handy.inside(left[0].name))." : "Te faltan \(left.count) cosas: \(Handy.list(left.map(\.name)))."
        case .bought(let said):
            let items = ShoppingWords.items(in: said)
            let found = items.compactMap { item in handyBook.items.first { Handy.isSame($0.name, item.name) } }
            guard !items.isEmpty, found.count == items.count, changeHandy("Taché \(Handy.list(found.map(\.name)))", { book in
                for item in found { if let index = book.items.firstIndex(where: { $0.id == item.id }) { book.items[index].isTaken = true } }
            }) else { return nil }
            let left = handyBook.items.filter { !$0.isTaken }.count
            return left == 0 ? "Listo, con eso ya tienes todo." : "Listo. Te \(left == 1 ? "falta una cosa" : "faltan \(left) cosas")."
        case .unlist(let said):
            let items = ShoppingWords.items(in: said), found = items.compactMap { item in handyBook.items.first { Handy.isSame($0.name, item.name) } }
            guard !items.isEmpty, found.count == items.count else { return nil }
            changeHandy("Saqué \(Handy.list(found.map(\.name)))") { book in book.items.removeAll { item in found.contains { $0.id == item.id } } }
            return "Listo, \(Handy.list(found.map(\.name))) ya no \(found.count == 1 && !Handy.isMany(found[0].name) ? "está" : "están") en tu lista."
        case .doneShopping:
            guard !handyBook.items.isEmpty else { return nil }
            finishShopping()
            let left = handyBook.items.count
            return left == 0 ? "Listo, dejé la lista vacía. Me acuerdo de lo que compras seguido." : "Listo. Te \(left == 1 ? "quedó una cosa" : "quedaron \(left) cosas"): \(Handy.list(handyBook.items.map(\.name)))."
        case .clearList:
            guard !handyBook.items.isEmpty else { return "Tu lista ya está vacía." }
            changeHandy("Vacié tu lista de compras") { $0.items = [] }
            return "Listo, tu lista quedó vacía."

        case .owed(let who, let what, let isMine):
            let loan = HandyBook.Loan(who: Handy.title(who), what: Handy.owed(what, region: ErrandMaker.Known().region), isMine: isMine, at: now)
            guard changeHandy("Anoté lo que \(isMine ? "debes" : "te deben")", { $0.loans.insert(loan, at: 0) }) else { return full }
            return isMine ? "Anotado: le debes \(loan.what) a \(Handy.inside(loan.who))." : "Anotado: \(Handy.inside(loan.who)) te debe \(loan.what). Cuando quieras pedírselo, te dejo el mensaje listo."
        case .paid(let who, let what, let isMine):
            let all = handyBook.loans(of: who, isMine: isMine), found = all.filter { loan in what.map { Handy.isSame(loan: loan.what, said: $0) } ?? true }
            guard !found.isEmpty else { return nil }
            // Con dos cosas pendientes y sin decir cuál, la marca la persona.
            guard found.count == 1 else {
                doorAsked = .help(.page(.loans))
                return isMine ? "Le debes \(Handy.and(found.map(\.what))). Marca cuál ya está." : "Te debe \(Handy.and(found.map(\.what))). Marca cuál ya está."
            }
            settle(found[0])
            let rest = all.filter { $0.id != found[0].id }.map(\.what), name = Handy.inside(found[0].who)
            if isMine { return rest.isEmpty ? "Listo: ya no le debes nada a \(name)." : "Listo. Todavía le debes \(Handy.and(rest)) a \(name)." }
            return rest.isEmpty ? "Listo: \(name) ya no te debe nada." : "Listo. \(Handy.title(name)) todavía te debe \(Handy.and(rest))."
        case .owing(let who, let isMine):
            // Sin nada anotado, puede habérselo contado antes al asistente.
            guard !handyBook.loans.isEmpty else { return nil }
            let found = handyBook.loans(of: who, isMine: isMine)
            guard !found.isEmpty else {
                return who.map { isMine ? "Que yo sepa, no le debes nada a \($0)." : "Que yo sepa, \($0) no te debe nada." } ?? (isMine ? "Que yo sepa, no le debes nada a nadie." : "Que yo sepa, nadie te debe nada.")
            }
            if who == nil { doorAsked = .help(.page(.loans)) }
            let people = found.map(\.who).reduce(into: [String]()) { names, name in if !names.contains(where: { Handy.isSame($0, name) }) { names.append(name) } }
            return people.prefix(5).map { person in
                let theirs = Handy.and(found.filter { Handy.isSame($0.who, person) }.map { "\($0.what) (\(Handy.ago($0.at, now: now)))" })
                return isMine ? "Le debes \(theirs) a \(Handy.inside(person))." : "\(person) te debe \(theirs)."
            }.joined(separator: " ")

        case .spare(let minutes):
            doorAsked = .help(.spare(minutes))
            let spare = spareTime(now: now), length = minutes ?? spare.minutes ?? 30, fits = spareTasks(length, now: now)
            let until = minutes == nil ? spare.next.map { "Tienes hasta las \(NotificationCopy.clock($0.startTime)). " } ?? "" : ""
            if !fits.isEmpty { return until + "En \(FreeTime.length(length)) alcanzas a hacer \(fits.count == 1 ? "una cosa" : "\(fits.count) cosas"). Elige y empezamos." }
            if let longer = spareTasks(length, now: now, limit: 1, isPart: true).first { return until + "En \(FreeTime.length(length)) no cabe ninguna tarea entera, pero puedes avanzar en «\(longer.task.title)»." }
            return until + (tasks.contains { !$0.done } ? "Lo que te queda por hacer necesita otra hora del día." : "No tienes tareas pendientes. Ese rato es tuyo.")
        }
    }

    // MARK: Compras

    /// Con algo en el carro, se va eso y queda lo que faltó. Sin nada marcado, compró todo.
    func finishShopping() {
        changeHandy("Terminaste la compra") { book in
            if !book.items.contains(where: \.isTaken) { for index in book.items.indices { book.items[index].isTaken = true } }
            book.checkOut()
        }
    }

    // MARK: Lo que le deben

    func settle(_ loan: HandyBook.Loan) {
        changeHandy(loan.isMine ? "Ya le devolviste \(Handy.theirs(loan.what)) a \(Handy.inside(loan.who))" : "\(loan.who) ya te devolvió \(Handy.theirs(loan.what))") { book in
            book.loans.removeAll { $0.id == loan.id }
        }
    }

    // MARK: Un rato

    /// Cuánto falta para lo próximo de hoy. Sin nada más, no hay apuro.
    func spareTime(now: Date = NovaResponder.referenceNow, calendar: Calendar = .current) -> (minutes: Int?, next: FocusEvent?) {
        // Un recordatorio no corta el rato.
        let agenda = agendaWithSystemEvents.filter { $0.status == .scheduled && $0.isReminder != true && $0.startTime > now && calendar.isDate($0.startTime, inSameDayAs: now) }
        guard let next = agenda.min(by: { $0.startTime < $1.startTime }) else { return (nil, nil) }
        // Si hay que salir antes, el rato termina ahí.
        let minutes = Int(min(next.startTime, trip(to: next)?.leaveAt ?? next.startTime).timeIntervalSince(now) / 60)
        return minutes < 300 ? (minutes, next) : (nil, nil)
    }

    /// Lo que cabe: primero lo que vence, después lo importante, y de lo demás, lo que mejor aprovecha el rato.
    /// `isPart`: lo que no cabe entero, para avanzar.
    func spareTasks(_ minutes: Int, now: Date = NovaResponder.referenceNow, calendar: Calendar = .current, limit: Int = 4, isPart: Bool = false) -> [(task: FocusTask, minutes: Int)] {
        let clock = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now), isWeekend = calendar.isDateInWeekend(now)
        // Lo que ya tiene su hora hoy, la tiene.
        let booked = Set(agendaWithSystemEvents.filter { $0.status == .scheduled && calendar.isDate($0.startTime, inSameDayAs: now) }.flatMap(\.linkedTaskIds))
        let day = calendar.startOfDay(for: now)
        func urgency(_ task: FocusTask) -> Int {
            guard let due = task.dueDate else { return 3 }
            let days = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: due)).day ?? 99
            return days <= 0 ? 0 : days <= 2 ? 1 : 2
        }
        let fits: [(task: FocusTask, minutes: Int)] = tasks.compactMap { task in
            guard !task.done, !booked.contains(task.id) else { return nil }
            let length = task.usualMinutes
            guard isPart == (length > minutes) else { return nil }
            // Llamar al banco a las diez de la noche no se puede, aunque quepa.
            if let fit = AlertTheme.fit(task: task.title), !fit.isFlexible { guard fit.hours.contains(clock), fit.onWeekends || !isWeekend else { return nil } }
            return (task, length)
        }
        return Array(fits.sorted { one, other in
            let sign = isPart ? 1 : -1
            let first = (urgency(one.task), one.task.priority == .alta ? 0 : 1, sign * one.minutes), second = (urgency(other.task), other.task.priority == .alta ? 0 : 1, sign * other.minutes)
            return first != second ? first < second : one.task.title < other.task.title
        }.prefix(limit))
    }
}

#if DEBUG
extension FocusDataStore {
    /// `--handy-preview`: las ayudas con cosas inventadas. Las horas salen del reloj de los ejemplos.
    func previewHandy(now: Date = NovaResponder.referenceNow) {
        func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }
        let sums = ErrandMaker.amounts([1, 2], region: ErrandMaker.Known().region, isLimit: false).map(\.said)
        changeHandy { book in
            book.keep(.init(name: "El pasaporte", place: "en el cajón del velador", at: ago(96)))
            book.keep(.init(name: "El cargador de la cámara", place: "dentro de la mochila azul", at: ago(5)))
            book.keep(.init(name: "Las llaves de la bodega", place: "donde Ana", at: ago(1)))
            book.car = .init(latitude: -33.0458, longitude: -71.6197, address: "Av. Brasil 2100, Valparaíso", note: "Piso −2", at: now.addingTimeInterval(-3 * 3600))
            book.bought = ["Leche": 4, "Pan": 3, "Huevos": 3, "Café": 2, "Plátanos": 2]
            book.add(ShoppingWords.items(in: "leche, pan integral, dos kilos de tomates, café, detergente y helado"), at: now)
            if let index = book.items.firstIndex(where: { $0.name == "Café" }) { book.items[index].isTaken = true }
            book.loans = [.init(who: "Ana", what: sums[0], isMine: false, at: ago(9)), .init(who: "Diego", what: "un libro", isMine: false, at: ago(41)),
                          .init(who: "Pía", what: "\(sums[1]) por la entrada", isMine: true, at: ago(2))]
            book.pack("Clases", ["Computador", "Cargador"], at: ago(30))
            book.pack("Natación", ["Toalla", "Lentes", "Gorro"], at: ago(12))
            book.mentions = [.init(who: "Ana", what: "Devolverle el libro", at: ago(3)), .init(who: "Ana", what: "Preguntarle por el viaje", at: ago(1)), .init(who: "Diego", what: "Pedirle el cargador", at: ago(6))]
        }
        func soon(_ days: Int, _ hour: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: now).flatMap { Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: $0) } ?? now }
        for event in [FocusEvent(title: "Natación", startTime: soon(1, 19), endTime: soon(1, 20), section: .personal), FocusEvent(title: "Café con Ana", startTime: soon(2, 18), endTime: soon(2, 19), section: .personal)] { addEvent(event) }
        propose("Pía", plan: "Tomar un café", when: .soon, now: now)
        keepExpiry("el pasaporte", day: now.addingTimeInterval(72 * 86_400), now: now)
        keepExpiry("el cupón del cine", day: now.addingTimeInterval(6 * 86_400), now: now)
        // Un cambio más, sin «Deshacer», y el aviso del anterior no aparece al abrir.
        changeHandy { $0.bought["Leche"] = 5 }
    }
}
#endif
