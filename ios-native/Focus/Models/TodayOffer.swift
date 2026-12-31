import Foundation

/// Lo que Focus pone en Hoy sin que se lo pidan. Va una sola cosa a la vez, debajo del día y cerrada: al abrir la app, lo primero
/// es lo de la persona. Lo demás espera su turno, y casi todo está también en la pestaña Focus.
enum TodayOffer: String, CaseIterable {
    /// Algo quedó atrás y todavía viene más: sirve ahora o no sirve.
    case lateDay
    /// Dos cosas de hoy se cruzan.
    case clash
    /// Empiezan hoy unas vacaciones o unas pruebas, o volvió de vacaciones. Antes que el día armado: cambia la semana entera, y a quien
    /// parte de vacaciones no se le ordena el día.
    case mode
    /// Lo que falta de hoy, armado entero.
    case plan
    /// Un mensaje que Focus le escribió.
    case note
    /// Algo para decidir hoy.
    case decision
    case firstSteps
    /// Preguntas que se hacen una sola vez.
    case calendarUse, dayNotes
    case idea

    /// Trata de la agenda que viene: va pegado a lo que toca ahora. Lo demás espera al final del día.
    var changesTheDay: Bool { [.lateDay, .clash, .plan].contains(self) }

    /// Lo primero de lo que está esperando. A quien recién empieza, los primeros pasos le van antes: si no, al dar el primero
    /// perdería de vista los que siguen.
    static func next(stepsLead: Bool, isWaiting: (TodayOffer) -> Bool) -> TodayOffer? {
        let order = allCases.filter { $0 != .firstSteps || !stepsLead }
        guard stepsLead, let place = order.firstIndex(of: .plan) else { return order.first(where: isWaiting) }
        return (order[..<place] + [.firstSteps] + order[place...]).first(where: isWaiting)
    }
}

/// Dos cosas de hoy que se cruzan, como se dice en Hoy: «Clase de yoga» y «Cena», a las 18:30.
struct TodayClash: Equatable {
    let id: String
    let detail: String
}
