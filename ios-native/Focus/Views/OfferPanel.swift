import SwiftUI

/// Qué hace un toque sobre una línea: la abre y la cierra ahí mismo, o lleva a otra página.
struct Fold {
    var isOpen = false
    var leadsElsewhere = false
    let tap: () -> Void
}

/// Algo que Focus ofrece o cuenta: su dibujo, qué es y, debajo, qué se puede hacer con eso. En Hoy parte cerrada, en una línea que
/// se lee de un vistazo, y un toque la abre ahí mismo. Sin `fold` está siempre abierta.
struct OfferPanel<Mark: View, Content: View>: View {
    let title: String
    let detail: String?
    var detailColor = Theme.Colors.textSecondary
    /// A la derecha del nombre: la hora, o cuántas van.
    var aside: String?
    let identifier: String
    var fold: Fold?
    /// Falso dentro de otra tarjeta, que ya trae el fondo y el margen.
    var isFramed = true
    @ViewBuilder let mark: () -> Mark
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var typeSize

    private var isOpen: Bool { fold?.isOpen ?? true }
    private var margin: CGFloat { isFramed ? 14 : 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let fold {
                // El margen va dentro del botón: se toca la línea entera, no solo sus letras.
                Button(action: fold.tap) { heading.padding(14).contentShape(Rectangle()) }
                    .buttonStyle(.focusPress)
                    .accessibilityValue(fold.leadsElsewhere ? "" : isOpen ? "Abierto" : "Cerrado")
                    .accessibilityIdentifier("\(identifier).line")
            } else {
                heading.padding(margin)
            }
            if isOpen {
                content().padding(.horizontal, margin).padding(.bottom, isFramed ? 6 : 0)
                    .transition(.page())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { if isFramed { FocusPanel() } }
        // La fila toma su alto final de una vez y la tarjeta llega de a poco: lo de adentro se veía abajo, fuera de ella.
        .clipShape(RoundedRectangle(cornerRadius: isFramed ? FocusPanel.radius : 0, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 12) {
            mark().font(.title3).foregroundStyle(Theme.Colors.focusAccent).iconColumn(28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                // Con la letra muy grande, lo de la derecha va debajo: al lado partía el nombre.
                let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                row {
                    TurningText(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        .lineLimit(isOpen ? nil : preview)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let aside {
                        TurningText(aside).font(.caption.monospacedDigit()).foregroundStyle(Theme.Colors.textSecondary).fixedSize()
                    }
                }
                if let detail {
                    TurningText(detail).font(.subheadline).foregroundStyle(detailColor).lineSpacing(1)
                        .lineLimit(isOpen ? nil : preview)
                        .transition(.page())
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Con una sola línea, el nombre queda a la altura del dibujo.
            .padding(.top, 2)
            if let fold {
                Image(systemName: fold.leadsElsewhere ? "chevron.right" : "chevron.down")
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.Colors.textTertiary)
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .padding(.top, 6)
                    .leavesRoomForWords()
                    .accessibilityHidden(true)
            }
        }
    }

    /// Cerrada se lee el comienzo. Con la letra muy grande caben pocas palabras en cada renglón.
    private var preview: Int { typeSize.isAccessibilitySize ? 4 : 2 }
}

/// Lo que va dentro de `OfferPanel` empezando donde empieza el nombre, y no debajo del dibujo.
struct OfferColumn<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Color.clear.frame(height: 0).iconColumn(28)
            VStack(alignment: .leading, spacing: 0, content: content)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Las dos salidas de una de esas tarjetas: lo que ofrece y «ahora no».
struct OfferActions: View {
    struct Choice {
        let title: String
        let identifier: String
        var hint: String?
        let act: () -> Void
    }

    let main: Choice
    let other: Choice
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Con la letra muy grande van una debajo de la otra.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 18))
        layout {
            button(main).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.Colors.focusAccent)
            button(other).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
        }
        .buttonStyle(.borderless)
    }

    private func button(_ choice: Choice) -> some View {
        Button(action: choice.act) { Text(choice.title).multilineTextAlignment(.leading).focusTapTarget() }
            .accessibilityHint(choice.hint ?? "")
            .accessibilityIdentifier(choice.identifier)
    }
}
