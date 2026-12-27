import SwiftUI

struct LocationPicker: View {
    let settings: CampusSettings
    @Binding var selection: String
    var body: some View {
        Picker("Location", selection: $selection) {
            ForEach(settings.locations) { item in
                Text(item.label).tag(item.id)
            }
        }.pickerStyle(.navigationLink)
    }
}

struct SetupView: View {
    let settings: CampusSettings
    @EnvironmentObject private var campus: CampusService
    @State private var source = SourceForm()
    @State private var location = ""
    @State private var saving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "calendar.badge.plus").font(.largeTitle).foregroundStyle(.tint)
                        Text("Your day at DHBW").font(.title2.bold())
                        Text("Choose a timetable and your canteen. You can change both later in Settings.")
                            .foregroundStyle(.secondary)
                    }.padding(.vertical, 6)
                }
                SourceFields(source: $source, primary: true, canSkip: true)
                Section("Canteen") { LocationPicker(settings: settings, selection: $location) }
                Section {
                    Button {
                        saving = true
                        Task {
                            var args = source.arguments
                            args["location"] = location
                            await campus.send("setup", args)
                            saving = false
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if saving { ProgressView() } else { Text("Continue").bold() }
                            Spacer()
                        }
                    }.disabled(!source.complete || saving)
                }
            }
            .navigationTitle("DualMate")
            .onAppear { if location.isEmpty { location = settings.location } }
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var campus: CampusService
    @State private var editing = false

    var body: some View {
        if let settings = campus.settings {
            form(settings)
        }
    }

    private func form(_ settings: CampusSettings) -> some View {
        Form {
            Section("Schedule") {
                Button {
                    editing = true
                } label: {
                    LabeledContent {
                        Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                    } label: {
                        Text("Timetables").foregroundStyle(Color.primary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Toggle("Shorten class names", isOn: campus.preference("prettify", settings.prettify))
                Toggle("Use DHmine for dates", isOn: campus.preference("dhMine", settings.dhMine))
            }
            Section("Canteen") {
                LocationPicker(settings: settings, selection: campus.preference("location", settings.location))
            }
            Section {
                Toggle("Schedule changes", isOn: campus.preference("notify", settings.notify))
                Toggle("Evening preview", isOn: campus.preference("summary", settings.summary))
            } header: {
                Text("Notifications")
            } footer: {
                Text("iOS decides when to refresh in the background. Set individual reminders in class details.")
            }
            Section {
                Picker("Appearance", selection: campus.preference("theme", settings.theme)) {
                    Text("System").tag("System")
                    Text("Light").tag("Light")
                    Text("Dark").tag("Dark")
                }
            }
            Section("DualMate") {
                LabeledContent(
                    "Version",
                    value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                Link("Source code and licenses", destination: URL(string: "https://github.com/FarisZR/DualMate")!)
                Link("Report a problem", destination: URL(string: "https://github.com/FarisZR/DualMate/issues")!)
            }
        }
        .navigationTitle("Settings")
        .sheet(isPresented: $editing) { TimetablesView() }
    }
}
