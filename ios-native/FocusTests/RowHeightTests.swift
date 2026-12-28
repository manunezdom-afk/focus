import SwiftUI
import XCTest
@testable import Focus

/// Una tarjeta mide lo que ocupa. iOS le devuelve a la lista un píxel más de ancho cuando un texto de varios renglones cae
/// justo, y la lista vuelve a medir con ese ancho: lo que iba en el límite cambiaba de renglón, y a la tarjeta le sobraba aire.
@MainActor
final class RowHeightTests: XCTestCase {
    private final class Frames {
        var card = CGRect.zero, mark = CGRect.zero, last = CGRect.zero
    }

    func testAnOpenCardFitsItsListAndItsContentInEveryIPhone() async throws {
        let text = "Para el fútbol de hoy, prueben un 3-1: uno atrás, dos abiertos y uno arriba. Después de pasar, muévanse para ocupar otro espacio."
        for size in [UIContentSizeCategory.large, .extraLarge, .extraExtraExtraLarge, .accessibilityLarge] {
            for width: CGFloat in [320, 375, 390, 393, 402, 414, 420, 428, 430, 440] {
                let frames = Frames()
                try await draw(width, size) {
                    List {
                        OfferPanel(title: "Focus te escribió", detail: text, aside: "4:43 p. m.", identifier: "prueba", fold: Fold(isOpen: true) {}) {
                            FocusMark(size: 26).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.mark = $0 }
                        } content: {
                            OfferColumn {
                                ChipFlow(spacing: 8) {
                                    ForEach(NoteOpinion.Reason.allCases) { reason in
                                        Text(reason.label).font(.footnote.weight(.medium)).padding(.horizontal, 14).frame(minHeight: 38)
                                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if reason == NoteOpinion.Reason.allCases.last { frames.last = $0 } }
                                    }
                                }
                            }
                        }
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames.card = $0 }
                        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                    }
                    .listStyle(.plain)
                }
                let name = "\(Int(width)) puntos, \(size.rawValue.replacingOccurrences(of: "UICTContentSizeCategory", with: ""))"
                XCTAssertGreaterThan(frames.last.height, 0, "No se dibujó: \(name)")
                XCTAssertEqual(frames.card.minX, 20, accuracy: 0.1, "Pareja con las demás: \(name)")
                XCTAssertEqual(frames.card.width, width - 40, accuracy: 0.1, "Del ancho que le da la lista: \(name)")
                if frames.mark.height > 0 { XCTAssertEqual(frames.mark.minY - frames.card.minY, 14, accuracy: 1, "Le sobra arriba: \(name)") }
                XCTAssertEqual(frames.card.maxY - frames.last.maxY, 6, accuracy: 1, "Le sobra o le falta abajo: \(name)")
            }
        }
    }

    private func draw<Screen: View>(_ width: CGFloat, _ size: UIContentSizeCategory, @ViewBuilder _ screen: () -> Screen) async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.traitOverrides.preferredContentSizeCategory = size
        window.frame = CGRect(x: 0, y: 0, width: width, height: 1600)
        window.rootViewController = UIHostingController(rootView: screen())
        window.isHidden = false
        for _ in 0..<5 { try? await Task.sleep(for: .milliseconds(50)) }
        window.isHidden = true
        window.rootViewController = nil
    }
}
