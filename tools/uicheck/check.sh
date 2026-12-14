#!/bin/sh
# Draws one Iske case with the DOM wrapper (browser) and with Reel's ui
# package (Clay), then lists the texts that differ in place, size, weight or
# colour. Run from the Reel folder. Needs Playwright (node), python3 + PIL.
# The browser needs the full Material Symbols Outlined font (the DOM wrapper
# writes icons as names, which need the font's ligatures; Reel's own subset
# has none): set ICONS_FONT to it (the same file tools/fonts_build.py reads).
# Usage: ICONS_FONT=<font> sh tools/uicheck/check.sh <Iske checkout> <case> [dark]
set -e
[ -f "$ICONS_FONT" ] || { echo "set ICONS_FONT to the full Material Symbols Outlined font" >&2; exit 1; }
iske=$(cd "$1" && pwd); c=$2; dark=${3:-}; out=/tmp/uicheck; root=$out/root; port=8124
mkdir -p "$out" "$root/cases" "$root/fonts"
ln -sfn "$iske" "$root/iske"; ln -sfn "$PWD/tools/uicheck" "$root/check"
ln -sf "$PWD"/assets/fonts/NotoSans*.ttf "$root/fonts/"; ln -sf "$(cd "$(dirname "$ICONS_FONT")" && pwd)/$(basename "$ICONS_FONT")" "$root/fonts/MaterialSymbolsOutlined.ttf"
cp "$iske"/test/cases/* tools/uicheck/cases/* "$root/cases/"
[ -x "$out/uishot" ] || odin build tools/uishot -out:"$out/uishot" -extra-linker-flags:"-L/opt/sdl3/lib -Wl,-rpath,/opt/sdl3/lib"
python3 -m http.server $port -d "$root" >/dev/null 2>&1 & server=$!
trap 'kill $server' EXIT
sleep 1
node tools/uicheck/dom.js "http://127.0.0.1:$port" "$c" $([ "$dark" = dark ] && echo 1 || echo 0) "$out" > "$out/$c-dom.jsonl"
"$out/uishot" "$root/cases" "$c" "$iske/spec/default.style" "$out/$c-clay.tga" 412 915 2 $dark > "$out/$c-clay.jsonl"
python3 tools/uicheck/side.py "$out/$c-dom.png" "$out/$c-clay.tga" "$out/$c-side.png"
python3 tools/uicheck/compare.py "$out/$c-dom.jsonl" "$out/$c-clay.jsonl"
