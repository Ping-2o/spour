#!/bin/sh
# Renders every shader in the manifest, one process per shader so a Metal
# validation crash only loses that one entry. Writes out/summary.tsv and a PNG
# per shader (plus variants) into out/.
set -u
cd "$(dirname "$0")"
[ -x ./render ] || ./build.sh
mkdir -p out
: > out/summary.tsv
root=$(cd ../.. && pwd)
export CHROMA_ROOT="$root"
for n in $(python3 -c "import json;print(' '.join(s['name'] for s in json.load(open('$root/tweak/Resources/Chroma/Shaders/manifest.json'))['shaders']))"); do
    ./render --only "$n" >> out/summary.tsv
    status=$?
    if [ $status -ne 0 ]; then
        printf '%s\t-\tno\tno\t0\t0\tcrashed (exit %s)\t-\n' "$n" "$status" >> out/summary.tsv
    fi
done
echo "wrote $PWD/out/summary.tsv"

# The inline shaders (Inline/manifest.json) plus the composed Ambient program.
: > out/inline-summary.tsv
for n in $(python3 -c "import json;m=json.load(open('$root/tweak/Resources/Chroma/Shaders/Inline/manifest.json'));print(' '.join([s['name'] for s in m['shaders'] if s.get('area')!='ambient' and s.get('entryPoints')]+['Ambient']))"); do
    ./render --only-inline "$n" >> out/inline-summary.tsv
    status=$?
    if [ $status -ne 0 ]; then
        printf 'inline-%s\t-\tno\tno\t0\t0\tcrashed (exit %s)\t-\n' "$n" "$status" >> out/inline-summary.tsv
    fi
done
echo "wrote $PWD/out/inline-summary.tsv"
