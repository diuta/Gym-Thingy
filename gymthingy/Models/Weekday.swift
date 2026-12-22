import Foundation
import FoundationModels

@Generable
enum Weekday: Int, CaseIterable {
    case monday = 1, tuesday, wednesday, thursday, friday, saturday, sunday

    // weekdaySymbols starts on Sunday, so Monday (1) is index 1 and Sunday (7) is index 0.
    var name: String {
        Calendar.current.weekdaySymbols[rawValue % 7]
    }

    // One letter, for the day buttons.
    var letter: String {
        Calendar.current.veryShortStandaloneWeekdaySymbols[rawValue % 7]
    }
}
