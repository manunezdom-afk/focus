#if FOCUS_PLUS
import StoreKit
#endif
import SwiftUI

/// Focus Plus: qué trae de más, cuánto cuesta y cómo se deja. Está en Ajustes, y se abre también cuando de verdad se acabaron los mensajes o
/// los encargos. Solo existe para quien puede tenerlo o ya lo tiene (`PlusStore.isShown`): a los demás no se les nombra.
struct PlusView: View {
    @ObservedObject private var plus = PlusStore.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Abierta encima de algo: al tenerlo, un botón para volver a eso.
    var onDone: (() -> Void)?
    @State private var choice = PlusOffer.Period.year
    @State private var isManaging = false

    private var change: Animation? { reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.86) }
    private var offer: PlusOffer? { plus.offers.first { $0.period == choice } ?? plus.offers.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let plan = plus.plan {
                    // A quien ya lo tiene, primero cómo lo tiene y hasta cuándo.
                    if plan.isActive { mine(plan).transition(.page()) }
                    PlusAmounts(plan: plan, compares: !plan.isActive)
                    if plan.onSale, let offer { buying(offer).transition(.page()) }
                }
            }
            .animation(change, value: plus.plan)
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 28)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .modifier(ReadableTitleBar())
        .background { FocusAmbientBackground() }
        .navigationTitle("Focus Plus")
        .navigationBarTitleDisplayMode(.inline)
        .task { plus.refresh(now: true) }
        #if FOCUS_PLUS
        .manageSubscriptionsSheet(isPresented: $isManaging)
        #endif
        // Pudo cancelarla o cambiarla recién.
        .onChange(of: isManaging) { _, isOpen in if !isOpen { plus.refresh(now: true) } }
        .onChange(of: plus.plan?.isActive == true) { _, isActive in
            guard isActive else { return }
            HapticManager.shared.success()
            UIAccessibility.post(notification: .announcement, argument: "Ya tienes Focus Plus")
        }
        .alert(plus.news?.title ?? "", isPresented: Binding(get: { plus.news != nil }, set: { if !$0 { plus.news = nil } }), presenting: plus.news) { news in
            if news == .elsewhere {
                Button("Usarla aquí") { Task { await plus.bringHere() } }
                Button("Dejarla allá", role: .cancel) {}
            } else {
                Button("Entendido", role: .cancel) {}
            }
        } message: { Text($0.detail) }
    }

    // MARK: Ya lo tiene

    private func mine(_ plan: PlusPlan) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                FocusOrbits(size: 46, spread: 38).accessibilityHidden(true).leavesRoomForWords()
                VStack(alignment: .leading, spacing: 3) {
                    Text("Tienes Focus Plus").font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("plus.active")
                    Text(plan.standing(plus.renewal)).font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                        .accessibilityIdentifier("plus.standing")
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if plan.source == .store {
                Button { isManaging = true } label: { Text("Cambiar o cancelar").focusQuietPill(wide: true, minHeight: 50) }
                    .font(.subheadline.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                    .buttonStyle(.focusPress)
                    .accessibilityIdentifier("plus.manage")
            }
            if let onDone {
                Button("Listo", action: onDone).buttonStyle(FocusPrimaryButtonStyle()).accessibilityIdentifier("plus.done")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
    }

    // MARK: Comprarlo

    private func buying(_ offer: PlusOffer) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(spacing: 0) {
                ForEach(plus.offers) { each in
                    if each != plus.offers.first { FocusDivider.row(54) }
                    option(each, isOn: each == offer)
                }
            }
            .focusPanel()
            VStack(alignment: .leading, spacing: 12) {
                Button { Task { await plus.buy(offer) } } label: { Text(plus.work == .buying ? "Un momento…" : offer.action) }
                    .buttonStyle(FocusPrimaryButtonStyle())
                    .disabled(plus.work != nil)
                    .accessibilityIdentifier("plus.buy")
                Turning(offer.terms) {
                    Text(offer.terms).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("plus.terms")
                }
            }
            links
        }
    }

    /// Lo que se cobra es lo que más se ve; lo que sale al mes, debajo y más chico.
    private func option(_ offer: PlusOffer, isOn: Bool) -> some View {
        Button {
            HapticManager.shared.tick()
            withAnimation(change) { choice = offer.period }
        } label: {
            HStack(spacing: 14) {
                ChoiceMark(isOn: isOn).iconColumn()
                BesideOrAbove {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(offer.period.name).font(.body.weight(.medium)).foregroundStyle(Theme.Colors.textPrimary)
                        if let detail = offer.detail { Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Text(offer.price).font(.title3.weight(.semibold).monospacedDigit()).foregroundStyle(isOn ? Theme.Colors.focusAccent : Theme.Colors.textPrimary)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.focusPress)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("plus.\(offer.period.rawValue)")
    }

    private var links: some View {
        ChipFlow(spacing: 8) {
            Button { Task { await plus.restore() } } label: { Text(plus.work == .restoring ? "Buscando…" : "Restaurar").deskPill() }
                .disabled(plus.work != nil)
                .accessibilityIdentifier("plus.restore")
            Link(destination: URL(string: "https://www.usefocus.me/terminos")!) { Text("Términos").deskPill() }.accessibilityIdentifier("plus.conditions")
            Link(destination: URL(string: "https://www.usefocus.me/privacidad")!) { Text("Privacidad").deskPill() }.accessibilityIdentifier("plus.privacy")
        }
        .buttonStyle(.plain)
        .tapsOnly()
    }
}

/// Encima de la conversación o de los encargos, donde hizo falta.
struct PlusSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlusView { dismiss() }
                .toolbar { ToolbarItem(placement: .topBarLeading) { CloseButton("plus.close") { dismiss() } } }
        }
    }
}

// MARK: - Cuánto trae

/// Un punto por cada mensaje del día y por cada encargo del mes: los azules son gratis, los lavanda los suma Plus. Son los colores de las dos
/// órbitas de Focus. Se pasa de uno al otro con un toque.
private struct PlusAmounts: View {
    let plan: PlusPlan
    /// Con «Gratis» y «Focus Plus» para ir de uno al otro. Quien ya lo tiene ve solo lo suyo.
    let compares: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPlus = false
    @State private var wasTouched = false

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if compares {
                HStack(alignment: .center, spacing: 14) {
                    FocusOrbits(size: 46, spread: isPlus ? 38 : 8).accessibilityHidden(true).leavesRoomForWords()
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Conversa más con \(AssistantBrand.displayName)").font(.title3.weight(.semibold)).foregroundStyle(Theme.Colors.textPrimary)
                            .accessibilityAddTraits(.isHeader)
                        Text("Tu agenda, tus tareas, tus avisos y las ayudas son gratis siempre.").font(.subheadline).foregroundStyle(Theme.Colors.textSecondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    SceneChoice(name: "Gratis", isOn: !isPlus) { pick(false) }.accessibilityIdentifier("plus.free")
                    SceneChoice(name: "Focus Plus", isOn: isPlus) { pick(true) }.accessibilityIdentifier("plus.paid")
                }
            }
            amount(plan.free.messages, plan.paid.messages, "mensajes al día", "Para pedirme, preguntarme o contarme algo", id: "plus.messages")
            FocusDivider()
            amount(plan.free.errands, plan.paid.errands, "encargos al mes", "Lo averiguo en internet y te aviso", id: "plus.errands")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusPanel()
        // Parte en lo de siempre y muestra solo lo que cambia, salvo que la persona ya esté comparando.
        .task(id: compares) {
            guard !isPlus else { return }
            try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.7))
            guard !Task.isCancelled, !wasTouched else { return }
            turn(true)
        }
    }

    private func pick(_ plus: Bool) {
        wasTouched = true
        HapticManager.shared.tick()
        turn(plus)
    }

    private func turn(_ plus: Bool) { withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.78)) { isPlus = plus } }

    private func amount(_ free: Int, _ paid: Int, _ name: String, _ detail: String, id: String) -> some View {
        let count = isPlus ? paid : free
        return VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(count)").font(.system(.title, design: .rounded).weight(.semibold).monospacedDigit())
                        .contentTransition(reduceMotion ? .identity : .numericText(value: Double(count)))
                    Text(name).font(.headline)
                }
                .foregroundStyle(Theme.Colors.textPrimary)
                Text(detail).font(.footnote).foregroundStyle(Theme.Colors.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            PlusDots(free: free, paid: paid, isPlus: isPlus)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) \(name). \(detail)")
        .accessibilityIdentifier(id)
    }
}

private struct PlusDots: View {
    let free: Int, paid: Int, isPlus: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let columns = 10

    var body: some View {
        VStack(spacing: 9) {
            ForEach(0..<(paid + Self.columns - 1) / Self.columns, id: \.self) { row in
                HStack(spacing: 0) {
                    ForEach(0..<Self.columns, id: \.self) { column in
                        if column > 0 { Spacer(minLength: 0) }
                        dot(row * Self.columns + column)
                    }
                }
            }
        }
        .frame(maxWidth: 340)
    }

    /// Se encienden en fila, uno tras otro, y se apagan más rápido.
    private func dot(_ index: Int) -> some View {
        let isOn = index < free || isPlus, color = index < free ? Theme.Colors.focusAccent : Theme.Colors.novaAccent
        return Circle().fill(isOn ? color : Theme.Colors.textTertiary.opacity(0.28))
            .frame(width: 9, height: 9)
            .scaleEffect(isOn ? 1 : 0.62)
            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.62).delay(isPlus ? Double(index - free) * 0.014 : Double(paid - index) * 0.004), value: isPlus)
            .opacity(index < paid ? 1 : 0)
    }
}

// MARK: - Lo que hay que contarle

extension PlusStore.News {
    var title: String {
        switch self {
        case .waiting: return "Falta que la aprueben"
        case .activating: return "Tu compra está hecha"
        case .elsewhere: return "Está en otra cuenta de Focus"
        case .nothing: return "No encontré una suscripción"
        case .offline: return "Sin conexión"
        case .notAllowed: return "Este iPhone no permite compras"
        case .failed: return "No se completó la compra"
        }
    }

    var detail: String {
        switch self {
        case .waiting: return "Apenas Apple la confirme, Focus Plus se activa solo."
        case .activating: return "No pude activarla por la conexión. Se activa sola en cuanto vuelva."
        case .elsewhere: return "Una suscripción sirve para una sola cuenta de Focus. Si la usas aquí, la otra cuenta queda en la versión gratis."
        case .nothing: return "Busqué en la cuenta de Apple de este iPhone. Si la compraste con otra, entra con esa y toca otra vez «Restaurar»."
        case .offline: return "No pude hablar con el App Store. Inténtalo otra vez en un momento."
        case .notAllowed: return "Puedes cambiarlo en Ajustes del iPhone, en Tiempo en pantalla."
        case .failed: return "El App Store no la terminó. Inténtalo otra vez en un momento."
        }
    }
}
