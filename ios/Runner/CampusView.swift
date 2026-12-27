import SwiftUI

struct CampusView: View {
    @ObservedObject var campus: CampusService
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let settings = campus.settings {
                if settings.onboarding {
                    SetupView(settings: settings)
                } else {
                    tabs(settings)
                        .onAppear { activity() }
                        .onChange(of: phase) { _, _ in activity() }
                        .onChange(of: campus.tab) { _, _ in activity() }
                }
            } else if campus.startupFailed {
                ContentUnavailableView(
                    "Couldn’t open DualMate", systemImage: "exclamationmark.triangle",
                    description: Text("Close the app and try again."))
            } else {
                ProgressView("DualMate")
                    .task {
                        try? await Task.sleep(for: .seconds(15))
                        if campus.settings == nil { campus.startupFailed = true }
                    }
            }
        }
        .preferredColorScheme(appearance)
        .environmentObject(campus)
        .campusAlerts(campus)
    }

    private var appearance: ColorScheme? {
        switch campus.settings?.theme {
        case "Dark": return .dark
        case "Light": return .light
        default: return nil
        }
    }

    private func activity() {
        campus.perform("activity", ["active": phase == .active, "schedule": campus.tab == .schedule])
    }

    // Keep the tab bar and its scroll edges entirely system-managed.
    @ViewBuilder
    private func tabs(_ settings: CampusSettings) -> some View {
        if #available(iOS 18, *) {
            TabView(selection: $campus.tab) {
                Tab("Schedule", systemImage: "calendar", value: CampusTab.schedule) {
                    NavigationStack { ScheduleView(settings: settings) }
                }
                Tab("Canteen", systemImage: "fork.knife", value: CampusTab.canteen) {
                    NavigationStack { CanteenView(settings: settings) }
                }
                Tab("Dates", systemImage: "calendar.badge.clock", value: CampusTab.dates) {
                    NavigationStack { DatesView(settings: settings) }
                }
                Tab("Grades", systemImage: "graduationcap.fill", value: CampusTab.grades) {
                    NavigationStack { GradesView() }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
            .clearBehindTabBar()
        } else {
            TabView(selection: $campus.tab) {
                NavigationStack { ScheduleView(settings: settings) }
                    .tabItem { Label("Schedule", systemImage: "calendar") }.tag(CampusTab.schedule)
                NavigationStack { CanteenView(settings: settings) }
                    .tabItem { Label("Canteen", systemImage: "fork.knife") }.tag(CampusTab.canteen)
                NavigationStack { DatesView(settings: settings) }
                    .tabItem { Label("Dates", systemImage: "calendar.badge.clock") }.tag(CampusTab.dates)
                NavigationStack { GradesView() }
                    .tabItem { Label("Grades", systemImage: "graduationcap.fill") }.tag(CampusTab.grades)
            }
        }
    }
}

extension View {
    /// iOS fades content out before it reaches the tab bar. That leaves the
    /// glass almost nothing to refract, because the screens are black and white.
    @ViewBuilder
    fileprivate func clearBehindTabBar() -> some View {
        if #available(iOS 26, *) { scrollEdgeEffectHidden(true, for: .bottom) } else { self }
    }

    func campusAlerts(_ campus: CampusService) -> some View {
        alert(item: Binding(get: { campus.error }, set: { campus.error = $0 })) { error in
            if error.id == "permission" {
                return Alert(
                    title: Text("Notifications"), message: Text(error.message),
                    primaryButton: .default(Text("Open Settings")) {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }, secondaryButton: .cancel())
            }
            return Alert(
                title: Text("DualMate"), message: Text(error.message), dismissButton: .default(Text("OK")))
        }
    }
}

struct RefreshNotice: View {
    let retry: () -> Void
    var body: some View {
        Button(action: retry) {
            Label("Couldn’t refresh. Try again", systemImage: "arrow.clockwise")
                .font(.callout)
        }
    }
}

/// Stays above the list while the student scrolls through the meals.
struct DayStrip: View {
    @Binding var day: Date
    /// Nil until the week has loaded.
    let served: (Date) -> Bool?
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        if size.isAccessibilitySize {
            DatePicker("Day", selection: $day, in: PagedWeek.menuDays, displayedComponents: .date)
                .padding(.horizontal).padding(.bottom, 8)
        } else {
            WeekPager(day: $day, range: PagedWeek.menu, height: 66) { monday in
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { button(monday.adding(days: $0)) }
                }
                .padding(.horizontal, 8)
            }
            .frame(height: 66)
        }
    }

    private func button(_ date: Date) -> some View {
        let selected = date.sameDay(day)
        let today = date.sameDay(Date())
        let closed = served(date) == false
        return Button {
            day = date
        } label: {
            VStack(spacing: 2) {
                Text(date, format: .dateTime.weekday(.abbreviated)).font(.caption).foregroundStyle(Color.secondary)
                Text(date, format: .dateTime.day())
                    .font(.title3.weight(selected ? .semibold : .regular))
                    .foregroundStyle(
                        selected
                            ? Color(.systemBackground) : today ? .red : closed ? Color(.tertiaryLabel) : .primary
                    )
                    .frame(minWidth: 38, minHeight: 38)
                    .background { if selected { Circle().fill(today ? Color.red : .primary) } }
            }
            .frame(maxWidth: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(date, format: .dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
