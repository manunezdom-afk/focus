import Foundation

/// Algo de todos los días, o de lunes a viernes, visto en su última fecha. Se guarda como
/// actividades sueltas y nada las renueva: un «todos los días» se acababa solo a las dos semanas.
struct DailySeries: Equatable {
    /// La última fecha: de aquí salen las que siguen.
    let last: FocusEvent
    let weekdaysOnly: Bool

    /// Con cuántos días de anticipación se ofrece seguir.
    static let notice = 3

    static func key(_ event: FocusEvent, calendar: Calendar = .current) -> String {
        let time = calendar.dateComponents([.hour, .minute], from: event.startTime)
        return "\(PersonalHabits.normalized(event.title))-\(time.hour ?? 0):\(time.minute ?? 0)"
    }

    static func all(in events: [FocusEvent], calendar: Calendar = .current) -> [DailySeries] {
        Dictionary(grouping: events.filter { $0.effectiveSource == .local && $0.status != .cancelled }) { key($0, calendar: calendar) }.values.compactMap { group in
            guard let last = group.max(by: { $0.startTime < $1.startTime }),
                  let from = calendar.date(byAdding: .day, value: -13, to: calendar.startOfDay(for: last.startTime)) else { return nil }
            // En sus últimas dos semanas, casi todos los días: alguno se pudo borrar o mover.
            let days = Set(group.map { calendar.startOfDay(for: $0.startTime) }).filter { $0 >= from }
            let weekdaysOnly = !days.contains { isWeekend($0, calendar) }
            return days.count >= (weekdaysOnly ? 9 : 12) ? DailySeries(last: last, weekdaysOnly: weekdaysOnly) : nil
        }.sorted { ($0.last.startTime, $0.last.id.uuidString) < ($1.last.startTime, $1.last.id.uuidString) }
    }

    /// Las que terminan en estos días, o terminaron ayer.
    static func ending(in events: [FocusEvent], now: Date, calendar: Calendar = .current) -> [DailySeries] {
        let today = calendar.startOfDay(for: now)
        guard let from = calendar.date(byAdding: .day, value: -1, to: today),
              let until = calendar.date(byAdding: .day, value: notice + 1, to: today) else { return [] }
        return all(in: events, calendar: calendar).filter { $0.last.startTime >= from && $0.last.startTime < until }
    }

    /// Dos semanas más, con la misma hora, los mismos avisos y la misma alarma.
    func next(after now: Date, calendar: Calendar = .current) -> [FocusEvent] {
        let length = last.endTime.map { $0.timeIntervalSince(last.startTime) }
        let time = calendar.dateComponents([.hour, .minute], from: last.startTime)
        var result: [FocusEvent] = []
        for offset in 1...30 where result.count < (weekdaysOnly ? 10 : 14) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: last.startTime)),
                  !(weekdaysOnly && Self.isWeekend(day, calendar)),
                  let start = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day),
                  start > now else { continue }
            result.append(FocusEvent(
                title: last.title, notes: last.notes, startTime: start, endTime: length.map(start.addingTimeInterval),
                section: last.section, location: last.location, isReminder: last.isReminder,
                inferredDuration: last.inferredDuration, reminderOffsets: last.reminderOffsets,
                reminderNotes: last.reminderNotes, subtitle: last.subtitle, alarm: last.alarm
            ))
        }
        return result
    }

    private static func isWeekend(_ day: Date, _ calendar: Calendar) -> Bool {
        [1, 7].contains(calendar.component(.weekday, from: day))
    }
}

/// Lo que Focus aprende de cómo usa la persona su agenda: qué repite cada
/// semana, con cuánta anticipación le gusta que le avisen y a qué hora suele
/// empezar su día. Se calcula en el iPhone con las actividades guardadas: no
/// usa IA ni envía nada fuera del dispositivo.
enum PersonalHabits {
    /// Algo que la persona hace el mismo día de la semana, más o menos a la
    /// misma hora.
    struct Weekly: Equatable, Identifiable {
        /// Estable para el mismo título y día de la semana.
        let id: String
        /// Como lo escribió la última vez.
        let title: String
        /// 1 = domingo … 7 = sábado, como `Calendar`.
        let weekday: Int
        /// Hora habitual, en minutos desde la medianoche.
        let startMinutes: Int
        /// Duración habitual; `nil` si es algo puntual.
        let durationMinutes: Int?
        let section: EventSection
        let isReminder: Bool
        /// Avisos que llevaba la última vez.
        let reminderOffsets: [Int]
        /// En cuántas semanas distintas apareció.
        let weeks: Int
    }

    /// Semanas hacia atrás que se miran.
    static let lookbackWeeks = 6
    /// Semanas distintas que hacen falta para llamarlo costumbre.
    static let minimumWeeks = 3
    /// Minutos de diferencia que todavía cuentan como «la misma hora».
    static let tolerance = 90

    /// Lo que se repite cada semana. Solo cuentan actividades creadas en
    /// Focus que no se cancelaron; lo que ya se repite solo en el calendario
    /// del iPhone no necesita que nadie lo proponga.
    static func weekly(events: [FocusEvent], now: Date, calendar: Calendar = .current) -> [Weekly] {
        let today = calendar.startOfDay(for: now)
        guard let from = calendar.date(byAdding: .day, value: -7 * lookbackWeeks, to: today) else { return [] }
        struct Seen {
            let event: FocusEvent
            let minutes: Int
            let week: Int
        }
        var groups: [String: [Seen]] = [:]
        for event in events where event.effectiveSource == .local && event.status != .cancelled
            && event.startTime >= from && event.startTime < today {
            let key = normalized(event.title)
            guard !key.isEmpty else { continue }
            let daysAgo = calendar.dateComponents([.day], from: calendar.startOfDay(for: event.startTime), to: today).day ?? 0
            guard daysAgo >= 1 else { continue }
            let weekday = calendar.component(.weekday, from: event.startTime)
            groups["\(weekday)-\(key)", default: []].append(
                Seen(event: event, minutes: minutes(of: event.startTime, calendar), week: (daysAgo - 1) / 7))
        }
        return groups.compactMap { id, seen -> Weekly? in
            guard let usual = median(seen.map(\.minutes)) else { return nil }
            let steady = seen.filter { abs($0.minutes - usual) <= tolerance }
                .sorted { $0.event.startTime > $1.event.startTime }
            let weeks = Set(steady.map(\.week))
            // Tiene que seguir viva: si hace más de dos semanas que no aparece, ya no es una costumbre.
            guard weeks.count >= minimumWeeks, let latest = steady.first, (weeks.min() ?? .max) <= 1,
                  let start = median(steady.map(\.minutes)) else { return nil }
            // Lo puntual se guarda con un fin de relleno: no cuenta como duración.
            let points = steady.filter { $0.event.displayAsPointInTime }.count
            let isPoint = points * 2 > steady.count
            let lengths = steady.compactMap { item -> Int? in
                guard !item.event.displayAsPointInTime, let end = item.event.endTime,
                      end > item.event.startTime else { return nil }
                return Int(end.timeIntervalSince(item.event.startTime) / 60)
            }
            let reminders = steady.filter { $0.event.isReminder == true }.count
            return Weekly(
                id: "habit-\(id)",
                title: latest.event.title.trimmingCharacters(in: .whitespacesAndNewlines),
                weekday: calendar.component(.weekday, from: latest.event.startTime),
                startMinutes: (start / 5) * 5,
                durationMinutes: isPoint ? nil : median(lengths),
                section: mostCommon(steady.map(\.event.section)) ?? latest.event.section,
                isReminder: reminders * 2 > steady.count,
                reminderOffsets: (latest.event.reminderOffsets ?? []).filter { $0 >= 0 },
                weeks: weeks.count
            )
        }.sorted {
            if $0.weekday != $1.weekday { return $0.weekday < $1.weekday }
            if $0.startMinutes != $1.startMinutes { return $0.startMinutes < $1.startMinutes }
            return $0.id < $1.id
        }
    }

    /// Con cuántos minutos de anticipación suele pedir sus avisos. `nil` si
    /// todavía no hay suficientes para saberlo o si no hay uno que domine.
    static func usualReminderLead(events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Int? {
        guard let from = calendar.date(byAdding: .day, value: -8 * 7, to: now) else { return nil }
        let leads = events.compactMap { event -> Int? in
            guard event.effectiveSource == .local, event.status != .cancelled, event.startTime >= from else { return nil }
            return (event.reminderOffsets ?? []).filter { $0 > 0 }.min()
        }
        guard leads.count >= 4, let favorite = mostCommon(leads),
              leads.filter({ $0 == favorite }).count * 2 >= leads.count else { return nil }
        return favorite
    }

    /// A qué hora suele tener lo primero del día, en minutos desde la
    /// medianoche. Mira las últimas cuatro semanas y solo las mañanas.
    static func usualDayStart(events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Int? {
        let today = calendar.startOfDay(for: now)
        guard let from = calendar.date(byAdding: .day, value: -28, to: today) else { return nil }
        var firstByDay: [Date: Int] = [:]
        for event in events where event.status != .cancelled && event.startTime >= from && event.startTime < today {
            let value = minutes(of: event.startTime, calendar)
            guard (5 * 60)..<(12 * 60) ~= value else { continue }
            let day = calendar.startOfDay(for: event.startTime)
            firstByDay[day] = min(firstByDay[day] ?? value, value)
        }
        guard firstByDay.count >= 5 else { return nil }
        return median(Array(firstByDay.values))
    }

    /// Hora para el resumen de la mañana: media hora antes de lo primero del
    /// día, en un cuarto de hora exacto. Sin datos, las 8:00.
    static func suggestedSummaryMinutes(events: [FocusEvent], now: Date, calendar: Calendar = .current) -> Int {
        guard let start = usualDayStart(events: events, now: now, calendar: calendar) else { return MorningSummary.defaultMinutes }
        return MorningSummary.clamp(((start - 30) / 15) * 15)
    }

    /// «Los lunes», «Los sábados».
    static func weekdayPlural(_ weekday: Int) -> String {
        switch weekday {
        case 1: return "Los domingos"
        case 2: return "Los lunes"
        case 3: return "Los martes"
        case 4: return "Los miércoles"
        case 5: return "Los jueves"
        case 6: return "Los viernes"
        default: return "Los sábados"
        }
    }

    /// El título sin mayúsculas, tildes ni signos: «¡Fútbol 5!» y «futbol 5»
    /// son la misma costumbre.
    static func normalized(_ title: String) -> String {
        title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
            .components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func minutes(of date: Date, _ calendar: Calendar) -> Int {
        calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

    private static func median(_ values: [Int]) -> Int? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return sorted.count % 2 == 1 ? sorted[middle] : (sorted[middle - 1] + sorted[middle]) / 2
    }

    /// El valor más repetido; en un empate, el primero que apareció.
    private static func mostCommon<Value: Hashable>(_ values: [Value]) -> Value? {
        var counts: [Value: Int] = [:]
        for value in values { counts[value, default: 0] += 1 }
        guard let best = counts.values.max() else { return nil }
        return values.first { counts[$0] == best }
    }
}
