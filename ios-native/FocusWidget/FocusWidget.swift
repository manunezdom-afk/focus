import WidgetKit
import SwiftUI

// Los widgets de Focus: «Hoy» (lo que sigue en el día y lo importante) y
// «Pendientes» (los de hoy, que se pueden marcar sin abrir la app).
//
// Datos: la app deja en el App Group la agenda de los próximos días y los
// pendientes sin hacer (`WidgetSnapshot`, ver `Focus/Shared/WidgetBridge.swift`
// y `FocusDataStore.syncWidgetSnapshot`). El widget no toca la red, la base de
// datos ni el calendario: solo lee esa copia y decide qué mostrar en cada
// instante con `WidgetPlanner`, así sigue al día aunque Focus no se abra.

struct FocusWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> FocusWidgetEntry { .sample() }

    func getSnapshot(in context: Context, completion: @escaping (FocusWidgetEntry) -> Void) {
        let now = Date()
        let entry = Self.entry(at: now)
        // En la galería de widgets, quien todavía no tiene nada ve un ejemplo
        // y no un cuadro vacío.
        completion(context.isPreview && entry.agenda.isEmpty && entry.tasks.isEmpty ? .sample(now: now) : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FocusWidgetEntry>) -> Void) {
        let now = Date()
        let defaults = WidgetBridge.defaults
        let snapshot = WidgetBridge.loadSnapshot(from: defaults) ?? .empty(at: now)
        let completions = WidgetBridge.loadCompletions(from: defaults)
        // Una entrada por cada instante en que el contenido cambia. Al llegar
        // a la última (a más tardar, las 6 de la mañana siguiente) el sistema
        // pide una línea de tiempo nueva.
        let entries = WidgetPlanner.entryDates(snapshot, completions: completions, now: now).map {
            FocusWidgetEntry(snapshot: snapshot, completions: completions, date: $0)
        }
        completion(Timeline(entries: entries, policy: .atEnd))
    }

    private static func entry(at date: Date) -> FocusWidgetEntry {
        let defaults = WidgetBridge.defaults
        return FocusWidgetEntry(snapshot: WidgetBridge.loadSnapshot(from: defaults) ?? .empty(at: date),
                                completions: WidgetBridge.loadCompletions(from: defaults), date: date)
    }
}

struct FocusTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBridge.todayKind, provider: FocusWidgetProvider()) { entry in
            TodayWidgetHost(entry: entry)
        }
        .configurationDisplayName("Hoy")
        .description("Lo que sigue en tu día y lo importante, de un vistazo.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryRectangular, .accessoryInline, .accessoryCircular])
    }
}

struct FocusTasksWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetBridge.tasksKind, provider: FocusWidgetProvider()) { entry in
            TasksWidgetHost(entry: entry)
        }
        .configurationDisplayName("Pendientes")
        .description("Tus pendientes de hoy. Márcalos como hechos sin abrir Focus.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular])
    }
}

private struct TodayWidgetHost: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusWidgetEntry

    var body: some View {
        FocusTodayWidgetView(entry: entry, family: family)
            .containerBackground(for: .widget) { WidgetBackdrop(family: family) }
    }
}

private struct TasksWidgetHost: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusWidgetEntry

    var body: some View {
        FocusTasksWidgetView(entry: entry, family: family)
            .containerBackground(for: .widget) { WidgetBackdrop(family: family) }
    }
}
