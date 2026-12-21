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
