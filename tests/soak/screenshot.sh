#!/bin/sh
# Grab a screenshot of a bot soak game after N seconds (offscreen, Xvfb).
#   tests/soak/screenshot.sh map.oramap seconds out.png [bots]
set -u
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
MAP="$1"; WAIT="$2"; OUT="$3"; BOTS="${4:-vengeful,vengeful}"
S=$(mktemp -d "${TMPDIR:-/tmp}/rvshot.XXXXXX")
ln -s "${RV_CONTENT_DIR:-${HOME}/.config/openra/Content}" "${S}/Content"
DISP=":$((70 + $$ % 20))"
Xvfb "${DISP}" -screen 0 ${RV_SHOT_SCREEN:-1024x768x24} > /dev/null 2>&1 &
XPID=$!
sleep 2
( cd "${ROOT}" && unset WAYLAND_DISPLAY && DISPLAY="${DISP}" SDL_VIDEODRIVER=x11 EGL_PLATFORM=x11 LIBGL_ALWAYS_SOFTWARE=1 \
	__GLX_VENDOR_LIBRARY_NAME=mesa __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
	./launch-game.sh Engine.SupportDir="${S}" Launch.Map="${MAP}" Launch.Bots="${BOTS}" Launch.GameSpeed=ludicrous \
	Graphics.Mode=Windowed Graphics.WindowedSize=${RV_SHOT_SIZE:-1024,768} Sound.Mute=True ) > "${S}/out.log" 2>&1 &
sleep "${WAIT}"
ffmpeg -loglevel error -y -f x11grab -video_size ${RV_SHOT_GRAB:-1024x768} -i "${DISP}" -frames:v 1 "${OUT}"
# SIGKILL the game first: a SIGTERM (or killing Xvfb under it) crashes Mesa on shutdown (core dump).
gpid=$(pgrep -f "bin/OpenRA.dll .*Engine.SupportDir=${S}" | head -n1)
[ -n "${gpid}" ] && kill -KILL "${gpid}" 2>/dev/null
sleep 1
kill "${XPID}" 2>/dev/null
wait 2>/dev/null
rm -rf "${S}"
ls -la "${OUT}"
