import Foundation
import WatchConnectivity
import WatchKit

/// The watch's copy of the conversation. The iPhone owns it and does the talking to Claude.
@MainActor
final class WatchModel: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = WatchModel()

    enum Route: String { case open, talk, dictate }

    @Published private(set) var isSetUp = true
    @Published private(set) var synced: [ChatMessage] = []
    /// Asked here and not yet confirmed by the iPhone.
    @Published private(set) var outgoing: [ChatMessage] = []
    @Published var route: Route?

    var messages: [ChatMessage] { synced + outgoing }

    func activate() {
        #if DEBUG
        // Screenshots without an iPhone: launch with `-sampleThread <base64 ThreadSnapshot JSON>`.
        if let sample = UserDefaults.standard.string(forKey: "sampleThread").flatMap({ Data(base64Encoded: $0) }) {
            apply(try? JSONDecoder().decode(ThreadSnapshot.self, from: sample))
            return
        }
        #endif
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    @discardableResult
    func ask(_ text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let message = ChatMessage(id: UUID().uuidString, role: .user, text: text, date: Date(), origin: .watch, status: .queued)
        outgoing.append(message)
        WKInterfaceDevice.current().play(.click)
        let payload = Link.ask(id: message.id, text: text, date: message.date)
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else {
            session.transferUserInfo(payload)
            return message.id
        }
        session.sendMessage(payload) { reply in
            let snapshot = Link.decode(reply)
            Task { @MainActor in self.apply(snapshot) }
        } errorHandler: { _ in
            // The iPhone ignores a question it already has, so sending it again this way is safe.
            WCSession.default.transferUserInfo(payload)
        }
        return message.id
    }

    func refresh() {
        guard WCSession.default.activationState == .activated, WCSession.default.isReachable else { return }
        WCSession.default.sendMessage([Link.refresh: true]) { reply in
            let snapshot = Link.decode(reply)
            Task { @MainActor in self.apply(snapshot) }
        } errorHandler: { _ in }
    }

    /// The reply to a question, once there is one. A failed question returns its problem.
    func answer(to id: String) -> String? {
        guard let index = synced.firstIndex(where: { $0.id == id }) else { return nil }
        if synced[index].status == .failed { return synced[index].problem }
        guard synced[index].status == .done, index + 1 < synced.count, synced[index + 1].role == .assistant else { return nil }
        return synced[index + 1].text
    }

    private func apply(_ snapshot: ThreadSnapshot?) {
        guard let snapshot else { return }
        let hadReplies = Set(synced.filter { $0.role == .assistant }.map(\.id))
        let isFirst = synced.isEmpty
        isSetUp = snapshot.isSetUp
        synced = snapshot.messages
        outgoing.removeAll { message in synced.contains { $0.id == message.id } }
        let hasNewReply = synced.contains { $0.role == .assistant && !hadReplies.contains($0.id) }
        if hasNewReply, !isFirst, WKApplication.shared().applicationState == .active {
            WKInterfaceDevice.current().play(.notification)
        }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let snapshot = Link.decode(session.receivedApplicationContext)
        Task { @MainActor in
            apply(snapshot)
            refresh()
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in refresh() }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        let snapshot = Link.decode(context)
        Task { @MainActor in apply(snapshot) }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let snapshot = Link.decode(message)
        Task { @MainActor in apply(snapshot) }
    }
}
