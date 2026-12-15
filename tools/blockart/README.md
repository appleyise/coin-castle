# 블록 모형 만들기 (Blender bpy, PC에 Blender 설치 필요 없음)

게임의 모든 모형(`art/block/*.glb`)은 이 폴더의 스크립트로 만든다. 상자(모서리 둥글림)만 쌓는다.

PC(Windows): 저장소 밖 `../blender-venv`에 이미 깔려 있다(2026-12-14). `../blender-venv/Scripts/python tools/blockart/export_all.py art/block`처럼 쓴다. 아래는 새로 까는 법(클라우드 리눅스 기준).

```
python -m venv bvenv && bvenv/bin/pip install bpy pillow    # Blender 5.x를 파이썬 모듈로
bvenv/bin/python tools/blockart/export_all.py art/block      # 모형 30개 → glb (둥근 A안. 끝에 0을 주면 각진 B안)
bvenv/bin/python tools/blockart/preview.py out.png           # 전부 늘어놓고 한 장 렌더
godot --headless --import .                                  # Godot가 새 glb를 읽게
```

- `models.py`: 모형 정의. 단위 m, 발/바닥 가운데가 원점, 앞이 Blender -Y(= Godot +Z). 색은 `PAL`, 재질 이름 = 색 이름.
  `tint`·`tint_dk` 재질은 게임이 종류 색으로 바꾼다(적·병사 옷, 탑 깃발). 이름이 `stone`으로 시작하는 재질은 탑 단계 색이 곱해진다.
- 캐릭터(`king`·`knight`·`boss`)는 부위 노드(hips·head·arm_l·arm_r·leg_l·leg_r)로 나눠 내보낸다. 움직임은 게임 코드(`_block_character`)가 만든다.
- `render.py`·`sheet.py`: 처음 시안(A/B 비교 사진 `docs/research-kenney/blockart/`)을 찍은 스크립트. 시안 때의 models.py 기준이라 지금은 그대로 안 돈다(기록용).
- 이 폴더는 `.gdignore`로 Godot가 읽지 않는다.

## 스토어 대표 그래픽 (1024x500)

```
RX=1024 RY=500 python tools/blockart/icon.py F feature_raw.png          # 그림 (왕·세운 코인·회관·탑·구름)
python tools/blockart/feature_text.py feature_raw.png art/icon/feature_1024x500.png   # 제목(하늘)·문구(오른쪽 아래 풀밭), 글꼴 주아
```

앱 아이콘 (v0.12.4, 그림 속 코인은 `coin_icon` = 선 왕관 새긴 코인):
```
CLOUDS=1 CAMZ=0.95 TOWER=1 TGT=0.05,0.2,0.82 LENS=50 RX=512 RY=512 python tools/blockart/icon.py A icon.png      # 512 (192는 이걸 줄임)
CLOUDS=1 CAMZ=0.95 TOWER=1 TGT=0.05,0.2,0.82 LENS=33.3 RX=432 RY=432 python tools/blockart/icon.py A art/icon/adaptive_bg_432.png
```
