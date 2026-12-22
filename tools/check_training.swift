// Checks the move categories and the Home card's text. Run from the repo root:
// xcrun -sdk macosx swiftc -parse-as-library gymthingy/Models/Exercise.swift gymthingy/Models/Weekday.swift tools/check_training.swift -o /tmp/check_training && /tmp/check_training gymthingy/Resources/exercises.json
import Foundation

private struct Library: Decodable { let exercises: [Exercise] }

@main enum CheckTraining {
    static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let moves = try JSONDecoder().decode(Library.self, from: data).exercises
        let count = Dictionary(grouping: moves, by: \.category).mapValues(\.count)
        precondition(count == [.gym: 932, .calisthenics: 326, .stretch: 58], "\(count)")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let sunday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 12))!
        precondition(Weekday.on(sunday, calendar: calendar) == .sunday)
        precondition(Weekday.on(monday, calendar: calendar) == .monday)
        let day = Weekday.monday
        precondition(day.planLine(moves: 0) == "Nothing planned for \(day.name)")
        precondition(day.planLine(moves: 1) == "1 move on \(day.name)")
        precondition(day.planLine(moves: 6) == "6 moves on \(day.name)")
        print("ok")
    }
}
