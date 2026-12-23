import XCTest
import SwiftUI
@testable import Focus

/// Cada tipo de actividad lleva su propio color en Hoy y Agenda. Estas pruebas
/// cubren cómo se decide el tipo y la corrección de lo que ya estaba guardado.
@MainActor
final class ActivityTypeTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("ActivityType-" + UUID().uuidString)
        FocusLocalStore.useTestingDirectory(directory)
    }

    override func tearDown() async throws {
        FocusLocalStore.flush()
        try? FileManager.default.removeItem(at: directory)
    }

    private func store() -> FocusDataStore {
        let store = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        store.events = []
        store.tasks = []
        store.settings.notificationsEnabled = false
        return store
    }

    func testTitleDecidesTheKindOfActivity() {
        let expected: [(String, EventSection?)] = [
            ("Jugar fútbol con unos amigos", .entrenamiento),
            ("Futbol", .entrenamiento),
            ("Ir al gimnasio con mi hermano", .entrenamiento),
            ("Buscar a mi hermano", .personal),
            ("Desayunar con Pedro", .personal),
            ("Ver el partido con mi papá", .personal),
            ("Trabajar en la propuesta", .foco),
            ("Dormir", .descanso),
            ("Acostarme temprano", .descanso),
            ("Estudiar cálculo", .estudio),
            ("Reunión con Juan Pablo", .reunion),
            ("Ir al psicólogo", nil),
        ]
        for (title, section) in expected {
            XCTAssertEqual(NovaResponder.guessSection(for: title), section, title)
        }
    }

    func testEveryKindHasItsOwnColor() {
        let colors = EventSection.allCases.map { UIColor($0.color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .light)) }
        XCTAssertEqual(Set(colors).count, EventSection.allCases.count)
        let dark = EventSection.allCases.map { UIColor($0.color).resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)) }
        XCTAssertEqual(Set(dark).count, EventSection.allCases.count)
    }

    func testGenericServerIconLetsTheTitleDecide() {
        let store = store()
        XCTAssertNil(store.sectionFromIcon("event"), "El ícono genérico no significa reunión")
        XCTAssertEqual(store.sectionFromIcon("groups"), .reunion)
        XCTAssertEqual(store.sectionFromIcon("sports_soccer"), .entrenamiento)
        XCTAssertEqual(store.sectionFromIcon("menu_book"), .estudio)
    }

    func testRepairGivesSavedActivitiesTheirOwnKind() throws {
        let store = store()
        let day = Calendar.current.startOfDay(for: Date()).addingTimeInterval(86_400)
        func add(_ title: String, _ section: EventSection, hour: Double, reminder: Bool = false) -> UUID {
            let event = FocusEvent(title: title, startTime: day.addingTimeInterval(hour * 3600), section: section,
                                   isReminder: reminder ? true : nil)
            XCTAssertTrue(store.addEvent(event))
            return event.id
        }
        let football = add("Jugar fútbol con unos amigos", .reunion, hour: 20)
        let brother = add("Buscar a mi hermano", .reunion, hour: 17)
        let meeting = add("Reunión con Juan Pablo", .reunion, hour: 10)
        let therapy = add("Ir al psicólogo", .reunion, hour: 12)
        let sleep = add("Dormir", .personal, hour: 23)
        let breakfast = add("Desayunar con Pedro", .personal, hour: 8)
        let chosen = add("Fútbol", .descanso, hour: 15)
        let reminder = add("Llamar a mi hermano", .reunion, hour: 9, reminder: true)

        XCTAssertEqual(store.repairGenericEventSections(), 4)
        func section(_ id: UUID) -> EventSection? { store.events.first { $0.id == id }?.section }
        XCTAssertEqual(section(football), .entrenamiento)
        XCTAssertEqual(section(brother), .personal)
        XCTAssertEqual(section(meeting), .reunion)
        XCTAssertEqual(section(therapy), .personal)
        XCTAssertEqual(section(sleep), .descanso)
        XCTAssertEqual(section(breakfast), .personal)
        XCTAssertEqual(section(chosen), .descanso, "Un tipo específico ya elegido no se toca")
        XCTAssertEqual(section(reminder), .reunion, "Los recordatorios no cambian")
        XCTAssertNotEqual(UIColor(EventSection.entrenamiento.color), UIColor(EventSection.personal.color))

        XCTAssertEqual(store.repairGenericEventSections(), 0, "No queda nada por corregir")
        FocusLocalStore.flush()
        let relaunched = FocusDataStore(restoreAccount: false, schedulesNotifications: false)
        XCTAssertEqual(relaunched.events.first { $0.id == football }?.section, .entrenamiento)
    }

    func testCloudRowsWithoutAKnownKindUseTheTitle() throws {
        func row(_ title: String, section: String?, reminder: Bool = false) throws -> FocusEvent {
            var remote = RemoteFocusEvent(local: FocusEvent(title: title, startTime: Date(), section: .foco), userId: UUID())
            remote.section = section
            remote.isReminder = reminder
            return try XCTUnwrap(remote.toLocal())
        }
        XCTAssertEqual(try row("Jugar fútbol", section: "evening").section, .entrenamiento)
        XCTAssertEqual(try row("Ir al psicólogo", section: "focus").section, .personal)
        XCTAssertEqual(try row("Pagar la luz", section: nil, reminder: true).section, .reminder)
        XCTAssertEqual(try row("Fútbol", section: "estudio").section, .estudio, "Un tipo válido se respeta")
    }
}

/// El dibujo que acompaña a cada actividad sale de su nombre.
final class ActivityArtTests: XCTestCase {
    func testTheTitleDecidesTheDrawing() {
        let expected: [(String, ActivityArt?)] = [
            ("Reunión de equipo", .meeting), ("REUNION con clientes", .meeting), ("Reuniones 1:1", .meeting), ("Preparar la reunión", .meeting),
            ("Junta con amigos", .friends), ("Junta de vecinos", .meeting), ("Ver la final con amigos", .friends), ("Llamar a Pedro", .call), ("Videollamada con Ana", .video),
            ("Tengo fútbol a las 8", .football), ("futbol", .football), ("Partido", .football), ("Partido de tenis", .tennis),
            ("Partido de básquet", .basketball), ("Pádel", .tennis), ("Gym", .gym), ("Entrenamiento de fútbol", .football), ("Correr 5k", .run),
            ("Clase de yoga", .yoga), ("Clase de inglés", .language), ("Clase", .lesson), ("Examen de cálculo", .exam), ("Examen de sangre", .doctor),
            ("Ir a buscar a mi hermano", .pickup), ("Buscar a mi hermano al fútbol", .pickup), ("Cumpleaños de la abuela", .birthday),
            ("Hora al dentista", .dentist), ("Control médico", .doctor), ("Tomar la pastilla", .medicine), ("Llevar al perro al veterinario", .pet),
            ("Pagar la cuenta de la luz", .pay), ("Comprar pan", .shopping), ("Comprar regalo para mamá", .gift), ("Vuelo a Madrid", .flight),
            ("Almuerzo en la casa de mi tía", .meal), ("Café con Ana", .coffee), ("Sacar la basura", .trash), ("Taller mecánico", .repair),
            ("Funeral", .farewell), ("Despertarme", .wake), ("Siesta", .sleep),
            // Palabras que se parecen y no son: mejor sin dibujo que con uno equivocado.
            ("Cambio de hora", nil), ("Algo súper importante", nil), ("Salir con la Sofi", nil), ("Barrio Italia", nil), ("Mensaje a todos", nil), ("Ordenar ideas", nil), ("", nil),
        ]
        for (title, art) in expected { XCTAssertEqual(ActivityArt.recognize(title), art, title) }
    }

    func testWithoutAKnownWordTheKindDecides() {
        XCTAssertEqual(FocusEvent(title: "Algo raro", startTime: Date(), section: .reunion).art, .meeting)
        XCTAssertEqual(FocusEvent(title: "Algo raro", startTime: Date(), section: .personal).art, .personal)
        XCTAssertEqual(FocusEvent(title: "Algo raro", startTime: Date(), section: .personal, isReminder: true).art, .reminder)
        XCTAssertEqual(FocusEvent(title: "Tomar la pastilla", startTime: Date(), section: .reminder, isReminder: true).art, .medicine)
        XCTAssertEqual(FocusEvent(title: "Algo raro", startTime: Date(), section: .reunion, source: .apple).art, .calendar)
        XCTAssertEqual(FocusEvent(title: "Clase", startTime: Date(), section: .estudio, subtitle: "Yoga").art, .yoga)
        for section in EventSection.allCases { XCTAssertNotEqual(ActivityArt.of("Algo raro", kind: section.rawValue), .calendar, section.rawValue) }
    }

    /// La pantalla se redibuja muchas veces por minuto: el dibujo no se arma de nuevo cada vez.
    @MainActor func testRedrawingTheScreenKeepsTheDrawing() {
        let view = ActivityArtUIView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
        func show(_ art: ActivityArt) {
            view.show(art, tint: UIColor(art.color(or: .blue)))
            view.layoutIfNeeded()
        }
        show(.meeting)
        let before = view.subviews
        XCTAssertEqual(before.count, 3)
        show(.meeting)
        XCTAssertEqual(view.subviews, before)
        show(.football)
        XCTAssertEqual(view.subviews.count, 1)
        XCTAssertNotEqual(view.subviews, before)
    }

    /// El dueño los pidió quietos.
    @MainActor func testTheDrawingsStayStill() throws {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        window.isHidden = false
        defer { window.isHidden = true }
        for art in ActivityArt.allCases {
            let view = ActivityArtUIView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
            window.addSubview(view)
            view.show(art, tint: .systemBlue)
            view.layoutIfNeeded()
            func moving(_ layer: CALayer) -> Bool { layer.animationKeys()?.isEmpty == false || (layer.sublayers ?? []).contains(where: moving) }
            XCTAssertFalse(moving(view.layer), art.rawValue)
            view.removeFromSuperview()
        }
    }

    /// Un símbolo que el sistema no conoce deja un hueco, sin ningún error.
    @MainActor func testEveryDrawingShowsAllItsPieces() {
        for art in ActivityArt.allCases {
            XCTAssertNotNil(UIImage(systemName: art.symbol), art.symbol)
            let view = ActivityArtUIView(frame: CGRect(x: 0, y: 0, width: 60, height: 60))
            view.show(art, tint: .systemBlue)
            view.layoutIfNeeded()
            func images(_ view: UIView) -> [UIImageView] { view.subviews.flatMap { images($0) + ($0 is UIImageView ? [$0 as! UIImageView] : []) } }
            func pieces(_ view: UIView) -> Int { view.subviews.reduce(0) { $0 + ($1.subviews.isEmpty ? 1 : pieces($1)) } }
            XCTAssertGreaterThan(pieces(view), 0, art.rawValue)
            for image in images(view) { XCTAssertNotNil(image.image, "\(art.rawValue): falta un símbolo") }
        }
    }
}
