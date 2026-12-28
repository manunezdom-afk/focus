import SwiftUI
import XCTest
@testable import Focus

/// Ningún texto se corta. Cada pantalla se dibuja con nombres largos, en tres anchos de iPhone y tres tamaños de letra, y es iOS
/// el que dice si un texto no cupo entero. A simple vista no se notaba: pasaba solo en un iPhone angosto, o solo con letra grande.
@MainActor
final class TextFitsTests: XCTestCase {
    /// Con `TEST_RUNNER_FOCUS_EVERY_WIDTH=1` antes de `xcodebuild`, todos los anchos de iPhone y todas las letras: cerca de un
    /// minuto por pantalla. Sirve antes de repartir una build que cambia una tarjeta o una fila.
    private static let everyWidth = ProcessInfo.processInfo.environment["FOCUS_EVERY_WIDTH"] != nil
    /// El iPhone SE con la pantalla ampliada, el SE y los mini, y el más común.
    private static let widths: [CGFloat] = everyWidth ? [320, 340, 360, 375, 390, 393, 402, 414, 420, 428, 430, 440] : [320, 375, 402]
    private static let sizes: [UIContentSizeCategory] = everyWidth
        ? [.extraSmall, .small, .medium, .large, .extraLarge, .extraExtraLarge, .extraExtraExtraLarge, .accessibilityMedium,
           .accessibilityLarge, .accessibilityExtraLarge, .accessibilityExtraExtraLarge, .accessibilityExtraExtraExtraLarge]
        : [.large, .extraExtraExtraLarge, .accessibilityExtraLarge]
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("TextFits-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
        NovaResponder.testReferenceDate = Calendar.current.startOfDay(for: Date()).addingTimeInterval(10 * 3600)
    }

    override func tearDown() async throws {
        NovaResponder.testReferenceDate = nil
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    /// Si iOS dejara de avisar, las demás pruebas pasarían sin mirar nada.
    func testACutTextIsNoticed() async throws {
        // Larga: con la letra más chica y el iPhone más ancho, una más corta cabe entera.
        let long = "Reunión de apoderados del colegio en la sala grande del segundo piso, con la profesora de Leo"
        let cut = try await cuts("Ejemplo") { List { Text(long).lineLimit(1) } }
        XCTAssertEqual(cut.count, Self.widths.count * Self.sizes.count)
        XCTAssertTrue(cut.first?.contains(long) == true, "Tiene que decir cuál: \(cut.first ?? "nada")")
        let whole = try await cuts("Ejemplo") { List { Text(long) } }
        XCTAssertEqual(whole, [])
    }

    func testTodayAndTasksReadWhole() async throws {
        let store = crowdedDay()
        try await assertWhole("Hoy", store) { MiDiaView() }
        try await assertWhole("Tareas", store) { TareasView() }
    }

    func testAgendaReadsWhole() async throws {
        let store = crowdedDay()
        try await assertWhole("Agenda", store) { CalendarioView() }
        try await assertWhole("Agenda, Libre", store) { ScrollView { FreeTimeView(onPick: { _ in }, onCover: { _ in }).padding(.horizontal, 20) } }
    }

    func testFocusReadsWhole() async throws {
        let store = crowdedDay()
        try await assertWhole("Focus", store) { NovaView() }
        try await assertWhole("Encargos", store) { NavigationStack { ErrandsPage(onAsk: { _ in }) } }
        try await assertWhole("Nuevo encargo", store) { ErrandSheet(draft: ErrandDraft()) { _ in } }
        try await assertWhole("Se me atrasó todo", store) { LateDayView(start: LateDayStart()) }
        try await assertWhole("Sesión de foco", store) { SessionSheet(draft: SessionDraft()) }
        try await assertWhole("Vacaciones, pruebas o calma", store) { NavigationStack { ModeView(start: nil, onTell: { _ in }) } }
    }

    /// Lo que lleva cada página de la pestaña Focus, con encargos y mensajes largos.
    func testWhatFocusBringsReadsWhole() async throws {
        let store = crowdedDay(), now = NovaResponder.referenceNow
        var gift = Errand(request: "Un regalo", title: "Un regalo para el cumpleaños de Valentina, que no pase de $20.000", createdAt: now.addingTimeInterval(-900))
        (gift.outcome, gift.summary, gift.answeredAt) = (.found, "Tres ideas para alguien que disfruta el café, todas bajo tu tope y con envío a La Serena.", now)
        gift.options = [Errand.Option(title: "Cafetera italiana de acero para seis tazas, con filtro de repuesto", detail: "Sirve en cualquier cocina y no usa cápsulas.",
                                      price: "$14.990", source: WebSource(title: "Tienda de café y accesorios del centro", url: "https://example.com/cafetera"))]
        let going = Errand(request: "El pasaporte", title: "Qué necesito para renovar el pasaporte antes de febrero", createdAt: now,
                           attempt: .init(id: UUID(), kind: .find, since: now))
        store.previewErrands([gift, going])
        store.previewDeskNote(DayNote(id: UUID(), at: now, text: "La selección femenina juega el sábado a las 18:00 en Rancagua. Las entradas ya están a la venta.", kind: "tema",
                                      source: WebSource(title: "Federación de Fútbol, calendario de partidos", url: "https://example.com/partidos")))
        try await assertWhole("Encargos con respuesta", store) { NavigationStack { ErrandsPage(onAsk: { _ in }) } }
        try await assertWhole("Te averigüé", store) { NavigationStack { FindingsPage(canAsk: true, onAsk: { _ in }) } }
    }

    /// El calendario donde queda lo de Focus, con uno de nombre largo.
    func testCopyingToACalendarReadsWhole() async throws {
        let store = crowdedDay()
        store.settings.showSystemCalendar = true
        store.previewShelves()
        defer { CalendarCopier.testShelf = nil }
        try await assertWhole("Calendario sin elegir", store) { AjustesView(start: .calendar) }
        store.copyEvents(to: ListShelf.targets.last)
        for _ in 0..<60 where store.calendarCopies.written.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(store.calendarCopies.written.isEmpty)
        try await assertWhole("Calendario elegido", store) { AjustesView(start: .calendar) }
        try await assertWhole("Conexiones, copiando", store) { AjustesView(start: .connections) }
    }

    func testCreatingAndEditingReadWhole() async throws {
        let store = crowdedDay()
        let task = try XCTUnwrap(store.tasks.first), event = try XCTUnwrap(store.events.first)
        try await assertWhole("Nueva tarea", store) { NuevaTareaSheet { _ in true } }
        try await assertWhole("Editar tarea", store) { NuevaTareaSheet(editing: task) { _ in true } }
        try await assertWhole("Nuevo evento", store) { NuevoEventoSheet(initialDate: NovaResponder.referenceNow) { _, _ in true } }
        try await assertWhole("Editar evento", store) { NuevoEventoSheet(editing: event, rule: nil) { _, _ in true } }
    }

    func testSettingsReadWhole() async throws {
        let store = crowdedDay()
        try await assertWhole("Ajustes", store) { AjustesView() }
        try await assertWhole("Entrar", store) { LoginView() }
        try await assertWhole("Que me conozcas mejor", store) { KnowMeView() }
        // Siri y el botón de acción no va: su botón es del iPhone y se mide distinto.
        for page in [SettingsPage.style, .writing, .about, .alerts, .connections, .birthdays, .places, .look, .privacy, .news] {
            try await assertWhole(page.title, store) { AjustesView(start: page) }
        }
    }

    // MARK: - Un día con nombres largos

    private func crowdedDay() -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.settings.notificationsEnabled = false
        store.events = []
        store.tasks = []
        let day = Calendar.current.startOfDay(for: NovaResponder.referenceNow)
        let plans: [(String, String, EventSection)] = [
            ("Reunión de apoderados del colegio en la sala grande", "Colegio de la calle principal, segundo piso", .reunion),
            ("Almuerzo con Ana, Diego y Valentina en Valparaíso", "Restaurante del cerro, frente al mirador", .personal),
            ("Clase de guitarra y después ensayo con la banda", "Sala de ensayo número tres", .estudio),
            ("Control con la dentista", "Clínica dental del centro, oficina 402", .personal),
        ]
        for (index, plan) in plans.enumerated() {
            let start = day.addingTimeInterval((10.5 + Double(index) * 2.25) * 3600)
            store.addEvent(FocusEvent(title: plan.0, startTime: start, endTime: start.addingTimeInterval(3600), section: plan.2,
                                      location: plan.1, reminderOffsets: index == 3 ? [60, 0] : nil))
        }
        store.addEvent(FocusEvent(title: "Llamar a la compañía de luz para preguntar por la cuenta", startTime: day.addingTimeInterval(8 * 3600),
                                  section: .personal, isReminder: true))
        for (title, days) in [("Comprar los materiales para el trabajo de historia de Leo", 0), ("Ordenar las fotos del viaje a La Serena con la familia", 0),
                              ("Renovar el pasaporte antes de que termine enero", 3), ("Escribirle a Paula por el cumpleaños de Tomás", 1)] {
            store.addTask(FocusTask(title: title, priority: days == 0 ? .alta : .media, dueDate: Calendar.current.date(byAdding: .day, value: days, to: day)))
        }
        return store
    }

    // MARK: - Medir

    @MainActor private final class Seen {
        var texts = 0
        var cut: [String] = []
    }

    private func assertWhole<Screen: View>(_ name: String, _ store: FocusDataStore, file: StaticString = #filePath, line: UInt = #line,
                                           @ViewBuilder _ screen: () -> Screen) async throws {
        let cut = try await cuts(name, store, screen)
        XCTAssertTrue(cut.isEmpty, "Textos cortados:\n" + cut.joined(separator: "\n"), file: file, line: line)
    }

    /// Lo que no cupo entero en esa pantalla, con el ancho y la letra. Cada medida abre la pantalla de nuevo: con solo cambiarle el
    /// ancho, el título de una ficha se queda con el lugar que tenía antes.
    private func cuts<Screen: View>(_ name: String, _ store: FocusDataStore? = nil, @ViewBuilder _ screen: () -> Screen) async throws -> [String] {
        guard #available(iOS 18.0, *) else { throw XCTSkip("Desde iOS 18 el iPhone dice si un texto quedó cortado") }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let store = store ?? FocusDataStore(restoreAccount: false, schedulesNotifications: false), auth = AuthStore()
        var found: [String] = []
        for size in Self.sizes {
            for width in Self.widths {
                let seen = Seen(), nav = NavigationCoordinator()
                let host = UIHostingController(rootView: screen()
                    .environmentObject(store).environmentObject(auth).environmentObject(nav).environmentObject(nav.bar).environmentObject(ToastManager())
                    .onPreferenceChange(Text.LayoutKey.self) { layouts in
                        MainActor.assumeIsolated {
                            seen.texts = layouts.count
                            seen.cut = layouts.filter { $0.layout.isTruncated }.map { Self.words($0.layout) }
                        }
                    })
                let window = UIWindow(windowScene: scene)
                window.traitOverrides.preferredContentSizeCategory = size
                // Tan alta que caben todas las filas: una lista no dibuja las que quedan fuera.
                window.frame = CGRect(x: 0, y: 0, width: width, height: 3000)
                window.rootViewController = host
                window.isHidden = false
                await settle(seen)
                XCTAssertGreaterThan(seen.texts, 0, "\(name) no se dibujó con \(Int(width)) puntos")
                found += seen.cut.map { "\(name), \(Int(width)) puntos, \(size.rawValue.replacingOccurrences(of: "UICTContentSizeCategory", with: "")): «\($0)»" }
                window.isHidden = true
                window.rootViewController = nil
            }
        }
        return found
    }

    /// Hasta que deja de cambiar: varias pantallas se completan un momento después de abrirse. A un texto cortado se le da más
    /// tiempo: en un Mac lento, la pantalla puede estar todavía a medio armar.
    private func settle(_ seen: Seen) async {
        var last = (texts: -1, cut: [String]()), still = 0
        for _ in 0..<80 where still < (seen.cut.isEmpty ? 4 : 20) {
            try? await Task.sleep(for: .milliseconds(50))
            still = seen.texts > 0 && seen.texts == last.texts && seen.cut == last.cut ? still + 1 : 0
            last = (seen.texts, seen.cut)
        }
    }

    /// iOS no entrega las palabras de lo que midió: se buscan adentro, solo para decir cuál fue.
    @available(iOS 18.0, *) private static func words(_ layout: Text.Layout) -> String {
        func find(_ value: Any, _ depth: Int) -> String? {
            if let text = value as? NSAttributedString { return text.string }
            if let line = value as? NSTextLineFragment { return line.attributedString.string }
            guard depth < 10 else { return nil }
            for child in Mirror(reflecting: value).children { if let text = find(child.value, depth + 1) { return text } }
            return nil
        }
        return find(layout, 0) ?? "un texto de \(layout.count) renglones"
    }
}
