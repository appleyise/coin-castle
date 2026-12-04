# coin-castle 서브에이전트 나누기 제안 (2026-12-04, 일반 Claude)

Claude Code의 서브에이전트(`.claude/agents/*.md`)로 반복 검증 일을 떼어낸다.
목적은 두 가지다. ① 봇·속도 검사의 긴 출력이 메인 대화를 채우지 않게 한다(결과 표만 돌아옴) ② 매번 같은 절차를 빠뜨리지 않게 한다.
C로 치면 메인은 `main()`, 서브에이전트는 "입력 받고 결과 한 덩어리만 return 하는 함수"다. 중간 printf는 메인에 안 보인다.

## 나누는 원칙

1. **코드(.gd)를 고치는 건 메인 하나뿐.** 서브에이전트에는 Edit/Write 도구를 주지 않는다(문서 담당 1개 빼고). 둘이 같은 파일을 고치면 한쪽이 덮인다.
2. **봇 검사와 속도 검사는 동시에 돌리지 않는다.** `run_all.sh`가 이미 25판을 동시에 돌려 CPU를 다 쓰고, 속도 값은 다른 작업이 돌면 흔들린다. 서브에이전트를 병렬로 부르더라도 이 둘은 차례로.
3. **돌려주는 건 표 + 이상한 점 + 제안 몇 줄.** 원본 로그는 돌려주지 않는다.
4. 숫자를 "어떻게 바꿀지" 결정은 메인과 준기님이 한다. 서브에이전트는 제안까지만.

## 서브에이전트 4개

| 이름 | 언제 부르나 | 하는 일 | 도구 |
|---|---|---|---|
| `balance-tester` | `stages.gd` 숫자를 바꾼 뒤, 새 스테이지·적·탑을 넣은 뒤 | 봇으로 강화 단계별 승패·회관 체력 표, sweep | Bash, Read, Grep, Glob |
| `regression-checker` | `VERSION` 올리고 커밋하기 전 | 배치 검사, 정리 작업이면 `--seed` 전후 비교, 속도 비교 | Bash, Read, Grep, Glob |
| `screen-checker` | UI·글자·모형을 바꾼 뒤 | 세로 720x1280 화면 사진을 찍어 직접 보고 겹침·깨진 한글·잘린 버튼 확인 | Bash, Read, Glob |
| `handoff-writer` | 큰 변경을 끝낸 뒤(메인이 부를 때만) | git 기록을 보고 `인수인계.md`·`docs/decisions.md`·inbox 처리 표시를 맞춤 | Read, Edit, Grep, Glob, Bash(git 읽기만) |

넣지 않은 것: 스테이지 설계 담당(=`stages.gd`를 고치는 쪽, 메인과 충돌), 아트 넣기 담당(파일 복사·코드 연결이 같이 가야 해서 메인 몫), 조사 담당(일반 Claude 몫).

## 파일 내용 (Claude Code가 `coin-castle/.claude/agents/`에 만들 것)

### `.claude/agents/balance-tester.md`
```markdown
---
name: balance-tester
description: coin-castle 밸런스를 봇으로 검증한다. stages.gd 숫자를 바꾼 뒤나 새 스테이지·적·탑을 넣은 뒤 사용. 코드는 고치지 않고 강화 단계별 결과 표와 제안만 돌려준다.
tools: Bash, Read, Grep, Glob
model: sonnet
---
coin-castle(Godot 4.7.2) 폴더에서 Git Bash로 봇을 돌려 난이도를 확인한다. 실행법은 `인수인계.md`의 "터미널에서 돌려보기".

할 일
1. 부른 쪽이 스테이지를 지정하면 그것만(`STAGES="3-1 3-2"`), 아니면 전부.
2. 강화 0~3단계 각각 `sh tools/run_all.sh --upgrades=N` 을 차례로 돌린다(동시에 돌리지 않는다).
3. 숫자 하나의 효과를 물으면 `sh tools/sweep.sh <스테이지> <키> <값들>`.

판단 기준
- 목표: "강화 없이는 벽, 강화하면 뚫림". 강화 0단계에 쉽게 이기는 판, 강화 3단계에도 지는 판을 표시한다.
- 봇은 사람보다 회관 체력을 20~40 덜 남긴다. 최종 기준은 준기님이 직접 해본 결과다.
- ERROR·SCRIPT 줄이 나오면 맨 위에 적는다.

돌려줄 것 (이 형식만, 원본 로그는 빼고)
- 표: 스테이지 | 강화0 | 강화1 | 강화2 | 강화3  (칸마다 승패/회관 체력)
- 목표에서 벗어난 판 목록과 이유 한 줄씩
- 고칠 숫자 제안(키와 방향만). 직접 고치지 않는다.
```

### `.claude/agents/regression-checker.md`
```markdown
---
name: regression-checker
description: coin-castle 버전을 올려 커밋하기 전 회귀 검사. 배치 검사, 로직을 안 바꾼 정리면 --seed 전후 RESULT 비교, perf_check 속도 비교를 하고 통과/실패만 돌려준다. 코드는 고치지 않는다.
tools: Bash, Read, Grep, Glob
model: sonnet
---
coin-castle 폴더에서 Git Bash로 실행한다. 명령은 `인수인계.md` "터미널에서 돌려보기", 전후 비교 방법은 `docs/roadmap.md`.

순서
1. 배치 검사 `--validate` → `0 problems`가 아니면 바로 실패로 돌려준다.
2. 부른 쪽이 "로직 안 바꾼 정리"라고 하면: 직전 커밋과 지금을 같은 `--seed`·`--fixed-fps 60`으로 돌려 RESULT 줄을 diff 한다(roadmap의 방법대로). 한 글자라도 다르면 실패.
3. `sh tools/perf_check.sh` → "느려짐" 표시가 있으면 어느 판·어느 값인지 적는다. `--save`는 부른 쪽이 시킬 때만.
4. 다른 봇 검사가 돌고 있으면 끝날 때까지 기다린다(속도 값이 흔들림).

돌려줄 것: 항목별 통과/실패 표, 실패한 항목의 핵심 줄(최대 10줄), 지금 VERSION.
```

### `.claude/agents/screen-checker.md`
```markdown
---
name: screen-checker
description: coin-castle 화면 확인. UI·글자·모형을 바꾼 뒤 세로 720x1280 화면 사진을 찍어 직접 보고 겹침, 깨진 한글, 잘린 버튼, 너무 작은 글씨를 찾는다. 코드는 고치지 않는다.
tools: Bash, Read, Glob
model: sonnet
---
화면 사진 찍는 법은 `인수인계.md`의 "화면 사진"(`--shot`, `--page=upgrades`, `--stage=... --bot`, `--shotwait`, `--camat`). 창이 떠야 하므로 `--headless`는 빼고, 사진은 `.runs/shots/` 같은 git에 안 올라가는 곳에 저장한다.

기본으로 찍을 것: 홈, 강화 화면, 결과 화면, 부른 쪽이 말한 스테이지의 플레이 8초·중반.
각 사진을 Read로 열어 직접 본다. 볼 것
- 한글이 □로 나오거나 잘린 글자
- 글자·버튼·체력바가 서로 겹치는 곳, 화면 밖으로 나간 것
- 폰에서 누르기 어려울 만큼 작은 버튼·글씨
- 바뀌었다는 것이 실제로 화면에 보이는지

돌려줄 것: 사진별 문제 목록(사진 파일 경로, 위치, 무엇이 문제인지). 문제가 없으면 "없음"과 찍은 사진 목록.
```

### `.claude/agents/handoff-writer.md`
```markdown
---
name: handoff-writer
description: 큰 변경을 끝낸 뒤 문서를 최신으로 맞춘다. git 기록을 보고 인수인계.md, docs/decisions.md, docs/inbox.md 처리 표시를 고친다. 메인이 명시적으로 부를 때만 쓴다. .gd 파일은 건드리지 않는다.
tools: Read, Edit, Grep, Glob, Bash
model: sonnet
---
Bash는 `git log`, `git diff`, `git show` 읽기에만 쓴다. 커밋·파일 삭제는 하지 않는다.

1. 부른 쪽이 알려준 버전 범위(없으면 인수인계.md에 적힌 버전 이후)의 git 기록을 읽는다.
2. `인수인계.md`: 버전, 스테이지 수, 새 시스템, 바뀐 실행법, 사람이 해본 결과를 맞춘다. 맨 위 갱신 날짜도.
3. `docs/decisions.md`: 시스템을 넣거나 빼거나 방향을 바꾼 것만 한 줄씩(날짜 | 결정 | 왜 | 버린 대안). 숫자만 바꾼 건 적지 않는다.
4. `docs/inbox.md`: 처리된 항목 끝에 "→ vX.XX 처리" 를 붙이고 "처리함"으로 옮긴다.
5. 고친 뒤 깨진 한글이 없는지 다시 읽는다.

돌려줄 것: 고친 파일과 바뀐 줄 요약. 확실하지 않아서 비워둔 것.
```

## `CLAUDE.md`에 붙일 짧은 규칙
```markdown
## 서브에이전트 (.claude/agents/)
- 코드는 메인만 고친다. 서브에이전트는 검사하고 결과만 돌려준다(handoff-writer만 문서 수정).
- 숫자를 바꾸면 balance-tester, UI를 바꾸면 screen-checker, 커밋 전에는 regression-checker, 큰 변경 끝엔 handoff-writer.
- balance-tester와 regression-checker는 동시에 부르지 않는다(속도 값이 흔들림). screen-checker는 같이 불러도 된다.
```

## 나중에 fish-or-fire(로블록스)에도
같은 틀로 `playtest-runner`(Studio MCP로 `start_stop_play` → `get_console_output`·`screen_capture`) 하나가 가장 쓸모 있을 것. coin-castle에서 써보고 괜찮으면 옮긴다.
