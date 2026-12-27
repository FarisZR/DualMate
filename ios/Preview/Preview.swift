import SwiftUI

// The Linux renderer can't load Flutter.framework. Replay only snapshots
// captured by the Dart integration test, including the real filtered menu.
@MainActor
private final class Replay {
    var snapshots: [String: Data] = [:]
    weak var campus: CampusService?

    func send(_ method: String, _ args: [String: Any]) async throws {
        guard let day = args["day"] as? Int64 else { return }
        let monday = Date(timeIntervalSince1970: Double(day) / 1000).monday.millis
        let topic: String
        let key: String
        switch method {
        case "week":
            topic = "week"
            key = monday == Date().monday.millis ? "week" : "week.\(monday)"
        case "menu", "refreshMenu":
            topic = "menu"
            let filter = args["filter"] as? String ?? campus?.menu?.filter ?? "all"
            key = "menu.\(monday).\(filter)"
        default: return
        }
        guard let data = snapshots[key] else { throw CampusError(id: "unavailable") }
        try campus?.receive(topic, data)
    }
}

@main
struct DualMatePreview: App {
    @StateObject private var campus = service(.schedule)
    var body: some Scene { WindowGroup { CampusView(campus: campus) } }
}

@MainActor
private func service(_ tab: CampusTab) -> CampusService {
    let replay = Replay()
    let campus = CampusService(request: replay.send)
    replay.campus = campus
    do {
        let url = Bundle.main.bundleURL.appendingPathComponent("states.json")
        let data = try Data(contentsOf: url)
        guard let states = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            fatalError("Expected a dictionary of Dart snapshots")
        }
        for (key, value) in states {
            let payload = try JSONSerialization.data(withJSONObject: value)
            replay.snapshots[key] = payload
            try campus.receive(key, payload)
        }
    } catch {
        fatalError("Could not read Dart snapshots: \(error)")
    }
    campus.tab = tab
    return campus
}

#Preview("Schedule") { CampusView(campus: service(.schedule)) }
#Preview("Canteen") { CampusView(campus: service(.canteen)) }
#Preview("Grades") { CampusView(campus: service(.grades)) }
#Preview("Dates") { CampusView(campus: service(.dates)) }
#Preview("Settings") { NavigationStack { SettingsView() }.environmentObject(service(.schedule)) }
#Preview("AccessibleSchedule") {
    CampusView(campus: service(.schedule)).dynamicTypeSize(.accessibility1)
}
