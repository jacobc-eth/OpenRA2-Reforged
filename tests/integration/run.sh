#!/bin/sh
# Integration test runner: plays scripted scenarios in the real game, offscreen.
#
#   tests/integration/run.sh [scenario ...]     (default: every scenario)
#
# Each scenario lives in tests/integration/scenarios/<name>/ as test.lua (+ optional
# rules.yaml) and is played on the base map in tests/integration/base/. The game
# runs on Xvfb with Mesa's software GL, in a throwaway support dir that only links
# in the game content, so your own settings, maps and logs are untouched.
#
# Environment:
#   RV_CONTENT_DIR   installed RA2/YR content   (default: ~/.config/openra/Content)
#   RV_TEST_TIMEOUT  seconds per scenario       (default: 240)
#   RV_TEST_VISIBLE  set to 1 to use your display instead of Xvfb
#   RV_TEST_KEEP     set to 1 to keep the temporary support dir (logs) of passing runs
#
# A scenario passes when its Lua prints "RVTEST PASS" and the engine logged no
# exception. Exit status is the number of failed scenarios.

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
HERE="${ROOT}/tests/integration"
CONTENT="${RV_CONTENT_DIR:-${HOME}/.config/openra/Content}"
TIMEOUT="${RV_TEST_TIMEOUT:-240}"

[ -d "${CONTENT}/ra2" ] || { echo "RA2 content not found in ${CONTENT}/ra2 (set RV_CONTENT_DIR)." >&2; exit 100; }
[ -f "${ROOT}/engine/bin/OpenRA.dll" ] || { echo "Build first: run make in ${ROOT}." >&2; exit 100; }

if [ "$#" -eq 0 ]; then
	set -- $(ls "${HERE}/scenarios")
fi

# At most RV_TEST_SLOTS (default 2) test games at once machine-wide, at low priority.
. "${ROOT}/tests/lib/slots.sh"

failures=0
for name in "$@"; do
	scen="${HERE}/scenarios/${name}"
	if [ ! -f "${scen}/test.lua" ]; then
		echo "FAIL ${name}: no such scenario"
		failures=$((failures + 1))
		continue
	fi

	support=$(mktemp -d "${TMPDIR:-/tmp}/rvtest-${name}.XXXXXX")
	ln -s "${CONTENT}" "${support}/Content"
	mapdir="${support}/maps/rv/{DEV_VERSION}/rvtest-${name}"
	mkdir -p "${mapdir}"
	cp "${HERE}/base/map.yaml" "${HERE}/base/map.bin" "${HERE}/base/map.png" \
		"${HERE}/base/harness.yaml" "${HERE}/base/harness.lua" "${mapdir}/"
	cp "${scen}/test.lua" "${mapdir}/test.lua"
	if [ -f "${scen}/rules.yaml" ]; then
		cp "${scen}/rules.yaml" "${mapdir}/rules.yaml"
	else
		: > "${mapdir}/rules.yaml"
	fi
	sed -i "s/^Title: .*/Title: rvtest ${name}/" "${mapdir}/map.yaml"
	# scenarios/<name>/map-visibility (optional): e.g. "Lobby" to play the base map as a skirmish map,
	# where defeated players become spectators (mission maps never have spectators).
	if [ -f "${scen}/map-visibility" ]; then
		sed -i "s/^Visibility: .*/Visibility: $(cat "${scen}/map-visibility")/" "${mapdir}/map.yaml"
	fi

	set -- Engine.SupportDir="${support}" Launch.Map="rvtest-${name}" \
		Graphics.Mode=Windowed Graphics.WindowedSize=800,600 Sound.Mute=True \
		Game.Mod=rv

	rv_acquire_slot
	log="${support}/stdout.log"
	if [ "${RV_TEST_VISIBLE:-0}" = "1" ]; then
		( cd "${ROOT}" && SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-wayland}" ${RV_LOWPRIO} ./launch-game.sh "$@" ) > "${log}" 2>&1 &
	else
		( cd "${ROOT}" && unset WAYLAND_DISPLAY && SDL_VIDEODRIVER=x11 EGL_PLATFORM=x11 LIBGL_ALWAYS_SOFTWARE=1 __GLX_VENDOR_LIBRARY_NAME=mesa \
			__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
			${RV_LOWPRIO} xvfb-run -a -s "-screen 0 1024x768x24" ./launch-game.sh "$@" ) > "${log}" 2>&1 &
	fi
	pid=$!

	verdict=""
	elapsed=0
	while [ "${elapsed}" -lt "${TIMEOUT}" ]; do
		sleep 2
		elapsed=$((elapsed + 2))
		if [ -f "${support}/Logs/lua.log" ] && grep -qE "RVTEST (PASS|FAIL)|Fatal Lua Error" "${support}/Logs/lua.log"; then
			verdict=$(grep -m1 -E "RVTEST (PASS|FAIL)|Fatal Lua Error" "${support}/Logs/lua.log")
			case "${verdict}" in "Fatal Lua Error"*) verdict="RVTEST FAIL scenario script error: ${verdict}" ;; esac
			break
		fi
		kill -0 "${pid}" 2>/dev/null || break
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
	kill "${pid}" 2>/dev/null
	wait "${pid}" 2>/dev/null
	rv_release_slot

	# Crashes land in Logs/exception-*.log and/or on stdout (server-side ones only on stdout).
	exception=$(cat "${support}"/Logs/exception*.log "${log}" 2>/dev/null | grep -m1 "Exception of type")

	case "${verdict}" in
	*"RVTEST PASS"*)
		if [ -z "${exception}" ]; then
			echo "PASS ${name}: ${verdict#*RVTEST PASS }"
			if [ "${RV_TEST_KEEP:-0}" = "1" ]; then echo "     logs kept in ${support}"; else rm -rf "${support}"; fi
			continue
		fi
		echo "FAIL ${name}: passed its checks but the engine logged: ${exception}"
		;;
	*"RVTEST FAIL"*)
		echo "FAIL ${name}: ${verdict#*RVTEST FAIL }"
		;;
	*)
		if [ -n "${exception}" ]; then
			echo "FAIL ${name}: crashed: ${exception}"
		elif [ "${elapsed}" -ge "${TIMEOUT}" ]; then
			echo "FAIL ${name}: no verdict within ${TIMEOUT}s"
		else
			echo "FAIL ${name}: game exited without a verdict (see ${log})"
		fi
		;;
	esac
	echo "     logs kept in ${support}/Logs"
	failures=$((failures + 1))
done

exit "${failures}"
