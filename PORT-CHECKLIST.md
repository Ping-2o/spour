# Chroma 1.3.0 → Spour port checklist

`[x]` done · `[~]` in progress · `[ ]` todo

## Foundation
- [x] Target Spotify 9.2.8 (baseline 9.1.84 kept in `ipa/baseline/`)
- [x] Flag table regenerated from 9.2.8 (2514 flags)
- [x] `MusicHapticsSupported` + weak-load assertion in pipeline
- [x] Hooks repaired for 9.2.8 (14 dead, 9 unguarded, headers)
- [x] Supported-version gate and the launch warning set to 9.2.8 (was 9.1.78)
- [x] Every hooked Spotify class exists in the 9.2.8 app (main binary or SpotifyShared.framework)
- [~] Sing source look-ahead: `SGAudioSourceQueue` is verified against 9.1.78 only, so read-ahead stays off on 9.2.8 (the Chroma 1.3.0 reference carries the same 9.1.78 ABI; a 9.2.8 port needs the queue layout re-derived from the binary)
- [x] Links appex
- [x] Live Activity appex (21 fields, 10 intents, Dynamic Island, 3 controls)
- [ ] AppGroups / alternate icons parity on device

## Settings
- [x] Settings shell (InfoChoice/Popover, pinned preview, restart pill, overflow cell, tiles, palette token, link footer, neutral slider, flag cell)

## Player
- [x] UpNext/Queue, volume slider, speed/pitch panel
- [x] Player change card/stage/ticker/swipe, wide stage (host hook added)
- [x] Mini player, drag open
- [~] Mixer (vocals + instrumental; more stems need a separator)

## Lyrics
- [x] KuGou provider
- [x] QQ Music provider
- [x] ML alignment + romanizer (model not shipped; loader + download hook)
- [x] Lyrics renderer/typesetter (Metal renderer, textures, program)
- [~] Lyrics shaders (view + default MSL stand-in; real shader files not in the binary)
- [x] Adjust page, sources sheet

## Audio
- [x] AutoMix spec
- [x] AutoMix (9/9 classes, satellites, planner, key writer, crossfade, settings; ESP context write needs a device)
- [x] Ambient sounds (31/32 classes)
- [x] DSP presets, headphones list

## Pages
- [x] Home hero/previews/Friday (hero geometry is an inferred defaults table)
- [x] Search completion/lens/recents
- [x] Library cells + local files
- [x] Album (some keys stored only, not drawn yet)
- [~] Artist (liked row + About done; header/shelves/preview deferred)
- [x] Playlist (some classes compiled but not placed)
- [x] Podcast (some parts implemented but not placed)
- [~] Tab bar editor + mini player + inline player (core done; canvas, shaders, islands, swipe pending)

## System
- [x] Lock styles engine (JSCore sandbox; bundled fallback handles a CSS subset)
- [x] Haptics scene, head gestures (Metal scene → Core Animation layers; classifier approximated)

## Standalone
- [x] Stats / Recap (pages use SGModPage rows, not Chroma's custom cells)
- [x] Games (no Plus gate; preview audio; redesign-only entry)
- [x] Song recognition (Shazam fingerprint/JSON approximated, needs device)
- [x] Web player (JS bundle not in the binary; documented contract + fallback page)
- [~] Visualizer / shaders (engine, warp/wave done; bar shader not wired; Workshop needs chroma.pw)
- [x] Hub / social / news (bundled local content; navbar wiring pending; no backend)
- [x] Updater / signing / bug report (server endpoints replaced by a hook; signing/install paths need a device)
- [x] Fonts + accent + palette
- [x] Covers / logos / looks / themes (local pipeline; chroma.pw service replaced by a hook)
- [x] Languages (14 languages listed; no translated text ships in the binary, so non-English is 0% until a pack exists)
- [x] Shortcuts / App Intents / keyboard
- [x] Compatibility checks (Duo postponed)
