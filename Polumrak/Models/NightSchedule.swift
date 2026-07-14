import Foundation

struct NightSchedule: Equatable {
    static let minutesPerDay = 24 * 60

    var startMinutes: Int
    var endMinutes: Int

    init(startMinutes: Int, endMinutes: Int) {
        self.startMinutes = Self.normalized(startMinutes)
        self.endMinutes = Self.normalized(endMinutes)
    }

    func isActive(at date: Date, calendar: Calendar = .current) -> Bool {
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let now = (components.hour ?? 0) * 60 + (components.minute ?? 0)
        return contains(minuteOfDay: now)
    }

    func contains(minuteOfDay: Int) -> Bool {
        let minute = Self.normalized(minuteOfDay)

        if startMinutes == endMinutes {
            return true
        }

        if startMinutes < endMinutes {
            return minute >= startMinutes && minute < endMinutes
        }

        return minute >= startMinutes || minute < endMinutes
    }

    func nextBoundary(
        after date: Date,
        calendar: Calendar = .current
    ) -> Date? {
        guard startMinutes != endMinutes else { return nil }

        let startComponents = DateComponents(
            hour: startMinutes / 60,
            minute: startMinutes % 60
        )
        let endComponents = DateComponents(
            hour: endMinutes / 60,
            minute: endMinutes % 60
        )

        let nextStart = calendar.nextDate(
            after: date,
            matching: startComponents,
            matchingPolicy: .nextTime,
            repeatedTimePolicy: .first,
            direction: .forward
        )
        let nextEnd = calendar.nextDate(
            after: date,
            matching: endComponents,
            matchingPolicy: .nextTime,
            repeatedTimePolicy: .first,
            direction: .forward
        )

        return [nextStart, nextEnd].compactMap { $0 }.min()
    }

    private static func normalized(_ minutes: Int) -> Int {
        let remainder = minutes % minutesPerDay
        return remainder >= 0 ? remainder : remainder + minutesPerDay
    }
}
