// The Siri and Shortcuts actions: the intents in Shared/LiveActivity, each with the phrases someone
// says to Siri and the tile Shortcuts shows. scripts/build-extension.sh reads them into Spotify's App
// Intents metadata (scripts/merge-appintents.py puts them in the IPA).
import AppIntents

// The provider the metadata processor reads: every entry is a literal AppShortcut, which is what it
// looks for in appShortcuts (a reference to one is refused).
@available(iOS 17.0, *)
struct SGAppShortcuts: AppShortcutsProvider {
    @AppShortcutsBuilder
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SGLikeSongIntent(),
                    phrases: ["Like this song in \(.applicationName)",
                              "Add this song to Liked Songs in \(.applicationName)"],
                    shortTitle: "Like", systemImageName: "heart")
        AppShortcut(intent: SGNextTrackIntent(),
                    phrases: ["Skip this song in \(.applicationName)"],
                    shortTitle: "Next", systemImageName: "forward.end")
        AppShortcut(intent: SGPreviousTrackIntent(),
                    phrases: ["Previous song in \(.applicationName)"],
                    shortTitle: "Previous", systemImageName: "backward.end")
        AppShortcut(intent: SGPlayPauseIntent(),
                    phrases: ["Play in \(.applicationName)"],
                    shortTitle: "Play", systemImageName: "playpause")
        AppShortcut(intent: SGRecognizeSongIntent(),
                    phrases: ["Recognize this song in \(.applicationName)"],
                    shortTitle: "Recognize", systemImageName: "waveform.badge.magnifyingglass")
        AppShortcut(intent: SGSingIntent(),
                    phrases: ["Sing \(\.$mode) in \(.applicationName)"],
                    shortTitle: "Sing", systemImageName: "music.mic")
        AppShortcut(intent: SGSleepTimerIntent(),
                    phrases: ["Set a sleep timer for \(\.$length) in \(.applicationName)"],
                    shortTitle: "Sleep Timer", systemImageName: "moon.zzz")
    }
}

// The same list as one array, for anything that wants to count or name them.
@available(iOS 17.0, *)
struct SGAllShortcuts {
    static var all: [AppShortcut] { SGAppShortcuts.appShortcuts }
}
