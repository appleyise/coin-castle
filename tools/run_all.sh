#!/bin/sh
# 사용: sh tools/run_all.sh [추가 인자...]   (coin-castle 폴더에서 실행). 모든 스테이지를 동시에 돌린다.
# 일부만: STAGES="3-1 3-2" sh tools/run_all.sh --upgrades=1
G="../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
O="${OUT:-.}/.runs"
mkdir -p "$O"
for s in ${STAGES:-1-1 1-2 1-3 1-4 1-5 2-1 2-2 2-3 2-4 2-5 3-1 3-2 3-3 3-4 3-5 4-1 4-2 4-3 4-4 4-5 5-1 5-2 5-3 5-4 5-5}; do
  (timeout 300 "$G" --headless --path . --fixed-fps 60 -- --stage=$s --bot --quit "$@" 2>&1 | grep "RESULT\|PERF\|ERROR\|SCRIPT" > "$O/r_$s.txt") &
done
wait
cat "$O"/r_*.txt
rm -rf "$O"
