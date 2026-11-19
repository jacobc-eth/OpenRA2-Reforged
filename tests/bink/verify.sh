#!/bin/sh
# Checks the Bink decoder (OpenRA.Mods.RA2/FileFormats/BinkVideo.cs) against FFmpeg on movies from your
# installed RA2 files: every video frame must be bit-identical and the audio within 1 LSB.
#
#   tests/bink/verify.sh [movie.bik ...]     (default: a01_p01e.bik a01_f00e.bik s01_f00e.bik)
#
# Needs ffmpeg, python3 with numpy, and movies01.mix/movies02.mix in the content folder.

set -u
ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)
[ "$#" -eq 0 ] && set -- a01_p01e.bik a01_f00e.bik s01_f00e.bik
TMP=$(mktemp -d "${TMPDIR:-/tmp}/rvbink.XXXXXX")
failures=0

for movie in "$@"; do
	( cd "${ROOT}" && ./utility.sh --dump-bink "${movie}" "${TMP}/mine" ) > "${TMP}/dump.log" 2>&1
	( cd "${ROOT}" && ./utility.sh --extract "${movie}" ) > /dev/null 2>&1
	mv "${ROOT}/engine/${movie}" "${TMP}/movie.bik" 2>/dev/null
	if [ ! -f "${TMP}/movie.bik" ] || [ ! -f "${TMP}/mine.yuv" ]; then
		echo "FAIL ${movie}: not found or not decoded (see ${TMP}/dump.log)"
		failures=$((failures + 1))
		continue
	fi

	size=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "${TMP}/movie.bik")
	ffmpeg -loglevel error -y -i "${TMP}/movie.bik" -f rawvideo -pix_fmt yuv420p "${TMP}/ref.yuv" -f s16le "${TMP}/ref.pcm"
	if python3 - "${TMP}" "${size}" "${movie}" <<'EOF'
import sys, numpy as np
tmp, size, name = sys.argv[1], sys.argv[2], sys.argv[3]
w, h = (int(x) for x in size.split("x"))
fs = w * h * 3 // 2
a = np.memmap(f"{tmp}/mine.yuv", np.uint8, "r"); b = np.memmap(f"{tmp}/ref.yuv", np.uint8, "r")
frames = len(b) // fs
bad = sum(1 for f in range(frames) if not np.array_equal(a[f*fs:(f+1)*fs], b[f*fs:(f+1)*fs])) if len(a) == len(b) else -1
pa = np.fromfile(f"{tmp}/mine.pcm", np.int16).astype(int); pb = np.fromfile(f"{tmp}/ref.pcm", np.int16).astype(int)
pcm = int(np.abs(pa - pb).max()) if len(pa) == len(pb) and len(pa) else (0 if len(pa) == len(pb) else -1)
ok = bad == 0 and 0 <= pcm <= 1
print(f"{'PASS' if ok else 'FAIL'} {name}: {w}x{h}, {frames} frames, {bad} differing; audio max difference {pcm}")
sys.exit(0 if ok else 1)
EOF
	then :; else failures=$((failures + 1)); fi
	rm -f "${TMP}/movie.bik" "${TMP}"/*.yuv "${TMP}"/*.pcm
done

rm -rf "${TMP}"
exit "${failures}"
