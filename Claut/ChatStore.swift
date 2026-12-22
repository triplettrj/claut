import Foundation
import UIKit

/// The conversation, and the loop that gets each question answered.
///
/// Requests run in a background URLSession, so iOS keeps them going after the app is suspended and wakes it
/// when the answer arrives.
@MainActor
final class ChatStore: NSObject, ObservableObject {
    static let shared = ChatStore()
    static let sessionID = "claude-requests"

    @Published private(set) var messages: [ChatMessage] = []
    /// Called whenever the watch needs a fresh copy.
    var onChange: (() -> Void)?
    var systemCompletion: (() -> Void)?

    private let settings = Settings.shared
    private let folder: URL
    private var turn: Turn?
    private var received: [Int: Data] = [:]
    private var pendingWork = 0
    private var didFinishEvents = false

    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.background(withIdentifier: Self.sessionID)
        config.sessionSendsLaunchEvents = true
        config.isDiscretionary = false
        // Claude can think for minutes before the first byte. A short timeout would make iOS send the request again.
        config.timeoutIntervalForRequest = 15 * 60
        config.timeoutIntervalForResource = 30 * 60
        return URLSession(configuration: config, delegate: self, delegateQueue: .main)
    }()

    private var threadFile: URL { folder.appending(path: "thread.json") }
    private var turnFile: URL { folder.appending(path: "turn.json") }
    private var bodyFile: URL { folder.appending(path: "request.json") }

    var isWorking: Bool { turn != nil }

    private override init() {
        folder = URL.applicationSupportDirectory.appending(path: "Conversation")
        super.init()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: threadFile) {
            messages = (try? JSONDecoder().decode([ChatMessage].self, from: data)) ?? []
        }
        turn = (try? Data(contentsOf: turnFile)).flatMap(Turn.init(data:))
    }

    /// Reconnects to requests that were running when the app last quit.
    func resume() {
        _ = session
        Task {
            // Give finished requests a moment to report in first.
            try? await Task.sleep(for: .seconds(3))
            await recover()
        }
    }

    private func recover() async {
        let running = await session.allTasks.compactMap(\.taskDescription)
        if let turn, !running.contains(turn.taskName), pendingWork == 0 {
            fail("This was interrupted before Claude answered.")
        } else if turn == nil {
            for index in messages.indices where messages[index].status == .working {
                messages[index].status = .failed
                messages[index].problem = "This was interrupted before Claude answered."
            }
            save()
            startNext()
        }
    }

    // MARK: Conversation

    func send(_ text: String, id: String = UUID().uuidString, date: Date = Date(), origin: ChatMessage.Origin = .phone) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The watch can deliver the same question twice when its connection drops.
        guard !text.isEmpty, !messages.contains(where: { $0.id == id }) else { return }
        messages.append(ChatMessage(id: id, role: .user, text: text, date: date, origin: origin, status: .queued))
        save()
        startNext()
    }

    func retry(_ id: String) {
        guard let index = messages.firstIndex(where: { $0.id == id && $0.status == .failed }) else { return }
        var message = messages.remove(at: index)
        message.status = .queued
        message.problem = nil
        message.date = Date()
        messages.append(message)
        save()
        startNext()
    }

    func stop() {
        guard let turn else { return }
        session.getAllTasks { tasks in tasks.filter { $0.taskDescription == turn.taskName }.forEach { $0.cancel() } }
        fail("Stopped.", announce: false)
    }

    func clear() {
        if let turn {
            session.getAllTasks { tasks in tasks.filter { $0.taskDescription == turn.taskName }.forEach { $0.cancel() } }
        }
        endTurn()
        messages = []
        save()
    }

    // MARK: Turns

    private func startNext() {
        guard turn == nil, settings.isSetUp, let index = messages.firstIndex(where: { $0.status == .queued }) else { return }
        messages[index].status = .working
        let id = messages[index].id
        let connections = settings.connections
        turn = Turn(
            messageID: id,
            model: settings.model,
            system: ClaudeAPI.systemPrompt(now: Date(), timeZone: .current, about: settings.about,
                                           hasConnections: !connections.isEmpty),
            tools: ClaudeAPI.tools(connections: connections, timeZone: .current),
            connectionIDs: connections.map(\.id),
            messages: ClaudeAPI.history(messages, upTo: id)
        )
        save()
        submit()
    }

    private func submit(after delay: TimeInterval = 0) {
        guard let turn else { return }
        guard let key = settings.apiKey else {
            return fail("\(appName) couldn't read your API key. Unlock your iPhone and try again.")
        }
        do {
            try turn.data().write(to: turnFile, options: Self.writeOptions)
            let body = ClaudeAPI.body(for: turn, connections: settings.connections, token: settings.token(for:))
            try JSONSerialization.data(withJSONObject: body).write(to: bodyFile, options: Self.writeOptions)
        } catch {
            return fail("Your iPhone couldn't save the request. Check that it has free space.")
        }
        var request = ClaudeAPI.request(path: "/v1/messages", key: key, betas: ClaudeAPI.betas(for: turn))
        request.httpMethod = "POST"
        let task = session.uploadTask(with: request, fromFile: bodyFile)
        task.taskDescription = turn.taskName
        if delay > 0 { task.earliestBeginDate = Date().addingTimeInterval(delay) }
        task.resume()
    }

    private func handle(_ outcome: ClaudeAPI.Outcome) async {
        guard var current = turn else { return }
        switch outcome {
        case .finished(let text, let sources):
            current.addPartial(text: text, sources: sources)
            guard !current.partialText.isEmpty else { return fail("Claude sent back an empty answer.") }
            finish(text: current.partialText, sources: current.partialSources)
        case .failed(let problem):
            fail(problem)
        case .retry(let after, let reason):
            guard current.retries < Turn.maxRetries else { return fail(reason) }
            current.retries += 1
            turn = current
            submit(after: min(after ?? pow(2, Double(current.retries)), 60))
        case .resume(let content, let text, let sources):
            guard current.step < Turn.maxSteps else { return fail("This took too many steps. Try a smaller request.") }
            current.messages.append(["role": "assistant", "content": content])
            current.addPartial(text: text, sources: sources)
            advance(current)
        case .runTools(let calls, let content):
            guard current.step < Turn.maxSteps else { return fail("This took too many steps. Try a smaller request.") }
            var results: [ClaudeAPI.JSON] = []
            for call in calls {
                let result = call.name == "schedule_reminder"
                    ? await Notifier.scheduleReminder(input: call.input)
                    : (text: "There is no tool called \(call.name).", isError: true)
                results.append(["type": "tool_result", "tool_use_id": call.id, "content": result.text, "is_error": result.isError])
            }
            // The person may have pressed Stop while the tools ran.
            guard turn?.taskName == current.taskName else { return }
            current.messages.append(["role": "assistant", "content": content])
            current.messages.append(["role": "user", "content": results])
            advance(current)
        }
    }

    private func advance(_ next: Turn) {
        var next = next
        next.step += 1
        next.retries = 0
        turn = next
        submit()
    }

    private func finish(text: String, sources: [Source]) {
        guard let turn, let index = messages.firstIndex(where: { $0.id == turn.messageID }) else { return endTurn() }
        messages[index].status = .done
        let reply = ChatMessage(id: UUID().uuidString, role: .assistant, text: text, date: Date(),
                                origin: messages[index].origin, sources: sources)
        messages.insert(reply, at: index + 1)
        endTurn()
        save()
        if UIApplication.shared.applicationState != .active { Notifier.announce(reply: reply) }
        startNext()
    }

    private func fail(_ problem: String, announce: Bool = true) {
        guard let turn, let index = messages.firstIndex(where: { $0.id == turn.messageID }) else { return endTurn() }
        messages[index].status = .failed
        messages[index].problem = problem.trimmingCharacters(in: .whitespaces)
        endTurn()
        save()
        if announce, UIApplication.shared.applicationState != .active {
            Notifier.announce(problem: problem, for: messages[index].id)
        }
        startNext()
    }

    private func endTurn() {
        turn = nil
        // The request file can hold connection tokens, so it goes as soon as it is no longer needed.
        try? FileManager.default.removeItem(at: turnFile)
        try? FileManager.default.removeItem(at: bodyFile)
    }

    private static let writeOptions: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]

    private func save() {
        try? JSONEncoder().encode(messages).write(to: threadFile, options: Self.writeOptions)
        onChange?()
    }

    private func finishEventsIfIdle() {
        guard didFinishEvents, pendingWork == 0 else { return }
        didFinishEvents = false
        systemCompletion?()
        systemCompletion = nil
    }
}

// The session's delegate queue is the main queue.
extension ChatStore: URLSessionDataDelegate {
    nonisolated func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        MainActor.assumeIsolated { received[dataTask.taskIdentifier, default: Data()].append(data) }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        MainActor.assumeIsolated {
            let data = received.removeValue(forKey: task.taskIdentifier) ?? Data()
            guard let turn, task.taskDescription == turn.taskName else { return }
            let outcome: ClaudeAPI.Outcome
            if let error {
                outcome = .failed((error as? URLError)?.code == .timedOut
                    ? "Claude took too long to answer." : "Couldn't reach Claude. Check your iPhone's connection.")
            } else {
                let response = task.response as? HTTPURLResponse
                outcome = ClaudeAPI.outcome(status: response?.statusCode ?? 0,
                                            retryAfter: response?.value(forHTTPHeaderField: "retry-after"), data: data)
            }
            pendingWork += 1
            Task {
                await handle(outcome)
                pendingWork -= 1
                finishEventsIfIdle()
            }
        }
    }

    nonisolated func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        MainActor.assumeIsolated {
            didFinishEvents = true
            finishEventsIfIdle()
        }
    }
}
