import Foundation
// `FOCUS_HEALTH` va junto con el permiso de HealthKit de la cuenta de Apple Developer (encendidos en la build 138). Sin esa
// condición, esta parte no se compila ni se muestra.
#if FOCUS_HEALTH
import HealthKit
#endif

/// Lee de Salud el sueño y los entrenamientos de las dos últimas semanas para armar `RestedDay` aquí mismo. Focus no
/// escribe nada en Salud, no guarda lo que lee y no lo manda a ninguna parte.
@MainActor
final class HealthReader: ObservableObject {
    typealias Found = (asleep: [DateInterval], workouts: [RecordedWorkout])

    /// De dónde sale lo leído. Las pruebas ponen lo suyo.
    struct Source {
        /// Muestra el permiso de Salud la primera vez. iOS no cuenta si dijo que no: solo se ve que no llega nada.
        var ask: () async throws -> Void = {}
        let read: (DateInterval) async throws -> Found
    }

    static let shared = HealthReader(.phone)
    static var isAvailable: Bool { shared.source != nil }

    /// Lo de hoy. `nil` mientras no se haya leído.
    @Published private(set) var rest: RestedDay?
    private var day: Date?
    private let source: Source?

    init(_ source: Source?) { self.source = source }

    func ask() async -> Bool {
        guard let source else { return false }
        return (try? await source.ask()) != nil
    }

    func refresh(now: Date = Date(), calendar: Calendar = .current) async {
        let today = calendar.startOfDay(for: now)
        if day != today { rest = nil }
        guard let source, let since = calendar.date(byAdding: .day, value: -15, to: today) else { return }
        guard let found = try? await source.read(DateInterval(start: since, end: max(now, since))) else { return }
        day = today
        rest = RestedDay.make(asleep: found.asleep, workouts: found.workouts, now: now, calendar: calendar)
    }

    func forget() { (rest, day) = (nil, nil) }
}

extension HealthReader.Source {
    @MainActor static var phone: Self? {
        #if DEBUG
        if let read = HilantePresentationFixture.health { return Self(read: read) }
        #endif
        #if FOCUS_HEALTH
        if HKHealthStore.isHealthDataAvailable() { return .health }
        #endif
        return nil
    }

    #if FOCUS_HEALTH
    private static let health: Self = {
        let store = HKHealthStore(), sleepType = HKCategoryType(.sleepAnalysis)
        return Self(ask: {
            try await store.requestAuthorization(toShare: [], read: [sleepType, HKObjectType.workoutType()])
        }, read: { span in
            let range = HKQuery.predicateForSamples(withStart: span.start, end: span.end)
            let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
            async let sleep = HKSampleQueryDescriptor(predicates: [.categorySample(type: sleepType, predicate: range)], sortDescriptors: []).result(for: store)
            async let workouts = HKSampleQueryDescriptor(predicates: [.workout(range)], sortDescriptors: []).result(for: store)
            return (try await sleep.filter { asleep.contains($0.value) }.map { DateInterval(start: $0.startDate, end: max($0.startDate, $0.endDate)) },
                    try await workouts.map { RecordedWorkout(id: $0.uuid, name: name($0.workoutActivityType), span: DateInterval(start: $0.startDate, end: max($0.startDate, $0.endDate))) })
        })
    }()

    private static func name(_ activity: HKWorkoutActivityType) -> String {
        switch activity {
        case .running: return "Correr"
        case .walking, .hiking: return "Caminata"
        case .cycling: return "Bicicleta"
        case .swimming: return "Natación"
        case .soccer: return "Fútbol"
        case .basketball: return "Básquetbol"
        case .tennis: return "Tenis"
        case .yoga: return "Yoga"
        case .pilates: return "Pilates"
        case .cardioDance, .socialDance: return "Baile"
        case .traditionalStrengthTraining, .functionalStrengthTraining: return "Pesas"
        default: return "Entrenamiento"
        }
    }
    #endif
}
