import AVFoundation
import SwiftUI

/// Back and forth out loud: listen, wait, read the answer, listen again.
struct TalkView: View {
    enum Phase { case ready, waiting, speaking }

    let onEnd: () -> Void

    @EnvironmentObject private var model: WatchModel
    @StateObject private var voice = Voice()
    @State private var phase = Phase.ready
    @State private var questionID: String?
    @State private var answer = ""

    private var currentAnswer: String? { questionID.flatMap(model.answer(to:)) }

    var body: some View {
        NavigationStack { content }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 10) {
                switch phase {
                case .ready:
                    Text(answer.isEmpty ? "Ask Claude something" : answer)
                    Button("Speak", systemImage: "mic.fill", action: listen)
                case .waiting:
                    ProgressView()
                    Text("Claude is working. You can put your wrist down.")
                        .multilineTextAlignment(.center)
                case .speaking:
                    Text(answer)
                    Button("Skip", systemImage: "forward.fill") { voice.stop() }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("End", systemImage: "xmark") { end() } } }
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            listen()
        }
        .onChange(of: currentAnswer) { _, text in
            guard phase == .waiting, let text else { return }
            answer = text
            phase = .speaking
            voice.speak(text) {
                phase = .ready
                listen()
            }
        }
        .onDisappear { voice.cancel() }
    }

    private func listen() {
        Dictation.listen { text in
            guard let text, let id = model.ask(text) else { return }
            questionID = id
            phase = .waiting
        }
    }

    private func end() {
        voice.cancel()
        onEnd()
    }
}

@MainActor
final class Voice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var onDone: (() -> Void)?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    func speak(_ text: String, onDone: @escaping () -> Void) {
        self.onDone = onDone
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
        try? AVAudioSession.sharedInstance().setActive(true)
        synthesizer.speak(AVSpeechUtterance(string: text))
    }

    /// Ends this answer and carries on with the conversation.
    func stop() { synthesizer.stopSpeaking(at: .immediate) }

    /// Ends the conversation.
    func cancel() {
        onDone = nil
        stop()
    }

    private func finished() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        let done = onDone
        onDone = nil
        done?()
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in finished() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in finished() }
    }
}
