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
                Tab("Schedule", systemImage: "clock.fill", value: CampusTab.schedule) {
                    NavigationStack { ScheduleView(settings: settings) }
                }
                Tab("Canteen", systemImage: "fork.knife", value: CampusTab.canteen) {
                    NavigationStack { CanteenView(settings: settings) }
                }
                Tab("Dates", systemImage: "calendar", value: CampusTab.dates) {
                    NavigationStack { DatesView(settings: settings) }
                }
                Tab("Grades", systemImage: "graduationcap.fill", value: CampusTab.grades) {
                    NavigationStack { GradesView() }
                }
            }
            .tabViewStyle(.sidebarAdaptable)
        } else {
            TabView(selection: $campus.tab) {
                NavigationStack { ScheduleView(settings: settings) }
                    .tabItem { Label("Schedule", systemImage: "clock.fill") }.tag(CampusTab.schedule)
                NavigationStack { CanteenView(settings: settings) }
                    .tabItem { Label("Canteen", systemImage: "fork.knife") }.tag(CampusTab.canteen)
                NavigationStack { DatesView(settings: settings) }
                    .tabItem { Label("Dates", systemImage: "calendar") }.tag(CampusTab.dates)
                NavigationStack { GradesView() }
                    .tabItem { Label("Grades", systemImage: "graduationcap.fill") }.tag(CampusTab.grades)
            }
        }
    }
}

extension View {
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

struct DayPicker: View {
    @Binding var day: Date
    let daysWithContent: [Date]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var size
    @State private var picking = false

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button {
                    picking = true
                } label: {
                    HStack(spacing: 5) {
                        Text(day, format: .dateTime.month(.wide).year()).font(.headline)
                        Image(systemName: "chevron.down").font(.caption.bold())
                    }
                }
                .foregroundStyle(.primary)
                Spacer()
                Button {
                    move(-7)
                } label: {
                    Label("Previous week", systemImage: "chevron.left").frame(minWidth: 44, minHeight: 44)
                }
                Button {
                    move(7)
                } label: {
                    Label("Next week", systemImage: "chevron.right").frame(minWidth: 44, minHeight: 44)
                }
            }
            .labelStyle(.iconOnly)
            if !size.isAccessibilitySize {
                HStack(spacing: 0) {
                    ForEach(0..<7, id: \.self) { offset in
                        dayButton(day.monday.adding(days: offset))
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 30).onEnded { value in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            move(value.translation.width < 0 ? 7 : -7)
                        }
                    })
            } else {
                DatePicker("Day", selection: $day, displayedComponents: .date)
            }
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $picking) {
            NavigationStack {
                DatePicker("Day", selection: $day, displayedComponents: .date)
                    .datePickerStyle(.graphical).padding()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { picking = false }
                        }
                    }
            }.presentationDetents([.medium, .large])
        }
    }

    private func move(_ amount: Int) {
        withAnimation(reduceMotion ? nil : .snappy) { day = day.adding(days: amount) }
    }

    private func dayButton(_ date: Date) -> some View {
        let selected = date.sameDay(day)
        let hasItems = daysWithContent.contains { date.sameDay($0) }
        return Button {
            day = date
        } label: {
            VStack(spacing: 4) {
                Text(date, format: .dateTime.weekday(.abbreviated))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Text(date, format: .dateTime.day())
                    .font(.body.weight(.semibold))
                    .foregroundStyle(selected ? Color.white : (date.sameDay(Date()) ? .red : .primary))
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background { if selected { Circle().fill(Color(red: 0.81, green: 0.12, blue: 0.21)) } }
                Circle().fill(hasItems ? Color.secondary : .clear).frame(width: 4, height: 4)
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(date, style: .date))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
