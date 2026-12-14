// Driver for the AutoMix satellite on the host.
//
// It dlopens the dylib the build script made, resolves the same two C entry
// points the tweak finds with dlsym (SGAutoMixPlannerMissing, SGAutoMixPlan)
// and runs the cases below, printing the exact JSON in and out, then PASS/FAIL.
//
//   automix-harness <SpotifyGlassAutoMix.dylib> <SpotifyGlassAutoMix-missing.dylib>
//
// A Transition encodes the whole DSP graph as one long string, so a leaf string
// is clipped for reading and the exact JSON of every case is also written to
// build/out/<case>.json.

import Foundation
import Darwin

typealias MissingFn = @convention(c) () -> UnsafePointer<CChar>?
typealias PlanFn = @convention(c) (UnsafePointer<CChar>?, UnsafePointer<CChar>?,
                                   UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> UnsafeMutablePointer<CChar>?

var failed = 0
var passed = 0
let outDirectory: String = {
    let path = (CommandLine.arguments[1] as NSString).deletingLastPathComponent + "/out"
    try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    return path
}()

func report(_ name: String, _ ok: Bool, _ detail: String = "") {
    if ok { passed += 1 } else { failed += 1 }
    print("[\(ok ? "PASS" : "FAIL")] \(name)\(detail.isEmpty ? "" : " - \(detail)")")
}

func load(_ path: String) -> UnsafeMutableRawPointer? {
    guard let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL) else {
        print("dlopen failed: \(path): \(String(cString: dlerror()!))")
        return nil
    }
    return handle
}

func resolve<T>(_ handle: UnsafeMutableRawPointer, _ name: String, as type: T.Type) -> T? {
    guard let symbol = dlsym(handle, name) else { return nil }
    return unsafeBitCast(symbol, to: T.self)
}

func clip(_ string: String) -> String {
    let single = string.replacingOccurrences(of: "\n", with: "\\n")
    guard single.count > 100 else { return single }
    return String(single.prefix(100)) + "… (\(string.count) chars)"
}

// The planner's JSON is opaque: print every leaf with its path so durations,
// cue points and the rest can be read off whatever Transition encodes.
func flatten(_ value: Any, path: String, into lines: inout [String]) {
    switch value {
    case let object as [String: Any]:
        if object.isEmpty { lines.append("\(path) = {}") }
        for key in object.keys.sorted() { flatten(object[key]!, path: path.isEmpty ? key : "\(path).\(key)", into: &lines) }
    case let array as [Any]:
        if array.isEmpty { lines.append("\(path) = []") }
        for (index, element) in array.enumerated() { flatten(element, path: "\(path)[\(index)]", into: &lines) }
    case let number as NSNumber:
        lines.append("\(path) = \(number)")
    case let string as String:
        lines.append("\(path) = \"\(clip(string))\"")
    default:
        lines.append("\(path) = \(value)")
    }
}

func seconds(_ json: String) -> String {
    guard let data = json.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let musicKit = object["musicKit"] as? [String: Any],
          let zero = musicKit["_0"] as? [String: Any],
          let duration = zero["duration"] as? Double else { return "nil" }
    return String(duration)
}

struct PlanResult { var output: String?; var error: String? }

func runPlan(_ plan: PlanFn, from: String?, to: String?) -> PlanResult {
    var errorPointer: UnsafeMutablePointer<CChar>?
    func call(_ fromC: UnsafePointer<CChar>?, _ toC: UnsafePointer<CChar>?) -> UnsafeMutablePointer<CChar>? {
        plan(fromC, toC, &errorPointer)
    }
    let result: UnsafeMutablePointer<CChar>?
    switch (from, to) {
    case let (from?, to?): result = from.withCString { fromC in to.withCString { toC in call(fromC, toC) } }
    case let (from?, nil): result = from.withCString { call($0, nil) }
    case let (nil, to?): result = to.withCString { call(nil, $0) }
    case (nil, nil): result = call(nil, nil)
    }
    let output = result.map { String(cString: $0) }
    let error = errorPointer.map { String(cString: $0) }
    if let result { free(result) }
    if let errorPointer { free(errorPointer) }
    return PlanResult(output: output, error: error)
}

enum Expect {
    case json                  // a Transition came back and parses
    case error                 // nil plus a non-empty message
    case errorText(String)     // nil plus exactly this message
    case sameAs(String)        // a Transition identical to another case's
}

func caseName(_ name: String) -> String {
    name.replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: "(", with: "")
        .replacingOccurrences(of: ")", with: "").replacingOccurrences(of: "/", with: "-")
}

func planCase(_ name: String, _ plan: PlanFn, from: String?, to: String?, expect: Expect) {
    print("")
    print("case: \(name)")
    print("  from: \(from ?? "NULL")  (duration \(from.map(seconds) ?? "nil")s)")
    print("  to:   \(to ?? "NULL")  (duration \(to.map(seconds) ?? "nil")s)")

    let result = runPlan(plan, from: from, to: to)
    if let output = result.output {
        try? output.write(toFile: "\(outDirectory)/\(caseName(name)).json", atomically: true, encoding: .utf8)
        print("  out:  (\(output.utf8.count) bytes, exact JSON in build/out/\(caseName(name)).json)")
        var lines: [String] = []
        if let data = output.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: data) {
            flatten(object, path: "", into: &lines)
            for line in lines { print("        \(line)") }
        }
        switch expect {
        case .json: report(name, true, "expected a Transition")
        case .sameAs(let other):
            // Encoded key order follows Swift's per-process dictionary seed, so compare the parsed JSON.
            func object(_ text: String) -> Any? {
                text.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) }
            }
            let previous = (try? String(contentsOfFile: "\(outDirectory)/\(caseName(other)).json", encoding: .utf8)) ?? ""
            let same = (object(previous) as? NSObject)?.isEqual(object(output) as? NSObject) ?? false
            report(name, same, same ? "same Transition as \"\(other)\"" : "differs from \"\(other)\"")
        case .error, .errorText: report(name, false, "expected a failure, got a Transition")
        }
    } else {
        print("  out:  NULL")
        print("  err:  \(result.error ?? "<none>")")
        switch expect {
        case .error: report(name, result.error?.isEmpty == false, "expected an error message")
        case .errorText(let text): report(name, result.error == text, "expected \"\(text)\"")
        case .json: report(name, false, "expected a Transition, got a failure")
        case .sameAs(let other): report(name, false, "expected the same Transition as \"\(other)\"")
        }
    }
}

func missingCase(_ name: String, _ missing: MissingFn, expect: String?) {
    print("")
    print("case: \(name)")
    let value = missing().map { String(cString: $0) }
    print("  SGAutoMixPlannerMissing -> \(value.map { "\"\($0)\"" } ?? "NULL")")
    report(name, value == expect, expect == nil ? "expected NULL (every weak symbol present)"
                                                : "expected \"\(expect!)\"")
}

func pair(_ duration: Double) -> String { "{\"musicKit\":{\"_0\":{\"duration\":\(duration)}}}" }

func main() {
    let arguments = CommandLine.arguments
    guard arguments.count >= 3 else {
        print("usage: automix-harness <full dylib> <missing-symbol dylib>")
        exit(2)
    }
    guard let full = load(arguments[1]), let absent = load(arguments[2]) else { exit(2) }

    guard let plan: PlanFn = resolve(full, "SGAutoMixPlan", as: PlanFn.self),
          let missing: MissingFn = resolve(full, "SGAutoMixPlannerMissing", as: MissingFn.self),
          let absentMissing: MissingFn = resolve(absent, "SGAutoMixPlannerMissing", as: MissingFn.self) else {
        print("could not resolve the C entry points")
        exit(2)
    }

    // The failure paths first: what the tweak checks before it plans.
    missingCase("missing Symbol check all present", missing, expect: nil)
    missingCase("missing Symbol check one absent", absentMissing,
                expect: "_$s015_SonicKit_MusicB9_Packages99SGAutoMixHarnessAbsentSymbol")

    // A pair of songs. The planner only gets each song's duration: the bridge
    // passes analysis: nil, so any other analysis field in the JSON is ignored.
    planCase("plan from 180s to 200s", plan, from: pair(180), to: pair(200), expect: .json)
    planCase("plan near durations 200s to 201s", plan, from: pair(200), to: pair(201), expect: .json)
    planCase("identical songs 180s to 180s", plan, from: pair(180), to: pair(180), expect: .json)
    planCase("analysis fields ignored", plan,
             from: "{\"musicKit\":{\"_0\":{\"duration\":180,\"beats\":[{\"time\":1.5,\"confidence\":0.9}],\"loudness\":-14.2,\"key\":\"C\"}}}",
             to: pair(200), expect: .sameAs("plan from 180s to 200s"))

    // Failure paths.
    planCase("zero duration", plan, from: pair(0), to: pair(0), expect: .errorText("songDurationInvalid"))
    planCase("malformed JSON from", plan, from: "{not json", to: pair(200), expect: .errorText("songDurationInvalid"))
    planCase("malformed JSON to", plan, from: pair(180), to: "[]", expect: .errorText("songDurationInvalid"))
    planCase("missing duration", plan, from: "{\"musicKit\":{\"_0\":{}}}", to: pair(200), expect: .errorText("songDurationInvalid"))
    planCase("NULL from JSON", plan, from: nil, to: pair(200), expect: .errorText("no planner"))

    print("")
    print("\(passed) passed, \(failed) failed")
    exit(failed == 0 ? 0 : 1)
}

main()
