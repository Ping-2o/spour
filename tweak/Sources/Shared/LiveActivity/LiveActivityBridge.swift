// ActivityKit is Swift only, so LiveActivity.x reaches it through this class.
import ActivityKit
import Foundation
import os

// One update's worth of state, filled in by LiveActivity.x and handed to show(_:). The types are the
// ones the report recovered from Chroma's dylib; titles, artists and URIs pair up by index.
@available(iOS 17.0, *)
@objc(SGLiveActivityContent)
public final class SGLiveActivityContent: NSObject {
    @objc public var view: Int = 0
    @objc public var textSize: Int = 1
    @objc public var paused = false
    @objc public var centered = false
    @objc public var title = ""
    @objc public var artist = ""
    @objc public var titles: [String] = []
    @objc public var artists: [String] = []
    @objc public var uris: [String] = []
    @objc public var cover = false
    @objc public var artwork: Data?
    @objc public var accent: Int = 0
    @objc public var background: Int = 0
    @objc public var hasProgress = false
    @objc public var elapsed: Double = 0
    @objc public var duration: Double = 0
    @objc public var progressStart: Date?
    @objc public var progressEnd: Date?
    @objc public var line = ""
    @objc public var nextLine = ""
    @objc public var translation = ""
    @objc public var tab: Int = 0
    @objc public var shuffle = false
    @objc public var repeatMode: Int = 0
    @objc public var timerEnd: Date?
    @objc public var timerEndOfTrack = false
}

@available(iOS 17.0, *)
@objc(SGLiveActivityBridge)
public final class SGLiveActivityBridge: NSObject {
    private static let log = Logger(subsystem: "spotifyglass", category: "live activity")

    private static var current: Activity<SGLyricsAttributes>? {
        Activity<SGLyricsAttributes>.activities.first { $0.activityState == .active || $0.activityState == .stale }
    }

    // Whether the system lets this app show activities at all.
    @objc public static var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    @objc public static var isShowing: Bool { current != nil }

    // Updates and ends go out one at a time in the order asked for, since ActivityKit applies
    // concurrent ones in whatever order they finish. An update still waiting gives way to a newer one.
    private enum Change: Sendable {
        case update(String, ActivityContent<SGLyricsAttributes.ContentState>)
        case end([String])
    }

    private struct Pending: Sendable {
        var changes: [Change] = []
        var sending = false
    }

    private static let pending = OSAllocatedUnfairLock(initialState: Pending())

    private static func queue(_ change: Change) {
        let start = pending.withLock { pending in
            if case .update(let id, _) = change, case .update(let waiting, _)? = pending.changes.last, waiting == id {
                pending.changes.removeLast()
            }
            pending.changes.append(change)
            if pending.sending { return false }
            pending.sending = true
            return true
        }
        if start { Task { await send() } }
    }

    private static func send() async {
        while let change = pending.withLock({ pending -> Change? in
            if pending.changes.isEmpty {
                pending.sending = false
                return nil
            }
            return pending.changes.removeFirst()
        }) {
            let activities = Activity<SGLyricsAttributes>.activities
            switch change {
            case .update(let id, let content):
                await activities.first { $0.id == id }?.update(content)
            case .end(let ids):
                for activity in activities where ids.contains(activity.id) {
                    await activity.end(nil, dismissalPolicy: .immediate)
                }
            }
        }
    }

    // One call per new state. A new activity can only be requested while the app is in the foreground;
    // an update works from the background.
    @objc(show:)
    public static func show(_ content: SGLiveActivityContent) {
        var tracks: [SGLyricsAttributes.Track] = []
        for index in content.titles.indices where index < content.artists.count && index < content.uris.count {
            tracks.append(SGLyricsAttributes.Track(title: content.titles[index],
                                                  artist: content.artists[index],
                                                  uri: content.uris[index]))
        }
        let progress = content.hasProgress
            ? SGLyricsAttributes.Progress(elapsed: content.elapsed, duration: content.duration,
                                          start: content.progressStart, end: content.progressEnd)
            : nil
        let state = SGLyricsAttributes.ContentState(
            view: SGLyricsAttributes.View(rawValue: content.view) ?? .lyrics,
            paused: content.paused,
            title: content.title, artist: content.artist,
            cover: content.cover, artwork: content.artwork,
            accent: content.accent == 0 ? nil : content.accent,
            background: content.background == 0 ? nil : content.background,
            progress: progress,
            line: content.line, translation: content.translation, nextLine: content.nextLine,
            textSize: SGLyricsAttributes.TextSize(rawValue: content.textSize) ?? .medium,
            centered: content.centered,
            tracks: tracks,
            tab: SGLyricsAttributes.Tab(rawValue: content.tab) ?? .controls,
            shuffle: content.shuffle, repeatMode: content.repeatMode,
            timerEnd: content.timerEnd, timerEndOfTrack: content.timerEndOfTrack,
            labels: SGLyricsAttributes.Labels())
        let activityContent = ActivityContent(state: state, staleDate: nil)
        if let activity = current {
            queue(.update(activity.id, activityContent))
            return
        }
        guard allowed else {
            log.notice("[spotifyglass] live activity: activities are off for this app")
            return
        }
        do {
            let activity = try Activity.request(attributes: SGLyricsAttributes(), content: activityContent, pushType: nil)
            log.notice("[spotifyglass] live activity: started \(activity.id, privacy: .public)")
        } catch {
            log.error("[spotifyglass] live activity: request failed: \(String(describing: error), privacy: .public)")
        }
    }

    // Named now, so an activity requested after this call is not ended with them.
    @objc public static func end() {
        queue(.end(Activity<SGLyricsAttributes>.activities.map(\.id)))
    }

    // The app is going away: end now rather than leaving a card that will never update again.
    @objc public static func endBeforeExit() {
        let ids = Activity<SGLyricsAttributes>.activities.map(\.id)
        guard !ids.isEmpty else { return }
        Task {
            for activity in Activity<SGLyricsAttributes>.activities where ids.contains(activity.id) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
