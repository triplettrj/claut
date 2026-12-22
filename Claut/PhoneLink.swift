import Foundation
import WatchConnectivity

/// Takes questions from the watch and sends the conversation back.
@MainActor
final class PhoneLink: NSObject, WCSessionDelegate {
    static let shared = PhoneLink()

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    private var payload: [String: Any] {
        Link.encode(ThreadSnapshot(isSetUp: Settings.shared.isSetUp, messages: ChatStore.shared.messages))
    }

    func push() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        try? session.updateApplicationContext(payload)
        // The context can lag, so an open watch app also gets a direct message.
        if session.isReachable { session.sendMessage(payload, replyHandler: nil, errorHandler: { _ in }) }
    }

    private func receive(_ message: [String: Any]) {
        guard let id = message[Link.askID] as? String, let text = message[Link.askText] as? String else { return }
        ChatStore.shared.send(text, id: id, date: message[Link.askDate] as? Date ?? Date(), origin: .watch)
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in push() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in push() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        // The person switched to another watch.
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        Task { @MainActor in
            receive(message)
            replyHandler(payload)
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in receive(userInfo) }
    }
}
