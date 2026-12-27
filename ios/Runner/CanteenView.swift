import SwiftUI

struct CanteenView: View {
    let settings: CampusSettings
    @Environment(\.horizontalSizeClass) private var widthClass
    @EnvironmentObject private var campus: CampusService
    @State private var selected: Meal?
    private var day: Date { campus.menuDay }
    private var menu: MenuWeek? { campus.menu(starting: day.monday, at: settings.location) }

    private var place: String {
        guard let place = settings.selected else { return "" }
        return place.subtitle ?? place.name
    }

    var body: some View {
        VStack(spacing: 0) {
            if widthClass == .regular { header }
            DayStrip(day: $campus.menuDay) { date in
                guard let menu = campus.menu(starting: date.monday, at: settings.location), !menu.loading,
                    !menu.failed, menu.filter == "all"
                else { return nil }
                return menu.meals.contains { $0.date.sameDay(date) }
            }
            GeometryReader { geometry in
                let bottom = geometry.safeAreaInsets.bottom
                DayPager(day: $campus.menuDay, height: geometry.size.height + bottom) {
                    meals(on: $0, bottomInset: bottom)
                }
                .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(widthClass == .regular ? "" : place)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if widthClass != .regular {
                if !day.sameDay(Date()) { ToolbarItem(placement: .topBarLeading) { today } }
                ToolbarTitleMenu { locations }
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
                        systemImage: menu?.filter ?? "all" == "all"
                            ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
                }
            }
        }
        .task(id: day.monday) { await campus.send("menu", ["day": day.millis]) }
        .onChange(of: settings.location) { _, _ in campus.perform("menu", ["day": day.millis]) }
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

    private func meals(on date: Date, bottomInset: CGFloat) -> some View {
        List {
            if let menu = campus.menu(starting: date.monday, at: settings.location) {
                if menu.failed { RefreshNotice { campus.perform("refreshMenu", ["day": date.millis]) } }
                let meals = menu.meals.filter { $0.date.sameDay(date) }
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
                            Label("No menu for this day", systemImage: "fork.knife")
                                .foregroundStyle(Color.secondary)
                        }
                    }
                } header: {
                    HStack {
                        Text(date, format: .dateTime.weekday(.wide).day().month(.wide))
                        Spacer()
                        if menu.filter != "all" { Text(filterName(menu.filter)) }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .contentMargins(.bottom, bottomInset, for: .scrollContent)
        .refreshable { await campus.send("refreshMenu", ["day": date.millis]) }
    }

    // The tab bar takes the place of the title on iPad.
    private var header: some View {
        HStack {
            Menu {
                locations
            } label: {
                HStack {
                    Text(place).font(.title.bold()).foregroundStyle(Color.primary)
                    Image(systemName: "chevron.down.circle.fill").foregroundStyle(Color.secondary)
                }
            }
            .buttonStyle(.plain).accessibilityAddTraits(.isHeader)
            Spacer()
            today
        }
        .padding(.horizontal).padding(.vertical, 8)
    }

    private var today: some View {
        Button("Today") { campus.menuDay = Date() }
    }

    private var locations: some View {
        Picker("Location", selection: campus.preference("location", settings.location)) {
            ForEach(settings.locations) { Text($0.label).tag($0.id) }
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
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(meal.name).font(.headline).foregroundStyle(Color.primary)
                Spacer(minLength: 0)
                if meal.price > 0 {
                    Text(meal.price, format: .currency(code: "EUR")).foregroundStyle(Color.primary).fixedSize()
                }
            }
            description.font(.subheadline).foregroundStyle(Color.secondary)
        }
        .padding(.vertical, 4).contentShape(Rectangle())
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }

    private var description: Text {
        meal.types.compactMap(name).reduce(Text(meal.category)) { $0 + Text(" · ") + $1 }
    }

    private func name(_ type: String) -> Text? {
        switch type {
        case "vegan": return leaf("leaf.fill") + Text("Vegan")
        case "vegetarian": return leaf("leaf") + Text("Vegetarian")
        case "pork": return Text("Pork")
        case "beef": return Text("Beef")
        case "poultry": return Text("Poultry")
        case "fish": return Text("Fish")
        case "healthy": return Text("Balanced meal")
        default: return nil
        }
    }

    private func leaf(_ symbol: String) -> Text {
        Text(Image(systemName: symbol)).foregroundColor(.green) + Text(verbatim: " ")
    }
}
