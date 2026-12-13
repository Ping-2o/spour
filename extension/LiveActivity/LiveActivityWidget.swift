// The Live Activity's face, one of three views: the line being sung (with its translation and the next
// line under it), the tracks up next, or the control menu, a tab bar over Controls, Queue and Timer. A
// tap reaches the tweak as an intent and the new state takes over a second to render, so every on/off
// control is a Toggle, whose look the system flips the moment it is tapped, and what only changes
// after the render is marked invalidatable. iOS clips a lock screen Live Activity at 160 points, so
// every view is kept under it. On Apple Watch the same activity draws its Small face. Built with the
// tweak's LiveActivityShared.swift by scripts/build-extension.sh.
import ActivityKit
import AppIntents
import SwiftUI
import UIKit
import WidgetKit

private let defaultAccent = Color(red: 0.12, green: 0.84, blue: 0.38)
private let idle = Color.white.opacity(0.08)

typealias State = SGLyricsAttributes.ContentState
typealias Tab = SGLyricsAttributes.Tab
typealias Labels = SGLyricsAttributes.Labels

extension Color {
    // The tweak sends a colour packed as 0xRRGGBB.
    init?(packed: Int?) {
        guard let packed else { return nil }
        self.init(red: Double((packed >> 16) & 0xff) / 255,
                  green: Double((packed >> 8) & 0xff) / 255,
                  blue: Double(packed & 0xff) / 255)
    }
}

extension State {
    var words: Labels { labels ?? .english }
    var tint: Color { Color(packed: accent) ?? defaultAccent }
    var backdrop: Color { Color(packed: background) ?? Color.black.opacity(0.75) }

    var lyricFont: Font {
        switch textSize {
        case .small: .subheadline.weight(.bold)
        case .medium: .title3.weight(.bold)
        case .large: .title2.weight(.bold)
        }
    }

    var lyricFrame: Alignment { centered ? .center : .leading }
}

@main
struct SGLiveActivityBundle: WidgetBundle {
    var body: some Widget {
        SGLyricsLiveActivity()
        if #available(iOS 18.0, *) {
            SGLikeControl()
            SGSingControl()
            SGSleepTimerControl()
        }
    }
}

extension SGLyricsAttributes.Tab {
    var symbol: String {
        switch self {
        case .controls: "slider.horizontal.3"
        case .queue: "list.bullet"
        case .timer: "moon.zzz"
        }
    }

    func title(_ words: Labels) -> String {
        switch self {
        case .controls: words.controls
        case .queue: words.queue
        case .timer: words.timer
        }
    }
}

struct SGLyricsLiveActivity: Widget {
    var body: some WidgetConfiguration {
        // The small Apple Watch family needs supplementalActivityFamilies([.small]), which is iOS 18,
        // and this appex still runs on 17: SwiftUI cannot merge the two branches in one opaque body,
        // and a WidgetBundle has no else. Families still reads the family on 18, so the small face is
        // drawn whenever the system asks for it; the phone and watch use the lock screen face below.
        liveActivityConfiguration()
    }
}

private func liveActivityConfiguration() -> some WidgetConfiguration {
    ActivityConfiguration(for: SGLyricsAttributes.self) { context in
        Families(state: context.state)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, context.state.view == .panel ? 12 : 16)
            .padding(.vertical, 12)
            .foregroundStyle(.white)
            .activityBackgroundTint(context.state.backdrop)
            .activitySystemActionForegroundColor(.white)
            .widgetURL(URL(string: "spotify:"))
    } dynamicIsland: { context in
        DynamicIsland {
            DynamicIslandExpandedRegion(.bottom) {
                Group {
                    if context.state.view == .panel {
                        Summary(state: context.state)
                    } else {
                        ContentView(state: context.state, upNext: 3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 4)
            }
        } compactLeading: {
            CompactMark(state: context.state)
        } compactTrailing: {
            CompactTrailing(state: context.state)
        } minimal: {
            PlayingMark(state: context.state)
        }
        .keylineTint(context.state.tint)
        .widgetURL(URL(string: "spotify:"))
    }
}

// MARK: - Families

// Which face the activity draws: the phone's lock screen, or the small one Apple Watch's Smart Stack
// asks for (ActivityFamily is iOS 18, so below it there is only the lock screen).
struct Families: View {
    let state: State

    var body: some View {
        if #available(iOS 18.0, *) {
            Families18(state: state)
        } else {
            LockScreen(state: state)
        }
    }
}

@available(iOS 18.0, *)
private struct Families18: View {
    @Environment(\.activityFamily) private var family
    let state: State

    var body: some View {
        if family == .small {
            Small(state: state)
        } else {
            LockScreen(state: state)
        }
    }
}

// MARK: - Lock screen and watch

struct LockScreen: View {
    let state: State

    var body: some View {
        VStack(alignment: state.centered ? .center : .leading, spacing: 6) {
            Heading(state: state)
            if state.view == .lyrics {
                LyricsView(state: state)
            } else {
                ContentView(state: state, upNext: 3)
            }
            SGLiveActivityProgressRow(state: state, times: true)
        }
    }
}

// The Apple Watch Smart Stack face: one line, the track and the progress.
struct Small: View {
    let state: State

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                SGLiveActivityCover(state: state, side: 22, corner: 6)
                Text(state.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            if state.view == .lyrics {
                Text(state.line)
                    .font(.caption2.weight(.bold))
                    .lineLimit(1)
            } else {
                Summary(state: state)
            }
            SGLiveActivityProgressRow(state: state)
        }
    }
}

struct Heading: View {
    let state: State

    var body: some View {
        HStack(spacing: 8) {
            SGLiveActivityCover(state: state, side: 34, corner: 8)
            VStack(alignment: .leading, spacing: 1) {
                Text(state.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(state.artist)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if state.paused {
                Image(systemName: "pause.fill")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .invalidatableContent()
    }
}

// The cover, or a note when there is none (or artwork is switched off).
struct SGLiveActivityCover: View {
    let state: State
    var side: CGFloat = 44
    var corner: CGFloat = 10

    var body: some View {
        Group {
            if state.cover, let data = state.artwork, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(idle)
                    .overlay(Image(systemName: "music.note").font(.caption).foregroundStyle(.white.opacity(0.6)))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

// MARK: - Progress

struct Progress: View {
    let elapsed: Double
    let duration: Double
    let start: Date?
    let end: Date?

    var body: some View {
        if let start, let end, end > start {
            ProgressView(timerInterval: start...end, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
        } else {
            ProgressView(value: min(max(elapsed, 0), max(duration, 0)), total: max(duration, 1))
        }
    }
}

struct SGLiveActivityProgressRow: View {
    var _accent: Color?
    let state: State
    var times = false

    var body: some View {
        if let progress = state.progress {
            VStack(spacing: 2) {
                Progress(elapsed: progress.elapsed, duration: progress.duration,
                         start: progress.start, end: progress.end)
                    .tint(_accent ?? state.tint)
                if times {
                    HStack {
                        Text(timeText(progress.elapsed))
                        Spacer(minLength: 0)
                        Text(timeText(max(progress.duration - progress.elapsed, 0)))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
    }
}

private func timeText(_ seconds: Double) -> String {
    let whole = max(Int(seconds.rounded()), 0)
    return String(format: "%d:%02d", whole / 60, whole % 60)
}

// MARK: - Dynamic Island marks

struct PlayingMark: View {
    var _accent: Color?
    let state: State

    var body: some View {
        Image(systemName: state.paused ? "pause.fill" : "waveform")
            .symbolEffect(.variableColor.iterative, isActive: !state.paused)
            .foregroundStyle(_accent ?? state.tint)
    }
}

struct CompactMark: View {
    let state: State

    var body: some View {
        Group {
            if let data = state.artwork, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "music.note")
                    .foregroundStyle(state.tint)
            }
        }
        .frame(width: 18, height: 18)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

struct CompactTrailing: View {
    var _accent: Color?
    let state: State

    var body: some View {
        if let end = state.timerEnd, end > Date() {
            Text(timerInterval: Date()...end, countsDown: true)
                .monospacedDigit()
                .foregroundStyle(_accent ?? state.tint)
                .frame(maxWidth: 44)
        } else {
            PlayingMark(_accent: _accent, state: state)
        }
    }
}

// MARK: - Lyrics and queue

private struct ContentView: View {
    let state: State
    let upNext: Int

    var body: some View {
        switch state.view {
        case .lyrics: LyricsView(state: state)
        case .queue: QueueView(state: state, upNext: upNext)
        case .panel: PanelView(state: state)
        }
    }
}

private struct LyricsView: View {
    let state: State

    var body: some View {
        VStack(alignment: state.centered ? .center : .leading, spacing: 4) {
            Text(state.line)
                .font(state.lyricFont)
                .multilineTextAlignment(state.centered ? .center : .leading)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .direction(of: state.line)
                .frame(maxWidth: .infinity, alignment: state.lyricFrame)
            if !state.translation.isEmpty {
                Text(state.translation)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
                    .direction(of: state.translation)
                    .frame(maxWidth: .infinity, alignment: state.lyricFrame)
            }
            if !state.nextLine.isEmpty {
                Text(state.nextLine)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1)
                    .direction(of: state.nextLine)
                    .frame(maxWidth: .infinity, alignment: state.lyricFrame)
            }
        }
    }
}

// Whether a line is written right to left, told by its first letter the way the Unicode bidi algorithm
// tells a paragraph's direction. Each line is asked on its own, since a song can mix scripts, and the
// phone's language has no say in it. The tweak's lyrics page asks the same (SGRKaraokeView.m).
private func readsRightToLeft(_ text: String) -> Bool {
    guard let first = text.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return false }
    switch first.value {
    case 0x0590...0x08FF,      // Hebrew, Arabic, Syriac, Thaana, N'Ko and on
         0xFB1D...0xFDFF,      // Hebrew and Arabic presentation forms
         0xFE70...0xFEFF,      // Arabic presentation forms B
         0x10800...0x10FFF,    // the old scripts written right to left
         0x1E800...0x1EFFF:    // Mende Kikakui and Adlam
        return true
    default:
        return false
    }
}

private extension View {
    // A line written right to left is laid out right to left, against the right edge; any other is left
    // the way it was.
    @ViewBuilder func direction(of line: String) -> some View {
        if readsRightToLeft(line) {
            frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, .rightToLeft)
        } else {
            self
        }
    }
}

private struct QueueView: View {
    let state: State
    let upNext: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(state.words.upNext)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.45))
            if state.tracks.isEmpty {
                Text(state.words.nothingUpNext)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            ForEach(Array(state.tracks.prefix(upNext).enumerated()), id: \.offset) { _, track in
                // A tap skips ahead to the track.
                Button(intent: SGPlayQueuedTrackIntent(track.uri)) {
                    (Text(track.title).fontWeight(.semibold) + Text("  " + track.artist).foregroundColor(.white.opacity(0.5)))
                        .font(.subheadline)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Control menu

// The expanded Dynamic Island has room for one line of the menu.
struct Summary: View {
    let state: State

    var body: some View {
        Group {
            switch state.tab {
            case .controls:
                Text("\(state.title) · \(state.artist)")
            case .queue:
                Text(state.tracks.first.map { "\(state.words.upNext): \($0.title)" } ?? state.words.nothingUpNext)
            case .timer:
                if let end = state.timerEnd, end > Date() {
                    Text("\(state.words.stopsIn) \(Text(timerInterval: Date()...end, countsDown: true))")
                } else if state.timerEndOfTrack {
                    Text(state.words.stopsAtEndOfTrack)
                } else {
                    Text(state.words.noTimer)
                }
            }
        }
        .font(.subheadline.weight(.semibold))
        .lineLimit(1)
        .invalidatableContent()
    }
}

private struct PanelView: View {
    let state: State

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(Tab.allCases, id: \.self) { tab in
                    Toggle(isOn: tab == state.tab, intent: SGLiveActivityActionIntent("tab:\(tab.rawValue)")) {
                        EmptyView()
                    }
                    .toggleStyle(TabStyle(tab: tab, title: tab.title(state.words), accent: state.tint))
                }
            }
            Group {
                switch state.tab {
                case .controls: ControlsPage(state: state)
                case .queue: QueuePage(state: state)
                case .timer: TimerPage(state: state)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct TabStyle: ToggleStyle {
    let tab: Tab
    let title: String
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            Image(systemName: tab.symbol)
            if configuration.isOn {
                Text(title)
            }
        }
        .font(.caption.weight(.semibold))
        .frame(maxWidth: .infinity)
        .frame(height: 24)
        .background(Capsule().fill(configuration.isOn ? accent.opacity(0.22) : idle))
        .foregroundStyle(configuration.isOn ? accent : .white.opacity(0.7))
    }
}

private struct ChipLabel: View {
    let symbol: String
    let label: String

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
            Text(label)
                .font(.caption2.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 48)
    }
}

private struct ChipStyle: ToggleStyle {
    let symbol: String
    var onSymbol: String?
    let label: String
    var onLabel: String?
    let accent: Color
    // Play and pause flips its symbol but is not a setting, so it keeps the idle fill either way.
    var lights = true

    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        ChipLabel(symbol: on ? onSymbol ?? symbol : symbol, label: on ? onLabel ?? label : label)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on && lights ? accent.opacity(0.22) : idle))
            .foregroundStyle(on && lights ? accent : .white)
    }
}

private struct ChipButton: View {
    let action: String
    let symbol: String
    let label: String
    let accent: Color
    var lit = false

    var body: some View {
        Button(intent: SGLiveActivityActionIntent(action)) {
            ChipLabel(symbol: symbol, label: label)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(lit ? accent.opacity(0.22) : idle))
                .foregroundStyle(lit ? accent : .white)
        }
        .buttonStyle(.plain)
    }
}

private struct ControlsPage: View {
    let state: State

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(state.title)
                    .font(.subheadline.weight(.semibold))
                Text(state.artist)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.55))
            }
            .lineLimit(1)
            .invalidatableContent()
            HStack(spacing: 6) {
                ChipButton(action: "previous", symbol: "backward.fill", label: state.words.previous, accent: state.tint)
                Toggle(isOn: !state.paused, intent: SGLiveActivityActionIntent("toggle")) { EmptyView() }
                    .toggleStyle(ChipStyle(symbol: "play.fill", onSymbol: "pause.fill",
                                           label: state.words.play, onLabel: state.words.pause,
                                           accent: state.tint, lights: false))
                ChipButton(action: "next", symbol: "forward.fill", label: state.words.next, accent: state.tint)
                Toggle(isOn: state.shuffle, intent: SGLiveActivityActionIntent("shuffle")) { EmptyView() }
                    .toggleStyle(ChipStyle(symbol: "shuffle", label: state.words.shuffle, accent: state.tint))
                // Three states, so a button: the new one shows once the render lands.
                ChipButton(action: "repeat", symbol: state.repeatMode == 2 ? "repeat.1" : "repeat",
                           label: state.words.repeatMode, accent: state.tint, lit: state.repeatMode != 0)
                    .invalidatableContent()
            }
        }
    }
}

private struct QueuePage: View {
    let state: State

    var body: some View {
        VStack(spacing: 4) {
            if state.tracks.isEmpty {
                Text(state.words.nothingUpNext)
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(maxWidth: .infinity, minHeight: 60)
            }
            ForEach(Array(state.tracks.prefix(3).enumerated()), id: \.offset) { _, track in
                Button(intent: SGPlayQueuedTrackIntent(track.uri)) {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                            .font(.caption)
                            .foregroundStyle(state.tint)
                        Text(track.title)
                            .font(.footnote.weight(.semibold))
                        Text(track.artist)
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer(minLength: 0)
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(idle))
                }
                .buttonStyle(.plain)
            }
        }
        .invalidatableContent()
    }
}

private struct TimerPage: View {
    let state: State

    var body: some View {
        Group {
            if (state.timerEnd.map { $0 > Date() } ?? false) || state.timerEndOfTrack {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(state.words.musicStops)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.55))
                        if let end = state.timerEnd {
                            Text(timerInterval: Date()...end, countsDown: true)
                                .font(.system(size: 34, weight: .bold).monospacedDigit())
                                .foregroundStyle(state.tint)
                        } else {
                            Text(state.words.endOfTrack)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(state.tint)
                        }
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 8) {
                        if state.timerEnd != nil {
                            ChipButton(action: "timer:add", symbol: "plus", label: state.words.addMinutes, accent: state.tint)
                        }
                        ChipButton(action: "timer:cancel", symbol: "xmark", label: state.words.cancel, accent: state.tint)
                    }
                    .frame(width: state.timerEnd != nil ? 140 : 66)
                }
            } else {
                HStack(spacing: 8) {
                    ChipButton(action: "timer:15", symbol: "moon", label: "15 min", accent: state.tint)
                    ChipButton(action: "timer:30", symbol: "moon", label: "30 min", accent: state.tint)
                    ChipButton(action: "timer:60", symbol: "moon", label: state.words.hour, accent: state.tint)
                    ChipButton(action: "timer:track", symbol: "music.note", label: state.words.endOfTrack, accent: state.tint)
                }
            }
        }
        .invalidatableContent()
    }
}

// MARK: - Control Center

@available(iOS 18.0, *)
struct SGLikeControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "spotifyglass.control.like") {
            ControlWidgetButton(action: SGLikeSongIntent()) {
                Label("Like Song", systemImage: "heart")
            }
        }
        .displayName("Like Song")
        .description("Adds the song playing in Spotify to Liked Songs.")
    }
}

@available(iOS 18.0, *)
struct SGSingControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "spotifyglass.control.sing") {
            ControlWidgetButton(action: SGSingIntent(mode: .toggle)) {
                Label("Turn Sing on or off", systemImage: "music.mic")
            }
        }
        .displayName("Sing")
        .description("Turns the vocals down, or back up.")
    }
}

@available(iOS 18.0, *)
struct SGSleepTimerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: "spotifyglass.control.sleepTimer",
                                      intent: SGSleepTimerControlConfiguration.self) { configuration in
            ControlWidgetButton(action: SGSleepTimerIntent(length: configuration.length)) {
                Label("Sleep Timer", systemImage: "moon.zzz")
            }
        }
        .displayName("Sleep Timer")
        .description("Pauses Spotify after the time you pick.")
        .promptsForUserConfiguration()
    }
}
