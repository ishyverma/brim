#!/bin/zsh
# Joins the parts, gives them their sound, and cuts the short one out of the long one. The chip for films does the writing.
cd ${0:A:h}; mkdir -p films; set -e
calm=(taskpolicy -c utility nice -n 15 ffmpeg -v error -y)
bt=(-color_primaries bt709 -color_trc bt709 -colorspace bt709 -color_range tv)
aac=(-c:a aac -b:a 320k -ar 48000 -movflags +faststart)
hd=(-c:v h264_videotoolbox -b:v 18M -maxrate 24M -bufsize 40M -profile:v high -g 60 -pix_fmt yuv420p $bt $aac)
# The parts are bare pictures without a clock: they get one here, sixty to the second.
for n in {1..8}; do $calm -i work/part-$n.mp4 -c copy -bsf:v h264_mp4toannexb -f h264 -; done |
  $calm -framerate 60 -f h264 -i - -c copy -bsf:v "setts=pts=N/60/TB:dts=N/60/TB:duration=1/60/TB" -video_track_timescale 60000 $bt work/master.mp4
# What X takes is half a gigabyte at most.
$calm -hwaccel videotoolbox -i work/master.mp4 -i work/sound.wav -map 0:v -map 1:a -c:v h264_videotoolbox -b:v 55M -maxrate 64M -bufsize 100M -profile:v high -g 60 -pix_fmt yuv420p $bt $aac films/brim-launch-4k.mp4
$calm -hwaccel videotoolbox -i work/master.mp4 -i work/sound.wav -map 0:v -map 1:a -vf "scale=1920:-2:flags=bicubic" $hd films/brim-launch.mp4
# The short one: from and to, in seconds of the long one. After the tenth second all cuts lie on a beat.
cuts=("0 2.3" "3.6 5.6" "6.42 12.5" "18 20.5" "24.5 26.5" "34 38" "52.75 56.95"); f=""; g=""; n=0
for c in $cuts; do read a b <<< $c; f+="[0:v]trim=$a:$b,setpts=PTS-STARTPTS[v$n];[1:a]atrim=$a:$b,asetpts=PTS-STARTPTS,afade=t=in:d=0.006,afade=t=out:st=$((b-a-0.012)):d=0.012[a$n];"; g+="[v$n][a$n]"; n=$((n+1)); done
$calm -i films/brim-launch.mp4 -i work/sound.wav -filter_complex "$f${g}concat=n=$n:v=1:a=1[v][a]" -map "[v]" -map "[a]" $hd films/brim-short.mp4
