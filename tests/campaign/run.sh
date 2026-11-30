#!/bin/sh
# Campaign mission tests: converts the original RA2 missions from your game files, adds a
# scripted test to a mission and plays it offscreen in the real game.
#
#   tests/campaign/run.sh [scenario ...]     (default: every scenario)
#
# A scenario is tests/campaign/scenarios/<name>/ with `mission` (the mission id from
# mods/rv/campaign/ra2/missions.yaml, e.g. ra2-allied-01) and test.lua. The test is loaded
# after the mission's own scripts (see harness.lua) and drives it with RVTest.Setup/OnTick.
#
# Environment: as tests/integration/run.sh (RV_CONTENT_DIR, RV_TEST_TIMEOUT, RV_TEST_VISIBLE,
# RV_TEST_KEEP), plus RV_TEST_SPEED (lobby game speed, default "ludicrous") and
# RV_TEST_DIFFICULTY (default "normal"), RV_TEST_AUDIO (record the sound mix to this .wav) and
# RV_TEST_ARGS (extra launch arguments). Exit status is the number of failed scenarios.
# Needs maps01.mix/maps02.mix installed (the "RA2 campaign" content package).

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
HERE="${ROOT}/tests/campaign"
CONTENT="${RV_CONTENT_DIR:-${HOME}/.config/openra/Content}"
TIMEOUT="${RV_TEST_TIMEOUT:-600}"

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
	if [ ! -f "${scen}/test.lua" ] || [ ! -f "${scen}/mission" ]; then
		echo "FAIL ${name}: no such scenario"
		failures=$((failures + 1))
		continue
	fi
	mission=$(cat "${scen}/mission")

	support=$(mktemp -d "${TMPDIR:-/tmp}/rvcampaign-${name}.XXXXXX")
	ln -s "${CONTENT}" "${support}/Content"
	out="${support}/maps/rv-campaign"
	mkdir -p "${out}"
	( cd "${ROOT}" && ./utility.sh --import-ra2-missions "${out}" ) > "${support}/import.log" 2>&1
	mapdir="${out}/${mission}"
	if [ ! -f "${mapdir}/map.yaml" ]; then
		echo "FAIL ${name}: mission ${mission} was not converted (game files missing?), see ${support}/import.log"
		failures=$((failures + 1))
		continue
	fi

	# Load the harness and the test after the mission's scripts. The mission's import.stamp is
	# kept, so the game will not regenerate (and wipe) the folder at startup.
	cp "${HERE}/harness.lua" "${mapdir}/rvtest-harness.lua"
	cp "${scen}/test.lua" "${mapdir}/rvtest.lua"
	sed -i "s/^\(\t\tScripts: .*\)$/\1, rvtest-harness.lua, rvtest.lua/" "${mapdir}/rules.yaml"
	speed="${RV_TEST_SPEED:-ludicrous}"
	difficulty="${RV_TEST_DIFFICULTY:-normal}"
	printf 'World:\n\tScriptLobbyDropdown@difficulty:\n\t\tDefault: %s\n' "${difficulty}" > "${mapdir}/rvtest-rules.yaml"
	[ -f "${scen}/rules.yaml" ] && cat "${scen}/rules.yaml" >> "${mapdir}/rvtest-rules.yaml"
	sed -i "s/^\(Rules: .*\)$/\1, rvtest-rules.yaml/" "${mapdir}/map.yaml"

	set -- Engine.SupportDir="${support}" Launch.Map="${mission}" \
		Graphics.Mode=Windowed Graphics.WindowedSize=1024,768 Sound.Mute=True \
		Launch.GameSpeed="${speed}" Game.ViewportEdgeScroll=False Game.Mod=rv Launch.SkipCampaignImport=True

	# RV_TEST_AUDIO=out.wav: play sound and record the mix through OpenAL Soft's wave writer.
	if [ -n "${RV_TEST_AUDIO:-}" ]; then
		set -- "$@" Sound.Mute=False
		printf '[general]\ndrivers=wave\n[wave]\nfile=%s\n' "${RV_TEST_AUDIO}" > "${support}/alsoft.conf"
		export ALSOFT_CONF="${support}/alsoft.conf" ALSOFT_DRIVERS=wave
	fi

	# RV_TEST_ARGS: extra launch arguments (e.g. "Sound.MusicVolume=0").
	# shellcheck disable=SC2086
	[ -n "${RV_TEST_ARGS:-}" ] && set -- "$@" ${RV_TEST_ARGS}

	rv_acquire_slot
	log="${support}/stdout.log"
	# A known display number so screenshots can be grabbed (see RVTest.Screenshot). Start at a per-process
	# offset and skip displays in use, so parallel runs don't share (and kill) each other's Xvfb.
	display=$((100 + $$ % 200))
	while [ -e "/tmp/.X${display}-lock" ] || [ -e "/tmp/.X11-unix/X${display}" ]; do display=$((display + 1)); done
	if [ "${RV_TEST_VISIBLE:-0}" = "1" ]; then
		( cd "${ROOT}" && SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-wayland}" ${RV_LOWPRIO} ./launch-game.sh "$@" ) > "${log}" 2>&1 &
	else
		( cd "${ROOT}" && unset WAYLAND_DISPLAY && SDL_VIDEODRIVER=x11 EGL_PLATFORM=x11 LIBGL_ALWAYS_SOFTWARE=1 __GLX_VENDOR_LIBRARY_NAME=mesa \
			__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
			${RV_LOWPRIO} xvfb-run -n "${display}" -s "-screen 0 1024x768x24" ./launch-game.sh "$@" ) > "${log}" 2>&1 &
	fi
	pid=$!

	verdict=""
	elapsed=0
	while [ "${elapsed}" -lt "${TIMEOUT}" ]; do
		sleep 2
		elapsed=$((elapsed + 2))
		# RVTest.Screenshot(name) prints "RVTEST SHOT name": grab the Xvfb screen once per name.
		if [ "${RV_TEST_VISIBLE:-0}" != "1" ] && [ -f "${support}/Logs/lua.log" ]; then
			for shot in $(grep -oE "RVTEST SHOT [A-Za-z0-9_-]+" "${support}/Logs/lua.log" | cut -d' ' -f3); do
				out="${RV_TEST_SHOTS:-${support}}/${name}-${shot}.png"
				[ -f "${out}" ] || ffmpeg -loglevel error -y -f x11grab -video_size 1024x768 -i ":${display}" -frames:v 1 "${out}"
			done
		fi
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
