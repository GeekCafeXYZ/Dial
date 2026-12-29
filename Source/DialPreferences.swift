import Foundation

// Separate Dial's own preferences from the bundle domain used by AppKit and Sparkle.
enum DialPreferences {
    static let domain = "ca.geekcafe.dial"
    #if MOCK_MANAGEMENT
    static let store = UserDefaults(suiteName: "test." + UUID().uuidString)!
    #else
    static let store = UserDefaults(suiteName: domain)!
    #endif
}
