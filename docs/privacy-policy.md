# 개인정보처리방침 초안 (Coin Castle, v0.97 코드 기준)

*2026-12-14 PC Claude Code 작성. 준기님이 확인하기 전 초안이다. 공개 주소(GitHub Pages·노션 공개 페이지 등)에 올린 뒤 그 주소를 Play Console "앱 콘텐츠 → 개인정보처리방침"에 넣는다.*

## 코드에서 확인한 사실 (초안의 근거)

| 항목 | 내용 | 코드 |
|---|---|---|
| 기기 ID | 처음 켤 때 앱이 만드는 무작위 12자리 16진수. 폰 고유번호(IMEI·광고 ID 등)가 아니다 | `main.gd` `device_id` (Crypto 난수) |
| 닉네임 | 처음 켤 때 사용자가 직접 입력, 설정에서 바꿈 | `main.gd` `_show_nickname_dialog` |
| 판 기록 | 판 시각, 버전, 스테이지, 모드, 결과, 별, 회관 체력, 버틴 초, 처치 수, 남은 코인, 보석, 집, 탑, 강화 단계 | `tools/sheet_log.gs` KEYS |
| 켠 기록 | 게임을 켠 날짜·시각과 버전, 하루 한 번 (v0.19.0) | `main.gd` `_log_open` |
| 보내는 곳 | 개발자의 구글 시트(Apps Script 웹 앱), HTTPS | `game_base.gd` `LOG_URL` |
| 지금 상태 | **v0.9.1 Test(2026-12-14)부터 `LOG_URL`이 들어가 보낸다.** 봇·테스트 판(`test_mode`)은 안 보낸다 | `game_base.gd` `LOG_URL` |
| 그 밖 | 광고·분석 SDK·위치·연락처·사진 접근 없음. 저장은 폰 안 `user://save.cfg` | |

정할 것: 공개 출시 빌드에도 판 기록 전송을 켤지(켜면 아래 방침, 끄면 "수집 없음" 판으로 훨씬 짧아진다).

---

## Coin Castle 개인정보처리방침

시행일: 2026년 __월 __일
개발자: Ames Room (연락처: amesroom.games@gmail.com)

**1. 수집하는 정보**
Coin Castle(이하 "게임")은 게임 밸런스를 맞추기 위해 다음 정보만 수집합니다.
- 닉네임: 게임을 처음 켤 때 직접 입력한 이름 (실명을 넣지 않아도 됩니다)
- 기기 ID: 게임이 처음 실행될 때 무작위로 만든 번호. 휴대폰 고유번호나 광고 ID가 아닙니다.
- 플레이 기록: 판을 끝낸 시각, 게임 버전, 스테이지, 결과(승패·별·점수), 강화 단계 같은 게임 안의 기록

이름(실명), 전화번호, 이메일, 위치, 연락처, 사진 등은 수집하지 않습니다. 광고나 분석 도구를 쓰지 않습니다.

**2. 이용 목적**
스테이지 난이도와 보상을 조정하는 데만 씁니다.

**3. 보관과 전송**
정보는 인터넷이 연결될 때 암호화된 연결(HTTPS)로 개발자의 Google 스프레드시트에 저장됩니다. Google은 저장 공간을 제공하는 업체로서만 정보를 다룹니다. 그 밖의 제3자에게 팔거나 제공하지 않습니다.
게임 진행 상황(보석, 강화, 별)은 휴대폰 안에만 저장되고 전송되지 않습니다.

**4. 보관 기간과 삭제**
수집한 기록은 게임 서비스를 하는 동안 보관하고, 서비스를 끝내면 지웁니다. 기록 삭제를 원하시면 닉네임과 함께 amesroom.games@gmail.com으로 요청해 주세요. 확인 후 지체 없이 지웁니다. 게임을 지우면 휴대폰 안의 진행 상황도 함께 지워집니다.

**5. 어린이**
이 게임은 만 13세 미만 어린이를 대상으로 하지 않으며, 어린이의 정보를 알고 수집하지 않습니다.

**6. 변경**
이 방침이 바뀌면 이 페이지에 알립니다.

---

## Coin Castle Privacy Policy (English)

Effective date: ____, 2026
Developer: Ames Room (contact: amesroom.games@gmail.com)

**1. What we collect.** To balance the game, Coin Castle collects only: (a) a nickname you type in when you first start the game (it does not need to be your real name); (b) a random ID the game creates on first launch (not your phone's hardware ID or advertising ID); (c) gameplay records such as time a stage ended, game version, stage, result (win/loss, stars, score) and upgrade levels. We do not collect your real name, phone number, email, location, contacts or photos. We use no advertising or analytics SDKs.

**2. Why.** Only to tune stage difficulty and rewards.

**3. Storage and sharing.** Data is sent over an encrypted connection (HTTPS) to the developer's Google Sheets, when the device is online. Google acts only as a storage provider. We do not sell or share data with any other third party. Your game progress (gems, upgrades, stars) stays on your phone and is not sent.

**4. Retention and deletion.** Records are kept while the game is offered and deleted when it ends. To delete your records, email amesroom.games@gmail.com with your nickname; we will delete them promptly. Uninstalling the game removes the progress stored on your phone.

**5. Children.** The game is not directed to children under 13, and we do not knowingly collect their data.

**6. Changes.** Changes to this policy will be posted on this page.
