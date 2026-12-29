import AppKit

// KeyCombo throws ConfigError, normally supplied by the rest of the launcher.
struct ConfigError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

// Raymarch owns the islands, audio meters, theater preset and their cleanup.
// Read its actual global shortcuts with the same parser the launcher uses.
enum Cue: String, CaseIterable {
    case hemogram = "hemogram:open"
    case theater = "bloodrop:theater"

    func binding() -> KeyCombo {
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "dev.raymarch.Raymarch").isEmpty
        else { fail("Start Raymarch before running Screen Overload.") }
        guard let config = try? TOMLParser.parse(String(contentsOfFile: "../../../config.toml", encoding: .utf8))
        else { fail("Could not read Raymarch's config.toml.") }
        let plugin = self == .hemogram ? "hemogram" : "bloodrop"
        let enabled = config["extensions"]?[plugin]?["enabled"]?.bool ?? (self == .theater)
        guard enabled, config["commands"]?["disabled"]?.array?.contains(.string(rawValue)) != true
        else { fail("Enable \(rawValue) in Raymarch first.") }
        guard let name = config["hotkeys"]?["commands"]?[rawValue]?.string,
              let combo = try? KeyCombo(parsing: name), !combo.modifiers.isEmpty
        else { fail("Assign a single global shortcut with modifiers to \(rawValue) in Raymarch.") }
        return combo
    }

    func fire() {
        let combo = binding()
        var flags: CGEventFlags = []
        if combo.modifiers.contains(.command) { flags.insert(.maskCommand) }
        if combo.modifiers.contains(.shift) { flags.insert(.maskShift) }
        if combo.modifiers.contains(.option) { flags.insert(.maskAlternate) }
        if combo.modifiers.contains(.control) { flags.insert(.maskControl) }
        for down in [true, false] {
            guard let event = CGEvent(keyboardEventSource: nil, virtualKey: combo.keyCode, keyDown: down)
            else { fail("Could not send \(rawValue) to Raymarch.") }
            event.flags = flags
            event.post(tap: .cghidEventTap)
        }
    }
}
