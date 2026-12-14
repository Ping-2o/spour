# AutoMix harness (macOS)

Runs the AutoMix satellite (`extension/AutoMix/`) on the host instead of on a phone.

The tweak dlopens `SpotifyGlassAutoMix.dylib`, checks `SGAutoMixPlannerMissing`, and calls
`SGAutoMixPlan` to turn two per-song analysis JSONs into SonicKit's Transition JSON. This harness does
the same on this Mac, where `_SonicKit_MusicKit` is a private framework of the host too, so the
planner can be exercised without a device.

## Build and run

```sh
./harness/automix/build.sh
./harness/automix/build/automix-harness \
    harness/automix/build/SpotifyGlassAutoMix.dylib \
    harness/automix/build/SpotifyGlassAutoMix-missing.dylib
```

Exit status is 0 when every case passes. `build/out/<case>.json` keeps the exact Transition JSON of
each successful plan.

Requirements: Xcode's macOS SDK and `swiftc` (Swift 6.4 here), macOS 26 or later (SonicKit ships in
the host's dyld shared cache).

## What build.sh does

It is the macOS twin of `scripts/build-automix-extension.sh`, with the same weak-link logic:

1. `Interface27.swift` is compiled to a `.swiftmodule` named `_SonicKit_MusicKit_Packages`. The host
   framework publishes no Swift module on disk, so the satellite's declaration of the private types
   is the module it compiles against, exactly as on iOS.
2. `SGAutoMixLayout.swift` + `SGAutoMixPlan.swift` are compiled to an object twice: first with an
   empty weak-symbol list, to read the SonicKit symbols the object actually references (`nm -u`),
   then with the generated `SGAMXWeakSymbols` array holding them.
3. A generated `.tbd` naming only those symbols stands in for the framework, and the dylib is linked
   with `-weak_framework _SonicKit_MusicKit`. Nothing is resolved at build time.
4. A second dylib, `SpotifyGlassAutoMix-missing.dylib`, is built with one extra symbol in the weak
   list that the system cannot have, so `SGAutoMixPlannerMissing` has something to report.
5. `main.swift` is the driver: it dlopens both dylibs, resolves the two C entry points with `dlsym`
   (as the tweak does) and runs the cases.

The full layout check is compiled in (`-D SGAUTOMIX_FULL`), so `SGAutoMixPlan` refused to plan if
the host SonicKit's type layouts differed from `Interface27.swift`. It planned, so they matched on
macOS 27.

## Cases

| Case | Expectation |
|---|---|
| missing-symbol check, all present | `SGAutoMixPlannerMissing` returns NULL |
| missing-symbol check, one absent | returns the absent symbol's name |
| plan 180s → 200s | a Transition |
| plan near durations 200s → 201s | a Transition |
| identical songs 180s → 180s | a Transition |
| analysis fields ignored | the same Transition as 180s → 200s |
| zero duration | NULL, `songDurationInvalid` |
| malformed JSON (from / to) | NULL, `songDurationInvalid` |
| missing duration | NULL, `songDurationInvalid` |
| NULL from JSON | NULL, `no planner` |

The bridge only hands the planner each song's duration (`analysis` and `context` are nil), so the
extra analysis fields in the "ignored" case cannot change the plan; the case proves it.

## Notes

- Encoded key order follows Swift's per-process dictionary seed, so two runs of the same plan can
  differ byte-wise. The driver compares parsed JSON, never raw strings.
- The Transition's `audioGraph.dspGraph._0` is one long DSP graph string; the driver prints every
  leaf but clips long strings, and the exact JSON stays in `build/out/`.
- Harness only: nothing here modifies `extension/AutoMix/` or `tweak/`.
