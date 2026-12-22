import SwiftUI
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var settings: Settings
    @EnvironmentObject private var store: ChatStore
    @Environment(\.dismiss) private var dismiss
    @State private var confirmsClear = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Model", selection: $settings.model) {
                        ForEach(ClaudeModel.allCases) { model in
                            Text(model.name).tag(model)
                        }
                    }
                    NavigationLink("API key") { KeyView() }
                } header: {
                    Text("Claude")
                } footer: {
                    Text(settings.model.note + ".")
                }
                Section {
                    TextField("Where you live, who people are, how you like answers", text: $settings.about, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("About you")
                } footer: {
                    Text("Sent to Claude with every question.")
                }
                Section {
                    NavigationLink("Daily check-ins") { CheckInsView() }
                    NavigationLink("Reminders") { RemindersView() }
                    NavigationLink("Connections") { ConnectionsView() }
                }
                Section("On your watch") {
                    Text("Touch and hold your watch face, tap Edit, and swipe to the complications. Look for \(appName) to add Open, Talk or Dictate.")
                }
                Section {
                    Button("Clear conversation", role: .destructive) { confirmsClear = true }
                        .disabled(store.messages.isEmpty)
                } footer: {
                    Text("\(appName) is an independent app. It isn't made or endorsed by Anthropic.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Clear the conversation on your iPhone and watch? You can't undo this.",
                                isPresented: $confirmsClear, titleVisibility: .visible) {
                Button("Clear conversation", role: .destructive) { store.clear() }
            }
        }
    }
}

struct CheckInsView: View {
    @EnvironmentObject private var settings: Settings
    @State private var prompt = ""
    @State private var time = Calendar.current.date(bySettingHour: 8, minute: 0, second: 0, of: Date()) ?? Date()

    var body: some View {
        Form {
            if !settings.checkIns.isEmpty {
                Section {
                    ForEach($settings.checkIns) { $checkIn in
                        Toggle(isOn: $checkIn.isOn) {
                            Text(checkIn.prompt)
                            Text(label(checkIn)).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { settings.checkIns.remove(atOffsets: $0) }
                }
            }
            Section {
                TextField("What's the weather today, and do I need a jacket?", text: $prompt, axis: .vertical)
                DatePicker("Around", selection: $time, displayedComponents: .hourAndMinute)
                Button("Add check-in", action: add)
                    .disabled(prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } header: {
                Text("New check-in")
            } footer: {
                Text("Claude answers this every day without you asking. iOS picks the exact moment, so it can arrive late, or wait until you next open the app. Each one uses your API account.")
            }
        }
        .navigationTitle("Daily check-ins")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: settings.checkIns) { CheckInRunner.schedule() }
    }

    private func label(_ checkIn: CheckIn) -> String {
        let date = Calendar.current.date(bySettingHour: checkIn.hour, minute: checkIn.minute, second: 0, of: Date()) ?? Date()
        return "Around " + date.formatted(date: .omitted, time: .shortened)
    }

    private func add() {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: time)
        settings.checkIns.append(CheckIn(prompt: prompt.trimmingCharacters(in: .whitespacesAndNewlines),
                                         hour: parts.hour ?? 8, minute: parts.minute ?? 0))
        prompt = ""
    }
}

struct RemindersView: View {
    @State private var reminders: [UNNotificationRequest] = []

    var body: some View {
        List {
            ForEach(reminders, id: \.identifier) { reminder in
                VStack(alignment: .leading) {
                    Text(reminder.content.body)
                    if let date = (reminder.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() {
                        Text(date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { offsets in
                UNUserNotificationCenter.current().removePendingNotificationRequests(
                    withIdentifiers: offsets.map { reminders[$0].identifier })
                reminders.remove(atOffsets: offsets)
            }
        }
        .overlay {
            if reminders.isEmpty {
                ContentUnavailableView("No reminders", systemImage: "bell",
                                       description: Text("Ask Claude to remind you of something and it shows up here."))
            }
        }
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            reminders = await UNUserNotificationCenter.current().pendingNotificationRequests()
                .filter { $0.identifier.hasPrefix(Notifier.reminderPrefix) }
        }
    }
}

struct ConnectionsView: View {
    @EnvironmentObject private var settings: Settings
    @State private var name = ""
    @State private var url = ""
    @State private var token = ""

    private var isReady: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && Connection.isValid(url: url.trimmingCharacters(in: .whitespaces))
    }

    var body: some View {
        Form {
            if !settings.connections.isEmpty {
                Section {
                    ForEach(settings.connections) { connection in
                        VStack(alignment: .leading) {
                            Text(connection.name)
                            Text(connection.url).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .onDelete(perform: settings.removeConnections)
                }
            }
            Section {
                TextField("Name", text: $name)
                TextField("https://example.com/mcp", text: $url)
                    .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                SecureField("Access token, if it needs one", text: $token)
                Button("Add connection", action: add).disabled(!isReady)
            } header: {
                Text("New connection")
            } footer: {
                Text("Connect a service through its remote MCP server and Claude can look things up and take actions there with the access you give it. Your token goes to Anthropic, which contacts the service for you. Only add servers you trust.")
            }
        }
        .navigationTitle("Connections")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func add() {
        settings.add(Connection(name: name.trimmingCharacters(in: .whitespaces), url: url.trimmingCharacters(in: .whitespaces)),
                     token: token.trimmingCharacters(in: .whitespacesAndNewlines))
        (name, url, token) = ("", "", "")
    }
}
