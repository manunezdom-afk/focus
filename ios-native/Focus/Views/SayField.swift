import SwiftUI

/// Lo que se está diciendo o escribiendo en un campo, y cuándo se manda.
@MainActor
final class Saying: ObservableObject {
    @Published var text = ""
    /// El teclado está abierto.
    @Published var isWriting = false
    let dictation = FieldDictation()
    /// Con ese largo deja de escuchar, para que siempre se pueda mandar.
    var limit = 2_000
    var onSend: (String) -> Void = { _ in }

    var said: String { SaidPairs.apart(text).trimmingCharacters(in: .whitespacesAndNewlines) }

    func listen() {
        isWriting = false
        dictation.start(in: text, limit: limit) { [weak self] event in
            guard let self else { return }
            switch event {
            case .wrote(let words): text = words
            case .ended: break
            case .send(let words):
                text = words
                deliver()
            }
        }
    }

    /// Escucha apenas aparece el campo, pero solo a quien ya dio el permiso: abrir una hoja no puede sacar una ventana del iPhone.
    func listenIfAllowed() async {
        // Primero termina de llegar la página: si empieza a escuchar en medio, el texto se dibuja donde iba a quedar al principio.
        try? await Task.sleep(for: .milliseconds(450))
        guard await dictation.service.currentAuthorizationStatus() == .authorized, !Task.isCancelled, text.isEmpty, !isWriting else { return }
        listen()
    }

    /// Si todavía escucha, primero llegan las últimas palabras.
    func send() {
        if dictation.phase == .opening { dictation.cancel() }
        if dictation.isActive { dictation.send() } else { deliver() }
    }

    /// Con la tecla del teclado. `staysOpen`: viene otra cosa después, así que el teclado sigue ahí. Sin nada escrito, se cierra.
    func sendWithReturn(staysOpen: Bool) {
        guard staysOpen, !dictation.isActive, !said.isEmpty else { return send() }
        onSend(said)
    }

    private func deliver() {
        close()
        guard !said.isEmpty else { return }
        onSend(said)
    }

    /// El teclado se cierra al tocar, no un instante después: si no, iOS lo vuelve a abrir al cerrar la hoja.
    func close() {
        isWriting = false
        dictation.input?.leave()
    }

    /// Otra pregunta, u otra página.
    func clear() {
        close()
        empty()
    }

    /// Lo que había ya se anotó: el campo queda listo para otra cosa, con el teclado como estaba.
    func empty() {
        dictation.cancel()
        dictation.dismissMessage()
        dictation.input?.clear()
        text = ""
    }
}

/// Un campo donde se habla primero. Se ve igual que la barra de todas las pestañas; el teclado sale solo si la persona toca el texto.
struct SayField: View {
    @ObservedObject private var saying: Saying
    @ObservedObject private var dictation: FieldDictation
    private let placeholder: String
    private let identifier: String
    private let label: String
    /// Qué dice la tecla que manda. `nil`: esa tecla baja de línea, para lo que puede ser largo.
    private let returnKey: UIReturnKeyType?
    private let staysOpen: Bool
    @State private var height: CGFloat = 40
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    init(_ saying: Saying, placeholder: String, label: String, identifier: String, returnKey: UIReturnKeyType? = nil, staysOpen: Bool = false) {
        (self.saying, dictation) = (saying, saying.dictation)
        (self.placeholder, self.label, self.identifier) = (placeholder, label, identifier)
        (self.returnKey, self.staysOpen) = (returnKey, staysOpen)
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if DictationRow.isNeeded(dictation) { DictationRow(dictation).transition(.opacity) }
            layout {
                HilanteTextInput(text: saying.text, focused: saying.isWriting,
                                 onTextChange: {
                                     dictation.dismissMessage()
                                     saying.text = $0
                                 },
                                 onFocusChange: { saying.isWriting = $0 },
                                 height: $height, placeholder: dictation.isActive ? "Te escucho…" : placeholder, identifier: identifier,
                                 accessibilityLabel: dictation.isActive ? "Lo que vas dictando" : label, dictation: dictation,
                                 onReturn: returnKey == nil ? nil : { saying.sendWithReturn(staysOpen: staysOpen) }, returnKey: returnKey ?? .default)
                    .transaction { $0.animation = nil }
                    .frame(height: height, alignment: .top)
                    .geometryGroup()
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity)
                DictationButton(dictation: dictation, identifier: "\(identifier).voice") { saying.listen() }
                    .disabled(dictation.phase == .finishing)
            }
        }
        .clipped()
        .focusSurface(radius: 26, padding: 8)
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(saying.isWriting || dictation.isActive ? Theme.Colors.focusAccent.opacity(0.7) : .clear, lineWidth: 1)
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.26), value: DictationRow.isNeeded(dictation))
        .onDisappear { dictation.leave(.leftScreen) }
        .onChange(of: scenePhase) { _, phase in if phase == .background { dictation.leave(.background) } }
    }
}
