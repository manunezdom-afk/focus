import SwiftUI
import WidgetKit

/// El botón para el Centro de control, la pantalla de bloqueo y el botón de acción.
@available(iOS 18.0, *)
struct TalkToFocusControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "me.usefocus.app.control.talk") {
            ControlWidgetButton(action: TalkToFocusIntent()) {
                Label("Hablar con Focus", systemImage: "mic")
            }
        }
        .displayName("Hablar con Focus")
        .description("Abre Focus y empieza a escuchar.")
    }
}
