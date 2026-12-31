import Foundation

/// Cuánto suele tomar cada tipo de cosa y a qué hora tiene sentido, para que al armar el día «Llamar al banco» no ocupe lo mismo que
/// «Escribir el informe» ni «Comprar pan» quede a las nueve de la noche. Es el punto de partida: manda lo que dice el título, lo que a
/// la persona le tomó otras veces y lo que ella cambie.
extension AlertTheme {
    struct Fit: Equatable {
        /// Lo que conviene hacer de una vez: trámites, compras, la casa.
        enum Group { case desk, out, home }

        let minutes: Int
        /// Desde y hasta cuándo se puede, en minutos desde la medianoche.
        var hours: ClosedRange<Int>
        /// Cuándo conviene, si se sabe.
        var best: ClosedRange<Int>?
        var group: Group?
        /// Pide cabeza: va en la hora en que la persona rinde más.
        var needsFocus = false
        /// Un trámite del lunes no se hace el domingo.
        var onWeekends = true
        /// Con el día lleno puede ir fuera de esas horas. Llamar a una oficina o comprar, no.
        var isFlexible = true
    }

    private static func between(_ from: Double, _ to: Double) -> ClosedRange<Int> { Int(from * 60)...Int(to * 60) }

    /// `nil`: depende de otras personas, de un lugar o de su propia hora, y Focus no se la inventa.
    var fit: Fit? {
        switch self {
        // Trámites cortos
        case .call: return Fit(minutes: 15, hours: Self.between(9, 20), group: .desk, isFlexible: false)
        case .arrange: return Fit(minutes: 15, hours: Self.between(9, 20), group: .desk, isFlexible: false)
        case .message, .send, .pay: return Fit(minutes: 15, hours: Self.between(8, 21), best: Self.between(9, 21), group: .desk)
        case .handIn: return Fit(minutes: 30, hours: Self.between(8, 21), best: Self.between(9, 21), group: .desk)
        case .paperwork: return Fit(minutes: 45, hours: Self.between(9, 17), best: Self.between(9, 13), group: .desk, onWeekends: false, isFlexible: false)
        case .lovedCall: return Fit(minutes: 30, hours: Self.between(10, 21), best: Self.between(17, 21))
        case .talkWith: return Fit(minutes: 30, hours: Self.between(9, 20))
        // Lo que pide cabeza: el trabajo, en la mañana; estudiar, al volver de clases
        case .work, .focus, .writing: return Fit(minutes: 60, hours: Self.between(8, 21), best: Self.between(9, 13), needsFocus: true)
        case .review, .prepare: return Fit(minutes: 30, hours: Self.between(8, 21), best: Self.between(9, 13), needsFocus: true)
        case .study: return Fit(minutes: 60, hours: Self.between(8, 21), best: Self.between(16, 20), needsFocus: true)
        case .practice: return Fit(minutes: 45, hours: Self.between(8, 21), best: Self.between(16, 20), needsFocus: true)
        case .language: return Fit(minutes: 30, hours: Self.between(8, 21), best: Self.between(16, 20), needsFocus: true)
        // Salir a algo
        case .buy, .bring: return Fit(minutes: 30, hours: Self.between(10, 20), group: .out, isFlexible: false)
        case .gift: return Fit(minutes: 45, hours: Self.between(10, 20), group: .out, isFlexible: false)
        case .shopping: return Fit(minutes: 60, hours: Self.between(10, 20), group: .out, isFlexible: false)
        case .package: return Fit(minutes: 30, hours: Self.between(9, 19), group: .out, isFlexible: false)
        case .car, .repair: return Fit(minutes: 45, hours: Self.between(9, 19), group: .out)
        case .fuel: return Fit(minutes: 15, hours: Self.between(8, 21), group: .out)
        // La casa
        case .cleaning: return Fit(minutes: 45, hours: Self.between(9, 21), group: .home)
        case .chore, .laundry: return Fit(minutes: 30, hours: Self.between(9, 21), group: .home)
        case .trash, .plants: return Fit(minutes: 15, hours: Self.between(8, 21), best: Self.between(17, 21), group: .home)
        case .cooking: return Fit(minutes: 45, hours: Self.between(10, 21), best: Self.between(18, 21), group: .home)
        case .luggage: return Fit(minutes: 30, hours: Self.between(9, 22), best: Self.between(18, 22), group: .home)
        case .moving: return Fit(minutes: 120, hours: Self.between(9, 20))
        case .pet, .baby: return Fit(minutes: 30, hours: Self.between(8, 21))
        // Moverse, por gusto y parar
        case .gym, .swim, .yoga, .sport, .bike: return Fit(minutes: 60, hours: Self.between(7, 21), best: Self.between(17, 21))
        case .run: return Fit(minutes: 45, hours: Self.between(7, 21), best: Self.between(17, 21))
        case .walk: return Fit(minutes: 30, hours: Self.between(7, 21), best: Self.between(17, 20))
        case .outdoors: return Fit(minutes: 90, hours: Self.between(9, 20))
        case .reading, .listen: return Fit(minutes: 30, hours: Self.between(8, 22), best: Self.between(18, 22))
        case .photo, .record, .paint: return Fit(minutes: 45, hours: Self.between(9, 22))
        case .screen: return Fit(minutes: 90, hours: Self.between(12, 24), best: Self.between(19, 22))
        case .game: return Fit(minutes: 60, hours: Self.between(12, 22), best: Self.between(18, 22))
        case .rest: return Fit(minutes: 45, hours: Self.between(14, 22), best: Self.between(17, 22))
        case .nap: return Fit(minutes: 30, hours: Self.between(14, 17))
        case .meditate: return Fit(minutes: 15, hours: Self.between(7, 22), best: Self.between(18, 22))
        // El título no dice de qué se trata
        case .personal, .reminder: return Fit(minutes: 30, hours: Self.between(9, 21))
        case .visit, .family, .pickup, .dropOff, .catchUp, .drinks, .date, .mealOut, .birthday, .myBirthday, .party, .graduation, .meeting, .interview, .video, .present, .shift,
             .exam, .lesson, .match, .watchMatch, .hike, .doctor, .dentist, .vaccine, .therapy, .vet, .medicine, .water, .flight, .trip, .hotel, .transit, .show, .concert, .museum,
             .haircut, .grooming, .meal, .shower, .sleep, .wake, .faith, .farewell: return nil
        }
    }

    /// Tiene su propio momento o no es algo por hacer: ni se le busca un rato ni se pregunta a qué hora.
    var isNoErrand: Bool { [.birthday, .myBirthday, .medicine, .water, .meal, .shower, .sleep, .wake].contains(self) }

    /// Hay que llegar: antes hace falta más aire que entre dos cosas del escritorio.
    var isAway: Bool {
        switch self {
        case .visit, .family, .pickup, .dropOff, .catchUp, .drinks, .date, .mealOut, .birthday, .myBirthday, .party, .graduation, .interview, .shift, .exam, .lesson, .match, .watchMatch,
             .gym, .run, .bike, .hike, .swim, .sport, .doctor, .dentist, .vaccine, .therapy, .vet, .flight, .trip, .hotel, .transit, .outdoors, .show, .concert, .museum, .haircut, .grooming,
             .faith, .farewell, .shopping, .buy, .gift, .package: return true
        default: return false
        }
    }

    /// El tipo de actividad que cuenta para una meta: «Salir a correr» también es ejercicio.
    var counted: EventSection? {
        switch self {
        case .gym, .run, .walk, .bike, .hike, .swim, .yoga, .sport, .match: return .entrenamiento
        case .study, .exam, .lesson, .language, .practice: return .estudio
        default: return nil
        }
    }
}

extension AlertTheme {
    /// Cuánto toma algo por hacer y cuándo se puede, según cómo se escribió. `nil` si tiene su propia hora.
    static func fit(task title: String) -> Fit? { AlertTheme(task: title).fit(for: title) }

    /// Lo mismo, si ya se sabe de qué se trata.
    func fit(for title: String) -> Fit? {
        guard var fit else { return nil }
        let words = AboutMe.fold(title).split { !$0.isLetter && !$0.isNumber }.map(String.init)
        // «Ir al banco» es salir, y se aprovecha para lo demás de afuera.
        if fit.group == .desk, ["ir", "pasar"].contains(words.first ?? "") { fit.group = .out }
        // Un trámite sin ventanilla se hace desde la casa, a cualquier hora: «Postular a la beca».
        if self == .paperwork, fit.group == .desk, Set(words).isDisjoint(with: ["carnet", "cedula", "pasaporte", "licencia", "visa", "notaria", "registro", "municipalidad", "consulado", "embajada", "banco", "oficina"]) {
            (fit.hours, fit.onWeekends, fit.isFlexible) = (Self.between(9, 21), true, true)
        }
        return fit
    }

    /// De qué se trata algo por hacer. Un aviso acompaña lo que ya tiene su hora; una tarea es el trabajo de antes: «Terminar la presentación» es
    /// prepararla, no darla, y «Trabajo de historia» no es ir a trabajar.
    init(task title: String) {
        let theme = AlertTheme(title: title, section: .personal)
        self = Self.work(behind: title, theme) ?? theme
    }

    private static func work(behind title: String, _ theme: AlertTheme) -> AlertTheme? {
        var text = title
        if case .action(let said) = SpokenTitle(title) { text = said }
        let words = AboutMe.fold(text).split { !$0.isLetter && !$0.isNumber }.map(String.init), verb = words.first ?? "", all = Set(words)
        func has(_ list: Set<String>) -> Bool { !all.isDisjoint(with: list) }
        // Lo que tiene su propia hora, o depende de quien muestra o recibe.
        if [.language, .paperwork].contains(theme), ["clase", "clases"].contains(verb) { return .lesson }
        if theme == .paperwork, verb == "cita" { return .meeting }
        if words.contains("ver") || verb == "visitar", has(["departamento", "depto", "casa"]) { return .visit }
        // Un momento en la impresora o el teléfono, sea lo que sea.
        if ["imprimir", "escanear", "publicar", "postear"].contains(verb) { return .send }
        if ["felicitar", "saludar"].contains(verb) { return .message }
        if ["ir", "pasar"].contains(verb), has(["correo", "correos"]) { return .package }
        let isMaking = ["hacer", "terminar", "acabar", "avanzar", "completar", "empezar", "comenzar", "seguir", "continuar", "preparar", "armar", "escribir", "crear", "editar"].contains(verb)
        // Una presentación se prepara, se ensaya o se manda; darla tiene su hora.
        if has(["presentacion", "disertacion", "exposicion", "ponencia", "charla", "ppt", "powerpoint", "diapositivas", "discurso"]) {
            if ["practicar", "ensayar", "repasar"].contains(verb) { return .practice }
            if isMaking { return .work }
        }
        // Lo hecho se manda en un momento.
        if ["subir", "enviar", "mandar"].contains(verb) {
            if [.study, .work, .photo, .record, .personal, .present, .shift].contains(theme) { return .send }
            if theme == .message, has(["postulacion", "solicitud", "formulario", "documento", "documentos", "papeles", "informe", "boleta", "factura", "contrato", "cv", "curriculum", "archivo", "comprobante"]) { return .send }
        }
        if has(["tarea", "tareas"]), has(["casa", "hogar"]), theme != .buy { return .cleaning }
        if [.present, .language, .lesson, .personal, .shift].contains(theme) {
            if has(["tarea", "tareas", "guia", "guias", "ejercicios", "cuestionario", "resumen"]) || isMaking && has(["ensayo", "curso", "modulo"]) { return .study }
            // «Trabajo de historia», no «Trabajo de 9 a 18».
            if let at = words.firstIndex(of: "trabajo"), at + 2 < words.count, ["de", "del", "sobre", "para"].contains(words[at + 1]), Int(words[at + 2]) == nil,
               !["manana", "tarde", "noche", "hoy", "medio"].contains(words[at + 2]) { return .study }
            if theme == .shift, isMaking || verb == "trabajar" { return .work }
        }
        if ["programar", "arreglar", "corregir", "probar", "disenar"].contains(verb) || isMaking, has(["bug", "bugs", "codigo", "web", "pagina", "app", "script", "logo"]) { return .work }
        if theme == .personal, ["editar", "disenar", "diseno", "redactar"].contains(verb) { return .work }
        if theme == .personal, isMaking, has(["lista", "listado", "cotizacion"]) { return .send }
        if theme == .writing, has(["diario"]) { return .meditate }
        if verb == "pintar", has(["pieza", "dormitorio", "cuarto", "habitacion", "casa", "pared", "paredes", "muro", "reja", "living", "cocina", "bano"]) { return .moving }
        // Lo de la casa.
        if ["armar", "colgar", "instalar", "montar", "cambiar", "arreglar", "reparar", "cortar", "podar"].contains(verb),
           has(["mueble", "muebles", "repisa", "estante", "cuadro", "cuadros", "cortina", "cortinas", "lampara", "ampolleta", "bombilla", "llave", "puerta", "ventana", "enchufe", "silla", "mesa",
                "cama", "pasto", "cesped", "jardin", "plantas"]) { return .chore }
        if verb == "hacer", has(["cama", "camas"]) { return .chore }
        if theme == .birthday, isMaking || verb == "decorar", has(["torta", "pastel", "queque", "galletas"]) { return .cooking }
        if [.prepare, .personal, .bring].contains(theme), has(["mochila", "bolso", "colacion", "uniforme"]), verb != "comprar" { return .luggage }
        // Un momento en el teléfono o el computador.
        if has(["correo", "correos", "mail", "mails"]), [.reading, .personal].contains(theme) { return .send }
        if ["cambiar", "crear"].contains(verb), has(["contrasena", "clave", "cuenta", "plan", "grupo"]) { return .send }
        if ["actualizar", "respaldar", "descargar", "instalar", "configurar", "cargar", "recargar", "llenar", "rellenar"].contains(verb),
           [.personal, .paperwork, .transit, .pay].contains(theme) { return .send }
        if ["pensar", "decidir", "elegir"].contains(verb) { return .send }
        switch theme {
        case .personal where has(["licencia", "pasaporte", "carnet", "cedula", "visa", "permiso", "patente", "certificado"]): return .paperwork
        case .meeting where ["hablar", "conversar"].contains(verb): return .talkWith
        case .faith where ["rezar", "orar"].contains(verb): return .meditate
        default: return nil
        }
    }
}

extension FocusTask {
    /// Lo que dice su título o, si no, lo que suele tomar algo así.
    var usualMinutes: Int { DayPlanner.said(in: title) ?? AlertTheme.fit(task: title)?.minutes ?? 60 }
}

extension Goal {
    /// A qué hora va un rato para esta meta: descansar y estar con los suyos, en la tarde; lo que pide cabeza, cuando rinde más.
    var fit: AlertTheme.Fit {
        if [.personal, .descanso].contains(section) { return AlertTheme.Fit(minutes: minutes, hours: 10 * 60...22 * 60, best: 17 * 60...21 * 60) }
        if section == .entrenamiento { return AlertTheme.Fit(minutes: minutes, hours: 7 * 60...21 * 60, best: 17 * 60...21 * 60) }
        return AlertTheme.Fit(minutes: minutes, hours: 8 * 60...21 * 60, best: 9 * 60...13 * 60, needsFocus: true)
    }
}
