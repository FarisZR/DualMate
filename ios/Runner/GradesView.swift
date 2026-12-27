import SwiftUI

struct CredentialsFields: View {
    @Binding var username: String
    @Binding var password: String

    var body: some View {
        TextField("DHBW email", text: $username)
            .textContentType(.username).keyboardType(.emailAddress)
            .textInputAutocapitalization(.never).autocorrectionDisabled()
        SecureField("Password", text: $password).textContentType(.password)
    }
}

struct GradesView: View {
    @EnvironmentObject private var campus: CampusService
    @State private var username = ""
    @State private var password = ""
    @State private var remember = false
    @State private var all = true
    @State private var confirming = false

    var body: some View {
        Group {
            switch campus.grades?.state {
            case "LoggedIn":
                if let grades = campus.grades { results(grades) }
            case "LoggedOut", "LoginFailed": signIn
            default: ProgressView()
            }
        }
        .navigationTitle("Grades")
        .task { await campus.send("grades") }
    }

    private var signIn: some View {
        Form {
            Section {
                CredentialsFields(username: $username, password: $password)
                Toggle("Remember login", isOn: $remember)
            } header: {
                Text("Dualis")
            } footer: {
                Text("Sign in to see your modules and exam results. Saved logins are stored in Keychain.")
            }
            Button("Sign in") {
                let args: [String: Any] = ["username": username, "password": password, "remember": remember]
                password = ""
                campus.perform("login", args)
            }.disabled(username.isEmpty || password.isEmpty)
        }
    }

    private func results(_ grades: Grades) -> some View {
        List {
            if grades.failed { RefreshNotice { campus.perform("grades", ["force": true]) } }
            if let gpa = grades.gpa {
                Section {
                    HStack(alignment: .top, spacing: 20) {
                        metric("Average", gpa)
                        if let main = grades.mainGpa { metric("Core modules", main) }
                        if let credits = grades.credits, (grades.total ?? 0) <= 0 { metric("Credits", credits) }
                    }
                    .padding(.vertical, 6)
                    if let total = grades.total, let credits = grades.credits, total > 0 {
                        ProgressView(value: min(credits, total), total: total) {
                            Text("Study progress")
                        } currentValueLabel: {
                            Text(credits.formatted() + " / " + total.formatted() + " ECTS")
                        }
                    }
                }
            }
            Section {
                Picker(
                    "Semester",
                    selection: Binding(
                        get: { all ? "" : grades.semester },
                        set: { name in
                            all = name.isEmpty
                            if !all { campus.perform("semester", ["name": name]) }
                        })
                ) {
                    Text("All modules").tag("")
                    ForEach(grades.semesters, id: \.self) { name in Text(name).tag(name) }
                }
                ForEach(all ? grades.all : grades.modules) { module in
                    NavigationLink {
                        ModuleDetail(module: module)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(module.name).font(.headline)
                                Text(module.id + " · " + module.credits + " ECTS").font(.caption).foregroundStyle(
                                    .secondary)
                            }
                            Spacer()
                            GradeValue(grade: module.grade, state: module.state)
                        }.padding(.vertical, 4)
                    }
                }
                if grades.loading { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .refreshable { await campus.send("grades", ["force": true]) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    confirming = true
                } label: {
                    Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .confirmationDialog("Sign out of Dualis?", isPresented: $confirming, titleVisibility: .visible) {
                    Button("Sign out", role: .destructive) { campus.perform("logout") }
                } message: {
                    Text("A Dualis timetable will keep using its saved login.")
                }
            }
        }
    }

    private func metric(_ title: LocalizedStringKey, _ value: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(value, format: .number.precision(.fractionLength(0...2))).font(.title.bold())
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GradeValue: View {
    let grade, state: String
    // Dualis writes 1,7 in both languages.
    private var localized: String {
        Double(grade.replacingOccurrences(of: ",", with: "."))?.formatted(.number.precision(.fractionLength(1))) ?? grade
    }
    var body: some View {
        Group {
            if !grade.isEmpty {
                Text(localized).font(.headline.monospacedDigit())
            } else if state == "Passed" {
                Text("Passed")
            } else if state == "Failed" {
                Text("Failed")
            } else {
                Text("Pending").foregroundStyle(.secondary)
            }
        }.font(.subheadline)
    }
}

private struct ModuleDetail: View {
    let module: Grades.Module
    var body: some View {
        List {
            Section {
                Text(module.name).font(.title2.bold())
                LabeledContent("Credits", value: module.credits)
                HStack {
                    Text("Grade")
                    Spacer()
                    GradeValue(grade: module.grade, state: module.state)
                }
            }
            Section("Exams") {
                ForEach(module.exams.indices, id: \.self) { index in
                    let exam = module.exams[index]
                    LabeledContent {
                        GradeValue(grade: exam.grade, state: exam.state)
                    } label: {
                        Text(exam.name)
                        Text(exam.semester)
                    }
                }
                if module.exams.isEmpty { Text("No information available") }
            }
        }.navigationTitle(module.id).navigationBarTitleDisplayMode(.inline)
    }
}
