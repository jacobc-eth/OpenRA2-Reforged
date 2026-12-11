#!/bin/sh
# Converts every RA2 mission and lints each converted map with --check-yaml, so a broken mission rules.yaml
# (e.g. removing a key the shared rules no longer define) fails here instead of the game silently falling back
# to the default rules at startup. Known, harmless errors are ignored: map-placed lamps owned by a non-Neutral
# player (ValidOwnerNames).
#   tests/campaign/import/check-converted.sh      exit status = number of maps with errors
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../.." && pwd)
S=$(mktemp -d "${TMPDIR:-/tmp}/rvconvert.XXXXXX")
ln -s "${RV_CONTENT_DIR:-$HOME/.config/openra/Content}" "$S/Content"
( cd "$ROOT" && ./utility.sh --import-ra2-missions "$S/maps" Engine.SupportDir="$S" ) > "$S/import.log" 2>&1 || {
	echo "FAIL import (see $S/import.log)"; exit 1; }
bad=0
for m in "$S"/maps/*/; do
	name=$(basename "$m")
	errs=$(cd "$ROOT" && ./utility.sh --check-yaml "$m" Engine.SupportDir="$S" 2>&1 | grep -E "Error" \
		| grep -v "ValidOwnerNames\|^Errors: \|Error(s)" )
	if [ -n "$errs" ]; then
		echo "FAIL $name"
		echo "$errs" | head -5 | sed 's/^/     /'
		bad=$((bad + 1))
	else
		echo "PASS $name"
	fi
done
[ "$bad" -eq 0 ] && rm -rf "$S"
exit "$bad"
