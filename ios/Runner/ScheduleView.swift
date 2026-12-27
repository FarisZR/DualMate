import SwiftUI

struct ScheduleView: View {
    let settings: CampusSettings
    @Environment(\.horizontalSizeClass) private var widthClass
    @EnvironmentObject private var campus: CampusService
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selected: CampusEvent?
    @State private var editing = false
    @State private var showingSettings = false
    private var day: Date { campus.scheduleDay }
    private var week: Week? {
        guard let week = campus.week, week.start.sameDay(day.monday) else { return nil }
        return week
    }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 6) {
                    if settings.configured {
                        weekControls
                        if let week {
                            if week.failed { RefreshNotice { campus.perform("refreshWeek") } }
                            if week.paused {
                                Button("Reminders paused") { campus.error = CampusError(id: "permission") }
                            }
                            if let rename = week.renames.first { renameReview(rename).padding(.horizontal) }
                            if week.events.isEmpty {
                                if week.loading {
                                    ProgressView().padding()
                                } else if !week.failed {
                                    ContentUnavailableView("No classes", systemImage: "sun.max")
                                }
                            } else if textSize.isAccessibilitySize {
                                ForEach(week.events) { event in
                                    Button {
                                        selected = event
                                    } label: {
                                        EventRow(event: event)
                                    }
                                    .buttonStyle(.plain)
                                    Divider()
                                }.padding(.horizontal)
                            } else {
                                TimeGrid(week: week, availableHeight: geometry.size.height - 60) { selected = $0 }
                            }
                        } else {
                            ProgressView().padding()
                        }
                    } else {
                        ContentUnavailableView(
                            "Add a timetable", systemImage: "calendar.badge.plus",
                            description: Text("Connect Rapla, iCal or Dualis to see your classes."))
                        Button("Set up timetable") { editing = true }.buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .top)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    DragGesture(minimumDistance: 40).onEnded { value in
                        let delta = value.translation
                        guard settings.configured, abs(delta.width) > max(56, abs(delta.height) * 1.5) else {
                            return
                        }
                        campus.scheduleDay = day.adding(days: delta.width < 0 ? 7 : -7)
                    })
            }
            .refreshable { if settings.configured { await campus.send("refreshWeek") } }
        }
        .navigationTitle("Schedule")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if settings.configured {
                ToolbarItem(placement: widthClass == .regular ? .topBarTrailing : .topBarLeading) {
                    Button("Today") { campus.scheduleDay = Date() }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingSettings = true
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .task(id: day.monday) {
            if settings.configured { await campus.send("week", ["day": day.millis]) }
        }
        .onChange(of: settings.configured) { _, configured in
            if configured { campus.perform("week", ["day": day.millis]) }
        }
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                SettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingSettings = false }
                        }
                    }
            }
            .campusAlerts(campus)
        }
        .sheet(isPresented: $editing) { TimetablesView() }
        .sheet(item: $selected) { event in
            EventDetail(event: event, allowReminder: true).presentationDetents([.medium, .large])
        }
    }

    private var weekControls: some View {
        HStack {
            Button {
                campus.scheduleDay = day.adding(days: -7)
            } label: {
                Label("Previous week", systemImage: "chevron.left").frame(width: 44, height: 44)
            }
            Spacer()
            Text(day.monday..<day.monday.adding(days: 6), format: .interval.day().month(.abbreviated))
                .font(.headline)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("weekRange")
            Spacer()
            Button {
                campus.scheduleDay = day.adding(days: 7)
            } label: {
                Label("Next week", systemImage: "chevron.right").frame(width: 44, height: 44)
            }
        }
        .labelStyle(.iconOnly).padding(.horizontal, 8)
    }

    private func renameReview(_ rename: Week.Rename) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Renamed class?").font(.headline)
            Text(rename.old + " → " + rename.new)
            HStack {
                Button("Keep") { renameAction(rename, true) }
                Button("Dismiss") { renameAction(rename, false) }
            }.buttonStyle(.borderless)
        }
    }

    private func renameAction(_ rename: Week.Rename, _ keep: Bool) {
        campus.perform("rename", ["source": rename.source, "old": rename.old, "new": rename.new, "keep": keep])
    }
}

extension CampusEvent {
    var color: Color {
        switch type {
        case "Exam": return .orange
        case "SpecialEvent": return .blue
        case "PublicHoliday": return .gray
        default: return .red
        }
    }
    var kind: LocalizedStringKey {
        switch type {
        case "Exam": return "Exam"
        case "Online": return "Online"
        case "PublicHoliday": return "Holiday"
        case "SpecialEvent": return "Event"
        default: return "Class"
        }
    }
}

struct EventRow: View {
    let event: CampusEvent
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout =
            size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
        layout {
            if size.isAccessibilitySize {
                Text(event.start, format: .dateTime.weekday(.wide).day().month(.wide))
                if event.marker {
                    Text("All day")
                } else {
                    Text(event.start..<event.end, format: .interval.hour().minute())
                }
            } else {
                VStack(alignment: .trailing, spacing: 4) {
                    Text(event.start, format: .dateTime.day()).font(.title2.bold())
                    Text(event.start, format: .dateTime.weekday(.abbreviated))
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                .monospacedDigit().frame(minWidth: 38, alignment: .trailing)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(event.title).font(.headline).foregroundStyle(.primary)
                if !event.room.isEmpty { Label(event.room, systemImage: "mappin.and.ellipse") }
                if !event.professor.isEmpty { Label(event.professor, systemImage: "person") }
                if !event.start.sameDay(event.end) {
                    Text(event.start..<event.end, format: .interval.day().month())
                }
            }
            .font(.subheadline).foregroundStyle(.secondary)
            .padding(.leading, 13)
            .overlay(alignment: .leading) { Capsule().fill(event.color).frame(width: 4) }
            .frame(maxWidth: .infinity, alignment: .leading)
            if event.minutes != nil { Image(systemName: "bell.fill").foregroundStyle(.secondary) }
        }
        .padding(.vertical, 7).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct EventDetail: View {
    let event: CampusEvent
    let allowReminder: Bool
    @EnvironmentObject private var campus: CampusService
    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 0
    @State private var recurring = false
    @State private var saving = false
    @State private var hiding = false
    @State private var customMinutes = 15
    private static let offsets = [5, 10, 15, 20, 30, 45, 60]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(event.title).font(.title2.bold())
                    Text(event.start, format: .dateTime.weekday(.wide).day().month(.wide).year())
                    if !event.start.sameDay(event.end) {
                        Text(event.end, style: .date)
                    } else if !event.marker {
                        HStack {
                            Text(event.start, style: .time)
                            Text("–")
                            Text(event.end, style: .time)
                        }
                    }
                    if !event.room.isEmpty { Label(event.room, systemImage: "mappin.and.ellipse") }
                    if !event.professor.isEmpty { Label(event.professor, systemImage: "person") }
                    if !event.details.isEmpty { Text(event.details).textSelection(.enabled) }
                }
                if allowReminder && !event.marker && (event.start > Date() || event.minutes != nil) {
                    Section {
                        Picker("Alert", selection: $minutes) {
                            Text("None").tag(0)
                            ForEach(Self.offsets, id: \.self) { value in
                                Text(Duration.seconds(value * 60).formatted(.units(allowed: [.minutes]))).tag(
                                    value)
                            }
                            Text("Custom").tag(-1)
                        }
                        if minutes == -1 {
                            Stepper(value: $customMinutes, in: 1...1440) {
                                Text(Duration.seconds(customMinutes * 60).formatted(.units(allowed: [.minutes])))
                            }
                        }
                        if minutes != 0 { Toggle("Every class with this title", isOn: $recurring) }
                    } header: {
                        Text("Remind me before class")
                    }
                }
                if allowReminder {
                    Button("Hide class", role: .destructive) { hiding = true }
                        .disabled(saving)
                }
            }
            .confirmationDialog(
                "Hide all classes with this title?", isPresented: $hiding, titleVisibility: .visible
            ) {
                if event.minutes != nil {
                    Button("Hide and keep reminder") { hide(removeReminder: false) }
                    Button("Hide and remove reminder", role: .destructive) { hide(removeReminder: true) }
                } else {
                    Button("Hide class", role: .destructive) { hide(removeReminder: false) }
                }
            }
            .navigationTitle(event.kind).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { save() }.disabled(saving)
                }
            }
            .onAppear {
                if let offset = event.minutes {
                    minutes = Self.offsets.contains(offset) ? offset : -1
                    customMinutes = offset
                }
                recurring = event.recurring
            }
        }.campusAlerts(campus)
    }

    private func hide(removeReminder: Bool) {
        saving = true
        Task {
            if await campus.send("hide", ["id": event.id, "removeReminder": removeReminder]) { dismiss() }
            saving = false
        }
    }

    private func save() {
        let offset = minutes == -1 ? customMinutes : minutes
        guard offset != (event.minutes ?? 0) || recurring != event.recurring else {
            dismiss()
            return
        }
        saving = true
        Task {
            if await campus.send("reminder", ["id": event.id, "minutes": offset, "recurring": recurring]) {
                dismiss()
            }
            saving = false
        }
    }
}
