#!/usr/bin/env bash
# Exports the public web build (Godot "Web" preset, no threads: works on any
# static hosting without COOP/COEP headers) to build/web/, with CREDITOS.txt
# next to index.html. No self-updates, no telemetry and no owner backup in it
# (boot.gd / telemetry.gd / main.gd check OS.has_feature("web"); the preset
# leaves data/restore.json out).
#   tools/export_web.sh            # release
#   tools/export_web.sh --debug    # debug template (console messages)
set -euo pipefail
cd "$(dirname "$0")/.."
export GODOT_SILENCE_ROOT_WARNING=1
MODE=--export-release
[ "${1:-}" = "--debug" ] && MODE=--export-debug
OUT=build/web
rm -rf "$OUT"
mkdir -p "$OUT"
[ -d .godot ] || godot --headless --path . --import > /dev/null 2>&1 || true
godot --headless --path . "$MODE" "Web" "$OUT/index.html" 2>&1 | grep -iE "error|warn" || true
[ -f "$OUT/index.pck" ] || { echo "export failed"; exit 1; }
cp CREDITOS.md "$OUT/CREDITOS.txt"
mkdir -p "$OUT/licencias"
cp tools/art/packs/LICENSE-*.txt assets/fonts/LICENSE-*.txt "$OUT/licencias/"
# Pre-compressed copies for servers that serve .gz/.br (nginx gzip_static,
# Cloudflare compresses on its own anyway). The originals stay too.
for f in "$OUT"/index.wasm "$OUT"/index.pck "$OUT"/index.js; do
	gzip -9 -k -f "$f"
done
du -ab "$OUT" | sort -n | tail -20
