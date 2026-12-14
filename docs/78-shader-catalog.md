# 78 - Chroma shaders: locating spotifyglass.bundle

## Symptom

Device log:

```
[spotifyglass] shaders: the Chroma shader manifest is not in the bundle or the source tree
Cover/Cover.metal is not in the bundle
```

## What was proven

Extracting `out/Spour-0.50.1.ipa` showed the resource bundle **was already inside the app**:

```
Payload/Spotify.app/spotifyglass.bundle/Chroma/Shaders/manifest.json        (46 shaders)
Payload/Spotify.app/spotifyglass.bundle/Chroma/Shaders/Inline/manifest.json  (14 programs)
Payload/Spotify.app/spotifyglass.bundle/Chroma/Shaders/**/*.metal
```

cyan expands the tweak deb's `*.bundle` into the app bundle root (`[*] injected spotifyglass.bundle`),
so packaging was not the failure. The failure was the lookup: every shader loader searched only
`/Library/Application Support/spotifyglass/spotifyglass.bundle` (the jailbroken install path) and
the directory of the dylib. In the IPA the dylib is in `Spotify.app/Frameworks/` and the bundle is at
`Spotify.app/spotifyglass.bundle`, one level up, so neither path matched.

## Fix

- `Shared/Shader/SGShaderCatalog.h/.m`: one resolver, `SGShaderSearchDirectories()`, tried in
  order:
  1. `[[NSBundle mainBundle] URLForResource:@"spotifyglass" withExtension:@"bundle"]` and
     `mainBundle.bundlePath/spotifyglass.bundle` (the IPA layout);
  2. the same for `bundleForClass:`;
  3. beside the dylib: `<dir>/spotifyglass.bundle`, `<dir>`, `<dir>/../spotifyglass.bundle`,
     `<dir>/..` (Frameworks -> app root);
  4. `/Library/Application Support/...` and `/var/jb/Library/...` for jailbroken installs;
  5. the source tree for a run from the repo.
- `SGShaderCatalog` reads its manifest from those roots.
- `Redesigned/Player/PlayerInlineShader.m` and `Shared/Ambient/SGAmbientChroma.m` read
  `Inline/<name>` from the same roots instead of keeping their own copies of the old path list.
- `scripts/pipeline.sh`: after injection, assert both manifests are in
  `Payload/Spotify.app/spotifyglass.bundle` and add the bundle from `tweak/Resources` when they are
  not, so a change in cyan's deb expansion cannot silently ship an app with no shaders.

Layer contract unchanged: `check-layers.sh` passes (Redesigned -> Shared and Shared -> Shared are
allowed directions).

## Verification

`make release` completed and produced `out/Spour-0.50.1.ipa`. In the new IPA:

- both manifests are present at the app-root bundle;
- all 46 named shaders in `Chroma/Shaders/manifest.json` have their `.metal` file;
- all 14 files named by `Inline/manifest.json` exist, including `Cover/Cover.metal`, and every
  inline file the code asks for by name is there;
- no duplicate zip entries.

No commit and no device install was made.
