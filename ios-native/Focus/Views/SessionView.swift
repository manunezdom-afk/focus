import SwiftUI
import UIKit

/// La sesión de foco en una hoja: elegir en qué y cuánto, ver lo que queda y, al terminar, cómo quedó. Bajarla no la
/// detiene: sigue en Hoy y en la pantalla de bloqueo.
struct SessionSheet: View {
    @EnvironmentObject private var store: FocusDataStore
    @ObservedObject private var sessions = FocusSessionCenter.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let draft: SessionDraft
    /// La última que se vio: al tocar «Listo» se olvida, y la hoja no puede volver al principio mientras se cierra.
    @State private var last: FocusSession?
    /// La primera página llega con la hoja; las que siguen se animan.
    @State private var isOpen = false

    private var session: FocusSession? { store.focusSession ?? last }

    var body: some View {
        NavigationStack {
            ZStack {
                if let session {
                    if session.endedAt == nil {
                        SessionRunning(session: session).turnedPage("corre", arrives: isOpen)
                    } else {
                        SessionDone(session: session, onLeave: leave).turnedPage("termina", arrives: isOpen)
                    }
                } else {
                    SessionStart(draft: draft).turnedPage("empezar", arrives: isOpen)
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: session?.endedAt == nil)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: session == nil)
            .background { FocusAmbientBackground(intensity: 0.55) }
            .toolbar {
                if let music = store.settings.focusMusic, let session, session.endedAt == nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button { Task { await OutsideApps.shared.open(music.url) } } label: { Image(systemName: "music.note") }
                            .accessibilityLabel("Abrir tu música")
                            .accessibilityIdentifier("session.music.open")
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button { session?.endedAt == nil ? dismiss() : leave() } label: { Image(systemName: session == nil ? "xmark" : "chevron.down") }
                        .accessibilityLabel(session == nil ? "Cerrar" : "Ocultar")
                        .accessibilityIdentifier("session.close")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(Theme.Colors.focusAccent)
        .onAppear { isOpen = true }
        .onChange(of: sessions.session, initial: true) { _, _ in if let session = store.focusSession { last = session } }
    }

    private func leave() {
        dismiss()
        sessions.change(.close)
        store.settleSession()
    }
}

// MARK: - Empezar

private struct SessionStart: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let draft: SessionDraft
    @State private var title: String
    @State private var source: SessionDraft.Source
    @State private var minutes: Int
    @State private var rests: Bool
    @State private var ideas: [SessionDraft] = []
    @State private var failed = false
    @State private var changesMusic = false
    @FocusState private var isWriting: Bool
    private static let presets = [25, 45, 60, 90]

    init(draft: SessionDraft) {
        self.draft = draft
        let usual = SessionDraft.usual
        _title = State(initialValue: draft.title)
        _source = State(initialValue: draft.source)
        _minutes = State(initialValue: draft.minutes ?? usual.minutes)
        _rests = State(initialValue: draft.rests ?? usual.rests)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("¿En qué te vas a concentrar?")
                        .font(.title2.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    field
                    if !ideas.isEmpty { suggestions }
                }
                length
                VStack(spacing: 12) {
                    if minutes >= FocusSession.restsFrom { breaks }
                    music
                }
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
        }
        .modifier(ReadableTitleBar())
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Sesión de foco")
        .navigationDestination(isPresented: $changesMusic) { MusicView(isInSession: true) }
        .safeAreaInset(edge: .bottom, spacing: 0) { confirm }
        .onAppear {
            ideas = store.sessionIdeas()
            // Con algo en la agenda a esta hora, lo más probable es que sea eso.
            if title.isEmpty, let first = ideas.first, case .event = first.source { choose(first) }
        }
    }

    // MARK: En qué

    private var field: some View {
        HStack(spacing: 12) {
            let art = ActivityArt.of(title, kind: "foco")
            Image(systemName: title.isEmpty ? "timer" : art.symbol).font(.body.weight(.light)).foregroundStyle(Theme.Colors.focusAccent).iconColumn(26).accessibilityHidden(true)
            TextField(dynamicTypeSize >= .xxxLarge ? "Estudiar, leer…" : "Estudiar, leer, un informe…", text: $title, axis: .vertical)
                .lineLimit(1...3)
                .focused($isWriting)
                .submitLabel(.done)
                .onChange(of: title) { old, new in
                    // Enter cierra el teclado en vez de agregar un renglón.
                    if new.contains("\n") { title = new.replacingOccurrences(of: "\n", with: ""); isWriting = false }
                    // Al escribir otra cosa ya no es la tarea ni la actividad que había elegido.
                    if isWriting, new != old { source = .free }
                }
                .accessibilityIdentifier("session.title")
            if !title.isEmpty {
                Button { title = ""; source = .free; isWriting = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.Colors.textTertiary).frame(width: 32, height: 44) }
                    .buttonStyle(.plain).tapsOnly().accessibilityLabel("Borrar")
            }
        }
        .padding(.horizontal, 16).frame(minHeight: 56)
        .background(Theme.Colors.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(isWriting ? Theme.Colors.focusAccent.opacity(0.5) : Theme.Colors.border.opacity(0.6), lineWidth: 1) }
    }

    private var suggestions: some View {
        ChipFlow(spacing: 8) {
            ForEach(Array(ideas.enumerated()), id: \.element.id) { index, idea in
                chip(idea.title, isOn: title == idea.title && source == idea.source, id: "session.idea.\(index)") { choose(idea) }
            }
        }
    }

    private func choose(_ idea: SessionDraft) {
        isWriting = false
        (title, source) = (idea.title, idea.source)
    }

    // MARK: Cuánto

    private var length: some View {
        VStack(spacing: 16) {
            HStack(spacing: 8) {
                step("minus", by: -5, "Menos tiempo", "session.less")
                VStack(spacing: 0) {
                    Text("\(minutes)").font(.system(size: 68, weight: .light)).monospacedDigit().contentTransition(.numericText(value: Double(minutes)))
                        .foregroundStyle(Theme.Colors.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
                    Text(minutes == 1 ? "minuto" : "minutos").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Duración").accessibilityValue(FocusSession.say(minutes))
                .accessibilityAdjustableAction { set(minutes + ($0 == .increment ? 5 : -5)) }
                .accessibilityIdentifier("session.minutes")
                step("plus", by: 5, "Más tiempo", "session.more")
            }
            ChipFlow(spacing: 8) {
                ForEach(Self.presets, id: \.self) { value in
                    chip(dynamicTypeSize.isAccessibilitySize ? "\(value)" : "\(value) min", isOn: minutes == value, id: "session.length.\(value)") { set(value) }
                        .accessibilityLabel(FocusSession.say(value))
                }
                if let limit, !Self.presets.contains(limit.minutes) {
                    chip("Hasta \(FocusSession.at(limit.date))", isOn: minutes == limit.minutes, id: "session.until") { set(limit.minutes) }
                }
            }
        }
    }

    private func step(_ symbol: String, by change: Int, _ label: String, _ id: String) -> some View {
        Button { set(change > 0 ? (minutes / 5 + 1) * 5 : (minutes + 4) / 5 * 5 - 5) } label: {
            Image(systemName: symbol).font(.title3.weight(.medium)).foregroundStyle(Theme.Colors.focusAccent)
                .frame(width: 56, height: 56).background(Theme.Colors.focusAccentSoft, in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).buttonRepeatBehavior(.enabled).tapsOnly()
        .accessibilityLabel(label).accessibilityIdentifier(id)
    }

    private func set(_ value: Int) {
        let next = min(max(value, FocusSession.lengths.lowerBound), FocusSession.lengths.upperBound)
        guard next != minutes else { return }
        HapticManager.shared.tick()
        withAnimation(.snappy(duration: 0.25)) { minutes = next }
    }

    /// Hasta que termine lo que tiene a esta hora, o empiece lo que sigue.
    private var limit: (minutes: Int, date: Date)? {
        let now = Date(), agenda = store.agendaWithSystemEvents
        var date = agenda.filter { $0.isReminder != true && $0.status != .cancelled && $0.startTime > now }.map(\.startTime).min()
        if case .event(let id) = source, let end = agenda.first(where: { $0.id == id })?.knownEnd { date = end }
        guard let date else { return nil }
        let minutes = Int(date.timeIntervalSince(now) / 60)
        return minutes >= 10 && FocusSession.lengths.contains(minutes) ? (minutes, date) : nil
    }

    // MARK: Descansos

    private var breaks: some View {
        Toggle(isOn: $rests) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Descansos de \(FocusSession.rest) minutos").foregroundStyle(Theme.Colors.textPrimary)
                TurningText(plan).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .tapSwitches()
        .padding(.horizontal, 16).padding(.vertical, 12)
        .focusPanel()
        .accessibilityIdentifier("session.rests")
    }

    /// «20 min, descanso, 20 min».
    private var plan: String {
        let parts = FocusSession.split(minutes, rests: rests)
        guard parts.count > 1 else { return "De una vez, sin parar." }
        let work = parts.filter { !$0.isBreak }
        guard work.count > 3 else { return parts.map { $0.isBreak ? "descanso" : "\($0.minutes) min" }.joined(separator: ", ") + "." }
        return "\(work.count) partes de unos \(work.map(\.minutes).max() ?? 0) min, con \(work.count - 1) descansos."
    }

    // MARK: Música

    /// Solo la abre en su app al empezar.
    private var music: some View {
        Group {
            if let list = store.settings.focusMusic {
                HStack(spacing: 4) {
                    Toggle(isOn: Binding(get: { list.opensAtStart }, set: { opens in store.updateSettings { $0.focusMusic?.waits = opens ? nil : true } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Abrir mi música").foregroundStyle(Theme.Colors.textPrimary)
                            Text(list.name).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .tapSwitches()
                    .accessibilityIdentifier("session.music")
                    Menu {
                        Button("Abrirla ahora", systemImage: "arrow.up.right") { Task { await OutsideApps.shared.open(list.url) } }
                        Button("Cambiarla", systemImage: "music.note.list") { changesMusic = true }
                        Button("Quitarla", systemImage: "trash", role: .destructive) { store.updateSettings { $0.focusMusic = nil } }
                    } label: { MoreMark() }
                        .accessibilityLabel("Opciones de tu música")
                        .accessibilityIdentifier("session.music.more")
                }
            } else {
                // Los pasos van en su página: aquí, «copia el enlace y pégalo» no se entendía (pedido del dueño, 31-12-2026).
                NavigationLink { MusicView(isInSession: true) } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "music.note").font(.body.weight(.light)).foregroundStyle(Theme.Colors.focusAccent).iconColumn().accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Poner mi música").foregroundStyle(Theme.Colors.textPrimary)
                            Text("Tu lista de Spotify, Apple Music o YouTube Music se abre sola al empezar.").font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        RowArrow()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("session.music.choose")
            }
        }
        .padding(.leading, 16).padding(.trailing, store.settings.focusMusic == nil ? 16 : 4).padding(.vertical, 12)
        .focusPanel()
    }

    // MARK: Listo

    private var confirm: some View {
        TimelineView(.periodic(from: .now, by: 20)) { timeline in
            let end = timeline.date.addingTimeInterval(TimeInterval(minutes * 60))
            VStack(spacing: 10) {
                if failed {
                    Text("No pude guardarla. Inténtalo de nuevo.").font(.footnote).foregroundStyle(Theme.Colors.danger)
                } else if let clash = clash(until: end, now: timeline.date) {
                    Text("Terminas a \(FocusSession.at(end)), y a \(FocusSession.at(clash.startTime)) tienes «\(clash.title)».").font(.footnote).foregroundStyle(Theme.Colors.warning)
                        .accessibilityIdentifier("session.clash")
                } else {
                    Text(FocusSession.closed("Terminas a \(FocusSession.at(end))")).font(.footnote).foregroundStyle(Theme.Colors.textSecondary).accessibilityIdentifier("session.end")
                }
                Button(action: start) { Text("Empezar") }.buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("session.start")
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 12)
        .focusBottomFade()
    }

    private func clash(until end: Date, now: Date) -> FocusEvent? {
        store.agendaWithSystemEvents.filter { event in
            if case .event(let id) = source, event.id == id { return false }
            return event.isReminder != true && event.status != .cancelled && event.startTime > now && event.startTime < end.addingTimeInterval(-60)
        }.min { $0.startTime < $1.startTime }
    }

    private func start() {
        isWriting = false
        failed = store.startSession(SessionDraft(title: title, source: source), minutes: minutes, rests: rests) == nil
        guard !failed else { return HapticManager.shared.warning() }
        SessionDraft.usual = (minutes, rests)
        guard let music = store.settings.focusMusic, music.opensAtStart else { return }
        Task {
            // Alcanza a verse que empezó, y la pantalla de bloqueo a tener su cuenta.
            try? await Task.sleep(for: .milliseconds(900))
            await OutsideApps.shared.open(music.url)
        }
    }

    private func chip(_ label: String, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button {
            HapticManager.shared.tick()
            action()
        } label: {
            Text(label).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                // Es el nombre de una tarea o de un evento: con letra grande, dos renglones lo dejaban a medias.
                .lineLimit(dynamicTypeSize >= .xLarge ? nil : 3)
                .foregroundStyle(isOn ? Color.white : Theme.Colors.textPrimary)
                .padding(.horizontal, 15).padding(.vertical, 9).frame(minHeight: 44)
                .background(isOn ? AnyShapeStyle(Theme.Colors.actionGradient) : AnyShapeStyle(Theme.Colors.surface.opacity(0.8)), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(isOn ? .clear : Theme.Colors.border.opacity(0.7), lineWidth: 1) }
                .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain).tapsOnly()
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(id)
    }
}

// MARK: - Concentrándose

private struct SessionRunning: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let session: FocusSession

    var body: some View {
        GeometryReader { area in
            let size = max(min(area.size.width - 76, area.size.height * 0.5, 320), 170)
            ScrollView {
                VStack(spacing: area.size.height < 560 ? 18 : 30) {
                    HStack(spacing: 10) {
                        let isLarge = dynamicTypeSize.isAccessibilitySize
                        if !isLarge { Image(systemName: session.symbol).foregroundStyle(Theme.Colors.focusAccent).accessibilityHidden(true) }
                        Text(session.title).foregroundStyle(Theme.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("session.name")
                    }
                    .font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    TimelineView(.periodic(from: session.startedAt.addingTimeInterval(session.stopped), by: 1)) { timeline in
                        let now = timeline.date
                        VStack(spacing: area.size.height < 560 ? 18 : 30) {
                            face(size, now)
                            status(now)
                        }
                    }
                }
                .frame(maxWidth: .infinity, minHeight: area.size.height)
                .padding(.horizontal, 20)
            }
            .modifier(ReadableTitleBar())
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
    }

    private func face(_ size: CGFloat, _ now: Date) -> some View {
        let resting = session.stretch(at: now)?.isBreak == true && !session.isPaused
        return ZStack {
            CalmGlow(color: resting ? Theme.Colors.novaAccent : Theme.Colors.focusAccent, isStill: session.isPaused)
                .frame(width: size * 1.25, height: size * 1.25)
                .frame(width: size, height: size)
            SessionRing(parts: session.parts, fractions: session.fractions(at: now), size: size, width: max(size * 0.045, 9))
            VStack(spacing: 2) {
                Text(FocusSession.countdown(session.remaining(at: now)))
                    .font(.system(size: size * 0.235, weight: .light)).monospacedDigit()
                    .foregroundStyle(session.isPaused ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(session.isPaused ? "Detenida" : "restantes").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            }
            .padding(.horizontal, size * 0.13)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(session.isPaused ? "Sesión detenida" : "Tiempo restante")
        .accessibilityValue(FocusSession.say(Int((session.remaining(at: now) / 60).rounded(.up))))
        .accessibilityIdentifier("session.clock")
    }

    private func status(_ now: Date) -> some View {
        let current = session.stretch(at: now), rest = session.stretches(at: now).first { $0.isBreak && $0.start > now }
        let minutes = Int(session.elapsed(at: now) / 60)
        // Siempre dos líneas: al detenerla o pasar el último descanso, el reloj no se mueve de su lugar.
        return VStack(spacing: 6) {
            if session.isPaused {
                Text("Sigue cuando quieras.").foregroundStyle(Theme.Colors.textPrimary)
                Text(minutes < 1 ? "Recién empiezas" : "Llevas \(FocusSession.say(minutes))").foregroundStyle(Theme.Colors.textSecondary)
            } else {
                if let current, current.isBreak {
                    Label("En descanso hasta \(FocusSession.at(current.end))", systemImage: "cup.and.saucer").foregroundStyle(Theme.Colors.novaAccent)
                } else if let rest {
                    Text("Descanso a \(FocusSession.at(rest.start))").foregroundStyle(Theme.Colors.textPrimary)
                } else if session.rests > 0 {
                    Text("Último tramo").foregroundStyle(Theme.Colors.textPrimary)
                }
                Text("Termina a \(FocusSession.at(session.end(at: now)))").foregroundStyle(Theme.Colors.textSecondary)
                if session.rests == 0 { Text(verbatim: " ").accessibilityHidden(true) }
            }
        }
        .font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("session.status")
    }

    private var buttons: some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button { change(.finish) } label: { Text("Terminar").font(.headline).foregroundStyle(Theme.Colors.textPrimary).focusQuietPill(wide: true) }
                .buttonStyle(.plain).tapsOnly().accessibilityIdentifier("session.finish")
            Button { change(session.isPaused ? .resume : .pause) } label: { Text(session.isPaused ? "Seguir" : "Pausar") }
                .buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("session.toggle")
        }
        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 12)
        .focusBottomFade()
    }

    private func change(_ step: SessionStep) {
        HapticManager.shared.tap()
        store.sessions.change(step)
        store.settleSession()
    }
}

// MARK: - Terminó

private struct SessionDone: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let session: FocusSession
    let onLeave: () -> Void
    @State private var isHere = false

    /// La cortó antes: puede seguir donde quedó.
    private var wasCut: Bool { session.elapsed(at: Date()) < session.length - 30 }
    private var counts: Bool { session.elapsed(at: Date()) >= FocusSession.least }
    private var task: FocusTask? { session.taskID.flatMap { id in store.tasks.first { $0.id == id } } }

    var body: some View {
        GeometryReader { area in
            ScrollView {
                VStack(spacing: 26) {
                    ZStack {
                        SessionRing(parts: session.parts, fractions: session.fractions(at: Date()), size: 132, width: 9)
                        Image(systemName: counts ? "checkmark" : session.symbol).font(.system(size: 42, weight: .light)).foregroundStyle(Theme.Colors.focusAccent)
                            .scaleEffect(isHere || reduceMotion ? 1 : 0.4).opacity(isHere || reduceMotion ? 1 : 0)
                    }
                    .accessibilityHidden(true)
                    VStack(spacing: 6) {
                        Text(FocusSession.say(max(session.worked, 1))).font(.largeTitle.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            .accessibilityIdentifier("session.worked")
                        if session.title != FocusSession.untitled { Text(session.title).font(.title3).foregroundStyle(Theme.Colors.textSecondary) }
                    }
                    .multilineTextAlignment(.center)
                    if !counts {
                        Text("Fue corta, así que no quedó en tu agenda.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).multilineTextAlignment(.center)
                            .accessibilityIdentifier("session.short")
                    } else if let goal = store.sessionGoal(session) {
                        VStack(spacing: 12) {
                            GoalDots(item: goal.progress)
                            Text(FocusDataStore.sessionProgress(goal.count, of: goal.progress.goal.perWeek)).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                        }
                        .padding(18).frame(maxWidth: .infinity)
                        .focusPanel()
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("session.goal")
                    }
                    if let task { mark(task) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: area.size.height)
                .padding(.horizontal, 20)
            }
            .modifier(ReadableTitleBar())
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                Button {
                    HapticManager.shared.tap()
                    store.continueSession(extraMinutes: wasCut ? 0 : 10)
                } label: {
                    Text(wasCut ? "Seguir donde quedé" : "10 minutos más").font(.headline).foregroundStyle(Theme.Colors.textPrimary).focusQuietPill(wide: true)
                }
                .buttonStyle(.plain).tapsOnly().accessibilityIdentifier("session.again")
                Button(action: onLeave) { Text("Listo") }.buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("session.done")
            }
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 12)
            .focusBottomFade()
        }
        .onAppear {
            HapticManager.shared.success()
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.6).delay(0.15)) { isHere = true }
        }
    }

    /// De una tarea: si ya la terminó, la marca aquí mismo.
    private func mark(_ task: FocusTask) -> some View {
        Button { _ = store.toggleTask(task.id) } label: {
            HStack(spacing: 12) {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(task.done ? Theme.Colors.success : Theme.Colors.focusAccent)
                Text(task.done ? "Tarea hecha" : "Marcarla como hecha").foregroundStyle(Theme.Colors.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 18).padding(.vertical, 8).frame(minHeight: 56)
            .focusPanel()
            .contentShape(RoundedRectangle(cornerRadius: FocusPanel.radius, style: .continuous))
        }
        .buttonStyle(.plain).tapsOnly()
        .accessibilityIdentifier("session.task")
    }
}

// MARK: - En Hoy

/// La sesión mientras se mira otra cosa de Focus: cuánto queda, y detenerla sin abrirla.
struct SessionCard: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let session: FocusSession
    let onOpen: () -> Void

    var body: some View {
        let isOver = session.endedAt != nil, isLarge = dynamicTypeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 14))
        layout {
            Button(action: onOpen) {
                TimelineView(.periodic(from: session.startedAt.addingTimeInterval(session.stopped), by: 1)) { timeline in
                    HStack(spacing: 14) {
                        // Con letra grande, el dibujo cortaba el nombre a la mitad de una palabra.
                        if !isLarge {
                            ZStack {
                                SessionRing(parts: session.parts, fractions: session.fractions(at: timeline.date), size: 50, width: 4)
                                Image(systemName: isOver ? "checkmark" : session.symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(Theme.Colors.focusAccent)
                            }
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isOver ? "Terminaste" : session.title).font(.headline).foregroundStyle(Theme.Colors.textPrimary)
                            Text(detail(timeline.date)).font(.subheadline).monospacedDigit().foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Abre la sesión")
            .accessibilityIdentifier("today.session")
            Button {
                HapticManager.shared.tap()
                store.sessions.change(isOver ? .close : session.isPaused ? .resume : .pause)
                store.settleSession()
            } label: {
                Group {
                    if isOver { Text("Listo").font(.subheadline.weight(.semibold)).padding(.horizontal, 16) } else { Image(systemName: session.isPaused ? "play.fill" : "pause.fill") }
                }
                .foregroundStyle(Theme.Colors.focusAccent)
                .frame(minWidth: 48, minHeight: 44)
                .background(Theme.Colors.focusAccentSoft, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isOver ? "Listo" : session.isPaused ? "Seguir" : "Pausar")
            .accessibilityIdentifier("today.session.toggle")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusHighlight()
    }

    private func detail(_ now: Date) -> String {
        if session.endedAt != nil { return FocusSession.say(max(session.worked, 1)) + (session.title == FocusSession.untitled ? "" : " · \(session.title)") }
        let left = FocusSession.countdown(session.remaining(at: now))
        if session.isPaused { return "Detenida. Quedan \(left)" }
        if let stretch = session.stretch(at: now), stretch.isBreak { return "En descanso hasta \(FocusSession.at(stretch.end))" }
        return "Quedan \(left)"
    }
}

// MARK: - Dibujos

/// Un arco por parte, tan largo como dura: los descansos, más finos y en el segundo color.
struct SessionRing: View {
    let parts: [FocusSession.Part]
    let fractions: [Double]
    let size: CGFloat
    let width: CGFloat

    var body: some View {
        let total = CGFloat(max(parts.reduce(0) { $0 + $1.minutes }, 1))
        // Las puntas son redondas y sobresalen: el espacio entre un arco y otro cuenta con eso.
        let gap = parts.count > 1 ? (width * 1.45 + 2) / (.pi * (size - width)) : 0
        ZStack {
            ForEach(parts.indices, id: \.self) { index in
                let from = CGFloat(parts.prefix(index).reduce(0) { $0 + $1.minutes }) / total + gap / 2
                let length = max(CGFloat(parts[index].minutes) / total - gap, 0.001)
                let done = fractions.indices.contains(index) ? CGFloat(fractions[index]) : 0
                let isBreak = parts[index].isBreak, style = StrokeStyle(lineWidth: isBreak ? width * 0.62 : width, lineCap: .round)
                Circle().inset(by: width / 2).trim(from: from, to: from + length)
                    .stroke((isBreak ? Theme.Colors.novaAccent : Theme.Colors.focusAccent).opacity(0.17), style: style)
                if done > 0 {
                    Circle().inset(by: width / 2).trim(from: from, to: from + length * done)
                        .stroke(isBreak ? Theme.Colors.novaAccent : Theme.Colors.focusAccent, style: style)
                }
            }
        }
        .rotationEffect(.degrees(-90))
        .frame(width: size, height: size)
    }
}

/// Una luz que respira despacio detrás del reloj. La mueve el iPhone y no la pantalla de Focus: va pareja y casi no gasta.
struct CalmGlow: UIViewRepresentable {
    let color: Color
    var isStill = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeUIView(context: Context) -> Glow { Glow() }
    func updateUIView(_ glow: Glow, context: Context) {
        glow.color = UIColor(color)
        glow.isStill = isStill || reduceMotion
    }

    final class Glow: UIView {
        override class var layerClass: AnyClass { CAGradientLayer.self }
        private var light: CAGradientLayer { layer as! CAGradientLayer }
        var color = UIColor.clear { didSet { if color != oldValue { paint() } } }
        var isStill = false { didSet { if isStill != oldValue { breathe() } } }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            light.type = .radial
            (light.startPoint, light.endPoint) = (CGPoint(x: 0.5, y: 0.5), CGPoint(x: 1, y: 1))
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (glow: Glow, _: UITraitCollection) in glow.paint() }
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { paint(); breathe() }
        }

        private func paint() {
            let tone = color.resolvedColor(with: traitCollection)
            light.colors = [tone.withAlphaComponent(0.26).cgColor, tone.withAlphaComponent(0.1).cgColor, tone.withAlphaComponent(0).cgColor]
            light.locations = [0, 0.55, 1]
        }

        private func breathe() {
            light.removeAnimation(forKey: "breath")
            light.opacity = isStill ? 0.55 : 1
            guard !isStill, window != nil else { return }
            let breath = CABasicAnimation(keyPath: "transform.scale")
            (breath.fromValue, breath.toValue, breath.duration) = (0.88, 1.06, 4.5)
            (breath.autoreverses, breath.repeatCount, breath.isRemovedOnCompletion) = (true, .infinity, false)
            breath.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            light.add(breath, forKey: "breath")
        }
    }
}

extension FocusSession {
    var symbol: String { title == Self.untitled ? "timer" : ActivityArt.of(title, kind: kind).symbol }
}
