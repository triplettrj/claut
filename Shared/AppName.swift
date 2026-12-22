import Foundation

/// The name people see, set by APP_NAME in Config/Base.xcconfig.
let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Claut"
