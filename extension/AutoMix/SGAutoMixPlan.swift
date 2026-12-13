// The two C functions the core tweak finds with dlsym in this dylib.
//
//   SGAutoMixPlannerMissing() -> const char *
//       The mangled name of the first SonicKit symbol this dylib weak-links that the installed
//       system does not have, or NULL when everything is there. The string is owned by this dylib
//       and must not be freed.
//
//   SGAutoMixPlan(fromJSON, toJSON, &err) -> char *
//       A malloc'd UTF-8 C string holding SonicKit's Transition encoded as JSON, or NULL. On NULL,
//       *err (when not NULL) receives a malloc'd message the caller frees.
//
// The JSON in is an Analysis per song (`{"musicKit":{"_0":{"duration":...}}}`); the JSON out is
// Apple's Transition encoding. Planning is Apple's: this file only marshals.
//
// The Apple Music analysis is not fetched here yet: only the duration the player already knows is
// handed to Song, and analysis/context are nil. SGAMXAnalysisForTrack in the tweak is the hook where
// the ISRC lookup and the audio-analysis JSON belong; until it answers, the planner gets no beats,
// no fades and no loudness, and most pairs come back as a FailureReason, which the caller logs and
// leaves to Spotify.

import Foundation
import Darwin
import _SonicKit_MusicKit_Packages

private let sgRTLDDefault = UnsafeMutableRawPointer(bitPattern: -2)
private var sgMissingBuffer: UnsafeMutablePointer<CChar>?

private func sgSetError(_ out: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?, _ message: String) {
    guard let out else { return }
    out.pointee = strdup(message)
}

// The duration the song's own JSON carries; nil when it is absent or not a number.
private func sgDuration(_ json: String) -> Double? {
    guard let data = json.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let musicKit = object["musicKit"] as? [String: Any],
          let zero = musicKit["_0"] as? [String: Any],
          let duration = zero["duration"] as? Double else { return nil }
    return duration
}

// Chroma reports a planner failure by dumping the FailureReason and trimming it.
private func sgFailureText(_ reason: TransitionPlanner.FailureReason) -> String {
    var text = ""
    dump(reason, to: &text)
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func sgSong(_ json: String, id: String) throws -> TransitionPlanner.Song {
    let duration = sgDuration(json)
    return try TransitionPlanner.Song(id: TransitionPlanner.Song.ID(id),
                                      duration: duration,
                                      analysis: nil,
                                      context: nil)
}

@_cdecl("SGAutoMixPlannerMissing")
public func SGAutoMixPlannerMissing() -> UnsafePointer<CChar>? {
    for name in SGAMXWeakSymbols where dlsym(sgRTLDDefault, name) == nil {
        if let old = sgMissingBuffer { free(old) }
        sgMissingBuffer = strdup(name)
        return sgMissingBuffer.map { UnsafePointer($0) }
    }
    return nil
}

@_cdecl("SGAutoMixPlan")
public func SGAutoMixPlan(_ fromJSON: UnsafePointer<CChar>?,
                          _ toJSON: UnsafePointer<CChar>?,
                          _ errorOut: UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> UnsafeMutablePointer<CChar>? {
    guard let fromJSON, let toJSON else {
        sgSetError(errorOut, "no planner")
        return nil
    }
    if let changes = SGAMXLayoutChanges() {
        sgSetError(errorOut, "this system's planner types differ from Interface27.swift: \(changes)")
        return nil
    }
    do {
        let from = try sgSong(String(cString: fromJSON), id: "from")
        let to = try sgSong(String(cString: toJSON), id: "to")
        let planner = try TransitionPlanner(configuration: .default)
        switch try planner.transition(from: from, to: to, criteria: .default) {
        case .success(let transition):
            let data = try JSONEncoder().encode(transition)
            guard let text = String(data: data, encoding: .utf8) else {
                sgSetError(errorOut, "the plan would not decode")
                return nil
            }
            return strdup(text)
        case .failure(let reason):
            let text = sgFailureText(reason)
            sgSetError(errorOut, text.isEmpty ? "no reason given" : text)
            return nil
        }
    } catch {
        sgSetError(errorOut, String(describing: error))
        return nil
    }
}
