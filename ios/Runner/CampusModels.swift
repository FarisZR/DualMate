import Foundation

struct CampusSettings: Decodable {
    struct Location: Decodable, Identifiable {
        let id, name: String
        let subtitle: String?
        var label: String { [name, subtitle].compactMap { $0 }.joined(separator: " · ") }
    }
    let onboarding, configured, prettify, dhMine, notify, summary: Bool
    let location, theme: String
    let locations: [Location]
    var selected: Location? { locations.first { $0.id == location } }
}

struct CampusEvent: Decodable, Identifiable {
    let id, title, type, details, professor, room: String
    let start, end: Date
    let marker, recurring: Bool
    let minutes: Int?
    let left, right: Double?
}

struct Week: Decodable {
    struct Rename: Decodable {
        let source, old, new: String
    }
    let start: Date
    let days, startHour, endHour: Int
    let events: [CampusEvent]
    let renames: [Rename]
    let loading, failed, paused: Bool
    let nearby: [Week]?

    /// Draw the grid right away while a week that isn't cached loads.
    static func empty(_ start: Date) -> Week {
        Week(
            start: start, days: 5, startHour: 7, endHour: 17, events: [], renames: [],
            loading: true, failed: false, paused: false, nearby: nil)
    }
}

struct Meal: Decodable, Identifiable {
    let name, category: String
    let date: Date
    let price: Double
    let types, notes: [String]
    var id: String { category + "/" + name }
}

struct MenuWeek: Decodable {
    let suggested: Date?
    let start: Date
    let loading, failed: Bool
    let location, filter: String
    let meals: [Meal]
    let nearby: [MenuWeek]?
}

struct Dates: Decodable {
    struct Database: Decodable, Identifiable {
        let id, name: String
    }
    let loading, failed, more, past, future: Bool
    let year, database: String
    let years: [String]
    let databases: [Database]
    let events: [CampusEvent]
}

struct Grades: Decodable {
    struct Exam: Decodable {
        let name, semester, grade, state: String
    }
    struct Module: Decodable, Identifiable {
        let id, name, credits, grade, state: String
        let exams: [Exam]
    }
    let failed, loading: Bool
    let gpa, mainGpa, credits, total: Double?
    let state, semester: String
    let semesters: [String]
    let modules, all: [Module]
}

struct Editor: Decodable {
    struct Source: Decodable, Identifiable {
        struct Module: Decodable {
            let title: String
            let selected: Bool
        }
        let id, name, type: String
        let modules: [Module]
    }
    let dirty: Bool
    let sources: [Source]
}

struct WidgetData: Decodable {
    struct ClassRow: Decodable, Identifiable {
        let id: Int
        let start: Date
        let title, room: String
        let marker: Bool
    }
    struct MealRow: Decodable, Identifiable {
        let id: Int
        let date: Date
        let name: String
        let price: Double
    }
    let start, end: Date
    let events: [ClassRow]
    let meals: [MealRow]

    static var file: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.fariszr.dualmate")?
            .appendingPathComponent("campus.json")
    }
}

extension JSONDecoder {
    static var campus: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        return decoder
    }
}

extension Date {
    var millis: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }
    func adding(days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: days, to: self) ?? self
    }
    func sameDay(_ date: Date) -> Bool {
        Calendar.current.isDate(self, inSameDayAs: date)
    }
    /// Monday is 0.
    var weekdayIndex: Int { (Calendar.current.component(.weekday, from: self) + 5) % 7 }
    var monday: Date { Calendar.current.startOfDay(for: self).adding(days: -weekdayIndex) }
}
