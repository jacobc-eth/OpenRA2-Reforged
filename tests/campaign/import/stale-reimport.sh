#!/bin/sh
# Regression: a converted mission that is out of date (different content, so a different map UID) is
# re-imported at startup; Launch.Map must find exactly one map (crashed with "more than one matching").
#   tests/campaign/import/stale-reimport.sh   prints OK or CRASH
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../.." && pwd)
S=$(mktemp -d "${TMPDIR:-/tmp}/rvstale.XXXXXX")
ln -s "${RV_CONTENT_DIR:-$HOME/.config/openra/Content}" "$S/Content"
mkdir -p "$S/maps"
( cd "$ROOT" && ./utility.sh --import-ra2-missions "$S/maps/rv-campaign" ) > "$S/import.log" 2>&1
m="$S/maps/rv-campaign/ra2-soviet-01"
sed -i 's/^Title: .*/Title: stale copy/' "$m/map.yaml"
echo stale > "$m/import.stamp"
. "$ROOT/tests/lib/slots.sh"
rv_acquire_slot
D=$((400 + $$ % 100))
( cd "$ROOT" && unset WAYLAND_DISPLAY && SDL_VIDEODRIVER=x11 EGL_PLATFORM=x11 LIBGL_ALWAYS_SOFTWARE=1 __GLX_VENDOR_LIBRARY_NAME=mesa \
	__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
	xvfb-run -n $D -s "-screen 0 1024x768x24" ./launch-game.sh Engine.SupportDir="$S" Launch.Map=ra2-soviet-01 Sound.Mute=True ) > "$S/out.log" 2>&1 &
i=0
while [ $i -lt 120 ]; do
	sleep 5; i=$((i + 5))
	ls "$S"/Logs/exception-*.log > /dev/null 2>&1 && break
	grep -q "Game started" "$S/Logs/server.log" "$S/out.log" 2>/dev/null && break
done
for p in $(ps -eo pid,args | awk -v s="$S" '/[O]penRA.dll/ && index($0, s) {print $1}'); do kill -KILL $p; done
rv_release_slot
if ls "$S"/Logs/exception-*.log > /dev/null 2>&1; then
	echo "CRASH: $(sed -n 8p "$S"/Logs/exception-*.log)"
elif grep -q "Game started" "$S/Logs/server.log" "$S/out.log" 2>/dev/null; then
	echo "OK: mission started; title now: $(grep ^Title: "$m/map.yaml")"
else
	echo "UNKNOWN (no start within ${i}s), see $S"
fi
