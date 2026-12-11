#!/bin/sh
# Records scenario radar-movie-volume and checks that in-mission radar movies (mono Bink audio) play at least as
# loud as a fullscreen movie, at the default video volume.   (needs ffmpeg and numpy)
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../.." && pwd)
out=$(mktemp -d "${TMPDIR:-/tmp}/rvaudio.XXXXXX")
( cd "$ROOT" && RV_TEST_SPEED=default RV_TEST_TIMEOUT=1500 RV_TEST_AUDIO="$out/mix.wav" \
	RV_TEST_ARGS="Sound.MusicVolume=0 Sound.SoundVolume=0.1 Sound.VideoVolume=0.5" tests/campaign/run.sh radar-movie-volume ) || exit 1
ffmpeg -loglevel error -y -i "$out/mix.wav" -ac 1 -ar 8000 -f s16le "$out/mix.raw" || exit 100
python3 - "$out/mix.raw" <<'EOF'
import sys
import numpy as np
a = np.fromfile(sys.argv[1], dtype=np.int16).astype(float) / 32768
b = 400
n = len(a) // b
e = (a[:n * b].reshape(n, b) ** 2).mean(1)
loud = 10 * np.log10(e + 1e-12) > -60
segs, s, q = [], None, 0
for i, l in enumerate(loud):
    if l:
        if s is None:
            s = i
        q = 0
    elif s is not None:
        q += 1
        if q >= 30:
            segs.append((s, i - q + 1))
            s, q = None, 0
if s is not None:
    segs.append((s, n))
if len(segs) < 2:
    sys.exit("FAIL audio-radar-volume: expected radar and fullscreen sections, found %d" % len(segs))
radar, full = [10 * np.log10(e[s:t].mean()) for s, t in segs[-2:]]
print("radar movie %.1f dB, fullscreen movie %.1f dB" % (radar, full))
ok = radar >= full
print(("PASS" if ok else "FAIL") + " audio-radar-volume")
sys.exit(0 if ok else 1)
EOF
status=$?
rm -rf "$out"
exit $status
