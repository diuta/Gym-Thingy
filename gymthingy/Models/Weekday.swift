import Foundation
import FoundationModels

@Generable
enum Weekday: Int, CaseIterable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    // weekdaySymbols starts on Sunday, so Monday (1) is index 1 and Sunday (7) is index 0.
    var name: String {
        Calendar.current.weekdaySymbols[rawValue % 7]
    }

    // Calendar counts from Sunday = 1.
    static func on(_ date: Date, calendar: Calendar = .current) -> Weekday {
        let number = calendar.component(.weekday, from: date) - 1
        return Weekday(rawValue: number) ?? .sunday
    }

    func planLine(moves: Int) -> String {
        moves == 0 ? "Nothing planned for \(name)" : "\(moves) \(moves == 1 ? "move" : "moves") on \(name)"
    }

    // One letter, for the day buttons.
    var letter: String {
        Calendar.current.veryShortStandaloneWeekdaySymbols[rawValue % 7]
    }
}
