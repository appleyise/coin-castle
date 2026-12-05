#!/bin/sh
# 속도 비교: 대표 판을 봇으로 돌려 프레임 시간을 재고, 기준 파일(tools/perf_baseline.txt)과 비교한다.
# 사용 (coin-castle 폴더, Git Bash):
#   sh tools/perf_check.sh          기준과 비교 (약 2분)
#   sh tools/perf_check.sh --save   지금 값을 새 기준으로 저장 (느려진 게 이유가 있어서 받아들일 때, 또는 PC가 바뀌었을 때)
# 판마다 RUNS번 돌려 가장 빠른 값을 쓴다 (시간은 다른 프로그램 때문에 느려지기만 하므로 최솟값이 가장 덜 흔들린다).
# 판끼리 동시에 돌리면 서로 방해하므로 하나씩 돈다. 시간은 이 PC 기준이라 다른 PC의 기준과는 비교하지 않는다.
#
# 보는 값 (--perf, 강화 3단계, --seed=1):
#   script_ms  프레임당 게임 코드 시간(평균)          +15% 넘게 늘면 경고
#   frame_ms   엔진까지 합친 프레임 시간(평균)        +15% 넘게 늘면 경고
#   script_max 가장 오래 걸린 한 프레임(끊김)          +50% 넘게 늘면 경고
#   nodes      노드 수 최대                             늘면 경고 (적·코인처럼 많아지는 것이 노드로 바뀌었는지)
# Godot 위치. 저장소 밖 폴더(옛 버전 비교용 worktree)에서 돌릴 땐 GODOT=<절대 경로> 로 준다
G="${GODOT:-../Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe}"
STAGES="${STAGES:-1-1 3-5 5-4}"
RUNS="${RUNS:-2}"
BASE="tools/perf_baseline.txt"
NOW="$(mktemp)"

for s in $STAGES; do
  for r in $(seq "$RUNS"); do
    "$G" --headless --path . --fixed-fps 60 -- --stage=$s --bot --quit --upgrades=3 --seed=1 --perf 2>&1 | grep "^PERF"
  done | awk -v s="$s" '
    { for (i = 3; i <= NF; i++) { split($i, kv, "="); v[kv[1]] = kv[2] }
      if (n == 0 || v["script_ms"] < sm) sm = v["script_ms"]
      if (n == 0 || v["frame_ms"] < fm) fm = v["frame_ms"]
      if (n == 0 || v["script_max"] < mx) mx = v["script_max"]
      nodes = v["peak_nodes"]; n++ }
    END { if (n > 0) printf "%s script_ms=%s frame_ms=%s script_max=%s nodes=%s\n", s, sm, fm, mx, nodes
          else printf "%s 실패(PERF 줄이 없음)\n", s }'
done > "$NOW"

VER=$(grep -o 'VERSION := "[^"]*"' main.gd | cut -d'"' -f2)

if [ "$1" = "--save" ] && grep -q "실패" "$NOW"; then
  echo "실패한 판이 있어 기준을 저장하지 않는다:"; grep "실패" "$NOW"; rm -f "$NOW"; exit 1
fi

if [ "$1" = "--save" ]; then
  { echo "# 속도 기준 ($VER, $(date +%Y-%m-%d)). sh tools/perf_check.sh --save 로 다시 만든다"; cat "$NOW"; } > "$BASE"
  cat "$BASE"
  rm -f "$NOW"
  exit 0
fi

if [ ! -f "$BASE" ]; then
  echo "기준 파일이 없다. 먼저: sh tools/perf_check.sh --save"
  cat "$NOW"
  rm -f "$NOW"
  exit 1
fi

echo "속도 비교: 지금 $VER  /  $(head -1 "$BASE" | sed 's/^# //')"
awk '
  function field(line, key,   i, kv, parts, n) {
    n = split(line, parts, " ")
    for (i = 2; i <= n; i++) { split(parts[i], kv, "="); if (kv[1] == key) return kv[2] }
    return ""
  }
  function show(key, limit,   b, c, pct, mark) {
    b = field(base[s], key); c = field($0, key)
    if (b == "" || c == "") return
    pct = (b > 0) ? (c - b) / b * 100 : 0
    mark = (pct > limit) ? "  <- 느려짐" : ""
    if (pct > limit) bad++
    printf "  %-10s %9s -> %9s  (%+5.1f%%)%s\n", key, b, c, pct, mark
  }
  FNR == NR { if ($0 !~ /^#/) base[$1] = $0; next }
  { s = $1
    if (!(s in base)) { print s ": 기준에 없는 판"; next }
    print s
    if (field($0, "script_ms") == "") { print "  실패: PERF 줄이 없다 (게임이 멈췄거나 죽었을 수 있다)"; bad++; next }
    show("script_ms", 15); show("frame_ms", 15); show("script_max", 50)
    b = field(base[s], "nodes"); c = field($0, "nodes")
    printf "  %-10s %9s -> %9s%s\n", "nodes", b, c, (c + 0 > b + 0) ? "  <- 늘어남" : ""
    if (c + 0 > b + 0) bad++ }
  END { print (bad > 0 ? "결과: 확인할 것 " bad "개" : "결과: 기준과 비슷함") }
' "$BASE" "$NOW"
rm -f "$NOW"
