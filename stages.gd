extends RefCounted
## 스테이지·탑·적 데이터. 로직은 없고 숫자와 좌표만 있다.
## 맵 모양, 난이도, 탑 성능, 영구 강화를 바꾸려면 이 파일만 고치면 된다.
## 새 탑·새 적도 대부분 여기에 한 덩어리를 더하면 된다 (아래 각 표의 설명 참고).
##
## 좌표계: x = 좌우(+가 오른쪽), z = 앞뒤(-가 화면 위쪽, +가 화면 아래쪽).
## 세로 화면 기준으로 적은 위에서 내려오고 마을 회관은 아래에 있다.

# ───────────── 탑 종류 ─────────────
# label     칸 위에 뜨는 이름
# color     탑 지붕 색 / 탄 색
# reach     사거리
# interval  1단계 발사 간격(초),  interval_step  단계마다 빨라지는 양
# blast     착탄 지점에서 피해가 들어가는 반지름
# damage    1단계 피해. 실제 피해 = damage x 단계 + (전체 강화 횟수)
# boss_mult 보스에게만 곱해지는 배수
# fly / arc 탄이 날아가는 시간(초) / 포물선 높이,  shot_size  탄 크기
#
# 아래는 없으면 기본값을 쓰는 것들 (탑의 "성격"을 정한다. main.gd는 탑 이름을 보지 않고 이 값만 본다)
# mode      "shot"(기본: 탄을 쏜다) / "chain"(탄 없이 가까운 적 chain마리를 지진다) /
#           "coins"(쏘지 않고 코인 coins개를 떨군다) / "soldiers"(병사가 나와 싸운다)
# first     먼저 노리는 적: "boss"(보스) / "big"(거인·보스). 없으면 가장 가까운 적
# shot_shape  "arrow"면 화살 모양 탄, 없으면 공 모양
# shoot_pitch 쏘는 소리 높낮이 배수 (기본 1)
# 착탄: hit_flash 섬광 색(hit_flash_scale = blast의 몇 배, 기본 1) · hit_ring 바닥에 퍼지는 고리 색(hit_ring_scale)
#       hit_shake 화면 흔들림 · hit_pitch 터지는 소리 높낮이 · burn = true면 불바닥을 남긴다 · slow = true면 느리게 한다
# 겉모양 (v0.88 블록 모형, art/block/): body = 탑 모형 파일. "tint" 재질(깃발·지붕)은 color로, 돌 재질은 단계 색으로 칠한다.
#           body 대신 building = 건물 모형 하나(병영). 단계가 오르면 커지기만 한다
# branches (v0.76 시험) = 2단계 → 3단계 강화를 둘 중 하나로 고른다. 탑 앞에 칸 두 개가 뜨고, 한쪽을 다 내면 다른 쪽은 사라진다.
#           [{label 이름, icon 칸 아이콘, mult {키: 곱할 값}, add {키: 더할 값}}, ...]. 키는 위 성능 값(interval·blast·damage 등)
# icon = 칸·HUD에 쓰는 기호 그림 이름 (main.gd _draw_symbol: arrow·bomb·flame·snow·rock·bolt·bag·shield). 동그라미 바탕은 color
const TOWERS := {
	"arrow": {
		"label": "화살", "icon": "arrow", "color": Color(0.30, 0.45, 0.85),
		"reach": 9.0, "interval": 0.8, "interval_step": 0.1,
		"blast": 1.2, "damage": 1, "boss_mult": 3,
		"fly": 0.30, "arc": 2.2, "shot_size": 1.0,
		"first": "boss", "shot_shape": "arrow", "hit_flash": Color(1.0, 0.55, 0.1, 0.9),
		"body": "block/tower_arrow.glb",
		"branches": [   # v0.76 시험: 3단계로 올릴 때 둘 중 하나
			{"label": "연사", "icon": "rate", "mult": {"interval": 0.6, "interval_step": 0.6}},
			{"label": "큰 화살", "icon": "attack", "mult": {"blast": 1.8}, "add": {"damage": 1}},
		],
	},
	"cannon": {   # 느리지만 넓게 터진다. 줄을 뭉텅이로 지운다
		"label": "대포", "icon": "bomb", "color": Color(0.25, 0.25, 0.30),
		"reach": 11.0, "interval": 1.9, "interval_step": 0.2,
		"blast": 2.6, "damage": 2, "boss_mult": 1,
		"fly": 0.50, "arc": 4.0, "shot_size": 0.45,
		"shoot_pitch": 0.6, "hit_pitch": 0.6, "hit_shake": 0.2,
		"hit_flash": Color(1.0, 0.5, 0.1, 0.9), "hit_ring": Color(1.0, 0.9, 0.5, 0.5), "hit_ring_scale": 1.5,
		"body": "block/tower_cannon.glb",
		"branches": [
			{"label": "빠른 장전", "icon": "rate", "mult": {"interval": 0.6, "interval_step": 0.6}},
			{"label": "큰 폭발", "icon": "attack", "mult": {"blast": 1.5, "hit_ring_scale": 1.5}},
		],
	},
	"fire": {     # 떨어진 자리에 불바닥이 남아 지나가는 적을 계속 태운다
		"label": "화염", "icon": "flame", "color": Color(1.0, 0.45, 0.10),
		"reach": 8.0, "interval": 2.6, "interval_step": 0.2,
		"blast": 2.0, "damage": 1, "boss_mult": 1,
		"fly": 0.45, "arc": 3.0, "shot_size": 0.38,
		"burn": true, "hit_pitch": 1.3, "hit_flash": Color(1.0, 0.4, 0.05, 0.9), "hit_flash_scale": 0.8,
		"body": "block/tower_fire.glb",
		"branches": [   # v0.29.0: 후반 코인 쓸 곳 (준기님: 갈래 없는 탑에도)
			{"label": "센 불", "icon": "attack", "add": {"damage": 1}},
			{"label": "넓은 불", "icon": "flame", "mult": {"blast": 1.5, "hit_flash_scale": 1.5}},
		],
	},
	"frost": {    # 피해는 약하지만 맞은 적을 2.5초간 느리게 한다
		"label": "얼음", "icon": "snow", "color": Color(0.45, 0.85, 1.0),
		"reach": 8.0, "interval": 1.4, "interval_step": 0.1,
		"blast": 2.4, "damage": 1, "boss_mult": 1,
		"fly": 0.35, "arc": 2.0, "shot_size": 0.32,
		"slow": true, "hit_pitch": 1.6,
		"hit_flash": Color(0.6, 0.9, 1.0, 0.8), "hit_ring": Color(0.8, 0.95, 1.0, 0.5), "hit_ring_scale": 1.2,
		"body": "block/tower_frost.glb",
		"branches": [
			{"label": "빠른 냉기", "icon": "rate", "mult": {"interval": 0.6, "interval_step": 0.6}},
			{"label": "넓은 냉기", "icon": "snow", "mult": {"blast": 1.5, "hit_ring_scale": 1.5}},
		],
	},
	"catapult": { # 월드 3. 사거리가 아주 길고 크게 터진다. 거인·보스를 먼저 노린다
		"label": "투석기", "icon": "rock", "color": Color(0.55, 0.42, 0.30),
		"reach": 16.0, "interval": 3.2, "interval_step": 0.3,
		"blast": 3.2, "damage": 3, "boss_mult": 2,
		"fly": 0.90, "arc": 7.0, "shot_size": 0.70,
		"first": "big", "shoot_pitch": 0.45, "hit_pitch": 0.45, "hit_shake": 0.3,
		"hit_flash": Color(0.85, 0.65, 0.40, 0.9), "hit_ring": Color(0.75, 0.65, 0.55, 0.5), "hit_ring_scale": 1.4,
		"body": "block/tower_catapult.glb",
		"branches": [
			{"label": "큰 바위", "icon": "attack", "mult": {"blast": 1.3, "hit_ring_scale": 1.3}, "add": {"damage": 2}},
			{"label": "빠른 투석", "icon": "rate", "mult": {"interval": 0.6, "interval_step": 0.6}},
		],
	},
	"lightning": { # 월드 4. 탄이 없다. 사거리 안의 가까운 적 (chain + 단계 - 1)마리를 한 번에 지진다
		"label": "번개", "icon": "bolt", "color": Color(0.70, 0.60, 1.0),
		"reach": 9.0, "interval": 1.8, "interval_step": 0.15,
		"blast": 0.0, "damage": 1, "boss_mult": 2, "chain": 3,
		"fly": 0.0, "arc": 0.0, "shot_size": 0.0, "mode": "chain",
		"body": "block/tower_lightning.glb",
		"branches": [
			{"label": "긴 사슬", "icon": "bolt", "add": {"chain": 3}},
			{"label": "센 번개", "icon": "attack", "add": {"damage": 1}},
		],
	},
	"treasury": { # 월드 5. 쏘지 않는다. interval초마다 발밑에 코인 (coins + 단계 - 1)개를 떨군다
		"label": "금고", "icon": "bag", "color": Color(1.0, 0.80, 0.20),
		"reach": 0.0, "interval": 6.0, "interval_step": 0.0,
		"blast": 0.0, "damage": 0, "boss_mult": 1, "coins": 3,
		"fly": 0.0, "arc": 0.0, "shot_size": 0.0, "mode": "coins",
		"body": "block/tower_treasury.glb",
	},
	"barracks": { # 쏘지 않는다. 파란 병사가 나와서 근처 적과 직접 싸운다 (단계마다 3명)
		"label": "병영", "icon": "shield", "color": Color(0.20, 0.45, 0.95),
		"reach": 8.0, "interval": 0.0, "interval_step": 0.0,
		"blast": 0.0, "damage": 1, "boss_mult": 2,
		"fly": 0.0, "arc": 0.0, "shot_size": 0.0, "mode": "soldiers",
		"building": "block/barracks.glb",
	},
}

# ───────────── 적 종류 ─────────────
# speed    이동 속도 (m/s)
# hp_mult  체력 배수. 실제 체력 = 그 시점 쫄몹 체력 x hp_mult (올림)
# shape    모양 배수 (좌우, 높이, 앞뒤). 보병이 (1,1,1)
# color    몸통 색 (투구는 helmet이 없으면 몸통 색을 어둡게 한 것)
# extra    모형에 덧붙는 것: "shield" 방패 / "cavalry" 말 / "club" 몽둥이 / "staff" 지팡이 (main.gd의 _pawn_mesh)
# hall_dmg 회관에 닿았을 때 깎는 체력 (없으면 1)
#
# 나오는 방식 (spawn). 스테이지에는 "<key>_from" 같은 이름으로 숫자를 적는다. 그 숫자가 없는 스테이지에는 안 나온다.
#   없음      기본 줄. 한 줄에 3마리씩 계속 나온다 (보병)
#   "row"     <key>_from초부터, <key>_every줄마다 한 줄이 이 적의 줄이 된다. row_phase = 몇 번째 줄인지(나머지).
#             두 종류가 같은 줄에 겹치면 이 표에서 아래에 있는 쪽이 이긴다
#   "timed"   <key>_from초부터, <key>_gap초마다 열린 길 하나에 <key>_count마리(없으면 1). spacing = 앞뒤 간격, jitter = 좌우로 흩어지는 폭
#
# 성질: big = true면 투석기가 먼저 노린다 · heals = true면 HEAL_EVERY초마다 주변 HEAL_RADIUS 안의 적(보스 빼고) 체력을 가득 채운다
#       split_into = 쓰러지면 그 자리에서 이 종류 한 줄(3마리)로 갈라진다
# 왕은 항상 보병을 한 방에 잡는다. 방패병은 3번, 기병은 2번, 거인은 10번 쳐야 한다.
# 순서를 바꾸면 봇을 --seed로 돌린 결과가 달라진다 (난수를 쓰는 순서가 바뀌므로).
const UNITS := {
	"grunt":   {"speed": 2.4, "hp_mult": 1.0, "shape": Vector3(1.0, 1.0, 1.0), "color": Color(0.78, 0.06, 0.14)},
	"shield":  {"speed": 1.5, "hp_mult": 3.0, "shape": Vector3(1.6, 1.3, 0.9), "color": Color(0.50, 0.12, 0.30), "extra": "shield",
			"spawn": "row", "key": "shield", "row_phase": 0},
	"cavalry": {"speed": 5.0, "hp_mult": 1.5, "shape": Vector3(0.9, 1.1, 2.0), "color": Color(0.95, 0.50, 0.10), "extra": "cavalry",
			"spawn": "timed", "key": "cav", "spacing": 1.8, "jitter": 0.5},
	"giant":   {"speed": 1.3, "hp_mult": 10.0, "shape": Vector3(2.4, 2.4, 2.4), "color": Color(0.38, 0.20, 0.14), "extra": "club",
			"spawn": "timed", "key": "giant", "hall_dmg": 3, "big": true},
	"healer":  {"speed": 2.0, "hp_mult": 2.0, "shape": Vector3(1.1, 1.2, 1.1), "color": Color(0.20, 0.60, 0.35), "extra": "staff",
			"helmet": Color(0.95, 0.95, 0.90), "spawn": "timed", "key": "healer", "heals": true},
	"splitter": {"speed": 2.2, "hp_mult": 3.0, "shape": Vector3(1.4, 1.3, 1.4), "color": Color(0.55, 0.15, 0.55),
			"spawn": "row", "key": "split", "row_phase": 1, "split_into": "grunt"},
	# v0.24.0 공성추: 느리고 튼튼하고, 회관에 닿으면 5를 깎는다. 쫓아가 베어야 한다
	"ram":     {"speed": 1.5, "hp_mult": 6.0, "shape": Vector3(1.5, 1.2, 1.9), "color": Color(0.30, 0.30, 0.36), "extra": "ram",
			"spawn": "timed", "key": "ram", "hall_dmg": 5},
}

# ───────────── 영구 강화 (보석으로 산다) ─────────────
# 판이 끝날 때마다 보석을 받고, 홈 화면의 "강화"에서 쓴다. 강화는 모든 스테이지에 적용된다.
# label  표시 이름,  short  결과 화면에 쓰는 짧은 이름,  per  한 단계당 오르는 양,  unit  표시 단위,  costs  단계별 가격 (개수 = 최대 단계)
# v0.96: 가격을 전부 2배로 (준기님 "보석 풀업이 너무 빠르다". 보통 판을 한 번씩 깨면 4-1에서 만렙이던 것을 5-5 근처로)
# icon  강화 화면·결과 화면의 아이콘 (art/icons/의 이름. up_* 는 main.gd _draw_icon에서 그린다, v0.53)
# 게임 안 "새 소식" (v0.16.0). 새것을 맨 위에. code = 그 버전의 VERSION_CODE (저장된 news_seen보다 크면 홈에서 한 번 보여 준다).
# 플레이하는 사람이 바로 알아챌 것만 짧게 적는다. 고칠 것이 작은 버그뿐이면 안 적어도 된다. 줄 = [아이콘, 글]
const NEWS := [
	{"code": 158, "ver": "v0.31.0", "lines": [
		["gear", "진행이 구글 계정에 저장돼요\n폰을 바꿔도 이어서 할 수 있어요"],
	]},
	{"code": 156, "ver": "v0.30.0", "lines": [
		["crown", "왕마다 파워가 하나씩 생겼어요\n코인 1,500개를 모으면 열려요"],
		["attack", "새 파워: 왕의 분노·화살 폭풍·기사 돌격"],
	]},
	{"code": 155, "ver": "v0.29.0", "lines": [
		["crown", "금탑! 코인 1,500개를 모으면 열려요\n3단계 탑 위 칸에서 공격력 1.5배"],
		["upgrade", "화염·얼음·투석기·번개 탑도\n3단계에서 갈래를 골라요"],
	]},
	{"code": 154, "ver": "v0.28.3", "lines": [
		["star", "전설 겉모습 눈이왕이 나왔어요"],
		["crown", "이름을 블록왕·기사왕으로 맞췄어요"],
	]},
	{"code": 153, "ver": "v0.28.2", "lines": [
		["crown", "왕마다 모습이 달라졌어요\n돈자루·큰 칼·활·날개·방패"],
		["star", "겉모습은 왕마다 따로 입혀요"],
	]},
	{"code": 152, "ver": "v0.28.1", "lines": [
		["star", "겉모습에 등급이 생겼어요\n일반·희귀·전설·신화, 누르면 미리보기"],
		["crown", "신화 우왕: 음머~ 소리와 카우벨"],
	]},
	{"code": 151, "ver": "v0.28.0", "lines": [
		["crown", "새 왕 셋! 궁수왕·용왕·기사왕\n궁수왕은 멀리 있는 적에게 화살을 쏴요"],
		["star", "기사 옷 6가지, 우왕 겉모습\n왕 화면 \"기사\" 탭에서 보석으로 사요"],
	]},
	{"code": 150, "ver": "v0.27.0", "lines": [
		["crown", "새 왕 둘! 왕 화면에서 골라요\n상인왕: 줍기·결제 빠름, 베기 약함"],
		["attack", "전사왕: 넓게 5마리씩 베기\n대신 줍기·결제가 느려요"],
	]},
	{"code": 149, "ver": "v0.26.0", "lines": [
		["trophy", "무한은 주간 도전으로 합쳤어요"],
		["crown", "업적이 12개에서 32개로 늘었어요"],
	]},
	{"code": 148, "ver": "v0.25.8", "lines": [
		["trophy", "업적 화면이 손가락으로\n잘 안 올라가던 것을 고쳤어요"],
	]},
	{"code": 147, "ver": "v0.25.7", "lines": [
		["gem", "보석 2배는 오늘 첫 승리에!\n보통·어려움 하루 1번씩"],
	]},
	{"code": 144, "ver": "v0.25.4", "lines": [
		["coin", "적이 몰릴 때 줍던 코인이\n사라지던 것을 고쳤어요"],
	]},
	{"code": 142, "ver": "v0.25.2", "lines": [
		["gem", "하루 첫 판은 보석을\n2배로 받아요"],
	]},
	{"code": 141, "ver": "v0.25.1", "lines": [
		["trophy", "주간 도전에 순위가 생겼어요"],
	]},
	{"code": 140, "ver": "v0.25.0", "lines": [
		["trophy", "주간 도전이 생겼어요.\n매주 월요일에 규칙이 바뀌어요"],
		["infinity", "끝없는 판 이름이\n무한으로 바뀌었어요"],
	]},
	{"code": 139, "ver": "v0.24.0", "lines": [
		["crown", "월드 6 검은 성이 열렸어요.\n판 5개"],
		["enemy", "새 적 공성추: 느리지만 회관에\n닿으면 크게 깎아요"],
	]},
	{"code": 138, "ver": "v0.23.0", "lines": [
		["gem", "보석으로 올리는 강화 3개가\n새로 생겼어요"],
		["crown", "왕 겉모습을 보석으로\n살 수 있어요"],
	]},
	{"code": 137, "ver": "v0.22.3", "lines": [
		["tower_arrow", "어려움 5-4에서 탑을\n9개까지 지을 수 있어요"],
	]},
	{"code": 136, "ver": "v0.22.2", "lines": [
		["kills", "어려움 5-4를 조금 쉽게 했어요"],
	]},
	{"code": 135, "ver": "v0.22.1", "lines": [
		["crown", "1-1에도 작은 지도가 나와요"],
	]},
	{"code": 134, "ver": "v0.22.0", "lines": [
		["enemy_hp", "끝없는 판 후반이\n더 어려워졌어요"],
	]},
	{"code": 133, "ver": "v0.21.0", "lines": [
		["upgrade", "끝없는 판 카드의 세기를\n고르게 맞췄어요"],
		["coin", "코인 카드는 이제 가진 코인의\n절반을 더 줘요"],
	]},
	{"code": 132, "ver": "v0.20.0", "lines": [
		["dragon", "코인을 1500개 모으면\n드래곤 칸이 열려요"],
		["kills", "코인 3000개를 내면 드래곤이\n맵 전체에 불을 뿜어요"],
	]},
	{"code": 130, "ver": "v0.18.1", "lines": [
		["coin", "끝없는 판 후반이 폰에\n부담을 덜 주게 했어요"],
	]},
	{"code": 129, "ver": "v0.18.0", "lines": [
		["coin", "적이 몰릴 때 코인이 없어지던\n문제를 고쳤어요"],
		["coin", "코인 10개가 모이면\n파란 코인 하나로 합쳐져요"],
	]},
	{"code": 127, "ver": "v0.16.0", "lines": [
		["rain", "증원 칸이 화살비로 바뀌었어요.\n코인을 내면 화살이 쏟아져요"],
		["crown", "오른쪽 위에 작은 지도가 생겼어요.\n금색 점이 나예요"],
		["hall", "회관이 위험하면 빨간 화살표가\n더 일찍 떠요"],
	]},
	{"code": 120, "ver": "v0.13.6", "lines": [
		["up_pay", "강화한 칸에 1초 더 서 있으면\n다음 강화로 이어져요"],
	]},
]

const UPGRADES := {
	"start_coins": {"label": "시작 코인", "short": "코인", "icon": "coin", "per": 10.0, "unit": "개", "costs": [20, 40, 70, 110, 160]},
	"hall_hp":     {"label": "회관 체력", "short": "체력", "icon": "hall", "per": 10.0, "unit": "", "costs": [30, 60, 100, 150, 210]},
	"king_hits":   {"label": "한 번에 베는 적", "short": "베기", "icon": "up_hits", "per": 1.0, "unit": "마리", "costs": [80, 160, 260, 380]},
	"king_speed":  {"label": "왕 이동 속도", "short": "이동", "icon": "up_speed", "per": 0.6, "unit": "m/s", "costs": [20, 50, 90, 140]},
	"pay_speed":   {"label": "칸 결제 속도", "short": "결제", "icon": "up_pay", "per": 25.0, "unit": "%", "costs": [20, 50, 90, 140]},
	"knights":     {"label": "기사", "short": "기사", "icon": "up_knight", "per": 1.0, "unit": "명", "costs": [100, 200, 320, 460]},
	# v0.45: 코인이 끌려오는 범위(기본 1.6m). v0.13까지의 "자석"(5m, 사실상 자동 수집이라 뺐다)보다 훨씬 좁게 둔다
	"coin_reach":  {"label": "코인 끌어오기", "short": "자석", "icon": "up_magnet", "per": 0.4, "unit": "m", "costs": [30, 60, 100, 150]},
	# v0.23.0(단비님: 강화를 다 해서 보석 쓸 곳이 없다): 비싼 강화 셋. 어려움 3단계는 이것까지 다 올린 봇으로 다시 쟀다
	"tower_dmg":   {"label": "모든 탑 공격력", "short": "탑", "icon": "attack", "per": 4.0, "unit": "%", "costs": [250, 400, 600, 850, 1150]},
	"rain_power":  {"label": "화살비 화살 수", "short": "화살비", "icon": "rain", "per": 20.0, "unit": "%", "costs": [200, 350, 550, 800]},
	"dragon_cost": {"label": "드래곤 할인", "short": "드래곤", "icon": "dragon", "per": 10.0, "unit": "%", "costs": [300, 500, 750, 1050]},
}
# v0.13까지 있던 "코인 자석 범위" 강화의 가격. 옛 저장 파일을 불러올 때 쓴 보석을 돌려준다.
const REMOVED_MAGNET_COSTS := [10, 25, 45, 70]
# 진 판의 결과 화면에서 권하는 강화 순서 (v0.33). 아직 끝까지 안 올린 첫 항목을 권한다.
# 봇 기준 "베기"가 가장 크다 (어려움 1-1: 베기 0이면 회관 31%, 2면 78%)
const UPGRADE_HINT := ["king_hits", "knights", "hall_hp", "pay_speed", "start_coins", "king_speed", "coin_reach"]

# ───────────── 끝없음 카드 (v0.10.0) ─────────────
# 끝없는 판에서 보스를 잡을 때마다 게임을 멈추고 아래에서 ENDLESS_PERK_PICKS장을 뽑아 보여 준다. 하나 고르면 그 판 끝까지 쌓인다(같은 카드 여러 번 가능).
# 준기님(2026-12-14): "탑을 다 올리면 공격력·공속 칸밖에 할 게 없다, 로그라이크로". 숫자는 대략이고 해 본 뒤 맞춘다.
# tower = true: 그 판에 칸이 있는 탑 종류마다 한 장씩 후보 (쏘는 탑만, 금고·병영은 빠진다). label의 %s에 탑 이름.
#   stat은 탑 쪽에서 보는 값: dmg(피해 x(1+합)), rate(공격 간격 ÷(1+합)), reach(사거리 x(1+합)), blast(폭발 범위 x(1+합), need의 값이 0보다 큰 탑만)
# add_var: 판 안 값에 value만큼 더한다. knights: 기사를 더 부른다. heal: 회관 최대 체력의 비율만큼 채운다. gift: 가진 코인의 이 비율만큼 코인을 바로 준다(gift_min보다 적으면 gift_min. 카드에는 받을 코인 수를 적는다).
# show: 카드에 크게 보이는 숫자. badge: 탑 그림 옆에 붙는 작은 그림(없으면 "")
# v0.21.0(준기님: 강화가 너무 세고 코인은 가치가 없다): 봇이 한 카드만 계속 받게 해 재 보니(--perk=) 카드 없이 버틴 시간보다 공격력 +46%, 공속 +36%,
# 코인·베기·자석은 0~2%였다. 센 것은 낮추고 약한 것은 올렸다.
const ENDLESS_PERKS := [
	{"key": "dmg", "tower": true, "stat": "dmg", "label": "%s탑 공격력", "badge": "attack", "value": 0.10, "show": "+10%"},
	{"key": "rate", "tower": true, "stat": "rate", "label": "%s탑 공격 속도", "badge": "rate", "value": 0.08, "show": "+8%"},
	{"key": "reach", "tower": true, "stat": "reach", "label": "%s탑 사거리", "badge": "", "value": 0.25, "show": "+25%"},
	{"key": "blast", "tower": true, "stat": "blast", "need": "blast", "label": "%s탑 폭발 범위", "badge": "", "value": 0.25, "show": "+25%"},
	{"key": "king_speed", "label": "왕 이동 속도", "icon": "up_speed", "add_var": "king_speed", "value": 1.0, "show": "+1.0"},
	{"key": "king_hits", "label": "한 번에 베는 적", "icon": "up_hits", "add_var": "king_hits", "value": 4, "show": "+4"},
	{"key": "coin_reach", "label": "코인 끌어오기", "icon": "up_magnet", "add_var": "coin_pull_range", "value": 2.0, "show": "+2m"},
	{"key": "knight", "label": "기사", "icon": "up_knight", "knights": 2, "show": "+2"},
	{"key": "heal", "label": "회관 회복", "icon": "hall", "heal": 0.3, "show": "+30%"},
	{"key": "gift", "label": "코인", "icon": "coin", "gift": 0.5, "gift_min": 500, "show": ""},
]
const ENDLESS_PERK_PICKS := 3           # 한 번에 보여 주는 카드 수
const ENDLESS_PERK_BUILT_WEIGHT := 2    # 이 판에 지은 탑 종류의 카드는 이만큼 자주 나온다 (안 지은 종류·탑 아닌 카드는 1)

# ───────────── 화살비 칸 (v0.14.0, 전에는 증원 칸 v0.12.0) ─────────────
# 회관 근처에 판마다 저절로 놓이는 칸. 값을 다 내면 하늘에서 화살이 waves번 쏟아져(gap초 간격), 칸이나 회관에서 reach 안의 모든 적이 맞는다.
# 병사를 부르던 증원은 칸에서 낸 코인과 회관 앞 병사가 이어져 보이지 않아 무엇을 샀는지 몰랐다(단비님 "이거는 효과가 뭐예요?").
# 역할은 같다: 후반에 남는 코인을 쓰고, 밀릴 때 한 번에 되돌린다. 탑 수 제한(max_towers)에는 세지 않는다.
# cost 첫 값, cost_step 살 때마다 더하는 값. share 한 번에 깎는 적 최대 체력의 비율, boss_share 보스에게. arrows 한 번에 그리는 화살 수(보기만)
const RAIN := {"cost": 30, "cost_step": 100, "waves": 5, "gap": 0.4, "reach": 16.0, "share": 0.2, "boss_share": 0.03, "arrows": 70}

# ───────────── 드래곤 칸 (v0.20.0) ─────────────
# 후반에 남아도는 코인을 쓰는 칸 (3~5지역은 코인이 만 개 넘게 남는다). 판에서 코인을 open개 모으면 그때 열린다.
# 값을 다 내면 드래곤이 맵 위쪽에서 아래쪽으로 날며 불을 뿜는다. 지나간 자리의 적은 모두 맞고, 길에 burn초 동안 불이 남는다.
# 화살비와 다른 점: 맵 전체에 닿고, 뒤이어 나오는 적도 한동안 못 지나온다. 탑 수 제한(max_towers)에는 세지 않는다.
# cost 첫 값, cost_step 살 때마다 더하는 값. pay 코인이 빠지는 빠르기(보통 칸의 몇 배). share·boss_share 지나갈 때 깎는 최대 체력의 비율(쫄몹·보스)
# burn 불이 남는 시간(초), tick 불에 데는 간격(초), burn_share·burn_boss 한 번 델 때 깎는 비율
const DRAGON := {"cost": 3000, "cost_step": 1500, "open": 1500, "pay": 3.0, "share": 1.0, "boss_share": 0.3,
	"burn": 5.0, "tick": 0.5, "burn_share": 0.2, "burn_boss": 0.01}

# ───────────── 업적 (v0.11.0) ─────────────
# 홈의 트로피 버튼 → 업적 화면에서 "받기"를 눌러 보석을 받는다. 판 도중 알림은 없다(달성하면 트로피 버튼에 빨간 점).
# 저장에서 알 수 있는 것(깬 판·별·어려움·끝없음 기록·강화)은 저장 파일에서 바로 세므로 예전에 한 것도 달성으로 친다.
# kind  진행도를 세는 법 (main 쪽은 이 값만 본다):
#   cleared       보통으로 깬 스테이지 수. target -1 = 전부
#   stars3        별 3개인 보통 스테이지 수. world = 월드 번호(0부터), -1 = 전체. 목표는 그 범위의 스테이지 수
#   hard_tier     어려움 tier 단계를 깬 스테이지 수 (target 1 = 아무 판)
#   endless_secs  끝없는 판 최고 기록(초, 스테이지 상관없이 가장 긴 것)
#   stat          저장 파일 [stats]의 stat 값 (kills = 누적 처치, full_hall_wins = 회관 체력 가득 승리 수, best_perks = 끝없음 한 판 최다 카드)
#   upgrade_max   끝까지 올린 강화 수
# 보상 합계 890 = 강화 만렙 비용(3850)의 약 23% (2026-12-14, 20~25% 안쪽)
const ACHIEVEMENTS := [
	{"key": "first_win", "name": "첫 승리", "desc": "1-1 깨기", "kind": "cleared", "target": 1, "gems": 20, "icon": "star"},
	{"key": "world1_stars", "name": "푸른 들판 정복", "desc": "월드 1 전부 별 3개", "kind": "stars3", "world": 0, "gems": 50, "icon": "star"},
	{"key": "all_clear", "name": "모든 마을을 지키다", "desc": "모든 스테이지 깨기", "kind": "cleared", "target": -1, "gems": 100, "icon": "hall"},
	{"key": "all_stars", "name": "완벽한 왕", "desc": "모든 스테이지 별 3개", "kind": "stars3", "world": -1, "gems": 150, "icon": "star"},
	{"key": "hard1", "name": "어려움 입문", "desc": "어려움 1단계 아무 판 깨기", "kind": "hard_tier", "tier": 1, "target": 1, "gems": 50, "icon": "kills"},
	{"key": "hard3", "name": "어려움 정점", "desc": "어려움 3단계 아무 판 깨기", "kind": "hard_tier", "tier": 3, "target": 1, "gems": 100, "icon": "kills"},
	{"key": "full_hall", "name": "흠집 하나 없이", "desc": "회관 체력 가득인 채 이기기", "kind": "stat", "stat": "full_hall_wins", "target": 1, "gems": 60, "icon": "hall"},
	{"key": "endless5", "name": "버티기", "desc": "주간 도전 5분 버티기", "kind": "endless_secs", "target": 300, "gems": 50, "icon": "trophy"},
	{"key": "endless10", "name": "끝까지 버티기", "desc": "주간 도전 10분 버티기", "kind": "endless_secs", "target": 600, "gems": 100, "icon": "trophy"},
	{"key": "perks5", "name": "카드 수집가", "desc": "주간 도전 한 판에 카드 5장", "kind": "stat", "stat": "best_perks", "target": 5, "gems": 80, "icon": "upgrade"},
	{"key": "kills10k", "name": "만 마리", "desc": "적 10000마리 처치 (누적)", "kind": "stat", "stat": "kills", "target": 10000, "gems": 80, "icon": "kills"},
	{"key": "upgrade_max", "name": "단련 완료", "desc": "강화 하나 끝까지 올리기", "kind": "upgrade_max", "target": 1, "gems": 50, "icon": "up_hits"},
	# v0.26.0 업적 늘리기 (단비님: 보석은 작게, 개수는 많이). wins·towers·rains·dragons·weekly_plays는 이 버전부터 센다
	{"key": "cleared10", "name": "열 마을", "desc": "보통 10판 깨기", "kind": "cleared", "target": 10, "gems": 20, "icon": "hall"},
	{"key": "cleared20", "name": "스무 마을", "desc": "보통 20판 깨기", "kind": "cleared", "target": 20, "gems": 30, "icon": "hall"},
	{"key": "world2_stars", "name": "강 건너 정복", "desc": "월드 2 전부 별 3개", "kind": "stars3", "world": 1, "gems": 30, "icon": "star"},
	{"key": "world3_stars", "name": "산 고개 정복", "desc": "월드 3 전부 별 3개", "kind": "stars3", "world": 2, "gems": 30, "icon": "star"},
	{"key": "world4_stars", "name": "눈 숲 정복", "desc": "월드 4 전부 별 3개", "kind": "stars3", "world": 3, "gems": 30, "icon": "star"},
	{"key": "world5_stars", "name": "왕도 정복", "desc": "월드 5 전부 별 3개", "kind": "stars3", "world": 4, "gems": 30, "icon": "star"},
	{"key": "world6_stars", "name": "검은 성 정복", "desc": "월드 6 전부 별 3개", "kind": "stars3", "world": 5, "gems": 30, "icon": "star"},
	{"key": "hard2", "name": "어려움 중턱", "desc": "어려움 2단계 아무 판 깨기", "kind": "hard_tier", "tier": 2, "target": 1, "gems": 30, "icon": "kills"},
	{"key": "hard3_ten", "name": "어려움 단골", "desc": "어려움 3단계 10판 깨기", "kind": "hard_tier", "tier": 3, "target": 10, "gems": 60, "icon": "kills"},
	{"key": "kills1k", "name": "천 마리", "desc": "적 1000마리 처치 (누적)", "kind": "stat", "stat": "kills", "target": 1000, "gems": 15, "icon": "kills"},
	{"key": "kills100k", "name": "십만 마리", "desc": "적 100000마리 처치 (누적)", "kind": "stat", "stat": "kills", "target": 100000, "gems": 100, "icon": "kills"},
	{"key": "wins10", "name": "이기는 맛", "desc": "10번 이기기", "kind": "stat", "stat": "wins", "target": 10, "gems": 15, "icon": "crown"},
	{"key": "wins50", "name": "백전노장", "desc": "50번 이기기", "kind": "stat", "stat": "wins", "target": 50, "gems": 40, "icon": "crown"},
	{"key": "wins200", "name": "전설의 왕", "desc": "200번 이기기", "kind": "stat", "stat": "wins", "target": 200, "gems": 80, "icon": "crown"},
	{"key": "full_hall10", "name": "철벽", "desc": "회관 체력 가득인 채 10번 이기기", "kind": "stat", "stat": "full_hall_wins", "target": 10, "gems": 40, "icon": "hall"},
	{"key": "towers300", "name": "건축가", "desc": "탑 300개 짓기 (누적)", "kind": "stat", "stat": "towers", "target": 300, "gems": 30, "icon": "upgrade"},
	{"key": "rains30", "name": "하늘이 돕는다", "desc": "화살비 30번 부르기 (누적)", "kind": "stat", "stat": "rains", "target": 30, "gems": 25, "icon": "rain"},
	{"key": "dragons10", "name": "용의 친구", "desc": "드래곤 10번 부르기 (누적)", "kind": "stat", "stat": "dragons", "target": 10, "gems": 30, "icon": "dragon"},
	{"key": "weekly10", "name": "매주 출석", "desc": "주간 도전 10판 하기", "kind": "stat", "stat": "weekly_plays", "target": 10, "gems": 30, "icon": "trophy"},
	{"key": "upgrade_all", "name": "모든 단련", "desc": "강화 다섯 개 끝까지 올리기", "kind": "upgrade_max", "target": 5, "gems": 60, "icon": "up_hits"},
]
# [stats]에 쌓는 법: sum = 판마다 더한다, max = 큰 값만 남긴다
const ACHIEVE_STATS := {"kills": "sum", "full_hall_wins": "sum", "best_perks": "max", "wins": "sum", "towers": "sum", "rains": "sum", "dragons": "sum", "weekly_plays": "sum"}

# 보석 보상: 이기면 GEM_WIN_BASE + GEM_WIN_STEP x (스테이지 순번, 1-1이 0), 처음 깨면 2배.
# 지면 이길 때 몫 x GEM_LOSE_RATE x (버틴 시간 비율).
const GEM_WIN_BASE := 8
const GEM_WIN_STEP := 4
const GEM_LOSE_RATE := 0.4
# 별: 이기면 1개, 남은 회관 체력이 이 비율 이상이면 하나씩 더 (최대 3개). 처음 받는 별마다 보석 GEM_PER_STAR개
const STAR_HP_RATIOS := [0.4, 0.95]   # v0.56: 별 3을 80% -> 95% (2026-12-07 준기님, decisions.md)
const GEM_PER_STAR := 3

# ───────────── 보통 판 적 속도 (v0.13.3) ─────────────
# 보통 판에서만 모든 적(보스 포함)의 이동 속도에 곱한다. 어려움(단계마다 따로 맞춤)·끝없는 판은 그대로 1.0.
# 혜정님: "적이 빨라서 밀릴 때 할 수 있는 게 없다". 봇 18판(강화 0) 8승 → 11승, 0.8은 14승이라 너무 쉬움
const NORMAL_ENEMY_SPEED := 0.9

# ───────────── 어려움 모드 (v0.31) ─────────────
# 보통으로 깬 스테이지를 같은 맵으로 다시 한다. 어려움 1-1을 깨야 어려움 1-2가 열린다(보통도 깨 있어야 한다).
# 판마다 아래 HARD의 도전 조건이 붙는다. 맞춘 기준(v0.32): 그 판에 올 때쯤의 강화로 봇이 회관을 15~50% 남긴다
# (월드 1~2는 강화 절반, 3은 조금 더, 4~5는 v0.31대로 강화 전부. 자세한 것은 인수인계.md "어려움 판").
# 보석은 보통 판 몫 x HARD_GEM_MULT (첫 클리어 2배, 새 별 보석은 보통 판과 같은 규칙. 별은 보통 판과 따로 센다).
const HARD_GEM_MULT := 2.0   # v0.89부터는 HARD_TIER_GEM_MULT[0]을 쓴다 (같은 값, 아래 어려움 사다리)
# 도전 조건 종류. main.gd는 이 키만 본다. text의 %s에 값이 들어간다 (ban은 탑 이름). 홈 화면에 이 순서대로 보인다
#   hp          적 체력 배수 (보스 포함). 왕·기사·횃불은 여전히 쫄몹을 한 방에 잡는다 = 탑만 힘들어진다.
#               떨구는 코인은 이 배수만큼 나눠서 보통 판과 같게 둔다
#   speed       적(보스 포함) 이동 속도 배수
#   max_towers  지을 수 있는 탑 수. 다 지으면 남은 건설 칸이 닫힌다 (강화는 된다)
#   ban         이 탑 종류의 칸이 없다
#   start_coins 시작 코인 (보석 강화 "시작 코인"을 무시한다)
#   hall        회관 체력 배수 (보석 강화를 더한 뒤에 곱한다)
#   coins       적이 떨구는 코인 배수 (보스 포함, 쫄몹은 최소 1개)
#   boss_hp     보스 체력 배수 (hp와 곱해진다)
#   no_knights  기사가 나오지 않는다 (값은 아무거나)
const HARD_RULES := {
	"hp":          {"text": "적 체력 x%s"},
	"speed":       {"text": "적 속도 x%s"},
	"max_towers":  {"text": "탑 %s개까지"},
	"ban":         {"text": "%s탑 없음"},
	"start_coins": {"text": "시작 코인 %s"},
	"hall":        {"text": "회관 체력 x%s"},
	"coins":       {"text": "코인 x%s"},
	"boss_hp":     {"text": "보스 체력 x%s"},
	"no_knights":  {"text": "기사 없음"},
	"only":        {"text": "모든 탑이 %s탑"},   # v0.25.0 주간 도전
	"king_hits":   {"text": "왕 베기 +%s"},
	"king":        {"text": "%s 고정"},   # v0.27.0 주간 도전: 이번 주의 왕 (안 산 사람도 빌려 씀)
}
# ───────────── 왕 종류 (v0.27.0) ─────────────
# 플레이 방식이 다른 왕 (준기님, 설계 game-designer 2026-12-19). 강화는 모든 왕 공통이고 왕마다 아래 값을 더하거나 곱한다.
# 왕 공격력 = 쫄몹 체력(한 방)은 그대로 두고 베는 범위·수·간격, 코인 끌기, 결제 속도만 바꾼다. 겉모습(망토·관)은 따로 고른다.
# range = 베는 범위(m, 기본 KING_RANGE 2.3), hits = 한 번에 베는 수 +-, gap = 베는 간격(초, 기본 0.35),
# pull = 코인 끌기 +-m (KING_PULL_MAX까지), pay = 칸 결제 속도 배수. open = 보통 판을 이만큼 깨면 살 수 있다, cost = 보석
const KINGS := [
	{"key": "basic", "name": "블록왕", "desc": "베기도 줍기도 고르게", "cost": 0, "open": 0, "power": "rain"},
	{"key": "merchant", "name": "상인왕", "desc": "코인을 멀리서 끌고 빨리 내요\n대신 한 번에 1마리만 베요", "cost": 1500, "open": 10,
		"pull": 1.0, "pay": 1.5, "hits": -2, "gap": 0.45, "power": "gold"},
	{"key": "warrior", "name": "전사왕", "desc": "넓게, 한 번에 5마리를 베요\n대신 줍기와 결제가 느려요", "cost": 1500, "open": 15,
		"range": 3.0, "hits": 2, "pull": -0.6, "pay": 0.7, "power": "fury"},
	{"key": "archer", "name": "궁수왕", "desc": "멀리 있는 적에게 화살을 쏴요\n대신 쏘는 간격이 길어요", "cost": 2000, "open": 20,
		"archer": true, "range": 7.0, "gap": 0.8, "power": "storm"},
	{"key": "dragon", "name": "용왕", "desc": "드래곤이 싸고 빨리 열려요\n대신 탑 공격력이 0.92배예요", "cost": 3000, "open": 25,
		"dragon_cut": 40.0, "tower": 0.92, "power": "dragon"},
	{"key": "captain", "name": "기사왕", "desc": "기사 2명을 더 데리고 멀리 쫓아요\n대신 왕은 좁게 1마리만 베요", "cost": 3000, "open": 30,
		"knights": 2, "leash": 6.5, "hits": -2, "range": 1.8, "power": "charge"},
]
# v0.30.0 파워 (준기님: 한 방짜리 칸을 "파워"로 묶고 왕마다 하나). 판에서 코인 DRAGON.open개를 모으면 열린다 (화살비 칸 자리, 드래곤은 드래곤 자리, 금탑은 3단계 탑 위).
# 새 파워 cost 첫 값, cost_step 살 때마다 더하는 값, secs 지속 시간
const POWERS := {
	"rain": {"name": "화살비", "icon": "rain", "desc": "코인을 내면 화살이 쏟아져요"},
	"gold": {"name": "금탑", "icon": "crown", "desc": "3단계 탑을 금탑으로 (공격력 x1.5)"},
	"dragon": {"name": "드래곤", "icon": "dragon", "desc": "맵 전체에 불을 뿜어요"},
	"fury": {"name": "왕의 분노", "icon": "attack", "desc": "30초 동안 넓게, 많이 베요", "cost": 2000, "cost_step": 2000, "secs": 30.0, "range": 1.6, "hits": 3, "gap": 0.7},
	"storm": {"name": "화살 폭풍", "icon": "rate", "desc": "30초 동안 모든 탑이 2배 빨리 쏴요", "cost": 2000, "cost_step": 2000, "secs": 30.0, "rate": 2.0},
	"charge": {"name": "기사 돌격", "icon": "up_knight", "desc": "25초 동안 기사 6명이 멀리까지 쫓아요", "cost": 1500, "cost_step": 1500, "secs": 25.0, "knights": 6, "leash": 12.0},
}
const KING_PULL_MAX := 4.5   # 상인왕 + 끌기 강화 끝이 사실상 자동 수집(v0.14에 뺀 5m)이 되지 않게
const KING_DRAGON_CUT_MAX := 50.0   # 용왕 할인 + 드래곤 할인 강화(최대 40%)의 합 상한

# ───────────── 주간 도전 (v0.25.0) ─────────────
# 매주 월요일 0시(한국 시간)에 다음 것으로 바뀐다. 무한 판에 규칙을 더한 것이라 회관이 무너질 때까지 버틴 시간으로 겨룬다.
# 준기님 "여러 개 만들어 두고 여러 가지 규칙". 차례대로 돌고 끝까지 가면 처음으로.
# stage = 맵,  rules = HARD_RULES 키(only: 싸우는 탑 칸이 모두 그 탑, king_hits: 왕 베기 +n),
# spawn = 스테이지 값 덮어쓰기 (적 구성. 키는 STAGES 설명 참고),  text = 홈에 보이는 한 줄
const WEEKLY_EPOCH := 1797174000   # 2026-12-14(월) 0시 한국 시간 = 0주
const WEEK_SECS := 604800
const WEEKLY_OPEN_CLEARED := 5     # 보통 판을 이만큼 깨면 열린다 (월드 1)
const WEEKLY_GEM_MULT := 1.5       # 무한 판 보석 x 이만큼
const WEEKLY := [
	{"name": "화살 소나기", "stage": "2-2", "rules": {"only": "arrow"}, "spawn": {}, "text": "모든 탑이 화살탑"},
	{"name": "거인 행진", "stage": "3-3", "rules": {}, "spawn": {"giant_from": 20.0, "giant_gap": 6.0}, "text": "거인이 6초마다"},
	{"name": "날쌘 적", "stage": "1-5", "rules": {"speed": 1.6, "hp": 0.7}, "spawn": {}, "text": "적이 빠른 대신 약해요"},
	{"name": "부자 마을", "stage": "4-3", "rules": {"start_coins": 800, "coins": 0.5, "king": "merchant"}, "spawn": {}, "text": "코인 800개로 시작, 떨구는 코인은 절반"},
	{"name": "기병 돌격", "stage": "2-5", "rules": {"king": "warrior"}, "spawn": {"cav_from": 10.0, "cav_gap": 5.0, "cav_count": 6}, "text": "기병 6마리가 5초마다"},
	{"name": "대포 요새", "stage": "3-5", "rules": {"only": "cannon"}, "spawn": {}, "text": "모든 탑이 대포탑"},
	{"name": "공성전", "stage": "6-1", "rules": {}, "spawn": {"ram_from": 15.0, "ram_gap": 8.0}, "text": "공성추가 8초마다"},
	{"name": "맨손의 왕", "stage": "5-1", "rules": {"max_towers": 3, "king_hits": 4, "king": "basic"}, "spawn": {}, "text": "탑은 3개까지, 왕이 4마리 더 벰"},
	{"name": "치료사 무리", "stage": "4-1", "rules": {}, "spawn": {"healer_from": 15.0, "healer_gap": 5.0}, "text": "치료사가 5초마다"},
	{"name": "튼튼한 성", "stage": "6-3", "rules": {"hall": 2.0, "hp": 1.5, "no_knights": 1}, "spawn": {}, "text": "회관 체력 2배, 적 체력 1.5배, 기사 없음"},
]

# 스테이지 순서대로 (1-1 ~ 5-5) 도전 조건. STAGES와 개수가 같아야 한다 (--validate가 검사)
const HARD := [
	{"hp": 1.6},                                     # 1-1 첫 마을
	{"hp": 1.6, "start_coins": 0},                   # 1-2 굽은 길
	{"hp": 1.1, "ban": "cannon"},                    # 1-3 강가 마을: 화살만
	{"hp": 1.4, "coins": 0.7},                       # 1-4 말발굽 소리
	{"hp": 1.1, "max_towers": 5},                   # 1-5 갈림길
	{"hp": 1.6, "hall": 0.5},                        # 2-1 불씨
	{"ban": "fire"},                                 # 2-2 두 갈래 강
	{"speed": 1.2, "no_knights": 1},                # 2-3 쌍둥이 고개
	{"hp": 1.9, "max_towers": 6},                   # 2-4 얼어붙은 여울
	{"coins": 0.7, "hall": 0.6},                     # 2-5 세 갈래 다리
	{"hp": 1.4, "boss_hp": 2.0},                     # 3-1 바위 비탈
	{"speed": 1.3},                                  # 3-2 지그재그 고개
	{"hp": 1.2, "ban": "cannon"},                    # 3-3 돌 던지는 언덕
	{"start_coins": 0, "max_towers": 7},             # 3-4 협곡
	{"hall": 0.5, "coins": 0.8},                     # 3-5 산꼭대기 성
	{"hp": 1.7, "no_knights": 1},                    # 4-1 눈길
	{"hp": 1.6, "ban": "frost"},                     # 4-2 얼음 호수
	{"hp": 1.5, "max_towers": 6},                    # 4-3 번개 골짜기
	{"speed": 1.1, "boss_hp": 1.3},                # 4-4 얼어붙은 협곡
	{"hp": 1.15, "coins": 0.7, "hall": 0.6},         # 4-5 눈보라 요새
	{"start_coins": 0, "speed": 1.1},                # 5-1 성문 앞길
	{"hp": 1.45, "ban": "lightning"},                 # 5-2 시장 거리
	{"coins": 0.6},                                   # 5-3 왕실 금고: 금고탑이 핵심
	{"hp": 1.3, "max_towers": 9, "no_knights": 1},   # 5-4 세 갈래 성벽 (v0.22.3: 탑 8 → 9, 단비님 "5-5보다 어렵다")
	{"boss_hp": 1.3},                               # 5-5 왕좌: 보통 판도 봇이 겨우 깬다
	{"hp": 1.3},                                      # 6-1 검은 숲길
	{"hp": 1.15},                                    # 6-2 해자 다리
	{"hp": 1.45, "no_knights": 1},                    # 6-3 망루 언덕
	{"hp": 1.4, "max_towers": 7},                 # 6-4 네 갈래 진영
	{"hp": 1.1, "boss_hp": 1.3},                     # 6-5 검은 성
]

# ───────────── 어려움 사다리 (v0.89, research-stages.md 3절, 2026-12-11 준기님) ─────────────
# 어려움 판마다 도전 1·2·3단계. 1단계 = 위 HARD 그대로, 2단계 = 거기에 아래 첫 조건을 더한 것, 3단계 = 둘째 조건까지 더한 것.
# 같은 판에서 앞 단계를 깨야 다음 단계가 열린다. 키는 HARD_RULES와 같다 (도전 고르기 proto-dares의 조건들).
# 더하는 법(_tier_rules): hp·speed·boss_hp·hall·coins는 곱하고, max_towers·start_coins는 작은 쪽, ban·no_knights는 그대로 넣는다.
# 맞춘 기준(v0.92, 준기님 카드 "만렙 기준으로 다시 맞추기"): 강화 전부로 봇이 2단계는 회관 50~85%, 3단계는 15~50%를 남긴다.
# "회관 체력 x" 조건은 회관이 안 맞으면 아무 차이가 없어서 3단계에서 뺐다 (만렙이면 월드 1~3이 회관 그대로였다)
const HARD_TIER_GEM_MULT := [2.0, 2.5, 3.0]   # 단계별 보석 배수 (보통 판 몫에 곱한다. 1단계 = 예전 HARD_GEM_MULT)
const HARD_TIERS := [
	[{"speed": 1.4, "hp": 1.5}, {"hp": 1.4}],      # 1-1
	[{"speed": 1.35, "hp": 1.4}, {"hp": 1.2}],     # 1-2
	[{"speed": 1.3, "hp": 1.4}, {"hp": 1.4}],      # 1-3
	[{"speed": 1.2, "hp": 1.5}, {"no_knights": 1}], # 1-4
	[{"speed": 1.2, "hp": 1.3}, {"hp": 1.25}],     # 1-5
	[{"speed": 1.2, "hp": 1.5}, {"hp": 1.1}],      # 2-1
	[{"hp": 1.8}, {"hp": 1.25}],                   # 2-2
	[{"hp": 1.75}, {"hp": 1.15}],                  # 2-3
	[{"speed": 1.2, "hp": 1.35}, {"no_knights": 1, "hp": 1.1}], # 2-4
	[{"hp": 1.9}, {"speed": 1.05, "hp": 1.04}],    # 2-5
	[{"speed": 1.15, "hp": 1.8}, {"hp": 1.12}],    # 3-1
	[{"hp": 1.7}, {"no_knights": 1}],              # 3-2
	[{"speed": 1.3, "hp": 1.5}, {"hp": 1.2}],      # 3-3
	[{"hp": 1.9}, {"speed": 1.1}],                 # 3-4
	[{"speed": 1.1, "hp": 1.3}, {"no_knights": 1, "hp": 1.2}], # 3-5
	[{"hall": 0.9}, {"coins": 0.9}],               # 4-1
	[{"speed": 1.2}, {"hp": 1.08}],                # 4-2
	[{"speed": 1.1}, {"no_knights": 1, "hp": 1.1}], # 4-3
	[{"hp": 1.45}, {"speed": 1.1}],                # 4-4
	[{"speed": 1.25}, {"hp": 1.08}],               # 4-5
	[{"coins": 0.9}, {"hp": 1.1}],                 # 5-1
	[{"speed": 1.08}, {"no_knights": 1}],          # 5-2
	[{"hp": 1.2}, {"speed": 1.05, "hp": 1.05}],    # 5-3
	[{"speed": 1.1}, {"hp": 1.05}],                # 5-4 (v0.22.2: speed 1.25·hp 1.08 → 단비님 3단계 6연패, 봇 0/3)
	[{"hp": 1.1}, {"speed": 1.05}],                # 5-5
	[{"hp": 1.2}, {"speed": 1.08}],                # 6-1
	[{"hp": 1.2}, {"hp": 1.08}],                   # 6-2
	[{"speed": 1.1}, {"hp": 1.08}],                # 6-3
	[{"hp": 1.15}, {"speed": 1.05}],               # 6-4
	[{"hp": 1.1}, {"speed": 1.05}],                # 6-5
]

# ───────────── 월드 ─────────────
# 스테이지 번호는 "월드-칸" (1-1 ~ 5-5). 월드 하나에 스테이지 5개.
# 아래 STAGES에 아직 없는 칸은 홈 화면에 "준비 중"으로 나온다.
const STAGES_PER_WORLD := 5
const WORLDS := ["푸른 들판", "강 건너", "산 고개", "눈 숲", "왕도", "검은 성"]
# 월드마다 땅·흙길·하늘 색, decor = 나무·바위 모형 색에 곱하는 색 (없는 월드는 첫 번째 것을 쓴다)
const WORLD_THEMES := [
	{"ground": Color(0.22, 0.45, 0.29), "dirt": Color(0.64, 0.49, 0.39), "sky": Color(0.55, 0.75, 0.90), "decor": Color(0.90, 0.84, 0.78)},
	{"ground": Color(0.24, 0.44, 0.27), "dirt": Color(0.62, 0.52, 0.38), "sky": Color(0.52, 0.74, 0.92), "decor": Color(0.88, 0.86, 0.80)},
	{"ground": Color(0.33, 0.37, 0.20), "dirt": Color(0.52, 0.46, 0.40), "sky": Color(0.66, 0.74, 0.84), "decor": Color(0.88, 0.86, 0.70)},
	{"ground": Color(0.55, 0.62, 0.69), "dirt": Color(0.42, 0.37, 0.33), "sky": Color(0.74, 0.80, 0.88), "decor": Color(0.85, 0.95, 1.0)},
	{"ground": Color(0.22, 0.33, 0.18), "dirt": Color(0.36, 0.35, 0.35), "sky": Color(0.86, 0.78, 0.64), "decor": Color(0.72, 0.80, 0.66)},
	{"ground": Color(0.24, 0.24, 0.30), "dirt": Color(0.40, 0.33, 0.30), "sky": Color(0.60, 0.52, 0.66), "decor": Color(0.62, 0.62, 0.72)},   # v0.24.0 검은 성
]

# ───────────── 스테이지 ─────────────
# 순서대로 1-1, 1-2, ... 1-5, 2-1, ... 이다. 번호는 배열 위치로 정해진다.
# name       이름,  new  이 스테이지에서 처음 나오는 것 (탑이나 적. 안내문용, 없으면 "")
# time       버텨야 하는 시간(초),  hall_hp  회관 체력
# hp_start   시작 적 체력,  hp_ramp  이 시간마다 적 체력 +1
# row_start / row_end   적 한 줄(3마리)이 나오는 간격: 시작 -> 가장 촘촘할 때
# shield_from / shield_every   방패병: 이 시각부터, 몇 줄마다 한 줄이 방패병 줄인지 (0이면 안 나옴)
# cav_from / cav_gap / cav_count   기병: 이 시각부터, 몇 초마다, 몇 마리씩 (count 0이면 안 나옴)
# giant_from / giant_gap   거인: 이 시각부터, 몇 초마다 한 마리 (없거나 gap 0이면 안 나옴. 월드 3부터)
# healer_from / healer_gap   치료사: 이 시각부터, 몇 초마다 한 마리 (월드 4부터)
# split_from / split_every   분열병: 이 시각부터, 몇 줄마다 한 줄이 분열병 줄인지 (월드 5부터. 방패병 줄과 겹치면 분열병)
# lanes      적이 오는 길. pts = 꺾이는 점들(마지막이 회관), open_at = 열리는 시각, mult = 간격 배수(클수록 듬성듬성)
#            첫 번째 길의 끝점에 회관이 선다. 길은 모두 같은 점(회관)에서 끝나야 한다.
# plots      건설 칸: [x, z, 가격, 탑 종류]. 길 중심에서 2.8 이상 4.6 이하(v0.45), 다른 칸과 3.2 이상 떨어져야 한다
#            (테스트 실행 때 자동으로 검사한다)
# bosses     보스: [등장 시각, 길 번호]
# star       "모든 탑 공격력 +1" 칸 위치. 왕 시작 위치는 v0.57부터 모든 판이 회관 왼쪽 옆(game_base.gd KING_START_OFFSET)
const STAGES := [
	# ═══════════ 월드 1: 푸른 들판 (화살 -> 대포, 방패병·기병 등장) ═══════════
	{
		"name": "첫 마을", "new": "화살탑",
		"time": 90.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 6.0, "row_start": 0.30, "row_end": 0.19,
		"shield_from": 0.0, "shield_every": 0, "cav_from": 0.0, "cav_gap": 0.0, "cav_count": 0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(0, 0, -44), Vector3(0, 0, -30), Vector3(-8, 0, -22), Vector3(-8, 0, -10),
				Vector3(6, 0, -4), Vector3(6, 0, 6), Vector3(0, 0, 12)]},
		],
		"plots": [
			[0, 7, 5, "arrow"], [10, 0, 10, "arrow"], [0, -10, 15, "arrow"], [-12, -16, 20, "arrow"],
			[-4, -18, 30, "arrow"], [-1, -24, 40, "arrow"], [4, -36, 60, "arrow"],
		],
		"bosses": [[55.0, 0]],
		"star": Vector3(-7, 0, 12),
	},
	{
		"name": "굽은 길", "new": "방패병",
		"time": 120.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 9.0, "row_start": 0.30, "row_end": 0.18,
		"shield_from": 25.0, "shield_every": 7, "cav_from": 0.0, "cav_gap": 0.0, "cav_count": 0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-6, 0, -44), Vector3(-6, 0, -30), Vector3(8, 0, -24), Vector3(8, 0, -12),
				Vector3(-6, 0, -6), Vector3(-6, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[1, 7, 5, "arrow"], [-10, -1, 10, "arrow"], [-2, -1, 15, "arrow"], [4, -16, 20, "arrow"],
			[12, -18, 25, "arrow"], [-2, -34, 35, "arrow"], [-10, -38, 45, "arrow"], [11, -27, 55, "arrow"],
		],
		"bosses": [[50.0, 0], [100.0, 0]],
		"star": Vector3(-7, 0, 12),
	},
	{
		"name": "강가 마을", "new": "대포탑",
		"time": 120.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 4.4, "row_start": 0.30, "row_end": 0.17,
		"shield_from": 20.0, "shield_every": 6, "cav_from": 0.0, "cav_gap": 0.0, "cav_count": 0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(8, 0, -46), Vector3(8, 0, -32), Vector3(-8, 0, -26), Vector3(-8, 0, -14),
				Vector3(8, 0, -8), Vector3(8, 0, 2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-1, 7, 5, "arrow"], [12, -3, 15, "arrow"], [4, -3, 25, "cannon"], [0, -15, 20, "arrow"],
			[-12, -20, 40, "cannon"], [-4, -21, 30, "arrow"], [1, -33, 50, "cannon"], [12, -38, 60, "arrow"],
		],
		"bosses": [[45.0, 0], [95.0, 0]],
		"star": Vector3(-7, 0, 12),
	},
	{
		"name": "말발굽 소리", "new": "기병",
		"time": 150.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 4.3, "row_start": 0.30, "row_end": 0.17,
		"shield_from": 20.0, "shield_every": 6, "cav_from": 40.0, "cav_gap": 16.0, "cav_count": 3,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-8, 0, -46), Vector3(-8, 0, -32), Vector3(8, 0, -26), Vector3(8, 0, -14),
				Vector3(-8, 0, -8), Vector3(-8, 0, 2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[1, 7, 5, "arrow"], [-12, -3, 15, "arrow"], [-4, -3, 25, "cannon"], [0, -15, 20, "arrow"],
			[12, -20, 40, "cannon"], [4, -21, 30, "arrow"], [-1, -33, 50, "cannon"], [-12, -38, 60, "arrow"],
		],
		"bosses": [[45.0, 0], [100.0, 0]],
		"star": Vector3(7, 0, 12),
	},
	{
		"name": "갈림길", "new": "",
		"time": 160.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 5.5, "row_start": 0.30, "row_end": 0.18,
		"shield_from": 15.0, "shield_every": 6, "cav_from": 45.0, "cav_gap": 14.0, "cav_count": 3,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-10, 0, -46), Vector3(-10, 0, -28), Vector3(0, 0, -18), Vector3(0, 0, -4), Vector3(0, 0, 12)]},
			{"open_at": 40.0, "mult": 2.0, "pts": [
				Vector3(12, 0, -40), Vector3(12, 0, -24), Vector3(0, 0, -18), Vector3(0, 0, -4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 6, 5, "arrow"], [-4, 0, 30, "cannon"], [4, -8, 15, "arrow"], [-4, -12, 35, "cannon"],
			[-14, -34, 20, "arrow"], [-3, -27, 45, "arrow"], [16, -30, 25, "arrow"], [8, -17, 50, "cannon"],
			[3, -23, 60, "cannon"],
		],
		"bosses": [[45.0, 0], [100.0, 1], [140.0, 0]],
		"star": Vector3(-6, 0, 13),
	},
	# ═══════════ 월드 2: 강 건너 (화염 -> 병영 -> 얼음, 길이 여러 갈래) ═══════════
	{
		"name": "불씨", "new": "화염탑",
		"time": 150.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 4.2, "row_start": 0.30, "row_end": 0.18,
		"shield_from": 20.0, "shield_every": 6, "cav_from": 50.0, "cav_gap": 15.0, "cav_count": 3,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(0, 0, -46), Vector3(0, 0, -34), Vector3(-10, 0, -28), Vector3(-10, 0, -18),
				Vector3(10, 0, -10), Vector3(10, 0, 0), Vector3(0, 0, 6), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 8, 5, "arrow"], [5, -2, 15, "arrow"], [14, -6, 30, "fire"], [-2, -11, 20, "arrow"],
			[-14, -22, 25, "arrow"], [-4, -20, 40, "fire"], [3, -32, 35, "cannon"], [-4, -38, 50, "arrow"],
			[4, -17, 60, "fire"],
		],
		"bosses": [[45.0, 0], [100.0, 0]],
		"star": Vector3(-7, 0, 12),
	},
	{
		"name": "두 갈래 강", "new": "",
		"time": 160.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 14.0, "row_start": 0.30, "row_end": 0.18,
		"shield_from": 15.0, "shield_every": 5, "cav_from": 50.0, "cav_gap": 14.0, "cav_count": 3,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-12, 0, -46), Vector3(-12, 0, -6), Vector3(0, 0, 2), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(12, 0, -46), Vector3(12, 0, -6), Vector3(0, 0, 2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 8, 5, "arrow"], [4, 8, 15, "arrow"], [-1, -4, 30, "fire"], [-8, -16, 20, "arrow"],
			[8, -16, 20, "arrow"], [-16, -24, 25, "arrow"], [16, -24, 25, "arrow"], [-8, -30, 40, "cannon"],
			[8, -30, 40, "cannon"], [-8, -40, 45, "fire"], [8, -40, 45, "fire"],
		],
		"bosses": [[40.0, 0], [90.0, 1], [130.0, 0]],
		"star": Vector3(-8, 0, 12),
	},
	{
		"name": "쌍둥이 고개", "new": "병영",
		"time": 180.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 15.0, "row_start": 0.30, "row_end": 0.18,
		"shield_from": 15.0, "shield_every": 5, "cav_from": 40.0, "cav_gap": 12.0, "cav_count": 4,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-12, 0, -44), Vector3(-12, 0, -20), Vector3(-4, 0, -8), Vector3(-4, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(12, 0, -44), Vector3(12, 0, -20), Vector3(4, 0, -8), Vector3(4, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[0, 5, 5, "arrow"], [0, -3, 40, "barracks"], [-8, 0, 15, "arrow"], [8, 0, 15, "arrow"],
			[-4, -15, 35, "cannon"], [4, -15, 35, "cannon"], [-16, -28, 45, "fire"], [16, -28, 45, "fire"],
			[-8, -34, 25, "arrow"], [8, -34, 25, "arrow"], [-1, -11, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [130.0, 0]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "얼어붙은 여울", "new": "얼음탑",
		"time": 210.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 7.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-12, 0, -46), Vector3(-12, 0, -30), Vector3(0, 0, -22), Vector3(12, 0, -14),
				Vector3(12, 0, -2), Vector3(0, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 45.0, "mult": 1.6, "pts": [
				Vector3(12, 0, -46), Vector3(12, 0, -30), Vector3(0, 0, -22), Vector3(12, 0, -14),
				Vector3(12, 0, -2), Vector3(0, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 8, 5, "arrow"], [5, -3, 40, "frost"], [16, -8, 15, "arrow"], [8, -8, 35, "cannon"],
			[3, -15, 50, "fire"], [8, -22, 60, "barracks"], [-16, -36, 20, "arrow"], [16, -36, 20, "arrow"],
			[-8, -22, 45, "cannon"], [-1, -28, 70, "frost"], [-4, 2, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [125.0, 0], [150.0, 1]],
		"star": Vector3(6, 0, 13),
	},
	{
		"name": "세 갈래 다리", "new": "",
		"time": 240.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 13.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-12, 0, -44), Vector3(-12, 0, -20), Vector3(-4, 0, -8), Vector3(-4, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(12, 0, -44), Vector3(12, 0, -20), Vector3(4, 0, -8), Vector3(4, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 70.0, "mult": 1.8, "pts": [
				Vector3(0, 0, -48), Vector3(0, 0, -26), Vector3(4, 0, -8), Vector3(4, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[0, 5, 5, "arrow"], [0, -3, 40, "barracks"], [-8, 0, 15, "arrow"], [8, 0, 15, "arrow"],
			[-5, -17, 35, "cannon"], [8, -24, 35, "cannon"], [-16, -28, 45, "fire"], [16, -28, 45, "fire"],
			[-8, -34, 25, "arrow"], [8, -34, 25, "arrow"], [-4, -24, 70, "frost"], [10, -9, 60, "frost"],
			[0, -12, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 2], [140.0, 1], [190.0, 0], [215.0, 2]],
		"star": Vector3(-7, 0, 13),
	},
	# ═══════════ 월드 3: 산 고개 (거인 -> 투석기) ═══════════
	{
		"name": "바위 비탈", "new": "거인",
		"time": 180.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 8.0, "row_start": 0.30, "row_end": 0.18,
		"shield_from": 15.0, "shield_every": 5, "cav_from": 40.0, "cav_gap": 12.0, "cav_count": 4,
		"giant_from": 20.0, "giant_gap": 16.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-14, 0, -46), Vector3(-14, 0, -30), Vector3(6, 0, -22), Vector3(6, 0, -8),
				Vector3(0, 0, -2), Vector3(0, 0, 12)]},
			{"open_at": 40.0, "mult": 1.6, "pts": [
				Vector3(14, 0, -46), Vector3(14, 0, -30), Vector3(6, 0, -22), Vector3(6, 0, -8),
				Vector3(0, 0, -2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 6, 5, "arrow"], [4, 4, 15, "arrow"], [10, -14, 20, "arrow"], [-1, -7, 35, "cannon"],
			[-1, -20, 45, "fire"], [-10, -38, 25, "arrow"], [10, -36, 40, "cannon"], [-1, -29, 60, "barracks"],
			[-4, -3, 40, "barracks"], [9, -5, 70, "frost"],
		],
		"bosses": [[45.0, 0], [95.0, 1], [140.0, 0]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "지그재그 고개", "new": "",
		"time": 190.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 6.5, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 20.0, "giant_gap": 14.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(0, 0, -48), Vector3(0, 0, -40), Vector3(-12, 0, -34), Vector3(-12, 0, -26),
				Vector3(10, 0, -18), Vector3(10, 0, -8), Vector3(0, 0, -2), Vector3(0, 0, 12)]},
			{"open_at": 60.0, "mult": 1.7, "pts": [
				Vector3(16, 0, -48), Vector3(16, 0, -26), Vector3(10, 0, -18), Vector3(10, 0, -8),
				Vector3(0, 0, -2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 6, 5, "arrow"], [4, 5, 15, "arrow"], [-3, -4, 35, "cannon"], [6, -12, 30, "fire"],
			[-4, -19, 45, "cannon"], [2, -37, 25, "arrow"], [-16, -30, 40, "arrow"], [0, -26, 60, "frost"],
			[14, -12, 50, "barracks"], [12, -32, 35, "cannon"], [-4, 2, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 1], [130.0, 0], [160.0, 1]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "돌 던지는 언덕", "new": "투석기",
		"time": 200.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 9.0, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 25.0, "giant_gap": 14.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-14, 0, -48), Vector3(-14, 0, -24), Vector3(-6, 0, -14), Vector3(-6, 0, 0),
				Vector3(0, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 25.0, "mult": 1.4, "pts": [
				Vector3(14, 0, -48), Vector3(14, 0, -24), Vector3(6, 0, -14), Vector3(6, 0, 0),
				Vector3(0, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-2, -4, 5, "arrow"], [-4, 8, 10, "arrow"], [-2, -14, 30, "catapult"], [-10, -4, 20, "arrow"],
			[10, -4, 20, "arrow"], [-10, -34, 35, "cannon"], [10, -34, 35, "cannon"], [-7, -22, 60, "catapult"],
			[-5, -19, 45, "fire"], [12, -15, 50, "frost"], [4, 8, 70, "barracks"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [130.0, 0], [170.0, 1]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "협곡", "new": "",
		"time": 240.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 14.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 20.0, "giant_gap": 12.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-16, 0, -46), Vector3(-16, 0, -20), Vector3(-6, 0, -10), Vector3(-6, 0, 2),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(16, 0, -46), Vector3(16, 0, -20), Vector3(6, 0, -10), Vector3(6, 0, 2),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 75.0, "mult": 1.8, "pts": [
				Vector3(0, 0, -50), Vector3(0, 0, -18), Vector3(6, 0, -10), Vector3(6, 0, 2),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 10, 5, "arrow"], [-2, -4, 40, "barracks"], [-10, -6, 15, "arrow"], [10, -6, 15, "arrow"],
			[-4, -24, 35, "cannon"], [12, -28, 35, "cannon"], [-12, -36, 25, "arrow"], [1, -10, 60, "catapult"],
			[12, -36, 45, "fire"], [-9, 4, 70, "frost"], [9, 4, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 2], [135.0, 1], [185.0, 0], [215.0, 2]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "산꼭대기 성", "new": "",
		"time": 260.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 17.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 45.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 40.0, "giant_gap": 14.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-16, 0, -48), Vector3(-16, 0, -28), Vector3(-8, 0, -20), Vector3(-8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 35.0, "mult": 1.4, "pts": [
				Vector3(16, 0, -48), Vector3(16, 0, -28), Vector3(8, 0, -20), Vector3(8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 90.0, "mult": 1.7, "pts": [
				Vector3(0, 0, -52), Vector3(0, 0, -30), Vector3(-8, 0, -20), Vector3(-8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 10, 5, "arrow"], [-4, -6, 40, "barracks"], [-12, -8, 15, "arrow"], [12, -8, 15, "arrow"],
			[-3, -20, 60, "catapult"], [-4, -34, 35, "cannon"], [12, -36, 35, "cannon"], [-14, -20, 45, "fire"],
			[14, -20, 45, "fire"], [-11, 2, 70, "frost"], [11, 2, 70, "frost"], [-12, -44, 25, "arrow"],
			[12, -44, 25, "arrow"],
		],
		"bosses": [[35.0, 0], [80.0, 1], [120.0, 2], [160.0, 0], [200.0, 1], [235.0, 2]],
		"star": Vector3(-7, 0, 13),
	},
	# ═══════════ 월드 4: 눈 숲 (치료사 -> 번개탑) ═══════════
	{
		"name": "눈길", "new": "치료사",
		"time": 200.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 6.0, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 35.0, "giant_gap": 18.0, "healer_from": 30.0, "healer_gap": 16.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-10, 0, -48), Vector3(-10, 0, -34), Vector3(8, 0, -26), Vector3(8, 0, -12),
				Vector3(0, 0, -4), Vector3(0, 0, 12)]},
			{"open_at": 35.0, "mult": 1.5, "pts": [
				Vector3(16, 0, -48), Vector3(16, 0, -34), Vector3(8, 0, -26), Vector3(8, 0, -12),
				Vector3(0, 0, -4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 6, 5, "arrow"], [4, 4, 15, "arrow"], [-3, -7, 35, "cannon"], [12, -18, 20, "arrow"],
			[4, -20, 45, "fire"], [-6, -40, 25, "arrow"], [12, -40, 40, "cannon"], [-4, 0, 40, "barracks"],
			[8, -6, 70, "frost"], [-9, -29, 60, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 1], [140.0, 0], [175.0, 1]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "얼음 호수", "new": "",
		"time": 200.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 6.5, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 25.0, "giant_gap": 14.0, "healer_from": 15.0, "healer_gap": 10.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(0, 0, -48), Vector3(0, 0, -40), Vector3(12, 0, -34), Vector3(12, 0, -26),
				Vector3(-10, 0, -18), Vector3(-10, 0, -8), Vector3(0, 0, -2), Vector3(0, 0, 12)]},
			{"open_at": 60.0, "mult": 1.7, "pts": [
				Vector3(-16, 0, -48), Vector3(-16, 0, -26), Vector3(-10, 0, -18), Vector3(-10, 0, -8),
				Vector3(0, 0, -2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 6, 5, "arrow"], [-4, 5, 15, "arrow"], [3, -4, 35, "cannon"], [-6, -12, 30, "fire"],
			[4, -19, 45, "cannon"], [-2, -37, 25, "arrow"], [16, -30, 40, "arrow"], [0, -26, 60, "frost"],
			[-14, -12, 50, "barracks"], [-12, -32, 35, "cannon"], [4, 2, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 1], [130.0, 0], [165.0, 1]],
		"star": Vector3(7, 0, 13),
	},
	{
		"name": "번개 골짜기", "new": "번개탑",
		"time": 210.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 12.0, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 45.0, "giant_gap": 16.0, "healer_from": 45.0, "healer_gap": 14.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-6, 0, -48), Vector3(-6, 0, -30), Vector3(-16, 0, -20), Vector3(-16, 0, -8),
				Vector3(-6, 0, 0), Vector3(0, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.4, "pts": [
				Vector3(6, 0, -48), Vector3(6, 0, -30), Vector3(16, 0, -20), Vector3(16, 0, -8),
				Vector3(6, 0, 0), Vector3(0, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-5, -4, 30, "lightning"], [-4, 8, 5, "arrow"], [4, 8, 15, "arrow"], [-3, -27, 45, "cannon"],
			[-12, -12, 20, "arrow"], [12, -12, 20, "arrow"], [-10, -34, 35, "cannon"], [10, -34, 35, "cannon"],
			[-2, -38, 60, "lightning"], [-18, -24, 45, "fire"], [18, -24, 45, "frost"], [-9, 3, 70, "barracks"],
			[9, 3, 70, "barracks"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [130.0, 0], [170.0, 1]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "얼어붙은 협곡", "new": "",
		"time": 240.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 15.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 35.0, "giant_gap": 14.0, "healer_from": 35.0, "healer_gap": 14.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(16, 0, -46), Vector3(16, 0, -20), Vector3(6, 0, -10), Vector3(6, 0, 2),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(-16, 0, -46), Vector3(-16, 0, -20), Vector3(-6, 0, -10), Vector3(-6, 0, 2),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 75.0, "mult": 1.8, "pts": [
				Vector3(0, 0, -50), Vector3(0, 0, -18), Vector3(-6, 0, -10), Vector3(-6, 0, 2),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 10, 5, "arrow"], [2, -4, 40, "barracks"], [10, -6, 15, "arrow"], [-10, -6, 15, "arrow"],
			[4, -24, 35, "cannon"], [-12, -28, 35, "cannon"], [12, -36, 25, "arrow"], [-1, -10, 60, "lightning"],
			[-12, -36, 45, "fire"], [9, 4, 70, "frost"], [-9, 4, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 2], [135.0, 1], [185.0, 0], [215.0, 2]],
		"star": Vector3(7, 0, 13),
	},
	{
		"name": "눈보라 요새", "new": "",
		"time": 260.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 17.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 45.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 50.0, "giant_gap": 16.0, "healer_from": 50.0, "healer_gap": 14.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(16, 0, -48), Vector3(16, 0, -28), Vector3(8, 0, -20), Vector3(8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 45.0, "mult": 1.4, "pts": [
				Vector3(-16, 0, -48), Vector3(-16, 0, -28), Vector3(-8, 0, -20), Vector3(-8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 90.0, "mult": 1.7, "pts": [
				Vector3(0, 0, -52), Vector3(0, 0, -30), Vector3(8, 0, -20), Vector3(8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 10, 5, "arrow"], [4, -6, 40, "barracks"], [12, -8, 15, "arrow"], [-12, -8, 15, "arrow"],
			[3, -20, 60, "catapult"], [4, -34, 35, "lightning"], [-12, -36, 35, "cannon"], [14, -20, 45, "fire"],
			[-14, -20, 45, "fire"], [11, 2, 70, "frost"], [-11, 2, 70, "frost"], [12, -44, 25, "arrow"],
			[-12, -44, 25, "lightning"],
		],
		"bosses": [[35.0, 0], [80.0, 1], [120.0, 2], [160.0, 0], [200.0, 1], [235.0, 2]],
		"star": Vector3(7, 0, 13),
	},
	# ═══════════ 월드 5: 왕도 (분열병 -> 금고) ═══════════
	{
		"name": "성문 앞길", "new": "분열병",
		"time": 210.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 14.0, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 40.0, "giant_gap": 18.0, "healer_from": 45.0, "healer_gap": 16.0,
		"split_from": 20.0, "split_every": 14,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(0, 0, -48), Vector3(0, 0, -34), Vector3(-12, 0, -24), Vector3(-12, 0, -10),
				Vector3(0, 0, -2), Vector3(0, 0, 12)]},
			{"open_at": 40.0, "mult": 1.5, "pts": [
				Vector3(16, 0, -48), Vector3(16, 0, -24), Vector3(8, 0, -14), Vector3(0, 0, -2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 6, 5, "arrow"], [-4, 4, 15, "arrow"], [-8, -14, 30, "arrow"], [5, -17, 45, "cannon"],
			[-16, -16, 40, "fire"], [10, -9, 20, "arrow"], [-4, -40, 25, "arrow"], [4, -38, 35, "cannon"],
			[-6, -2, 60, "frost"], [4, 2, 60, "barracks"], [-12, -29, 50, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 1], [140.0, 0], [180.0, 1]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "시장 거리", "new": "",
		"time": 210.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 8.0, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 35.0, "giant_gap": 16.0, "healer_from": 40.0, "healer_gap": 14.0,
		"split_from": 20.0, "split_every": 14,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(10, 0, -48), Vector3(10, 0, -34), Vector3(-8, 0, -26), Vector3(-8, 0, -12),
				Vector3(0, 0, -4), Vector3(0, 0, 12)]},
			{"open_at": 35.0, "mult": 1.5, "pts": [
				Vector3(-16, 0, -48), Vector3(-16, 0, -34), Vector3(-8, 0, -26), Vector3(-8, 0, -12),
				Vector3(0, 0, -4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 6, 5, "arrow"], [-4, 4, 15, "arrow"], [3, -7, 35, "cannon"], [-12, -18, 20, "arrow"],
			[-4, -20, 45, "fire"], [6, -40, 25, "arrow"], [-12, -40, 40, "cannon"], [4, 0, 40, "barracks"],
			[-8, -6, 70, "frost"], [9, -29, 60, "lightning"],
		],
		"bosses": [[40.0, 0], [90.0, 1], [140.0, 0], [175.0, 1]],
		"star": Vector3(7, 0, 13),
	},
	{
		"name": "왕실 금고", "new": "금고",
		"time": 220.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 18.0, "row_start": 0.28, "row_end": 0.17,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 45.0, "giant_gap": 16.0, "healer_from": 45.0, "healer_gap": 14.0,
		"split_from": 25.0, "split_every": 14,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-6, 0, -48), Vector3(-6, 0, -30), Vector3(-16, 0, -20), Vector3(-16, 0, -8),
				Vector3(-6, 0, 0), Vector3(0, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.4, "pts": [
				Vector3(6, 0, -48), Vector3(6, 0, -30), Vector3(16, 0, -20), Vector3(16, 0, -8),
				Vector3(6, 0, 0), Vector3(0, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-5, -4, 40, "treasury"], [-4, 8, 5, "arrow"], [4, 8, 15, "arrow"], [-3, -27, 45, "cannon"],
			[-12, -12, 20, "arrow"], [12, -12, 20, "arrow"], [-10, -34, 35, "cannon"], [10, -34, 35, "lightning"],
			[-2, -38, 60, "catapult"], [-18, -24, 45, "fire"], [18, -24, 45, "frost"], [-9, 3, 70, "barracks"],
			[9, 3, 70, "barracks"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [130.0, 0], [175.0, 1]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "세 갈래 성벽", "new": "",
		"time": 240.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 19.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 35.0, "giant_gap": 14.0, "healer_from": 35.0, "healer_gap": 14.0,
		"split_from": 25.0, "split_every": 14,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(12, 0, -44), Vector3(12, 0, -20), Vector3(4, 0, -8), Vector3(4, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(-12, 0, -44), Vector3(-12, 0, -20), Vector3(-4, 0, -8), Vector3(-4, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 70.0, "mult": 1.8, "pts": [
				Vector3(0, 0, -48), Vector3(0, 0, -26), Vector3(-4, 0, -8), Vector3(-4, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[0, 5, 5, "arrow"], [0, -3, 40, "barracks"], [8, 0, 15, "arrow"], [-8, 0, 15, "arrow"],
			[5, -17, 35, "cannon"], [-8, -24, 35, "cannon"], [16, -28, 45, "fire"], [-16, -28, 45, "fire"],
			[8, -34, 25, "arrow"], [-8, -34, 25, "arrow"], [4, -24, 70, "lightning"], [-10, -9, 60, "treasury"],
			[0, -12, 80, "barracks"],
		],
		"bosses": [[40.0, 0], [90.0, 2], [140.0, 1], [190.0, 0], [215.0, 2]],
		"star": Vector3(7, 0, 13),
	},
	{
		"name": "왕좌", "new": "",
		"time": 280.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 22.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 45.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 60.0, "giant_gap": 16.0, "healer_from": 60.0, "healer_gap": 14.0,
		"split_from": 30.0, "split_every": 16,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-16, 0, -48), Vector3(-16, 0, -28), Vector3(-8, 0, -20), Vector3(-8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.4, "pts": [
				Vector3(16, 0, -48), Vector3(16, 0, -28), Vector3(8, 0, -20), Vector3(8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 70.0, "mult": 1.7, "pts": [
				Vector3(0, 0, -52), Vector3(0, 0, -30), Vector3(-8, 0, -20), Vector3(-8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
			{"open_at": 150.0, "mult": 1.9, "pts": [
				Vector3(0, 0, -52), Vector3(0, 0, -30), Vector3(8, 0, -20), Vector3(8, 0, 0),
				Vector3(0, 0, 6), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 10, 5, "arrow"], [-4, -6, 40, "barracks"], [-12, -8, 15, "arrow"], [12, -8, 15, "arrow"],
			[-3, -20, 60, "catapult"], [-4, -34, 35, "cannon"], [12, -36, 35, "cannon"], [-14, -20, 45, "fire"],
			[14, -20, 45, "lightning"], [-11, 2, 70, "frost"], [11, 2, 70, "treasury"], [-12, -44, 25, "arrow"],
			[12, -44, 25, "arrow"],
		],
		"bosses": [[35.0, 0], [80.0, 1], [120.0, 2], [160.0, 3], [200.0, 0], [235.0, 1], [260.0, 2]],
		"star": Vector3(-7, 0, 13),
	},
	# ═══════════ 월드 6: 검은 성 (공성추, v0.24.0) ═══════════
	# 공성추: 느리고 튼튼하며 회관에 닿으면 크게 깎는다(hall_dmg). 왕이 쫓아가 베어야 하는 적
	{
		"name": "검은 숲길", "new": "공성추",
		"time": 230.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 13.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 45.0, "giant_gap": 16.0, "healer_from": 45.0, "healer_gap": 14.0,
		"split_from": 25.0, "split_every": 14, "ram_from": 30.0, "ram_gap": 22.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-14, 0, -48), Vector3(-14, 0, -30), Vector3(0, 0, -22), Vector3(0, 0, -4), Vector3(0, 0, 12)]},
			{"open_at": 35.0, "mult": 1.5, "pts": [
				Vector3(14, 0, -48), Vector3(14, 0, -30), Vector3(0, 0, -22), Vector3(0, 0, -4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 6, 5, "arrow"], [-4, 2, 15, "arrow"], [-4, -12, 20, "arrow"], [4, -12, 35, "cannon"],
			[-10, -40, 25, "arrow"], [10, -40, 25, "arrow"], [-6, -30, 45, "fire"], [5, -29, 50, "frost"],
			[-18, -36, 40, "cannon"], [18, -36, 60, "lightning"], [4, -4, 70, "barracks"], [-7, -22, 60, "catapult"],
		],
		"bosses": [[40.0, 0], [90.0, 1], [140.0, 0], [190.0, 1]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "해자 다리", "new": "",
		"time": 240.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 14.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 40.0, "giant_gap": 15.0, "healer_from": 40.0, "healer_gap": 14.0,
		"split_from": 25.0, "split_every": 14, "ram_from": 35.0, "ram_gap": 20.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-16, 0, -48), Vector3(-16, 0, -32), Vector3(0, 0, -20), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(16, 0, -48), Vector3(16, 0, -32), Vector3(0, 0, -20), Vector3(0, 0, 12)]},
			{"open_at": 80.0, "mult": 1.8, "pts": [
				Vector3(0, 0, -52), Vector3(0, 0, -20), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 6, 5, "arrow"], [-4, 2, 15, "arrow"], [-4, -8, 40, "cannon"], [4, -12, 20, "arrow"],
			[-4, -40, 25, "arrow"], [4, -44, 35, "cannon"], [-10, -22, 45, "fire"], [10, -22, 45, "frost"],
			[-20, -42, 30, "arrow"], [20, -42, 60, "lightning"], [-4, -28, 60, "catapult"], [4, -2, 70, "barracks"],
			[4, -30, 60, "treasury"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [130.0, 2], [175.0, 0], [210.0, 1]],
		"star": Vector3(7, 0, 13),
	},
	{
		"name": "망루 언덕", "new": "",
		"time": 250.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 12.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 40.0, "giant_gap": 14.0, "healer_from": 40.0, "healer_gap": 13.0,
		"split_from": 25.0, "split_every": 13, "ram_from": 30.0, "ram_gap": 18.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-8, 0, -50), Vector3(-8, 0, -38), Vector3(10, 0, -30), Vector3(10, 0, -16),
				Vector3(-6, 0, -8), Vector3(0, 0, 2), Vector3(0, 0, 12)]},
			{"open_at": 35.0, "mult": 1.5, "pts": [
				Vector3(20, 0, -50), Vector3(20, 0, -38), Vector3(10, 0, -30), Vector3(10, 0, -16),
				Vector3(-6, 0, -8), Vector3(0, 0, 2), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 7, 5, "arrow"], [-4, 6, 15, "arrow"], [4, -8, 20, "arrow"], [-8, -11, 35, "cannon"],
			[6, -22, 45, "fire"], [14, -22, 50, "frost"], [0, -30, 40, "cannon"], [-12, -44, 25, "arrow"],
			[16, -44, 30, "arrow"], [0, -39, 60, "lightning"], [-7, -2, 70, "barracks"], [18, -31, 60, "catapult"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [130.0, 0], [175.0, 1], [220.0, 0]],
		"star": Vector3(-7, 0, 13),
	},
	{
		"name": "네 갈래 진영", "new": "",
		"time": 260.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 20.0, "row_start": 0.28, "row_end": 0.16,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 30.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 40.0, "giant_gap": 15.0, "healer_from": 40.0, "healer_gap": 14.0,
		"split_from": 25.0, "split_every": 14, "ram_from": 35.0, "ram_gap": 18.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-20, 0, -44), Vector3(-20, 0, -20), Vector3(-6, 0, -10), Vector3(0, 0, 0), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.5, "pts": [
				Vector3(20, 0, -44), Vector3(20, 0, -20), Vector3(6, 0, -10), Vector3(0, 0, 0), Vector3(0, 0, 12)]},
			{"open_at": 70.0, "mult": 1.8, "pts": [
				Vector3(-6, 0, -52), Vector3(-6, 0, -10), Vector3(0, 0, 0), Vector3(0, 0, 12)]},
			{"open_at": 130.0, "mult": 2.0, "pts": [
				Vector3(6, 0, -52), Vector3(6, 0, -10), Vector3(0, 0, 0), Vector3(0, 0, 12)]},
		],
		"plots": [
			[4, 7, 5, "arrow"], [-4, 7, 15, "arrow"], [-2, -12, 40, "cannon"], [-11, -9, 20, "arrow"],
			[11, -9, 20, "arrow"], [-16, -30, 45, "fire"], [16, -30, 45, "frost"], [-2, -30, 60, "lightning"],
			[-24, -32, 30, "arrow"], [24, -32, 30, "arrow"], [2, -42, 60, "catapult"], [-5, 0, 70, "barracks"],
			[5, 0, 60, "treasury"],
		],
		"bosses": [[40.0, 0], [85.0, 1], [125.0, 2], [165.0, 3], [205.0, 0], [235.0, 1]],
		"star": Vector3(7, 0, 13),
	},
	{
		"name": "검은 성", "new": "",
		"time": 300.0, "hall_hp": 100,
		"hp_start": 1, "hp_ramp": 22.0, "row_start": 0.28, "row_end": 0.15,
		"shield_from": 10.0, "shield_every": 5, "cav_from": 40.0, "cav_gap": 10.0, "cav_count": 4,
		"giant_from": 50.0, "giant_gap": 14.0, "healer_from": 50.0, "healer_gap": 13.0,
		"split_from": 30.0, "split_every": 14, "ram_from": 40.0, "ram_gap": 16.0,
		"lanes": [
			{"open_at": 0.0, "mult": 1.0, "pts": [
				Vector3(-18, 0, -50), Vector3(-18, 0, -30), Vector3(-8, 0, -22), Vector3(-8, 0, -2),
				Vector3(0, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 30.0, "mult": 1.4, "pts": [
				Vector3(18, 0, -50), Vector3(18, 0, -30), Vector3(8, 0, -22), Vector3(8, 0, -2),
				Vector3(0, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 75.0, "mult": 1.7, "pts": [
				Vector3(0, 0, -54), Vector3(0, 0, -32), Vector3(-8, 0, -22), Vector3(-8, 0, -2),
				Vector3(0, 0, 4), Vector3(0, 0, 12)]},
			{"open_at": 150.0, "mult": 1.9, "pts": [
				Vector3(0, 0, -54), Vector3(0, 0, -32), Vector3(8, 0, -22), Vector3(8, 0, -2),
				Vector3(0, 0, 4), Vector3(0, 0, 12)]},
		],
		"plots": [
			[-4, 10, 5, "arrow"], [-4, -12, 40, "barracks"], [-12, -6, 15, "arrow"], [12, -6, 15, "arrow"],
			[-3, -22, 60, "catapult"], [-4, -40, 35, "cannon"], [14, -40, 35, "cannon"], [-12, -18, 45, "fire"],
			[12, -18, 45, "lightning"], [-11, 1, 70, "frost"], [11, 1, 70, "treasury"], [-14, -44, 25, "arrow"],
			[14, -44, 25, "arrow"],
		],
		"bosses": [[35.0, 0], [80.0, 1], [120.0, 2], [160.0, 3], [200.0, 0], [235.0, 1], [265.0, 2], [285.0, 3]],
		"star": Vector3(-7, 0, 13),
	},
]
