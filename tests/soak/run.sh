#!/bin/sh
# AI soak test: real skirmish games between bots on real maps, offscreen.
#
#   tests/soak/run.sh [-m minutes] [-b bots] [-s speed] map.oramap [map ...]
#   tests/soak/run.sh -m 5 all          # every map shipped in mods/rv/maps
#
#   -m  wall-clock minutes per map        (default 10)
#   -b  comma-separated bot types         (default: vengeful,vengeful)
#   -s  game speed                         (default: ludicrous)
#   -o  lobby options, id=value,...        (e.g. ruleset=classic-ra2)
#
# Uses the dev-only Launch.Bots / Launch.GameSpeed options of the engine fork: the local
# client spectates and bots fill the playable slots. A map passes if the game is still
# running at the end and the engine logged no exception. Memory (RSS, MiB) is sampled
# every 10 s into <support>/rss.csv so leaks (#121) show up across long runs.
# Same environment knobs as tests/integration/run.sh (RV_CONTENT_DIR, RV_TEST_VISIBLE,
# RV_TEST_KEEP). Exit status is the number of failed maps.

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
CONTENT="${RV_CONTENT_DIR:-${HOME}/.config/openra/Content}"
MINUTES=10
BOTS="vengeful,vengeful"
SPEED="ludicrous"
OPTIONS=""

while getopts "m:b:s:o:" opt; do
	case "${opt}" in
	m) MINUTES="${OPTARG}" ;;
	b) BOTS="${OPTARG}" ;;
	s) SPEED="${OPTARG}" ;;
	o) OPTIONS="${OPTARG}" ;;
	*) sed -n '2,11p' "$0"; exit 100 ;;
	esac
done
shift $((OPTIND - 1))

[ -d "${CONTENT}/ra2" ] || { echo "RA2 content not found in ${CONTENT}/ra2 (set RV_CONTENT_DIR)." >&2; exit 100; }
[ -f "${ROOT}/engine/bin/OpenRA.dll" ] || { echo "Build first: run make in ${ROOT}." >&2; exit 100; }
[ "$#" -gt 0 ] || { sed -n '2,10p' "$0"; exit 100; }
if [ "$1" = "all" ]; then
	set -- $(cd "${ROOT}/mods/rv/maps" && ls -d *.oramap)
fi

. "${ROOT}/tests/lib/slots.sh"
seconds=$((MINUTES * 60))
failures=0
for map in "$@"; do
	support=$(mktemp -d "${TMPDIR:-/tmp}/rvsoak-${map%.oramap}.XXXXXX")
	ln -s "${CONTENT}" "${support}/Content"
	log="${support}/stdout.log"

	set -- Engine.SupportDir="${support}" Launch.Map="${map}" Launch.Bots="${BOTS}" \
		Launch.GameSpeed="${SPEED}" Graphics.Mode=Windowed Graphics.WindowedSize=640,480 \
		Sound.Mute=True Game.Mod=rv
	[ -n "${OPTIONS}" ] && set -- "$@" Launch.Options="${OPTIONS}"

	rv_acquire_slot
	if [ "${RV_TEST_VISIBLE:-0}" = "1" ]; then
		( cd "${ROOT}" && SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-wayland}" ${RV_LOWPRIO} ./launch-game.sh "$@" ) > "${log}" 2>&1 &
	else
		( cd "${ROOT}" && unset WAYLAND_DISPLAY && SDL_VIDEODRIVER=x11 EGL_PLATFORM=x11 LIBGL_ALWAYS_SOFTWARE=1 \
			__GLX_VENDOR_LIBRARY_NAME=mesa __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
			${RV_LOWPRIO} xvfb-run -a -s "-screen 0 640x480x24" ./launch-game.sh "$@" ) > "${log}" 2>&1 &
	fi
	pid=$!

	echo "seconds,rss_mib" > "${support}/rss.csv"
	elapsed=0
	alive=1
	while [ "${elapsed}" -lt "${seconds}" ]; do
		sleep 10
		elapsed=$((elapsed + 10))
		gpid=$(pgrep -f "bin/OpenRA.dll .*Engine.SupportDir=${support}" | head -n1)
		if [ -z "${gpid}" ]; then
			alive=0
			break
		fi
		rss=$(awk '/VmRSS/ {print int($2 / 1024)}' "/proc/${gpid}/status" 2>/dev/null)
		echo "${elapsed},${rss}" >> "${support}/rss.csv"
	done

	# Stop the game with SIGKILL, then let xvfb-run finish. A SIGTERM lets .NET run its
	# shutdown while OpenRA's ThreadedGraphics thread is still drawing, and that thread
	# segfaults in Mesa (libgallium): a ~250 MB core dump plus a desktop crash notification
	# per run. Killing Xvfb under the game causes the same crash. SIGKILL stops every
	# thread at once. Once the game is gone, xvfb-run stops its own Xvfb and exits; killing
	# xvfb-run instead used to leak one Xvfb (~55 MB) per run.
	gpid=$(pgrep -f "bin/OpenRA.dll .*Engine.SupportDir=${support}" | head -n1)
	[ -n "${gpid}" ] && kill -KILL "${gpid}" 2>/dev/null
	tries=0
	while kill -0 "${pid}" 2>/dev/null && [ "${tries}" -lt 40 ]; do
		sleep 0.25
		tries=$((tries + 1))
	done
	for xr in $(pgrep -f "xvfb-run .*Engine.SupportDir=${support}"); do
		pkill -P "${xr}" -x Xvfb 2>/dev/null
	done
	pkill -f "Engine.SupportDir=${support}" 2>/dev/null
	rv_release_slot
	kill "${pid}" 2>/dev/null
	wait "${pid}" 2>/dev/null

	exception=$(cat "${support}"/Logs/exception*.log "${log}" 2>/dev/null | grep -m1 "Exception of type")
	first=$(sed -n '2p' "${support}/rss.csv" | cut -d, -f2)
	last=$(tail -n1 "${support}/rss.csv" | cut -d, -f2)
	peak=$(tail -n +2 "${support}/rss.csv" | cut -d, -f2 | sort -n | tail -n1)
	mem="RSS ${first:-?}->${last:-?} MiB (peak ${peak:-?})"

	if [ -n "${exception}" ]; then
		echo "FAIL ${map}: ${exception} after ~${elapsed}s; ${mem}"
	elif [ "${alive}" -eq 0 ]; then
		echo "FAIL ${map}: game exited after ~${elapsed}s without an exception log (see ${log}); ${mem}"
	else
		echo "PASS ${map}: ${MINUTES} min, bots ${BOTS} @ ${SPEED}; ${mem}"
		if [ "${RV_TEST_KEEP:-0}" = "1" ]; then echo "     logs kept in ${support}"; else rm -rf "${support}"; fi
		continue
	fi
	echo "     logs kept in ${support}"
	failures=$((failures + 1))
done

exit "${failures}"
