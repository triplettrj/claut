import Foundation

/// One question being worked on. System prompt, tools and model are fixed when the turn starts, because
/// Claude's thinking blocks are only accepted back alongside the request that produced them.
struct Turn {
    var messageID: String
    var model: ClaudeModel
    var system: String
    var tools: [ClaudeAPI.JSON]
    var connectionIDs: [String]
    var messages: [ClaudeAPI.JSON]
    var step = 0
    var retries = 0
    var partialText = ""
    var partialSources: [Source] = []

    static let maxSteps = 12
    static let maxRetries = 3

    /// Names the network task for this step, so a late answer to an old step is ignored.
    var taskName: String { "\(messageID)#\(step)#\(retries)" }

    func data() throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "messageID": messageID, "model": model.rawValue, "system": system, "tools": tools,
            "connectionIDs": connectionIDs, "messages": messages, "step": step, "retries": retries,
            "partialText": partialText, "partialSources": partialSources.map { ["title": $0.title, "url": $0.url] },
        ] as [String: Any])
    }

    init(messageID: String, model: ClaudeModel, system: String, tools: [ClaudeAPI.JSON], connectionIDs: [String],
         messages: [ClaudeAPI.JSON]) {
        self.messageID = messageID
        self.model = model
        self.system = system
        self.tools = tools
        self.connectionIDs = connectionIDs
        self.messages = messages
    }

    init?(data: Data) {
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? ClaudeAPI.JSON,
              let messageID = json["messageID"] as? String,
              let model = (json["model"] as? String).flatMap(ClaudeModel.init),
              let system = json["system"] as? String,
              let tools = json["tools"] as? [ClaudeAPI.JSON],
              let connectionIDs = json["connectionIDs"] as? [String],
              let messages = json["messages"] as? [ClaudeAPI.JSON] else { return nil }
        self.init(messageID: messageID, model: model, system: system, tools: tools, connectionIDs: connectionIDs,
                  messages: messages)
        step = json["step"] as? Int ?? 0
        retries = json["retries"] as? Int ?? 0
        partialText = json["partialText"] as? String ?? ""
        partialSources = (json["partialSources"] as? [[String: String]] ?? []).map {
            Source(title: $0["title"] ?? "", url: $0["url"] ?? "")
        }
    }

    mutating func addPartial(text: String, sources: [Source]) {
        partialText = [partialText, text].filter { !$0.isEmpty }.joined(separator: " ")
        for source in sources where !partialSources.contains(where: { $0.url == source.url }) {
            partialSources.append(source)
        }
    }
}
