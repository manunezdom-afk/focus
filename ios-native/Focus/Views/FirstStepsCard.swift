import SwiftUI
import UIKit
import UserNotifications

/// Lista de primeros pasos en Hoy. Enseña haciendo: cada paso es una acción
/// real de un toque y se tacha cuando de verdad ocurrió. Lo que la persona ya
/// contestó en la bienvenida (su nombre, su calendario) aparece tachado.
struct FirstStepsCard<ManualActions: View>: View {
    @EnvironmentObject private var store: FocusDataStore
    @Environment(\.focusSignIn) private var focusSignIn
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var halfLetter: CGFloat = 5.3

    let steps: FirstSteps
    /// Estado del permiso de notificaciones; lo mantiene la pantalla que
    /// muestra la tarjeta para decidir también si la lista está completa.
    @Binding var notificationStatus: UNAuthorizationStatus?
    /// Un ejemplo completa el borrador de la captura; enviarlo es de la persona.
    var onExample: (String) -> Void
    /// Abre las preguntas para conocerla.
    var onKnow: () -> Void
    /// Abre todo lo que hace Focus, con sus ejemplos.
    var onTour: () -> Void
    var onHide: () -> Void
    /// «Crear tarea» y «Crear evento» de Hoy: mientras el primer paso está
    /// pendiente viven dentro de la lista y no repetidos debajo.
    @ViewBuilder var manualActions: () -> ManualActions

    @State private var working: FirstSteps.Step?
    @State private var showCalendarDenied = false
    @State private var nameDraft = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            if steps.isComplete {
                completion
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(steps.steps.enumerated()), id: \.element) { index, step in
                        row(step, number: index + 1)
                    }
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: steps)
        .alert("Permite el acceso al calendario", isPresented: $showCalendarDenied) {
            Button("Abrir Ajustes del iPhone", action: openSystemSettings)
            Button("Ahora no", role: .cancel) {}
        } message: {
            Text("Focus solo lee los eventos de tu calendario para mostrarlos junto a los tuyos.")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.firstSteps")
    }

    private var header: some View {
        // Con la letra muy grande la cuenta va debajo: al lado, «Primeros» se partía en dos.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            layout {
                Text("Primeros pasos").focusSectionTitle()
                    .accessibilityAddTraits(.isHeader)
                TurningText("\(steps.completedCount) de \(steps.steps.count)")
                    .font(.footnote.weight(.medium).monospacedDigit())
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .accessibilityLabel("\(steps.completedCount) de \(steps.steps.count) completados")
                    .accessibilityIdentifier("today.firstSteps.progress")
            }
            Spacer(minLength: 8)
            Button(action: onHide) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.Colors.textSecondary)
                    .frame(width: 44, height: 32, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Ocultar primeros pasos")
            .accessibilityHint("Puedes verlos otra vez desde Ajustes, en Cómo funciona Focus")
            .accessibilityIdentifier("today.firstSteps.hide")
        }
    }

    private var completion: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Ya tienes lo esencial.", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.Colors.success)
            Text("Escribe o dicta lo que tengas en mente cuando quieras. Focus se encarga de ponerlo en su lugar.")
                .font(.footnote)
                .foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onHide) { Text("Listo").focusTapTarget(minWidth: 44) }
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("today.firstSteps.finish")
        }
    }

    // MARK: - Filas

    /// Solo el siguiente paso se despliega con su explicación; los demás
    /// quedan en una línea con su botón, para que la lista quepa en pantalla.
    private func row(_ step: FirstSteps.Step, number: Int) -> some View {
        let done = steps.isDone(step)
        let isNext = steps.next == step
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                // El número, a la altura del nombre aunque la fila traiga un botón.
                indicator(number: number, done: done, isNext: isNext)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + halfLetter }
                VStack(alignment: .leading, spacing: 8) {
                    let stack = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                        : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
                    stack {
                        Text(title(step))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(done ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                            .strikethrough(done, color: Theme.Colors.textSecondary.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !done { action(for: step) }
                    }
                    .frame(minHeight: 24)
                    // Con un mínimo a secas, un título de dos líneas ocupaba menos de lo que mide y tocaba la explicación.
                    .fixedSize(horizontal: false, vertical: true)
                    if isNext {
                        Text(detail(step))
                            .font(.footnote)
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if step == .capture, hasAccount { examples }
                    }
                }
            }
            // A todo el ancho de la tarjeta, para que «Crear evento» no se parta.
            if isNext, step == .capture {
                let layout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
                layout { manualActions() }
            }
            if isNext, step == .name { nameEntry }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("today.firstSteps.\(step.rawValue)")
        .accessibilityValue(done ? "Hecho" : "Pendiente")
    }

    /// Quien no tiene cuenta ve «Crea tu cuenta» como paso.
    private var hasAccount: Bool { !steps.steps.contains(.account) }

    private func indicator(number: Int, done: Bool, isNext: Bool) -> some View {
        ZStack {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.Colors.success)
            } else {
                Circle()
                    .strokeBorder(isNext ? Theme.Colors.focusAccent : Theme.Colors.border, lineWidth: 1.5)
                Text("\(number)")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isNext ? Theme.Colors.focusAccent : Theme.Colors.textSecondary)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(FocusExamples.prompts.enumerated()), id: \.offset) { index, prompt in
                Button { onExample(prompt) } label: {
                    HStack(spacing: 8) {
                        Text(prompt)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Image(systemName: "arrow.down.left")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Theme.Colors.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Completa el borrador para que puedas revisarlo y enviarlo")
                .accessibilityIdentifier("today.firstSteps.example.\(index)")
            }
        }
    }

    /// El nombre se escribe aquí mismo: una palabra y un toque.
    private var nameEntry: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                TextField("Tu nombre", text: $nameDraft)
                    .textContentType(.givenName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($nameFocused)
                    .onSubmit(saveName)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Theme.Colors.surfaceHigh, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("Tu nombre")
                    .accessibilityIdentifier("today.firstSteps.name.field")
                Button(action: saveName) {
                    Text("Guardar")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.Colors.focusAccent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.Colors.focusAccentSoft, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(PersonalGreeting.preferred(nameDraft) == nil)
                .opacity(PersonalGreeting.preferred(nameDraft) == nil ? 0.5 : 1)
                .accessibilityIdentifier("today.firstSteps.name.action")
            }
            Button {
                nameFocused = false
                store.updateSettings { $0.preferredName = "" }
            } label: {
                Text("Prefiero que no use mi nombre").multilineTextAlignment(.leading).focusTapTarget()
            }
            .font(.footnote)
            .foregroundStyle(Theme.Colors.textSecondary)
            .accessibilityIdentifier("today.firstSteps.name.skip")
        }
    }

    private func saveName() {
        guard let name = PersonalGreeting.preferred(nameDraft) else { return }
        nameFocused = false
        store.updateSettings { $0.preferredName = name }
    }

    @ViewBuilder private func action(for step: FirstSteps.Step) -> some View {
        switch step {
        case .capture, .name:
            EmptyView()
        case .know:
            actionButton("Contestar", step: step, action: onKnow)
        case .calendar:
            actionButton("Traer", step: step) { connectCalendar() }
        case .reminders:
            if notificationStatus == .denied {
                actionButton("Abrir Ajustes", step: step, action: openSystemSettings)
            } else {
                actionButton("Activar", step: step) { enableReminders() }
            }
        case .tour:
            actionButton("Ver", step: step, action: onTour)
        case .account:
            actionButton("Crear", step: step) { focusSignIn() }
        }
    }

    private func actionButton(_ title: String, step: FirstSteps.Step, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.Colors.focusAccent)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .background(Theme.Colors.focusAccentSoft, in: Capsule())
                // El área que responde al toque llega a los 44 puntos.
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, -6)
        .disabled(working != nil)
        .opacity(working == step ? 0.5 : 1)
        .accessibilityIdentifier("today.firstSteps.\(step.rawValue).action")
    }

    // MARK: - Textos

    private func title(_ step: FirstSteps.Step) -> String {
        switch step {
        case .capture: return "Guarda lo primero que tengas en mente"
        case .name: return "Dile a Focus cómo llamarte"
        case .know: return "Cuéntale un poco de ti"
        case .calendar: return "Trae tu calendario del iPhone"
        case .reminders: return "Activa los avisos"
        case .tour: return "Mira todo lo que hace Focus"
        case .account: return "Crea tu cuenta"
        }
    }

    private func detail(_ step: FirstSteps.Step) -> String {
        switch step {
        case .capture:
            return hasAccount
                ? "Escríbelo abajo o díctalo. También puedes tocar un ejemplo y enviarlo con la flecha."
                : "Crea una tarea o un evento a mano. Con tu cuenta también podrás escribirlo o dictarlo."
        case .name:
            return "Te saludará por tu nombre en la app, en los widgets y en los avisos. Puedes cambiarlo en Ajustes."
        case .know:
            return "Preguntas cortas, de tocar y listo: a qué te dedicas, qué quieres lograr, cuándo rindes mejor. Así te propone cosas que calzan contigo."
        case .calendar:
            return "Verás tus eventos de siempre junto a los de Focus. No se modifican."
        case .reminders:
            return notificationStatus == .denied
                ? "Las notificaciones de Focus están apagadas en el iPhone."
                : "Para que tus recordatorios lleguen como notificación del iPhone."
        case .tour:
            return "Cada cosa con un ejemplo que se mueve y se toca. Lo cierras cuando quieras."
        case .account:
            return "Con ella Focus entiende lo que escribes o dictas, y tus datos te siguen a otros dispositivos. Gratis, con un código que llega a tu correo."
        }
    }

    // MARK: - Acciones (las mismas que en Ajustes)

    private func enableReminders() {
        guard working == nil else { return }
        working = .reminders
        Task { @MainActor in
            defer { working = nil }
            let service = LocalNotificationService.shared
            let current = await service.currentStatus()
            let status = current == .notDetermined ? await service.requestAuthorization() : current
            notificationStatus = status
            guard [.authorized, .provisional, .ephemeral].contains(status) else { return }
            store.updateSettings { $0.remindersEnabled = true; $0.notificationsEnabled = true }
            store.bootstrapLocalNotifications()
        }
    }

    private func connectCalendar() {
        guard working == nil else { return }
        working = .calendar
        Task { @MainActor in
            defer { working = nil }
            if !(await store.connectSystemCalendar()) { showCalendarDenied = true }
        }
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}
