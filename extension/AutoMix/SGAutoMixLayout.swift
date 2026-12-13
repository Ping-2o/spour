// Checks the running SonicKit against the interface the AutoMix satellite was built from.
//
// Interface27.swift is only a declaration of Apple's private types, so nothing at compile time proves
// their layout matches the framework on the phone. This reads each type's real metadata (through its
// exported metadata accessor) and compares its value witness table's size and stride with both the
// satellite's own view of the type and the fingerprints the reverse engineering recorded. A mismatch
// is reported by name, and SGAutoMixPlan refuses to plan rather than hand Apple's code a buffer of
// the wrong shape. The full dylib checks; the lean 26 dylib trusts the system, as Chroma's does.

import Foundation
import _SonicKit_MusicKit_Packages

private let sgRTLDDefault = UnsafeMutableRawPointer(bitPattern: -2)

private func sgMetadata(_ accessor: String) -> UnsafeRawPointer? {
    guard let symbol = dlsym(sgRTLDDefault, accessor) else { return nil }
    let call = unsafeBitCast(symbol, to: (@convention(c) () -> UnsafeRawPointer).self)
    return call()
}

// The Swift 6 value witness table keeps its function witnesses first; size and stride are the
// ninth and tenth words, and the extra-inhabitant count is the high half of the eleventh. They are
// the ABI's numbers, not this file's: an OS that moves them would turn the check into a false
// mismatch, which fails safe (no plan) rather than corrupting memory.
private func sgSizeAndStride(_ metadata: UnsafeRawPointer) -> (size: Int, stride: Int) {
    let table = metadata.load(fromByteOffset: -MemoryLayout<Int>.size, as: UnsafeRawPointer.self)
    return (table.load(fromByteOffset: 64, as: Int.self), table.load(fromByteOffset: 72, as: Int.self))
}

private func sgExtraInhabitants(_ metadata: UnsafeRawPointer) -> UInt32 {
    let table = metadata.load(fromByteOffset: -MemoryLayout<Int>.size, as: UnsafeRawPointer.self)
    let word = table.load(fromByteOffset: 80, as: UInt64.self)
    return UInt32(truncatingIfNeeded: word >> 32)
}

#if SGAUTOMIX_FULL

// The types the bridge itself allocates: the satellite's layout must equal the framework's.
private let sgBridgeTypes: [(name: String, accessor: String, size: Int, stride: Int)] = [
    ("Song", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV4SongVMa",
     MemoryLayout<TransitionPlanner.Song>.size, MemoryLayout<TransitionPlanner.Song>.stride),
    ("Song.ID", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV4SongV2IDVMa",
     MemoryLayout<TransitionPlanner.Song.ID>.size, MemoryLayout<TransitionPlanner.Song.ID>.stride),
    ("Song.Analysis", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV4SongV8AnalysisOMa",
     MemoryLayout<TransitionPlanner.Song.Analysis>.size, MemoryLayout<TransitionPlanner.Song.Analysis>.stride),
    ("Song.Context", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV4SongV7ContextVMa",
     MemoryLayout<TransitionPlanner.Song.Context>.size, MemoryLayout<TransitionPlanner.Song.Context>.stride),
    ("Transition", "_$s015_SonicKit_MusicB9_Packages10TransitionVMa",
     MemoryLayout<Transition>.size, MemoryLayout<Transition>.stride),
    ("Criteria", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV8CriteriaVMa",
     MemoryLayout<TransitionPlanner.Criteria>.size, MemoryLayout<TransitionPlanner.Criteria>.stride),
    ("Configuration", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV13ConfigurationVMa",
     MemoryLayout<TransitionPlanner.Configuration>.size, MemoryLayout<TransitionPlanner.Configuration>.stride),
    ("TransitionPlanner", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerVMa",
     MemoryLayout<TransitionPlanner>.size, MemoryLayout<TransitionPlanner>.stride),
    ("FailureReason", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV13FailureReasonOMa",
     MemoryLayout<TransitionPlanner.FailureReason>.size, MemoryLayout<TransitionPlanner.FailureReason>.stride),
    ("SongPlaybackState", "_$s015_SonicKit_MusicB9_Packages10TransitionV17SongPlaybackStateVMa",
     MemoryLayout<Transition.SongPlaybackState>.size, MemoryLayout<Transition.SongPlaybackState>.stride),
]

// The 17 types Interface27's layout check covers, with the (size, stride) of their first
// MemoryLayout triple as the reverse engineering recorded them.
private let sgInterfaceTypes: [(name: String, accessor: String, size: Int, stride: Int)] = [
    ("SongTime", "_$s015_SonicKit_MusicB9_Packages8SongTimeVMa", 8, 8),
    ("StretchedSongTime", "_$s015_SonicKit_MusicB9_Packages17StretchedSongTimeVMa", 8, 8),
    ("Transition.Complexity", "_$s015_SonicKit_MusicB9_Packages10TransitionV10ComplexityOMa", 1, 1),
    ("Transition.DSPGraph", "_$s015_SonicKit_MusicB9_Packages10TransitionV8DSPGraphVMa", 16, 16),
    ("Transition.TimeStretchingState", "_$s015_SonicKit_MusicB9_Packages10TransitionV19TimeStretchingStateVMa", 16, 16),
    ("Transition.SongPlaybackState", "_$s015_SonicKit_MusicB9_Packages10TransitionV17SongPlaybackStateVMa", 16, 16),
    ("TransitionSchedulingPolicy", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV0E16SchedulingPolicyOMa", 9, 16),
    ("Configuration", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV13ConfigurationVMa", 9, 16),
    ("OutgoingPlacement.EarlyPlacementConstraint", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV8CriteriaV17OutgoingPlacementO05EarlyI10ConstraintOMa", 8, 8),
    ("OutgoingPlacement.LatePlacementConstraint", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV8CriteriaV17OutgoingPlacementO04LateI10ConstraintOMa", 9, 16),
    ("OutgoingPlacement", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV8CriteriaV17OutgoingPlacementOMa", 9, 16),
    ("IncomingPlacement.EarlyPlacementConstraint", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV8CriteriaV17IncomingPlacementO05EarlyI10ConstraintOMa", 17, 24),
    ("IncomingPlacement", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV8CriteriaV17IncomingPlacementOMa", 17, 24),
    ("Criteria", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV8CriteriaVMa", 34, 40),
    ("Song.ID", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV4SongV2IDVMa", 16, 16),
    ("Song.Context", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV4SongV7ContextVMa", 17, 24),
    ("TransitionPlanner", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerVMa", 152, 152),
]

// The types whose spare bits the bridge's own values can carry a tag in. A Result<Transition,
// FailureReason> lays its case out at compile time from these declarations (see the report), so the
// stub must have spare bits exactly where the real type does; the count itself is read from the
// real metadata and only its presence is compared.
private let sgSpareTypes: [(name: String, accessor: String, spares: Bool)] = [
    ("Transition", "_$s015_SonicKit_MusicB9_Packages10TransitionVMa", true),
    ("FailureReason", "_$s015_SonicKit_MusicB9_Packages17TransitionPlannerV13FailureReasonOMa", true),
]

// The names of the types whose real layout differs, joined the way Chroma's message joins them;
// nil when the system matches Interface27.
func SGAMXLayoutChanges() -> String? {
    var changes: [String] = []
    for type in sgBridgeTypes + sgInterfaceTypes {
        guard let metadata = sgMetadata(type.accessor) else {
            changes.append(type.name)
            continue
        }
        let real = sgSizeAndStride(metadata)
        if real.size != type.size || real.stride != type.stride {
            changes.append(type.name)
        }
    }
    for type in sgSpareTypes {
        guard let metadata = sgMetadata(type.accessor) else {
            changes.append(type.name)
            continue
        }
        if (sgExtraInhabitants(metadata) > 0) != type.spares {
            changes.append(type.name)
        }
    }
    return changes.isEmpty ? nil : changes.joined(separator: ", ")
}

#else

func SGAMXLayoutChanges() -> String? { nil }

#endif
