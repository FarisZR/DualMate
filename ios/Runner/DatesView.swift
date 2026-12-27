import SwiftUI

struct DatesView: View {
    let settings: CampusSettings
    @EnvironmentObject private var campus: CampusService
    @State private var selected: CampusEvent?

    var body: some View {
        List {
            if let dates = campus.dates {
                if settings.dhMine { filters(dates) }
                if dates.failed { RefreshNotice { campus.perform("dates") } }
                if dates.events.isEmpty && !dates.loading && !dates.failed {
                    ContentUnavailableView(
                        "No dates", systemImage: "calendar.badge.clock",
                        description: Text("Choose a timetable or DHmine in Settings."))
                }
                let months = Dictionary(grouping: dates.events) {
                    Calendar.current.dateInterval(of: .month, for: $0.start)?.start ?? $0.start
                }
                ForEach(months.keys.sorted(), id: \.self) { month in
                    Section {
                        ForEach(months[month] ?? []) { event in
                            Button {
                                selected = event
                            } label: {
                                EventRow(event: event, dateFirst: true)
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        Text(month, format: .dateTime.month(.wide).year())
                    }
                }
                if dates.loading {
                    ProgressView().frame(maxWidth: .infinity)
                } else if dates.more {
                    Button("Load more dates") { campus.perform("dates", ["more": true]) }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Dates")
        .task { await campus.send("dates") }
        .refreshable { await campus.send("dates") }
        .sheet(item: $selected) { event in
            EventDetail(event: event, allowReminder: false).presentationDetents([.medium, .large])
        }
    }

    private func filters(_ dates: Dates) -> some View {
        Section("DHmine") {
            Picker("Course", selection: choice("database", dates.database)) {
                ForEach(dates.databases) { Text($0.name).tag($0.id) }
            }
            Picker("Year", selection: choice("year", dates.year)) {
                ForEach(dates.years, id: \.self) { Text($0).tag($0) }
            }
            Toggle("Past dates", isOn: choice("past", dates.past))
            Toggle("Upcoming dates", isOn: choice("future", dates.future))
        }
    }

    private func choice<T>(_ key: String, _ value: T) -> Binding<T> {
        Binding(get: { value }, set: { campus.perform("dates", [key: $0]) })
    }
}
