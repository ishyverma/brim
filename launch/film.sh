#!/bin/zsh
# Films the real app for the launch film: 4K, every scene on a colour of its own, three times slower than it is so that no
# frame is missed. make.mjs plays them quick again.
#   film.sh             all scenes
#   film.sh day music   only those
here=${0:A:h}; app=$here/../dist/Brim.app/Contents/MacOS/Brim; out=${CLIPS:-$here/clips}; mkdir -p $out
# name     scene     colour screen    what is on the bar          more
scenes=(
  "arrive  arrive    peach  1120x630  apps                        --then music,ai,focus,pill"
  "wave    apps      peach  800x450   apps"
  "day     day       sky    1376x774  ai,music,apps,focus,pill"
  "music   music     coral  800x450   focus,music,notes"
  "focus   focus     night  1120x630  music,focus,pill"
  "menus   menus     teal   1000x563  apps"
  "search  search    sun    800x450   apps,pill                   --type 18%_of_240|timer_>25_min"
  "windows windows   iris   1120x630  music,apps,pill"
  "ai      ai        rose   1120x630  github,ai,focus"
  "github  github    leaf   800x450   focus,github,notes"
  "leet    leetcode  ink    800x450   focus,leetcode,notes"
  "contest contests  wine   1120x630  focus,contests,notes"
  "world   world     teal   800x450   focus,world,notes"
  "screen  screen    iris   1120x630  focus,screen,notes"
  "ports   ports     night  800x450   focus,ports,notes"
  "mac     vitals    sand   800x450   memory,processor,network"
  "pick1   controls  sky    1000x563  music,status,apps"
  "pick2   controls  leaf   1000x563  music,status,apps"
  "pick3   controls  wine   1000x563  music,status,apps"
  "pick4   controls  coral  1000x563  music,status,apps"
)
# The colours are worked out, and the paintings on the cover and in the windows are the ones of the website's films.
[[ -f $here/walls/peach.png ]] || python3 $here/walls.py
for name in fuji wave sierra blossom; do
  [[ -f $here/walls/$name.jpg ]] || cp $here/../web/art/films/$name.jpg $here/walls/ || { echo "run web/art/films.sh first: it fetches the paintings"; exit 1 }
done
for line in $scenes; do
  read name scene colour screen row more <<< $line
  (( $# )) && [[ ! " $* " == *" $name "* ]] && continue
  extra=(${=more}); extra=("${extra[@]//_/ }")
  $app --demo stage --scene $scene --look wallpaper --wallpaper $here/walls/$colour.png --cover $here/walls/wave.jpg --canvas $screen --pixels 3840x2160 --row $row --slow 3 --out $out/$name.mov "${extra[@]}" > $out/$name.txt 2>&1
  sleep 1
  echo $name $(tail -1 $out/$name.txt)
done
