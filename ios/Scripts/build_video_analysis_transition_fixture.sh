#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
  echo "usage: $0 <source-real-video> <output-mp4>" >&2
  exit 64
fi

source_video="$1"
output_video="$2"
if [[ ! -s "$source_video" ]]; then
  echo "missing source video: $source_video" >&2
  exit 66
fi

mkdir -p "$(dirname "$output_video")"
ffmpeg -y -v error -i "$source_video" -filter_complex \
  "[0:v]split=6[v0][v1][v2][v3][v4][v5];\
[v0]trim=start=0:end=2,setpts=PTS-STARTPTS[a0];\
[v1]trim=start=10:end=12,setpts=PTS-STARTPTS[a1];\
[v2]trim=start=20:end=20.25,setpts=PTS-STARTPTS[a2];\
[v3]trim=start=30:end=30.25,setpts=PTS-STARTPTS[a3];\
[v4]trim=start=40:end=42,setpts=PTS-STARTPTS[a4];\
[v5]trim=start=50:end=52,setpts=PTS-STARTPTS[a5];\
[a0][a1][a2][a3][a4]concat=n=5:v=1:a=0[hard0];\
[hard0]settb=AVTB[hard];[a5]settb=AVTB[a5tb];\
[hard][a5tb]xfade=transition=fade:duration=0.1:offset=6.4[vout];\
[0:a]asplit=6[u0][u1][u2][u3][u4][u5];\
[u0]atrim=start=0:end=2,asetpts=PTS-STARTPTS[b0];\
[u1]atrim=start=10:end=12,asetpts=PTS-STARTPTS[b1];\
[u2]atrim=start=20:end=20.25,asetpts=PTS-STARTPTS[b2];\
[u3]atrim=start=30:end=30.25,asetpts=PTS-STARTPTS[b3];\
[u4]atrim=start=40:end=42,asetpts=PTS-STARTPTS[b4];\
[u5]atrim=start=50:end=52,asetpts=PTS-STARTPTS[b5];\
[b0][b1][b2][b3][b4]concat=n=5:v=0:a=1[harda];\
[harda][b5]acrossfade=d=0.1[ao]" \
  -map '[vout]' -map '[ao]' \
  -c:v libx264 -preset fast -crf 18 -pix_fmt yuv420p \
  -c:a aac -b:a 160k -movflags +faststart \
  "$output_video"

ffprobe -v error -show_entries stream=codec_type,avg_frame_rate,duration,nb_frames \
  -show_entries format=duration,size -of json "$output_video"
