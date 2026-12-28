import SwiftUI

/// La investigación completa de un encargo: la respuesta, cada parte y las páginas de donde salió.
struct ResearchView: View {
    let errand: Errand
    let report: Errand.Report
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHere = false

    private var pages: [WebSource] { (report.sources ?? []).filter { $0.link != nil } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    opening.modifier(Arriving(index: 0, isHere: isHere || reduceMotion))
                    ForEach(Array(report.sections.enumerated()), id: \.offset) { index, section in
                        VStack(alignment: .leading, spacing: 0) {
                            FocusDivider()
                            part(section)
                        }
                        .modifier(Arriving(index: index + 1, isHere: isHere || reduceMotion))
                    }
                    if !pages.isEmpty { origins.modifier(Arriving(index: report.sections.count + 1, isHere: isHere || reduceMotion)) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.bottom, 28)
            }
            .modifier(ReadableTitleBar())
            .background(Theme.Colors.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }.accessibilityIdentifier("research.close")
                }
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: Errands.written(errand).ownClock) { Label("Compartir", systemImage: "square.and.arrow.up") }
                        .accessibilityIdentifier("research.share")
                }
            }
        }
        .onAppear { isHere = true }
    }

    private var opening: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(errand.title).font(.title.weight(.semibold)).tracking(-0.5).foregroundStyle(Theme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("research.title")
            if !errand.summary.isEmpty { HilanteText(content: errand.summary.ownClock) }
        }
        .padding(.top, 8)
        .padding(.bottom, 22)
    }

    private func part(_ section: Errand.Report.Section) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(section.title).focusSectionTitle()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("research.section")
            HilanteText(content: section.text.ownClock)
        }
        .padding(.vertical, 22)
    }

    private var origins: some View {
        VStack(alignment: .leading, spacing: 0) {
            FocusDivider()
            Text("De dónde salió").focusSectionTitle()
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 22).padding(.bottom, 4)
            ForEach(pages, id: \.url) { page in
                if page != pages.first { FocusDivider() }
                WebSourceLink(source: page)
            }
            Text("Lo escribí con lo que dicen estas páginas. Confirma precios y requisitos antes de decidir.")
                .font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 14)
        }
    }

    /// Cada parte llega apenas después de la anterior.
    private struct Arriving: ViewModifier {
        let index: Int
        let isHere: Bool

        func body(content: Content) -> some View {
            content.opacity(isHere ? 1 : 0).offset(y: isHere ? 0 : 12)
                .animation(.easeOut(duration: 0.4).delay(0.08 + Double(min(index, 6)) * 0.06), value: isHere)
        }
    }
}
