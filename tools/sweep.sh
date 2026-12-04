#!/bin/sh
# 한 스테이지를 숫자 하나만 바꿔가며 봇으로 3번씩 돌리고 평균 회관 체력을 찍는다.
# 사용 (coin-castle 폴더, Git Bash):  sh tools/sweep.sh 1-2 hp_ramp 10 8 6
# 강화 단계를 주려면:  EXTRA=--upgrades=1 sh tools/sweep.sh ...
G="../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
STAGE=$1; KEY=$2; shift 2
TMP=$(mktemp -d)
for v in "$@"; do
  for k in 1 2 3; do
    (timeout 300 "$G" --headless --path . --fixed-fps 60 -- --stage=$STAGE --bot --quit --set=$KEY:$v $EXTRA 2>&1 | grep RESULT > "$TMP/$v._$k") &
  done
done
wait
for v in "$@"; do
  cat "$TMP/$v"._* | awk -v s="$STAGE" -v key="$KEY" -v v="$v" '{
    split($5, h, "[=/]"); split($6, t, "[=/]"); hp += h[2]; n++; if ($3 == "won=true") w++; tt += t[2] }
    END { printf "%s %s=%s  avg_hall=%.0f  wins=%d/%d  avg_time=%.0f\n", s, key, v, hp/n, w, n, tt/n }'
done
rm -rf "$TMP"
