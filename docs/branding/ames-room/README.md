# Ames Room 스튜디오 로고

**지금 쓰는 것: B7 (2026-12-13 준기님 확정).** Saira Black 입체 사다리꼴 + 글자에 이미지: A 가로획 기울임(에임스 방의 기울어진 바닥), ROOM의 OO는 옆을 훔쳐보는 눈.
SVG는 글자를 도형으로 바꿔 두어 폰트 없이 그대로 보인다.

같은 `B7/` 폴더가 두 곳에 있다. 둘은 똑같이 유지한다(저장소가 따로라 복사본). 고치면 둘 다 고친다.
- `coin-castle/docs/branding/ames-room/B7/`
- `fish-or-fire/assets/ames-room/B7/`

## 파일 (`B7/`)

모양 3가지 × 바탕 3가지. SVG가 원본, PNG는 SVG를 Godot `Image.load_svg_from_string`으로 뽑은 것(파일 이름 끝 숫자 = 폭 px).

| 모양 | 쓰임 | PNG 폭 |
|---|---|---|
| `logo-*` | 2줄(AMES / ROOM) 기본형. 부팅 화면, 썸네일 | 1024 |
| `icon-*` | AR 정사각. 작은 자리(아바타·파비콘 등) | 1024 · 512 · 192 |
| `wide-*` | 가로 1줄. 아주 좁고 넓은 자리에만 | 1600 · 512 |

| 바탕 | 언제 |
|---|---|
| `-transparent` | 어두운 바탕 위에 얹을 때 (청록 틀 + 흰 글자) |
| `-dark` | 검정 `#121417` 바탕 통째 |
| `-light` | 밝은 `#F4F1EA` 바탕 통째 (검정 글자·틀) |

색: 청록 `#3BA7A3`, 검정 `#121417`, 흰색 `#F4F1EA`.

## 최소 크기 (2026-12-14 디자인 리뷰)

로고 안의 이미지(엿보는 눈·기울어진 A)는 작아지면 사라지고 글자도 안 읽힌다.

- `logo`: 폭 **240px 이상**
- `wide`: 폭 **200px 이상**
- 그보다 작은 자리에는 `icon`(폭 64px 이상)을 쓰거나 로고를 넣지 않는다.

그래서 게임 화면 안의 작은 로고는 뺐다: Coin Castle 홈 버전 알약(폭 107px, v0.99), Fish or Fire 상태 창(폭 60px쯤, 2026-12-14).

## 지금 쓰는 곳

| 게임 | 자리 | 파일 |
|---|---|---|
| Coin Castle | 부팅 화면 (`project.godot`의 `boot_splash`) | `art/branding/boot_splash.png` (logo, 1080x1920, 바탕 `#121417`) |
| Fish or Fire | 썸네일 오른쪽 아래 | `assets/thumbnail/thumbnail-*.png`에 그려 넣음 |

## 예전 것 (`old/`)

- `old/B2/`: 2026-12-05 처음 고른 안(Inter Display Black 사다리꼴 원근). 일반 Claude가 만들고 준기님이 B안을 고름
- `old/B5/` (fish-or-fire 쪽에만): B7 직전 안
