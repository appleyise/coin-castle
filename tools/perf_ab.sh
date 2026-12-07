#!/bin/sh
# 속도 나란히 재기: 지금 코드와 옛 커밋을 같은 조건에서 번갈아 돌려 판마다 가장 빠른 값을 비교한다.
# perf_check.sh가 "느려짐"을 냈는데 PC가 바빴을 수도 있을 때 쓴다. 둘 다 똑같이 느리면 PC 탓, 지금 것만 느리면 코드 탓.
# 사용 (coin-castle 폴더, Git Bash):
#   sh tools/perf_ab.sh af9d71e                 옛 커밋과 비교 (기본 1-1·3-5, 3번씩, 약 6분)
#   STAGES="3-5" RUNS=5 sh tools/perf_ab.sh HEAD~1
# 옛 커밋은 저장소 밖 임시 폴더에 worktree로 꺼냈다가 끝나면 지운다.
REF="$1"
[ -z "$REF" ] && { echo "사용: sh tools/perf_ab.sh <옛 커밋>"; exit 1; }
G="${GODOT:-$(cd .. && pwd)/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
STAGES="${STAGES:-1-1 3-5}"
RUNS="${RUNS:-3}"
TMPD="$(mktemp -d)"
OLD="$TMPD/old"
OUT="$TMPD/perf.txt"

git worktree add -q "$OLD" "$REF" || { rm -rf "$TMPD"; exit 1; }
(cd "$OLD" && "$G" --headless --path . --import >/dev/null 2>&1)
OLDVER=$(grep -o 'VERSION := "[^"]*"' "$OLD/main.gd" | cut -d'"' -f2)
NOWVER=$(grep -o 'VERSION := "[^"]*"' main.gd | cut -d'"' -f2)

for r in $(seq "$RUNS"); do
  for v in now old; do
    d=.; [ "$v" = old ] && d="$OLD"
    for s in $STAGES; do
      line=$(cd "$d" && "$G" --headless --path . --fixed-fps 60 -- --stage=$s --bot --quit --upgrades=3 --seed=1 --perf 2>&1 | grep "^PERF")
      echo "$v $line" >> "$OUT"
    done
  done
done

git worktree remove --force "$OLD"
git worktree prune

echo "속도 나란히 (가장 빠른 값, 판마다 $RUNS번): 지금 $NOWVER  /  옛 $OLDVER ($REF)"
awk '
  { v = $1; s = $3
    for (i = 4; i <= NF; i++) { split($i, kv, "="); x[kv[1]] = kv[2] }
    k = v SUBSEP s
    if (!(k in fm) || x["frame_ms"] < fm[k]) fm[k] = x["frame_ms"]
    if (!(k in sm) || x["script_ms"] < sm[k]) sm[k] = x["script_ms"]
    stages[s] = 1 }
  END {
    printf "%-5s %22s %22s\n", "판", "frame_ms 지금/옛", "script_ms 지금/옛"
    for (s in stages) {
      d = (fm["old" SUBSEP s] > 0) ? (fm["now" SUBSEP s] / fm["old" SUBSEP s] - 1) * 100 : 0
      mark = (d > 15) ? "  <- 지금 것이 느림" : ""
      if (d > 15) slow++
      printf "%-5s %10s/%-6s(%+.0f%%) %10s/%-6s%s\n", s, fm["now" SUBSEP s], fm["old" SUBSEP s], d, sm["now" SUBSEP s], sm["old" SUBSEP s], mark
    }
    # 마지막 줄은 늘 "결과:"로 시작한다 (perf_check.sh와 같이. 결과를 기다리는 쪽이 이 줄을 본다)
    if (slow > 0) printf "결과: 지금 것이 느린 판 %d개 (코드 탓)\n", slow
    else print "결과: 옛 버전과 비슷함 (느려졌다면 PC 탓)"
  }' "$OUT"
rm -rf "$TMPD"
