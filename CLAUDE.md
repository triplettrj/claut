# Claut

iPhone and Apple Watch app that lets people ask Claude things from their wrist. SwiftUI, no dependencies.

## Installing it for someone

When asked to install or set up this app, work through these steps. Run the commands yourself and ask the person only for what is marked **person**.

1. Check Xcode: `xcodebuild -version`. If it's missing, the **person** installs it from the App Store and opens it once.
2. Find signing teams already on this Mac: `security find-certificate -a -c "Apple Development" -p | openssl x509 -noout -subject`. The `OU=` value is the team ID. If there is none, the **person** opens Xcode > Settings > Accounts, adds their Apple Account and creates an Apple Development certificate under Manage Certificates.
3. `cp Config/Local.xcconfig.example Config/Local.xcconfig` and set `DEVELOPMENT_TEAM` to that team ID and `BUNDLE_PREFIX` to something unique to them, such as `com.theirname`. Never commit this file.
4. The **person** connects the iPhone by cable, taps Trust, and turns on Settings > Privacy & Security > Developer Mode on both the iPhone and the watch.
5. Find the iPhone: `xcrun devicectl list devices`.
6. Build: `xcodebuild -project Claut.xcodeproj -scheme Claut -destination 'id=<device id>' -derivedDataPath build -allowProvisioningUpdates build`
7. Install: `xcrun devicectl device install app --device <device id> build/Build/Products/Debug-iphoneos/Claut.app`
8. If the app won't open, the **person** trusts the certificate in Settings > General > VPN & Device Management.
9. The **person** opens the Watch app on the iPhone and installs Claut under Available Apps, then opens Claut on the iPhone and enters their own Claude API key. Never ask for the key in chat.

If signing fails because the bundle ID is taken, change `BUNDLE_PREFIX`.

## Working on it

- Test: `xcodebuild -project Claut.xcodeproj -scheme Claut -destination 'platform=iOS Simulator,name=<an installed iPhone>' test`
- Debug builds accept `-apiBase http://127.0.0.1:8787 -testKey <key>` as launch arguments, to run against a stand-in server.
- Debug watch builds accept `-sampleThread <base64 ThreadSnapshot JSON>`, for screenshots without an iPhone.
- `APP_NAME` in `Config/Base.xcconfig` is the visible name. Use `appName` in code, never the literal.
- Within one turn, Claude's content goes back exactly as received, alongside the same system prompt and tools. Between turns only plain text goes back. See `Turn.swift`.
- Look up model IDs and API versions in https://platform.claude.com/docs before changing them.
- Keys and tokens belong in the keychain, never in files, logs or commits.
