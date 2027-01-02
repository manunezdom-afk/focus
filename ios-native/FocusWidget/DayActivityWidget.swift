import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// Un aviso de Focus en la pantalla de bloqueo y en la Dynamic Island. La cuenta avanza sola, sin que Focus esté abierto; cuando
/// llega la hora se vuelve a dibujar una vez y aparece el botón.
struct DayActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DayActivityAttributes.self) { context in
            let _ = DrawnCards.drew(context.activityID, alert: context.attributes.alert)
            DayActivityCard(state: context.state, isStale: context.isStale, owner: context.attributes.owner)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
                .widgetURL(link(context))
                .activityBackgroundTint(AlertCardLook.ink.opacity(0.72))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let state = context.state, event = state.now, phase = DayActivityPlan.phase(of: event, at: .now, isStale: context.isStale)
            return DynamicIsland {
                // La misma tarjeta, entera debajo de la cámara: a los lados le come una esquina al botón.
                DynamicIslandExpandedRegion(.bottom) {
                    AlertCardView(title: event.title, detail: DayActivityText.detail(state, phase, at: .now), symbol: DayActivityArt.symbol(state), note: DayActivityText.note(state, phase)) {
                        DayActivityAside(state: state, phase: phase, owner: context.attributes.owner)
                    }
                    // Las esquinas de la isla son redondas.
                    .padding(.horizontal, 6)
                    .padding(.bottom, 4)
                }
            } compactLeading: {
                DayActivityMark(state: state)
            } compactTrailing: {
                // Ahí no caben palabras: los números son siempre lo que falta para empezar, y ya empezada avanza un anillo.
                if phase == .ongoing, let end = event.end, end > event.start {
                    ProgressView(timerInterval: event.start...end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.circular)
                        .tint(FocusPalette.saved.cardAccent)
                        .frame(width: 20, height: 20)
                        .accessibilityLabel(DayActivityText.when(state, phase, at: .now))
                } else {
                    DayActivityLeft(event: event, phase: phase, isShort: true).font(.caption.weight(.semibold)).modifier(AlertCardTint())
                        .lineLimit(1)
                }
            } minimal: {
                DayActivityMark(state: state)
            }
            .widgetURL(link(context))
            .keylineTint(FocusPalette.saved.cardAccent)
        }
    }

    private func link(_ context: ActivityViewContext<DayActivityAttributes>) -> URL {
        AlertLink(id: context.state.now.id, owner: context.attributes.owner, isTask: context.state.isTask == true).url
    }
}

struct DayActivityCard: View {
    let state: DayActivityAttributes.ContentState
    let isStale: Bool
    var owner = ""
    var date = Date.now

    var body: some View {
        let phase = DayActivityPlan.phase(of: state.now, at: date, isStale: isStale)
        let note = DayActivityText.note(state, phase)
        AlertCardView(title: state.now.title, detail: DayActivityText.detail(state, phase, at: date), symbol: DayActivityArt.symbol(state), note: note) {
            DayActivityAside(state: state, phase: phase, owner: owner)
        }
        // Una tarjeta mide 160 puntos como mucho: lo que ocupa la nota sale del margen.
        .padding(.horizontal, 16).padding(.vertical, note == nil ? 18 : 14)
    }
}

enum DayActivityArt {
    static func symbol(_ state: DayActivityAttributes.ContentState) -> String { ActivityArt.of(state.now.title, kind: state.now.kind).symbol }
}

/// Un botón que es un interruptor: el iPhone dibuja de antemano cómo queda tocado y lo muestra al instante, sin esperar a que Focus responda.
private struct AlertCardDone: ToggleStyle {
    let text: String
    func makeBody(configuration: Configuration) -> some View { AlertCardPill(text: text, isOn: configuration.isOn) }
}

/// A la derecha: cuánto falta y, cuando llega la hora, el botón para marcarlo. Si queda en otra parte, antes de empezar está «Ir»: es un
/// enlace a Focus, que abre el camino con la app de la persona.
private struct DayActivityAside: View {
    let state: DayActivityAttributes.ContentState
    let phase: DayActivityPlan.Phase
    let owner: String

    var body: some View {
        if DayActivityText.canGo(state, phase, at: .now) {
            VStack(alignment: .trailing, spacing: 7) {
                first
                Link(destination: AlertLink(id: state.now.id, owner: owner, isRoute: true).url) { AlertCardPill(text: "Ir").fixedSize() }
                    .accessibilityLabel("Cómo llegar")
            }
        } else { first }
    }

    @ViewBuilder private var first: some View {
        if state.isMarked == true {
            AlertCardPill(text: state.done ?? "Hecho", isOn: true).fixedSize()
        } else if phase == .finished {
            Image(systemName: "checkmark").font(.headline).modifier(AlertCardTint()).accessibilityHidden(true)
        } else if let hour = DayActivityText.besideHour(state, phase, at: .now) {
            Text(hour).font(.headline).modifier(AlertCardTint()).lineLimit(1)
        } else if phase == .ongoing || state.isTask == true || state.isStill == true, let done = state.done {
            Toggle(isOn: false, intent: MarkFromAlertIntent(id: state.now.id, owner: owner, isTask: state.isTask == true)) { Text(done) }
                .toggleStyle(AlertCardDone(text: done))
                .fixedSize()
        } else if state.isStill != true, phase == .upcoming || state.now.end != nil {
            DayActivityLeft(event: state.now, phase: phase).font(.headline).modifier(AlertCardTint()).lineLimit(1)
        }
    }
}

/// «En 9 min» antes de empezar. Ya empezada, lo que queda.
private struct DayActivityLeft: View {
    let event: WidgetSnapshot.Event
    let phase: DayActivityPlan.Phase
    /// En la isla cerrada no cabe el «En».
    var isShort = false

    var body: some View {
        switch phase {
        case .upcoming where event.start > .now: count(to: event.start, isShort ? "" : "En ")
        case .ongoing:
            // La línea de al lado dice hasta qué hora.
            if let end = event.end, end > .now { count(to: end) } else { Text("Ahora") }
        case .upcoming: Text("Ahora")
        case .finished: Image(systemName: "checkmark").accessibilityLabel("Terminó")
        }
    }

    /// «9 min» o «1 h, 20 min», avanzando solo. Hacia arriba, como cuenta una persona: a las 19:51 faltan 9 minutos para las 20:00, y nunca
    /// se lee «0 min».
    @ViewBuilder
    private func count(to date: Date, _ word: String = "") -> some View {
        let left = date.timeIntervalSinceNow, isLong = left > 3630, hours = Int(left / 3600)
        if #available(iOS 18.0, *) {
            // De las formas que trae el sistema, las que abrevian por su cuenta no avanzan en la pantalla de bloqueo. Esta sí, y sin idioma
            // abrevia: en español escribe «9 minutos».
            let format = SystemFormatStyle.DateOffset(to: isLong ? date : date.addingTimeInterval(59), allowedFields: isLong ? [.hour, .minute] : [.minute], maxFieldCount: 2, sign: .never)
            asWide(word + (isLong ? "\(hours) h, 59 min" : "\(Int((left / 60).rounded(.up))) min"), Text(word) + Text(.currentDate, format: format))
                .environment(\.locale, Locale(identifier: ""))
        } else {
            asWide(isLong ? "\(hours):00:00" : "00:00", Text(timerInterval: Date.now...date, countsDown: true))
        }
    }

    /// Lo que avanza solo pide lugar para el texto más largo posible, y le quitaba una línea al nombre. Ocupa lo que se lee ahora: después solo
    /// se acorta.
    private func asWide(_ now: String, _ live: Text) -> some View {
        Text(now).hidden().overlay(alignment: .trailing) { live.multilineTextAlignment(.trailing).minimumScaleFactor(0.8) }.monospacedDigit()
    }
}

/// Suelto, como lo pide la isla cuando está cerrada.
private struct DayActivityMark: View {
    let state: DayActivityAttributes.ContentState

    var body: some View {
        AlertCardSymbol(name: state.isMarked == true ? "checkmark" : DayActivityArt.symbol(state)).modifier(AlertCardTint()).accessibilityHidden(true)
    }
}
