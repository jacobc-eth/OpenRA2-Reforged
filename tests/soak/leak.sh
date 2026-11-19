#!/bin/sh
# Multi-match leak probe: bots on one map, auto-restart every N ticks, offscreen.
#   tests/soak/leak.sh MAP TICKS SECONDS OUTDIR [BOTS]
# Prints the per-match memory lines logged by the engine's Launch.RestartAfter option.
set -u
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
MAP="$1"; TICKS="$2"; SECS="$3"; OUT="$4"; BOTS="${5:-vengeful,vengeful}"
mkdir -p "${OUT}"
[ -e "${OUT}/Content" ] || ln -s "${RV_CONTENT_DIR:-${HOME}/.config/openra/Content}" "${OUT}/Content"
cd "${ROOT}" || exit 1

( unset WAYLAND_DISPLAY; SDL_VIDEODRIVER=x11 EGL_PLATFORM=x11 LIBGL_ALWAYS_SOFTWARE=1 __GLX_VENDOR_LIBRARY_NAME=mesa \
	__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
	xvfb-run -a -s "-screen 0 640x480x24" ./launch-game.sh Engine.SupportDir="${OUT}" \
	Launch.Map="${MAP}" Launch.Bots="${BOTS}" Launch.GameSpeed=ludicrous Launch.RestartAfter="${TICKS}" \
	Graphics.Mode=Windowed Graphics.WindowedSize=640,480 Sound.Mute=True ) > "${OUT}/stdout.log" 2>&1 &
pid=$!
sleep "${SECS}"

# Same stop sequence as run.sh: SIGKILL the game (SIGTERM crashes Mesa on shutdown), then let
# xvfb-run stop its own Xvfb.
gpid=$(pgrep -f "bin/OpenRA.dll .*Engine.SupportDir=${OUT}" | head -n1)
[ -n "${gpid}" ] && kill -KILL "${gpid}" 2>/dev/null
tries=0
while kill -0 "${pid}" 2>/dev/null && [ "${tries}" -lt 40 ]; do
	sleep 0.25
	tries=$((tries + 1))
done

grep -A14 "Automated match" "${OUT}/stdout.log"
