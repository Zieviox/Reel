#!/bin/sh
# Draws one Iske case with the DOM wrapper (browser) and with Reel's ui
# package (Clay), then lists the texts that differ in place, size, weight or
# colour. Run from the Reel folder. Needs Playwright (node), python3 + PIL.
# Usage: sh tools/uicheck/check.sh <Iske checkout> <case> [dark]
set -e
iske=$(cd "$1" && pwd); c=$2; dark=${3:-}; out=/tmp/uicheck; root=$out/root; port=8124
mkdir -p "$out" "$root/cases"
ln -sfn "$iske" "$root/iske"; ln -sfn "$PWD/tools/uicheck" "$root/check"; ln -sfn "$PWD/assets/fonts" "$root/fonts"
cp "$iske"/test/cases/* tools/uicheck/cases/* "$root/cases/"
[ -x "$out/uishot" ] || odin build tools/uishot -out:"$out/uishot" -extra-linker-flags:"-L/opt/sdl3/lib -Wl,-rpath,/opt/sdl3/lib"
python3 -m http.server $port -d "$root" >/dev/null 2>&1 & server=$!
trap 'kill $server' EXIT
sleep 1
node tools/uicheck/dom.js "http://127.0.0.1:$port" "$c" $([ "$dark" = dark ] && echo 1 || echo 0) "$out" > "$out/$c-dom.jsonl"
"$out/uishot" "$root/cases" "$c" "$iske/spec/default.style" "$out/$c-clay.tga" 412 915 2 $dark > "$out/$c-clay.jsonl"
python3 tools/uicheck/side.py "$out/$c-dom.png" "$out/$c-clay.tga" "$out/$c-side.png"
python3 tools/uicheck/compare.py "$out/$c-dom.jsonl" "$out/$c-clay.jsonl"
