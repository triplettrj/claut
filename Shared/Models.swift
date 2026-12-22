import Foundation

struct Source: Codable, Hashable {
    var title: String
    var url: String

    var host: String {
        let host = URL(string: url)?.host ?? url
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

struct ChatMessage: Codable, Identifiable, Equatable {
    enum Role: String, Codable { case user, assistant }
    enum Origin: String, Codable { case phone, watch, checkIn }
    /// Only user messages move through queued, working and failed. Replies are always done.
    enum Status: String, Codable { case queued, working, done, failed }

    var id: String
    var role: Role
    var text: String
    var date: Date
    var origin: Origin = .phone
    var status: Status = .done
    var problem: String?
    var sources: [Source] = []
}

/// What the iPhone shares with the watch.
struct ThreadSnapshot: Codable, Equatable {
    var isSetUp: Bool
    var messages: [ChatMessage]

    static let maxMessages = 20
    static let maxCharacters = 1_500

    init(isSetUp: Bool, messages: [ChatMessage]) {
        self.isSetUp = isSetUp
        self.messages = messages.suffix(Self.maxMessages).map { message in
            var copy = message
            if copy.text.count > Self.maxCharacters {
                copy.text = String(copy.text.prefix(Self.maxCharacters)) + "… The rest is on your iPhone."
            }
            copy.sources = Array(copy.sources.prefix(3))
            return copy
        }
    }
}

/// Keys for the dictionaries that travel over WatchConnectivity.
enum Link {
    static let askID = "askID"
    static let askText = "askText"
    static let askDate = "askDate"
    static let refresh = "refresh"
    static let thread = "thread"

    static func ask(id: String, text: String, date: Date) -> [String: Any] {
        [askID: id, askText: text, askDate: date]
    }

    static func encode(_ snapshot: ThreadSnapshot) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(snapshot) else { return [:] }
        return [thread: data]
    }

    static func decode(_ payload: [String: Any]) -> ThreadSnapshot? {
        guard let data = payload[thread] as? Data else { return nil }
        return try? JSONDecoder().decode(ThreadSnapshot.self, from: data)
    }
}
