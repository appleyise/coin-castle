#!/bin/sh
# 새 Claude 세션이 시작될 때 .claude/settings.json의 SessionStart 훅이 부른다.
# 클라우드가 올린 브랜치, push 안 한 커밋, inbox 새 항목을 알려준다. 아무것도 고치지 않는다.
cd "$(dirname "$0")/.." || exit 0
echo "[세션 시작 점검]"
if timeout 15 git fetch -q --prune origin 2>/dev/null; then :; else echo "- git fetch 실패(인터넷?): 아래 원격 정보는 옛것일 수 있음"; fi
echo "- 지금 브랜치: $(git branch --show-current), 버전: $(grep -m1 'VERSION' main.gd | sed 's/.*"\(.*\)".*/\1/')"
n=0
for b in $(git for-each-ref --format='%(refname:short)' refs/remotes/origin/claude/); do
  if ! git merge-base --is-ancestor "$b" origin/main 2>/dev/null; then
    [ $n -eq 0 ] && echo "- main에 안 합친 클라우드 브랜치:"
    echo "    $b ($(git rev-list --count origin/main.."$b")커밋) $(git log -1 --format='%cd %s' --date=format:%m-%d "$b" | cut -c1-70)"
    n=$((n+1))
  fi
done
[ $n -eq 0 ] && echo "- main에 안 합친 클라우드 브랜치: 없음"
up=$(git rev-parse --abbrev-ref '@{u}' 2>/dev/null)
if [ -n "$up" ]; then
  echo "- push 안 한 커밋: $(git rev-list --count "$up"..HEAD), 원격에만 있는 커밋: $(git rev-list --count HEAD.."$up")"
fi
d=$(git status --porcelain | wc -l | tr -d ' ')
[ "$d" != "0" ] && echo "- 커밋 안 한 파일: ${d}개"
if [ -f docs/inbox.md ]; then
  k=$(sed -n '/^## 새 항목/,/^## 처리함/p' docs/inbox.md | grep -c '^- \[')
  echo "- docs/inbox.md 새 항목: ${k}개"
fi
echo "(위에 알릴 것이 있으면 첫 답에서 준기님께 알린다)"
exit 0
