#!/bin/zsh
# Promo-style cut of the RESUB1206 review recording.
# Sources: ../mezz.mp4 (take1, 1920x1440@30) and ../mezz2.mp4 (take2, playback).
set -e
cd "${0:A:h}"
R=..
F=/System/Library/Fonts/SFNS.ttf
T=t
ACC=0x5CE1E6
rm -rf seg; mkdir -p seg

# caption: accent step label + white line in a dark band near the bottom of the frame
cap() { # $1 step label  $2 caption file
  print -r -- "drawbox=x=0:y=1150:w=iw:h=170:color=black@0.72:t=fill,drawtext=fontfile=${F}:text='$1':fontcolor=${ACC}:fontsize=34:x=(w-text_w)/2:y=1172,drawtext=fontfile=${F}:textfile=${T}/$2:fontcolor=white:fontsize=60:x=(w-text_w)/2:y=1222"
}
badge() { # $1 speed text
  print -r -- "drawbox=x=1700:y=70:w=180:h=76:color=${ACC}@0.95:t=fill,drawtext=fontfile=${F}:text='$1':fontcolor=black:fontsize=46:x=1790-text_w/2:y=86"
}
fade="fade=t=in:st=0:d=0.25"

# name src start end speed filters
seg() {
  local n=$1 src=$2 ss=$3 to=$4 sp=$5 vf=$6
  ffmpeg -v error -y -ss $ss -to $to -i $src -vf "setpts=PTS/$sp,fps=30,$vf" -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -an seg/$n.mp4
}

card() { # name duration filters
  ffmpeg -v error -y -f lavfi -i "color=c=0x0B0D10:s=1920x1440:r=30:d=$2" -vf "$3" -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p seg/$1.mp4
}

card 00_intro 3.2 "drawtext=fontfile=${F}:textfile=${T}/title.txt:fontcolor=white:fontsize=170:x=(w-text_w)/2:y=560,drawtext=fontfile=${F}:textfile=${T}/sub.txt:fontcolor=${ACC}:fontsize=60:x=(w-text_w)/2:y=780,fade=t=in:st=0:d=0.5,fade=t=out:st=2.8:d=0.4"

# 1 Home -> built-in sample (blur the project-location line while Home is visible)
seg 01_home $R/mezz.mp4 5.0 11.0 1 "split[a][b];[b]crop=520:40:160:290,boxblur=8:4[bl];[a][bl]overlay=160:290:enable='lt(t,4.2)',$(cap 'STEP 1' c1.txt),$fade"
# 2 Playback (take2)
seg 02_play $R/mezz2.mp4 0.6 10.6 1 "$(cap 'STEP 2' c2.txt),$fade"
# 3 Tap a line, open the editor
seg 03_edit $R/mezz.mp4 92.5 96.5 1 "$(cap 'STEP 3' c3.txt),$fade"
# 4 Typing, sped up
seg 04_type $R/mezz.mp4 96.5 152.0 10 "$(cap 'STEP 3' c3.txt),$(badge '10×')"
# 5 Close editor -> export menu
seg 05_export $R/mezz.mp4 152.0 166.0 1.4 "$(cap 'STEP 4' c6.txt),$fade"
# 6 Add a video from Photos
# 7 Auto Caption panel
seg 07_ac $R/mezz.mp4 222.3 231.5 1.6 "$(cap 'STEP 5' c7.txt),$fade"
# 8 Auto Caption running, sped up
seg 08_run $R/mezz.mp4 231.5 235.5 1 "$(cap 'STEP 5' c9.txt)"

card 99_outro 4.0 "drawtext=fontfile=${F}:textfile=${T}/title.txt:fontcolor=white:fontsize=150:x=(w-text_w)/2:y=520,drawtext=fontfile=${F}:textfile=${T}/out2.txt:fontcolor=${ACC}:fontsize=56:x=(w-text_w)/2:y=730,drawtext=fontfile=${F}:textfile=${T}/out3.txt:fontcolor=0x9AA0A6:fontsize=40:x=(w-text_w)/2:y=830,fade=t=in:st=0:d=0.5"

ls seg/*.mp4 | sed 's/^/file /' > list.txt
ffmpeg -v error -y -f concat -safe 0 -i list.txt -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart FINALiER_review_recording_387_edit.mp4
ffprobe -v error -show_entries format=duration,size -of default=nw=1 FINALiER_review_recording_387_edit.mp4
