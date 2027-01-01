import Foundation

/// Entre qué horas puede escribirle Focus sin que se lo pidan, si la persona lo eligió. Lo respetan los mensajes del día, el aviso sobre su
/// día y el de su semana. Los recordatorios, las alarmas y el resumen de la mañana tienen su propia hora.
struct WritingHours: Codable, Hashable {
    enum Weekend: String, Codable, CaseIterable, Identifiable {
        case same, later, never

        var id: String { rawValue }

        /// Uno que esta versión no conoce no puede borrar el resto de los ajustes.
        init(from decoder: Decoder) throws {
            self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .same
        }

        var label: String {
            switch self {
            case .same: return "Igual"
            case .later: return "Desde las \(WritingHours.clock(WritingHours.lateStart))"
            case .never: return "Sin mensajes"
            }
        }
    }

    /// En minutos desde la medianoche. nil: según su ritmo.
    var from: Int?
    var until: Int?
    /// nil: igual que los demás días.
    var weekend: Weekend?

    typealias Span = (open: Int, close: Int)

    /// Lo de siempre, para quien no ha dicho a qué hora se levanta ni se duerme.
    static let usual: Span = (10 * 60, 21 * 60)
    static let lateStart = 11 * 60
    /// Las horas que se pueden elegir, y lo menos que puede durar el tramo.
    static let earliest = 6 * 60, latest = 23 * 60, shortest = 60

    /// Todo como viene: no hace falta guardarlo.
    var isUsual: Bool { from == nil && until == nil && (weekend ?? .same) == .same }

    /// El tramo de ese día, o nada si ese día no quiere mensajes.
    func span(on day: Date, usual: Span = Self.usual, calendar: Calendar = .current) -> Span? {
        let rests = calendar.isDateInWeekend(day) ? weekend ?? .same : .same
        guard rests != .never else { return nil }
        let open = rests == .later ? max(from ?? usual.open, Self.lateStart) : from ?? usual.open
        let close = until ?? usual.close
        return close - open >= 30 ? (open, close) : nil
    }

    /// Lo que puede elegir en «Desde» y en «Hasta»: siempre queda al menos una hora entre las dos.
    static func starts(before close: Int) -> [Int] { Array(stride(from: earliest, through: min(latest, close) - shortest, by: 60)) }
    static func ends(after open: Int) -> [Int] { Array(stride(from: (open + shortest + 59) / 60 * 60, through: latest, by: 60)) }

    /// «9:00», «21:00»: la app lo muestra después con el reloj de cada iPhone (`OwnClock`).
    static func clock(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60 % 24, minutes % 60) }

    /// Lo que eligió, dicho en una frase: «Te escribe hasta tres veces al día, entre las 10:00 y las 21:00.»
    func told(_ pace: AssistantPace, usual: Span = Self.usual) -> String { sentence(pace, usual: usual, isFocus: false) }

    /// Lo mismo, dicho por Focus en la conversación: «Te escribo…».
    func said(_ pace: AssistantPace, usual: Span = Self.usual) -> String { sentence(pace, usual: usual, isFocus: true) }

    private func sentence(_ pace: AssistantPace, usual: Span, isFocus: Bool) -> String {
        let often: String
        switch pace {
        case .quiet: return isFocus ? "No te escribo si no me hablas." : "No te escribe si no le hablas."
        case .one: often = "una vez al día, a lo más"
        case .two: often = "hasta dos veces al día"
        case .three: often = "hasta tres veces al día"
        }
        let open = from ?? usual.open, close = until ?? usual.close
        return "Te \(isFocus ? "escribo" : "escribe") \(often), entre las \(Self.clock(open)) y las \(Self.clock(close))."
    }

    /// Lo que cambia sábado y domingo, si cambia.
    func toldOfWeekend(usual: Span = Self.usual, isFocus: Bool = false) -> String? {
        switch weekend ?? .same {
        case .same: return nil
        case .later: return (from ?? usual.open) < Self.lateStart ? "Sábado y domingo, desde las \(Self.clock(Self.lateStart))." : nil
        case .never: return "Sábado y domingo no te \(isFocus ? "escribo" : "escribe")."
        }
    }

    /// Cambia una de las dos horas, o ambas. La que no dijo se corre solo si no queda tramo: «no me escribas después de las 10 de la
    /// mañana», a quien le escribía desde las 10.
    mutating func set(from: Int?, until: Int?, usual: Span = Self.usual) {
        var open = from ?? self.from ?? usual.open, close = until ?? self.until ?? usual.close
        if close - open < Self.shortest {
            if from == nil { open = max(Self.earliest, close - 3 * 60) } else { close = min(Self.latest, open + 3 * 60) }
        }
        // Lo mismo de siempre no se guarda: así sigue cambiando con su ritmo.
        (self.from, self.until) = (open == usual.open ? nil : open, close == usual.close ? nil : close)
    }
}
