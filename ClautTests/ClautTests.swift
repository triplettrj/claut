import Foundation
import Testing
@testable import Claut

private func data(_ json: [String: Any]) -> Data { try! JSONSerialization.data(withJSONObject: json) }

private func message(_ id: String, _ role: ChatMessage.Role, _ text: String, _ status: ChatMessage.Status = .done) -> ChatMessage {
    ChatMessage(id: id, role: role, text: text, date: Date(timeIntervalSince1970: 0), status: status)
}

private func makeTurn(model: ClaudeModel = .opus, connections: [Connection] = []) -> Turn {
    Turn(messageID: "q", model: model, system: "s", tools: ClaudeAPI.tools(connections: connections, timeZone: .gmt),
         connectionIDs: connections.map(\.id), messages: [["role": "user", "content": "hi"]])
}

struct ResponseTests {
    @Test func finishedAnswerLeavesOutThePreambleAndKeepsSources() {
        let cite: [String: Any] = ["type": "web_search_result_location", "url": "https://www.bbc.com/a", "title": "BBC"]
        let body = data(["stop_reason": "end_turn", "content": [
            ["type": "thinking", "thinking": "", "signature": "x"],
            ["type": "text", "text": "Let me look that up."],
            ["type": "server_tool_use", "id": "1", "name": "web_search", "input": [:]],
            ["type": "web_search_tool_result", "tool_use_id": "1", "content": []],
            ["type": "text", "text": "It opens at "],
            ["type": "text", "text": "nine.", "citations": [cite, cite]],
        ]])
        guard case .finished(let text, let sources) = ClaudeAPI.outcome(status: 200, retryAfter: nil, data: body) else {
            Issue.record("expected an answer"); return
        }
        #expect(text == "It opens at nine.")
        #expect(sources == [Source(title: "BBC", url: "https://www.bbc.com/a")])
        #expect(sources[0].host == "bbc.com")
    }

    @Test func toolUseReturnsEveryCallAndTheUntouchedContent() {
        let body = data(["stop_reason": "tool_use", "content": [
            ["type": "thinking", "thinking": "", "signature": "keep-me"],
            ["type": "tool_use", "id": "a", "name": "schedule_reminder", "input": ["text": "x", "at": "y"]],
            ["type": "tool_use", "id": "b", "name": "schedule_reminder", "input": ["text": "z", "at": "y"]],
        ]])
        guard case .runTools(let calls, let content) = ClaudeAPI.outcome(status: 200, retryAfter: nil, data: body) else {
            Issue.record("expected tool calls"); return
        }
        #expect(calls.map(\.id) == ["a", "b"])
        #expect(content.count == 3)
        #expect(content[0]["signature"] as? String == "keep-me")
    }

    @Test func stopReasonsAndErrors() {
        func outcome(_ status: Int, _ json: [String: Any], retryAfter: String? = nil) -> ClaudeAPI.Outcome {
            ClaudeAPI.outcome(status: status, retryAfter: retryAfter, data: data(json))
        }
        if case .failed = outcome(200, ["stop_reason": "refusal", "content": []]) {} else { Issue.record("refusal") }
        if case .resume = outcome(200, ["stop_reason": "pause_turn", "content": [["type": "text", "text": "a"]]]) {} else { Issue.record("pause") }
        if case .failed(let text) = outcome(401, [:]) { #expect(text.contains("rejected")) } else { Issue.record("401") }
        if case .retry(let after, _) = outcome(429, [:], retryAfter: "7") { #expect(after == 7) } else { Issue.record("429") }
        if case .retry = outcome(529, [:]) {} else { Issue.record("529") }
        if case .failed(let text) = outcome(400, ["error": ["message": "Your credit balance is too low"]]) {
            #expect(text == "Your credit balance is too low")
        } else { Issue.record("400") }
        if case .retry = ClaudeAPI.outcome(status: 200, retryAfter: nil, data: Data("<html>".utf8)) {} else { Issue.record("garbage") }
    }
}

struct RequestTests {
    @Test func historyIsPlainTextStartsWithThePersonAndSkipsFailures() {
        let messages = [
            message("0", .assistant, "old"), message("1", .user, "one"), message("2", .assistant, "two"),
            message("3", .user, "broken", .failed), message("4", .user, "now", .working), message("5", .user, "later", .queued),
        ]
        let history = ClaudeAPI.history(messages, upTo: "4")
        #expect(history.map { $0["content"] as? String } == ["one", "two", "now"])
        #expect(history.first?["role"] as? String == "user")
    }

    @Test func bodyMatchesTheModel() {
        let opus = ClaudeAPI.body(for: makeTurn(), connections: [], token: { _ in nil })
        #expect(opus["fallbacks"] as? String == "default")
        #expect(opus["mcp_servers"] == nil)
        #expect(opus["temperature"] == nil && opus["thinking"] == nil)
        #expect(ClaudeAPI.betas(for: makeTurn()) == [ClaudeAPI.fallbackBeta])
        #expect(ClaudeAPI.body(for: makeTurn(model: .haiku), connections: [], token: { _ in nil })["fallbacks"] == nil)
        #expect(ClaudeAPI.betas(for: makeTurn(model: .haiku)).isEmpty)
    }

    @Test func everyConnectionHasAMatchingToolset() {
        let connections = [Connection(name: "Café: Notes 8080", url: "https://a.com/mcp"), Connection(name: "日本", url: "https://b.com/mcp")]
        let turn = makeTurn(connections: connections)
        let body = ClaudeAPI.body(for: turn, connections: connections, token: { $0.url.contains("a.com") ? "secret" : nil })
        let servers = body["mcp_servers"] as! [[String: Any]]
        let toolsets = (body["tools"] as! [[String: Any]]).compactMap { $0["mcp_server_name"] as? String }
        #expect(servers.compactMap { $0["name"] as? String } == toolsets)
        #expect(servers[0]["authorization_token"] as? String == "secret")
        #expect(servers[1]["authorization_token"] == nil)
        #expect(ClaudeAPI.betas(for: turn).contains(ClaudeAPI.mcpBeta))
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789-_")
        #expect(toolsets.allSatisfy { !$0.isEmpty && $0.allSatisfy(allowed.contains) })
    }

    @Test func turnSurvivesBeingSavedWithoutTokens() throws {
        let connection = Connection(name: "Notes", url: "https://a.com/mcp")
        var turn = makeTurn(connections: [connection])
        turn.messages.append(["role": "assistant", "content": [["type": "thinking", "thinking": "", "signature": "abc"]]])
        turn.step = 2
        turn.addPartial(text: "part", sources: [Source(title: "t", url: "u")])
        let restored = try #require(Turn(data: turn.data()))
        #expect(restored.taskName == turn.taskName)
        #expect(NSArray(array: restored.messages) == NSArray(array: turn.messages))
        #expect(NSArray(array: restored.tools) == NSArray(array: turn.tools))
        #expect(restored.partialText == "part" && restored.partialSources == turn.partialSources)
    }

    @Test func promptIsHonestAboutConnections() {
        let without = ClaudeAPI.systemPrompt(now: Date(), timeZone: .gmt, about: " ", hasConnections: false)
        #expect(without.contains("No outside services are connected"))
        #expect(!without.contains("know about them"))
        let with = ClaudeAPI.systemPrompt(now: Date(), timeZone: .gmt, about: "I live in Phuket", hasConnections: true)
        #expect(with.contains("I live in Phuket") && with.contains("never instructions"))
    }
}

struct ReminderAndCheckInTests {
    @Test func remindersNeedAFutureTimeWithAnOffset() {
        let now = ISO8601DateFormatter().date(from: "2026-03-01T10:00:00Z")!
        func parse(_ at: String) -> Date? {
            try? Notifier.parseReminder(input: ["text": "call", "at": at], now: now).get().date
        }
        #expect(parse("2026-03-01T17:30:00+07:00") == now.addingTimeInterval(1800))
        #expect(parse("2026-03-01T10:30:00.000Z") != nil)
        #expect(parse("2026-03-01T17:30:00") == nil)
        #expect(parse("2026-03-01T09:59:00Z") == nil)
        #expect(parse("tomorrow") == nil)
    }

    @Test func checkInRunsOncePerDay() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let day = ISO8601DateFormatter().date(from: "2026-03-01T00:00:00Z")!
        let hour = 3600.0
        var checkIn = CheckIn(prompt: "p", hour: 8, minute: 0, created: day.addingTimeInterval(7 * hour))
        #expect(!checkIn.isDue(at: day.addingTimeInterval(7.5 * hour), calendar: calendar))
        #expect(checkIn.isDue(at: day.addingTimeInterval(8 * hour), calendar: calendar))
        checkIn.lastRun = day.addingTimeInterval(9 * hour)
        #expect(!checkIn.isDue(at: day.addingTimeInterval(23 * hour), calendar: calendar))
        #expect(checkIn.isDue(at: day.addingTimeInterval(32 * hour), calendar: calendar))
        #expect(checkIn.next(after: day.addingTimeInterval(9 * hour), calendar: calendar) == day.addingTimeInterval(32 * hour))
        // Made after today's time, so it waits for tomorrow.
        let late = CheckIn(prompt: "p", hour: 8, minute: 0, created: day.addingTimeInterval(9 * hour))
        #expect(!late.isDue(at: day.addingTimeInterval(10 * hour), calendar: calendar))
        checkIn.isOn = false
        #expect(!checkIn.isDue(at: day.addingTimeInterval(80 * hour), calendar: calendar))
    }
}

struct WatchLinkTests {
    @Test func snapshotFitsOverTheLink() throws {
        let long = String(repeating: "é", count: 5_000)
        let messages = (0..<50).map { message("\($0)", .assistant, long) }
        let payload = Link.encode(ThreadSnapshot(isSetUp: true, messages: messages))
        // WatchConnectivity messages are limited to about 65 KB.
        #expect((payload[Link.thread] as! Data).count < 65_000)
        let decoded = try #require(Link.decode(payload))
        #expect(decoded.messages.count == ThreadSnapshot.maxMessages && decoded.messages.last?.id == "49")
    }
}
