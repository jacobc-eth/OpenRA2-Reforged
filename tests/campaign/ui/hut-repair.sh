#!/bin/sh
# Real-UI check that an Engineer can repair the Soviet 01 bridge through the hut (Lua can't issue that order).
# Runs tests/campaign/ui/hut-repair and clicks it offscreen: select the engineer, right-click the hut.
#   tests/campaign/ui/hut-repair.sh      (needs gcc, libX11/libXtst headers, ffmpeg; see ../README.md)
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../.." && pwd)
SHOTS=${RV_TEST_SHOTS:-${TMPDIR:-/tmp}}
XCLICK="${TMPDIR:-/tmp}/rv-xclick"
gcc -O2 -o "$XCLICK" "$HERE/xclick.c" -lX11 -lXtst || exit 100
rm -rf "$ROOT/tests/campaign/scenarios/ui-hut-repair"
cp -r "$HERE/hut-repair" "$ROOT/tests/campaign/scenarios/ui-hut-repair"
( cd "$ROOT" && RV_TEST_SPEED=slowest RV_TEST_TIMEOUT=300 tests/campaign/run.sh ui-hut-repair ) &
runner=$!
sleep 5
for i in $(seq 1 200); do
  d=$(ls -dt "${TMPDIR:-/tmp}"/rvcampaign-ui-hut-repair.* 2>/dev/null | head -1)
  [ -n "$d" ] && [ -f "$d/Logs/lua.log" ] && grep -q READY-SELECT "$d/Logs/lua.log" && break
  sleep 1
done
disp=":$(ps -eo args | grep -oE "xvfb-run -n [0-9]+" | grep -v grep | tail -1 | awk "{print \$3}")"
echo "display $disp"
sleep 2
DISPLAY=$disp "$XCLICK" 512 384 1; sleep 1
DISPLAY=$disp ffmpeg -loglevel error -y -f x11grab -video_size 1024x768 -i $disp -frames:v 1 "$SHOTS/hut-select.png"
for i in $(seq 1 60); do grep -q READY-ORDER "$d/Logs/lua.log" && break; sleep 1; done
sleep 2
DISPLAY=$disp ffmpeg -loglevel error -y -f x11grab -video_size 1024x768 -i $disp -frames:v 1 "$SHOTS/hut-order.png"
DISPLAY=$disp "$XCLICK" 512 384 3; sleep 1
wait "$runner"
status=$?
rm -rf "$ROOT/tests/campaign/scenarios/ui-hut-repair"
exit "$status"
