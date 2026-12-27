import SwiftUI

@main
struct DualMatePreview: App {
    var body: some Scene { WindowGroup { preview(.schedule) } }
}

@MainActor
private func preview(_ tab: CampusTab) -> some View {
    let campus = CampusService { _,_ in }
    let data = try! Data(contentsOf: Bundle.main.url(forResource: "states", withExtension: "json")!)
    let states = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
    for (key, value) in states {
        try! campus.receive(key, JSONSerialization.data(withJSONObject: value))
    }
    campus.tab = tab
    if let date = campus.menu?.meals.first?.date { campus.menuDay = date }
    return CampusView(campus: campus)
}
#Preview("Schedule") { preview(.schedule) }
#Preview("Canteen") { preview(.canteen) }
#Preview("Grades") { preview(.grades) }
#Preview("Dates") { preview(.dates) }
#Preview("Settings") { preview(.settings) }
