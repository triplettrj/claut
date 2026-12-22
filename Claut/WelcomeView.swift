import SwiftUI

/// First run: what the app does, permission to send messages to Anthropic, then the API key.
struct WelcomeView: View {
    @EnvironmentObject private var settings: Settings

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Ask from your wrist").font(.largeTitle.bold())
                        Text("Raise your Apple Watch, say what you need, and get on with your day. Your watch taps you when the answer is ready.")
                            .font(.title3).foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Where your messages go").font(.headline)
                        Text("\(appName) uses Claude, an AI model made by Anthropic. To answer you, this app sends Anthropic:")
                        VStack(alignment: .leading, spacing: 6) {
                            bullet("what you type or dictate, and recent messages")
                            bullet("anything you write under About You")
                            bullet("your time zone and the current time")
                            bullet("details of services you choose to connect")
                        }
                        Text("They go straight from your iPhone to Anthropic. The developer of \(appName) never receives them.")
                        SwiftUI.Link("Anthropic's privacy policy", destination: URL(string: "https://www.anthropic.com/legal/privacy")!)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    NavigationLink {
                        KeyView(isFirstRun: true)
                    } label: {
                        Text("Agree and continue").font(.headline).frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    Text("\(appName) is an independent app. It isn't made or endorsed by Anthropic.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24).padding(.vertical, 12)
                .background(.bar)
            }
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•").accessibilityHidden(true)
            Text(text)
        }
    }
}

struct KeyView: View {
    var isFirstRun = false
    @EnvironmentObject private var settings: Settings
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var isChecking = false
    @State private var problem: String?

    private var trimmed: String { key.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        Form {
            Section {
                SecureField("sk-ant-…", text: $key)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityLabel("Claude API key")
                    .onSubmit(check)
                if let problem { Text(problem).foregroundStyle(.red) }
            } header: {
                Text("Claude API key")
            } footer: {
                Text("The key is stored in this iPhone's keychain and is only ever sent to Anthropic. Anthropic bills your account for what you use, so set a monthly spend limit there. A Claude subscription doesn't include API use on every plan.")
            }
            Section {
                SwiftUI.Link("Get a key from the Claude Console", destination: URL(string: "https://platform.claude.com/settings/keys")!)
            }
            Section {
                Button(action: check) {
                    HStack {
                        Text(isChecking ? "Checking the key…" : "Save key")
                        if isChecking { Spacer(); ProgressView() }
                    }
                }
                .disabled(trimmed.isEmpty || isChecking)
            }
        }
        .navigationTitle(isFirstRun ? "Add your key" : "API key")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func check() {
        guard !trimmed.isEmpty, !isChecking else { return }
        isChecking = true
        problem = nil
        Task {
            defer { isChecking = false }
            do {
                let request = ClaudeAPI.request(path: "/v1/models?limit=1", key: trimmed)
                let (_, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 else {
                    problem = status == 401 ? "Anthropic doesn't recognize this key. Copy it again and make sure you have all of it."
                                            : "Anthropic couldn't check the key just now (error \(status)). Try again in a minute."
                    return
                }
            } catch {
                problem = "Couldn't reach Anthropic. Check your connection and try again."
                return
            }
            guard settings.setKey(trimmed) else {
                problem = "This iPhone couldn't save the key. Try again."
                return
            }
            if isFirstRun {
                await Notifier.requestPermission()
                settings.hasConsent = true
            } else {
                dismiss()
            }
        }
    }
}
