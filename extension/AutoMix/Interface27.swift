// Chroma's hand-written view of Apple's private `_SonicKit_MusicKit_Packages` module: just the
// types and calls the AutoMix bridge touches. It is compiled to a .swiftmodule only, under the
// module name the real framework uses, so every declaration mangles to the symbol Apple's framework
// exports. The satellite references them; dyld resolves them at load time against the real module.
//
// The stored layouts are opaque on purpose. Their sizes are the ones measured from the real
// framework's type metadata (the size and stride of each type's value witness table), so a value
// the framework fills in fits the space the satellite reserves for it. SGAutoMixLayout re-checks
// them against the running framework and refuses to plan when they differ.
//
// This is Interface27, not the framework. The bodies below are never linked: only the module is
// emitted.

import Foundation

// MARK: - Opaque storage with the real types' sizes

public struct SGInterfaceOpaque9 { public var storage: (UInt64, UInt8) }
public struct SGInterfaceOpaque16 { public var storage: (UInt64, UInt64) }
public struct SGInterfaceOpaque17 { public var storage: (UInt64, UInt64, UInt8) }
public struct SGInterfaceOpaque34 { public var storage: (UInt64, UInt64, UInt64, UInt64, UInt16) }
public struct SGInterfaceOpaque152 { public var storage: (UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64) }
// A spare byte at the end gives the enum the extra inhabitants the real Analysis has, so an
// Optional<Analysis> is 312 bytes, the size the real framework reports, instead of 313.
public enum SGInterfaceSpare: UInt8 { case a, b }
public struct SGInterfaceOpaque312 { public var storage: (UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt32, UInt16, UInt8); public var spare: SGInterfaceSpare }
public struct SGInterfaceOpaque362 { public var storage: (UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt16) }
public struct SGInterfaceOpaque472 { public var storage: (UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt64, UInt32, UInt16, UInt8); public var spare: SGInterfaceSpare }

// MARK: - Transition

public struct Transition: Encodable {
    public var storage: SGInterfaceOpaque472
    public func encode(to encoder: Encoder) throws { fatalError("Interface27 is a declaration only") }
}

// MARK: - TransitionPlanner

public struct TransitionPlanner {
    public struct Song {
        public var storage: SGInterfaceOpaque362
        public init(id: Song.ID, duration: Double?, analysis: Song.Analysis?, context: Song.Context?) throws {
            fatalError("Interface27 is a declaration only")
        }

        public struct ID {
            public var rawValue: String
            public init(_ rawValue: String) { self.rawValue = rawValue }
            public init(rawValue: String) { self.rawValue = rawValue }
        }

        // 312 bytes: the real Analysis is an enum of that size. Its cases are Apple's and the
        // bridge never reads them; only the size matters for the value the framework fills in.
        public enum Analysis {
            case value(SGInterfaceOpaque312)
        }

        public struct Context {
            public var previousPlaybackEndState: Transition.SongPlaybackState?
        }
    }

    public struct Criteria {
        public var storage: SGInterfaceOpaque34
        public static var `default`: Criteria { fatalError("Interface27 is a declaration only") }
    }

    public struct Configuration {
        public var storage: SGInterfaceOpaque9
        public static var `default`: Configuration { fatalError("Interface27 is a declaration only") }
    }

    public enum FailureReason: Error {
        case reason(SGInterfaceOpaque17)
    }

    public var storage: SGInterfaceOpaque152
    public init(configuration: Configuration) throws { fatalError("Interface27 is a declaration only") }
    public func transition(from: Song, to: Song, criteria: Criteria) throws -> Result<Transition, FailureReason> {
        fatalError("Interface27 is a declaration only")
    }
}

extension Transition {
    public struct SongPlaybackState {
        public var storage: SGInterfaceOpaque16
    }
}
