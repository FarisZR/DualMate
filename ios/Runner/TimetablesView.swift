import SwiftUI

struct SourceForm {
    var type = "Rapla"
    var url = ""
    var username = ""
    var password = ""
    var label = ""
    var complete: Bool {
        switch type {
        case "None": return true
        case "Dualis": return !username.isEmpty && !password.isEmpty
        default: return !url.isEmpty
        }
    }
    var arguments: [String: Any] {
        ["type": type, "url": url, "username": username, "password": password, "label": label]
    }
}

struct SourceFields: View {
    @Binding var source: SourceForm
    let primary: Bool
    let canSkip: Bool
    var body: some View {
        Section {
            Picker("Timetable", selection: $source.type) {
                Text("Rapla").tag("Rapla")
                Text("iCal").tag("Ical")
                if primary { Text("Dualis").tag("Dualis") }
                if canSkip { Text("Set up later").tag("None") }
            }
            if source.type == "Dualis" {
                CredentialsFields(username: $source.username, password: $source.password)
            } else if source.type != "None" {
                TextField("Timetable link", text: $source.url)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
        } footer: {
            switch source.type {
            case "Rapla": Text("Open your course in Rapla and paste the calendar link here.")
            case "Ical": Text("Paste the subscription link to your iCal calendar.")
            case "Dualis": Text("DualMate saves your login in Keychain to refresh your timetable.")
            default: EmptyView()
            }
        }
    }
}

struct TimetablesView: View {
    @EnvironmentObject private var campus: CampusService
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var opened = false
    @State private var removing: Editor.Source?

    var body: some View {
        NavigationStack {
            List {
                if opened, let editor = campus.editor {
                    ForEach(editor.sources) { source in
                        sourceSection(source, primary: source.id == editor.sources.first?.id)
                    }
                    NavigationLink {
                        EditSource(primary: editor.sources.isEmpty)
                    } label: {
                        Label("Add timetable", systemImage: "plus")
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .disabled(busy)
            .navigationTitle("Timetables")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { act(["action": "save"]) }
                        .disabled(!opened || busy || campus.editor?.dirty != true)
                }
            }
            .task { opened = await campus.send("edit", ["action": "open"]) }
            .alert(
                "Remove timetable?",
                isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                presenting: removing
            ) { source in
                Button("Remove", role: .destructive) { act(["action": "remove", "id": source.id]) }
                Button("Cancel", role: .cancel) {}
            }
        }
        .interactiveDismissDisabled(busy || campus.editor?.dirty == true)
        .campusAlerts(campus)
    }

    private func sourceSection(_ source: Editor.Source, primary: Bool) -> some View {
        Section {
            NavigationLink {
                EditSource(primary: primary, replacing: source)
            } label: {
                Text(source.name).font(.headline)
            }
            ForEach(source.modules, id: \.title) { module in
                Toggle(
                    module.title,
                    isOn: Binding(
                        get: { module.selected },
                        set: { enabled in
                            act(["action": "toggle", "id": source.id, "title": module.title, "selected": enabled])
                        }))
            }
            Button("Refresh classes") { act(["action": "refresh", "id": source.id]) }
            Button("Remove timetable", role: .destructive) { removing = source }
        } header: {
            if primary { Text("Main timetable") } else { Text("Additional timetable") }
        }
    }

    private func act(_ args: [String: Any]) {
        busy = true
        Task {
            let success = await campus.send("edit", args)
            busy = false
            if success && args["action"] as? String == "save" { dismiss() }
        }
    }
}

private struct EditSource: View {
    let primary: Bool
    var replacing: Editor.Source?
    private var nameOnly: Bool {
        guard let replacing else { return false }
        return source.type == replacing.type && source.label != replacing.name
            && source.url.isEmpty && source.username.isEmpty && source.password.isEmpty
    }
    @EnvironmentObject private var campus: CampusService
    @Environment(\.dismiss) private var dismiss
    @State private var source = SourceForm()
    @State private var busy = false

    var body: some View {
        Form {
            TextField("Name (optional)", text: $source.label)
            SourceFields(source: $source, primary: primary, canSkip: false)
            if busy { ProgressView() }
        }
        .navigationTitle("Timetable")
        .navigationBarBackButtonHidden(busy)
        .onAppear {
            if let replacing {
                source.label = replacing.name
                source.type = replacing.type
            }
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    var args = source.arguments
                    args["action"] = nameOnly ? "rename" : "put"
                    args["id"] = replacing?.id
                    busy = true
                    Task {
                        if await campus.send("edit", args) { dismiss() }
                        busy = false
                    }
                }.disabled((!source.complete && !nameOnly) || busy)
            }
        }
    }
}
