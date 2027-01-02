import PhotosUI
import SwiftUI

/// De dónde sale la foto. `ask`: se pidió desde otra pantalla, y aquí se elige entre la cámara y las que ya tiene.
enum PhotoSource { case camera, library, ask }

/// El botón de la cámara junto al micrófono: una invitación, un horario, la tabla de turnos o un calendario de pruebas pasa a la
/// agenda sin escribirlo.
struct PhotoButton: View {
    let identifier: String
    @Binding var source: PhotoSource?

    var body: some View {
        Menu {
            if PhotoReading.hasCamera { Button { source = .camera } label: { Label("Tomar una foto", systemImage: "camera") } }
            Button { source = .library } label: { Label("Elegir una foto", systemImage: "photo.on.rectangle") }
        } label: {
            Image(systemName: "camera").font(.system(size: 19, weight: .medium))
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Agendar desde una foto")
        .accessibilityHint("Focus lee la foto en tu iPhone y te propone los eventos que encuentre")
        .accessibilityIdentifier(identifier)
    }
}

extension View {
    /// Elegir o tomar la foto, leerla y enviar lo que dice. Va en la barra entera y no en el botón, que se esconde cuando hay algo escrito.
    func readsPhotos(_ source: Binding<PhotoSource?>, send: @escaping (String) -> Void) -> some View {
        modifier(PhotoReading(source: source, send: send))
    }
}

private struct PhotoReading: ViewModifier {
    static var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    @Binding var source: PhotoSource?
    /// El mensaje listo para enviar.
    let send: (String) -> Void
    @State private var asks = false
    @State private var showCamera = false
    @State private var showLibrary = false
    @State private var picked: PhotosPickerItem?
    @State private var photo: CapturedPhoto?
    /// Se envía con la hoja ya cerrada: encima de ella no se puede pedir el permiso de la IA.
    @State private var ready: String?

    func body(content: Content) -> some View {
        content
            .onChange(of: source) { _, value in
                guard let value else { return }
                source = nil
                UIApplication.closeKeyboard()
                switch value {
                case .camera: showCamera = true
                case .library: choose()
                case .ask: if Self.hasCamera { asks = true } else { choose() }
                }
            }
            .confirmationDialog("Agendar desde una foto", isPresented: $asks, titleVisibility: .visible) {
                Button("Tomar una foto") { showCamera = true }
                Button("Elegir una foto", action: choose)
            }
            .photosPicker(isPresented: $showLibrary, selection: $picked, matching: .images)
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                photo = CapturedPhoto { try? await item.loadTransferable(type: Data.self) }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraView { data in
                    showCamera = false
                    if let data { photo = CapturedPhoto { data } }
                }
                .ignoresSafeArea()
            }
            .sheet(item: $photo, onDismiss: {
                guard let message = ready else { return }
                ready = nil
                send(message)
            }) { photo in
                PhotoCaptureView(photo: photo) { ready = $0 }
            }
    }

    private func choose() {
        #if DEBUG
        if CommandLine.arguments.contains(where: { $0.hasPrefix("--photo-preview") }) {
            photo = CapturedPhoto { PhotoReader.sample() }
            return
        }
        #endif
        showLibrary = true
    }
}

struct CapturedPhoto: Identifiable {
    let id = UUID()
    let load: () async -> Data?
}

/// Lo que Focus leyó en la foto, antes de enviarlo.
struct PhotoCaptureView: View {
    let photo: CapturedPhoto
    let onSend: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var image: CGImage?
    @State private var step = Step.reading
    @State private var note = ""
    @State private var showsAll = false
    /// «Leyendo la foto…» se va antes de que llegue lo leído: la lista los desvanecía a la vez, uno encima del otro.
    @State private var isTurning = false

    private enum Step: Equatable { case reading, read(String), empty }

    var body: some View {
        NavigationStack {
            FocusForm {
                if let image {
                    Section {
                        Image(decorative: image, scale: 1).resizable().scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 170)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityHidden(true)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
                switch step {
                case .reading:
                    Section {
                        HStack(spacing: 12) {
                            HilanteLivingMark(phase: .processing, size: 36)
                            Text("Leyendo la foto…").foregroundStyle(Theme.Colors.textSecondary)
                        }
                        .fadesAway(isTurning)
                        .accessibilityElement(children: .combine)
                    }
                case .read(let text):
                    Section {
                        // Con letra grande el ejemplo no cabe en su renglón.
                        TextField(dynamicTypeSize < .xxxLarge ? "Opcional: «los turnos de Ana»" : "Opcional", text: $note, axis: .vertical)
                            .lineLimit(1...4)
                            .fadesAway(isTurning)
                            .accessibilityIdentifier("photo.note")
                    } header: { Text("¿Algo que deba saber?").fadesAway(isTurning) }
                    Section {
                        Text(text).font(.subheadline).foregroundStyle(Theme.Colors.textPrimary)
                            .lineLimit(showsAll ? nil : 6).textSelection(.enabled)
                            .fadesAway(isTurning)
                            .accessibilityIdentifier("photo.text")
                        if !showsAll, text.count > 220 || text.filter({ $0 == "\n" }).count >= 6 {
                            Button("Ver todo") { showsAll = true }
                        }
                    } header: { Text("Lo que leí") } footer: {
                        Text("La foto se lee en este iPhone: no se guarda ni se envía. A la IA va solo este texto, y revisas los eventos antes de guardarlos.")
                    }
                case .empty:
                    Section {
                        Text("No encontré texto en esta foto. Prueba con más luz, más cerca y de frente.")
                            .foregroundStyle(Theme.Colors.textPrimary)
                            .fadesAway(isTurning)
                            .accessibilityIdentifier("photo.empty")
                    }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if case .read(let text) = step {
                    Button("Buscar eventos") {
                        onSend(PhotoNote.message(text: text, note: String(note.prefix(400))))
                        dismiss()
                    }
                    .buttonStyle(FocusPrimaryButtonStyle())
                    .accessibilityIdentifier("photo.send")
                    .padding(.horizontal, 20).padding(.vertical, 12)
                    .focusBottomFade()
                }
            }
            .navigationTitle("Desde una foto")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.accessibilityIdentifier("photo.cancel")
                }
            }
        }
        .tint(Theme.Colors.focusAccent)
        .task { await read() }
    }

    private func read() async {
        guard step == .reading else { return }
        guard let data = await photo.load(), let found = PhotoReader.image(from: data) else { step = .empty; return }
        image = found
        let text = (try? await PhotoReader.read(found)) ?? ""
        withAnimation(.easeOut(duration: 0.12)) { isTurning = true }
        try? await Task.sleep(for: .milliseconds(120))
        guard !Task.isCancelled else { return }
        step = text.isEmpty ? .empty : .read(text)
        withAnimation(.easeOut(duration: 0.24)) { isTurning = false }
        UIAccessibility.post(notification: .announcement, argument: text.isEmpty ? "No encontré texto en la foto" : "Foto leída")
    }
}

/// La cámara del iPhone, para una sola foto que no pasa por la galería.
private struct CameraView: UIViewControllerRepresentable {
    let done: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (Data?) -> Void
        init(done: @escaping (Data?) -> Void) { self.done = done }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}

/// Un mensaje que salió de una foto: lo que pidió y un resumen de lo que decía.
struct PhotoBubble: View {
    let note: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !note.isEmpty { Text(note).font(.body).foregroundStyle(Theme.Colors.textPrimary) }
            Label("Foto", systemImage: "camera").font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textSecondary)
            Text(text).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary).lineLimit(4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tú: \(note.isEmpty ? "" : note + ". ")Una foto que dice: \(text)")
    }
}
