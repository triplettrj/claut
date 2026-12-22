<p align="center"><img src="docs/icon.png" width="112" alt="Claut app icon"></p>

<h1 align="center">Claut</h1>

<p align="center"><b>Claude on your Apple Watch.</b><br>Ask out loud, put your wrist down, and get a tap when the answer is ready.</p>

<p align="center">
  <img src="docs/screenshots/watch-thread.png" width="200" alt="The same answer in Claut on Apple Watch">
  <img src="docs/screenshots/iphone-thread.png" width="240" alt="A question and its answer in Claut on iPhone">
</p>

- **Ask and walk away.** Your iPhone keeps the request going in the background and your watch taps you when Claude answers.
- **Three watch face shortcuts.** Open the conversation, talk back and forth out loud, or dictate one thing.
- **One conversation** on your watch and iPhone.
- **Searches the web** and shows where the answer came from.
- **Sets reminders** that show up on your wrist.
- **Daily check-ins.** Pick a question and a time, and Claude answers it every day without being asked.
- **Connects to your services** through remote [MCP](https://modelcontextprotocol.io) servers, so Claude can look things up and take actions there.
- **No middleman.** Your iPhone talks straight to Anthropic with your own API key. There is no Claut server, account or tracking.

## Get it

You need an iPhone on iOS 17 or later, an Apple Watch on watchOS 10 or later, and a [Claude API key](https://platform.claude.com/settings/keys). Anthropic bills your account for what you use, so set a spend limit there.

### Have Claude install it

You need a Mac with [Xcode](https://apps.apple.com/app/xcode/id497799835), a free or paid Apple developer account added in Xcode, and [Claude Code](https://code.claude.com/docs/en/overview). In a terminal:

```bash
git clone https://github.com/triplettrj/claut.git && cd claut && claude "Install this app on my iPhone and Apple Watch"
```

Claude follows [CLAUDE.md](CLAUDE.md), and asks you for the steps only you can do, like signing in to Xcode.

### Install it yourself

1. `cp Config/Local.xcconfig.example Config/Local.xcconfig`, then fill in your team ID and a bundle prefix.
2. Open `Claut.xcodeproj` in Xcode, choose your iPhone, and press Run.
3. On your iPhone, open the Watch app and install Claut from the list of available apps.

With a free Apple account, the app stops opening after 7 days until you press Run again.

### App Store

Not there yet. The link will go here.

## How it works

The watch sends your words to the iPhone over WatchConnectivity. The iPhone calls the [Claude Messages API](https://platform.claude.com/docs) in a background `URLSession`, so iOS finishes the request after the app is suspended and wakes it for the answer. The app then posts a notification, which iOS shows on your watch while your iPhone is locked.

| Folder | What's in it |
|---|---|
| `Claut/` | iPhone app. `ChatStore.swift` runs each question, `ClaudeAPI.swift` builds requests and reads replies |
| `ClautWatch/` | Watch app |
| `ClautComplications/` | Watch face shortcuts |
| `Shared/` | Models and messages both apps use |
| `ClautTests/` | Tests |

## Good to know

- The watch needs your iPhone nearby or on the same network. Questions asked out of range wait until it's back.
- iOS decides when background work runs, so check-ins can be late.
- Connections take a server address and an access token. Services that only offer a browser sign-in don't work yet.
- Connected tools run without asking you first. Claude is told to change things only when you ask, but give it tokens with only the access you're comfortable with.

## Privacy

Your API key and tokens stay in the iPhone's keychain. Messages go to Anthropic to be answered, and tokens go to Anthropic so it can reach the services you connect. The conversation is stored on your devices. Read the [privacy policy](PRIVACY.md).

---

Claut is an independent project. It isn't made, endorsed or supported by Anthropic. Claude is a trademark of Anthropic.
