import Combine
import SwiftUI

enum CampusTab: Hashable {
    case schedule, canteen, dates, grades
}

struct CampusError: Error, Identifiable {
    let id: String
    var message: LocalizedStringKey {
        switch id {
        case "permission": return "Allow notifications in Settings to use reminders and alerts."
        case "login": return "Check your Dualis login and internet connection."
        case "url": return "Check that the link matches the selected timetable type."
        case "empty": return "Select at least one class per timetable or remove the timetable."
        case "past": return "This class has already started."
        default: return "Unable to complete this request. Please try again."
        }
    }
}

@MainActor
final class CampusService: ObservableObject {
    @Published var settings: CampusSettings?
    @Published var week: Week?
    @Published var dates: Dates?
    @Published var menu: MenuWeek?
    @Published var grades: Grades?
    @Published var editor: Editor?
    @Published var error: CampusError?
    @Published var tab = CampusTab.schedule
    @Published var scheduleDay = Date()
    @Published var menuDay = Date() {
        didSet { pickedMenuDay = true }
    }
    private var pickedMenuDay = false
    @Published var startupFailed = false

    typealias Request = (String, [String: Any]) async throws -> Void
    let request: Request
    init(request: @escaping Request) { self.request = request }

    func receive(_ topic: String, _ data: Data) throws {
        let decoder = JSONDecoder.campus
        switch topic {
        case "settings": settings = try decoder.decode(CampusSettings.self, from: data)
        case "week": week = try decoder.decode(Week.self, from: data)
        case "menu":
            let value = try decoder.decode(MenuWeek.self, from: data)
            if !pickedMenuDay, menuDay.sameDay(Date()), menuDay.monday.sameDay(value.start),
                let suggested = value.suggested
            {
                menuDay = suggested
            }
            menu = value
        case "dates": dates = try decoder.decode(Dates.self, from: data)
        case "grades": grades = try decoder.decode(Grades.self, from: data)
        case "editor": editor = try decoder.decode(Editor.self, from: data)
        case "openDay":
            let payload = try decoder.decode([String: Date].self, from: data)
            if let day = payload["day"] {
                scheduleDay = day
                tab = .schedule
            }
        default: break
        }
    }

    @discardableResult
    func send(_ method: String, _ args: [String: Any] = [:]) async -> Bool {
        do {
            try await request(method, args)
            return true
        } catch {
            self.error = error as? CampusError ?? CampusError(id: "unavailable")
            return false
        }
    }

    func week(starting monday: Date) -> Week {
        let known = week.map { [$0] + ($0.nearby ?? []) } ?? []
        return known.first { $0.start.sameDay(monday) } ?? .empty(monday)
    }

    func menu(starting monday: Date, at location: String) -> MenuWeek? {
        let known = menu.map { [$0] + ($0.nearby ?? []) } ?? []
        return known.first { $0.start.sameDay(monday) && $0.location == location }
    }

    func perform(_ method: String, _ args: [String: Any] = [:]) {
        Task { await send(method, args) }
    }

    func preference<T>(_ key: String, _ value: T) -> Binding<T> {
        Binding(get: { value }, set: { self.perform("settings", [key: $0]) })
    }

    func open(_ url: URL) {
        guard url.scheme == "dualmate", let milliseconds = Int64(url.lastPathComponent) else { return }
        let day = Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        switch url.host {
        case "schedule":
            scheduleDay = day
            tab = .schedule
        case "canteen":
            menuDay = day
            tab = .canteen
        default: return
        }
    }
}
