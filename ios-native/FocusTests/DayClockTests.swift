import XCTest
@testable import Focus

/// Focus queda en pausa en la noche sin cerrarse: al volver, lo que decía «Hoy» ya es ayer.
@MainActor
final class DayClockTests: XCTestCase {
    /// En Chile la hora cambia a medianoche: ese domingo parte a la 1.
    private let santiago: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Santiago")!
        return calendar
    }()

    private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, year: Int = 2027) -> Date {
        santiago.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    func testItTurnsOnlyWithANewDay() {
        let clock = DayClock(now: date(1, 10, 23, 40), calendar: santiago)
        XCTAssertEqual(clock.today, date(1, 10))
        var changes = 0
        let watch = clock.$today.dropFirst().sink { _ in changes += 1 }
        clock.turn(now: date(1, 10, 23, 59), calendar: santiago)
        XCTAssertEqual(changes, 0, "El mismo día no redibuja nada")
        clock.turn(now: date(1, 11, 7, 30), calendar: santiago)
        clock.turn(now: date(1, 11, 9, 0), calendar: santiago)
        XCTAssertEqual(clock.today, date(1, 11))
        XCTAssertEqual(changes, 1)
        watch.cancel()
    }

    func testComingBackAnotherDayTheAgendaStartsToday() {
        let clock = DayClock(now: date(1, 10, 22), calendar: santiago)
        clock.turn(now: date(1, 11, 8), calendar: santiago)
        XCTAssertEqual(clock.day(showing: date(1, 10), whenTodayWas: date(1, 10), calendar: santiago), date(1, 11), "Quedó en el día de ayer")
        XCTAssertEqual(clock.day(showing: date(1, 14), whenTodayWas: date(1, 10), calendar: santiago), date(1, 11), "También si anoche miraba el jueves")
    }

    func testAtMidnightTheDayBeingLookedAtStays() {
        let clock = DayClock(now: date(1, 10, 23, 58), calendar: santiago)
        clock.turn(now: date(1, 11, 0, 0), inHand: true, calendar: santiago)
        XCTAssertEqual(clock.day(showing: date(1, 14), whenTodayWas: date(1, 10), calendar: santiago), date(1, 14), "Lo que se anote ahí no puede caer en otro día")
        XCTAssertEqual(clock.day(showing: date(1, 10, 1), whenTodayWas: date(1, 10), calendar: santiago), date(1, 11), "Quien miraba «Hoy» sigue en hoy")
    }

    func testATaskSaysTheDayItIs() {
        let calendar = Calendar.current, due = calendar.startOfDay(for: Date())
        let task = FocusTask(title: "Comprar pan", dueDate: due)
        func said(_ days: Int) -> String? { task.dueLabel(today: calendar.startOfDay(for: calendar.date(byAdding: .day, value: days, to: due)!)) }
        XCTAssertEqual(said(-1), "Mañana")
        XCTAssertEqual(said(0), "Hoy")
        XCTAssertNotEqual(said(1), "Hoy")
        XCTAssertNil(FocusTask(title: "Sin fecha").dueLabel(today: due))
    }

    /// El domingo 5 de septiembre de 2027 parte a la 1: contando días de 24 horas, el lunes quedaba a cero, o sea, «hoy».
    func testTheDayTheClockChangesTomorrowIsStillTomorrow() {
        let sunday = date(9, 5, 10), monday = date(9, 6, 9)
        XCTAssertEqual(santiago.component(.hour, from: santiago.startOfDay(for: sunday)), 1)
        XCTAssertEqual(santiago.days(from: sunday, to: monday), 1)
        XCTAssertEqual(santiago.days(from: monday, to: sunday), -1)
        XCTAssertEqual(santiago.days(from: sunday, to: date(9, 5, 23, 59)), 0)
        XCTAssertEqual(santiago.days(from: sunday, to: date(9, 12)), 7)
        // El 3 de abril tiene 25 horas.
        XCTAssertEqual(santiago.days(from: date(4, 3), to: date(4, 4)), 1)
        XCTAssertEqual(santiago.days(from: date(4, 3), to: date(4, 3, 23, 59)), 0)

        XCTAssertEqual(FocusStarterPlanner.dayName(monday, now: sunday, calendar: santiago), "mañana")
        XCTAssertEqual(FocusStarterPlanner.dayName(date(9, 7, 9), now: sunday, calendar: santiago), "el martes")
        XCTAssertTrue(NotificationCopy.dayAndClock(monday, from: sunday, calendar: santiago, locale: Locale(identifier: "es_CL")).hasPrefix("mañana "))
        let ana = Birthday(name: "Ana", month: 9, day: 6)
        XCTAssertEqual(Birthdays.next(ana, now: sunday, calendar: santiago)?.days, 1)
        // «Día por medio» desde ese domingo: martes, jueves…
        let rule = RepeatRule(id: UUID(), every: .days(2), model: FocusEvent(title: "Regar", startTime: date(9, 5, 8)), until: nil, filled: sunday)
        XCTAssertEqual(rule.days(from: date(9, 6), through: date(9, 12), calendar: santiago).map { santiago.component(.day, from: $0) }, [7, 9, 11])
    }
}
