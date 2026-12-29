import AppKit
import Carbon.HIToolbox

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let args = CommandLine.arguments
guard args.count >= 4, let beat = Double(args[2]), beat.isFinite, beat >= 1 else {
    fail("Expected an interval and at least one cursor effect.")
}
let styles = args.dropFirst(3).map { name -> Style in
    guard let style = Style(rawValue: name) else { fail("Unknown Cursor FX style: \(name)") }
    return style
}
let files = FileManager.default
let home = files.homeDirectoryForCurrentUser
let bloodrop = home.appendingPathComponent("bloodrop/.build/Bloodrop.app")
let spotifyID = "com.spotify.client"
let workspace = NSWorkspace.shared
guard let spotify = workspace.urlForApplication(withBundleIdentifier: spotifyID),
      files.fileExists(atPath: bloodrop.appendingPathComponent("Contents/Resources/Machine.metallib").path)
else { fail("Install Spotify and build Bloodrop in ~/bloodrop first.") }

let resume = NSAppleScript(source: """
    with timeout of 5 seconds
        tell application "Spotify"
            activate
            if player state is not playing then play
        end tell
    end timeout
    """)!
var problem: NSDictionary?
guard resume.compileAndReturnError(&problem) else { fail("Could not compile Spotify control: \(String(describing: problem))") }
for cue in Cue.allCases { _ = cue.binding() }
guard CGPreflightPostEventAccess() else { fail("Allow Raymarch in System Settings → Privacy & Security → Accessibility.") }

final class Show: NSObject, NSApplicationDelegate {
    let beat: Double
    let spotify: URL
    let window = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
    let stack = Stack()
    var start = 0.0
    var cue = -1
    var monitor: Any?

    init(beat: Double, spotify: URL) {
        self.beat = beat
        self.spotify = spotify
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        // The theater opens at screenSaver level, just above the last frame.
        window.level = .init(rawValue: NSWindow.Level.screenSaver.rawValue - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        window.contentView = stack
        position()
        window.orderFrontRegardless()
        monitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .leftMouseUp]) { event in
            if event.type == .keyDown {
                if event.keyCode == kVK_Escape { exit(0) }
                return
            }
            guard self.window.frame.contains(NSEvent.mouseLocation) else { return }
            let point = NSEvent.mouseLocation - self.window.frame.origin
            for effect in self.stack.effects {
                effect.click(point, down: event.type == .leftMouseDown, time: event.timestamp - self.start)
            }
        }
        start = CACurrentMediaTime()
        let link = window.displayLink(target: self, selector: #selector(frame(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        link.add(to: .main, forMode: .common)
    }

    func position() {
        if let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }),
           screen.frame != window.frame {
            window.setFrame(screen.frame, display: false)
        }
    }

    @objc func frame(_ link: CADisplayLink) {
        if files.fileExists(atPath: args[1]) { exit(0) }
        let now = link.targetTimestamp - start
        let index = Int(now / beat)
        if index > cue && cue <= styles.count {
            // Don't catch up with a blast of shortcuts after sleep or a long stall.
            guard index == cue + 1 else { exit(0) }
            cue = index
            if index < styles.count {
                stack.effects.append(Effect(styles[index], at: Double(index) * beat))
            } else if index == styles.count {
                Cue.hemogram.fire()
                // Give a closed Spotify this beat to start without stealing the scene.
                if NSRunningApplication.runningApplications(withBundleIdentifier: spotifyID).isEmpty {
                    let config = NSWorkspace.OpenConfiguration()
                    config.activates = false
                    config.hides = true
                    workspace.openApplication(at: spotify, configuration: config)
                }
            } else {
                // Bloodrop exits on focus loss. Activate Spotify first so it is
                // underneath the theater and is revealed when the glass breaks.
                resume.executeAndReturnError(&problem)
                if let problem {
                    let message = problem[NSAppleScript.errorMessage] as? String ?? "Could not resume playback."
                    fail("Spotify: \(message) Check Raymarch's Automation permission for Spotify.")
                }
                Cue.theater.fire()
                // Keep animating underneath while Bloodrop paints its first frame.
                DispatchQueue.main.asyncAfter(deadline: .now() + 1) { exit(0) }
            }
        }
        if index < styles.count && !window.frame.contains(NSEvent.mouseLocation) { position() }
        stack.advance(time: now, pointer: NSEvent.mouseLocation - window.frame.origin)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let show = Show(beat: beat, spotify: spotify)
app.delegate = show
app.run()
