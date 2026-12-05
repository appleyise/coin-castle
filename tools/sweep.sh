#!/bin/sh
# 한 스테이지를 숫자 하나만 바꿔가며 봇으로 3번씩 돌리고 평균 회관 체력을 찍는다.
# 사용 (coin-castle 폴더, Git Bash):  sh tools/sweep.sh 1-2 hp_ramp 10 8 6
# 강화 단계를 주려면:  EXTRA=--upgrades=1 sh tools/sweep.sh ...
# Godot 위치. 저장소 밖 폴더(옛 버전 비교용 worktree)에서 돌릴 땐 GODOT=<절대 경로> 로 준다
G="${GODOT:-../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
STAGE=$1; KEY=$2; shift 2
TMP=$(mktemp -d)
for v in "$@"; do
  for k in 1 2 3; do
    (timeout 300 "$G" --headless --path . --fixed-fps 60 -- --stage=$STAGE --bot --quit --set=$KEY:$v $EXTRA 2>&1 | grep RESULT > "$TMP/$v._$k") &
  done
done
wait
for v in "$@"; do
  cat "$TMP/$v"._* 2>/dev/null | awk -v s="$STAGE" -v key="$KEY" -v v="$v" '
    # 칸 순서가 아니라 이름(won=, hall=, time=)으로 읽는다 (v0.47: 결과 줄에 칸이 늘어도 안 틀리게)
    { for (i = 3; i <= NF; i++) { split($i, kv, "="); val[kv[1]] = kv[2] }
      split(val["hall"], h, "/"); split(val["time"], t, "/")
      hp += h[1]; tt += t[1]; n++; if (val["won"] == "true") w++ }
    END { if (n == 0) { printf "%s %s=%s  실패(RESULT 줄이 없음)\n", s, key, v; exit }
          printf "%s %s=%s  avg_hall=%.0f  wins=%d/%d  avg_time=%.0f\n", s, key, v, hp/n, w, n, tt/n }'
done
rm -rf "$TMP"
