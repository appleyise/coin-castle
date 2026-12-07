# Kenney 에셋 교체 계획 (2026-12-07, 일반 Claude)

준기님 요청: 아트를 Kenney CC0 팩으로 교체. 일반 Claude가 현황·매핑·전후 비교까지 하고,
실제 교체·분위기 보정·검증은 Claude Code가 한다(준기님 결정, CLAUDE.md 역할 나눔).

## 받은 팩 (준기님이 PC `art/kenney/` 아래에 풂, 아직 git에 없음)

| 폴더 | GLB 수 | 비고 |
|---|---|---|
| `art/kenney/kenney_castle-kit/` | 76 | `Models/GLB format/` + `Textures/colormap.png` |
| `art/kenney/kenney_fantasy-town-kit_2.0/` | 167 | 통째 건물 없음. 벽·지붕 조각만 |
| `art/kenney/kenney_nature-kit/` | 329 | GLB가 `Models/GLTF format/`에 있음. 텍스처 없음(재질 색) |
| `art/kenney/kenney_platformer-kit/` | 153 | |

- 넷 다 `License.txt`(CC0) 있음.
- zip을 통째로 풀어 FBX·OBJ·DAE·STL·Previews까지 약 70MB. Godot가 전부 가져오기하므로 GLB·Textures·License만 남기거나 나머지 폴더에 `.gdignore`.

## 전후 비교

`docs/research-kenney/전후비교-탑-회관-집-땅.png`: 왼쪽 둘은 v0.64 실제 화면(`--gallery`, `--droptest`),
오른쪽은 Kenney 조각을 임시로 쌓아 같은 빛으로 찍은 것(색·크기 보정 전).

- 탑: Castle Kit 몸통은 크림색 성탑. 지붕만 얹으면 탑 종류가 안 읽힘(v0.63 "무기가 탑의 정체"와 충돌) → **유지**
- 회관: 사각 탑 1 + 육각 탑 2 조립. 지금 KayKit 성보다 작고 단순 → **유지**
- 집: 벽·지붕 조각으로 1칸·2칸 조립. 잘 맞고 느낌 좋음 → **교체**
- 땅: Nature `ground_grass`는 어두운 청록, 흙길은 가는 줄. `research-ad-art.md`로 맞춘 땅 색보다 못함 → **유지**(코드 평면)

## 교체 대상 (준기님 2026-12-07 "추천대로")

| 지금 | Kenney | 메모 |
|---|---|---|
| 집 1~3채 `HOUSE_MODELS` (KayKit home_A·home_B·tavern) | Fantasy Town 조립: 칸마다 앞 `wall-wood-door`/`wall-wood-window-shutters`, 뒤·옆 `wall-wood`, 위 `roof-gable`(3채째는 `roof-high-gable`), `chimney` | 벽 조각은 1×1 칸의 +x 면(x 0.4~0.5)에 붙어 있어 Y축 0/90/180/270° 돌려 상자를 만든다. 지붕은 칸 위 y=1. 1·2·3채째를 1칸·2칸·2칸(높은 지붕)으로 다르게 |
| 병영 `building_barracks_blue` | Castle 조립 `tower-square-base` + `tower-square-mid-windows` + `tower-square-top-roof` | 미리보기 안 봄. 화면에서 다른 탑과 구분되는지 확인 |
| 울타리 1단계 `fence_wood_straight` | Fantasy Town `fence` 또는 Nature `fence_simple` | 판 시작 말뚝(decisions 12-07 절충안)도 같은 계열로. 후보 `fence_simpleCenter`·`pillar-wood`(미확인) |
| 울타리 2·3단계 `wall_straight` | Castle `wall-half`(돌), `wall`(+지금 금색 틴트) | 회관 울타리 모서리 기둥은 `wall-pillar` |
| 나무 `tree_single_A`·`B`, `trees_A_medium`, `trees_B_small` | Nature `tree_default`·`tree_oak`, `tree_detailed` 2~3개 묶음, `tree_small`/`plant_bushLarge` | Nature 기본 잎색이 어두운 청록이라 땅과 겹치는지 확인 |
| 바위 `rock_single_A`(가장자리 줄 포함) | Nature `rock_largeA~F` | |
| 코인 (코드 원기둥, MultiMesh) | Platformer `coin-gold` | v0.64 크기 유지, 큰 코인 주황·보라 색은 지금처럼 |

유지: 탑 7종(Tower Defense Kit), 회관, 땅·흙길, 왕·기사·보스(KayKit), 쫄몹·병사·화살·포탄(코드 도형). 4개 팩에 맞는 캐릭터 없음.

## 분위기 보정 (준기님 요청)

- 지금: 톤매핑 Filmic(white 2.2), 햇빛 그림자 켜짐(설정 토글 `shadows_on`). 글로우·안개는 꺼짐.
- 할 것: 글로우 켜기(약하게), 톤매핑 Filmic 또는 ACES, 약한 안개. `research-ad-art.md` 1위가 "빛이 너무 세서 하얗게 뜸"이었으니 글로우·ACES로 다시 뜨지 않는지 전후 사진으로 확인.
