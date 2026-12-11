#!/bin/sh
# Real-UI check that an Engineer can capture the Soviet 01 airport (Lua can't issue that order).
# Runs tests/campaign/ui/airport-capture and clicks it offscreen: select the engineer, right-click the airport.
#   tests/campaign/ui/airport-capture.sh      (needs gcc, libX11/libXtst headers, ffmpeg; see ../README.md)
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../.." && pwd)
SHOTS=${RV_TEST_SHOTS:-${TMPDIR:-/tmp}}
XCLICK="${TMPDIR:-/tmp}/rv-xclick"
gcc -O2 -o "$XCLICK" "$HERE/xclick.c" -lX11 -lXtst || exit 100
rm -rf "$ROOT/tests/campaign/scenarios/ui-airport-capture"
cp -r "$HERE/airport-capture" "$ROOT/tests/campaign/scenarios/ui-airport-capture"
( cd "$ROOT" && RV_TEST_SPEED=slowest RV_TEST_TIMEOUT=300 tests/campaign/run.sh ui-airport-capture ) &
runner=$!
sleep 5
for i in $(seq 1 200); do
  d=$(ls -dt "${TMPDIR:-/tmp}"/rvcampaign-ui-airport-capture.* 2>/dev/null | head -1)
  [ -n "$d" ] && [ -f "$d/Logs/lua.log" ] && grep -q READY-SELECT "$d/Logs/lua.log" && break
  sleep 1
done
disp=":$(ps -eo args | grep -oE "xvfb-run -n [0-9]+" | grep -v grep | tail -1 | awk "{print \$3}")"
echo "display $disp"
sleep 2
DISPLAY=$disp "$XCLICK" 512 384 1; sleep 1
DISPLAY=$disp ffmpeg -loglevel error -y -f x11grab -video_size 1024x768 -i $disp -frames:v 1 "$SHOTS/airport-select.png"
for i in $(seq 1 60); do grep -q READY-ORDER "$d/Logs/lua.log" && break; sleep 1; done
sleep 2
DISPLAY=$disp "$XCLICK" 495 352 0; sleep 1
DISPLAY=$disp ffmpeg -loglevel error -y -draw_mouse 1 -f x11grab -video_size 1024x768 -i $disp -frames:v 1 "$SHOTS/airport-order.png"
DISPLAY=$disp "$XCLICK" 495 352 3; sleep 1
sleep 8; DISPLAY=$disp ffmpeg -loglevel error -y -f x11grab -video_size 1024x768 -i $disp -frames:v 1 "$SHOTS/airport-after.png"
wait "$runner"
status=$?
rm -rf "$ROOT/tests/campaign/scenarios/ui-airport-capture"
exit "$status"
