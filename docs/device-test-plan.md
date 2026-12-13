# Spour device test plan

What only an iPhone can prove, per feature area, after the Chroma → spour port.
Sources: the port reports (01–60) in the re/ dump. Keep this open while testing.

Legend: ☐ to check · 🔒 device-only · ⚠ known incomplete or blocked (don't chase)

## Prerequisites

- Spotify **9.2.8** (the decrypted IPA is already in `ipa/`).
- A signing profile that covers `com.spotify.client`, `com.spotify.client.liveactivity`,
  `com.spotify.client.links` (wildcard or per-extension) and grants at least one **app group**.
- iOS: **16.1+** native look · **26+** redesign (Liquid Glass) · **17+** Live Activity ·
  **26** for the AutoMix satellites (they weak-link SonicKit).
- Install with `make install`; keep `make log` open and filter `[spotifyglass]`.
- Every switch is read at launch: **restart Spotify** after a settings change.
- The tree currently builds clean (QA sweep 2: PASS, 0 errors, 0 compiler warnings). If
  `make install` fails on your checkout, fix the build before installing.
- Run each area in its look: **N** = native, **R** = redesign, **B** = both.

---

## 1. Foundation / packaging (B)

**Open:** launch the app, then Home screen widget, lock screen / Dynamic Island, Safari links,
alternate icon picker, Local Network prompt.

**Expect:** app launches with the tweak loaded in both looks; widget shows real Spotify data;
Live Activity appears and updates frequently; `open.spotify.com` / `spotify.app.link` open the app;
icons switch; the three Bonjour prompts appear.

- ☐ App launches on 9.2.8 (N: iOS 16.1+, R: iOS 26) 🔒
- ☐ Widget resolves the same app group as the app 🔒
- ☐ Live Activity pairs, shows on lock screen and Dynamic Island, Frequent Updates refresh 🔒
- ☐ Safari lists "Open in Spour" under Settings → Safari → Extensions (turn it on first) 🔒
- ☐ Alternate icons appear and apply (9.2.8 picker shape unverified) 🔒
- ☐ `MusicHapticsSupported` actually produces haptics 🔒
- ☐ Local Network permission works with `_spotify-ln-check`, `_spotify-connect`, `_googlecast` 🔒
- ☐ AutoMix satellites load on iOS 26 (`loaded ... over ...` in the log) 🔒

**Known incomplete:** none; this is all static packaging proof until installed.

## 2. Settings shell (B)

**Open:** Mod Settings → ⓘ beside Redesigned UI; any slider row; any row with a symbol; GitHub footer.

**Expect:** swatch popover with look choice and a restart pill (dead ~2.5 s, then restarts Spotify);
a neutral-point tick and a snap haptic on sliders; no clipped switch; footer opens the repo.

- ☐ ⓘ stays a small popover on iPhone, not a sheet 🔒
- ☐ Restart pill dead for ~2.5 s, then the button restarts Spotify
- ☐ Slider tick and snap haptic

**Known incomplete:** ⚠ The all-flags page and tile strip are not wired; the preview, card sheet and
width probe are ported but not placed in a page; no store page; onboarding tour unchanged (and
still works).

## 3. Player (R)

**Open:** redesigned player; then the now-playing bar / mini player; then Adjust player
(Mod Settings → Player → Now playing → Adjust player).

**Expect:** Up Next page with rows, bar, toast and sheet detents; volume moves the device; speed
popover at 320 pt; sleep timer pauses at zero; mini player capsule sits on the bar and drags open;
sideways swipe on the capsule skips; cover thumbnail: tap = lyrics stage, hold = mixer, double tap =
disc viewer; mix stage cross-fades the artwork; stage pull-down springs back; LED meters go dark on
pause; the landscape scrubber seeks; a tap on the progress slider seeks.

- ☐ Up Next geometry and that the tap cancels Spotify's own queue control 🔒
- ☐ Volume slider actually moves the device volume (offscreen `MPVolumeView`) 🔒
- ☐ Drag-open thresholds (60 / 500 pt/s), swipe-to-skip against the bar's gestures 🔒
- ☐ Stage thumb, mixer faders, mute/solo/reset against Sing's real level 🔒
- ☐ Marquee speed and restart on track change; like probe (may have no command)
- ☐ Up Next mask fade at both scroll ends, cost while scrolling
- ☐ **Disc viewer** (double tap the cover thumbnail): open/close, pull-down threshold, pinch limits,
  disc size and spin; the double tap must beat the single tap that opens the stage 🔒
- ☐ **Mix stage**: 0.45 s length and shrink/dim curve, stage sits on the bar artwork at every width,
  rapid track changes do not stack stages (key `spotifyglass.redesign.player.mixStage`, on by
  default; Reduce Motion skips it) 🔒
- ☐ **Behind the artwork** (Adjust player row): sheet detent and layout, mode card height, switches
  read back after restart. The shader link only shows its value 🔒
- ☐ **Track info** (Adjust player row): page-sheet detent and insets, hero artwork matches the
  playing track, map playhead moves and seek lands where the finger lifts, which metadata fields
  9.2.8 sends (BPM, key, Camelot, popularity, plays, ISRC, release date), hold on the title
  (Copy song link / Copy ISRC / Share), closing returns to Adjust 🔒
- ☐ **Landscape scrubber** (foot of the wide stage): hit area and fill against Spotify's real
  position, drag seeks, VoiceOver adjustable 🔒
- ☐ **Seek tap** on the duration slider: log `seek tap: attached to …`; a tap seeks without
  cancelling the slider's own tracking 🔒

**Known incomplete:** ⚠ Animated cover/clip family blocked (no clip source); `SGRDiscMetal` has no
Chroma shader, so the record is flat spinning artwork; the like probe is best-effort;
`SGRPlayerMixWatcher` is ported but not registered.

## 4. Lyrics (R)

**Open:** player → lyrics page; adjust sheet (size, spacing, blur, offset ±0.5 s, presets); Shader
section → "Lyrics shaders" and "Shader parameters"; alignment: push `parts.json` + `model/` to
`Documents/lyrics-align`.

**Expect:** sliders resize/re-space/re-blur without a hitch; offset shifts the sweep and survives a
track change and relaunch; sheet detents at small heights; long lines wrap with translation and
backing vocals; shader lyrics draw; the shader store lists the default first and then every folder
in `Documents/LyricsShaders` with a `manifest.json`; picking a shader and moving its parameters
rebuilds the pipelines; long-pressing the preview lights the whole song; model installed →
`SGAlignModelInstalled` YES and five parts load; romanization (kana→romaji/Hangul, pinyin→Hangul,
Hangul→romaji) sits over the right words.

- ☐ The default MSL compiles on the phone and pipelines build 🔒
- ☐ Atlas glyph bleeding at 2x/3x, baseline alignment, sweep softness 🔒
- ☐ Preview redraws on every slider move without dropped frames 🔒
- ☐ An installed shader's Metal source compiles on device; changing it drops the old pipelines 🔒
- ☐ Parameter values (including a `#RRGGBB` colour) persist under
  `spotifyglass.redesign.lyricsShaderParams` across a relaunch 🔒
- ☐ A missing or unknown shader falls back to the default
- ☐ Chained model shapes line up and `out`/`seconds` land where the follower expects 🔒
- ☐ Download against a real host, resume, Wi-Fi-only start 🔒

**Known incomplete:** ⚠ The shader store is local only (no remote Workshop/downloads); the
alignment model is not shipped; furigana row and credit tap are not shown yet.

## 5. Sing

**Open:** Mod Settings → Sing; the spatial voice page (on switch, Distance, Instruments width,
Room, Back in front, After) and its preview card; the mixer widgets where hosted; the demo capsule.

**Expect:** rows and inferred defaults (1.5 m, room 0.2, width 1.0, back on, 2.0 s) read back; the
preview card is a still (head, voice, instrument spread), not the Metal scene; the demo capsule drags
between quarter-step detents with haptics and is VoiceOver-adjustable.

- ☐ Touch drag, double tap, VoiceOver adjustable on the hosted mixer widgets 🔒
- ☐ Spatial voice rows, defaults and the still preview card on a phone 🔒

**Blocked:** ⚠ `SGRStemMixerView` (no per-stem levels), `SGRSingModelPanel` (only one model),
`SGRSingDemoPlayer` (no separate stem buffers), `SGRSingDemoFluid` (no `SGRWarpView`),
`SGRSingDemo` (depends on both + `SGPinnedContent`), `SGRSpatialVoiceScene`/`Stage`/`Renderer`/
`Ticker` (Metal scene + head tracking). Don't chase these.

## 6. AutoMix (R)

**Open:** Mod Settings → AutoMix; play a track; crossfade; preview/info panels.

**Expect:** the right satellite loads, a plan is produced, the transition is written, and the
crossfade follows the setting.

- ☐ Which framework exists on iOS 26 and which satellite the loader picks (watch the log) 🔒
- ☐ `SGAutoMixPlannerMissing()` returns NULL on both systems 🔒
- ☐ `SPTPlayerTrack.metadata` really carries `audio.beats_hash`, `bpm`, `item.speed`, `duration` 🔒
- ☐ A duration-only analysis is accepted by Apple's decoder (not a `FailureReason`) 🔒
- ☐ `Result` size/tag placement, real plan JSON fields, ESP context writer payload 🔒
- ☐ Interface27 layout gate on iOS 26/27 device sizes 🔒
- ☐ **Preview** row: card, clip, lens, gradient light/shade, rim mask, out/in curves and beat marks
  draw; title/subtitle follow the stored length and style 🔒
- ☐ **Transition info** row: label, the one-second timer starts in the window and stops when it
  leaves, player dot, planner status, playing/next pair, crossfade value and "plan kept" 🔒
- ☐ `SGAutoMixCrossfade` `judge:` sees a stable `audioCrossfadeTime` and re-applies at most 3 times 🔒

**Known incomplete:** ⚠ `SGAMXDeferredLifetime` has no producer; preview/info open in settings
sheets, not over the player.

## 7. Ambient

**Open:** Mod Settings → Ambient sounds → Open mixer; play scenes, mix 9 slots, sleep timer, plate.

**Expect:** mixer sheet with scene list, "My mix", sleep timer choices; audio layers over Spotify;
visual plate follows the mix.

- ☐ Audio graph (mixer, limiter, environment) sounds right against Spotify playback 🔒
- ☐ The inline Metal shader compiles and the plate renders 🔒
- ☐ Catalog downloads from `spoti.pw/Ambient/catalog.json`, SHA-256 check passes 🔒
- ☐ Sheet geometry and feel (no recorded ambient trees) 🔒
- ☐ Keys/decryption with `keys.json` on device

**Known incomplete:** ⚠ Player menu and Home card injection are not ported; `SGAmbientSceneEntry`
omitted; paywall always unlocked (`unlocked` is always YES); the visual is a reconstruction, not
Chroma's shaders.

## 8. DSP / audio effects (B)

**Open:** Mod Settings → Audio effects; play audio; drag Balance; pick presets; drop AutoEq
GraphicEQ files into `Documents/spoti.pw/Audio effects/Headphones`; assign per output.

**Expect:** balance moves the image with no level jump at the ends; preset tiles draw in light/dark
and large text; headphone list searches and selecting one turns Graphic EQ on; save/rename/update/
delete works and a preset applies its values and files.

- ☐ Balance is new audio code: no jump at the ends 🔒
- ☐ Tile curve rendering at large text sizes 🔒
- ☐ **Per-output**: plug/unplug headphones or AirPods with a preset assigned; it applies, the
  previous effects come back when the output leaves, and it re-applies when assigned to the output
  already playing 🔒
- ☐ **Script** row opens the Liveprog file as read-only text; an edited file shows the intact-check
  error when a hash is known 🔒
- ☐ The preset screen header draws the curve and lights only for the matching preset 🔒

**Known incomplete:** ⚠ Community publish/likes are local flags only (no chroma.pw upload or
download); headphone corrections are local AutoEq files.

## 9. Local files / library (R)

**Open:** Your Library → long-press `+` → Local files; then choose files/folders, search, sort,
play, swipe/long-press a song (Edit Info / Play / Delete), rename/delete a folder, import Spotify data.

**Expect:** the context menu appears (yours, Spotify's, or both), `SGRLPage` lists folders, albums,
artists and songs, search and sort work, a song row plays, a folder/album/artist row pushes, the
info editor saves tags and cover, and a large first scan finishes.

- ☐ Files app shows `On My iPhone › Spotify` (depends on Spotify's Info.plist keys) 🔒
- ☐ Document pickers (file, folder, zip, Spotify data) and security-scoped access 🔒
- ☐ `spotify:local:` playback through Spotify (local-files flag may be needed) 🔒
- ☐ Library list, search, sort (`spotifyglass.localfiles.sort`), play, folder rename/delete 🔒
- ☐ Info editor: title/artist/album/genre/year/track, cover pick, writes to a real MP3/M4A 🔒
- ☐ Artwork decode and thumbnail cache 🔒
- ☐ MP4 writing only when `moov` is before `mdat`; a `moov`-after file answers "layout can't be changed" ⚠
- ☐ First scan of a large library: page rebuild runs on the main thread at the end

**Known incomplete:** ⚠ `SGLocalListedTrack` not ported (`SGLocalSong.listed` is never set), so
Spotify may not list imported files; `SGRLReview`, `SGRLMoveSheet` and the suggest/tile cells are
not built, so `reviewSong:` opens the tag editor and match review is a no-op; the MP4 writer loads
the whole file in memory.

## 10. Stats / recap (R)

**Open:** Mod Settings → Listening stats; import `my_spotify_data.zip` and an unzipped folder; play
a track; open a chart; export and re-import; play a recap; Share.

**Expect:** tally alert, correct counts, second import adds nothing; a played track appears and
grows; period stepper and unit labels work; chart numbers match history; export opens in Files;
recap tap/hold/pull-down, clock and columns cards, poster share.

- ☐ SQLite on device: WAL files under `Documents/spoti.pw/Stats/`, v1 migration, import while a page reads 🔒
- ☐ Folder picker with `asCopy:NO` (security-scoped) 🔒
- ☐ A zip over 4 GB is reported as damaged (Zip64 unsupported) ⚠
- ☐ Cover fetch fills `Caches/spotifyglass-stats/covers` and `spotifyglass.stats.lastCover`
- ☐ The parity cells (hero, facts, controls, clock, streaks, shelves, chart bars/rank, month strip)
  lay out and read correctly on iPhone and iPad 🔒

## 11. Games (R)

**Open:** a playlist → ⋯ → Games; play each game.

**Expect:** Games row appears only for playlists; the sheet presents after the menu closes; games
open with two or more songs; covers and years come through; Pairs records moves as the best score.

- ☐ Which model selector holds the playlist track list 🔒
- ☐ Preview playback where a track has no preview URL (games stay playable, text only) 🔒
- ☐ Lyrics arrive for the lyric game; listen rounds work 🔒
- ☐ Pairs records moves as the best score (the one lower-is-better game)

**Known incomplete:** none; the Games area is at 100% parity and all 33 classes are present.

## 12. Song recognition (B)

**Open:** the recognition page; grant the microphone; sing/hum; save a find; hand off to Spotify.

**Expect:** permission prompt, record session against Spotify's audio session, orb animates, lyrics
drift, recording saves and plays back, the Spotify URI/search opens.

- ☐ Mic permission and the shared audio session 🔒
- ☐ Shazam accepts the ShazamKit signature and the parser fields match its JSON 🔒
- ☐ Recording file format/size from the mic, retention, playback 🔒
- ☐ Sync heuristics with real music; orb feel 🔒

**Known incomplete:** ⚠ Previous Finds is still an action sheet, not a history list page.

## 13. Home (B)

**Open:** Home; scroll Friday shelves, podcasts, shortcuts, the Top picks hero.

**Expect:** Friday shelves collapse only on Friday; podcasts/audiobooks hide; glass shortcuts sit
above the tile fill; the hero card shows picks, mirrors the cover, and taps through to the shelf cell.

- ☐ Friday detection (it matches the English heading "Friday") 🔒
- ☐ `hidePodcasts` class markers and `podcastNames` against a real feed 🔒
- ☐ Hero placement, section key (`redesign home: Top picks hero over the %@ shelf`), refresh cost 🔒
- ☐ Hero constants, mirror, palette tint readability, tap-through, preview height on small/large phones 🔒
- ☐ Ambient card only when `spotifyglass.ambient.homeCard` is on

**Known incomplete:** ⚠ Hero/picks/preview/ambient card were unported at the Home slice; the hero
is ported later but placement is unproven. Non-English Spotify headings hide sections.

## 14. Search (R)

**Open:** Search; type; filter chips; clear recents; suggestions.

**Expect:** ambient sits behind the content with no gap; top-result artwork; the filter lens lands
on the chips and tapping one changes the filter; clear bar item does not fight Spotify's; suggestion
chips and completion do not block typing.

- ☐ Top-result heuristic (first image ≥ 56×56 in the top 70%) may need an identifier 🔒
- ☐ `FilterChipView` is the real chip row and `TouchUpInside` changes the filter 🔒
- ☐ Suggestion insets and completion overlay 🔒

**Known incomplete:** ⚠ `SGRTopCard`, `SGRSearchPreviewCard`, `SGRSearchTakenOut` compile but are
not placed in the results page.

## 15. Playlist (R)

**Open:** a playlist; toggle header style, full cover, glass controls, accent play, pull to find,
hide recommended, curation pills; iPad.

**Expect:** header/hero choices look right; accent Play has contrast on a light cover; pull-to-find
focuses the field; recommended section hides completely; pills row has the right height.

- ☐ `hideRecommended` heuristic may need an identifier once a tree is recorded 🔒
- ☐ `pullToFind` first responder while the toolbar is faded out 🔒
- ☐ Pills real height and whether Sort/Mix stay on the ⋯ sheet 🔒
- ☐ iPad widths (`SGRPlaylistPlace`) 🔒

**Known incomplete:** ⚠ `SGRLikedBackdrop`, `SGRPlaylistPreviewCard`, `SGRChapter`/`SGRChapterPill`
and `SGRPlaylistWidthProbe` are not placed anywhere yet.

## 16. Album (R)

**Open:** an album with editors' notes, and one with concerts/merch; toggle full cover, header style,
glass controls, under-track switches; tap the CD; add an own cover.

**Expect:** title/artist/Play stay above the notes; CD sits beside the cover, slides out, spins; the
inset hero dissolves into the field without a seam; the five sections follow their switches.

- ☐ CD frame, slide-out and spin (frame is a guess from member names) 🔒
- ☐ `albumNote()` finds Spotify's description label and the header shrink is correct 🔒
- ☐ Track-number heuristic on a row whose title starts with a number 🔒
- ☐ Photo/file picker and crop editor for an own cover 🔒
- ☐ `SGRCoverClipView` playback pauses in the background and does not keep the screen awake 🔒

**Known incomplete:** ⚠ `discTilt`, `discFallback`, `headerStyle`, `glassControls`, `artistPicture`,
`logos`, `logoSources`, `coverSources`, `looks`, `playCounts` are stored but not drawn yet.

## 17. Artist (R)

**Open:** Mod Settings → Artists (flip each switch); an artist page; tap the artist photo; open
Liked Songs; play.

**Expect:** the artist card follows each switch; the liked row carries heart/count/covers/chevron;
the About card ⓘ reads the biography; tab strip, videos, pick, countdown follow switches; monthly
listeners line disappears from the header; release carousel becomes year rows with "Releases in
rows"; the artist photo drifts; Play takes the accent.

- ☐ The release carousel assumption (if rows don't appear, leave the switch off) 🔒
- ☐ Artist photo drift and the About sheet 🔒
- ☐ Accent Play contrast on the artist field 🔒

**Known incomplete:** ⚠ Artist is at 63% parity in audit 60 (10 names open) and several switches
are unproven.

## 18. Podcast (R)

**Open:** a show and an episode; toggle tabs off, full cover, glass controls, episode pictures,
description lines, played.

**Expect:** the header hides the right sections; one-page mode shares the hidden row; the episode
row overlay picks the right labels and covers the row text; played threshold dims.

- ☐ That the page URI carries `:show:`/`:episode:` (everything gates on this) 🔒
- ☐ Which section each heading-text hide catches (three ancestors may be wrong) 🔒
- ☐ Full-cover and glass-controls layout; glass panes land under the right controls 🔒

**Known incomplete:** ⚠ `SGRPodcastStageContent`, `SGRPodcastPill`, `SGRPodcastSettingsPreview`,
`SGRPodcastKeeper`, `SGRPodcastSortAnchor`/`Ask`, `SGRPodcastSpeedWatcher`, `SGRTranscriptLine` are
not placed; the three player keys have no player hook.

## 19. Tab bar (B)

**Open:** Mod Settings → Navbar (editor, fade sliders, labels, icon grids, Add a tab); the live bar;
a bar shader from Visualizer settings; two islands; swipe; blur; Search.

**Expect:** editor rows, ⋯ menu, catalog and icon search, add tab; fade amount/height behave and
turning fade off keeps the bar's room; stock tabs switch between Encore glyphs and SF Symbols; a
compact custom tab loses its title; renamed stock tab survives relaunch; preview header updates.

- ☐ Glass, capsule, islands and shader layers around the bar 🔒
- ☐ Sideways swipe steps tabs; hold opens Mod Settings; bar room matches the now-playing bar 🔒
- ☐ Blur slider ramp (0 = no blur); Search brings its field up with Open with Keyboard 🔒
- ☐ Taps reach the right Spotify tab; layout writes back from Done
- ☐ Preview header shows the saved tabs, the mini player card and the fade, and updates as entries
  are toggled or saved 🔒
- ☐ Native Navbar page: tab → name/icon/shown/link; Add a tab → a preset or any link; icon picker 🔒
- ☐ A shader picked in Visualizer settings: the three layers sit behind, in and over the bar and
  islands, and follow a tab change 🔒

**Known incomplete:** ⚠ The custom bar (`SGRCustomBar`/`SGRInlineTabs`) is experimental; its shader
fill only runs when a bar shader is on. `SGRCapsuleView` waits for the capsule mini player,
`SGRBarShaderStore` is covered by the Visualizer's store, and `SGRBarDebugHost` has no protocol.

## 20. Visualizer (R)

**Open:** Mod Settings → Visualizer; pick a shader; touch/drag/pinch; tilt; a clip; the waveform and
mark; the bar shader.

**Expect:** shader draws at the right size and rate; touches map to slots; tilt/gyro move the view;
the clip plays; picker and parameter rows update live; the mark tilts with a tap ripple.

- ☐ Shader compiles and pipelines build on the phone; frame rate cap on 120 Hz 🔒
- ☐ CoreMotion tilt/gyro (neutral path on a Mac) 🔒
- ☐ `SGVisualizerClip` pixel format, Metal cache, frame handover 🔒
- ☐ Bar shader placement once Navbar places its three layers 🔒
- ☐ **Shader store**: favourites, recent, collections, search and filtering in the picker,
  favourite/collection editing and the context menu; the Workshop row reads "Needs chroma.pw" and
  does nothing when tapped 🔒
- ☐ **Parameter controls**: switch, colour well, menu and slider read and write the shader's stored
  values; the debug HUD's pause/close and the debug stage work 🔒

**Known incomplete:** ⚠ HDR headroom is 1 and `useExtendedRange:lit:` is not implemented, so nothing
goes above white; the Workshop download/browse path has no server hook (no chroma.pw backend).

## 21. Lock styles

**Open:** Mod Settings → Lock styles / Workshop; pick a style; star it; switch widget mode; play a
song (iOS 26 animated artwork).

**Expect:** style renders on the lock screen and in the widget; star and mode switch hand off through
the app group; animated artwork on iOS 26.

- ☐ Rendering a given style against the real engine (fallback is a subset) 🔒
- ☐ Widget process, star button, mode switch, app-group handoff 🔒
- ☐ Animated artwork / `MPNowPlayingInfoCenter` on iOS 26 🔒
- ☐ Painter fidelity and cost on a heavy style; long list performance on an old phone 🔒

**Known incomplete:** ⚠ Fallback engine covers only a subset; conic gradients become radial,
`composite:onto:`/`backdrop:from:into:` fall back to the cover, only Gaussian blur is implemented.
Full styles need the Workshop's `engine.js` saved under `spotifyglass.lockstyle.engine.js`.

## 22. Haptics / head gestures

**Open:** Mod Settings → Player → Vibrations preview; Gestures; Teach your gestures; nod and shake;
hold the artwork.

**Expect:** rings/glow/idle dots render; the preview is a sheet from its row; taps and rumble work
in the background; the latency offset lands taps on the drums; the chime is audible.

- ☐ Core Animation renderer look (Chroma used Metal) 🔒
- ☐ CoreMotion: `NSMotionUsageDescription` prompt, AirPods head tracking, nod/shake thresholds 🔒
- ☐ Hold recognizer does not steal the cover's scroll/drag 🔒
- ☐ Chime audibility (silent switch, volume) and background latency 🔒

**Known incomplete:** ⚠ Chroma's classifier thresholds are not recoverable; the preview cannot be
pinned in a section (`SGModRow` has no slot), so it opens as a sheet.

## 23. Shortcuts

**Open:** a hardware keyboard; the Shortcuts app; the iPad command bar → Keyboard menu.

**Expect:** next/previous/play-pause, volume, Home/Search/Library, find, close all act; the seven App
Shortcuts appear and answer their phrases; the tile has colour.

- ☐ `UIApplication.keyCommands` reach the responder chain and every action works 🔒
- ☐ `spotify:now-playing:lyrics` and `spotify:now-playing` route 🔒
- ☐ Siri phrases and the Keyboard menu on iPad 🔒

**Known incomplete:** ⚠ Two URI shapes are guesses (lyrics falls back to now-playing).

## 24. Covers / looks / logos / themes (R)

**Open:** Mod Settings → Covers & looks; pick a photo/video and crop; the mosaic and look strip;
drag/resize the logo; save/heart a look; the theme strip; effect search.

**Expect:** picker and crop work; mosaic animates within budget; logo drag/size; look saves, lists and
hearts; theme strip taps to pick and the preview card follows; rows read back after relaunch.

- ☐ Photo/video permissions, `UIImagePickerController`, the generated still from a video frame 🔒
- ☐ Mosaic animation and the look strip's `CADisplayLink` budget 🔒
- ☐ Disk cache pruning across launches, async thumbnails, cancelling a load as a cell scrolls 🔒
- ☐ Reading/writing themes through `NSUserDefaults`

**Known incomplete:** none flagged; late-arriving tiles are expected.

## 25. Languages

**Open:** Mod Settings → App language.

**Expect:** Automatic, English, 13 languages with their share; picking one offers a restart; the
page reloads when the language changes.

- ☐ Restart offer and the `spotifyglass.language.changed.notification` handoff 🔒
- ☐ Automatic resolves to the iPhone's language

**Known incomplete:** ⚠ Only English text exists in the binary. All 13 other languages show 0% and
fall back to English. "Help translate" opens `chroma.pw/translate`. A pack added under its code in
`SGTables()` would fill a language.

## 26. Updater / bug report

**Open:** Mod Settings → Updates; About; bug report; screen recording; install an update.

**Expect:** version and release rows; the pass card; a recording pill over ReplayKit; a bug report
with logs, screenshots and crash payloads; an update installs through the loopback `itms-services`
flow.

- ☐ Writing the CMS signature with the device keychain key 🔒
- ☐ Installing the signed IPA through the loopback server 🔒
- ☐ ReplayKit recording, MetricKit crash payloads, screenshot/layout capture of the live tree 🔒
- ☐ Pass card Metal pipeline and pose encoding (shader resource missing) ⚠

**Known incomplete:** ⚠ The patcher engine JavaScript is a separate build resource; nothing talks
to `chroma.pw` until an `SGUpdateService` handler is installed.

## 27. Web player (R)

**Open:** Mod Settings → Player → Web Player; turn it on; open the link/QR sheet and scan it with a
computer browser; then put a real page bundle in `Documents/spoti.pw/WebPlayer`.

**Expect:** the built-in page shows the current track without a bundle; with a bundle present it
loads `index.html`, `engine.js` and `player.css` from that folder; access/control choices gate what
the page sees and may send; layout, lyrics size, up next, background, shuffle and shuffle-from rows
read back; the preview turns and the link card refreshes.

- ☐ WKWebView in Spotify's process: the `chroma-engine` scheme, autoplay, and the page's visibility
  while Spotify is backgrounded 🔒
- ☐ The live stream (`chroma.pw/api/app/live/stream`, `X-Chroma-Live`, sealed envelope) against the
  real server and a real link 🔒
- ☐ The production `engine.js` accepts this contract (message names and envelope shapes) 🔒
- ☐ QR scan of the generated code (Core Image) and the sheet's brightness restore 🔒
- ☐ Player commands from the page against the real `SPTPlayer`, with the access/control gates 🔒
- ☐ The preview's exact look (fluid shapes, sweep) and the page at each layout 🔒

**Known incomplete:** ⚠ The binary has no page bundle, so the built-in page is the only guaranteed
one; the live-stream handshake and the preview look are reconstructed, not recovered.

## 28. Compatibility

**Open:** launch with EeveeSpotify injected; from LiveContainer; on an unsupported Spotify version.

**Expect:** one launch warning per cause, then the `Warned` value on the Updates page rows.

- ☐ Detection and the three `spotifyglass.*.warned` keys (clear them and relaunch to see the alerts) 🔒
- ☐ Watch `make log` for dead hooks: 64 hooked selectors belong to classes missing from 9.2.8 and
  87 are inherited from external superclasses; seven Spotify classes are missing 🔒

**Known incomplete:** ⚠ Duo was not built or tested; it is postponed.
