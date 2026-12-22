import SwiftUI

struct ChatView: View {
    @EnvironmentObject private var store: ChatStore
    @State private var draft = ""
    @State private var showsSettings = false
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(store.messages) { MessageRow(message: $0) }
                    }
                    .padding(16)
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .overlay { if store.messages.isEmpty { empty } }
                .onChange(of: store.messages.last) { _, last in
                    if let last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                }
            }
            .safeAreaInset(edge: .bottom) { composer }
            .navigationTitle(appName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showsSettings = true }
                }
            }
            .sheet(isPresented: $showsSettings) { SettingsView() }
        }
    }

    private var empty: some View {
        ContentUnavailableView {
            Text("Ask your first question")
        } description: {
            Text("Type it here, or open \(appName) on your Apple Watch and speak. Try “Remind me to call the dentist at 3.”")
        }
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Ask Claude", text: $draft, axis: .vertical)
                .lineLimit(1...6)
                .focused($isTyping)
                .padding(.horizontal, 16).padding(.vertical, 11)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 22))
            Button("Send", systemImage: "arrow.up.circle.fill", action: send)
                .labelStyle(.iconOnly)
                .font(.system(size: 34))
                .frame(width: 44, height: 44)
                .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(.bar)
    }

    private func send() {
        store.send(draft)
        draft = ""
    }
}

struct MessageRow: View {
    let message: ChatMessage
    @EnvironmentObject private var store: ChatStore

    var body: some View {
        let isUser = message.role == .user
        VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
            Text(message.text)
                .textSelection(.enabled)
                .foregroundStyle(isUser ? Color(.systemBackground) : .primary)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(isUser ? Color.accentColor : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            if !message.sources.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(message.sources, id: \.self) { source in
                        if let url = URL(string: source.url) {
                            SwiftUI.Link(destination: url) {
                                Text("\(source.title) (\(source.host))").lineLimit(1)
                            }
                        }
                    }
                }
                .font(.footnote).padding(.horizontal, 14)
            }
            status
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        .padding(isUser ? .leading : .trailing, 40)
    }

    @ViewBuilder private var status: some View {
        switch message.status {
        case .queued:
            note("Waiting for the question before it")
        case .working:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                note("Claude is working")
                Button("Stop") { store.stop() }.font(.footnote)
            }
        case .failed:
            VStack(alignment: .trailing, spacing: 4) {
                Text(message.problem ?? "Something went wrong.").font(.footnote).foregroundStyle(.red)
                    .multilineTextAlignment(.trailing)
                Button("Try again") { store.retry(message.id) }.font(.footnote)
            }
        case .done:
            if message.role == .user, message.origin == .checkIn {
                note("Daily check-in")
            } else if message.role == .user, message.origin == .watch {
                note("From your watch")
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.footnote).foregroundStyle(.secondary)
    }
}
