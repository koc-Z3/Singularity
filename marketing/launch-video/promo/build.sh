#!/bin/sh
# One command: cues → score + song pre-mix → picture → mux (TREATMENT.md, PLAN.md §47). RAW= points at the takes
# (default ~/AskAgentRecording/raw4). Needs the Lemo-Opuscar library's Python env and ffmpeg.
set -e
LIB="${LIB:-$HOME/lemo-opuscar}"
PY="$LIB/.venv/bin/python"
cd "$(dirname "$0")"
mkdir -p out
"$PY" build.py --cues > out/cues.json
LIB="$LIB" "$PY" score.py out/score.wav out/premix.wav
"$PY" build.py out/video.mp4
"$PY" build.py subtitles_en.srt --srt
# two-pass loudness to about -14 LUFS; the limiter keeps true peak under -1 dBFS
M=$(ffmpeg -hide_banner -i out/premix.wav -af loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 | sed -n '/^{/,/^}/p')
get() { echo "$M" | grep "\"$1\"" | sed 's/.*: "\(.*\)".*/\1/'; }
AF="loudnorm=I=-14:TP=-1.5:LRA=11:measured_I=$(get input_i):measured_TP=$(get input_tp):measured_LRA=$(get input_lra):measured_thresh=$(get input_thresh):offset=$(get target_offset):linear=true,aresample=48000,alimiter=limit=0.72:level=false"
ffmpeg -v error -y -i out/premix.wav -af "$AF" out/mix.wav
ffmpeg -v error -y -i out/video.mp4 -i out/mix.wav -map 0:v -map 1:a -c:v copy \
  -c:a aac_at -b:a 256k -shortest -movflags +faststart singularity-promo.mp4
ffmpeg -v error -y -ss 21.3 -i out/video.mp4 -frames:v 1 -q:v 2 poster.jpg
echo "built singularity-promo.mp4"
