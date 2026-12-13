// Compiled into both the tweak and extension/LiveActivity: ActivityKit pairs the two sides by the
// attributes' type name and App Intents by the intent's, so this must stay identical in both.
import ActivityKit
import AppIntents
import Foundation

@available(iOS 16.1, *)
struct SGLyricsAttributes: ActivityAttributes {
    // Which of the three the activity shows, SGLiveActivityView's values.
    enum View: Int, Codable, Hashable {
        case lyrics, queue, panel
    }

    // The control menu's tabs.
    enum Tab: Int, Codable, Hashable, CaseIterable {
        case controls, queue, timer
    }

    // How large the lyric text is drawn, the settings page's order.
    enum TextSize: Int, Codable, Hashable, CaseIterable {
        case small, medium, large
    }

    struct Track: Codable, Hashable {
        var title: String
        var artist: String
        // What a tap on the track asks the player for.
        var uri: String
    }

    // The playing track's place, for the progress bar. start and end let the bar run on its own
    // between updates, elapsed and duration are what it was measured from.
    struct Progress: Codable, Hashable {
        var elapsed: Double
        var duration: Double
        var start: Date?
        var end: Date?
    }

    // Every word the card shows, sent from the app: the widget extension has no localisation of its
    // own. Each has a default so a payload from a build before the field still decodes.
    struct Labels: Codable, Hashable {
        var controls = "Controls"
        var queue = "Queue"
        var timer = "Timer"
        var next = "Next"
        var previous = "Previous"
        var play = "Play"
        var pause = "Pause"
        var shuffle = "Shuffle"
        var repeatMode = "Repeat"
        var like = "Like"
        var sing = "Sing"
        var sleepTimer = "Sleep Timer"
        var upNext = "Up next"
        var nothingUpNext = "Nothing up next"
        var musicStops = "Music stops"
        var stopsIn = "Music stops in"
        var stopsAtEndOfTrack = "Music stops at the end of this track"
        var noTimer = "No sleep timer"
        var addMinutes = "15 min"
        var cancel = "Cancel"
        var endOfTrack = "End of track"
        var hour = "1 hour"

        static let english = Labels()

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let fallback = Labels()
            controls = try c.decodeIfPresent(String.self, forKey: .controls) ?? fallback.controls
            queue = try c.decodeIfPresent(String.self, forKey: .queue) ?? fallback.queue
            timer = try c.decodeIfPresent(String.self, forKey: .timer) ?? fallback.timer
            next = try c.decodeIfPresent(String.self, forKey: .next) ?? fallback.next
            previous = try c.decodeIfPresent(String.self, forKey: .previous) ?? fallback.previous
            play = try c.decodeIfPresent(String.self, forKey: .play) ?? fallback.play
            pause = try c.decodeIfPresent(String.self, forKey: .pause) ?? fallback.pause
            shuffle = try c.decodeIfPresent(String.self, forKey: .shuffle) ?? fallback.shuffle
            repeatMode = try c.decodeIfPresent(String.self, forKey: .repeatMode) ?? fallback.repeatMode
            like = try c.decodeIfPresent(String.self, forKey: .like) ?? fallback.like
            sing = try c.decodeIfPresent(String.self, forKey: .sing) ?? fallback.sing
            sleepTimer = try c.decodeIfPresent(String.self, forKey: .sleepTimer) ?? fallback.sleepTimer
            upNext = try c.decodeIfPresent(String.self, forKey: .upNext) ?? fallback.upNext
            nothingUpNext = try c.decodeIfPresent(String.self, forKey: .nothingUpNext) ?? fallback.nothingUpNext
            musicStops = try c.decodeIfPresent(String.self, forKey: .musicStops) ?? fallback.musicStops
            stopsIn = try c.decodeIfPresent(String.self, forKey: .stopsIn) ?? fallback.stopsIn
            stopsAtEndOfTrack = try c.decodeIfPresent(String.self, forKey: .stopsAtEndOfTrack) ?? fallback.stopsAtEndOfTrack
            noTimer = try c.decodeIfPresent(String.self, forKey: .noTimer) ?? fallback.noTimer
            addMinutes = try c.decodeIfPresent(String.self, forKey: .addMinutes) ?? fallback.addMinutes
            cancel = try c.decodeIfPresent(String.self, forKey: .cancel) ?? fallback.cancel
            endOfTrack = try c.decodeIfPresent(String.self, forKey: .endOfTrack) ?? fallback.endOfTrack
            hour = try c.decodeIfPresent(String.self, forKey: .hour) ?? fallback.hour
        }
    }

    struct ContentState: Codable, Hashable {
        var view: View
        var paused: Bool
        var title: String
        var artist: String
        // Whether to draw the cover, and its image bytes.
        var cover: Bool
        var artwork: Data?
        // Colours taken from the cover, packed RGB.
        var accent: Int?
        var background: Int?
        var progress: Progress?
        // Lyrics: the line being sung, its translation and the one after it.
        var line: String
        var translation: String
        var nextLine: String
        var textSize: TextSize
        var centered: Bool
        // Queue, and the control menu's queue tab: the tracks up next.
        var tracks: [Track]
        // The control menu.
        var tab: Tab
        var shuffle: Bool
        var repeatMode: Int   // 0 off, 1 the playlist or album, 2 the track
        var timerEnd: Date?   // the sleep timer's end, nil when none is set
        var timerEndOfTrack: Bool
        var labels: Labels?

        init(view: View, paused: Bool, title: String = "", artist: String = "",
             cover: Bool = false, artwork: Data? = nil, accent: Int? = nil, background: Int? = nil,
             progress: Progress? = nil, line: String = "", translation: String = "", nextLine: String = "",
             textSize: TextSize = .medium, centered: Bool = false, tracks: [Track] = [], tab: Tab = .controls,
             shuffle: Bool = false, repeatMode: Int = 0, timerEnd: Date? = nil, timerEndOfTrack: Bool = false,
             labels: Labels? = nil) {
            self.view = view
            self.paused = paused
            self.title = title
            self.artist = artist
            self.cover = cover
            self.artwork = artwork
            self.accent = accent
            self.background = background
            self.progress = progress
            self.line = line
            self.translation = translation
            self.nextLine = nextLine
            self.textSize = textSize
            self.centered = centered
            self.tracks = tracks
            self.tab = tab
            self.shuffle = shuffle
            self.repeatMode = repeatMode
            self.timerEnd = timerEnd
            self.timerEndOfTrack = timerEndOfTrack
            self.labels = labels
        }

        // A state from a build before a field existed still decodes: every key is optional here.
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            view = try c.decodeIfPresent(View.self, forKey: .view) ?? .lyrics
            paused = try c.decodeIfPresent(Bool.self, forKey: .paused) ?? false
            title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
            artist = try c.decodeIfPresent(String.self, forKey: .artist) ?? ""
            cover = try c.decodeIfPresent(Bool.self, forKey: .cover) ?? false
            artwork = try c.decodeIfPresent(Data.self, forKey: .artwork)
            accent = try c.decodeIfPresent(Int.self, forKey: .accent)
            background = try c.decodeIfPresent(Int.self, forKey: .background)
            progress = try c.decodeIfPresent(Progress.self, forKey: .progress)
            line = try c.decodeIfPresent(String.self, forKey: .line) ?? ""
            translation = try c.decodeIfPresent(String.self, forKey: .translation) ?? ""
            nextLine = try c.decodeIfPresent(String.self, forKey: .nextLine) ?? ""
            textSize = try c.decodeIfPresent(TextSize.self, forKey: .textSize) ?? .medium
            centered = try c.decodeIfPresent(Bool.self, forKey: .centered) ?? false
            tracks = try c.decodeIfPresent([Track].self, forKey: .tracks) ?? []
            tab = try c.decodeIfPresent(Tab.self, forKey: .tab) ?? .controls
            shuffle = try c.decodeIfPresent(Bool.self, forKey: .shuffle) ?? false
            repeatMode = try c.decodeIfPresent(Int.self, forKey: .repeatMode) ?? 0
            timerEnd = try c.decodeIfPresent(Date.self, forKey: .timerEnd)
            timerEndOfTrack = try c.decodeIfPresent(Bool.self, forKey: .timerEndOfTrack) ?? false
            labels = try c.decodeIfPresent(Labels.self, forKey: .labels)
        }
    }
}

// The intents run inside Spotify, where the tweak answers them; in the widget extension nobody does,
// and the intent refuses with SGShortcutRefusal instead. answer returns nil for a refusal.
@objc(SGShortcutsBridge)
public final class SGShortcutsBridge: NSObject {
    public static var answer: ((String, String) -> [String: String]?)?

    @objc(answer:value:)
    public class func answerObjC(_ name: String, _ value: String) -> [String: String]? {
        answer?(name, value)
    }

    @objc(setAnswer:)
    public class func setAnswer(_ block: (@convention(block) (String, String) -> [String: String]?)?) {
        answer = block
    }
}

// What an intent throws when nothing in its process answers.
struct SGShortcutRefusal: LocalizedError {
    let text: String
    var errorDescription: String? { text }
}

enum SGShortcut {
    // One dispatcher for every intent: the tweak's answer closure does the work.
    static func run(_ name: String, _ value: String = "") throws {
        guard let result = SGShortcutsBridge.answer?(name, value), result["ok"] != nil else {
            throw SGShortcutRefusal(text: "Spotify isn't ready yet. Open it and try again.")
        }
    }
}

@available(iOS 17.0, *)
struct SGPlayQueuedTrackIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Play a track up next"
    static let isDiscoverable = false

    @Parameter(title: "Track")
    var uri: String

    init() {}

    init(_ uri: String) {
        self.uri = uri
    }

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("play", uri)
        return .result()
    }
}

// A control menu action: tab:N, toggle, previous, next, shuffle, repeat, timer:15|30|60|track|add|cancel.
@available(iOS 17.0, *)
struct SGLiveActivityActionIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Control menu action"
    static let isDiscoverable = false

    @Parameter(title: "Action")
    var action: String

    init() {}

    init(_ action: String) {
        self.action = action
    }

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("action", action)
        return .result()
    }
}

@available(iOS 17.0, *)
struct SGLikeSongIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Like Song"
    static let description = IntentDescription("Adds the song playing in Spotify to Liked Songs.")

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("like")
        return .result()
    }
}

@available(iOS 17.0, *)
struct SGNextTrackIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Next Track"
    static let description = IntentDescription("Skips to the next track in Spotify.")

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("next")
        return .result()
    }
}

@available(iOS 17.0, *)
struct SGPlayPauseIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Play or Pause"
    static let description = IntentDescription("Plays Spotify, or pauses it when it is playing.")

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("toggle")
        return .result()
    }
}

@available(iOS 17.0, *)
struct SGPreviousTrackIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Previous Track"
    static let description = IntentDescription("Goes back to the previous track in Spotify, or to the start of this one.")

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("previous")
        return .result()
    }
}

@available(iOS 17.0, *)
struct SGRecognizeSongIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Recognize Song"
    static let description = IntentDescription("Opens Spotify and listens for the song playing around you.")
    static let openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("recognize")
        return .result()
    }
}

@available(iOS 17.0, *)
enum SGSingMode: String, AppEnum {
    case toggle, on, off

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sing"
    static let caseDisplayRepresentations: [SGSingMode: DisplayRepresentation] = [
        .toggle: "Toggle", .on: "Turn On", .off: "Turn Off",
    ]
}

@available(iOS 17.0, *)
struct SGSingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Sing"
    static let description = IntentDescription("Turns the vocals of the song playing in Spotify down, or back up.")

    @Parameter(title: "Mode")
    var mode: SGSingMode

    init() {}

    init(mode: SGSingMode) {
        self.mode = mode
    }

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("sing", mode.rawValue)
        return .result()
    }
}

@available(iOS 17.0, *)
enum SGSleepLength: String, AppEnum {
    case minutes15, minutes30, minutes45, hour, endOfTrack, off

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Sleep Timer"
    static let caseDisplayRepresentations: [SGSleepLength: DisplayRepresentation] = [
        .minutes15: "15 minutes", .minutes30: "30 minutes", .minutes45: "45 minutes",
        .hour: "1 hour", .endOfTrack: "End of track", .off: "Off",
    ]
}

@available(iOS 17.0, *)
struct SGSleepTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Sleep Timer"
    static let description = IntentDescription("Pauses Spotify after a while, or at the end of the song playing.")

    @Parameter(title: "Length")
    var length: SGSleepLength

    init() {}

    init(length: SGSleepLength) {
        self.length = length
    }

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("timer", length.rawValue)
        return .result()
    }
}

// The Control Center sleep timer's configuration: the length the control was set to.
@available(iOS 18.0, *)
struct SGSleepTimerControlConfiguration: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "Sleep Timer"
    static let description = IntentDescription("Pauses Spotify after the time you pick.")
    static let isDiscoverable = false

    @Parameter(title: "Length", default: SGSleepLength.minutes30)
    var length: SGSleepLength

    init() {}

    init(length: SGSleepLength) {
        self.length = length
    }

    func perform() async throws -> some IntentResult {
        try SGShortcut.run("timer", length.rawValue)
        return .result()
    }
}
