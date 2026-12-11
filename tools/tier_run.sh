#!/bin/sh
# v0.88 어려움 사다리 맞추기: 스테이지 x 단계를 봇으로 동시에 돌려 남은 회관 %를 표로 찍는다.
# 사용 (coin-castle 폴더, Git Bash):  TIERS="2 3" STAGES="1-1 1-2" SEEDS="1 2" UPG="--upgrades=5" sh tools/tier_run.sh [--rule=키:값 ...]
# UPG 기본 = 준기님 v0.86 강화(코인2·체력2·베기4·이동2·결제0·기사1·자석2). 한 번에 JOBS개(기본 10)씩
G="${GODOT:-../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
UPG="${UPG:---upg=start_coins:2 --upg=hall_hp:2 --upg=king_hits:4 --upg=king_speed:2 --upg=knights:1 --upg=coin_reach:2}"
STAGES="${STAGES:-1-1 1-2 1-3 1-4 1-5 2-1 2-2 2-3 2-4 2-5 3-1 3-2 3-3 3-4 3-5 4-1 4-2 4-3 4-4 4-5 5-1 5-2 5-3 5-4 5-5}"
TIERS="${TIERS:-1 2 3}"; SEEDS="${SEEDS:-1}"; JOBS="${JOBS:-10}"
TMP=$(mktemp -d); n=0
for s in $STAGES; do for t in $TIERS; do for k in $SEEDS; do
  (timeout 500 "$G" --headless --path . --fixed-fps 60 -- --stage=$s --hard --tier=$t --bot --quit --seed=$k $UPG "$@" 2>&1 | grep RESULT > "$TMP/$s.$t.$k") &
  n=$((n+1)); if [ $((n % JOBS)) -eq 0 ]; then wait; fi
done; done; done
wait
for s in $STAGES; do line="$s"; for t in $TIERS; do
  line="$line  t$t=$(cat "$TMP/$s.$t."* 2>/dev/null | awk '{ for (i = 3; i <= NF; i++) { split($i, kv, "="); v[kv[1]] = kv[2] } split(v["hall"], h, "/"); p += 100 * h[1] / h[2]; n++; if (v["won"] != "true") l++ } END { if (n == 0) print "?"; else printf "%d%s", p / n, (l > 0 ? "(" l "패)" : "") }')"
done; echo "$line"; done
rm -rf "$TMP"
