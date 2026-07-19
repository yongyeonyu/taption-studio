#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUTPUT="${1:-$ROOT_DIR/TaptionTests/Fixtures/WaveformFrameAlignment/waveform_frame_alignment_5994.mov}"
OUTPUT_DIR="$(dirname "$OUTPUT")"
OUTPUT_STEM="${OUTPUT%.*}"
MANIFEST="$OUTPUT_STEM.json"
FFPROBE_REPORT="$OUTPUT_STEM-ffprobe.json"

mkdir -p "$OUTPUT_DIR"

PULSES="0.95*between(n\\,4004\\,4163)\
+0.95*between(n\\,48048\\,48207)\
+0.95*between(n\\,144144\\,144303)\
+0.95*between(n\\,240240\\,240399)\
+0.95*between(n\\,384384\\,384543)"

ffmpeg -y -v error \
  -f lavfi -i "color=c=0x19324a:size=640x360:rate=60000/1001" \
  -f lavfi -i "aevalsrc=exprs='$PULSES':s=48000:d=8.341666666666667" \
  -filter_complex \
  "[0:v]trim=end_frame=625,setpts=PTS-STARTPTS,\
drawbox=x=0:y=0:w=iw:h=ih:color=white@0.88:t=fill:\
enable='eq(n,5)+eq(n,60)+eq(n,180)+eq(n,300)+eq(n,480)'[v]" \
  -map '[v]' -map 1:a \
  -frames:v 625 \
  -c:v libx264 -preset veryfast -crf 28 -pix_fmt yuv420p -g 120 -bf 0 \
  -c:a pcm_s16le -ar 48000 -ac 1 \
  -movflags +faststart \
  "$OUTPUT"

cat >"$MANIFEST" <<'JSON'
{
  "fps_numerator": 60000,
  "fps_denominator": 1001,
  "total_video_frames": 625,
  "audio_end_frame": 500,
  "audio_sample_rate": 48000,
  "pulse_frames": [5, 60, 180, 300, 480],
  "visual_flash_frames": [5, 60, 180, 300, 480]
}
JSON

ffprobe -v error -count_frames \
  -show_entries stream=index,codec_type,codec_name,avg_frame_rate,time_base,duration,nb_frames,nb_read_frames,sample_rate \
  -show_entries format=duration,size \
  -of json \
  "$OUTPUT" >"$FFPROBE_REPORT"

printf 'fixture=%s\nmanifest=%s\nffprobe=%s\n' \
  "$OUTPUT" "$MANIFEST" "$FFPROBE_REPORT"
