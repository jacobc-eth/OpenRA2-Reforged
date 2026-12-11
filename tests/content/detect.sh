#!/bin/sh
# Simulates players' setups in a throwaway HOME and runs the headless content install against them.
#   content-detect-test.sh              (uses the dev tree's utility.sh)
# Each case builds a fake game install from the real content files (symlinks, upper-case names like the digital
# editions, 4-byte placeholder movies) and checks what `--install-content auto` installs.
set -u
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
REAL="$HOME/.config/openra/Content/ra2"
fails=0

mkgame() { # dir: a digital RA2+YR folder, campaign movies as placeholders
	mkdir -p "$1"
	for f in ra2.mix language.mix ra2md.mix langmd.mix theme.mix thememd.mix maps01.mix maps02.mix; do
		ln -sf "$REAL/$f" "$1/$(echo "$f" | tr a-z A-Z)"
	done
	printf 'MIX' > "$1/MOVIES01.MIX"
	printf 'MIXX' > "$1/MOVIES02.MIX"
}

check() { # name home expect-substring...
	name=$1; h=$2; shift 2
	out=$(cd "$ROOT" && HOME="$h" XDG_CONFIG_HOME="$h/.config" ./utility.sh --install-content auto 2>&1)
	rc=$?
	ok=1
	for want in "$@"; do echo "$out" | grep -q -- "$want" || ok=0; done
	if [ $ok = 1 ]; then echo "PASS $name (exit $rc)"; else echo "FAIL $name (exit $rc)"; echo "$out" | sed 's/^/     /'; fails=$((fails + 1)); fi
	echo "$out" > "$h/result.txt"
}

T=$(mktemp -d /tmp/rvdetect.XXXXXX)

# 1. EA App in a Lutris Wine prefix (~/Games/<prefix>/drive_c/...)
H=$T/lutris; mkdir -p "$H/.config/openra"
mkgame "$H/Games/ea-app/drive_c/Program Files/EA Games/Command & Conquer The Ultimate Collection/Command and Conquer Red Alert II"
check lutris-ea-app "$H" "Installed ra2 " "Installed yr " "Installed ra2-allied-campaign" "\[x\] ra2 (required)" "\[ \] ra2-allied-movies"
[ -e "$H/.config/openra/Content/ra2/movies01.mix" ] && { echo "FAIL lutris-ea-app: placeholder movie copied"; fails=$((fails + 1)); }
grep -q "Installed ra2-allied-movies" "$H/result.txt" && { echo "FAIL lutris-ea-app: skipped movies reported as installed"; fails=$((fails + 1)); }

# 2. Steam Proton prefix of a non-Steam game (compatdata/<id>/pfx/drive_c/...)
H=$T/proton; mkdir -p "$H/.config/openra" "$H/.local/share/Steam/steamapps"
mkgame "$H/.local/share/Steam/steamapps/compatdata/3001234567/pfx/drive_c/Program Files (x86)/Origin Games/Command and Conquer Red Alert II"
check proton-origin "$H" "Installed ra2 " "Installed yr "

# 3. A folder the player named in ~/.config/openra/ra2-game-dir
H=$T/hint; mkdir -p "$H/.config/openra"
mkgame "$T/elsewhere/RA2"
echo "$T/elsewhere" > "$H/.config/openra/ra2-game-dir"
check hint-file "$H" "Installed ra2 " "Installed yr "

# 4. Nothing anywhere
H=$T/none; mkdir -p "$H/.config/openra"
check nothing "$H" "No game files found" "\[ \] ra2 (required)"

# 5. Already installed: nothing to do, all required present
H=$T/lutris
check already-installed "$H" "\[x\] ra2 (required)" "\[x\] yr (required)"

[ $fails = 0 ] && rm -rf "$T"
exit $fails
