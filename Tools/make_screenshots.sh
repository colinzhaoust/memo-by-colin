#!/bin/zsh
# Regenerate the README screenshots from Tools/demo/memos.json, in English.
# Uses the installed app's snapshot mode on a throwaway copy of the demo notes; your own notes are not touched.
set -euo pipefail
cd "${0:A:h}/.."

BIN="/Applications/Memo by Colin.app/Contents/MacOS/MemoByColin"
[[ -x "$BIN" ]] || { echo "build and install first: ./build.sh"; exit 1; }
WORK=$(mktemp -d)
OUTDIR=docs/screenshots
mkdir -p $OUTDIR

# Snapshot in English, then put the language setting back.
prev=$(defaults read local.bianlitie language 2>/dev/null || echo "")
restore() { if [[ -n "$prev" ]]; then defaults write local.bianlitie language "$prev"; else defaults delete local.bianlitie language 2>/dev/null || true; fi; }
trap restore EXIT
defaults write local.bianlitie language en

shoot() { # name, extra env...
  local name=$1; shift
  rm -rf $WORK/data; mkdir -p $WORK/data $WORK/$name
  cp Tools/demo/memos.json $WORK/data/
  env BLT_DATA_DIR=$WORK/data BLT_SNAPSHOT_DIR=$WORK/$name "$@" timeout 30 "$BIN" >/dev/null 2>&1 || true
}
shoot notes BLT_SNAPSHOT_NOPANEL=1
shoot style
shoot font BLT_SNAPSHOT_PAGE=1

swiftc -O Tools/compose.swift -o $WORK/compose 2>/dev/null
f() { ls $WORK/$1/*-"$2".png | head -1; }

cat > $WORK/hero.json <<JSON
{"size": [1080, 580], "items": [
  {"img": "$(f notes 'This week')", "x": 80, "y": 90, "fill": "#fbe9b0"},
  {"img": "$(f notes 'Groceries')", "x": 420, "y": 140, "fill": "#c8f5e2"},
  {"img": "$(f notes 'Ideas')", "x": 690, "y": 70, "fill": "#f3dcfa"},
  {"img": "$(f notes 'Flight UA 857 · Gate 12')", "x": 400, "y": 450, "fill": "#c6e0ff"},
  {"img": "$(f notes 'Call Mom ☎︎')", "x": 730, "y": 330, "fill": "#ffcfc8"}
]}
JSON
$WORK/compose $WORK/hero.json $OUTDIR/hero.png

cat > $WORK/panels.json <<JSON
{"size": [760, 560], "items": [
  {"img": "$(f style panel)", "x": 60, "y": 60, "fill": "#ffffff"},
  {"img": "$(f font panel)", "x": 400, "y": 60, "fill": "#ffffff"}
]}
JSON
$WORK/compose $WORK/panels.json $OUTDIR/panels.png

cat > $WORK/list.json <<JSON
{"size": [760, 500], "items": [
  {"img": "$(f notes 'All Notes')", "x": 80, "y": 60, "fill": "#ffffff", "title": "All Notes", "cropH": 340}
]}
JSON
$WORK/compose $WORK/list.json $OUTDIR/list.png

# App icon for the README header.
swiftc -O Tools/make_icon.swift -o $WORK/make_icon 2>/dev/null
$WORK/make_icon $WORK/icon.iconset
cp $WORK/icon.iconset/icon_128x128@2x.png $OUTDIR/icon.png

rm -rf $WORK
echo "wrote $OUTDIR/{hero,panels,list,icon}.png"
