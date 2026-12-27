import SwiftUI

struct ScheduleView: View {
    let settings: CampusSettings
    @Environment(\.horizontalSizeClass) private var widthClass
    @EnvironmentObject private var campus: CampusService
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var selected: CampusEvent?
    @State private var editing = false
    @State private var showingSettings = false
    private var monday: Date { campus.scheduleDay.monday }

    var body: some View {
        Group {
            if settings.configured {
                VStack(spacing: 0) {
                    if widthClass == .regular { header }
                    GeometryReader { geometry in
                        let bottom = geometry.safeAreaInsets.bottom
                        WeekPager(day: $campus.scheduleDay, height: geometry.size.height + bottom) {
                            page($0, bottomInset: bottom)
                        }
                        .ignoresSafeArea(.container, edges: .bottom)
                    }
                }
            } else {
                ContentUnavailableView {
                    Label("Add a timetable", systemImage: "calendar.badge.plus")
                } description: {
                    Text("Connect Rapla, iCal or Dualis to see your classes.")
                } actions: {
                    Button("Set up timetable") { editing = true }.buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(widthClass == .regular ? Text(verbatim: "") : title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if settings.configured && widthClass != .regular {
                if !monday.sameDay(Date().monday) {
                    ToolbarItem(placement: .topBarLeading) { today }
                }
                // The same as a swipe, for students who can't make the gesture.
                ToolbarTitleMenu { nextWeek; previousWeek }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if settings.configured {
                    Button("Timetables", systemImage: "slider.horizontal.3") { editing = true }
                }
                Button("Settings", systemImage: "gearshape") { showingSettings = true }
            }
        }
        .task(id: monday) {
            if settings.configured { await campus.send("week", ["day": monday.millis]) }
        }
        .onChange(of: settings.configured) { _, configured in
            if configured { campus.perform("week", ["day": monday.millis]) }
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

    private var title: Text {
        settings.configured ? Text(monday, format: .dateTime.month(.wide).year()) : Text("Schedule")
    }

    // The tab bar takes the place of the title on iPad.
    private var header: some View {
        HStack(spacing: 20) {
            title.font(.title.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            previousWeek.labelStyle(.iconOnly)
            today
            nextWeek.labelStyle(.iconOnly)
        }
        .padding(.horizontal).padding(.vertical, 8)
    }

    private var today: some View {
        Button("Today") { campus.scheduleDay = Date() }
    }

    private var previousWeek: some View {
        Button("Previous week", systemImage: "chevron.left") { move(-7) }
    }

    private var nextWeek: some View {
        Button("Next week", systemImage: "chevron.right") { move(7) }
    }

    private func move(_ days: Int) {
        campus.scheduleDay = campus.scheduleDay.adding(days: days)
    }

    @ViewBuilder
    private func page(_ start: Date, bottomInset: CGFloat) -> some View {
        let week = campus.week(starting: start)
        Group {
            if textSize.isAccessibilitySize {
                agenda(week).contentMargins(.bottom, bottomInset, for: .scrollContent)
            } else {
                WeekGrid(week: week, bottomInset: bottomInset) {
                    selected = $0
                } notices: {
                    notices(week)
                }
            }
        }
        .overlay {
            if week.events.isEmpty && !week.failed {
                if week.loading {
                    ProgressView()
                } else {
                    ContentUnavailableView("No classes", systemImage: "sun.max").fixedSize()
                }
            }
        }
    }

    // A column is too narrow for large text, so list the week instead.
    private func agenda(_ week: Week) -> some View {
        List {
            notices(week)
            ForEach(week.events) { event in
                Button {
                    selected = event
                } label: {
                    EventRow(event: event)
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.plain)
        .refreshable { await campus.send("refreshWeek") }
    }

    @ViewBuilder
    private func notices(_ week: Week) -> some View {
        if week.failed { RefreshNotice { campus.perform("refreshWeek") }.padding(8) }
        if week.paused {
            Button("Reminders paused", systemImage: "bell.slash") { campus.error = CampusError(id: "permission") }
                .font(.callout).padding(8)
        }
        if let rename = week.renames.first { renameReview(rename).padding() }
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
        case "Online": return .teal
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
    func touches(_ day: Date) -> Bool { start < day.adding(days: 1) && end > day }
    func elapsed(at now: Date) -> Double {
        min(1, max(0, now.timeIntervalSince(start) / max(1, end.timeIntervalSince(start))))
    }
}

struct EventRow: View {
    let event: CampusEvent
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if !size.isAccessibilitySize {
                VStack(spacing: 0) {
                    Text(event.start, format: .dateTime.weekday(.abbreviated))
                        .font(.caption).foregroundStyle(Color.secondary)
                    Text(event.start, format: .dateTime.day())
                        .font(.title2.monospacedDigit()).foregroundStyle(Color.primary)
                }
                .frame(width: 38)
            }
            VStack(alignment: .leading, spacing: 3) {
                if size.isAccessibilitySize {
                    Text(event.start, format: .dateTime.weekday(.wide).day().month(.wide))
                }
                // A plain button's style would turn .primary into the row's gray.
                Text(event.title).font(.headline).foregroundStyle(Color.primary)
                when
                if !place.isEmpty { Text(place) }
            }
            .font(.subheadline).foregroundStyle(Color.secondary)
            .padding(.leading, 12)
            .overlay(alignment: .leading) { Capsule().fill(event.color).frame(width: 4) }
            .frame(maxWidth: .infinity, alignment: .leading)
            if event.minutes != nil { Image(systemName: "bell.fill").foregroundStyle(Color.secondary) }
        }
        .padding(.vertical, 4).contentShape(Rectangle())
        .alignmentGuide(.listRowSeparatorLeading) { _ in size.isAccessibilitySize ? 0 : 50 }
        .accessibilityElement(children: .combine)
    }

    private var place: String {
        [event.room, event.professor].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // Name the exams. Color alone doesn't reach every student.
    private var when: Text {
        let time = event.hours
        return event.type == "Exam" ? Text(event.kind).bold() + Text(" · ") + time : time
    }
}

extension CampusEvent {
    var hours: Text {
        if !start.sameDay(end) { return Text(start..<end, format: .interval.day().month()) }
        return marker ? Text("All day") : Text(start..<end, format: .interval.hour().minute())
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
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title).font(.title2.bold())
                        Text(event.start, format: .dateTime.weekday(.wide).day().month(.wide).year())
                        event.hours
                    }
                    .foregroundStyle(Color.primary).padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                    if !event.room.isEmpty { LabeledContent("Room", value: event.room) }
                    if !event.professor.isEmpty { LabeledContent("Lecturer", value: event.professor) }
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
