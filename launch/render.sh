#!/bin/zsh
# The whole film in 4K, in parts and with rests between them, so that the Mac stays free for whoever works on it.
cd ${0:A:h}; mkdir -p work
parts=("1 0 5" "2 5 10" "3 10 18" "4 18 28" "5 28 35" "6 35 42.5" "7 42.5 50" "8 50 57")
for part in $parts; do
  read n from to <<< $part
  (( $# )) && [[ ! " $* " == *" $n "* ]] && continue
  taskpolicy -c utility nice -n 15 node make.mjs --from $from --to $to --out work/part-$n.mp4 | tail -1 || exit 1
  sysctl -n vm.swapusage; sleep 8
done
