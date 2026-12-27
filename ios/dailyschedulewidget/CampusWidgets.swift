import SwiftUI
import WidgetKit

@main
struct CampusWidgets: WidgetBundle {
    var body: some Widget {
        ScheduleWidget()
        CanteenWidget()
    }
}

private struct Entry: TimelineEntry {
    let date: Date
    let data: WidgetData?
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), data: nil) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        read { completion(Entry(date: Date(), data: $0)) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        read { snapshot in
            let now = Date()
            let start = Calendar.current.startOfDay(for: now)
            let entries = (0..<14).map { Entry(date: $0 == 0 ? now : start.adding(days: $0), data: snapshot) }
            completion(Timeline(entries: entries, policy: .atEnd))
        }
    }

    private func read(_ completion: @escaping (WidgetData?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            guard let url = WidgetData.file, let data = try? Data(contentsOf: url) else {
                completion(nil)
                return
            }
            completion(try? JSONDecoder.campus.decode(WidgetData.self, from: data))
        }
    }
}

private struct ScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DualMateSchedule", provider: Provider()) { entry in
            DailyView(entry: entry, schedule: true)
        }
        .configurationDisplayName("Schedule")
        .description("Today’s classes and rooms.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct CanteenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DualMateCanteen", provider: Provider()) { entry in
            DailyView(entry: entry, schedule: false)
        }
        .configurationDisplayName("Canteen")
        .description("Today’s meals and prices.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

private struct DailyView: View {
    let entry: Entry
    let schedule: Bool
    @Environment(\.widgetFamily) private var family
    private var limit: Int { family == .systemLarge ? 8 : 3 }

    var body: some View {
        let destination = schedule ? "schedule" : "canteen"
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: schedule ? "calendar" : "fork.knife").foregroundStyle(.red)
                Text(entry.date, format: .dateTime.weekday(.wide).day().month(.abbreviated)).font(.headline)
            }
            if let data = entry.data, (data.start..<data.end).contains(entry.date) {
                if schedule { classes(data) } else { meals(data) }
            } else {
                Text("Open DualMate to refresh")
            }
            Spacer(minLength: 0)
        }
        .font(.subheadline)
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(URL(string: "dualmate://" + destination + "/" + String(entry.date.millis)))
        .containerBackground(.background, for: .widget)
    }

    @ViewBuilder
    private func classes(_ data: WidgetData) -> some View {
        let rows = data.events.filter { $0.start.sameDay(entry.date) }
        if rows.isEmpty { Text("No classes") }
        ForEach(rows.prefix(limit)) { event in
            HStack {
                if !event.marker { Text(event.start, style: .time).monospacedDigit() }
                Text(event.title).lineLimit(1)
                Spacer()
                Text(event.room).lineLimit(1).foregroundStyle(.secondary)
            }
        }
        if rows.count > limit { Text("+" + String(rows.count - limit)).font(.caption) }
    }

    @ViewBuilder
    private func meals(_ data: WidgetData) -> some View {
        let rows = data.meals.filter { $0.date.sameDay(entry.date) }
        if rows.isEmpty { Text("No menu for this day") }
        ForEach(rows.prefix(limit)) { meal in
            HStack {
                Text(meal.name).lineLimit(1)
                Spacer()
                if meal.price > 0 { Text(meal.price, format: .currency(code: "EUR")).fixedSize() }
            }
        }
        if rows.count > limit { Text("+" + String(rows.count - limit)).font(.caption) }
    }
}
