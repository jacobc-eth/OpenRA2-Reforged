#!/bin/sh
# Records the dialogue-ducking scenario through OpenAL Soft's wave writer and checks that mission speech
# is clearly audible over combat: the dialogue line must be louder than the same file played as a plain
# sound, and must stand well above the (ducked) background.
#   tests/campaign/audio/ducking.sh     (needs ffmpeg and python3 with numpy)
set -u
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ROOT=$(CDPATH= cd -- "$HERE/../../.." && pwd)
out=$(mktemp -d "${TMPDIR:-/tmp}/rvaudio.XXXXXX")
( cd "$ROOT" && RV_TEST_SPEED=default RV_TEST_TIMEOUT=300 RV_TEST_AUDIO="$out/mix.wav" \
	RV_TEST_ARGS="Sound.MusicVolume=0 Sound.SoundVolume=0.5" tests/campaign/run.sh dialogue-ducking ) || exit 1
ffmpeg -loglevel error -y -i "$out/mix.wav" -ac 1 -ar 8000 -f s16le "$out/mix.raw" || exit 100
python3 - "$out/mix.raw" <<'EOF'
import sys
import numpy as np
a = np.fromfile(sys.argv[1], dtype=np.int16).astype(float) / 32768
block = 400  # 50 ms
n = len(a) // block
energy = (a[:n * block].reshape(n, block) ** 2).mean(1)
loud = 10 * np.log10(energy + 1e-12) > -60
# Split into sections at gaps of 1.5 s or more (the scenario leaves 4 s).
sections, start, quiet = [], None, 0
for i, l in enumerate(loud):
    if l:
        if start is None:
            start = i
        quiet = 0
    elif start is not None:
        quiet += 1
        if quiet >= 30:
            sections.append((start, i - quiet + 1))
            start, quiet = None, 0
if start is not None:
    sections.append((start, n))
print("sections (s):", [(round(s * 0.05, 1), round(t * 0.05, 1)) for s, t in sections])
if len(sections) < 5:
    sys.exit("FAIL audio-ducking: expected 5 sections, found %d" % len(sections))
names = ["B", "D", "P", "BD", "BP"]
sec = dict(zip(names, sections[-5:]))
# Compare the mixed sections over the same span as the line alone, aligned to the line's start, so
# energy(BD) - energy(D) estimates the ducked background under the line.
span = sec["D"][1] - sec["D"][0]
e = {k: energy[s:min(t, s + span)].mean() for k, (s, t) in sec.items()}
db = lambda v: 10 * np.log10(max(v, 1e-12))
bg_ducked = max(e["BD"] - e["D"], 1e-12)
louder = db(e["D"]) - db(e["P"])
duck = db(e["B"]) - db(bg_ducked)
snr_plain = db(e["P"]) - db(e["B"])
snr = db(e["D"]) - db(bg_ducked)
print("dialogue %+.1f dB vs plain sound; background ducked by %.1f dB; speech over background: plain %+.1f dB, dialogue %+.1f dB"
      % (louder, duck, snr_plain, snr))
ok = louder >= 3 and duck >= 10 and snr >= 6
print(("PASS" if ok else "FAIL") + " audio-ducking")
sys.exit(0 if ok else 1)
EOF
status=$?
rm -rf "$out"
exit $status
