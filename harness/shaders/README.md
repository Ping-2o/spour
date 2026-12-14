# Chroma shader render harness

Proves that each of the 46 Chroma `.metal` shaders in
`tweak/Resources/Chroma/Shaders/` actually compiles and draws on macOS, and
writes a PNG per shader so the result can be looked at without a phone.

This is harness-only code: it **reads** the tweak's shader sources and manifest
and never writes to them. It is not part of the tweak build.

## Run

```sh
cd harness/shaders
./build.sh        # builds ./render
./run.sh          # one process per shader, writes out/*.png and out/summary.tsv
```

`./render --only Bars` renders a single shader (and its variants).
`CHROMA_ROOT` overrides the repository root; otherwise `render` walks up from
the current directory to find `tweak/Resources/Chroma/Shaders/manifest.json`.

Inline shaders: `./render --inline` renders every program in
`tweak/Resources/Chroma/Shaders/Inline/manifest.json` (GlassMark, GlassLayers, Card,
Disc, Cover, Sprite, Host, Present) plus the composed Ambient program;
`./render --only-inline Cover` renders one. `run.sh` also writes
`out/inline-summary.tsv`.

Requires a Metal-capable Mac (Apple silicon or a Metal GPU) and Xcode's command
line tools (`xcrun clang`).

## What it does

For every entry in the manifest:

1. **Compile** the source with `newLibraryWithSource:options:error:` on the
   system Metal device, the same call Chroma makes on device. The lyrics path
   (`linemap`) is tried first with `MTLLanguageVersion2_4`, as Chroma does;
   every other shader is tried with `MTLLanguageVersion2_0` and retried at 2.4
   if that fails. Compile errors are reported verbatim.
2. **Parse** the `ChromaFrame`, `ChromaLyricsFrame` and `ChromaLine` structs out
   of the source and lay them out with Metal's C alignment rules, so the
   uniform block has the offsets the shader declares (the structs differ per
   shader: `barLayer`, lyrics fields and so on are not present everywhere).
3. **Fill** the frame with a synthetic but plausible state: 512x512 resolution,
   focus, time, levels, beat, colours, key, parameter slots, lyric lines and
   word timings, bar rects, touches. Fields a shader does not declare are
   simply not written.
4. **Bind** a generated texture at every `[[texture(N)]]` slot the file
   declares: cover (0), clip (1), sound (3, 256x2 R32Float with a spectrum in
   row 0 and a waveform in row 1), lyrics (5), state (6, previous frame plus
   bar-geometry records), logo (10), and for the line shader glyph (0), word
   (1, R32Uint) and line data (2, R32Float). Word, line data and state textures
   use the formats the shaders read.
5. **Render** one triangle with `chromaVertex` (it generates the fullscreen
   triangle from `[[vertex_id]]`; there is no vertex buffer) into a 512x512
   RGBA8Unorm target, blit it to a shared buffer, read it back and write the
   PNG with ImageIO.

Passes per shader: the main fragment (`chromaFragment`, or the background/line
fragment for `linemap`), the `chromaStateFragment` when the shader has one, the
line pass for `linemap`, an `alt` frame (different time/position/params) for
scene shaders, and `layer0`..`layer3` for the bar shaders (they draw different
things per `barLayer`).

PNG names: `<shader>.png`, or `<shader>-<pass>.png` for variants.

`out/summary.tsv` columns: shader, pass, compiled, rendered, non-black fraction,
mean luminance, error, file.

## Debugging

- `CHROMA_DEBUG_LAYOUT=1` prints every parsed struct field and offset.
- `CHROMA_DEBUG_CLEAR=1` clears the render target to green, to tell "drew
  black" from "did not draw".
- `CHROMA_DEBUG_INLINE=1` prints each inline pass's entry points, vertex count,
  bound buffers and texture slots.

## Known results (see the 83-shader-render report)

- All 46 shaders compile for macOS and all render without Metal errors.
- `linemap`'s background entry point is `return float4(0.0)` in the source, so
  its `main` image is black by design; its line pass draws.
- The bar shaders are thin glass/rim overlays drawn over the tab bar with
  audio-reactive state. Several of their layers come out black with synthetic
  state (their state texture normally holds live bar geometry), which is
  reported as such rather than faked.
