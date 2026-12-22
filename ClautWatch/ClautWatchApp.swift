import SwiftUI
import WatchKit

final class WatchDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() { WatchModel.shared.activate() }
    func applicationDidBecomeActive() { WatchModel.shared.refresh() }
}

@main
struct ClautWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate
    @StateObject private var model = WatchModel.shared

    var body: some Scene {
        WindowGroup {
            ThreadView()
                .environmentObject(model)
                .onOpenURL { model.route = WatchModel.Route(rawValue: $0.host() ?? "") }
        }
    }
}

/// The system's own dictation and keyboard screen.
@MainActor
enum Dictation {
    static func listen(_ done: @escaping (String?) -> Void) {
        guard let controller = WKApplication.shared().visibleInterfaceController
            ?? WKApplication.shared().rootInterfaceController else { return done(nil) }
        controller.presentTextInputController(withSuggestions: nil, allowedInputMode: .plain) { results in
            let text = results?.first as? String
            DispatchQueue.main.async { done(text) }
        }
    }
}
