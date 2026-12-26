#!/bin/zsh
# Films Brim itself for the website, with the made-up data of its demos, and puts the films into web/public/films.
#   films.sh              all of them
#   films.sh day focus    only those
#   ONLYTALL=1 films.sh   only the ones for phones
# Needs ffmpeg with x265 and x264, cwebp, a built dist/Brim.app (./build.sh), and leave to record the screen. Only Brim's own
# stage is filmed, a window below the desktop. Everything runs three times slower than it does, and the film three times faster,
# so that not one frame is missed.
set -e
here=${0:A:h}; app=$here/../../dist/Brim.app/Contents/MacOS/Brim; out=$here/../public/films; slow=3
work=${WORK:-$here/films}; mkdir -p $work $out
commons=https://upload.wikimedia.org/wikipedia/commons
typeset -A painting=(
  fuji    "$commons/5/57/Red_Fuji_southern_wind_clear_morning.jpg"
  sierra  "$commons/5/5c/Albert_Bierstadt_-_Among_the_Sierra_Nevada%2C_California_-_Google_Art_Project.jpg"
  wave    "$commons/a/a5/Tsunami_by_hokusai_19th_century.jpg"
  blossom "$commons/8/80/Amandelbloesem_-_s0176V1962_-_Van_Gogh_Museum.jpg"
)
for name url in ${(kv)painting}; do [[ -s $work/$name.jpg ]] || curl -sfA "static-site-build/1.0" -o $work/$name.jpg $url; done

# scene, painting, the screen it is on, what is on the bar, and the same for phones after the size of their film
all=ai,music,apps,focus,pill; few=music,focus,pill
scenes=(
  "day     fuji    1440x810 $all                      460x997 1080x2340 $few"
  "focus   sierra  1200x675 $all                      432x936 1080x2340 $few"
  "music   blossom 1200x675 $all                      432x936 1080x2340 $few"
  "colours wave    1200x675 ai,music,apps,picker,pill 432x936 1080x2340 picker,focus,pill"
  "menus   blossom 1200x675 $all                      660x660 1080x1080 pill"
  "windows wave    1200x675 $all                      700x700 1080x1080 $few"
  "clips   sierra  1200x675 $all                      660x660 1080x1080 $few"
  "apps    fuji    1200x500 $all                      640x480 1080x810  apps,pill"
)
film() { # name scene painting canvas pixels row
  local raw=$work/$1.mov
  $app --demo stage --scene $2 --wallpaper $work/$3.jpg --cover $work/wave.jpg --canvas $4 --pixels $5 --row $6 --slow $slow --out $raw > $work/$1.txt
  grep -q frames $work/$1.txt
}
# Quick again, sixty frames a second, without the moment before anything happens.
even="setpts=PTS/$slow,fps=60,trim=start=0.12,setpts=PTS-STARTPTS"
bt="-color_primaries bt709 -color_trc bt709 -colorspace bt709 -an -movflags +faststart"
hevc() { ffmpeg -v error -y -i $1 -vf "$even,scale=${3}:flags=lanczos:out_color_matrix=bt709,format=yuv420p" -c:v libx265 -preset medium -crf $4 -tag:v hvc1 -x265-params "log-level=error:keyint=-1" ${=bt} $2; }
h264() { ffmpeg -v error -y -i $1 -vf "$even,scale=${3}:flags=lanczos:out_color_matrix=bt709,format=yuv420p" -c:v libx264 -preset slow -crf $4 -profile:v high ${=bt} $2; }
still() { ffmpeg -v error -y -i $1 -vf "$even,scale=${3}:flags=lanczos" -frames:v 1 $work/still.png; cwebp -quiet -q 72 -m 6 $work/still.png -o $2; }

for line in $scenes; do
  read name art screen bar tall points row <<< $line
  (( $# )) && [[ ! " $* " == *" $name "* ]] && continue
  [[ $name == apps ]] && size=3840x1600 || size=3840x2160
  if [[ -z $ONLYTALL ]]; then
  film $name $name $art $screen $size $bar
  hevc $work/$name.mov $out/$name-4k.mp4 3840:-2 ${CRF:-27}
  h264 $work/$name.mov $out/$name.mp4 1920:-2 23
  still $work/$name.mov $out/$name.webp 1920:-2
  rm $work/$name.mov
  fi
  if [[ -n $tall ]]; then
    film $name-tall $name $art $tall $points $row
    hevc $work/$name-tall.mov $out/$name-tall-hevc.mp4 1080:-2 24
    h264 $work/$name-tall.mov $out/$name-tall.mp4 1080:-2 24
    still $work/$name-tall.mov $out/$name-tall.webp 1080:-2
    rm $work/$name-tall.mov
  fi
  ls -la $out/$name* | awk '{print $5, $9}' | sed 's|.*/public/||'
done
