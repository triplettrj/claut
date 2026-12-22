import SwiftUI

struct ThreadView: View {
    @EnvironmentObject private var model: WatchModel
    @State private var isTalking = false

    var body: some View {
        // Swapped in place: dictation can't open on top of a cover.
        Group {
            if isTalking { TalkView { isTalking = false } } else { conversation }
        }
        .onChange(of: model.route) { _, route in follow(route) }
        .onAppear { follow(model.route) }
    }

    private var conversation: some View {
        NavigationStack {
            Group {
                if !model.isSetUp {
                    ScrollView { Text("Open \(appName) on your iPhone to finish setting up.").padding() }
                } else if model.messages.isEmpty {
                    ScrollView { Text("Tap the microphone and ask for something. Your watch taps you when Claude answers.").padding() }
                } else {
                    thread
                }
            }
            .navigationTitle(appName)
            .toolbar {
                if model.isSetUp {
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("Talk", systemImage: "waveform") { isTalking = true }
                        Button("Dictate", systemImage: "mic.fill", action: dictate)
                            .controlSize(.large)
                    }
                }
            }
        }
    }

    private var thread: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(model.messages) { WatchRow(message: $0) }
                }
            }
            .defaultScrollAnchor(.bottom)
            .onChange(of: model.messages.last?.id) { _, id in
                // Start a long answer at its first line.
                if let id { withAnimation { proxy.scrollTo(id, anchor: .top) } }
            }
        }
    }

    private func follow(_ route: WatchModel.Route?) {
        guard let route else { return }
        model.route = nil
        guard model.isSetUp else { return }
        // Let the screen appear before presenting over it.
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            switch route {
            case .open: break
            case .talk: isTalking = true
            case .dictate:
                isTalking = false
                dictate()
            }
        }
    }

    private func dictate() {
        Dictation.listen { if let text = $0 { model.ask(text) } }
    }
}

struct WatchRow: View {
    let message: ChatMessage

    var body: some View {
        let isUser = message.role == .user
        VStack(alignment: isUser ? .trailing : .leading, spacing: 3) {
            Text(message.text)
                .foregroundStyle(isUser ? .black : .white)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(isUser ? Color.accentColor : Color(white: 0.17), in: RoundedRectangle(cornerRadius: 13))
            if let first = message.sources.first {
                Text("From \(first.host)" + (message.sources.count > 1 ? " and others" : ""))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if let note {
                Text(note).font(.footnote).foregroundStyle(message.status == .failed ? .red : .secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        .padding(isUser ? .leading : .trailing, 14)
    }

    private var note: String? {
        switch message.status {
        case .queued: "Sending to your iPhone"
        case .working: "Claude is working"
        case .failed: message.problem
        case .done: nil
        }
    }
}
