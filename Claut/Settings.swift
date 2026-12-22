import Foundation
import Security

/// A remote MCP server the person has added. Its token lives in the keychain.
struct Connection: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var url: String

    /// The API accepts only ASCII letters, digits, hyphens and underscores here.
    var serverName: String {
        let slug = name.lowercased().map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }
        return "\(String(slug.prefix(24)))-\(id.prefix(6).lowercased())"
    }

    static func isValid(url: String) -> Bool {
        guard let parts = URLComponents(string: url) else { return false }
        return parts.scheme == "https" && !(parts.host ?? "").isEmpty
    }
}

/// A question the app asks on its own once a day.
struct CheckIn: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var prompt: String
    var hour: Int
    var minute: Int
    var isOn = true
    var lastRun: Date?
    var created = Date()

    /// The most recent scheduled time at or before `now`.
    func lastDue(before now: Date, calendar: Calendar) -> Date? {
        calendar.nextDate(after: now.addingTimeInterval(1), matching: DateComponents(hour: hour, minute: minute, second: 0),
                          matchingPolicy: .nextTime, direction: .backward)
    }

    func isDue(at now: Date, calendar: Calendar = .current) -> Bool {
        guard isOn, let due = lastDue(before: now, calendar: calendar) else { return false }
        return due > (lastRun ?? created)
    }

    func next(after now: Date, calendar: Calendar = .current) -> Date? {
        guard isOn else { return nil }
        return calendar.nextDate(after: now, matching: DateComponents(hour: hour, minute: minute, second: 0),
                                 matchingPolicy: .nextTime)
    }
}

enum Keychain {
    private static let service = "wristhand"

    private static func query(_ account: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account]
    }

    static func read(_ account: String) -> String? {
        var query = query(account)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Readable after the first unlock, so a question from the watch works while the iPhone is locked.
    @discardableResult
    static func save(_ value: String, for account: String) -> Bool {
        SecItemDelete(query(account) as CFDictionary)
        guard !value.isEmpty else { return true }
        var item = query(account)
        item[kSecValueData] = Data(value.utf8)
        item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }
}

@MainActor
final class Settings: ObservableObject {
    static let shared = Settings()
    private let defaults = UserDefaults.standard
    private static let keyAccount = "claude-api-key"

    @Published private(set) var hasKey: Bool
    /// The person agreed to their messages being sent to Anthropic.
    @Published var hasConsent: Bool { didSet { defaults.set(hasConsent, forKey: "consent") } }
    @Published var model: ClaudeModel { didSet { defaults.set(model.rawValue, forKey: "model") } }
    @Published var about: String { didSet { defaults.set(about, forKey: "about") } }
    @Published var connections: [Connection] { didSet { save(connections, "connections") } }
    @Published var checkIns: [CheckIn] { didSet { save(checkIns, "checkIns") } }

    var isSetUp: Bool { hasKey && hasConsent }
    var apiKey: String? { Keychain.read(Self.keyAccount) }

    private init() {
        // Keychain items outlive the app, so a fresh install starts clean.
        if !defaults.bool(forKey: "hasLaunched") {
            Keychain.save("", for: Self.keyAccount)
            defaults.set(true, forKey: "hasLaunched")
        }
        #if DEBUG
        if let key = defaults.string(forKey: "testKey") {
            Keychain.save(key, for: Self.keyAccount)
            defaults.set(true, forKey: "consent")
        }
        #endif
        // A locked iPhone that has just restarted can't read the keychain yet, so remember that a key exists.
        hasKey = Keychain.read(Self.keyAccount) != nil || defaults.bool(forKey: "hasKey")
        hasConsent = defaults.bool(forKey: "consent")
        model = defaults.string(forKey: "model").flatMap(ClaudeModel.init) ?? .opus
        about = defaults.string(forKey: "about") ?? ""
        connections = Self.load("connections") ?? []
        checkIns = Self.load("checkIns") ?? []
    }

    @discardableResult
    func setKey(_ key: String) -> Bool {
        let saved = Keychain.save(key, for: Self.keyAccount)
        hasKey = saved && !key.isEmpty
        defaults.set(hasKey, forKey: "hasKey")
        return saved
    }

    func token(for connection: Connection) -> String? { Keychain.read("connection-\(connection.id)") }

    func add(_ connection: Connection, token: String) {
        Keychain.save(token, for: "connection-\(connection.id)")
        connections.append(connection)
    }

    func removeConnections(at offsets: IndexSet) {
        for index in offsets { Keychain.save("", for: "connection-\(connections[index].id)") }
        connections.remove(atOffsets: offsets)
    }

    private func save<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private static func load<T: Decodable>(_ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }
}
