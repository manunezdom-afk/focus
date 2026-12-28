import Foundation

/// La línea chica bajo «Ahora» y «Lo próximo»: cuánto falta para que empiece, o cuánto le queda.
struct EventCountdown: Equatable {
    /// «En 25 min», «Quedan 50 min».
    let left: String
    /// «hasta las 11:00», si se sabe cuándo termina.
    let until: String?
    /// Cuánto va, de 0 a 1, mientras dura.
    let progress: Double?

    init(_ event: FocusEvent, now: Date) {
        let end = event.isReminder == true || event.displayAsPointInTime ? nil : event.knownEnd
        if let end, end <= now {
            (left, until, progress) = ("Terminó a \(FocusSession.at(end))", nil, nil)
            return
        }
        until = end.map { "hasta \(FocusSession.at($0))" }
        // «Llegar a la reunión» no empieza: es la hora de estar ahí.
        let isMoment = DayMoment(event.title, end: event.knownEnd) != nil
        guard event.startTime <= now else {
            let minutes = Self.minutes(from: now, to: event.startTime)
            // Con mucho por delante, los minutos no le sirven a nadie.
            left = minutes < 2 ? (isMoment ? "Ya es hora" : "Ya empieza") : minutes < 240 ? "En \(FreeTime.length(minutes))" : "En unas \(Int((Double(minutes) / 60).rounded())) horas"
            progress = nil
            return
        }
        guard let end else {
            let minutes = Self.minutes(from: event.startTime, to: now)
            if isMoment { left = minutes < 1 ? "Ya es hora" : "Hace \(FreeTime.length(minutes))" }
            else { left = minutes < 1 ? "Empieza ahora" : "Empezó hace \(FreeTime.length(minutes))" }
            progress = nil
            return
        }
        let minutes = Self.minutes(from: now, to: end)
        left = minutes < 2 ? "Está por terminar" : "\(minutes >= 60 && minutes < 120 ? "Queda" : "Quedan") \(FreeTime.length(minutes))"
        progress = now.timeIntervalSince(event.startTime) / end.timeIntervalSince(event.startTime)
    }

    /// Hacia arriba: a las 9:59:30 falta un minuto para las 10:00, no cero.
    private static func minutes(from start: Date, to end: Date) -> Int { Int((end.timeIntervalSince(start) / 60).rounded(.up)) }
}
