import SwiftUI

struct CanteenView: View {
    let settings: CampusSettings
    @Environment(\.horizontalSizeClass) private var widthClass
    @EnvironmentObject private var campus: CampusService
    @State private var selected: Meal?
    private var day: Date { campus.menuDay }
    private var menu: MenuWeek? {
        guard let menu = campus.menu, menu.location == settings.location, menu.start.sameDay(day.monday) else {
            return nil
        }
        return menu
    }

    var body: some View {
        List {
            DayPicker(day: $campus.menuDay, daysWithContent: menu?.meals.map(\.date) ?? [])
                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            LocationPicker(settings: settings, selection: campus.preference("location", settings.location))
            if let menu {
                if menu.failed { RefreshNotice { campus.perform("refreshMenu", ["day": day.millis]) } }
                let meals = menu.meals.filter { $0.date.sameDay(day) }
                Section {
                    ForEach(meals) { meal in
                        Button {
                            selected = meal
                        } label: {
                            MealRow(meal: meal)
                        }
                        .buttonStyle(.plain)
                    }
                    if meals.isEmpty && !menu.failed {
                        if menu.loading {
                            ProgressView().frame(maxWidth: .infinity)
                        } else if menu.filter != "all" {
                            Button("Clear filter") { filter("all") }
                        } else {
                            Label("No menu for this day", systemImage: "fork.knife").foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    if menu.filter == "all" {
                        Text(day, format: .dateTime.weekday(.wide).day().month(.wide))
                    } else {
                        Text(filterName(menu.filter))
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("Canteen")
        .toolbar {
            ToolbarItem(placement: widthClass == .regular ? .topBarTrailing : .topBarLeading) {
                Button("Today") { campus.menuDay = Date() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Filter", selection: Binding(get: { menu?.filter ?? "all" }, set: filter)) {
                        ForEach(["all", "noPork", "vegetarian", "vegan"], id: \.self) { key in
                            Text(filterName(key)).tag(key)
                        }
                    }
                } label: {
                    Label(
                        "Filter",
                        systemImage: menu?.filter == "all"
                            ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                }
            }
        }
        .task(id: day.monday) { await campus.send("menu", ["day": day.millis]) }
        .onChange(of: settings.location) { _, _ in campus.perform("menu", ["day": day.millis]) }
        .refreshable { await campus.send("refreshMenu", ["day": day.millis]) }
        .sheet(item: $selected) { meal in
            NavigationStack {
                List {
                    MealRow(meal: meal)
                    Section("Notes and allergens") {
                        if meal.notes.isEmpty { Text("No information available") }
                        ForEach(meal.notes, id: \.self) { Text($0) }
                    }
                }
                .navigationTitle("Meal").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { selected = nil } } }
            }.presentationDetents([.medium, .large])
        }
    }

    private func filter(_ key: String) {
        campus.perform("menu", ["day": day.millis, "filter": key])
    }

    private func filterName(_ key: String) -> LocalizedStringKey {
        switch key {
        case "vegan": return "Vegan"
        case "vegetarian": return "Vegetarian"
        case "noPork": return "No pork"
        default: return "All meals"
        }
    }
}

private struct MealRow: View {
    let meal: Meal
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(meal.category).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if meal.price > 0 {
                    Text(meal.price, format: .currency(code: "EUR")).font(.headline).foregroundStyle(.primary)
                        .fixedSize()
                }
            }
            Text(meal.name).font(.headline).foregroundStyle(.primary)
            ForEach(meal.types, id: \.self) { type in
                Group {
                    switch type {
                    case "vegan": Label("Vegan", systemImage: "leaf.fill").foregroundStyle(.green)
                    case "vegetarian": Label("Vegetarian", systemImage: "leaf").foregroundStyle(.green)
                    case "pork": Text("Pork")
                    case "beef": Text("Beef")
                    case "poultry": Text("Poultry")
                    case "fish": Text("Fish")
                    case "healthy": Text("Balanced meal")
                    default: EmptyView()
                    }
                }.font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 5).contentShape(Rectangle())
    }
}
