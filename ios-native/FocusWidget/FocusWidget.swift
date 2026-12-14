import WidgetKit
import SwiftUI

// Widgets de Focus.
//
// • "Mi Día" (FocusTodayWidget): Nova lee tu día y te dice lo que importa
//   AHORA — el bloque en curso con su progreso en vivo, lo próximo con
//   cuenta regresiva, los huecos libres, el cierre del día — con una frase
//   en la voz de Nova que cambia según el momento. Pantalla de inicio
//   (pequeño, mediano, grande) y pantalla bloqueada (círculo, rectángulo,
//   línea).
// • "Nova" (FocusNovaWidget): acceso directo para hablarle a Nova, lanzar
//   una acción o abrir la bandeja, con la racha a la vista.
//
// Datos: la app escribe snapshots JSON livianos en el App Group
// (`group.me.usefocus.app`): `widget.events.v1` (eventos de 7 días) y
// `widget.meta.v1` (racha y sugerencias pendientes). Ver
// FocusDataStore.syncWidgetSnapshot / syncWidgetMeta. El widget NO toca la
// red: todo lo "inteligente" se calcula aquí, localmente, en cada entrada
// del timeline.
//
// Toques: abren la app con enlaces `usefocus://…` que resuelve
// NavigationCoordinator.handle(deepLink:).

private let appGroupId = "group.me.usefocus.app"
private let snapshotKey = "widget.events.v1"
private let metaKey = "widget.meta.v1"

// MARK: - Marca

private enum Brand {
    static let violet   = Color(red: 0.357, green: 0.302, blue: 1.000) // #5B4DFF
    static let electric = Color(red: 0.220, green: 0.518, blue: 1.000) // #3884FF
    static let cyan     = Color(red: 0.302, green: 0.765, blue: 0.996) // #4DC3FE
    static let purple   = Color(red: 0.486, green: 0.227, blue: 0.929) // #7C3AED
    static let label    = Color(red: 0.741, green: 0.722, blue: 1.000) // #BDB8FF
    static let night0   = Color(red: 0.141, green: 0.153, blue: 0.478) // #24277A
    static let night1   = Color(red: 0.071, green: 0.078, blue: 0.290) // #12144A
    static let night2   = Color(red: 0.024, green: 0.031, blue: 0.141) // #060824
    static let done     = Color(red: 0.204, green: 0.827, blue: 0.600) // #34D399
    static let flameTop = Color(red: 1.000, green: 0.620, blue: 0.200)
    static let flameBot = Color(red: 0.960, green: 0.302, blue: 0.239)
}

private enum Links {
    static let miDia = URL(string: "usefocus://midia")!
    static let nova = URL(string: "usefocus://nova")!
    static let hablar = URL(string: "usefocus://nova/hablar")!
    static let bandeja = URL(string: "usefocus://nova/bandeja")!
    static func accion(_ raw: String) -> URL { URL(string: "usefocus://nova/accion/\(raw)")! }
}

// MARK: - Modelo

struct WidgetEvent: Identifiable, Hashable {
    let id: String
    let title: String
    let start: Date
    let end: Date?
    let colorHex: String
    /// Sección ("foco", "reunion", …). Vacío en snapshots viejos.
    let section: String
    let symbol: String
    let location: String?
    /// Recordatorio o evento puntual: no ocupa un rango de tiempo.
    let isPoint: Bool

    var color: Color { Color(hex: colorHex) ?? Brand.violet }
    var effectiveEnd: Date { end.map { max($0, start) } ?? start }
    /// Ocupa tiempo de verdad (tiene progreso y "termina en").
    var occupiesTime: Bool { !isPoint && effectiveEnd > start }
}

struct NovaMeta {
    var streakDays = 0
    var resetAvailable = false
    var pending = 0
}

extension Color {
    init?(hex: String) {
        var h = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt64(h, radix: 16) else { return nil }
        self.init(
            red: Double((v >> 16) & 0xFF) / 255,
            green: Double((v >> 8) & 0xFF) / 255,
            blue: Double(v & 0xFF) / 255
        )
    }
}

// MARK: - Lectura de snapshots

private func loadEvents() -> [WidgetEvent] {
    guard let defaults = UserDefaults(suiteName: appGroupId),
          let data = defaults.data(forKey: snapshotKey),
          let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
        return []
    }
    return raw.compactMap { item in
        guard let title = item["t"] as? String,
              let startEpoch = item["s"] as? Double else { return nil }
        let start = Date(timeIntervalSince1970: startEpoch)
        let endEpoch = item["e"] as? Double
        let location = (item["l"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return WidgetEvent(
            id: (item["id"] as? String) ?? "\(startEpoch)-\(title)",
            title: title,
            start: start,
            end: endEpoch.map { Date(timeIntervalSince1970: $0) },
            colorHex: (item["c"] as? String) ?? "5B4DFF",
            section: (item["k"] as? String) ?? "",
            symbol: (item["y"] as? String) ?? "circle.fill",
            location: (location?.isEmpty ?? true) ? nil : location,
            isPoint: (item["r"] as? Bool) ?? (endEpoch == nil)
        )
    }
    .sorted { $0.start < $1.start }
}

private func loadMeta() -> NovaMeta {
    guard let defaults = UserDefaults(suiteName: appGroupId),
          let data = defaults.data(forKey: metaKey),
          let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return NovaMeta()
    }
    return NovaMeta(
        streakDays: (raw["sd"] as? Int) ?? 0,
        resetAvailable: (raw["sr"] as? Bool) ?? false,
        pending: (raw["ps"] as? Int) ?? 0
    )
}

// MARK: - Formato

private enum Fmt {
    private static let hm: DateFormatter = {
        // 24 h fijo, igual que la app. Sin locale POSIX, un iPhone en formato
        // 12 h reescribe "HH:mm" como "3:00 p. m.".
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm"
        return f
    }()
    private static let dayName: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "es")
        f.dateFormat = "EEEE d"
        return f
    }()

    static func time(_ d: Date) -> String { hm.string(from: d) }

    static func day(_ d: Date) -> String {
        let s = dayName.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    static func blocks(_ n: Int) -> String { n == 1 ? "1 bloque" : "\(n) bloques" }

    static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds / 60))
        let h = total / 60, m = total % 60
        if h == 0 { return "\(m) min" }
        if m == 0 { return "\(h) h" }
        return "\(h) h \(m) min"
    }

    /// «Título» acortado para que la frase de Nova quepa en el widget.
    static func quote(_ s: String, max: Int = 24) -> String {
        let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
        let short = clean.count > max ? String(clean.prefix(max - 1)).trimmingCharacters(in: .whitespaces) + "…" : clean
        return "«\(short)»"
    }
}

// MARK: - Nova lee tu día

/// Lo que Nova "entiende" del día en un instante dado. Se calcula en cada
/// entrada del timeline, así que siempre corresponde al momento mostrado.
struct DayReading {
    enum Moment {
        case now       // hay un bloque en curso
        case soon      // lo próximo empieza en ≤ 15 min
        case gap       // hueco entre bloques
        case morning   // el día aún no empieza
        case done      // ya pasó todo lo de hoy
        case free      // hoy no hay nada
    }

    let date: Date
    let moment: Moment
    let today: [WidgetEvent]
    let current: WidgetEvent?
    let next: WidgetEvent?
    /// Lo que viene después del bloque protagonista.
    let later: [WidgetEvent]
    let tomorrow: [WidgetEvent]
    let doneCount: Int
    let busy: TimeInterval
    let line: String

    /// Bloque protagonista: el que está en curso o, si no hay, el próximo.
    var focus: WidgetEvent? { current ?? next }

    /// Color del orbe: se tiñe con lo que estás haciendo (o por hacer).
    var tint: Color? {
        switch moment {
        case .now: return current?.color
        case .soon: return next?.color
        default: return nil
        }
    }

    var label: String {
        switch moment {
        case .now: return "AHORA"
        case .soon: return "EN BREVE"
        case .gap: return "LUEGO"
        case .morning: return "HOY"
        case .done: return "DÍA CERRADO"
        case .free: return "DÍA LIBRE"
        }
    }

    static func make(_ all: [WidgetEvent], at date: Date) -> DayReading {
        let cal = Calendar.current
        let today = all.filter { cal.isDate($0.start, inSameDayAs: date) }
        let tomorrowDay = cal.date(byAdding: .day, value: 1, to: date) ?? date.addingTimeInterval(86_400)
        let tomorrow = all.filter { cal.isDate($0.start, inSameDayAs: tomorrowDay) }

        let current = today.last { $0.occupiesTime && $0.start <= date && date < $0.effectiveEnd }
        let upcoming = today.filter { $0.start > date }
        let next = upcoming.first
        let doneCount = today.filter { $0 != current && $0.effectiveEnd <= date }.count
        let busy = today.filter(\.occupiesTime)
            .reduce(0) { $0 + $1.effectiveEnd.timeIntervalSince($1.start) }

        let moment: Moment
        if current != nil {
            moment = .now
        } else if let next, next.start.timeIntervalSince(date) <= 15 * 60 {
            moment = .soon
        } else if next != nil {
            moment = today.allSatisfy({ $0.start > date }) ? .morning : .gap
        } else if !today.isEmpty {
            moment = .done
        } else {
            moment = .free
        }

        let later: [WidgetEvent] = current != nil ? upcoming : Array(upcoming.dropFirst())

        let line = NovaVoice.line(
            moment: moment, date: date, today: today, current: current,
            next: next, tomorrow: tomorrow, doneCount: doneCount, busy: busy
        )
        return DayReading(
            date: date, moment: moment, today: today, current: current, next: next,
            later: later, tomorrow: tomorrow, doneCount: doneCount, busy: busy, line: line
        )
    }
}

/// La voz de Nova: frases cortas, cálidas y útiles. Nunca usan duraciones
/// que se vuelvan viejas mientras la entrada sigue en pantalla — hablan de
/// horas absolutas ("hasta las 12:00"); lo que corre en vivo lo muestran
/// los contadores del sistema.
private enum NovaVoice {
    static func line(
        moment: DayReading.Moment, date: Date, today: [WidgetEvent],
        current: WidgetEvent?, next: WidgetEvent?, tomorrow: [WidgetEvent],
        doneCount: Int, busy: TimeInterval
    ) -> String {
        let cal = Calendar.current
        // Variación estable por entrada (no cambia al redibujar).
        let seed = cal.component(.hour, from: date) + cal.component(.day, from: date)
        func pick(_ options: [String]) -> String { options[seed % options.count] }

        switch moment {
        case .now:
            guard let c = current else { break }
            let end = Fmt.time(c.effectiveEnd)
            if let n = next, n.start.timeIntervalSince(c.effectiveEnd) <= 10 * 60 {
                return "Vas seguido: a las \(Fmt.time(n.start)) viene \(Fmt.quote(n.title))."
            }
            if next == nil {
                return pick(["Último bloque del día. Ya casi terminas.",
                             "Es lo último de hoy. Remata con calma."])
            }
            switch c.section {
            case "foco":
                return pick(["Modo foco: una sola cosa a la vez.",
                             "Silencia lo demás hasta las \(end)."])
            case "estudio":
                return pick(["A estudiar. Al terminar, una pausa corta.",
                             "Concéntrate hasta las \(end); después, un respiro."])
            case "reunion":
                return pick(["En reunión. Anota los acuerdos.",
                             "Reunión hasta las \(end). Lo demás puede esperar."])
            case "entrenamiento":
                return pick(["A moverte. Esto también cuenta.",
                             "Entrenando hasta las \(end). ¡Con todo!"])
            case "descanso":
                return pick(["Descanso de verdad: lejos de la pantalla.",
                             "Pausa hasta las \(end). Respira."])
            case "personal":
                return pick(["Tiempo tuyo. Disfrútalo.",
                             "Esto es para ti. Sin apuro."])
            default:
                return "En curso hasta las \(end). Después sigue \(Fmt.quote(next?.title ?? ""))."
            }

        case .soon:
            guard let n = next else { break }
            if let place = n.location {
                return "Prepárate: \(Fmt.quote(n.title, max: 20)) en \(place)."
            }
            if n.section == "reunion" {
                return "\(Fmt.quote(n.title)) está por empezar. Ten todo a mano."
            }
            if n.isPoint {
                return "Recuerda: \(Fmt.quote(n.title)) a las \(Fmt.time(n.start))."
            }
            return pick(["Prepárate: \(Fmt.quote(n.title)) está por empezar.",
                         "Ve cerrando lo que haces: viene \(Fmt.quote(n.title))."])

        case .gap:
            guard let n = next else { break }
            let free = n.start.timeIntervalSince(date)
            let at = Fmt.time(n.start)
            if free >= 90 * 60 {
                return pick(["Libre hasta las \(at). Buen hueco para avanzar algo.",
                             "Tienes espacio hasta las \(at). ¿Lo aprovechamos?"])
            }
            if free >= 30 * 60 {
                return "Un respiro antes de \(Fmt.quote(n.title)) a las \(at)."
            }
            return "Poco margen: a las \(at) viene \(Fmt.quote(n.title))."

        case .morning:
            guard let first = next else { break }
            let count = today.count
            let at = Fmt.time(first.start)
            if count == 1 {
                return "Hoy solo tienes \(Fmt.quote(first.title)) a las \(at). Día liviano."
            }
            if busy >= 6 * 3600 || count >= 6 {
                return "Día cargado: \(Fmt.blocks(count)). Guarda energía para la tarde."
            }
            if cal.component(.hour, from: first.start) < 8 {
                return "Arrancas temprano: \(at). Un café y vamos."
            }
            return pick(["Hoy tienes \(Fmt.blocks(count)). Empiezas a las \(at).",
                         "Tu día empieza a las \(at). Vamos paso a paso."])

        case .done:
            let hour = cal.component(.hour, from: date)
            if let first = tomorrow.first {
                let at = Fmt.time(first.start)
                if hour >= 21 && cal.component(.hour, from: first.start) < 9 {
                    return "Mañana empiezas temprano (\(at)). Descansa."
                }
                return pick(["Listo por hoy. Mañana arrancas a las \(at).",
                             "Día cerrado: \(doneCount) de \(today.count). Mañana, \(at)."])
            }
            return pick(["Día cerrado. Mañana está libre por ahora.",
                         "Terminaste por hoy. Descansa."])

        case .free:
            if !tomorrow.isEmpty {
                return "Hoy está libre. Mañana tienes \(Fmt.blocks(tomorrow.count))."
            }
            return cal.component(.hour, from: date) < 14
                ? "Día libre. ¿Lo armamos juntos?"
                : "Día libre. Todo tuyo."
        }
        return "Aquí estoy cuando me necesites."
    }

    /// Frase de invitación del widget Nova según la hora y el contexto.
    static func invite(_ r: DayReading, meta: NovaMeta) -> String {
        let hour = Calendar.current.component(.hour, from: r.date)
        if meta.pending > 0 {
            return meta.pending == 1
                ? "Te dejé 1 sugerencia."
                : "Te dejé \(meta.pending) sugerencias."
        }
        switch r.moment {
        case .now:
            if let c = r.current { return "¿Algo para después de \(Fmt.quote(c.title, max: 18))?" }
        case .free:
            return hour < 14 ? "¿Armamos tu día?" : "¿Planeamos mañana?"
        default:
            break
        }
        if hour < 12 { return "¿Qué ordenamos hoy?" }
        if hour < 19 { return "¿Organizamos la tarde?" }
        return "¿Dejamos listo mañana?"
    }

    static func greeting(_ date: Date) -> String {
        let hour = Calendar.current.component(.hour, from: date)
        if hour < 5 { return "Buenas noches" }
        if hour < 12 { return "Buenos días" }
        if hour < 20 { return "Buenas tardes" }
        return "Buenas noches"
    }
}

// MARK: - Timeline

struct FocusEntry: TimelineEntry {
    let date: Date
    let reading: DayReading
    let meta: NovaMeta
}

/// Momentos en que cambia lo que el widget debe decir: inicio y fin de cada
/// bloque, 15 min antes de cada inicio ("en breve"), las 21:00 (la frase de
/// la noche) y la medianoche. WidgetKit muestra cada entrada a su hora sin
/// gastar recargas; los contadores en vivo corren solos entre entradas.
private func timelineMoments(for all: [WidgetEvent], from now: Date) -> (dates: [Date], midnight: Date) {
    let cal = Calendar.current
    let tomorrow = cal.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
    let midnight = cal.startOfDay(for: tomorrow)
    var moments: Set<Date> = [now, midnight]
    if let evening = cal.date(bySettingHour: 21, minute: 0, second: 0, of: now), evening > now {
        moments.insert(evening)
    }
    for event in all {
        for moment in [event.start.addingTimeInterval(-15 * 60), event.start, event.effectiveEnd]
        where moment > now && moment < midnight {
            // +1 s: la entrada cae justo DESPUÉS del cambio.
            moments.insert(moment.addingTimeInterval(1))
        }
    }
    return (Array(moments.sorted().prefix(72)), midnight)
}

private func sampleEvents(around now: Date) -> [WidgetEvent] {
    func ev(_ minutes: Double, _ length: Double, _ title: String, _ hex: String, _ section: String, _ symbol: String, _ place: String? = nil) -> WidgetEvent {
        let start = now.addingTimeInterval(minutes * 60)
        return WidgetEvent(id: title, title: title, start: start, end: start.addingTimeInterval(length * 60),
                           colorHex: hex, section: section, symbol: symbol, location: place, isPoint: false)
    }
    return [
        ev(-150, 90, "Clase de Cálculo II", "8B5CF6", "estudio", "book.fill", "Aula 304"),
        ev(-25, 90, "Foco profundo: TP final", "2563EB", "foco", "scope"),
        ev(95, 30, "Reunión con jefa", "6366F1", "reunion", "person.2.fill", "Meet"),
        ev(455, 60, "Gimnasio", "16A34A", "entrenamiento", "figure.run", "Smart Fit"),
    ]
}

struct FocusProvider: TimelineProvider {
    func placeholder(in context: Context) -> FocusEntry {
        let now = Date()
        return FocusEntry(date: now, reading: .make(sampleEvents(around: now), at: now),
                          meta: NovaMeta(streakDays: 4, resetAvailable: true, pending: 2))
    }

    func getSnapshot(in context: Context, completion: @escaping (FocusEntry) -> Void) {
        let now = Date()
        var events = loadEvents()
        var meta = loadMeta()
        // En la galería de widgets, si aún no hay datos, mostrar un ejemplo
        // vivo en vez de un widget vacío.
        if context.isPreview && events.isEmpty {
            events = sampleEvents(around: now)
            meta = NovaMeta(streakDays: 4, resetAvailable: true, pending: 2)
        }
        completion(FocusEntry(date: now, reading: .make(events, at: now), meta: meta))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FocusEntry>) -> Void) {
        let all = loadEvents()
        let meta = loadMeta()
        let now = Date()
        let (moments, midnight) = timelineMoments(for: all, from: now)
        let entries = moments.map { FocusEntry(date: $0, reading: .make(all, at: $0), meta: meta) }
        // El snapshot trae 7 días: la entrada de medianoche ya muestra el día
        // siguiente. Recargar poco después para armar el timeline nuevo.
        completion(Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(60))))
    }
}

// MARK: - Piezas visuales

/// Fondo "Orbe nocturno" (el mismo del icono) con un halo del color del
/// momento: el widget se ve distinto cuando estás en foco, en reunión, etc.
private struct NightBackground: View {
    var glow: Color?

    var body: some View {
        ZStack {
            LinearGradient(colors: [Brand.night0, Brand.night1, Brand.night2],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [(glow ?? Brand.violet).opacity(0.55), .clear],
                           center: .topTrailing, startRadius: 0, endRadius: 190)
            RadialGradient(colors: [Brand.purple.opacity(0.30), .clear],
                           center: .bottomLeading, startRadius: 0, endRadius: 210)
        }
    }
}

/// El orbe de Nova, versión estática para widgets. Con `tint` toma el color
/// del bloque en curso.
private struct WidgetOrb: View {
    var size: CGFloat
    var tint: Color? = nil
    var glow = true

    private var palette: [Color] {
        if let tint { return [tint, Brand.cyan, Brand.violet, tint] }
        return [Brand.violet, Brand.electric, Brand.cyan, Brand.purple, Brand.violet]
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(colors: palette, center: .center, angle: .degrees(200)))
                .frame(width: size * 1.5, height: size * 1.5)
                .blur(radius: size * 0.16)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(
            Circle().fill(RadialGradient(
                colors: [Color.white.opacity(0.85), Color.white.opacity(0)],
                center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0, endRadius: size * 0.36))
        )
        .overlay(
            Circle().fill(RadialGradient(
                colors: [Color(red: 0.13, green: 0.07, blue: 0.42).opacity(0.5), .clear],
                center: UnitPoint(x: 0.78, y: 0.82), startRadius: 0, endRadius: size * 0.55))
        )
        .overlay(Circle().strokeBorder(Color.white.opacity(0.28), lineWidth: max(0.5, size * 0.02)))
        .background(
            Circle()
                .fill(tint ?? Brand.violet)
                .frame(width: size * 1.25, height: size * 1.25)
                .blur(radius: size * 0.3)
                .opacity(glow ? 0.65 : 0)
        )
    }
}

/// "Hilo del día": una píldora por bloque — hechos apagados, el actual
/// encendido, lo que viene en su color suave.
private struct DayRail: View {
    let reading: DayReading
    var height: CGFloat = 4

    var body: some View {
        HStack(spacing: 3) {
            ForEach(reading.today.prefix(10)) { event in
                Capsule()
                    .fill(fill(for: event))
                    .frame(height: height)
            }
        }
    }

    private func fill(for event: WidgetEvent) -> Color {
        if event == reading.current { return event.color }
        if event.effectiveEnd <= reading.date { return Color.white.opacity(0.30) }
        return event.color.opacity(0.45)
    }
}

private struct MomentLabel: View {
    let reading: DayReading
    var orbSize: CGFloat = 16

    var body: some View {
        HStack(spacing: 6) {
            WidgetOrb(size: orbSize, tint: reading.tint, glow: false)
            Text(reading.label)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .tracking(1.0)
                .foregroundStyle(Brand.label)
                .lineLimit(1)
                .widgetAccentable()
        }
    }
}

private struct StreakBadge: View {
    let meta: NovaMeta

    var body: some View {
        if meta.streakDays > 0 {
            HStack(spacing: 3) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [Brand.flameTop, Brand.flameBot],
                                                    startPoint: .top, endPoint: .bottom))
                Text("\(meta.streakDays)")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                if meta.resetAvailable {
                    Circle().fill(Brand.flameTop).frame(width: 4, height: 4)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.white.opacity(0.10)))
        }
    }
}

/// El bloque protagonista (en curso o próximo), compartido por el widget
/// pequeño y la mitad izquierda del mediano.
private struct FocusPanel: View {
    let reading: DayReading

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MomentLabel(reading: reading)
            Spacer(minLength: 6)
            content
            Spacer(minLength: 8)
            if !reading.today.isEmpty {
                DayRail(reading: reading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder
    private var content: some View {
        switch reading.moment {
        case .now:
            if let c = reading.current {
                VStack(alignment: .leading, spacing: 6) {
                    Text(c.title)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .widgetAccentable()
                    ProgressView(timerInterval: c.start...c.effectiveEnd, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.linear)
                    .tint(c.color)
                    HStack(spacing: 4) {
                        Text("hasta \(Fmt.time(c.effectiveEnd))")
                            .foregroundStyle(.white.opacity(0.6))
                        Spacer(minLength: 2)
                        Text(timerInterval: reading.date...c.effectiveEnd, countsDown: true)
                            .monospacedDigit()
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.white)
                    }
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                }
            }
        case .soon, .gap, .morning:
            if let n = reading.next {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Fmt.time(n.start))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .widgetAccentable()
                    Text(n.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(2)
                    subline(for: n)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .padding(.top, 2)
                }
            }
        case .done:
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    ZStack {
                        Circle().stroke(Brand.done.opacity(0.25), lineWidth: 3)
                        Circle().stroke(Brand.done, lineWidth: 3)
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(Brand.done)
                    }
                    .frame(width: 30, height: 30)
                    .widgetAccentable()
                    Text("\(reading.doneCount)/\(reading.today.count)")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Text("Día cerrado")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                if let first = reading.tomorrow.first {
                    Text("Mañana · \(Fmt.time(first.start))")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(Brand.label)
                }
            }
        case .free:
            VStack(alignment: .leading, spacing: 3) {
                Text("Día libre")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .widgetAccentable()
                Text(reading.tomorrow.isEmpty ? "Todo tuyo." : "Mañana: \(Fmt.blocks(reading.tomorrow.count))")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private func subline(for n: WidgetEvent) -> Text {
        switch reading.moment {
        case .soon:
            return Text("en ").foregroundStyle(n.color) + Text(n.start, style: .relative).foregroundStyle(n.color)
        case .gap:
            return Text("Libre hasta entonces").foregroundStyle(.white.opacity(0.6))
        default:
            let rest = reading.today.count - 1
            return Text(rest > 0 ? "+\(rest) más hoy" : "Lo único de hoy").foregroundStyle(.white.opacity(0.6))
        }
    }
}

/// La frase de Nova con su firma.
private struct NovaSays: View {
    let text: String
    var size: CGFloat = 13
    var lines = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("NOVA")
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .tracking(1.2)
                .foregroundStyle(Brand.label)
                .widgetAccentable()
            Text(text)
                .font(.system(size: size, weight: .medium))
                .foregroundStyle(.white.opacity(0.92))
                .lineLimit(lines)
                .minimumScaleFactor(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct AgendaRow: View {
    let event: WidgetEvent
    let reading: DayReading

    private var isDone: Bool { event != reading.current && event.effectiveEnd <= reading.date }
    private var isNow: Bool { event == reading.current }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(Fmt.time(event.start))
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 36, alignment: .leading)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(event.color)
                    .frame(width: 3, height: 16)
                Text(event.title)
                    .font(.system(size: 13, weight: isNow ? .bold : .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Brand.done)
                } else if isNow {
                    Text("AHORA")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(event.color))
                } else if event == reading.next && reading.moment == .soon {
                    Text("PRONTO")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .foregroundStyle(event.color)
                }
            }
            if isNow {
                ProgressView(timerInterval: event.start...event.effectiveEnd, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.linear)
                .tint(event.color)
                .padding(.leading, 47)
            }
        }
        .opacity(isDone ? 0.45 : 1)
    }
}

// MARK: - Widget "Mi Día"

struct FocusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusEntry

    private var reading: DayReading { entry.reading }

    var body: some View {
        Group {
            switch family {
            case .systemMedium: medium
            case .systemLarge: large
            case .accessoryInline: inline
            case .accessoryCircular: circular
            case .accessoryRectangular: rectangular
            default: small
            }
        }
        .environment(\.locale, Locale(identifier: "es"))
    }

    // Pequeño: el bloque protagonista y el hilo del día.
    private var small: some View {
        FocusPanel(reading: reading)
            .widgetURL(Links.miDia)
    }

    // Mediano: protagonista a la izquierda, Nova opina a la derecha.
    private var medium: some View {
        HStack(alignment: .top, spacing: 14) {
            Link(destination: Links.miDia) {
                FocusPanel(reading: reading)
            }
            Rectangle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 0.5)
            Link(destination: Links.nova) {
                VStack(alignment: .leading, spacing: 6) {
                    // Firma + racha en una fila; la frase usa todo el ancho.
                    HStack(spacing: 4) {
                        Text("NOVA")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .tracking(1.2)
                            .foregroundStyle(Brand.label)
                            .widgetAccentable()
                        Spacer(minLength: 0)
                        StreakBadge(meta: entry.meta)
                    }
                    Text(reading.line)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.white.opacity(0.92))
                        .lineLimit(4)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    // Con una frase larga, solo cabe un bloque de "lo que sigue".
                    ForEach(reading.later.prefix(reading.line.count > 44 ? 1 : 2)) { event in
                        HStack(spacing: 6) {
                            Capsule().fill(event.color).frame(width: 3, height: 12)
                            Text(Fmt.time(event.start))
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.85))
                            Text(event.title)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }

    // Grande: el día completo con Nova arriba y un botón para hablarle.
    private var large: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                WidgetOrb(size: 26, tint: reading.tint)
                VStack(alignment: .leading, spacing: 1) {
                    Text(Fmt.day(reading.date))
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white)
                        .widgetAccentable()
                    Text(summary)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Brand.label)
                }
                Spacer(minLength: 4)
                StreakBadge(meta: entry.meta)
            }

            NovaSays(text: reading.line, size: 13, lines: 2)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5)
                )

            if reading.today.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                    Text("Nada agendado hoy.")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                    Text("Dile a Nova qué quieres hacer y lo acomoda.")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.65))
                }
                .padding(.top, 4)
            } else {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(agendaRows) { event in
                        AgendaRow(event: event, reading: reading)
                    }
                    if reading.today.count > agendaRows.count {
                        Text("+\(reading.today.count - agendaRows.count) más")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Brand.label)
                            .padding(.leading, 47)
                    }
                }
            }

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                if let first = reading.tomorrow.first {
                    Text("Mañana · \(Fmt.time(first.start)) \(first.title)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Link(destination: Links.hablar) {
                    HStack(spacing: 5) {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 11, weight: .bold))
                        Text("Hablar con Nova")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill(LinearGradient(
                            colors: [Color(red: 0.486, green: 0.380, blue: 1.0), Color(red: 0.310, green: 0.275, blue: 1.0)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                    )
                    .widgetAccentable()
                }
            }
        }
        .widgetURL(Links.miDia)
    }

    /// Hasta 5 filas, empezando un bloque antes del actual para dar contexto.
    private var agendaRows: [WidgetEvent] {
        let all = reading.today
        guard all.count > 5 else { return all }
        let anchor = reading.focus.flatMap { f in all.firstIndex(of: f) } ?? 0
        let start = min(max(0, anchor - 1), all.count - 5)
        return Array(all[start..<(start + 5)])
    }

    private var summary: String {
        if reading.today.isEmpty { return "Día libre" }
        var parts = [Fmt.blocks(reading.today.count)]
        if reading.busy > 0 { parts.append("\(Fmt.duration(reading.busy)) ocupadas") }
        return parts.joined(separator: " · ")
    }

    // MARK: Pantalla bloqueada

    private var inline: some View {
        Group {
            switch reading.moment {
            case .now:
                if let c = reading.current {
                    // La hora primero: iOS recorta la línea por el final.
                    Label("Hasta \(Fmt.time(c.effectiveEnd)) · \(c.title)", systemImage: c.symbol)
                }
            case .soon, .gap, .morning:
                if let n = reading.next {
                    Label("\(Fmt.time(n.start)) \(n.title)", systemImage: n.symbol)
                }
            case .done:
                Label("Día cerrado", systemImage: "checkmark.circle")
            case .free:
                Label("Día libre", systemImage: "sun.max")
            }
        }
        .widgetURL(Links.miDia)
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            switch reading.moment {
            case .now:
                if let c = reading.current {
                    ProgressView(timerInterval: c.start...c.effectiveEnd, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.circular)
                    .widgetAccentable()
                    Image(systemName: c.symbol)
                        .font(.system(size: 15, weight: .semibold))
                }
            case .soon, .gap, .morning:
                if let n = reading.next {
                    VStack(spacing: 0) {
                        Image(systemName: n.symbol)
                            .font(.system(size: 10, weight: .semibold))
                            .widgetAccentable()
                        Text(Fmt.time(n.start))
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .minimumScaleFactor(0.7)
                            .lineLimit(1)
                    }
                    .padding(4)
                }
            case .done:
                Image(systemName: "checkmark")
                    .font(.system(size: 18, weight: .bold))
                    .widgetAccentable()
            case .free:
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .widgetAccentable()
            }
        }
        .widgetURL(Links.miDia)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            switch reading.moment {
            case .now:
                if let c = reading.current {
                    HStack(spacing: 4) {
                        Image(systemName: c.symbol)
                        Text("AHORA · hasta \(Fmt.time(c.effectiveEnd))")
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .widgetAccentable()
                    Text(c.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    ProgressView(timerInterval: c.start...c.effectiveEnd, countsDown: false) {
                        EmptyView()
                    } currentValueLabel: {
                        EmptyView()
                    }
                    .progressViewStyle(.linear)
                }
            case .soon, .gap, .morning:
                if let n = reading.next {
                    (Text("\(Fmt.time(n.start)) · en ") + Text(n.start, style: .relative))
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .widgetAccentable()
                    Text(n.title)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                    Text(reading.later.isEmpty ? "Lo último de hoy" : "Después: \(Fmt.time(reading.later[0].start)) \(reading.later[0].title)")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .opacity(0.75)
                }
            case .done, .free:
                HStack(spacing: 4) {
                    Image(systemName: reading.moment == .done ? "checkmark.circle" : "sun.max")
                    Text(reading.moment == .done ? "DÍA CERRADO" : "DÍA LIBRE")
                }
                .font(.system(size: 11, weight: .semibold))
                .widgetAccentable()
                Text(reading.line)
                    .font(.system(size: 13, weight: .medium))
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(Links.miDia)
    }
}

struct FocusTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "FocusTodayWidget", provider: FocusProvider()) { entry in
            FocusWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    NightBackground(glow: entry.reading.tint)
                }
        }
        .configurationDisplayName("Mi Día")
        .description("Nova lee tu día: lo que estás haciendo, lo que viene y qué conviene hacer.")
        .supportedFamilies([
            .systemSmall, .systemMedium, .systemLarge,
            .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

// MARK: - Widget "Nova"

struct NovaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusEntry

    private var reading: DayReading { entry.reading }
    private var meta: NovaMeta { entry.meta }

    var body: some View {
        Group {
            switch family {
            case .systemMedium: medium
            case .accessoryCircular: circular
            default: small
            }
        }
        .environment(\.locale, Locale(identifier: "es"))
    }

    // Pequeño: el orbe grande; un toque y Nova te escucha.
    private var small: some View {
        VStack(spacing: 0) {
            HStack {
                Text("NOVA")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(Brand.label)
                    .widgetAccentable()
                Spacer(minLength: 0)
                StreakBadge(meta: meta)
            }
            Spacer(minLength: 4)
            WidgetOrb(size: 52, tint: reading.tint)
            Spacer(minLength: 6)
            Text(NovaVoice.invite(reading, meta: meta))
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
            HStack(spacing: 4) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 9, weight: .bold))
                Text("Toca para hablar")
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(Brand.label)
            .padding(.top, 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetURL(Links.hablar)
    }

    // Mediano: saludo + frase a la izquierda; tres acciones a la derecha.
    private var medium: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    WidgetOrb(size: 28, tint: reading.tint)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(NovaVoice.greeting(reading.date))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("Nova")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Brand.label)
                    }
                }
                Spacer(minLength: 6)
                Text(NovaVoice.invite(reading, meta: meta))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .widgetAccentable()
                Spacer(minLength: 6)
                StreakBadge(meta: meta)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            VStack(spacing: 7) {
                actionButton(symbol: "mic.fill", title: "Hablar", url: Links.hablar, primary: true)
                if Calendar.current.component(.hour, from: reading.date) < 17 {
                    actionButton(symbol: "sparkles", title: "Organizar mi día", url: Links.accion("organizar"))
                } else {
                    actionButton(symbol: "moon.stars", title: "Preparar mañana", url: Links.accion("prepararManana"))
                }
                actionButton(symbol: "tray.full",
                             title: meta.pending > 0 ? "Bandeja · \(meta.pending)" : "Bandeja",
                             url: Links.bandeja)
            }
            .frame(width: 148)
        }
        .widgetURL(Links.nova)
    }

    private func actionButton(symbol: String, title: String, url: URL, primary: Bool = false) -> some View {
        Link(destination: url) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .bold))
                    .frame(width: 16)
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(
                Capsule().fill(primary
                    ? AnyShapeStyle(LinearGradient(
                        colors: [Color(red: 0.486, green: 0.380, blue: 1.0), Color(red: 0.310, green: 0.275, blue: 1.0)],
                        startPoint: .topLeading, endPoint: .bottomTrailing))
                    : AnyShapeStyle(Color.white.opacity(0.10)))
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(primary ? 0.30 : 0.12), lineWidth: 0.6))
            .widgetAccentable(primary)
        }
    }

    // Pantalla bloqueada: un toque y le hablas a Nova.
    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            Circle()
                .strokeBorder(lineWidth: 1.5)
                .padding(6)
                .opacity(0.5)
            Image(systemName: "waveform")
                .font(.system(size: 18, weight: .semibold))
                .widgetAccentable()
        }
        .widgetURL(Links.hablar)
    }
}

struct NovaProvider: TimelineProvider {
    func placeholder(in context: Context) -> FocusEntry {
        let now = Date()
        return FocusEntry(date: now, reading: .make(sampleEvents(around: now), at: now),
                          meta: NovaMeta(streakDays: 4, resetAvailable: true, pending: 0))
    }

    func getSnapshot(in context: Context, completion: @escaping (FocusEntry) -> Void) {
        let now = Date()
        var meta = loadMeta()
        if context.isPreview && meta.streakDays == 0 {
            meta = NovaMeta(streakDays: 4, resetAvailable: true, pending: 0)
        }
        completion(FocusEntry(date: now, reading: .make(loadEvents(), at: now), meta: meta))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FocusEntry>) -> Void) {
        let all = loadEvents()
        let meta = loadMeta()
        let now = Date()
        let base = timelineMoments(for: all, from: now)
        var moments = base.dates
        let midnight = base.midnight
        // El saludo y la invitación cambian con la hora del día.
        let cal = Calendar.current
        for hour in [5, 12, 14, 17, 19, 20] {
            if let d = cal.date(bySettingHour: hour, minute: 0, second: 1, of: now), d > now, d < midnight {
                moments.append(d)
            }
        }
        let entries = Array(Set(moments)).sorted().prefix(80)
            .map { FocusEntry(date: $0, reading: .make(all, at: $0), meta: meta) }
        completion(Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(60))))
    }
}

struct FocusNovaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "FocusNovaWidget", provider: NovaProvider()) { entry in
            NovaWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    NightBackground(glow: entry.reading.tint)
                }
        }
        .configurationDisplayName("Nova")
        .description("Háblale a Nova, organiza tu día o revisa sus sugerencias en un toque.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular])
    }
}
