import SwiftUI
import WidgetKit
import AppIntents

// Todo lo que se ve en los widgets de Focus. Este archivo se compila en la
// extensión y, solo en builds de prueba, también en la app: así la galería de
// QA (`--widget-preview`) dibuja exactamente las mismas vistas sin tener que
// poner cada widget en la pantalla de inicio. La app publicada no lo incluye.
#if DEBUG || FOCUS_WIDGET_EXTENSION

// MARK: - Marcar un pendiente sin abrir la app

/// El círculo de un pendiente. Se ejecuta en la extensión: solo deja la marca
/// en la cola compartida; Focus la aplica (y la sincroniza) al abrirse.
struct ToggleTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Marcar tarea"
    static let description: IntentDescription? = IntentDescription("Marca como hecha una tarea de Focus desde el widget.")
    static let isDiscoverable: Bool = false

    @Parameter(title: "Tarea") var taskID: String
    @Parameter(title: "Cuenta") var owner: String

    init() {}

    init(taskID: UUID, owner: String) {
        self.taskID = taskID.uuidString
        self.owner = owner
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: taskID) {
            WidgetBridge.toggleCompletion(taskID: id, owner: owner, now: Date(), in: WidgetBridge.defaults)
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

// MARK: - Lo que muestra un instante de la línea de tiempo

struct FocusWidgetEntry: TimelineEntry {
    var date: Date
    /// El «ahora» de los textos. Coincide con `date` salvo en el ejemplo de la
    /// galería, que siempre se dibuja a media mañana.
    let reference: Date
    let agenda: [WidgetSnapshot.Event]
    let tomorrow: WidgetSnapshot.Event?
    let tasks: [WidgetPlanner.TaskRow]
    let owner: String
    let name: String?

    init(snapshot: WidgetSnapshot, completions: [WidgetCompletion] = [], date: Date, calendar: Calendar = .current) {
        self.date = date
        reference = date
        agenda = WidgetPlanner.agenda(snapshot, completions: completions, now: date, calendar: calendar)
        tomorrow = WidgetPlanner.firstTomorrow(snapshot, now: date, calendar: calendar)
        tasks = WidgetPlanner.tasks(snapshot, completions: completions, now: date, calendar: calendar)
        owner = snapshot.owner
        name = snapshot.name
    }

    /// Pendientes de hoy que siguen sin hacer.
    var openTaskCount: Int { tasks.filter { !$0.done }.count }

    var greeting: String { PersonalGreeting.text(name: name, at: reference) }

    func isNow(_ event: WidgetSnapshot.Event) -> Bool { event.start <= reference }

    /// «en 25 min» para lo que viene; «Ahora · hasta 16:30» para lo que ya empezó.
    func headline(_ event: WidgetSnapshot.Event) -> String {
        guard isNow(event) else { return WidgetPlanner.relativeLabel(to: event.start, now: reference) }
        if !event.pointInTime, let end = event.end, end > event.start { return "Ahora · hasta \(WidgetFormat.time(end))" }
        return "Ahora"
    }

    /// En una lista solo llevan etiqueta lo que ya empezó y lo siguiente.
    func trailingLabel(_ event: WidgetSnapshot.Event) -> String? {
        if isNow(event) { return "Ahora" }
        guard agenda.first(where: { !isNow($0) })?.id == event.id else { return nil }
        return WidgetPlanner.relativeLabel(to: event.start, now: reference)
    }

    /// Lo que se cuenta cuando ya no queda agenda hoy.
    var freeDayDetail: String {
        if let tomorrow { return "Mañana, \(WidgetFormat.time(tomorrow.start)) · \(tomorrow.title)" }
        return openTaskCount > 0 ? "Sin actividades por delante." : "Nada más por hoy."
    }

    /// «+2 más · 3 pendientes»: lo que no cupo, en una línea.
    func overflow(shownEvents: Int, shownTasks: Int) -> String? {
        var parts: [String] = []
        let events = agenda.count - shownEvents
        if events > 0 { parts.append(shownEvents == 0 ? WidgetFormat.count(events, "actividad", "actividades") : "+\(events) más") }
        let pending = tasks.count - shownTasks
        if pending > 0 {
            parts.append(shownTasks == 0 ? WidgetFormat.count(pending, "tarea", "tareas")
                         : "+\(pending) \(pending == 1 ? "tarea" : "tareas")")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Para la pila inteligente del iPhone: sube cuando algo está por empezar
    /// o hay un pendiente atrasado.
    var relevance: TimelineEntryRelevance? {
        if let next = agenda.first {
            let minutes = next.start.timeIntervalSince(reference) / 60
            return TimelineEntryRelevance(score: minutes <= 0 ? 90 : minutes <= 60 ? 80 : 40)
        }
        if tasks.contains(where: { $0.isOverdue && !$0.done }) { return TimelineEntryRelevance(score: 60) }
        return TimelineEntryRelevance(score: tasks.isEmpty ? 5 : 30)
    }

    /// Datos de ejemplo para la galería de widgets del iPhone y para la de QA.
    /// Solo ilustran: nunca se guardan ni se mezclan con los de la persona.
    static func sample(now: Date = Date(), name: String? = nil, calendar: Calendar = .current) -> FocusWidgetEntry {
        let day = calendar.startOfDay(for: now)
        func at(_ hour: Int, _ minute: Int = 0) -> Date {
            calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        func event(_ title: String, _ start: Date, _ end: Date?, _ kind: String) -> WidgetSnapshot.Event {
            .init(id: UUID(), title: title, start: start, end: end, kind: kind, pointInTime: false, tint: nil)
        }
        let reference = at(9, 35)
        let snapshot = WidgetSnapshot(owner: "", generatedAt: reference, events: [
            event("Reunión de equipo", at(10, 0), at(11, 0), "reunion"),
            event("Almuerzo con Ana", at(13, 30), at(14, 30), "personal"),
            event("Entrenar", at(19, 0), at(20, 0), "entrenamiento"),
            event("Estudiar para el examen", at(21, 0), at(22, 0), "estudio"),
        ], tasks: [
            .init(id: UUID(), title: "Enviar el informe", due: day, dueAt: at(12, 0), priority: 0, today: true, linkedEvent: nil),
            .init(id: UUID(), title: "Comprar los pasajes", due: day, dueAt: nil, priority: 1, today: true, linkedEvent: nil),
            .init(id: UUID(), title: "Llamar al banco", due: nil, dueAt: nil, priority: 1, today: true, linkedEvent: nil),
        ], name: name)
        var entry = FocusWidgetEntry(snapshot: snapshot, date: reference, calendar: calendar)
        entry.date = now
        return entry
    }
}

// MARK: - Formato

enum WidgetFormat {
    /// La hora como la muestra la pestaña Hoy (respeta 12 o 24 horas del iPhone).
    static func time(_ date: Date) -> String { date.formatted(.dateTime.hour().minute()) }

    /// La hora sin «a. m./p. m.», para donde no cabe nada más.
    static func clock(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        timeParts(date, locale: locale, timeZone: timeZone).clock
    }

    /// La hora partida para mostrarla en grande: «3:30» y, si el iPhone usa
    /// 12 horas, «p. m.» aparte y más pequeño. Se separa por los campos que
    /// marca el propio formato: pedirle la hora «sin a. m./p. m.» devuelve
    /// «03:30» en casi todos los idiomas de 12 horas.
    static func timeParts(_ date: Date, locale: Locale = .current,
                          timeZone: TimeZone = .current) -> (clock: String, suffix: String?) {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.locale = locale
        style.timeZone = timeZone
        let attributed = date.formatted(style.attributed)
        var clock = ""
        var suffix = ""
        for run in attributed.runs {
            let piece = String(attributed[run.range].characters)
            if run.dateField == .amPM { suffix += piece } else { clock += piece }
        }
        let trimmed = clock.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return (date.formatted(style), nil) }
        return (trimmed, suffix.isEmpty ? nil : suffix)
    }

    /// «lun 21».
    static func dayShort(_ date: Date) -> String { date.formatted(.dateTime.weekday(.abbreviated).day()) }

    /// «Lunes, 21 de diciembre».
    static func dayLong(_ date: Date) -> String {
        let value = date.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return value.prefix(1).uppercased() + value.dropFirst()
    }

    static func range(_ event: WidgetSnapshot.Event) -> String {
        guard !event.pointInTime, let end = event.end, end > event.start else { return time(event.start) }
        return "\(time(event.start)) – \(time(end))"
    }

    static func count(_ value: Int, _ singular: String, _ plural: String) -> String {
        value == 1 ? "1 \(singular)" : "\(value) \(plural)"
    }

    static func status(_ row: WidgetPlanner.TaskRow) -> String? {
        switch row.status {
        case .overdue: return "Atrasada"
        case .overdueSince(let date): return "Venció \(time(date))"
        case .today(let date): return date.map(time)
        case .important, .chosen: return nil
        }
    }
}

enum WidgetLayout {
    /// Reparte las filas entre agenda y pendientes: los pendientes tienen
    /// reservadas `preferredTasks` y lo que una lista no usa pasa a la otra.
    static func split(events: Int, tasks: Int, slots: Int, preferredTasks: Int) -> (events: Int, tasks: Int) {
        let reserved = min(tasks, preferredTasks, slots)
        let shownEvents = min(events, slots - reserved)
        return (shownEvents, min(tasks, slots - shownEvents))
    }
}

// MARK: - Colores y marca

/// Los colores de Focus dentro de un widget. A todo color son los de la app;
/// en la pantalla de bloqueo o con el tinte del sistema solo cuenta la
/// opacidad, así que la jerarquía se apoya en primario y secundario.
struct WidgetPalette {
    let fullColor: Bool

    init(_ mode: WidgetRenderingMode) { fullColor = mode == .fullColor }

    var primary: Color { fullColor ? Self.adaptive(0x192238, 0xF0F3FC) : .primary }
    var secondary: Color { fullColor ? Self.adaptive(0x56627A, 0xAFBBD2) : .secondary }
    var accent: Color { fullColor ? Self.blue : .primary }
    var lavender: Color { fullColor ? Self.chosen(\.second) : .primary }
    var success: Color { fullColor ? Self.adaptive(0x187344, 0x7AD6AA) : .primary }
    var danger: Color { fullColor ? Self.adaptive(0xBB3344, 0xFF97A6) : .primary }
    var hairline: Color { fullColor ? Self.adaptive(0xDAE1F0, 0x36425C) : Color.primary.opacity(0.25) }
    var chip: Color { fullColor ? Self.chosen(\.quiet) : Color.primary.opacity(0.14) }

    /// El color del tipo de actividad: el mismo de la línea en Hoy y Agenda.
    func kind(_ raw: String, tint: String? = nil) -> Color {
        guard fullColor else { return .primary }
        if let tint, let color = Self.calendarTint(tint) { return color }
        switch raw {
        case "reunion": return Self.adaptive(0x9B526F, 0xE8ACC4)
        case "personal": return Self.adaptive(0x746039, 0xD8BC89)
        case "estudio": return Self.adaptive(0x7653A4, 0xC6ADF0)
        case "descanso": return Self.adaptive(0x536D7A, 0xADCBD6)
        case "entrenamiento": return Self.adaptive(0x26715B, 0x8DD9B8)
        case "reminder": return Self.adaptive(0x875607, 0xF7C56E)
        default: return Self.blue
        }
    }

    /// El mismo color que lleva su dibujo en la app.
    func color(of event: WidgetSnapshot.Event) -> Color {
        guard fullColor, event.tint == nil, let hue = ActivityArt.of(event.title, kind: event.kind).hue else { return kind(event.kind, tint: event.tint) }
        return Self.adaptive(hue.light, hue.dark)
    }

    static func symbol(_ raw: String) -> String {
        switch raw {
        case "foco": return "scope"
        case "reunion": return "person.2.fill"
        case "personal": return "person.fill"
        case "estudio": return "book.fill"
        case "descanso": return "cup.and.saucer.fill"
        case "entrenamiento": return "figure.run"
        case "reminder": return "bell.fill"
        default: return "calendar"
        }
    }

    /// El color que la persona eligió en la app.
    static var blue: Color { chosen(\.accent) }
    static let canvas = adaptive(0xFFFFFF, 0x0D111C)
    static var glowBlue: Color { chosen(\.glow) }
    static var glowIris: Color { chosen(\.halo) }

    private static func chosen(_ pick: (FocusPalette.Tones) -> (light: Int, dark: Int)) -> Color {
        let tone = pick(FocusPalette.saved.tones)
        return adaptive(UInt32(tone.light), UInt32(tone.dark))
    }

    static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in rgb(traits.userInterfaceStyle == .dark ? dark : light) })
    }

    private static func rgb(_ value: UInt32) -> UIColor {
        UIColor(red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
                blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }

    /// El color de un calendario del iPhone, llevado a un contraste legible
    /// sobre el fondo del widget sin cambiarle el tono (igual que en la app).
    private static func calendarTint(_ hex: String) -> Color? {
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        return Color(uiColor: UIColor { traits in
            var r = CGFloat((value >> 16) & 255) / 255
            var g = CGFloat((value >> 8) & 255) / 255
            var b = CGFloat(value & 255) / 255
            func luminance(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGFloat {
                func linear(_ x: CGFloat) -> CGFloat { x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
                return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
            }
            let dark = traits.userInterfaceStyle == .dark
            let background: CGFloat = dark ? luminance(13 / 255, 17 / 255, 28 / 255) : 1
            for _ in 0..<30 {
                let foreground = luminance(r, g, b)
                if (max(foreground, background) + 0.05) / (min(foreground, background) + 0.05) >= 3 { break }
                r = dark ? r + (1 - r) * 0.08 : r * 0.92
                g = dark ? g + (1 - g) * 0.08 : g * 0.92
                b = dark ? b + (1 - b) * 0.08 : b * 0.92
            }
            return UIColor(red: r, green: g, blue: b, alpha: 1)
        })
    }
}

/// El fondo de los widgets de la pantalla de inicio: la superficie de Focus
/// con un velo muy suave de sus dos colores. Los de la pantalla de bloqueo no
/// llevan fondo.
struct WidgetBackdrop: View {
    let family: WidgetFamily

    var body: some View {
        switch family {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline:
            Color.clear
        default:
            ZStack {
                WidgetPalette.canvas
                LinearGradient(colors: [WidgetPalette.glowBlue.opacity(0.5), .clear], startPoint: .topLeading, endPoint: .center)
                LinearGradient(colors: [.clear, WidgetPalette.glowIris.opacity(0.45)], startPoint: .center, endPoint: .bottomTrailing)
            }
        }
    }
}

/// La marca orbital de Focus: dos órbitas cruzadas, azul y lavanda.
struct WidgetOrbits: View {
    let size: CGFloat
    let palette: WidgetPalette

    var body: some View {
        ZStack {
            orbit(palette.accent).rotationEffect(.degrees(38))
            orbit(palette.lavender).rotationEffect(.degrees(-38))
        }
        .frame(width: size, height: size)
        .widgetAccentable()
        .accessibilityHidden(true)
    }

    private func orbit(_ color: Color) -> some View {
        Ellipse()
            .stroke(color, style: StrokeStyle(lineWidth: max(1.3, size * 0.075), lineCap: .round))
            .frame(width: size * 0.82, height: size * 0.43)
    }
}

// MARK: - Piezas comunes

private struct WidgetHeader: View {
    let title: String
    var trailing: String? = nil
    let palette: WidgetPalette

    var body: some View {
        HStack(spacing: 6) {
            WidgetOrbits(size: 16, palette: palette)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.primary)
                .lineLimit(1)
            Spacer(minLength: 4)
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
            }
        }
    }
}

/// El «+» que abre Focus listo para anotar.
private struct WidgetCaptureLink: View {
    let palette: WidgetPalette
    var size: CGFloat = 28

    var body: some View {
        Link(destination: WidgetBridge.Link.capture.url) {
            Image(systemName: "plus")
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(palette.accent)
                .frame(width: size, height: size)
                .background(palette.chip, in: Circle())
                .widgetAccentable()
        }
        .accessibilityLabel("Anotar algo en Focus")
    }
}

private struct WidgetEventRow: View {
    let event: WidgetSnapshot.Event
    let entry: FocusWidgetEntry
    let palette: WidgetPalette
    /// La fila grande lleva el horario completo debajo del título.
    var detailed = false
    /// Las horas de todas las filas de la lista: reservan el ancho de la más
    /// larga para que los títulos empiecen a la misma altura.
    var timeColumn: [String] = []

    var body: some View {
        let color = palette.color(of: event)
        let label = entry.trailingLabel(event)
        let spoken = [WidgetFormat.range(event), event.title, label].compactMap { $0 }.joined(separator: ", ")
        HStack(spacing: 8) {
            Capsule().fill(color).frame(width: 3).widgetAccentable()
            if detailed {
                VStack(alignment: .leading, spacing: 1) {
                    title
                    Text(WidgetFormat.range(event))
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
            } else {
                ZStack(alignment: .leading) {
                    ForEach(Array(timeColumn.enumerated()), id: \.offset) { Text($0.element).hidden() }
                    Text(WidgetFormat.time(event.start))
                }
                .font(.footnote.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(palette.primary)
                .lineLimit(1)
                .fixedSize()
                title
            }
            Spacer(minLength: 4)
            if let label {
                Text(label)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .fixedSize()
                    .widgetAccentable()
            } else {
                Image(systemName: ActivityArt.of(event.title, kind: event.kind).symbol)
                    .font(.caption)
                    .foregroundStyle(color)
                    .widgetAccentable()
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
    }

    private var title: some View {
        Text(event.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(palette.primary)
            .lineLimit(1)
            .privacySensitive()
    }
}

private struct WidgetTaskRow: View {
    let row: WidgetPlanner.TaskRow
    let entry: FocusWidgetEntry
    let palette: WidgetPalette
    var showsStatus = true
    /// El cuadrado: sin lugar para la hora, el título puede ocupar dos líneas.
    var compact = false
    var titleLines = 2

    var body: some View {
        HStack(alignment: compact ? .top : .center, spacing: 6) {
            Button(intent: ToggleTaskIntent(taskID: row.id, owner: entry.owner)) {
                Image(systemName: row.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: compact ? 17 : 19))
                    .foregroundStyle(row.done ? palette.success : row.isOverdue ? palette.danger : palette.secondary)
                    .frame(width: compact ? 22 : 26, height: compact ? 18 : 26)
                    .contentShape(Rectangle())
                    .widgetAccentable(row.done)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.done ? "Desmarcar \(row.task.title)" : "Marcar \(row.task.title) como hecha")
            Text(row.task.title)
                .font(compact ? .footnote.weight(.medium) : .subheadline.weight(.medium))
                .strikethrough(row.done)
                .foregroundStyle(row.done ? palette.secondary : palette.primary)
                .lineLimit(compact ? titleLines : 1)
                .fixedSize(horizontal: false, vertical: compact)
                .multilineTextAlignment(.leading)
                .privacySensitive()
            Spacer(minLength: compact ? 0 : 4)
            if showsStatus, !compact, !row.done, let status = WidgetFormat.status(row) {
                Text(status)
                    .font(.caption.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(row.isOverdue ? palette.danger : palette.secondary)
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WidgetFootnote: View {
    let text: String
    let palette: WidgetPalette

    var body: some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .foregroundStyle(palette.secondary)
            .lineLimit(1)
    }
}

// MARK: - Widget «Hoy»

struct FocusTodayWidgetView: View {
    let entry: FocusWidgetEntry
    let family: WidgetFamily
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = WidgetPalette(renderingMode)
        Group {
            switch family {
            case .systemSmall: TodaySmall(entry: entry, palette: palette)
            case .systemLarge, .systemExtraLarge: TodayLarge(entry: entry, palette: palette)
            case .accessoryRectangular: TodayRectangular(entry: entry)
            case .accessoryInline: TodayInline(entry: entry)
            case .accessoryCircular: TodayCircular(entry: entry)
            default: TodayMedium(entry: entry, palette: palette)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .widgetURL(WidgetBridge.Link.today.url)
    }
}

private struct TodaySmall: View {
    let entry: FocusWidgetEntry
    let palette: WidgetPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: "Hoy", trailing: WidgetFormat.dayShort(entry.reference), palette: palette)
            Spacer(minLength: 4)
            if let event = entry.agenda.first {
                Text(entry.headline(event))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.color(of: event))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .widgetAccentable()
                let parts = WidgetFormat.timeParts(event.start)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(parts.clock)
                        .font(.system(.title, design: .rounded).weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(palette.primary)
                    if let suffix = parts.suffix {
                        Text(suffix)
                            .font(.system(.footnote, design: .rounded).weight(.semibold))
                            .foregroundStyle(palette.secondary)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(WidgetFormat.time(event.start))
                Text(event.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.primary)
                    .lineLimit(2)
                    .privacySensitive()
            } else {
                Text("Agenda libre")
                    .font(.headline)
                    .foregroundStyle(palette.primary)
                Text(entry.freeDayDetail)
                    .font(.caption)
                    .foregroundStyle(palette.secondary)
                    .lineLimit(3)
                    .padding(.top, 2)
                    .privacySensitive(entry.tomorrow != nil)
            }
            Spacer(minLength: 4)
            if let text = entry.overflow(shownEvents: min(1, entry.agenda.count), shownTasks: 0) {
                WidgetFootnote(text: text, palette: palette)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct TodayMedium: View {
    let entry: FocusWidgetEntry
    let palette: WidgetPalette

    /// En un iPhone SE o mini hay menos alto: las mismas filas, más juntas.
    var body: some View {
        ViewThatFits(in: .vertical) {
            list(row: 26, spacing: 6)
            list(row: 24, spacing: 3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(row height: CGFloat, spacing: CGFloat) -> some View {
        let split = WidgetLayout.split(events: entry.agenda.count, tasks: entry.tasks.count, slots: 3, preferredTasks: 1)
        return VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(title: entry.greeting, trailing: WidgetFormat.dayShort(entry.reference), palette: palette)
            Spacer(minLength: spacing)
            if split.events + split.tasks == 0 {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Agenda libre")
                            .font(.headline)
                            .foregroundStyle(palette.primary)
                        Text(entry.tomorrow == nil ? "Nada más por hoy. Toca + para anotar lo que tengas en mente." : entry.freeDayDetail)
                            .font(.caption)
                            .foregroundStyle(palette.secondary)
                            .lineLimit(3)
                            .privacySensitive(entry.tomorrow != nil)
                    }
                    Spacer(minLength: 0)
                    WidgetCaptureLink(palette: palette)
                }
                Spacer(minLength: 0)
            } else {
                let times = entry.agenda.prefix(split.events).map { WidgetFormat.time($0.start) }
                VStack(spacing: spacing) {
                    ForEach(entry.agenda.prefix(split.events)) { event in
                        WidgetEventRow(event: event, entry: entry, palette: palette, timeColumn: times).frame(height: height)
                    }
                    ForEach(entry.tasks.prefix(split.tasks)) { row in
                        WidgetTaskRow(row: row, entry: entry, palette: palette).frame(height: height)
                    }
                }
                Spacer(minLength: 0)
                if let text = entry.overflow(shownEvents: split.events, shownTasks: split.tasks) {
                    WidgetFootnote(text: text, palette: palette)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct TodayLarge: View {
    let entry: FocusWidgetEntry
    let palette: WidgetPalette

    /// Las filas que caben dependen del iPhone: siete en un Pro Max, menos en
    /// los demás. Con siete fijas, en un SE se cortaban el saludo y el final. El
    /// pie cuenta lo que queda fuera.
    var body: some View {
        ViewThatFits(in: .vertical) {
            list(slots: 7, tasks: 3)
            list(slots: 6, tasks: 3)
            list(slots: 5, tasks: 2)
            list(slots: 4, tasks: 2)
            list(slots: 3, tasks: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(slots: Int, tasks: Int) -> some View {
        let split = WidgetLayout.split(events: entry.agenda.count, tasks: entry.tasks.count, slots: slots, preferredTasks: tasks)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                WidgetOrbits(size: 24, palette: palette)
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.greeting)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.primary)
                        .lineLimit(1)
                    Text(WidgetFormat.dayLong(entry.reference))
                        .font(.caption)
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                WidgetCaptureLink(palette: palette)
            }
            section("Agenda")
            if split.events == 0 {
                Text(entry.tomorrow == nil ? "Agenda libre por hoy." : "Agenda libre. \(entry.freeDayDetail)")
                    .font(.footnote)
                    .foregroundStyle(palette.secondary)
                    .lineLimit(2)
                    .privacySensitive(entry.tomorrow != nil)
            } else {
                VStack(spacing: 7) {
                    ForEach(entry.agenda.prefix(split.events)) { event in
                        WidgetEventRow(event: event, entry: entry, palette: palette, detailed: true).frame(height: 34)
                    }
                }
            }
            section("Lo importante")
            if split.tasks == 0 {
                Text("Sin tareas para hoy.")
                    .font(.footnote)
                    .foregroundStyle(palette.secondary)
            } else {
                VStack(spacing: 4) {
                    ForEach(entry.tasks.prefix(split.tasks)) { row in
                        WidgetTaskRow(row: row, entry: entry, palette: palette).frame(height: 28)
                    }
                }
            }
            Spacer(minLength: 0)
            if let text = entry.overflow(shownEvents: split.events, shownTasks: split.tasks) {
                WidgetFootnote(text: text, palette: palette)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func section(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(palette.secondary)
            .padding(.top, 12)
            .padding(.bottom, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct TodayRectangular: View {
    let entry: FocusWidgetEntry

    var body: some View {
        HStack(spacing: 6) {
            if let event = entry.agenda.first {
                Capsule().frame(width: 3).widgetAccentable()
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.isNow(event) ? entry.headline(event) : "\(WidgetFormat.time(event.start)) · \(entry.headline(event))")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .widgetAccentable()
                    Text(event.title)
                        .font(.headline)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .privacySensitive()
                    if let line = following(event) {
                        Text(line)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .privacySensitive()
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Agenda libre").font(.headline).widgetAccentable()
                    Text(entry.openTaskCount > 0 ? WidgetFormat.count(entry.openTaskCount, "tarea", "tareas") + " para hoy"
                         : entry.freeDayDetail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .privacySensitive(entry.openTaskCount == 0 && entry.tomorrow != nil)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func following(_ event: WidgetSnapshot.Event) -> String? {
        if let next = entry.agenda.dropFirst().first { return "\(WidgetFormat.clock(next.start)) · \(next.title)" }
        if entry.openTaskCount > 0 { return WidgetFormat.count(entry.openTaskCount, "tarea", "tareas") }
        return nil
    }
}

private struct TodayInline: View {
    let entry: FocusWidgetEntry

    var body: some View {
        if let event = entry.agenda.first {
            Label {
                Text(entry.isNow(event) ? "Ahora: \(event.title)" : "\(WidgetFormat.time(event.start)) \(event.title)")
            } icon: {
                Image(systemName: ActivityArt.of(event.title, kind: event.kind).symbol)
            }
            .privacySensitive()
        } else if entry.openTaskCount > 0 {
            Label(WidgetFormat.count(entry.openTaskCount, "tarea", "tareas") + " para hoy", systemImage: "checklist")
        } else {
            Label("Agenda libre", systemImage: "sun.max")
        }
    }
}

private struct TodayCircular: View {
    let entry: FocusWidgetEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let event = entry.agenda.first {
                VStack(spacing: 0) {
                    Image(systemName: WidgetPalette.symbol(event.kind))
                        .font(.system(size: 11, weight: .semibold))
                        .widgetAccentable()
                    Text(entry.isNow(event) ? "Ahora" : WidgetFormat.clock(event.start))
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 5)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(WidgetFormat.time(event.start)), \(event.title)")
            } else {
                VStack(spacing: 1) {
                    Image(systemName: "sun.max").font(.system(size: 14, weight: .semibold)).widgetAccentable()
                    Text("Libre").font(.system(size: 11, weight: .semibold))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Agenda libre")
            }
        }
    }
}

// MARK: - Widget «Pendientes»

struct FocusTasksWidgetView: View {
    let entry: FocusWidgetEntry
    let family: WidgetFamily
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let palette = WidgetPalette(renderingMode)
        Group {
            switch family {
            case .systemSmall: TasksList(entry: entry, palette: palette, compact: true)
            case .accessoryRectangular: TasksRectangular(entry: entry)
            case .accessoryCircular: TasksCircular(entry: entry)
            default: TasksList(entry: entry, palette: palette, compact: false)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .widgetURL(WidgetBridge.Link.tasks.url)
    }
}

private struct TasksList: View {
    let entry: FocusWidgetEntry
    let palette: WidgetPalette
    /// El cuadrado no tiene ancho para la hora ni para el «+».
    let compact: Bool

    var body: some View {
        // El mediano muestra cuatro si con eso están todos; si hay más, tres
        // y la cuenta de los que faltan.
        let slots = compact ? 3 : entry.tasks.count == 4 ? 4 : 3
        let shown = Array(entry.tasks.prefix(slots))
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                WidgetOrbits(size: 16, palette: palette)
                Text(compact ? "Tareas" : "Tareas de hoy")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(palette.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if entry.openTaskCount > 0 {
                    Text("\(entry.openTaskCount)")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(palette.secondary)
                        .accessibilityLabel(WidgetFormat.count(entry.openTaskCount, "tarea", "tareas"))
                }
                if !compact { WidgetCaptureLink(palette: palette, size: 24).padding(.leading, 4) }
            }
            .frame(height: compact ? 16 : 24)
            Spacer(minLength: compact ? 6 : 4)
            if shown.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(palette.success)
                        .widgetAccentable()
                        .accessibilityHidden(true)
                    Text("Todo al día")
                        .font(.headline)
                        .foregroundStyle(palette.primary)
                    Text("Nada pendiente para hoy.")
                        .font(.caption)
                        .foregroundStyle(palette.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            } else if compact {
                // El total ya está arriba, así que no hace falta «+N más»:
                // ese alto es para los títulos. Dos líneas si caben todas las
                // filas; si no (letra grande), una por fila.
                ViewThatFits(in: .vertical) {
                    compactRows(shown, lines: 2)
                    compactRows(shown, lines: 1)
                }
                .frame(maxHeight: .infinity, alignment: .top)
            } else {
                VStack(spacing: 4) {
                    ForEach(shown) { row in
                        WidgetTaskRow(row: row, entry: entry, palette: palette).frame(height: shown.count == 4 ? 24 : 26)
                    }
                }
                Spacer(minLength: 0)
                if entry.tasks.count > shown.count {
                    WidgetFootnote(text: "+\(entry.tasks.count - shown.count) más", palette: palette)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func compactRows(_ rows: [WidgetPlanner.TaskRow], lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(rows) { row in
                WidgetTaskRow(row: row, entry: entry, palette: palette, compact: true, titleLines: lines)
            }
        }
    }
}

private struct TasksRectangular: View {
    let entry: FocusWidgetEntry

    var body: some View {
        let open = entry.tasks.filter { !$0.done }
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 1) {
                Text(open.isEmpty ? "Todo al día" : WidgetFormat.count(open.count, "tarea", "tareas") + " para hoy")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .widgetAccentable()
                if open.isEmpty {
                    Text("Nada pendiente para hoy.").font(.caption).foregroundStyle(.secondary)
                } else {
                    ForEach(open.prefix(2)) { row in
                        Label {
                            Text(row.task.title).lineLimit(1)
                        } icon: {
                            Image(systemName: row.isOverdue ? "exclamationmark.circle" : "circle")
                        }
                        .font(.caption)
                        .privacySensitive()
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct TasksCircular: View {
    let entry: FocusWidgetEntry

    var body: some View {
        let count = entry.openTaskCount
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Image(systemName: count == 0 ? "checkmark" : "checklist")
                    .font(.system(size: count == 0 ? 18 : 11, weight: .semibold))
                    .widgetAccentable()
                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(count == 0 ? "Todo al día" : WidgetFormat.count(count, "tarea", "tareas") + " para hoy")
    }
}

#endif

// MARK: - Galería de QA (solo en builds de prueba de la app)

#if DEBUG && !FOCUS_WIDGET_EXTENSION

/// `--widget-preview` dibuja todos los widgets con datos de ejemplo;
/// `--widget-preview=empty`, sin nada; `--widget-preview=now`, con una
/// actividad en curso y un pendiente recién marcado; `--widget-preview=real`,
/// con lo que la app dejó para los widgets. Son las mismas vistas que usa la
/// extensión, en las medidas del iPhone más ancho; «Hoy» va también en las de un
/// iPhone SE, donde entra menos.
struct WidgetGalleryView: View {
    private let entry: FocusWidgetEntry

    init() {
        let argument = CommandLine.arguments.first { $0.hasPrefix("--widget-preview") } ?? ""
        switch argument.split(separator: "=").dropFirst().first.map(String.init) {
        case "empty":
            entry = FocusWidgetEntry(snapshot: .empty(), date: Date())
        case "real":
            let defaults = WidgetBridge.defaults
            entry = FocusWidgetEntry(snapshot: WidgetBridge.loadSnapshot(from: defaults) ?? .empty(),
                                     completions: WidgetBridge.loadCompletions(from: defaults), date: Date())
        case "now":
            entry = Self.inProgress()
        default:
            entry = .sample(name: "Martín")
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 24) {
                    tile(width: 170, height: 170) { FocusTodayWidgetView(entry: entry, family: .systemSmall) }
                    tile(width: 170, height: 170) { FocusTasksWidgetView(entry: entry, family: .systemSmall) }
                }
                tile(width: 364, height: 170) { FocusTodayWidgetView(entry: entry, family: .systemMedium) }
                tile(width: 364, height: 170) { FocusTasksWidgetView(entry: entry, family: .systemMedium) }
                tile(width: 364, height: 382) { FocusTodayWidgetView(entry: entry, family: .systemLarge) }
                tile(width: 321, height: 148) { FocusTodayWidgetView(entry: entry, family: .systemMedium) }
                tile(width: 321, height: 324) { FocusTodayWidgetView(entry: entry, family: .systemLarge) }
                lockScreen
            }
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGray4).ignoresSafeArea())
        .accessibilityIdentifier("widget.gallery")
    }

    private func tile<Content: View>(width: CGFloat, height: CGFloat, @ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(16)
            .frame(width: width, height: height)
            .background { WidgetBackdrop(family: .systemMedium) }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var lockScreen: some View {
        VStack(spacing: 12) {
            FocusTodayWidgetView(entry: entry, family: .accessoryInline).font(.subheadline.weight(.semibold))
            HStack(spacing: 12) {
                FocusTodayWidgetView(entry: entry, family: .accessoryRectangular).frame(width: 160, height: 66)
                FocusTodayWidgetView(entry: entry, family: .accessoryCircular).frame(width: 66, height: 66)
                FocusTasksWidgetView(entry: entry, family: .accessoryCircular).frame(width: 66, height: 66)
            }
            FocusTasksWidgetView(entry: entry, family: .accessoryRectangular).frame(width: 160, height: 66)
        }
        .padding(18)
        .frame(width: 364)
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [Color(red: 0.16, green: 0.22, blue: 0.42), Color(red: 0.36, green: 0.26, blue: 0.5)],
                                   startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.widgetRenderingMode, .vibrant)
        .environment(\.colorScheme, .dark)
    }

    /// Media tarde: una reunión en curso, lo siguiente en 20 minutos, un
    /// pendiente atrasado y otro recién marcado desde el widget.
    private static func inProgress() -> FocusWidgetEntry {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: Date())
        func at(_ hour: Int, _ minute: Int) -> Date { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day }
        let now = at(16, 10)
        let marked = UUID()
        let snapshot = WidgetSnapshot(owner: "qa", generatedAt: now, events: [
            .init(id: UUID(), title: "Revisión del proyecto con el equipo de diseño", start: at(15, 30), end: at(16, 30),
                  kind: "foco", pointInTime: false, tint: nil),
            .init(id: UUID(), title: "Buscar a mi hermano", start: at(16, 30), end: nil, kind: "personal", pointInTime: true, tint: nil),
            .init(id: UUID(), title: "Fútbol", start: at(20, 0), end: at(21, 30), kind: "entrenamiento", pointInTime: false, tint: nil),
        ], tasks: [
            .init(id: UUID(), title: "Pagar la cuenta de la luz", due: day.addingTimeInterval(-86_400), dueAt: nil, priority: 1,
                  today: false, linkedEvent: nil),
            .init(id: marked, title: "Responder a Camila", due: day, dueAt: at(18, 0), priority: 1, today: true, linkedEvent: nil),
            .init(id: UUID(), title: "Preparar la presentación del lunes", due: nil, dueAt: nil, priority: 0, today: false, linkedEvent: nil),
        ], name: "Martín")
        var entry = FocusWidgetEntry(snapshot: snapshot, completions: [.init(taskID: marked, owner: "qa", at: now.addingTimeInterval(-2))],
                                     date: now, calendar: calendar)
        entry.date = Date()
        return entry
    }
}

#endif
