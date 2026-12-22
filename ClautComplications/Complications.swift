import SwiftUI
import WidgetKit

struct ShortcutEntry: TimelineEntry { let date: Date }

struct ShortcutProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShortcutEntry { ShortcutEntry(date: .now) }
    func getSnapshot(in context: Context, completion: @escaping (ShortcutEntry) -> Void) { completion(ShortcutEntry(date: .now)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ShortcutEntry>) -> Void) {
        completion(Timeline(entries: [ShortcutEntry(date: .now)], policy: .never))
    }
}

struct ShortcutView: View {
    let label: String
    let symbol: String
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(label, systemImage: symbol)
        case .accessoryRectangular:
            HStack {
                Image(systemName: symbol).font(.title2).widgetAccentable()
                Text(label).font(.headline)
                Spacer(minLength: 0)
            }
        case .accessoryCorner:
            Image(systemName: symbol).font(.title2).widgetAccentable().widgetLabel(label)
        default:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: symbol).font(.title2).widgetAccentable()
            }
        }
    }
}

private func shortcut(kind: String, name: String, label: String, about: String, symbol: String) -> some WidgetConfiguration {
    StaticConfiguration(kind: kind, provider: ShortcutProvider()) { _ in
        ShortcutView(label: label, symbol: symbol)
            .accessibilityLabel(label)
            .widgetURL(URL(string: "claut://\(kind)"))
            .containerBackground(.clear, for: .widget)
    }
    .configurationDisplayName(name)
    .description(about)
    .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryInline, .accessoryRectangular])
}

struct OpenShortcut: Widget {
    var body: some WidgetConfiguration {
        shortcut(kind: "open", name: "Open", label: "Conversation", about: "See the conversation.", symbol: "text.bubble")
    }
}

struct TalkShortcut: Widget {
    var body: some WidgetConfiguration {
        shortcut(kind: "talk", name: "Talk", label: "Talk", about: "Talk back and forth out loud.", symbol: "waveform")
    }
}

struct DictateShortcut: Widget {
    var body: some WidgetConfiguration {
        shortcut(kind: "dictate", name: "Dictate", label: "Ask Claude", about: "Say one thing and get on with your day.", symbol: "mic.fill")
    }
}

@main
struct Shortcuts: WidgetBundle {
    var body: some Widget {
        OpenShortcut()
        TalkShortcut()
        DictateShortcut()
    }
}
