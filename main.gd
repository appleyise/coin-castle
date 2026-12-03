extends Node3D
## Coin Castle  (스테이지 25개 · 탑 8종 · 적 6종 · 모바일 세로 화면). 지금 버전은 아래 VERSION
##
## 파일 구성
##   stages.gd  스테이지·탑·적의 숫자와 좌표 (맵, 난이도, 탑 성능, 적이 나오는 방식은 거기서 고친다)
##   main.gd    게임 로직 전부 (이 파일). 화면에 보이는 것은 전부 코드로 만든다.
##
## 그리기: 적·코인·섬광·나무는 노드를 하나씩 만들지 않고 종류별 묶음(MultiMesh)으로 한꺼번에 그린다 (v0.27).
##   적의 자리는 enemies[i].pos, 코인은 coin_list[i].pos. 보스·탑·병사·기사·왕만 노드다.
##
## 흐름: 스테이지 선택 화면 -> 플레이 -> 결과 화면(다음 / 다시 / 선택)
##   화면을 바꿀 때마다 장면을 통째로 다시 읽는다. 어느 화면인지는 아래 static 변수 2개가 기억한다.
##   (static = 장면을 다시 읽어도 지워지지 않는 변수. C의 static 전역과 같다)
##
## 매 프레임 순서 (_process):
##   왕 이동 -> 적 스폰/이동 -> 왕 공격 -> 탑 공격 -> 불바닥 -> 병사 -> 코인 -> 칸 결제 -> 카메라/HUD
##
## v0.8에서 바뀐 것
##   - 스테이지 5개, 깰 때마다 새 탑 해금: 화살 -> 대포 -> 화염 -> 병영(파란 병사) -> 얼음
##   - 칸마다 지을 탑이 정해져 있다 (칸에 이름이 써 있다). 고르는 메뉴 없음
##   - 영상 요소: 탑 사이 울타리(2단계부터 돌벽), 병영에서 나오는 파란 병사, 막바지에 해가 진다
##   - 모바일: 세로 화면, 화면을 누르고 끌면 그 방향으로 이동(떠 있는 조이스틱), 버튼식 메뉴
##   - 진행 상황(몇 스테이지까지 열었는지) 저장
##
## v0.9에서 바뀐 것
##   - 난이도 상향: 적 체력이 더 빨리 오르고 줄이 더 촘촘 (stages.gd), 보스 체력 30 -> 40배, 전체+1 첫 가격 200 -> 300
##   - 울타리는 길을 가로지르지 않는다 (길 건너편 탑과는 잇지 않고, 같은 편에서 가장 가까운 탑과 잇는다)
##
## v0.11에서 바뀐 것
##   - 적 종류 추가 (stages.gd의 UNITS): 방패병 = 느리고 체력 3배, 몇 줄마다 한 줄씩 섞여 온다
##                                      기병 = 2배 빠르고 체력 1.5배, 몇 초마다 한 줄로 서너 마리가 달려온다
##   - 난이도 한 번 더 상향 (체력 증가 12~16초마다, 줄 간격 더 촘촘)
##
## v0.12에서 바뀐 것
##   - 스테이지 번호를 "월드-칸"(1-1 ~ 5-5)으로. 지금은 월드 1~2의 10개만 있고 나머지는 "준비 중"
##   - 영구 재화 "보석": 판이 끝나면 받는다. 홈 화면 "강화"에서 시작 코인·회관 체력·왕 범위·자석 범위를 올린다
##   - 테스트용 명령줄 옵션 (아래 _parse_test_args 참고). 자동 플레이 봇으로 난이도를 터미널에서 잴 수 있다

const Data := preload("res://stages.gd")

static var current_stage := 0   # 지금 할 스테이지 번호 (0부터. 0 = 1-1, 5 = 2-1)
static var show_menu := true    # true면 홈 화면을 띄운다
static var menu_world := 0      # 홈 화면에서 보고 있는 월드 (0부터)
static var menu_page := "stages"   # 홈 화면 안의 쪽: "stages" = 스테이지 고르기, "upgrades" = 강화
static var cheat_taps := 0       # 홈 화면 맨 아래 버전 글자를 누른 횟수. 5번 누르면 "전부 열기"가 나타난다 (데모에서는 숨겨 둔다)
static var endless := false      # 끝없는 판: 시간 제한 없이 회관이 무너질 때까지. 홈 화면에서 고른다 (테스트: --endless)
static var hard := false         # 어려움 판 (v0.31): 같은 맵에 적 체력 배수 + 판마다 도전 조건 (stages.gd HARD). 테스트: --hard
static var test_cam_at := Vector3.ZERO   # --camat=x:z : 카메라가 왕 대신 이 자리를 비춘다 (화면 찍기용)
static var test_cam_on := false

# 테스트용 명령줄 옵션. Godot 실행 명령 끝에 -- 를 쓰고 그 뒤에 붙인다. 예:
#   Godot..._console.exe --headless --path . --fixed-fps 60 -- --stage=1-3 --bot --quit
#   --stage=1-3   홈 화면을 건너뛰고 그 스테이지를 바로 시작
#   --bot         왕을 자동으로 움직인다 (코인 줍기, 살 수 있는 칸 사기, 회관에 가까운 적 잡기)
#   --quit        판이 끝나면 결과를 한 줄 찍고 종료
#   --validate    모든 스테이지의 칸 배치를 검사하고 종료
#   --upgrades=N  모든 영구 강화를 N단계로 놓고 시작 (기본 0. 저장 파일은 읽지도 쓰지도 않는다)
#   --upg=키:N    강화 하나만 N단계로 (예: --upg=knights:2). --upgrades와 같이 쓰면 이쪽이 우선
#   --rule=키:값  (--hard와 같이) 어려움 판 조건 하나를 바꿔서 시작. 예: --rule=hp:2.0 --rule=speed:-
#   --set=키:값   그 스테이지의 숫자 하나를 바꿔서 시작. 예: --set=hp_ramp:10 --set=row_end:0.15
#   --shot=경로   잠시 뒤 화면을 PNG로 저장하고 종료 (--headless 없이). --page=upgrades 와 같이 쓰면 강화 화면
#   --seed=N      난수 씨앗 고정. --fixed-fps 60과 같이 쓰면 같은 판이 그대로 다시 나온다 (RESULT 줄이 글자까지 같다).
#                 로직을 안 바꾸는 정리·최적화를 한 뒤에는 고치기 전후의 RESULT 줄을 diff로 비교한다
#   --hard        어려움 판으로 (--endless와 같이 쓰지 않는다)
#   --perf        판이 끝날 때 PERF 한 줄: 프레임당 스크립트 시간(avg_ms, --headless에서만 믿을 만하다),
#                 최대 적·코인 수, 그리기 명령 수(peak_draws, 창을 띄워야 나온다), 노드 수
# 10개를 한 번에 돌리려면 tools/run_all.sh (Git Bash에서: sh tools/run_all.sh)
# --fixed-fps 60 은 Godot 자체 옵션으로, 실제 시간과 상관없이 1/60초씩 진행시켜 빨리 돌게 한다.
static var test_parsed := false
static var test_mode := false
static var test_bot := false
static var test_quit := false
static var test_upgrades := 0
static var test_upg_overrides := {}   # --upg=키:N 으로 강화 하나만 따로 정한다 (--upgrades보다 우선)
static var test_rule_overrides := {}  # --rule=hp:2.0 처럼 어려움 판 조건 하나를 바꿔서 돌려볼 때 (값 - 는 빼기)
static var test_overrides := {}   # --set=hp_ramp:10 처럼 스테이지 숫자 하나를 바꿔서 돌려볼 때
static var test_seed := -1        # --seed=N: 난수 씨앗을 고정한다. --fixed-fps와 같이 쓰면 같은 판이 그대로 다시 나온다
static var test_perf := false     # --perf: 판이 끝날 때 프레임 시간·그리기 횟수·최대 적 수를 PERF 한 줄로 찍는다

const VERSION := "v0.32"        # 홈 화면 하단에 표시된다. 고칠 때마다 올린다
const SAVE_PATH := "user://save.cfg"
# 저장 형식 번호. 저장 파일의 [meta] save_version에 적힌다 (v0.26까지의 파일에는 없다 = 0).
# 형식을 바꿀 때 이 번호를 올리고, _load_progress에서 "읽은 번호 < 새 번호"일 때 옮기는 코드를 넣는다.
const SAVE_VERSION := 2   # v0.28: [settings] sound 추가 (없으면 켜짐). v0.31: [hard] 어려움 판 별 추가 (없으면 0 = 안 깸이라 옮길 것 없음)

# ───────────── 스테이지와 무관한 밸런스 숫자 ─────────────
const KING_SPEED := 9.0            # 왕 이동 속도 (m/s)
const KING_RANGE := 2.3            # 왕이 휘두르는 범위(반지름)
const KING_ATTACK_INTERVAL := 0.35 # 휘두르는 간격(초)
const KING_MAX_HITS := 3           # 한 번에 맞히는 쫄몹 수 (보스는 별개로 항상 맞는다). 영구 강화로 늘어난다
# 왕 공격력 = 지금 나오는 쫄몹 체력 (항상 한 방)

const ENEMY_SPEED := 2.4
const ROW_OFFSETS := [-0.75, 0.0, 0.75]  # 한 줄에 서는 자리 (길 중심에서 좌우 거리)
const MAX_ENEMIES := 500
const SLOW_FACTOR := 0.45          # 얼음에 맞은 적의 속도 배수
const SLOW_SECONDS := 2.5
const HEAL_EVERY := 2.0           # 치료사가 주변 적을 치료하는 간격(초)
const HEAL_RADIUS := 3.0          # 치료 범위

const BOSS_HP_PER_LEVEL := 40      # 보스 체력 = 이 값 x 그 시점의 쫄몹 체력
const BOSS_SPEED := 1.4
const BOSS_HALL_DAMAGE := 25
const BOSS_COINS := 30

const COIN_PULL_RANGE := 1.6       # 이 안에 들어온 코인만 왕에게 끌려온다 (직접 걸어가서 먹는다)
const COIN_PICKUP_RANGE := 0.8
const MAX_COINS_ON_GROUND := 500   # 넘치면 가장 오래된 코인이 사라진다

# 보스가 떨구는 아이템 (둘 중 하나가 랜덤으로 나온다)
const PICKUP_RANGE := 1.3          # 아이템을 줍는 거리
const HOURGLASS_SECONDS := 3.5     # 모래시계: 화면의 모든 적이 멈춰 있는 시간
const TORCH_SECONDS := 9.0         # 횃불: 왕 주변에 불 오라가 도는 시간
const TORCH_RADIUS := 3.2          # 불 오라 반지름
const TORCH_TICK := 0.4            # 불 오라 피해 간격. 피해 = 지금 쫄몹 체력 (쫄몹은 한 방)

# 기사 (보석 강화로 늘어난다. 왕을 따라다니며 근처 적을 친다)
const KNIGHT_INTERVAL := 1.1       # 기사 한 명의 공격 간격. 피해 = 지금 쫄몹 체력, 한 번에 한 마리
const KNIGHT_LEASH := 4.5          # 왕에게서 이 거리 안의 적만 쫓는다
const KNIGHT_HIT_RANGE := 1.3
const KNIGHT_SPEED_MULT := 1.15    # 왕보다 조금 빨라야 뒤처지지 않는다

const PLOT_RADIUS := 1.5           # 칸 위에 섰다고 치는 거리
const PLOT_PAY_RATE := 30.0        # 칸에 처음 올라섰을 때 초당 빠져나가는 코인 수
const PLOT_PAY_ACCEL := 3.0        # 서 있는 1초마다 속도가 300%씩 더해진다
const PLOT_PAY_DELAY := 0.3         # 칸에 이만큼 머물러야 결제가 시작된다 (지나가다 코인이 새지 않게)
const TOWER_MAX_LEVEL := 3         # 강화 가격: 2단계 = 원가x2, 3단계 = 원가x4
const TOWER_TINTS := [Color(0.62, 0.44, 0.28), Color(0.60, 0.60, 0.64), Color(0.95, 0.82, 0.50)]   # 단계별 몸통 색 (나무, 돌, 금빛 돌)
const STAR_COST := 300             # "모든 탑 공격력 +1" 첫 가격. 살 때마다 2배
const RATE_COST := 300             # "모든 탑 공격속도" 첫 가격. 살 때마다 2배. 칸은 회관을 사이에 두고 전체+1 칸 반대편
const RATE_STEP := 0.10            # 한 번 살 때마다 탑·병사 공격 횟수 +10% (간격 = 원래 간격 / (1 + 0.1 x 산 횟수))
const HOUSE_COSTS := [150, 250, 400]   # 울타리 안 집: 한 채씩 차례로 열린다 (최대 3채)
const HOUSE_GEM_BONUS := 0.15          # 집 한 채마다 판 끝 보석 +15% (이기든 지든)
const ENDLESS_BOSS_GAP := 35.0         # 끝없는 판: 적힌 보스가 다 나온 뒤에는 이 간격으로 길을 돌아가며 보스가 나온다
const ENDLESS_GEM_CAP := 1.5           # 끝없는 판 보석: 진 판과 같은 식(버틴 시간 비율)인데 비율을 이 값까지만 쳐준다
const ENDLESS_RAMP := 15.0             # 끝없는 판: 스테이지 시간을 넘긴 뒤 적 체력이 (넘긴 초 / 이 값)의 제곱만큼 더 오른다

const FIRE_SECONDS := 2.5          # 불바닥이 남는 시간
const FIRE_TICK := 0.5             # 불바닥이 피해를 주는 간격

const SOLDIERS_PER_LEVEL := 3
const SOLDIER_SPEED := 6.0
const SOLDIER_INTERVAL := 0.5      # 병사 한 명의 공격 간격
const SOLDIER_HIT_RANGE := 1.5

const FENCE_MAX_DIST := 14.0       # 이 거리 안의 가장 가까운 탑과 울타리로 이어진다

const JOY_RADIUS := 80.0           # 조이스틱 반지름(화면 픽셀)
const HALL_BAR_LEN := 6.0          # 회관 뒤(적이 오는 반대편) 바닥에 깔린 체력바 길이(월드 단위)
const HALL_BAR_BACK := 6.6         # 회관 문 쪽 끝에서 체력바까지 거리(+z, 화면 아래쪽)
const ARROW_EDGE := 56.0           # 아이템 화살표가 화면 가장자리에서 떨어진 거리(픽셀)

# ───────────── 한꺼번에 그리기용 ─────────────
const PILE_CELL := 0.8             # 코인 무더기: 바닥을 이 크기 칸으로 나눠 같은 칸의 코인을 위로 쌓는다
const PILE_MAX := 30               # 한 무더기에 쌓이는 높이 한도(개). 넘는 코인은 맨 위에 겹쳐 그린다
# 울타리 등급: 양쪽 탑의 단계 중 낮은 쪽을 따른다. [두께, 높이, 색] (1단계 나무, 2단계 돌, 3단계 금빛 돌)
const FENCE_STYLES := [
	[0.22, 1.0, Color(0.45, 0.30, 0.18)], [0.55, 1.5, Color(0.62, 0.63, 0.68)], [0.60, 1.7, Color(0.90, 0.68, 0.20)],
]
const DYING_SLOTS := 96           # 종류마다 쓰러지는 연출용으로 더 잡아두는 자리
const FLASH_SLOTS := 160           # 동시에 보이는 섬광 수의 한도
const DEATH_SECONDS := 0.17        # 쓰러진 적이 튕겨 오르며 사라지는 시간
const FLASH_SECONDS := 0.18        # 섬광이 커지며 사라지는 시간
const FX_NONE := Color(0, 0, 0, 0) # 적 한 마리의 표시 상태 (셰이더로 넘어간다): 평소
const FX_FLASH := Color(1, 0, 0, 0)   # 방금 맞음 (하얗게)
const FX_ICE := Color(0, 1, 0, 0)     # 얼음·모래시계 (하늘색)
# 셰이더 = 그래픽카드에서 도는 작은 프로그램. 적 모형의 꼭짓점 색을 그대로 칠하되, 위 상태에 따라 하얗게/하늘색으로 바꾼다.
const UNIT_SHADER := "
shader_type spatial;
uniform vec3 ice : source_color = vec3(0.55, 0.8, 1.0);
varying vec2 fx;
void vertex() {
	fx = INSTANCE_CUSTOM.xy;
}
void fragment() {
	float white = step(0.5, fx.x);
	ALBEDO = mix(COLOR.rgb, ice, step(0.5, fx.y)) * (1.0 - white);
	EMISSION = vec3(white);
	ROUGHNESS = 1.0;
}
"
# 코인: 눕혀 만든 원통을 세워서(x축 90도) y축으로 빙글 돌린다. 도는 각도 spin은 매 프레임 한 번만 넘긴다.
const COIN_SHADER := "
shader_type spatial;
uniform vec3 albedo : source_color = vec3(1.0, 0.8, 0.15);
uniform float spin = 0.0;
void vertex() {
	vec3 v = vec3(VERTEX.x, -VERTEX.z, VERTEX.y);
	vec3 n = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
	float c = cos(spin);
	float s = sin(spin);
	VERTEX = vec3(c * v.x + s * v.z, v.y, c * v.z - s * v.x);
	NORMAL = vec3(c * n.x + s * n.z, n.y, c * n.z - s * n.x);
}
void fragment() {
	ALBEDO = albedo;
	ROUGHNESS = 1.0;
}
"

# ───────────── 게임 상태 ─────────────
var stage: Dictionary          # 지금 스테이지 데이터 (stages.gd의 한 덩어리)
var playing := false

# 저장되는 것
var cleared := 0               # 앞에서부터 깬 스테이지 수 (다음 스테이지 하나가 더 열려 있다)
var gems := 0                  # 영구 재화
var upgrades := {}             # 강화 이름 -> 단계 (stages.gd의 UPGRADES)
var stars := {}                # 스테이지 번호(0부터) -> 가장 많이 받은 별 (0~3)

# 영구 강화가 반영된 값 (판 시작 때 정해진다)
var king_hits := KING_MAX_HITS
var king_speed := KING_SPEED
var king_ring: MeshInstance3D  # 왕 발밑의 공격 범위 표시
var pay_mult := 1.0            # 칸 결제 속도 배수 (강화)
var pickups: Array = []        # 보스가 떨군 아이템 {node, age, kind} kind = "hourglass" / "torch"
var freeze_left := 0.0         # 모래시계: 적이 멈춰 있는 남은 시간
var torch_left := 0.0          # 횃불: 불 오라 남은 시간
var torch_tick := 0.0
var torch_ring: MeshInstance3D # 왕 발밑의 불 고리 (횃불 켜져 있을 때만 보인다)
var knights: Array = []        # {node, angle, cd, retarget, target}
var menu_layer: CanvasLayer    # 홈 화면 (쪽을 바꿀 때 지우고 다시 만든다)

var coins := 0
var hall_hp := 100
var hall_max := 100
var hall_bar_fill: MeshInstance3D  # 회관 뒤 바닥 체력바의 채워진 부분 (scale.x = 남은 비율)
var elapsed := 0.0
var kills := 0
var tower_bonus := 0           # 전체+1 칸으로 산 "모든 탑 공격력 +N"
var rate_bonus := 0            # 공격속도 칸을 산 횟수
var houses_built := 0          # 이번 판에 지은 집 수
var house_spots: Array = []    # 이번 판 집 자리 (회관 근처 빈 땅에서 자동으로 고른다)
var boss_index := 0
var row_rules: Array = []       # 줄 단위로 섞여 나오는 적 {kind, from, every, phase} (stages.gd UNITS의 spawn = "row")
var timed_rules: Array = []     # 몇 초마다 나오는 적 {kind, from, gap, count, spacing, jitter, timer} (spawn = "timed")
var pending_splits: Array = []  # 이번 프레임에 쓰러진 분열병 [길, 거리, 갈라져 나올 종류] (다음 프레임에 한 줄로 만든다)
var heal_timer := 0.0           # 다음 치료까지 남은 시간 (모든 치료사가 같이 친다)
var mat_bolt: StandardMaterial3D

var king: Node3D
var king_cd := 0.0
var cam: Camera3D
var cam_base := Vector3.ZERO   # 흔들림을 뺀 카메라 위치
var shake := 0.0
var env: Environment
var sun: DirectionalLight3D
var bounds_min := Vector3.ZERO # 왕이 돌아다닐 수 있는 범위
var bounds_max := Vector3.ZERO

var lanes: Array = []      # {pts, len, rights, yaws, total, open_at, mult, timer, announced, rows}
var enemies: Array = []    # {lane, dist, seg, pos, scale, hp, max_hp, side, phase, flash, slow, speed, boss, dead, kind, ki, unit, big, turns, hp_mult, shape, node, label}
                           # pos·scale이 화면에 그려지는 자리와 크기다. node와 label은 보스만 가진다 (쫄몹은 노드가 없다)
var coin_list: Array = []  # {pos, vel, landed, age, basis}

# 한꺼번에 그리기. MultiMesh = 같은 모형 수백 개를 그리기 명령 한 번으로 그리는 묶음.
# 적·코인·섬광·나무는 노드를 하나씩 만들지 않고, 매 프레임 "몇 번째 것은 어디에"만 적어 넣는다.
var unit_kinds: Array = []         # 적 종류 이름 (stages.gd UNITS의 순서). enemies[i].ki가 이 배열의 번호
var unit_mm: Array = []            # 종류별 MultiMesh
var unit_alive := PackedInt32Array()   # 이번 프레임에 종류별로 그린 살아 있는 적 수
var dying: Array = []              # 쓰러지는 연출 중인 쫄몹 {ki, from, to, sc, rot, t}
var coin_mm: MultiMesh             # 날아가는·끌려오는 코인
var pile_mm: MultiMesh             # 바닥에 쌓인 코인
var pile_heights := {}             # 이번 프레임에 바닥 칸마다 쌓은 코인 수 (칸 번호 -> 개수)
var hall_fence: Node3D             # 회관 둘레 울타리 (건설 칸을 다 지으면 생긴다)
var hall_fence_tier := 0           # 지금 회관 울타리 등급 (0 = 없음, 1 나무, 2 돌, 3 금)
var coin_mat: ShaderMaterial
var coin_serial := 0               # 코인마다 도는 각도를 다르게 하려고 센다
var flash_mm: MultiMesh
var flashes: Array = []            # 섬광 {pos, r, color, flat, t}
var plots: Array = []      # {pos, left, cost, node, label, stand, acc, armed, kind, type, tower, prefix}
var towers: Array = []     # {type, info, pos, cd, node, top, base, level, base_cost}
var patches: Array = []    # 불바닥 {pos, radius, left, tick, dmg, node, mat}
var soldiers: Array = []   # {node, tower, angle, cd, retarget, target}
var fences: Array = []     # 울타리 노드들

# 조이스틱
var joy_active := false
var joy_origin := Vector2.ZERO
var joy_vec := Vector2.ZERO    # -1 ~ 1
var joy_ring: Panel
var joy_knob: Panel

# 연출용 상태
var hud_pop := 0.0
var pickup_streak := 0
var pickup_streak_timer := 0.0
var coin_snd_cd := 0.0
var boom_snd_cd := 0.0
var tick_snd_cd := 0.0
var last_hits := 0
var notice_timer := 0.0

# 공용 자원
var font: SystemFont
var mesh_boss: Mesh
var mesh_coin: CylinderMesh
var mesh_ball: SphereMesh
var mesh_debris: BoxMesh
var mesh_spark: BoxMesh
var mesh_arrow: BoxMesh
var mesh_soldier: Mesh
var mesh_knight: Mesh
var mat_coin: StandardMaterial3D
var mat_white: StandardMaterial3D
var mat_ice: StandardMaterial3D
var mat_arrow: StandardMaterial3D
var mat_vcol: StandardMaterial3D     # 꼭짓점 색을 쓰는 공용 재질 (_compose로 만든 모형용)
var shot_mats := {}            # 탑 종류 -> 탄 재질
var unit_meshes := {}          # 적 종류 -> 모양(색 포함)

# 소리
var snd_coin: AudioStreamPlayer
var snd_boom: AudioStreamPlayer
var snd_swing: AudioStreamPlayer
var snd_tick: AudioStreamPlayer
var snd_build: AudioStreamPlayer
var snd_shoot: AudioStreamPlayer
var snd_win: AudioStreamPlayer     # 클리어 징글 (수식으로 만든 임시음)
var snd_lose: AudioStreamPlayer    # 실패 징글
var sound_on := true              # 소리 켜짐 여부. 저장 파일 [settings] sound
var shadows_on := true            # 그림자 켜짐 여부. 저장 파일 [settings] shadows. 폰에서 느리면 끈다
var endless_best := {}            # 끝없는 판 최고 기록: 스테이지 번호(0부터) -> 버틴 시간(초). 저장 파일 [endless]
var endless_boss_at := 0.0        # 끝없는 판: 스테이지에 적힌 보스가 다 나온 뒤 다음 보스가 나올 시각
var hard_stars := {}              # 어려움 판 별: 스테이지 번호(0부터) -> 1~3 (없으면 안 깸). 저장 파일 [hard]
var rules := {}                   # 이번 판의 도전 조건 (어려움 판이면 stages.gd HARD[스테이지], 보통 판은 비어 있다)
var close_builds := false         # 어려움 판 "탑 N개까지"를 채웠다: 다음 칸 처리 때 남은 건설 칸을 닫는다

# HUD
var hud_layer: CanvasLayer
var lbl_coins: Label
var lbl_info: Label
var lbl_center: Label
var lbl_hall: Label3D           # 회관 뒤 바닥 체력바 위의 숫자
var refund_armed := false       # 보석 되돌리기: 한 번 누르면 확인 상태, 한 번 더 누르면 실행

# 첫 판 안내 (1-1을 아직 못 깬 사람에게만). 단계: 0 움직이기 -> 1 코인 줍기 -> 2 칸에 서기 -> 3 강화 안내 -> 끝(-1)
var tut_step := -1
var tut_timer := 0.0
var tut_start := Vector3.ZERO      # 안내를 시작할 때 왕이 있던 자리 (움직였는지 보려고)
var tut_label: Label
var tut_arrow: Polygon2D           # 지을 칸을 가리키는 화살표 (보스 아이템 화살표와 같은 것)
var tut_finger: Panel              # 끄는 손가락 흉내 (좌우로 움직이는 동그라미)
var btn_speed: Button           # 판 안의 배속 버튼 (x1 / x2)
var perf := {"frames": 0, "sum_ms": 0.0, "max_ms": 0.0, "enemies": 0, "coins": 0, "draws": 0, "nodes": 0}   # --perf 측정값


func _ready() -> void:
	randomize()
	Engine.time_scale = 1.0   # 배속은 판마다 x1에서 시작
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Apple SD Gothic Neo", "sans-serif"])
	_parse_test_args()
	if test_seed >= 0:
		seed(test_seed)
	if test_mode:
		for key in Data.UPGRADES:
			upgrades[key] = mini(test_upgrades, Data.UPGRADES[key].costs.size())
		for key in test_upg_overrides:
			upgrades[key] = mini(int(test_upg_overrides[key]), Data.UPGRADES[key].costs.size())
	else:
		_load_progress()
		AudioServer.set_bus_mute(0, not sound_on)
	if show_menu:
		_build_menu()
		return
	stage = Data.STAGES[current_stage].duplicate()
	for key in test_overrides:
		stage[key] = test_overrides[key]
	if hard:
		rules = Data.HARD[current_stage].duplicate()
		for key in test_rule_overrides:   # --rule=키:값 (어려움 배율 맞출 때만)
			if str(test_rule_overrides[key]) == "-":
				rules.erase(key)
			else:
				rules[key] = test_rule_overrides[key]
	# 영구 강화 반영 (어려움 판 조건이 있으면 그 위에 덮는다)
	hall_max = maxi(1, roundi((int(stage.hall_hp) + int(_upgrade_value("hall_hp"))) * float(rules.get("hall", 1.0))))
	hall_hp = hall_max
	coins = int(rules.get("start_coins", _upgrade_value("start_coins")))
	king_hits = KING_MAX_HITS + int(_upgrade_value("king_hits"))
	king_speed = KING_SPEED + _upgrade_value("king_speed")
	pay_mult = 1.0 + _upgrade_value("pay_speed") / 100.0
	_build_shared_resources()
	_build_spawn_rules()
	_build_sounds()
	_build_lanes()
	_build_world()
	_build_king()
	if not rules.has("no_knights"):
		_add_knights(int(_upgrade_value("knights")))
	for def in stage.plots:
		if str(def[3]) == str(rules.get("ban", "")):
			continue   # 어려움 판: 이 탑 종류는 칸이 없다
		_make_plot(Vector3(def[0], 0, def[1]), int(def[2]), "build", str(def[3]), null)
	_make_plot(stage.star, STAR_COST, "star", "", null)
	_make_plot(_rate_pos(stage), RATE_COST, "rate", "", null)
	house_spots = _house_spots(stage)
	if not house_spots.is_empty():
		_make_plot(house_spots[0], HOUSE_COSTS[0], "house", "", null)
	_build_hud()
	var intro := "%s  %s" % [_stage_id(current_stage), stage.name]
	if str(stage["new"]) != "":
		intro += "\n%s: %s" % ["새 탑" if _new_is_tower(str(stage["new"])) else "새 적", stage["new"]]
	if current_stage == 0 and cleared == 0 and not endless:
		_start_tutorial()   # 처음 하는 사람: 조작법은 아래쪽 안내가 단계별로 알려준다
		_show_notice(intro, 2.0)
	else:
		_show_notice(intro + "\n\n화면을 누르고 끌어서 이동", 3.0)
	if hard:
		_show_notice("%s  %s  (어려움)\n%s" % [_stage_id(current_stage), stage.name, _rules_text(rules)], 3.5)
	if endless:
		_show_notice("%s  %s\n끝없는 판: 회관이 무너질 때까지" % [_stage_id(current_stage), stage.name], 3.0)
		var last_boss := 0.0
		for b in stage.bosses:
			last_boss = maxf(last_boss, float(b[0]))
		endless_boss_at = last_boss + ENDLESS_BOSS_GAP
	playing = true
	if "--gallery" in OS.get_cmdline_user_args():
		_build_gallery()
	if "--icon" in OS.get_cmdline_user_args():
		_build_icon()
	if "--droptest" in OS.get_cmdline_user_args():
		# 테스트용: 화면 안(왕 옆)과 화면 밖(적이 나오는 곳)에 아이템을 하나씩 떨구고, 회관 체력을 깎아둔다
		_drop_pickup(king.position + Vector3(3, 0, -4), "hourglass")
		_drop_pickup(lanes[0].pts[0], "torch")
		hall_hp = int(hall_max * 0.6)
		for k in house_spots.size():   # 집도 미리 다 지어둔다
			_build_house(house_spots[k])
		for i in range(plots.size() - 1, -1, -1):
			if plots[i].kind == "house":
				plots[i].node.queue_free()
				plots.remove_at(i)


## 앱 아이콘용 장면: 망루 + 왕 + 코인 더미를 가까이서 찍는다.
## 사용: --resolution 512x512 -- --stage=1-1 --icon --shotwait=1.5 --shot=icon.png
func _build_icon() -> void:
	playing = false
	hud_layer.visible = false
	var o := Vector3(36, 0, 0)   # 맵 바깥 빈 풀밭
	var t := _build_tower(o + Vector3(1.5, 0, -1.4), "arrow", 10)
	_upgrade_tower(t)
	_upgrade_tower(t)
	king.position = o + Vector3(-1.1, 0, 0.7)
	king.rotation.y = 0.5
	king_ring.visible = false
	var pile := [Vector3(0.6, 0, 1.6), Vector3(1.0, 0, 1.3), Vector3(0.2, 0, 2.0), Vector3(0.9, 0, 2.1), Vector3(1.5, 0, 1.8)]
	for k in pile.size():
		for h in 3 - k % 3:
			var c := MeshInstance3D.new()
			c.mesh = mesh_coin
			c.material_override = mat_coin
			c.position = o + pile[k] + Vector3(0, 0.08 + 0.14 * h, 0)
			add_child(c)
	var vp := get_viewport().get_visible_rect().size
	cam.fov = 38.0 if vp.x >= vp.y else 50.0
	cam.position = o + Vector3(0.0, 7.5, 10.5)
	cam.look_at(o + Vector3(0.2, 2.3, -0.4))


## 테스트용: 왕 앞에 모든 모형을 늘어놓고 카메라를 가까이 댄다 (아트 확인용, --stage와 --shot과 같이 쓴다)
func _build_gallery() -> void:
	playing = false
	lbl_center.visible = false
	var o := Vector3(0, 0, 40)   # 맵 바깥 빈 풀밭
	var types: Array = Data.TOWERS.keys()
	for i in types.size():
		for lv in 3:
			var t := _build_tower(o + Vector3(-9 + i * 4.5, 0, -6 + lv * 4.5), types[i], 10)
			for k in lv:
				_upgrade_tower(t)
	var kinds: Array = Data.UNITS.keys()
	for i in kinds.size():
		var n := MeshInstance3D.new()
		n.mesh = unit_meshes[kinds[i]]
		n.scale = Data.UNITS[kinds[i]].shape * 1.6
		n.position = o + Vector3(-6 + i * 2.2, 0.35 * 1.6, 8)
		add_child(n)
	var b := MeshInstance3D.new()
	b.mesh = mesh_boss
	b.scale = Vector3.ONE * 4.0
	b.position = o + Vector3(3.5, 0.35 * 4.0, 8)
	add_child(b)
	var s := MeshInstance3D.new()
	s.mesh = mesh_soldier
	s.scale = Vector3.ONE * 1.6
	s.position = o + Vector3(7, 0.56, 8)
	add_child(s)
	king.position = o + Vector3(9.5, 0, 8)
	_drop_pickup(o, "hourglass")
	pickups.back().node.position = o + Vector3(4.0, 1.0, 12)   # 진열용: 맵 범위 밖이라 직접 옮긴다
	_drop_pickup(o, "torch")
	pickups.back().node.position = o + Vector3(7.0, 1.0, 12)
	var kn := MeshInstance3D.new()
	kn.mesh = mesh_knight
	kn.scale = Vector3.ONE * 1.6 * 1.2
	kn.position = o + Vector3(1.0, 0.6, 12)
	add_child(kn)
	cam.position = o + Vector3(0, 20, 22)
	cam.look_at(o + Vector3(0, 0, 2), Vector3.UP)


## 0부터 세는 스테이지 순번 -> "1-1" 같은 번호
func _stage_id(index: int) -> String:
	return "%d-%d" % [index / Data.STAGES_PER_WORLD + 1, index % Data.STAGES_PER_WORLD + 1]


# ───────────── 테스트용 명령줄 옵션 ─────────────
func _parse_test_args() -> void:
	if test_parsed:
		return
	test_parsed = true
	var start := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			var v := arg.substr(8)
			if "-" in v:
				var parts := v.split("-")
				start = (int(parts[0]) - 1) * Data.STAGES_PER_WORLD + (int(parts[1]) - 1)
			else:
				start = int(v) - 1
		elif arg == "--bot":
			test_bot = true
		elif arg == "--quit":
			test_quit = true
		elif arg.begins_with("--upgrades="):
			test_upgrades = int(arg.substr(11))
		elif arg.begins_with("--page="):
			menu_page = arg.substr(7)
		elif arg.begins_with("--shot="):
			_take_screenshot_later(arg.substr(7))
		elif arg.begins_with("--rule="):
			var rv := arg.substr(7).split(":")
			test_rule_overrides[rv[0]] = rv[1] if (rv[1] == "-" or not rv[1].is_valid_float()) else float(rv[1])
		elif arg.begins_with("--upg="):
			var uv := arg.substr(6).split(":")
			test_upg_overrides[uv[0]] = int(uv[1])
		elif arg.begins_with("--set="):
			var kv := arg.substr(6).split(":")
			test_overrides[kv[0]] = float(kv[1])
		elif arg.begins_with("--seed="):
			test_seed = int(arg.substr(7))
		elif arg.begins_with("--camat="):
			var cv := arg.substr(8).split(":")
			test_cam_at = Vector3(float(cv[0]), 0, float(cv[1]))
			test_cam_on = true
		elif arg == "--endless":
			endless = true
		elif arg == "--hard":
			hard = true
		elif arg == "--perf":
			test_perf = true
		elif arg == "--validate":
			_validate_stages()
			get_tree().quit()
	if start >= 0:
		test_mode = true
		current_stage = clampi(start, 0, Data.STAGES.size() - 1)
		show_menu = false


## 화면을 그림 파일로 저장하고 종료한다 (창을 띄워서 실행해야 한다. --headless에서는 그림이 없다)
## 시작 화면 2초 뒤, 또는 --stage와 함께면 그 스테이지 8초 뒤의 모습
func _take_screenshot_later(path: String) -> void:
	var wait := 2.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stage="):
			wait = 8.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shotwait="):
			wait = float(arg.substr(11))
	var timer := get_tree().create_timer(wait, true, false, true)
	timer.timeout.connect(func() -> void:
		var img := get_viewport().get_texture().get_image()
		img.save_png(path)
		print("SHOT saved ", path)
		get_tree().quit())


## 칸이 길 위에 있거나 칸끼리 겹치는지 모든 스테이지를 검사해서 출력한다
func _validate_stages() -> void:
	var problems := 0
	for si in Data.STAGES.size():
		var s: Dictionary = Data.STAGES[si]
		var spots: Array = []   # [이름, 위치]
		for def in s.plots:
			spots.append(["%s(%d,%d)" % [def[3], def[0], def[1]], Vector2(def[0], def[1])])
			if not Data.TOWERS.has(def[3]):
				print("  %s: 칸 (%d,%d)의 탑 종류 \"%s\"가 TOWERS에 없다" % [_stage_id(si), def[0], def[1], def[3]])
				problems += 1
		for b in s.bosses:
			if int(b[1]) >= s.lanes.size() or float(b[0]) >= float(s.time):
				print("  %s: 보스 [%s, %s]의 길 번호나 등장 시각이 범위 밖이다" % [_stage_id(si), b[0], b[1]])
				problems += 1
		spots.append(["star", Vector2(s.star.x, s.star.z)])
		var rp := _rate_pos(s)
		spots.append(["rate", Vector2(rp.x, rp.z)])
		var hs := _house_spots(s)
		if hs.size() < HOUSE_COSTS.size():
			print("  %s: 집 자리를 %d개밖에 못 찾았다" % [_stage_id(si), hs.size()])
			problems += 1
		var end_pt: Vector3 = s.lanes[0].pts[s.lanes[0].pts.size() - 1]
		for li in s.lanes.size():
			var pts: Array = s.lanes[li].pts
			if pts[pts.size() - 1] != end_pt:
				print("  %s: 길 %d의 끝점이 회관과 다르다" % [_stage_id(si), li])
				problems += 1
		for spot in spots:
			var best := 1e9
			for lane in s.lanes:
				var pts: Array = lane.pts
				for i in range(1, pts.size()):
					var a := Vector2(pts[i - 1].x, pts[i - 1].z)
					var b := Vector2(pts[i].x, pts[i].z)
					var q := Geometry2D.get_closest_point_to_segment(spot[1], a, b)
					best = minf(best, q.distance_to(spot[1]))
			if best < 2.8:
				print("  %s: %s 칸이 길과 %.1f밖에 안 떨어져 있다" % [_stage_id(si), spot[0], best])
				problems += 1
		for i in spots.size():
			for j in range(i + 1, spots.size()):
				var d: float = spots[i][1].distance_to(spots[j][1])
				if d < 3.2:
					print("  %s: %s 와 %s 칸이 %.1f로 겹친다" % [_stage_id(si), spots[i][0], spots[j][0], d])
					problems += 1
	# 어려움 판 조건: 개수, 조건 이름, 금지한 탑이 그 맵에 있는지, 탑 개수 제한이 칸 수보다 작은지
	if Data.HARD.size() != Data.STAGES.size():
		print("  HARD가 %d개, STAGES가 %d개다" % [Data.HARD.size(), Data.STAGES.size()])
		problems += 1
	for si in mini(Data.HARD.size(), Data.STAGES.size()):
		var r: Dictionary = Data.HARD[si]
		var types: Array = []
		for def in Data.STAGES[si].plots:
			types.append(str(def[3]))
		for key in r:
			if not Data.HARD_RULES.has(key):
				print("  %s: 어려움 조건 \"%s\"가 HARD_RULES에 없다" % [_stage_id(si), key])
				problems += 1
		if r.has("ban") and (not types.has(str(r.ban)) or types.count(str(r.ban)) == types.size()):
			print("  %s: 어려움 금지 탑 \"%s\"가 맵에 없거나 칸이 전부 그 탑이다" % [_stage_id(si), r.ban])
			problems += 1
		if r.has("max_towers") and int(r.max_towers) >= types.size():
			print("  %s: 어려움 탑 개수 제한 %d가 칸 수 %d보다 작지 않다" % [_stage_id(si), r.max_towers, types.size()])
			problems += 1
	print("VALIDATE %d stages, %d problems" % [Data.STAGES.size(), problems])


## 집 자리: 회관 둘레의 후보 중 길·칸·회관과 안 겹치는 곳을 앞에서부터 HOUSE_COSTS 개수만큼 고른다
func _house_spots(s: Dictionary) -> Array:
	var pts0: Array = s.lanes[0].pts
	var hall: Vector3 = pts0[pts0.size() - 1]
	var taken: Array = []   # 이미 쓰인 자리 (Vector2)
	for def in s.plots:
		taken.append(Vector2(def[0], def[1]))
	taken.append(Vector2(s.star.x, s.star.z))
	var rp := _rate_pos(s)
	taken.append(Vector2(rp.x, rp.z))
	var cands := [Vector2(-11, 1), Vector2(11, 1), Vector2(-11, -5), Vector2(11, -5), Vector2(-12, 6),
			Vector2(12, 6), Vector2(-15, -1), Vector2(15, -1), Vector2(-6, -7), Vector2(6, -7)]
	var out: Array = []
	for c in cands:
		if out.size() >= HOUSE_COSTS.size():
			break
		var p: Vector2 = Vector2(hall.x, hall.z) + c
		if p.distance_to(Vector2(hall.x, hall.z + 2.5)) < 6.0 or p.distance_to(Vector2(hall.x, hall.z + HALL_BAR_BACK)) < 4.5:
			continue   # 회관·바닥 체력바 자리
		var ok := true
		for lane in s.lanes:
			var lp: Array = lane.pts
			for i in range(1, lp.size()):
				var q := Geometry2D.get_closest_point_to_segment(p, Vector2(lp[i - 1].x, lp[i - 1].z), Vector2(lp[i].x, lp[i].z))
				if q.distance_to(p) < 3.2:
					ok = false
		for t in taken:
			if p.distance_to(t) < 5.0:   # 칸 이름 글자가 겹치지 않게 넉넉히
				ok = false
		if ok:
			out.append(Vector3(p.x, 0, p.y))
			taken.append(p)
	return out


## 집 한 채를 세운다. 다음 집 자리가 남았으면 그 칸을 연다.
func _build_house(pos: Vector3) -> void:
	houses_built += 1
	var roof := PrismMesh.new()
	roof.size = Vector3(2.4, 1.0, 2.0)
	var node := MeshInstance3D.new()
	node.mesh = _compose([
		[_box(2.0, 1.3, 1.6), Vector3(0, 0.65, 0), Color(0.95, 0.90, 0.80)],
		[roof, Vector3(0, 1.8, 0), Color(0.80, 0.35, 0.22)],
		[_box(0.45, 0.80, 0.06), Vector3(0, 0.40, 0.81), Color(0.45, 0.30, 0.18)],
		[_box(0.35, 0.35, 0.06), Vector3(0.60, 0.85, 0.81), Color(0.55, 0.75, 0.95)],
		[_box(0.30, 0.70, 0.30), Vector3(-0.60, 2.10, -0.30), Color(0.55, 0.45, 0.40)],
	])
	add_child(node)
	node.position = pos
	node.scale = Vector3(1, 0.1, 1)
	create_tween().tween_property(node, "scale", Vector3.ONE * 1.3, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_flash(pos + Vector3(0, 0.3, 0), 4.0, Color(1.0, 0.85, 0.5, 0.7), true)
	snd_build.pitch_scale = 1.2
	snd_build.play()
	_show_notice("집 %d채! 판이 끝나면 보석 +%d%%" % [houses_built, roundi(HOUSE_GEM_BONUS * 100.0 * houses_built)], 1.5)
	if houses_built < house_spots.size():
		_make_plot(house_spots[houses_built], HOUSE_COSTS[houses_built], "house", "", null)


# ───────────── 저장 ─────────────
func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	if cfg.has_section_key("progress", "cleared"):
		cleared = int(cfg.get_value("progress", "cleared", 0))
	else:
		# v0.11까지의 저장 파일: "열린 스테이지 수"만 있었다
		cleared = int(cfg.get_value("progress", "unlocked", 1)) - 1
	cleared = clampi(cleared, 0, Data.STAGES.size())
	gems = int(cfg.get_value("progress", "gems", 0))
	sound_on = bool(cfg.get_value("settings", "sound", true))
	shadows_on = bool(cfg.get_value("settings", "shadows", true))
	for i in Data.STAGES.size():
		var best := int(cfg.get_value("endless", str(i), 0))
		if best > 0:
			endless_best[i] = best
	for i in Data.STAGES.size():
		var hs := clampi(int(cfg.get_value("hard", str(i), 0)), 0, 3)   # v0.31부터. 옛 파일에는 없다 (= 안 깸)
		if hs > 0:
			hard_stars[i] = hs
	for i in Data.STAGES.size():
		var st := clampi(int(cfg.get_value("stars", str(i), 0)), 0, 3)
		if st == 0 and i < cleared:
			st = 1   # v0.22까지의 저장 파일: 별이 없었다. 깬 스테이지는 별 1개로 옮긴다
		stars[i] = st
	for key in Data.UPGRADES:
		upgrades[key] = clampi(int(cfg.get_value("upgrades", key, 0)), 0, Data.UPGRADES[key].costs.size())
	# v0.16에서 "왕 공격 범위"를 "왕이 한 번에 베는 적"으로 바꿨다. 가격이 같아서 단계를 그대로 옮긴다.
	if cfg.has_section_key("upgrades", "king_range") and not cfg.has_section_key("upgrades", "king_hits"):
		upgrades["king_hits"] = clampi(int(cfg.get_value("upgrades", "king_range", 0)), 0, Data.UPGRADES["king_hits"].costs.size())
		_save_progress()
	# v0.14에서 "코인 자석 범위" 강화를 없앴다. 거기 쓴 보석은 돌려준다.
	var old_magnet := clampi(int(cfg.get_value("upgrades", "magnet", 0)), 0, Data.REMOVED_MAGNET_COSTS.size())
	if old_magnet > 0:
		for k in old_magnet:
			gems += int(Data.REMOVED_MAGNET_COSTS[k])
		_save_progress()


func _save_progress() -> void:
	if test_mode:
		return   # 테스트 실행은 진짜 저장 파일을 건드리지 않는다
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "save_version", SAVE_VERSION)
	cfg.set_value("progress", "cleared", cleared)
	cfg.set_value("progress", "gems", gems)
	cfg.set_value("settings", "sound", sound_on)
	cfg.set_value("settings", "shadows", shadows_on)
	for i in endless_best:
		cfg.set_value("endless", str(i), endless_best[i])
	for i in stars:
		if int(stars[i]) > 0:
			cfg.set_value("stars", str(i), stars[i])
	for i in hard_stars:
		cfg.set_value("hard", str(i), hard_stars[i])
	for key in upgrades:
		cfg.set_value("upgrades", key, upgrades[key])
	cfg.save(SAVE_PATH)


## 열려 있는 스테이지 수 (깬 것 + 다음 하나)
func _unlocked_count() -> int:
	return mini(cleared + 1, Data.STAGES.size())


## 어려움 판 i가 열렸나: 보통으로 깼고, 어려움 바로 앞 판을 깼다 (어려움 1-1은 보통 1-1만 깨면 된다)
func _hard_open(i: int) -> bool:
	if i >= Data.STAGES.size() or i >= cleared:
		return false
	return i == 0 or int(hard_stars.get(i - 1, 0)) > 0


## 도전 조건 목록 -> "적 속도 x1.3 · 탑 5개까지" (문구는 stages.gd HARD_RULES)
func _rules_text(r: Dictionary) -> String:
	var parts: Array = []
	for key in r:
		var v: Variant = r[key]
		var shown := ""
		if v is String:
			shown = str(Data.TOWERS[v].label) if Data.TOWERS.has(v) else str(v)
		elif v is float:
			shown = _fmt_amount(v)
		else:
			shown = str(v)
		parts.append(str(Data.HARD_RULES[key].text).replace("%s", shown))
	return " · ".join(parts)


## 강화 key가 지금 단계에서 더해주는 양
func _upgrade_value(key: String) -> float:
	return float(Data.UPGRADES[key].per) * int(upgrades.get(key, 0))


## 이 스테이지를 이겼을 때 받는 보석 (처음 깬 것이면 2배)
func _gem_reward(index: int, first_clear: bool) -> int:
	var base := Data.GEM_WIN_BASE + Data.GEM_WIN_STEP * index
	return base * (2 if first_clear else 1)


# ───────────── 화면 전환 ─────────────
func _start_stage(index: int) -> void:
	get_tree().paused = false
	current_stage = index
	show_menu = false
	get_tree().reload_current_scene()


func _go_menu() -> void:
	get_tree().paused = false
	show_menu = true
	menu_page = "stages"
	menu_world = current_stage / Data.STAGES_PER_WORLD
	get_tree().reload_current_scene()


func _unlock_all() -> void:
	cleared = Data.STAGES.size()
	_save_progress()
	_go_menu()


# ───────────── 입력 (조이스틱) ─────────────
## 화면을 누른 지점이 조이스틱 중심이 되고, 끄는 방향으로 왕이 움직인다.
## 폰의 터치는 엔진이 마우스 입력으로 바꿔서 넘겨주므로 마우스 코드 하나로 둘 다 된다.
## 버튼 위를 누른 입력은 여기까지 오지 않는다 (버튼이 먼저 가져간다).
func _unhandled_input(event: InputEvent) -> void:
	if not playing:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			joy_active = true
			joy_origin = event.position
			joy_vec = Vector2.ZERO
			joy_ring.position = joy_origin - joy_ring.size * 0.5
			joy_knob.position = joy_origin - joy_knob.size * 0.5
			joy_ring.visible = true
			joy_knob.visible = true
		else:
			_release_joystick()
	elif event is InputEventMouseMotion and joy_active:
		var offset: Vector2 = (event.position - joy_origin).limit_length(JOY_RADIUS)
		joy_vec = offset / JOY_RADIUS
		joy_knob.position = joy_origin + offset - joy_knob.size * 0.5


func _release_joystick() -> void:
	joy_active = false
	joy_vec = Vector2.ZERO
	if joy_ring != null:
		joy_ring.visible = false
		joy_knob.visible = false


# ───────────── 매 프레임 ─────────────
func _process(delta: float) -> void:
	if not playing:
		if not show_menu:
			if Input.is_physical_key_pressed(KEY_R):
				get_tree().reload_current_scene()
			_draw_dying(delta)     # 결과 화면 뒤에서도 쓰러지던 적과 섬광은 마저 사라지게
			_draw_flashes(delta)
		return
	elapsed += delta
	coin_snd_cd -= delta
	boom_snd_cd -= delta
	tick_snd_cd -= delta
	hud_pop = maxf(0.0, hud_pop - delta * 6.0)
	shake = maxf(0.0, shake - delta * 1.2)
	pickup_streak_timer -= delta
	if pickup_streak_timer <= 0.0:
		pickup_streak = 0
	if notice_timer > 0.0:
		notice_timer -= delta
		if notice_timer <= 0.0:
			lbl_center.visible = false
	if boss_index < stage.bosses.size() and elapsed >= float(stage.bosses[boss_index][0]):
		_spawn_boss(int(stage.bosses[boss_index][1]))
		boss_index += 1
	elif endless and elapsed >= endless_boss_at:
		_spawn_boss(boss_index % lanes.size())   # 끝없는 판: 길을 돌아가며 계속 나온다
		boss_index += 1
		endless_boss_at += ENDLESS_BOSS_GAP
	if not endless and elapsed >= float(stage.time):
		_end_game(true)
		return
	_move_king(delta)
	_spawn_enemies(delta)
	_move_enemies(delta)
	if not playing:
		return   # 방금 회관이 무너졌다
	_king_attack(delta)
	_towers_attack(delta)
	_update_patches(delta)
	_update_soldiers(delta)
	_update_knights(delta)
	_update_healers(delta)
	_update_pickups(delta)
	_update_coins(delta)
	_update_plots(delta)
	_update_dusk()
	_update_camera(delta)
	_update_hud()
	_update_tutorial(delta)
	_draw_flashes(delta)
	if test_perf:
		_perf_sample()


## --perf: 매 프레임 재는 값을 모은다. TIME_PROCESS = 직전 프레임에 스크립트가 쓴 시간(초)
func _perf_sample() -> void:
	var ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	perf.frames += 1
	perf.sum_ms += ms
	perf.max_ms = maxf(perf.max_ms, ms)
	perf.enemies = maxi(perf.enemies, enemies.size())
	perf.coins = maxi(perf.coins, coin_list.size())
	perf.draws = maxi(perf.draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	perf.nodes = maxi(perf.nodes, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))


func _show_notice(text: String, seconds: float) -> void:
	lbl_center.text = text
	lbl_center.visible = true
	notice_timer = seconds


func _end_game(won: bool) -> void:
	playing = false
	_release_joystick()
	lbl_center.visible = false
	_update_hud()
	var has_next := current_stage + 1 < Data.STAGES.size()
	var text := ""
	var earned := 0
	if won and hard:
		var had := int(hard_stars.get(current_stage, 0))
		var first_clear := had == 0
		var got := _star_count()
		earned = int(_gem_reward(current_stage, first_clear) * Data.HARD_GEM_MULT)
		var star_gems := maxi(0, got - had) * Data.GEM_PER_STAR
		hard_stars[current_stage] = maxi(got, had)
		earned += star_gems
		text = "어려움 클리어!\n%s\n처치 %d · 남은 회관 체력 %d" % [_star_text(got), kills, hall_hp]
		text += "\n\n보석 +%d%s%s" % [earned, "  (어려움 2배, 첫 클리어 2배)" if first_clear else "  (어려움 2배)",
				("  (새 별 +%d)" % star_gems) if star_gems > 0 else ""]
	elif won:
		var first_clear := current_stage >= cleared
		earned = _gem_reward(current_stage, first_clear)
		cleared = maxi(cleared, current_stage + 1)
		var got := _star_count()
		var had := int(stars.get(current_stage, 0))
		var star_gems := maxi(0, got - had) * Data.GEM_PER_STAR   # 처음 받는 별마다 보석
		stars[current_stage] = maxi(got, had)
		earned += star_gems
		text = "버텨냈습니다!\n%s\n처치 %d · 남은 회관 체력 %d" % [_star_text(got), kills, hall_hp]
		text += "\n\n보석 +%d%s%s" % [earned, "  (첫 클리어 2배)" if first_clear else "",
				("  (새 별 +%d)" % star_gems) if star_gems > 0 else ""]
		if has_next:
			var nxt := str(Data.STAGES[current_stage + 1]["new"])
			if nxt != "":
				text += "\n다음 스테이지에 새로 등장: %s" % nxt
		else:
			text += "\n지금 있는 스테이지를 모두 깼습니다"
	elif endless:
		var secs := int(elapsed)
		var best := int(endless_best.get(current_stage, 0))
		earned = int(_gem_reward(current_stage, false) * Data.GEM_LOSE_RATE * minf(elapsed / float(stage.time), ENDLESS_GEM_CAP))
		text = "끝없는 판 · %d초 버팀\n처치 %d" % [secs, kills]
		if secs > best:
			text += "\n새 기록!" + ((" (전 기록 %d초)" % best) if best > 0 else "")
			endless_best[current_stage] = secs
		else:
			text += "\n최고 기록 %d초" % best
		text += "\n\n보석 +%d" % earned
	else:
		earned = int(_gem_reward(current_stage, false) * Data.GEM_LOSE_RATE * elapsed / float(stage.time) * (Data.HARD_GEM_MULT if hard else 1.0))
		text = "마을 회관이 무너졌습니다\n%d초 버팀 · 처치 %d" % [int(elapsed), kills]
		text += "\n\n보석 +%d" % earned
	if houses_built > 0:
		var house_gems := roundi(earned * HOUSE_GEM_BONUS * houses_built)
		earned += house_gems
		text += "\n집 %d채: 보석 +%d" % [houses_built, house_gems]
	text += "\n\n" + _upgrade_summary()
	gems += earned
	_save_progress()
	if test_mode:
		print(("RESULT %s won=%s stars=%d hall=%d/%d time=%d/%d kills=%d towers=%d levels=%d star=%d rate=%d houses=%d coins_left=%d gems=%d" % [
				_stage_id(current_stage), won, (_star_count() if won else 0), hall_hp, hall_max, int(elapsed), int(stage.time), kills,
				towers.size(), _total_tower_levels(), tower_bonus, rate_bonus, houses_built, coins, earned]) + (" endless=1" if endless else "") + (" hard=1" if hard else ""))
		if test_perf and perf.frames > 0:
			print("PERF %s frames=%d avg_ms=%.2f max_ms=%.2f peak_enemies=%d peak_coins=%d peak_draws=%d peak_nodes=%d" % [
					_stage_id(current_stage), perf.frames, perf.sum_ms / perf.frames, perf.max_ms,
					perf.enemies, perf.coins, perf.draws, perf.nodes])
		if test_quit:
			get_tree().quit()
	_end_tutorial()
	(snd_win if won else snd_lose).play()
	_build_end_overlay(text, won and has_next and not endless and (not hard or _hard_open(current_stage + 1)))


func _total_tower_levels() -> int:
	var n := 0
	for t in towers:
		n += int(t.level)
	return n


# ───────────── 왕 ─────────────
func _move_king(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		dir.z -= 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		dir.z += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if dir == Vector3.ZERO and joy_active and joy_vec.length() > 0.15:
		dir = Vector3(joy_vec.x, 0.0, joy_vec.y)   # 화면 위쪽 = 맵의 -z
	var step := king_speed * delta
	if test_bot:
		var to := _bot_goal() - king.position
		to.y = 0.0
		dir = to if to.length() > 0.2 else Vector3.ZERO
		step = minf(step, to.length())   # 목표를 지나쳐서 왔다갔다하지 않게
	if dir != Vector3.ZERO:
		dir = dir.normalized()
		king.position += dir * step
		king.position.x = clampf(king.position.x, bounds_min.x, bounds_max.x)
		king.position.z = clampf(king.position.z, bounds_min.z, bounds_max.z)
		king.rotation.y = atan2(dir.x, dir.z)


## 자동 플레이 봇이 갈 곳. 사람보다 단순하게 판단하므로, 봇이 남긴 회관 체력은 난이도의 "상대 비교"용이다.
## 우선순위: 살 수 있는 칸(남은 가격이 가장 싼 것) -> 보스 아이템 -> 가장 가까운 코인 -> 회관에 가장 가까이 온 적 -> 시작 위치
func _bot_goal() -> Vector3:
	var best_plot := -1
	for i in plots.size():
		var p: Dictionary = plots[i]
		if not p.armed or int(p.left) > coins:
			continue   # armed가 false = 방금 지은 탑 위에 서 있어서 아직 결제가 안 되는 강화 칸
		if p.kind == "house" and (coins < int(p.left) + 150 or hall_hp < hall_max * 0.8):
			continue   # 봇은 코인이 남아돌고 회관이 멀쩡할 때만 집을 짓는다
		if best_plot == -1 or int(p.left) < int(plots[best_plot].left):
			best_plot = i
	if best_plot != -1:
		return plots[best_plot].pos
	if not pickups.is_empty():
		return pickups[0].node.position
	var best_coin: Variant = null
	var best_d := 1e12
	for c in coin_list:
		var d := king.position.distance_squared_to(c.pos)
		if d < best_d:
			best_d = d
			best_coin = c.pos
	if best_coin != null:
		return best_coin
	var front := -1
	var front_left := 1e12
	for i in enemies.size():
		var left: float = enemies[i].lane.total - enemies[i].dist
		if left < front_left:
			front_left = left
			front = i
	if front != -1:
		return enemies[front].pos
	return stage.king


func _king_attack(delta: float) -> void:
	king_cd -= delta
	if king_cd > 0.0:
		return
	if _nearest_enemy(king.position, KING_RANGE) == -1:
		return
	king_cd = KING_ATTACK_INTERVAL
	var killed := _damage_area(king.position, KING_RANGE, _hp_level(), king_hits, 1)
	_spawn_flash(king.position + Vector3(0, 0.3, 0), KING_RANGE, Color(0.75, 0.9, 1.0, 0.55), true)
	if killed > 0:
		_spawn_debris(king.position + Vector3(0, 0.5, 0), 3 + killed * 2, mesh_debris)
	elif last_hits > 0:
		_spawn_debris(king.position + Vector3(0, 0.5, 0), 4, mesh_spark)
	snd_swing.pitch_scale = randf_range(0.9, 1.15)
	snd_swing.play()


# ───────────── 적 ─────────────
## 지금 나오는 쫄몹의 체력
func _hp_level() -> int:
	var level := int(stage.hp_start) + int(elapsed / float(stage.hp_ramp))
	if endless and elapsed > float(stage.time):
		# 끝없는 판: 원래 스테이지 시간을 넘기면 넘긴 시간의 제곱으로 더 오른다 (언젠가는 반드시 무너지게)
		var over := (elapsed - float(stage.time)) / ENDLESS_RAMP
		level += int(over * over)
	if rules.has("hp"):
		level = ceili(level * float(rules.hp))   # 어려움 판. 왕·기사·횃불 피해도 이 값이라 쫄몹은 여전히 한 방. 탑만 힘들어진다
	return level


## 이 스테이지에 어떤 적이 어떻게 섞여 나오는지 정리해 둔다 (판 시작 때 한 번).
## 적 종류마다 stages.gd UNITS의 spawn·key를 보고, 스테이지에서 "<key>_from" 같은 숫자를 읽는다.
func _build_spawn_rules() -> void:
	for kind in Data.UNITS:
		var u: Dictionary = Data.UNITS[kind]
		var key := str(u.get("key", ""))
		var from := float(stage.get(key + "_from", 0.0))
		if u.get("spawn", "") == "row":
			var every := int(stage.get(key + "_every", 0))
			if every > 0:
				row_rules.append({"kind": kind, "from": from, "every": every, "phase": int(u.get("row_phase", 0))})
		elif u.get("spawn", "") == "timed":
			var gap := float(stage.get(key + "_gap", 0.0))
			var count := int(stage.get(key + "_count", 1))
			if gap > 0.0 and count > 0:
				timed_rules.append({"kind": kind, "from": from, "gap": gap, "count": count,
						"spacing": float(u.get("spacing", 0.0)), "jitter": float(u.get("jitter", 0.0)), "timer": 0.0})


func _spawn_enemies(delta: float) -> void:
	# 분열병이 쓰러진 자리에서 한 줄 (적 배열을 도는 중에 늘리지 않으려고 한 프레임 미룬다)
	for sp in pending_splits:
		for offset in ROW_OFFSETS:
			_spawn_unit(sp[0], sp[2], float(sp[1]) + randf_range(-0.3, 0.3), float(offset) + randf_range(-0.15, 0.15))
	pending_splits.clear()
	var ramp := clampf(elapsed / (float(stage.time) * 0.66), 0.0, 1.0)
	var interval := lerpf(float(stage.row_start), float(stage.row_end), ramp)
	var open_lanes: Array = []
	for lane in lanes:
		if elapsed < lane.open_at:
			continue
		open_lanes.append(lane)
		if not lane.announced:
			lane.announced = true
			if lane.open_at > 0.0:
				_show_notice("새 길에서 적이 옵니다!", 2.5)
		lane.timer -= delta
		while lane.timer <= 0.0:
			lane.timer += interval * lane.mult
			lane.rows += 1
			# 기본은 보병 줄. every번째 줄마다 한 줄은 방패병·분열병 같은 다른 종류의 줄 (뒤에 있는 규칙이 이긴다)
			var kind := "grunt"
			for r in row_rules:
				if elapsed >= r.from and int(lane.rows) % int(r.every) == int(r.phase):
					kind = r.kind
			for offset in ROW_OFFSETS:
				_spawn_unit(lane, kind, randf_range(0.0, 0.25), float(offset) + randf_range(-0.15, 0.15))
	# gap초마다 열려 있는 길 하나를 골라 나오는 적 (기병 무리, 거인, 치료사)
	if open_lanes.is_empty():
		return
	for r in timed_rules:
		if elapsed < r.from:
			continue
		r.timer -= delta
		if r.timer > 0.0:
			continue
		r.timer = r.gap
		var lane: Dictionary = open_lanes[randi() % open_lanes.size()]
		for k in int(r.count):
			var side := 0.0
			if r.jitter > 0.0:
				side = randf_range(-r.jitter, r.jitter)
			_spawn_unit(lane, r.kind, -float(r.spacing) * k, side)   # 음수 = 길 시작점보다 뒤에서 출발 (한 줄로 늘어선다)


## 적 한 마리를 만든다. kind는 stages.gd의 UNITS에 있는 종류 이름.
func _spawn_unit(lane: Dictionary, kind: String, dist: float, side: float) -> void:
	if enemies.size() >= MAX_ENEMIES:
		return
	var unit: Dictionary = Data.UNITS[kind]
	var hp := maxi(1, int(ceil(_hp_level() * float(unit.hp_mult))))
	var e := {
		"lane": lane, "dist": dist, "seg": 1, "hp": hp, "max_hp": hp,
		"side": side, "phase": randf_range(0.0, TAU), "flash": 0.0, "slow": 0.0,
		"speed": float(unit.speed) * float(rules.get("speed", 1.0)), "boss": false, "dead": false,
		"kind": kind, "ki": unit_kinds.find(kind), "unit": unit, "hp_mult": float(unit.hp_mult), "shape": unit.shape,
		"big": unit.has("big"),       # 투석기가 먼저 노린다
		"turns": unit.has("extra"),   # 방패·말처럼 앞뒤가 있는 모형은 가는 방향을 본다
		"pos": _lane_pos(lane, dist, side), "scale": Vector3.ONE, "node": null,
	}
	e.scale = _scale_of(e)
	enemies.append(e)


func _spawn_boss(lane_idx: int) -> void:
	var lane: Dictionary = lanes[mini(lane_idx, lanes.size() - 1)]
	var hp := roundi(BOSS_HP_PER_LEVEL * _hp_level() * float(rules.get("boss_hp", 1.0)))
	var node := MeshInstance3D.new()
	node.mesh = mesh_boss
	add_child(node)
	var e := {
		"lane": lane, "dist": 0.0, "seg": 1, "hp": hp, "max_hp": hp,
		"side": 0.0, "phase": 0.0, "flash": 0.0, "slow": 0.0,
		"speed": BOSS_SPEED * float(rules.get("speed", 1.0)), "boss": true, "dead": false,
		"kind": "boss", "ki": -1, "unit": {}, "hp_mult": 1.0, "shape": Vector3.ONE,
		"big": true, "turns": false,
		"pos": _lane_pos(lane, 0.0, 0.0), "scale": Vector3.ONE, "node": node,
	}
	e.scale = _scale_of(e)
	node.scale = e.scale
	node.position = e.pos
	# 머리 위 체력 숫자 (보스 노드의 자식이라 보스 크기만큼 같이 커진다)
	var label := Label3D.new()
	label.text = str(hp)
	label.font = font
	label.font_size = 96
	label.outline_size = 24
	label.pixel_size = 0.003
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = 0.75
	node.add_child(label)
	e["label"] = label
	enemies.append(e)
	_show_notice("보스 등장!", 2.5)
	snd_build.pitch_scale = 0.6
	snd_build.play()


## 모든 적을 한 걸음 옮기고, 옮긴 자리를 그리기 묶음(MultiMesh)에 적어 넣는다.
## 적이 수백 마리라 이 함수가 프레임 시간의 큰 몫을 쓴다. 그래서 길 위의 자리 계산을 여기에 풀어 썼다
## (_lane_pos와 같은 식이지만, 적은 앞으로만 가므로 지난번 구간 번호 seg에서부터 찾는다).
func _move_enemies(delta: float) -> void:
	var frozen := freeze_left > 0.0   # 모래시계: 모든 적이 제자리에 멈춘다 (얼음 둔화 시간도 흐르지 않는다)
	var drawn := unit_alive
	drawn.fill(0)
	var cap := MAX_ENEMIES
	# 뒤에서부터 도는 이유: 도는 중에 배열에서 빼도 인덱스가 안 꼬인다
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		var lane: Dictionary = e.lane
		if e.flash > 0.0:
			e.flash -= delta
		if e.slow > 0.0 and not frozen:
			e.slow -= delta
		var step: float = 0.0 if frozen else e.speed * delta
		if e.slow > 0.0:
			step *= SLOW_FACTOR
		var dist: float = e.dist + step
		e.dist = dist
		if dist >= lane.total:
			e.dead = true
			if e.boss:
				e.node.queue_free()
			enemies.remove_at(i)
			_hit_hall(BOSS_HALL_DAMAGE if e.boss else int(e.unit.get("hall_dmg", 1)))
			continue
		var lens: PackedFloat32Array = lane.len
		var pts: PackedVector3Array = lane.pts
		var seg: int = e.seg
		var last := lens.size() - 1
		while seg < last and dist > lens[seg]:
			seg += 1
		e.seg = seg
		var right: Vector3 = lane.rights[seg]
		var side: float = e.side
		var sc: Vector3 = e.scale
		var pos := pts[seg - 1].lerp(pts[seg], (dist - lens[seg - 1]) / (lens[seg] - lens[seg - 1])) + right * side + Vector3(0, 0.35, 0)
		pos.y += 0.35 * (sc.y - 1.0)   # 큰 적이 땅에 파묻히지 않게
		if not frozen:
			pos.y += absf(sin(elapsed * (4.0 if e.boss else 9.0) + e.phase)) * 0.22   # 통통 튀는 행군
		e.pos = pos
		# 색: 방금 맞았으면 흰색, 얼었으면 하늘색, 아니면 원래 색
		if e.boss:
			var node: MeshInstance3D = e.node
			node.position = pos
			var want: Material = null
			if e.flash > 0.0:
				want = mat_white
			elif e.slow > 0.0 or frozen:
				want = mat_ice
			if node.material_override != want:
				node.material_override = want
			continue
		var ki: int = e.ki
		var n := drawn[ki]
		if n >= cap:
			continue
		drawn[ki] = n + 1
		var mm: MultiMesh = unit_mm[ki]
		var basis := Basis.from_scale(sc)
		if e.turns:
			basis = Basis(Vector3.UP, lane.yaws[seg]) * basis   # 가는 방향을 보게
		mm.set_instance_transform(n, Transform3D(basis, pos))
		if e.flash > 0.0:
			mm.set_instance_custom_data(n, FX_FLASH)
		elif e.slow > 0.0 or frozen:
			mm.set_instance_custom_data(n, FX_ICE)
		else:
			mm.set_instance_custom_data(n, FX_NONE)
	unit_alive = drawn
	_draw_dying(delta)


## 쓰러지는 쫄몹: 하얗게 변해서 맞은 반대쪽으로 튕겨 오르며 쪼그라든다. 살아 있는 적 뒤의 빈 자리에 이어서 그린다.
func _draw_dying(delta: float) -> void:
	var drawn := unit_alive.duplicate()
	var cap := MAX_ENEMIES + DYING_SLOTS
	for i in range(dying.size() - 1, -1, -1):
		var d: Dictionary = dying[i]
		var t: float = d.t + delta / DEATH_SECONDS
		if t >= 1.0:
			dying.remove_at(i)
			continue
		d.t = t
		var ki: int = d.ki
		var n := drawn[ki]
		if n >= cap:
			continue
		drawn[ki] = n + 1
		var from: Vector3 = d.from
		var sc: Vector3 = d.sc
		var rot: Basis = d.rot
		var mm: MultiMesh = unit_mm[ki]
		mm.set_instance_transform(n, Transform3D(rot * Basis.from_scale(sc.lerp(Vector3.ONE * 0.05, t * t)), from.lerp(d.to, t)))
		mm.set_instance_custom_data(n, FX_FLASH)
	for k in unit_mm.size():
		unit_mm[k].visible_instance_count = drawn[k]


## enemies[i]에게 피해를 준다. 죽였으면 true.
func _apply_damage(i: int, dmg: int, hit_from: Vector3, boss_mult: int) -> bool:
	var e: Dictionary = enemies[i]
	e.hp -= dmg * (boss_mult if e.boss else 1)
	if e.hp <= 0:
		_kill_enemy(i, hit_from)
		return true
	e.flash = 0.14
	e.scale = _scale_of(e)   # 남은 체력만큼 작아진다
	if e.boss:
		e.node.scale = e.scale
		e.label.text = str(e.hp)
	return false


## 중심에서 radius 안의 적(쫄몹은 최대 max_hits마리, 보스는 제한 없이)에게 피해. 죽인 수를 돌려준다.
func _damage_area(center: Vector3, radius: float, dmg: int, max_hits: int, boss_mult: int) -> int:
	var killed := 0
	var hits := 0      # 맞은 쫄몹 수
	var touched := 0   # 보스 포함 맞은 전체 수
	var r2 := radius * radius
	var cx := center.x
	var cz := center.z
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if hits >= max_hits and not e.boss:
			continue
		var p: Vector3 = e.pos
		var dx := p.x - cx
		var dz := p.z - cz
		if dx * dx + dz * dz > r2:
			continue
		touched += 1
		if not e.boss:
			hits += 1
		if _apply_damage(i, dmg, center, boss_mult):
			killed += 1
	last_hits = touched
	return killed


## 중심에서 radius 안의 적을 seconds초 동안 느리게 한다
func _slow_area(center: Vector3, radius: float, seconds: float) -> void:
	var r2 := radius * radius
	for e in enemies:
		var p: Vector3 = e.pos
		var dx := p.x - center.x
		var dz := p.z - center.z
		if dx * dx + dz * dz <= r2:
			e.slow = maxf(e.slow, seconds)


## 적 한 마리(딕셔너리)가 배열의 몇 번째인지. 없으면 -1.
func _index_of(e: Dictionary) -> int:
	for i in enemies.size():
		if is_same(enemies[i], e):
			return i
	return -1


## 적의 크기 = 종류별 모양 x 남은 체력 (맞을수록 작아진다)
func _scale_of(e: Dictionary) -> Vector3:
	if e.boss:
		return Vector3.ONE * lerpf(3.0, 5.5, float(e.hp) / float(e.max_hp))
	var shape: Vector3 = e.shape
	return shape * minf(0.82 + 0.18 * (float(e.hp) / float(e.hp_mult)), 2.4)


## 적을 배열에서 빼고 코인을 떨군다. 죽는 연출: 하얗게 변해서, 맞은 반대쪽으로 튕겨 오르며 쪼그라든 뒤 사라진다
func _kill_enemy(idx: int, hit_from: Vector3) -> void:
	var e: Dictionary = enemies[idx]
	var is_boss: bool = e.boss
	var p: Vector3 = e.pos
	if e.unit.has("split_into"):
		pending_splits.append([e.lane, e.dist, e.unit.split_into])
		_spawn_flash(p, 2.0, Color(0.8, 0.3, 0.9, 0.7), false)
	var coin_count := BOSS_COINS if is_boss else int(ceil(float(e.max_hp) / 2.0))
	if rules.has("hp") or rules.has("coins"):
		# 어려움 판: 체력 배수만큼 나눠 보통 판과 같은 코인으로 맞춘 뒤 "코인" 조건을 곱한다
		var cm := float(rules.get("coins", 1.0))
		coin_count = roundi(BOSS_COINS * cm) if is_boss else maxi(1, ceili(float(e.max_hp) / 2.0 / float(rules.get("hp", 1.0)) * cm))
	e.dead = true
	enemies.remove_at(idx)
	kills += 1
	if is_boss:
		_spawn_flash(p, 5.0, Color(1.0, 0.5, 0.1, 0.9), false)
		_spawn_debris(p, 24, mesh_debris)
		shake = maxf(shake, 0.35)
		var kind := "hourglass" if randf() < 0.5 else "torch"
		_show_notice("보스 처치! %s을 주우세요" % ("모래시계" if kind == "hourglass" else "횃불"), 1.5)
		_drop_pickup(p, kind)
	for k in coin_count:
		_drop_coin(p)
	var away := Vector3(p.x - hit_from.x, 0.0, p.z - hit_from.z)
	if away.length() > 0.05:
		away = away.normalized()
	var to := p + away * 1.4 + Vector3(0, 1.0, 0)
	if not is_boss:
		var rot := Basis.IDENTITY
		if e.turns:
			rot = Basis(Vector3.UP, e.lane.yaws[e.seg])
		dying.append({"ki": e.ki, "from": p, "to": to, "sc": e.scale, "rot": rot, "t": 0.0})
		return
	var node: MeshInstance3D = e.node
	node.material_override = mat_white
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "position", to, DEATH_SECONDS)
	tw.tween_property(node, "scale", Vector3.ONE * 0.05, DEATH_SECONDS).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(node.queue_free)


func _hit_hall(dmg: int) -> void:
	hall_hp -= dmg
	shake = maxf(shake, 0.08 if dmg == 1 else 0.4)
	if hall_hp <= 0 and playing:
		hall_hp = 0
		_end_game(false)


func _nearest_enemy(from: Vector3, max_range: float) -> int:
	var best := -1
	var best_d := max_range * max_range
	for i in enemies.size():
		var d: float = from.distance_squared_to(enemies[i].pos)
		if d < best_d:
			best_d = d
			best = i
	return best


## 사거리 안에서 먼저 노릴 적. what = "boss"(보스만) / "big"(거인·보스). 없으면 -1.
func _priority_in_range(from: Vector3, max_range: float, what: String) -> int:
	var r2 := max_range * max_range
	var boss_only := what == "boss"
	for i in enemies.size():
		var e: Dictionary = enemies[i]
		if (e.boss if boss_only else e.big) and from.distance_squared_to(e.pos) < r2:
			return i
	return -1


# ───────────── 코인 ─────────────
func _drop_coin(pos: Vector3) -> void:
	if coin_list.size() >= MAX_COINS_ON_GROUND:
		coin_list.pop_front()   # 줍지 않고 내버려 둔 코인은 오래된 것부터 사라진다
	coin_serial += 1
	coin_list.append({
		"pos": Vector3(pos.x, 0.5, pos.z),
		"vel": Vector3(randf_range(-2.6, 2.6), randf_range(5.0, 7.5), randf_range(-2.6, 2.6)),
		"landed": false,
		"age": 0.0,
		"basis": Basis(Vector3.UP, coin_serial * 1.7),   # 코인마다 다른 각도에서 돌기 시작한다
		"jit": Vector3(cos(coin_serial * 2.4), 0.0, sin(coin_serial * 2.4)) * 0.13,   # 무더기 안에서 살짝 어긋나게 (난수를 쓰지 않는다)
	})


# ───────────── 보스 아이템 (모래시계·횃불) ─────────────
## 보스가 죽은 자리에 아이템을 떨군다. kind = "hourglass"(적 전체 정지) / "torch"(왕 주변 불 오라)
func _drop_pickup(pos: Vector3, kind: String) -> void:
	var node := MeshInstance3D.new()
	var glow_color: Color
	if kind == "hourglass":
		var wood := Color(0.55, 0.38, 0.20)
		var glass := Color(0.80, 0.92, 1.0)
		var sand := Color(0.95, 0.80, 0.40)
		node.mesh = _compose([   # 모래시계: 위아래 나무판 + 유리 원뿔 두 개 + 모래
			[_cyl(0.34, 0.34, 0.08, 10), Vector3(0, 0.80, 0), wood],
			[_cyl(0.34, 0.34, 0.08, 10), Vector3(0, 0.0, 0), wood],
			[_cyl(0.28, 0.04, 0.36, 10), Vector3(0, 0.58, 0), glass],
			[_cyl(0.04, 0.28, 0.36, 10), Vector3(0, 0.22, 0), sand],
			[_box(0.05, 0.80, 0.05), Vector3(0.30, 0.40, 0), wood],
			[_box(0.05, 0.80, 0.05), Vector3(-0.30, 0.40, 0), wood],
		])
		glow_color = Color(0.6, 0.85, 1.0, 0.7)
	else:
		node.mesh = _compose([   # 횃불: 나무 자루 + 천 감은 머리 + 불꽃
			[_cyl(0.06, 0.08, 0.80, 8), Vector3(0, 0.20, 0), Color(0.45, 0.30, 0.18)],
			[_cyl(0.13, 0.11, 0.18, 8), Vector3(0, 0.66, 0), Color(0.35, 0.28, 0.22)],
			[_ball(0.20, 8), Vector3(0, 0.86, 0), Color(1.0, 0.55, 0.10)],
			[_ball(0.12, 8), Vector3(0, 1.00, 0), Color(1.0, 0.90, 0.40)],
		])
		glow_color = Color(1.0, 0.55, 0.15, 0.7)
	add_child(node)
	node.position = Vector3(clampf(pos.x, bounds_min.x, bounds_max.x), 1.0, clampf(pos.z, bounds_min.z, bounds_max.z))
	node.scale = Vector3.ONE * 1.4
	# 바닥의 빛 고리: 멀리서도 보이게
	var glow := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.7
	tor.outer_radius = 0.95
	glow.mesh = tor
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = glow_color
	glow.material_override = m
	glow.position = Vector3(0, -0.68, 0)
	glow.scale = Vector3(1, 0.08, 1)
	node.add_child(glow)
	pickups.append({"node": node, "age": 0.0, "kind": kind, "arrow": _make_pickup_arrow(glow_color)})


## 아이템을 가리키는 화면 화살표 (뱀서처럼). 화면 안이면 아이템 위에서 아래를 가리키고, 밖이면 화면 가장자리에서 그쪽을 가리킨다.
func _make_pickup_arrow(color: Color) -> Polygon2D:
	if hud_layer == null:
		return null
	var shape := PackedVector2Array([Vector2(26, 0), Vector2(-16, -20), Vector2(-6, 0), Vector2(-16, 20)])
	var arrow := Polygon2D.new()
	arrow.polygon = shape
	arrow.color = Color(color, 1.0)
	var edge := Polygon2D.new()   # 검은 테두리: 같은 모양을 조금 크게 뒤에 깐다
	var big := PackedVector2Array()
	for v in shape:
		big.append(v * 1.3 + Vector2(-2, 0))
	edge.polygon = big
	edge.color = Color(0, 0, 0, 0.85)
	edge.show_behind_parent = true
	arrow.add_child(edge)
	hud_layer.add_child(arrow)
	return arrow


func _place_pickup_arrow(arrow: Polygon2D, world: Vector3, age: float) -> void:
	var vp := get_viewport().get_visible_rect().size
	var lo := Vector2(ARROW_EDGE, 120.0)   # 위쪽은 글자·코인 표시를 피한다
	var hi := vp - Vector2(ARROW_EDGE, ARROW_EDGE)
	var above := world + Vector3(0, 1.8, 0)
	if not cam.is_position_behind(above):
		var sp := cam.unproject_position(above)
		if sp.x > lo.x and sp.x < hi.x and sp.y > lo.y and sp.y < hi.y:
			arrow.rotation = PI * 0.5   # 아래를 가리킨다
			arrow.position = sp - Vector2(0, 34.0 + 10.0 * sin(age * 6.0))
			return
	# 화면 밖: 화면 가운데에서 아이템 쪽으로 뻗은 선이 가장자리와 만나는 곳
	var center := (lo + hi) * 0.5
	var target := cam.unproject_position(world) if not cam.is_position_behind(world) \
			else center + Vector2(world.x - king.position.x, world.z - king.position.z) * 100.0
	var dir := (target - center).normalized()
	if dir == Vector2.ZERO:
		dir = Vector2.DOWN
	var half := (hi - lo) * 0.5
	var t := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
	arrow.rotation = dir.angle()
	arrow.position = center + dir * t - dir * (6.0 * sin(age * 6.0))   # 살짝 들락날락


## 떨어진 아이템을 돌리고, 왕이 주우면 효과를 켠다. 켜진 효과(정지·불 오라)의 남은 시간도 여기서 줄인다.
func _update_pickups(delta: float) -> void:
	for i in range(pickups.size() - 1, -1, -1):
		var g: Dictionary = pickups[i]
		var node: Node3D = g.node
		g.age += delta
		node.rotation.y += delta * 2.5
		node.position.y = 1.0 + 0.2 * sin(g.age * 4.0)
		var flat := Vector3(node.position.x - king.position.x, 0, node.position.z - king.position.z)
		if g.arrow != null:
			_place_pickup_arrow(g.arrow, node.position, g.age)
		if g.age > 0.4 and flat.length() < PICKUP_RANGE:
			node.queue_free()
			if g.arrow != null:
				g.arrow.queue_free()
			pickups.remove_at(i)
			if g.kind == "hourglass":
				freeze_left = HOURGLASS_SECONDS
				_spawn_flash(king.position + Vector3(0, 0.3, 0), 8.0, Color(0.6, 0.85, 1.0, 0.6), true)
				_show_notice("모래시계! 적이 %d초 동안 멈춥니다" % int(HOURGLASS_SECONDS), 1.2)
			else:
				torch_left = TORCH_SECONDS
				torch_tick = 0.0
				_spawn_flash(king.position + Vector3(0, 0.3, 0), TORCH_RADIUS * 1.5, Color(1.0, 0.55, 0.15, 0.7), true)
				_show_notice("횃불! %d초 동안 왕 주변이 불탑니다" % int(TORCH_SECONDS), 1.2)
			snd_build.pitch_scale = 1.8
			snd_build.play()
	if freeze_left > 0.0:
		freeze_left -= delta
	torch_ring.visible = torch_left > 0.0
	if torch_left > 0.0:
		torch_left -= delta
		torch_ring.rotation.y += delta * 6.0
		torch_tick -= delta
		if torch_tick <= 0.0:
			torch_tick = TORCH_TICK
			var killed := _damage_area(king.position, TORCH_RADIUS, _hp_level(), 999, 1)
			_spawn_flash(king.position + Vector3(0, 0.2, 0), TORCH_RADIUS, Color(1.0, 0.45, 0.08, 0.45), true)
			if killed > 0:
				_spawn_debris(king.position + Vector3(0, 0.5, 0), 3 + killed, mesh_debris)


# ───────────── 기사 (보석 강화) ─────────────
func _add_knights(count: int) -> void:
	for k in count:
		var node := MeshInstance3D.new()
		node.mesh = mesh_knight
		node.scale = Vector3.ONE * 1.6   # 병사보다 크게: 왕 옆에서 잘 보이게
		add_child(node)
		var angle := TAU * float(k) / float(maxi(count, 1)) + PI * 0.5
		node.position = king.position + Vector3(cos(angle), 0.0, sin(angle)) * 1.6 + Vector3(0, 0.8, 0)
		knights.append({"node": node, "angle": angle, "cd": randf_range(0.0, KNIGHT_INTERVAL), "retarget": 0.0, "target": null})


## 기사는 왕 둘레의 제자리를 따라다니다가, 왕 가까이(KNIGHT_LEASH)에 적이 있으면 달려가서 친다.
func _update_knights(delta: float) -> void:
	var speed := king_speed * KNIGHT_SPEED_MULT
	for kn in knights:
		var node: Node3D = kn.node
		kn.retarget -= delta
		var has_target: bool = kn.target != null and not kn.target.dead
		if kn.retarget <= 0.0 or not has_target:
			kn.retarget = 0.3
			kn.target = _soldier_target(node.position, king.position, KNIGHT_LEASH)
			has_target = kn.target != null
		var goal: Vector3
		if has_target:
			goal = kn.target.pos
		else:
			goal = king.position + Vector3(cos(kn.angle), 0.0, sin(kn.angle)) * 1.6
		goal.y = 0.8
		var dist := node.position.distance_to(goal)
		var stop := 0.9 if has_target else 0.05
		if dist > stop:
			var d := goal - node.position
			node.position = node.position.move_toward(goal, minf(speed * delta, dist - stop))
			node.rotation.y = atan2(d.x, d.z)
		kn.cd -= delta
		if has_target and dist < KNIGHT_HIT_RANGE and kn.cd <= 0.0:
			kn.cd = KNIGHT_INTERVAL
			var idx := _index_of(kn.target)
			if idx != -1:
				var p: Vector3 = kn.target.pos
				if _apply_damage(idx, _hp_level(), node.position, 1):
					_spawn_debris(p, 4, mesh_debris)
				else:
					_spawn_debris(p, 2, mesh_spark)


# ───────────── 공격속도 칸 ─────────────
## 탑·병사 공격 간격을 나누는 값 (공격속도 칸을 살수록 커진다)
func _rate_mult() -> float:
	return 1.0 + RATE_STEP * rate_bonus


## 공격속도 칸 위치. stages.gd에 "rate"가 있으면 그 자리, 없으면 회관을 사이에 두고 전체+1 칸의 좌우 반대편.
func _rate_pos(s: Dictionary) -> Vector3:
	if s.has("rate"):
		return s.rate
	var pts: Array = s.lanes[0].pts
	var hall_pos: Vector3 = pts[pts.size() - 1]
	return Vector3(2.0 * hall_pos.x - s.star.x, 0.0, s.star.z)


func _update_coins(delta: float) -> void:
	var target := king.position + Vector3(0, 0.8, 0)
	var drawn := 0    # 날아가거나 끌려오는 코인 (세워서 빙글 돈다)
	var piled := 0    # 바닥에 놓인 코인 (눕혀서 쌓는다)
	pile_heights.clear()
	for i in range(coin_list.size() - 1, -1, -1):
		var c: Dictionary = coin_list[i]
		var pos: Vector3 = c.pos
		var age: float = c.age + delta
		c.age = age
		if not c.landed:
			var v: Vector3 = c.vel
			v.y -= 22.0 * delta
			c.vel = v
			pos += v * delta
			# 왕이 못 가는 곳에 떨어지면 못 줍게 되니까, 왕이 다닐 수 있는 범위 안으로 붙잡아 둔다
			pos.x = clampf(pos.x, bounds_min.x, bounds_max.x)
			pos.z = clampf(pos.z, bounds_min.z, bounds_max.z)
			if pos.y <= 0.25:
				pos.y = 0.25
				c.landed = true
			c.pos = pos
		var pulled := false
		if age >= 0.25:
			var d := pos.distance_to(target)
			if d < COIN_PICKUP_RANGE:
				coin_list.remove_at(i)
				_gain_coins(1, true)
				continue
			elif d < COIN_PULL_RANGE:
				c.landed = true
				pulled = true
				pos = pos.move_toward(target, 10.0 * delta)
				c.pos = pos
		if c.landed and not pulled:
			# 무더기: 바닥을 PILE_CELL 크기 칸으로 나눠, 같은 칸에 놓인 코인은 눕혀서 위로 쌓아 그린다.
			# 그리는 자리만 바꾼다. 줍는 판정은 여전히 c.pos로 하므로 규칙은 그대로다.
			var cx := floori(pos.x / PILE_CELL)
			var cz := floori(pos.z / PILE_CELL)
			var key := cx * 4096 + cz
			var h: int = pile_heights.get(key, 0)
			pile_heights[key] = h + 1
			var jit: Vector3 = c.jit
			pile_mm.set_instance_transform(piled, Transform3D(c.basis, Vector3(
					(cx + 0.5) * PILE_CELL + jit.x, 0.07 + 0.09 * mini(h, PILE_MAX), (cz + 0.5) * PILE_CELL + jit.z)))
			piled += 1
		else:
			coin_mm.set_instance_transform(drawn, Transform3D(c.basis, pos))
			drawn += 1
	coin_mm.visible_instance_count = drawn
	pile_mm.visible_instance_count = piled
	coin_mat.set_shader_parameter("spin", elapsed * 5.0)   # 모든 코인이 같은 속도로 돈다 (도는 계산은 셰이더가 한다)


func _gain_coins(n: int, with_sound: bool) -> void:
	coins += n
	hud_pop = 1.0
	if not with_sound or coin_snd_cd > 0.0:
		return
	coin_snd_cd = 0.035
	pickup_streak = mini(pickup_streak + 1, 24)
	pickup_streak_timer = 0.45
	snd_coin.pitch_scale = 1.0 + pickup_streak * 0.035
	snd_coin.play()


# ───────────── 칸 ─────────────
## kind: "build" = type 종류의 새 탑 / "upgrade" = tower를 강화 / "star" = 모든 탑 공격력 +1 / "rate" = 모든 탑 공격속도 +10%
func _make_plot(pos: Vector3, cost: int, kind: String, type: String, tower: Variant) -> void:
	var prefix := ""
	var tile_color := Color(1, 1, 1, 0.55)
	var text_color := Color(1.0, 0.88, 0.25)
	var label_y := 1.2
	if kind == "build":
		prefix = str(Data.TOWERS[type].label) + " "
	elif kind == "upgrade":
		prefix = "강화 "
		tile_color = Color(0.6, 0.85, 1.0, 0.5)
		text_color = Color(0.6, 0.9, 1.0)
		label_y = 4.6
	elif kind == "rate":
		prefix = "공속+ "
		tile_color = Color(0.5, 1.0, 0.6, 0.6)
		text_color = Color(0.55, 1.0, 0.6)
	elif kind == "house":
		prefix = "집 "
		tile_color = Color(1.0, 0.80, 0.50, 0.6)
		text_color = Color(1.0, 0.82, 0.55)
	else:
		prefix = "전체+1 "
		tile_color = Color(1.0, 0.6, 0.9, 0.6)
		text_color = Color(1.0, 0.65, 0.95)
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var tile := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(2.6, 0.06, 2.6)
	tile.mesh = tm
	var tile_mat := _mat(tile_color)
	tile_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tile_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tile.material_override = tile_mat
	tile.position.y = 0.05
	root.add_child(tile)
	var label := Label3D.new()
	label.text = prefix + str(cost)
	label.font = font
	label.font_size = 72
	label.outline_size = 20
	label.pixel_size = 0.012
	label.modulate = text_color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.position.y = label_y
	root.add_child(label)
	plots.append({
		"pos": pos, "left": cost, "cost": cost, "node": root, "label": label,
		"stand": 0.0,   # 왕이 이 칸에 연속으로 서 있은 시간(초)
		"acc": 0.0,     # 아직 코인 1개가 못 된 소수점 누적분
		"armed": kind == "build",   # 강화·전체 칸은 한 번 칸 밖으로 나갔다 와야 결제가 시작된다
		"kind": kind, "type": type, "tower": tower, "prefix": prefix,
	})


func _update_plots(delta: float) -> void:
	if close_builds:
		close_builds = false
		_close_build_plots()
	for i in range(plots.size() - 1, -1, -1):
		var p: Dictionary = plots[i]
		var on_plot: bool = Vector2(king.position.x - p.pos.x, king.position.z - p.pos.z).length() < PLOT_RADIUS
		if not on_plot:
			p.armed = true
			p.stand = 0.0
			p.acc = 0.0
			continue
		if not p.armed or coins <= 0:
			continue
		# 오래 서 있을수록 초당 빠져나가는 코인 수가 늘어난다
		p.stand += delta
		if p.stand < PLOT_PAY_DELAY:
			continue
		p.acc += delta * PLOT_PAY_RATE * pay_mult * (1.0 + PLOT_PAY_ACCEL * (p.stand - PLOT_PAY_DELAY))
		var whole := int(p.acc)
		p.acc -= float(whole)
		var n: int = mini(whole, mini(coins, int(p.left)))
		if n > 0:
			coins -= n
			p.left -= n
			p.label.text = p.prefix + str(p.left)
			if tick_snd_cd <= 0.0:
				tick_snd_cd = 0.03
				snd_tick.pitch_scale = 0.8 + 1.0 * (1.0 - float(p.left) / float(p.cost))
				snd_tick.play()
		if p.left > 0:
			continue
		# ── 다 냈다 ──
		p.node.queue_free()
		plots.remove_at(i)
		if p.kind == "star":
			tower_bonus += 1
			_spawn_flash(p.pos + Vector3(0, 0.3, 0), 6.0, Color(1.0, 0.6, 0.9, 0.7), true)
			snd_build.pitch_scale = 1.5
			snd_build.play()
			_show_notice("모든 탑 공격력 +%d" % tower_bonus, 1.5)
			_make_plot(p.pos, int(p.cost) * 2, "star", "", null)
			continue
		if p.kind == "house":
			_build_house(p.pos)
			continue
		if p.kind == "rate":
			rate_bonus += 1
			_spawn_flash(p.pos + Vector3(0, 0.3, 0), 6.0, Color(0.5, 1.0, 0.6, 0.7), true)
			snd_build.pitch_scale = 1.7
			snd_build.play()
			_show_notice("모든 탑 공격속도 +%d%%" % roundi(RATE_STEP * 100.0 * rate_bonus), 1.5)
			_make_plot(p.pos, int(p.cost) * 2, "rate", "", null)
			continue
		var tower: Dictionary
		if p.kind == "build":
			tower = _build_tower(p.pos, p.type, p.cost)
			if rules.has("max_towers") and towers.size() >= int(rules.max_towers):
				close_builds = true   # 남은 건설 칸은 이 반복이 끝난 뒤 닫는다 (도는 중에 목록을 지우지 않게)
		else:
			tower = p.tower
			_upgrade_tower(tower)
		if tower.level < TOWER_MAX_LEVEL:
			var next_cost: int = tower.base_cost * (2 if tower.level == 1 else 4)
			_make_plot(tower.pos, next_cost, "upgrade", tower.type, tower)
		_refresh_fences()


## 어려움 판 "탑 N개까지": 다 지었으면 남은 건설 칸을 없앤다 (이미 지은 탑의 강화 칸은 남는다)
func _close_build_plots() -> void:
	for i in range(plots.size() - 1, -1, -1):
		if plots[i].kind == "build":
			plots[i].node.queue_free()
			plots.remove_at(i)
	_show_notice("탑 %d개를 다 지었습니다\n남은 칸은 닫힙니다 (강화는 됩니다)" % towers.size(), 2.0)
	_refresh_fences()


# ───────────── 탑 ─────────────
func _build_tower(pos: Vector3, type: String, base_cost: int) -> Dictionary:
	var info: Dictionary = Data.TOWERS[type]
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	# base = 몸통(단계마다 색조가 바뀐다: 나무 -> 돌 -> 금빛 돌), top = 탑 종류 색의 지붕과 깃발
	var base := MeshInstance3D.new()
	var top := MeshInstance3D.new()
	var light := Color(0.95, 0.95, 0.95)
	var dark := Color(0.35, 0.33, 0.32)
	var roof_col: Color = info.color
	var mode := str(info.get("mode", "shot"))
	if mode == "soldiers":
		# 병영: 기둥과 들보가 보이는 집 + 박공지붕 + 굴뚝
		var roof := PrismMesh.new()
		roof.size = Vector3(2.8, 1.1, 2.8)
		base.mesh = _compose([
			[_box(2.4, 1.5, 2.4), Vector3(0, 0.75, 0), light],
			[_box(2.5, 0.14, 2.5), Vector3(0, 1.45, 0), dark],
			[_box(0.14, 1.5, 0.14), Vector3(-1.2, 0.75, 1.2), dark],
			[_box(0.14, 1.5, 0.14), Vector3(1.2, 0.75, 1.2), dark],
			[_box(0.7, 1.0, 0.08), Vector3(0, 0.5, 1.22), dark],
		])
		top.mesh = _compose([
			[roof, Vector3(0, 2.05, 0), roof_col],
			[_box(0.35, 0.8, 0.35), Vector3(0.7, 2.4, -0.5), Color(0.55, 0.45, 0.40)],
		])
	else:
		# 망루: 원통 몸통 + 테 + 성가퀴(톱니) + 문 + 원뿔 지붕 + 깃발
		var parts := [
			[_cyl(0.72, 0.9, 2.4, 12), Vector3(0, 1.2, 0), light],
			[_cyl(0.95, 0.95, 0.3, 12), Vector3(0, 2.45, 0), light],
			[_box(0.55, 0.9, 0.1), Vector3(0, 0.45, 0.86), dark],
			[_box(0.14, 0.45, 0.1), Vector3(0, 1.75, 0.76), dark],
		]
		for k in 6:
			var a := TAU * k / 6.0
			parts.append([_box(0.28, 0.35, 0.28), Vector3(cos(a) * 0.84, 2.77, sin(a) * 0.84), light])
		base.mesh = _compose(parts)
		top.mesh = _compose([
			[_cyl(0.0, 0.66, 1.4, 12), Vector3(0, 3.3, 0), roof_col],   # 톱니 안쪽에 앉는 뾰족 지붕
			[_box(0.05, 0.9, 0.05), Vector3(0, 4.3, 0), Color(0.35, 0.25, 0.18)],
			[_box(0.55, 0.32, 0.03), Vector3(0.3, 4.55, 0), roof_col.lightened(0.25)],
		])
	base.material_override = _vcol_mat(TOWER_TINTS[0])
	root.add_child(base)
	root.add_child(top)
	root.scale = Vector3(1, 0.1, 1)
	create_tween().tween_property(root, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_flash(pos + Vector3(0, 0.3, 0), 3.0, Color(1.0, 0.9, 0.5, 0.6), true)
	snd_build.pitch_scale = 1.0
	snd_build.play()
	var tower := {
		"type": type, "info": info, "pos": pos, "cd": 0.3,
		"node": root, "top": top, "base": base, "level": 1, "base_cost": base_cost,
		"mode": mode, "first": str(info.get("first", "")),
	}
	towers.append(tower)
	if mode == "soldiers":
		_add_soldiers(tower, SOLDIERS_PER_LEVEL)
	return tower


func _upgrade_tower(tower: Dictionary) -> void:
	tower.level += 1
	var s: float = 1.0 + 0.2 * (tower.level - 1)
	var node: Node3D = tower.node
	node.scale = Vector3(s, s * 0.6, s)
	create_tween().tween_property(node, "scale", Vector3(s, s, s), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# 1단계 나무, 2단계 돌(회색), 3단계 밝은 금빛 돌
	var base: MeshInstance3D = tower.base
	base.material_override = _vcol_mat(TOWER_TINTS[mini(tower.level, TOWER_TINTS.size()) - 1])
	_spawn_flash(tower.pos + Vector3(0, 0.3, 0), 3.6, Color(0.6, 0.9, 1.0, 0.7), true)
	snd_build.pitch_scale = 1.0 + 0.25 * (tower.level - 1)
	snd_build.play()
	if tower.mode == "soldiers":
		_add_soldiers(tower, SOLDIERS_PER_LEVEL)


func _add_soldiers(tower: Dictionary, count: int) -> void:
	for k in count:
		var node := MeshInstance3D.new()
		node.mesh = mesh_soldier
		add_child(node)
		node.position = tower.pos + Vector3(0, 0.5, 0)
		soldiers.append({
			"node": node, "tower": tower,
			"angle": 0.0, "cd": randf_range(0.0, SOLDIER_INTERVAL), "retarget": 0.0, "target": null,
		})
	# 같은 병영의 병사들이 건물 둘레에 고르게 서도록 각도를 다시 나눈다
	var mine: Array = []
	for s in soldiers:
		if is_same(s.tower, tower):
			mine.append(s)
	for k in mine.size():
		mine[k].angle = TAU * float(k) / float(mine.size())


## 두 점을 잇는 선이 적이 다니는 길을 가로지르는지
func _crosses_path(a: Vector3, b: Vector3) -> bool:
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var c := Vector2(pts[i - 1].x, pts[i - 1].z)
			var d := Vector2(pts[i].x, pts[i].z)
			if Geometry2D.segment_intersects_segment(a2, b2, c, d) != null:
				return true
	return false


## 같은 편의 가까운 탑끼리 울타리로 잇는다 (장식. 적을 막지는 않는다). 둘 다 2단계 이상이면 돌벽.
## 길 건너편 탑과는 잇지 않는다.
func _refresh_fences() -> void:
	for node in fences:
		node.queue_free()
	fences.clear()
	var lowest := FENCE_STYLES.size()   # 지금 서 있는 울타리 중 가장 낮은 등급
	var done := {}
	for i in towers.size():
		var best := -1
		var best_d := FENCE_MAX_DIST
		for j in towers.size():
			if j == i:
				continue
			var d: float = towers[i].pos.distance_to(towers[j].pos)
			if d < best_d and not _crosses_path(towers[i].pos, towers[j].pos):
				best_d = d
				best = j
		if best == -1:
			continue
		var key := "%d_%d" % [mini(i, best), maxi(i, best)]
		if done.has(key):
			continue
		done[key] = true
		var a: Vector3 = towers[i].pos
		var b: Vector3 = towers[best].pos
		# 등급 = 양쪽 탑 단계 중 낮은 쪽 (둘 다 2단계면 돌벽, 둘 다 3단계면 금빛 벽)
		var tier := clampi(mini(int(towers[i].level), int(towers[best].level)), 1, FENCE_STYLES.size())
		lowest = mini(lowest, tier)
		var seg := _fence_segment(a, b, tier)
		add_child(seg)
		fences.append(seg)
	# 회관 둘레 울타리: 건설 칸을 다 지었으면, 울타리 중 가장 낮은 등급으로 두른다 (전부 돌이어야 돌, 전부 금이어야 금)
	var all_built := not fences.is_empty()
	for p in plots:
		if p.kind == "build":
			all_built = false
	if all_built and lowest != hall_fence_tier:
		_build_hall_fence(lowest)


## 울타리 한 구간 (a에서 b까지). tier = 1 나무 / 2 돌 / 3 금빛 돌
func _fence_segment(a: Vector3, b: Vector3, tier: int) -> MeshInstance3D:
	var style: Array = FENCE_STYLES[tier - 1]
	var h: float = style[1]
	var seg := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(style[0], h, a.distance_to(b))
	seg.mesh = sm
	seg.material_override = _mat(style[2])
	var up := Vector3(0, h * 0.5, 0)
	seg.look_at_from_position((a + b) * 0.5 + up, b + up, Vector3.UP)
	return seg


## 회관을 옆과 뒤에서 감싸는 울타리 (ㄷ자). 적이 들어오는 앞쪽은 열어 둔다. 등급이 오르면 새로 짓는다.
func _build_hall_fence(tier: int) -> void:
	if hall_fence != null:
		hall_fence.queue_free()
	var first_time := hall_fence_tier == 0
	hall_fence_tier = tier
	var pts: PackedVector3Array = lanes[0].pts
	hall_fence = Node3D.new()
	hall_fence.position = pts[pts.size() - 1]
	add_child(hall_fence)
	var style: Array = FENCE_STYLES[tier - 1]
	var x := 4.4
	var front := 1.2
	var back := 5.5
	var corners := [Vector3(-x, 0, front), Vector3(-x, 0, back), Vector3(x, 0, back), Vector3(x, 0, front)]
	for k in corners.size():
		if k > 0:
			hall_fence.add_child(_fence_segment(corners[k - 1], corners[k], tier))
		var post := MeshInstance3D.new()   # 모서리 기둥
		post.mesh = _box(float(style[0]) + 0.35, float(style[1]) + 0.35, float(style[0]) + 0.35)
		post.material_override = _mat((style[2] as Color).darkened(0.12))
		post.position = corners[k] + Vector3(0, (float(style[1]) + 0.35) * 0.5, 0)
		hall_fence.add_child(post)
	hall_fence.scale = Vector3(1, 0.1, 1)
	create_tween().tween_property(hall_fence, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var names := ["나무 울타리", "돌벽", "금빛 성벽"]
	_show_notice(("마을 완성! 회관에 %s" if first_time else "회관 울타리가 %s으로") % names[tier - 1], 1.5)


func _towers_attack(delta: float) -> void:
	for t in towers:
		var mode: String = t.mode
		if mode == "soldiers":
			continue   # 병영은 쏘지 않는다 (_update_soldiers)
		t.cd -= delta
		if t.cd > 0.0:
			continue
		var info: Dictionary = t.info
		var reach: float = info.reach
		if mode == "chain":
			_zap(t, reach)
			continue
		if mode == "coins":
			t.cd = float(info.interval)
			for k in int(info.coins) + int(t.level) - 1:
				_drop_coin(t.pos + Vector3(randf_range(-1.2, 1.2), 0, randf_range(0.8, 1.8)))
			_spawn_flash(t.pos + Vector3(0, 0.3, 0), 2.0, Color(1.0, 0.85, 0.3, 0.6), true)
			continue
		var idx := -1
		if t.first != "":
			idx = _priority_in_range(t.pos, reach, t.first)   # 화살탑은 보스 먼저, 투석기는 거인·보스 먼저
		if idx == -1:
			idx = _nearest_enemy(t.pos, reach)
		if idx == -1:
			continue
		t.cd = maxf(0.25, float(info.interval) - float(info.interval_step) * (t.level - 1)) / _rate_mult()
		var e: Dictionary = enemies[idx]
		var s: float = 1.0 + 0.2 * (t.level - 1)
		var from: Vector3 = t.pos + Vector3(0, 2.9 * s, 0)
		var fly: float = info.fly
		# 탄이 날아가는 동안 적이 걸어갈 만큼 앞을 겨눈다
		var lead: float = minf(e.dist + e.speed * fly, e.lane.total)
		var to := _lane_pos(e.lane, lead, e.side)
		var dmg: int = int(info.damage) * int(t.level) + tower_bonus
		_fire_shot(t.type, from, to, dmg)


## 번개탑: 사거리 안의 가까운 적 여러 마리를 사슬처럼 한 번에 지진다 (탄 없음)
func _zap(t: Dictionary, reach: float) -> void:
	var r2 := reach * reach
	var cands: Array = []
	for e in enemies:
		var d2: float = t.pos.distance_squared_to(e.pos)
		if d2 < r2:
			cands.append([d2, e.pos])
	if cands.is_empty():
		return
	cands.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var info: Dictionary = t.info
	t.cd = maxf(0.25, float(info.interval) - float(info.interval_step) * (t.level - 1)) / _rate_mult()
	var n := mini(cands.size(), int(info.chain) + int(t.level) - 1)
	var dmg: int = int(info.damage) * int(t.level) + tower_bonus
	var from: Vector3 = t.pos + Vector3(0, 2.9 * (1.0 + 0.2 * (t.level - 1)), 0)
	var killed := 0
	for k in n:
		var p: Vector3 = cands[k][1] + Vector3(0, 0.4, 0)
		_spawn_bolt(from, p)
		killed += _damage_area(cands[k][1], 0.45, dmg, 1, int(info.boss_mult))
		from = p   # 다음 적으로 이어진다
	if killed > 0:
		_spawn_debris(cands[0][1], 4 + killed * 2, mesh_debris)
	snd_shoot.pitch_scale = randf_range(1.6, 2.0)
	snd_shoot.play()


## 번개 줄기 하나 (0.15초 보였다 사라진다)
func _spawn_bolt(a: Vector3, b: Vector3) -> void:
	if mat_bolt == null:
		mat_bolt = _unshaded(Color(0.85, 0.80, 1.0))
	var bolt := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.14, 0.14, maxf(0.1, a.distance_to(b)))
	bolt.mesh = m
	bolt.material_override = mat_bolt
	add_child(bolt)
	bolt.look_at_from_position((a + b) * 0.5, b, Vector3.UP if absf((b - a).normalized().y) < 0.98 else Vector3.FORWARD)
	var tw := create_tween()
	tw.tween_property(bolt, "scale", Vector3(0.2, 0.2, 1.0), 0.15)
	tw.tween_callback(bolt.queue_free)


## 치료사: HEAL_EVERY초마다 주변 적(보스 빼고)의 체력을 가득 채운다. 모래시계로 멈춘 동안은 쉰다.
func _update_healers(delta: float) -> void:
	heal_timer -= delta
	if heal_timer > 0.0 or freeze_left > 0.0:
		return
	heal_timer = HEAL_EVERY
	var r2 := HEAL_RADIUS * HEAL_RADIUS
	for h in enemies:
		if h.dead or not h.unit.has("heals"):
			continue
		var hp: Vector3 = h.pos
		for e in enemies:
			if not e.boss and e.hp < e.max_hp and hp.distance_squared_to(e.pos) < r2:
				e.hp = e.max_hp
				e.scale = _scale_of(e)
		_spawn_flash(hp + Vector3(0, 0.2, 0), HEAL_RADIUS, Color(0.4, 1.0, 0.5, 0.45), true)


func _fire_shot(type: String, from: Vector3, to: Vector3, dmg: int) -> void:
	var info: Dictionary = Data.TOWERS[type]
	var shot := MeshInstance3D.new()
	if info.get("shot_shape", "") == "arrow":
		shot.mesh = mesh_arrow
		shot.material_override = mat_arrow
	else:
		shot.mesh = mesh_ball
		shot.material_override = shot_mats[type]
		shot.scale = Vector3.ONE * float(info.shot_size)
	add_child(shot)
	shot.position = from
	var tw := create_tween()
	tw.tween_method(_shot_step.bind(shot, from, to, float(info.arc)), 0.0, 1.0, float(info.fly))
	tw.tween_callback(_shot_impact.bind(to, type, dmg))
	tw.tween_callback(shot.queue_free)
	snd_shoot.pitch_scale = randf_range(0.9, 1.2) * float(info.get("shoot_pitch", 1.0))
	snd_shoot.play()


## t가 0 -> 1로 가는 동안 매 프레임 불린다. 탄을 포물선 위에 놓고 진행 방향을 보게 돌린다.
func _shot_step(t: float, shot: Node3D, from: Vector3, to: Vector3, arc: float) -> void:
	var prev := shot.position
	var pos := from.lerp(to, t)
	pos.y += sin(t * PI) * arc
	shot.position = pos
	var d := pos - prev
	if d.length() > 0.01 and absf(d.normalized().y) < 0.98:
		shot.look_at(pos + d, Vector3.UP)


func _shot_impact(pos: Vector3, type: String, dmg: int) -> void:
	if not playing:
		return
	var info: Dictionary = Data.TOWERS[type]
	var blast: float = info.blast
	var killed := _damage_area(pos, blast, dmg, 999, int(info.boss_mult))
	var hits := last_hits
	# 착탄 효과는 전부 stages.gd TOWERS의 값으로 정해진다 (burn·slow·hit_*)
	var pitch := float(info.get("hit_pitch", 1.0))
	if info.get("burn", false):
		_add_patch(pos, blast, dmg)
	if info.get("slow", false):
		_slow_area(pos, blast, SLOW_SECONDS)
	if info.has("hit_flash"):
		_spawn_flash(pos, blast * float(info.get("hit_flash_scale", 1.0)), info.hit_flash, false)
	if info.has("hit_ring"):
		_spawn_flash(pos + Vector3(0, -0.2, 0), blast * float(info.get("hit_ring_scale", 1.0)), info.hit_ring, true)
	shake = maxf(shake, float(info.get("hit_shake", 0.0)))
	if hits > 0:
		_spawn_debris(pos + Vector3(0, 0.3, 0), 3 + hits, mesh_spark)
	if killed > 0:
		_spawn_debris(pos, 4 + killed * 2, mesh_debris)
		shake = maxf(shake, 0.12)
	if boom_snd_cd <= 0.0:
		boom_snd_cd = 0.06
		snd_boom.pitch_scale = randf_range(0.85, 1.2) * pitch
		snd_boom.play()


# ───────────── 불바닥 (화염탑) ─────────────
func _add_patch(pos: Vector3, radius: float, dmg: int) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh_ball
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.4, 0.05, 0.5)
	node.material_override = m
	add_child(node)
	node.position = Vector3(pos.x, 0.12, pos.z)
	node.scale = Vector3(radius, 0.03, radius)
	patches.append({
		"pos": pos, "radius": radius, "left": FIRE_SECONDS, "tick": 0.0,
		"dmg": dmg, "node": node, "mat": m,
	})


func _update_patches(delta: float) -> void:
	for i in range(patches.size() - 1, -1, -1):
		var p: Dictionary = patches[i]
		p.left -= delta
		if p.left <= 0.0:
			p.node.queue_free()
			patches.remove_at(i)
			continue
		# 일렁이는 밝기 + 끝나기 직전에 흐려진다
		var m: StandardMaterial3D = p.mat
		var c := m.albedo_color
		c.a = minf(0.5, float(p.left)) * (0.8 + 0.2 * sin(elapsed * 18.0 + float(i)))
		m.albedo_color = c
		p.tick -= delta
		if p.tick <= 0.0:
			p.tick = FIRE_TICK
			_damage_area(p.pos, p.radius, p.dmg, 999, 1)


# ───────────── 병사 (병영) ─────────────
func _update_soldiers(delta: float) -> void:
	for s in soldiers:
		var node: Node3D = s.node
		var tower: Dictionary = s.tower
		var leash: float = tower.info.reach
		# 0.3초마다 목표를 다시 고른다 (매 프레임 고르면 느리다)
		s.retarget -= delta
		var has_target: bool = s.target != null and not s.target.dead
		if s.retarget <= 0.0 or not has_target:
			s.retarget = 0.3
			s.target = _soldier_target(node.position, tower.pos, leash)
			has_target = s.target != null
		var goal: Vector3
		if has_target:
			goal = s.target.pos
		else:
			# 할 일이 없으면 병영 둘레의 제자리로 돌아간다
			goal = tower.pos + Vector3(cos(s.angle), 0.0, sin(s.angle)) * 2.4
		goal.y = 0.5
		var dist := node.position.distance_to(goal)
		var stop := 1.0 if has_target else 0.1
		if dist > stop:
			node.position = node.position.move_toward(goal, minf(SOLDIER_SPEED * delta, dist - stop))
		s.cd -= delta
		if has_target and dist < SOLDIER_HIT_RANGE and s.cd <= 0.0:
			s.cd = SOLDIER_INTERVAL / _rate_mult()
			var idx := _index_of(s.target)
			if idx != -1:
				var dmg: int = int(tower.info.damage) * int(tower.level) + tower_bonus
				var p: Vector3 = s.target.pos
				if _apply_damage(idx, dmg, node.position, int(tower.info.boss_mult)):
					_spawn_debris(p, 4, mesh_debris)
				else:
					_spawn_debris(p, 2, mesh_spark)


## 병영(home)에서 leash 안에 있는 적 중 병사(from)에게 가장 가까운 적. 없으면 null.
func _soldier_target(from: Vector3, home: Vector3, leash: float) -> Variant:
	var best: Variant = null
	var best_d := 1e12
	var leash2 := leash * leash
	for e in enemies:
		var p: Vector3 = e.pos
		if home.distance_squared_to(p) > leash2:
			continue
		var d := from.distance_squared_to(p)
		if d < best_d:
			best_d = d
			best = e
	return best


# ───────────── 연출 ─────────────
## 0.18초 동안 커지면서 투명해지는 섬광. flat=true면 바닥에 깔리는 원반 모양.
func _spawn_flash(pos: Vector3, radius: float, color: Color, flat: bool) -> void:
	flashes.append({"pos": pos, "r": radius, "color": color, "flat": flat, "t": 0.0})


## 섬광을 키우고 흐리게 해서 한꺼번에 그린다 (섬광마다 노드·재질을 만들지 않는다)
func _draw_flashes(delta: float) -> void:
	var drawn := 0
	for i in range(flashes.size() - 1, -1, -1):
		var f: Dictionary = flashes[i]
		var t: float = f.t + delta / FLASH_SECONDS
		if t >= 1.0:
			flashes.remove_at(i)
			continue
		f.t = t
		if drawn >= FLASH_SLOTS:
			continue
		var s: float = f.r * lerpf(0.35, 1.0, t)
		var col: Color = f.color
		col.a *= 1.0 - t
		flash_mm.set_instance_transform(drawn, Transform3D(Basis.from_scale(Vector3(s, 0.04 if f.flat else s, s)), f.pos))
		flash_mm.set_instance_color(drawn, col)
		drawn += 1
	flash_mm.visible_instance_count = drawn


## 작은 조각들이 한 번에 튀었다가 떨어진다 (mesh_debris = 빨간 파편, mesh_spark = 노란 불꽃)
func _spawn_debris(pos: Vector3, amount: int, mesh: Mesh) -> void:
	var ps := CPUParticles3D.new()
	ps.mesh = mesh
	ps.amount = mini(amount, 24)
	ps.lifetime = 0.5
	ps.one_shot = true
	ps.explosiveness = 1.0
	ps.direction = Vector3.UP
	ps.spread = 75.0
	ps.initial_velocity_min = 3.0
	ps.initial_velocity_max = 8.0
	ps.gravity = Vector3(0, -22, 0)
	ps.scale_amount_min = 0.6
	ps.scale_amount_max = 1.3
	# 위치를 먼저 정하고 나서 장면에 넣는다. (넣은 뒤에 옮기면 원점에서 터지는 버그가 있었다)
	ps.local_coords = true
	ps.emitting = false
	ps.position = pos
	add_child(ps)
	ps.emitting = true
	var tw := create_tween()
	tw.tween_interval(0.9)
	tw.tween_callback(ps.queue_free)


## 스테이지 시간의 마지막 25% 동안 해가 진다
func _update_dusk() -> void:
	var total := float(stage.time)
	var t := clampf((elapsed - total * 0.75) / (total * 0.25), 0.0, 1.0)
	if t <= 0.0:
		return
	env.background_color = _theme().sky.lerp(Color(0.10, 0.12, 0.28), t)
	env.ambient_light_color = Color(1, 1, 1).lerp(Color(0.55, 0.62, 1.0), t)
	env.ambient_light_energy = lerpf(0.45, 0.35, t)
	sun.light_energy = lerpf(1.1, 0.25, t)


# ───────────── 길 계산 ─────────────
func _build_lanes() -> void:
	var lo := Vector3(1e9, 0, 1e9)
	var hi := Vector3(-1e9, 0, -1e9)
	for src in stage.lanes:
		var pts := PackedVector3Array()
		for v in src.pts:
			pts.append(v)
		var lens := PackedFloat32Array()
		lens.append(0.0)
		var total := 0.0
		for i in pts.size():
			if i > 0:
				total += pts[i - 1].distance_to(pts[i])
				lens.append(total)
			lo.x = minf(lo.x, pts[i].x)
			lo.z = minf(lo.z, pts[i].z)
			hi.x = maxf(hi.x, pts[i].x)
			hi.z = maxf(hi.z, pts[i].z)
		# 구간마다 오른쪽 방향과 진행 각도를 미리 구해 둔다 (i번째 = pts[i-1] -> pts[i] 구간, 0번은 안 쓴다)
		var rights := PackedVector3Array([Vector3.ZERO])
		var yaws := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			var forward := (pts[i] - pts[i - 1]).normalized()
			rights.append(Vector3(forward.z, 0.0, -forward.x))
			yaws.append(atan2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z))
		lanes.append({
			"pts": pts, "len": lens, "rights": rights, "yaws": yaws, "total": total,
			"open_at": float(src.open_at), "mult": float(src.mult),
			"timer": 0.0, "announced": false, "rows": 0,
		})
	for def in stage.plots:
		lo.x = minf(lo.x, float(def[0]))
		hi.x = maxf(hi.x, float(def[0]))
	bounds_min = lo - Vector3(6, 0, 2)
	bounds_max = hi + Vector3(6, 0, 6)


## 길 시작점에서 dist만큼 걸어간 지점의 좌표. side는 길 중심에서 옆으로 비켜난 거리.
func _lane_pos(lane: Dictionary, dist: float, side: float) -> Vector3:
	var pts: PackedVector3Array = lane.pts
	var lens: PackedFloat32Array = lane.len
	for i in range(1, pts.size()):
		if dist <= lens[i]:
			var a := pts[i - 1]
			var b := pts[i]
			var t := (dist - lens[i - 1]) / (lens[i] - lens[i - 1])
			var right: Vector3 = lane.rights[i]
			return a.lerp(b, t) + right * side + Vector3(0, 0.35, 0)
	return pts[pts.size() - 1]


# ───────────── 소리 만들기 ─────────────
## 짧은 효과음을 수식으로 만든다. freq=음높이(Hz), dur=길이(초), noise=잡음 비율(0이면 맑은 '띵', 1이면 '퍽')
func _make_sound(freq: float, dur: float, noise: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var envelope := pow(1.0 - float(i) / float(n), 2.0)
		var s := sin(TAU * freq * t) * (1.0 - noise) + randf_range(-1.0, 1.0) * noise
		data.encode_s16(i * 2, int(clampf(s * envelope, -1.0, 1.0) * 12000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


## 음 몇 개를 차례로 울리는 짧은 가락. notes = 음높이(Hz) 목록, note_dur = 한 음 길이(초). 마지막 음은 두 배로 길게 끈다.
## (_make_sound와 달리 난수를 쓰지 않는다. --seed로 돌린 결과가 안 바뀌게)
func _make_jingle(notes: Array, note_dur: float) -> AudioStreamWAV:
	var rate := 22050
	var per := int(rate * note_dur)
	var n := per * (notes.size() + 1)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var k := mini(i / per, notes.size() - 1)
		var into := i - k * per   # 이 음이 시작된 뒤 지난 샘플 수
		var length := per * (2 if k == notes.size() - 1 else 1)
		var t := float(into) / float(rate)
		var envelope := pow(1.0 - float(into) / float(length), 1.5) * minf(1.0, into / 60.0)
		var f := float(notes[k])
		var s := sin(TAU * f * t) * 0.65 + sin(TAU * f * 2.0 * t) * 0.25 + sin(TAU * f * 3.0 * t) * 0.10
		data.encode_s16(i * 2, int(clampf(s * envelope, -1.0, 1.0) * 12000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _make_player(stream: AudioStream, volume_db: float, polyphony: int) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = volume_db
	p.max_polyphony = polyphony
	add_child(p)
	return p


func _build_sounds() -> void:
	snd_coin = _make_player(_make_sound(1320.0, 0.09, 0.0), -14.0, 8)
	snd_boom = _make_player(_make_sound(110.0, 0.16, 0.6), -8.0, 4)
	snd_swing = _make_player(_make_sound(300.0, 0.07, 0.85), -18.0, 2)
	snd_tick = _make_player(_make_sound(660.0, 0.04, 0.1), -16.0, 4)
	snd_build = _make_player(_make_sound(196.0, 0.35, 0.25), -6.0, 2)
	snd_shoot = _make_player(_make_sound(520.0, 0.05, 0.7), -20.0, 4)
	# 징글: 이기면 도-미-솔-높은 도로 올라가고, 지면 솔-미-도-낮은 솔로 내려간다
	snd_win = _make_player(_make_jingle([523.25, 659.25, 783.99, 1046.5], 0.13), -8.0, 1)
	snd_lose = _make_player(_make_jingle([392.0, 329.63, 261.63, 196.0], 0.20), -8.0, 1)


# ───────────── 세상 만들기 (시작할 때 한 번) ─────────────
func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	return m


func _unshaded(color: Color) -> StandardMaterial3D:
	var m := _mat(color)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## 꼭짓점마다 칠해 둔 색을 그대로 쓰는 재질. tint를 곱해서 전체 색조를 바꿀 수 있다 (흰색 = 그대로)
func _vcol_mat(tint: Color) -> StandardMaterial3D:
	var m := _mat(tint)
	m.vertex_color_use_as_albedo = true
	return m


## 기본 도형 여러 개를 색칠해서 모형 하나로 합친다 (중세 미니어처 느낌의 탑·병사·나무 등).
## parts = [[도형, 위치, 색], ...] 또는 [[도형, 위치, 색, 크기(Vector3)], ...]
## 합친 결과는 그리기 한 번(드로우콜 1개)으로 그려진다. 색은 꼭짓점에 칠해지므로 재질은 _vcol_mat 하나로 충분하다.
func _compose(parts: Array) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for part in parts:
		var prim: PrimitiveMesh = part[0]
		var xf := Transform3D(Basis(), part[1])
		if part.size() > 3:
			xf = xf.scaled_local(part[3])
		var arr := prim.get_mesh_arrays()
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var pi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var start := verts.size()
		for k in pv.size():
			verts.append(xf * pv[k])
			norms.append((xf.basis * pn[k]).normalized())
			cols.append(part[2])
		for k in pi.size():
			idx.append(start + pi[k])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	am.surface_set_material(0, mat_vcol)
	return am


func _box(x: float, y: float, z: float) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = Vector3(x, y, z)
	return m


func _cyl(top: float, bottom: float, h: float, seg: int = 10) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m


func _ball(r: float, seg: int = 10) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = seg
	m.rings = seg / 2
	return m


## 졸병 모형 (말판 위의 체스 말 같은 모양). 높이 약 0.7, 앞이 +z.
func _pawn_parts(body: Color, helmet: Color, extra: String) -> Array:
	var skin := Color(0.93, 0.78, 0.62)
	var parts := [
		[_cyl(0.26, 0.28, 0.06, 12), Vector3(0, -0.32, 0), Color(0.30, 0.25, 0.20)],   # 받침
		[_cyl(0.15, 0.24, 0.40, 10), Vector3(0, -0.10, 0), body],                     # 몸통
		[_ball(0.14, 8), Vector3(0, 0.20, 0), skin],                                   # 머리
		[_cyl(0.10, 0.16, 0.12, 8), Vector3(0, 0.30, 0), helmet],                     # 투구
	]
	if extra == "shield":
		parts.append([_box(0.40, 0.42, 0.06), Vector3(0, -0.08, 0.24), Color(0.55, 0.42, 0.25)])
		parts.append([_ball(0.06, 6), Vector3(0, -0.08, 0.28), Color(0.75, 0.70, 0.60)])
	elif extra == "cavalry":
		parts.append([_box(0.30, 0.18, 0.50), Vector3(0, -0.18, 0.0), Color(0.45, 0.30, 0.18)])   # 말 몸
		parts.append([_box(0.14, 0.20, 0.14), Vector3(0, -0.02, 0.28), Color(0.40, 0.26, 0.15)])  # 말 머리
	elif extra == "club":
		parts.append([_cyl(0.05, 0.09, 0.60, 6), Vector3(0.26, 0.05, 0.08), Color(0.45, 0.30, 0.18)])
		parts.append([_ball(0.10, 6), Vector3(0.26, 0.38, 0.08), Color(0.40, 0.27, 0.16)])
	elif extra == "staff":
		parts.append([_box(0.04, 0.80, 0.04), Vector3(0.24, 0.05, 0.05), Color(0.55, 0.42, 0.28)])
		parts.append([_ball(0.09, 6), Vector3(0.24, 0.48, 0.05), Color(0.45, 1.0, 0.55)])
	elif extra == "spear":
		parts.append([_box(0.04, 0.80, 0.04), Vector3(0.22, 0.05, 0.05), Color(0.55, 0.42, 0.28)])
		parts.append([_cyl(0.0, 0.05, 0.12, 6), Vector3(0.22, 0.50, 0.05), Color(0.80, 0.82, 0.85)])
	elif extra == "horns":
		parts.append([_cyl(0.0, 0.05, 0.18, 6), Vector3(-0.12, 0.40, 0), Color(0.95, 0.90, 0.80)])
		parts.append([_cyl(0.0, 0.05, 0.18, 6), Vector3(0.12, 0.40, 0), Color(0.95, 0.90, 0.80)])
	return parts


func _pawn_mesh(body: Color, helmet: Color, extra: String) -> ArrayMesh:
	return _compose(_pawn_parts(body, helmet, extra))


## 작은 졸병 여럿을 한 덩어리로 묶은 모형 (병영의 병사 한 "명"이 작은 부대처럼 보이게. 보이는 것만 바뀐다).
## offsets = 한 명씩 설 자리, size = 한 명의 크기 배수
func _squad_mesh(body: Color, helmet: Color, extra: String, offsets: Array, size: float) -> ArrayMesh:
	var all := []
	for off in offsets:
		for part in _pawn_parts(body, helmet, extra):
			var at: Vector3 = part[1]
			all.append([part[0], off + at * size, part[2], Vector3.ONE * size])
	return _compose(all)


## 나무 한 그루 (줄기 + 뾰족한 잎 두 겹)
func _tree_mesh(green: Color) -> ArrayMesh:
	return _compose([
		[_cyl(0.15, 0.2, 0.8, 6), Vector3(0, 0.4, 0), Color(0.42, 0.28, 0.18)],
		[_cyl(0.0, 1.0, 1.4, 8), Vector3(0, 1.3, 0), green],
		[_cyl(0.0, 0.75, 1.1, 8), Vector3(0, 2.0, 0), green.lightened(0.08)],
	])


func _build_shared_resources() -> void:
	mat_vcol = _vcol_mat(Color(1, 1, 1))
	mesh_boss = _pawn_mesh(Color(0.45, 0.05, 0.12), Color(0.15, 0.12, 0.12), "horns")
	mesh_debris = BoxMesh.new()
	mesh_debris.size = Vector3(0.2, 0.2, 0.2)
	mesh_debris.material = _mat(Color(0.86, 0.16, 0.16))
	mesh_spark = BoxMesh.new()
	mesh_spark.size = Vector3(0.16, 0.16, 0.16)
	mesh_spark.material = _unshaded(Color(1.0, 0.92, 0.4))
	mat_coin = _mat(Color(1.0, 0.80, 0.15))
	mesh_coin = CylinderMesh.new()
	mesh_coin.top_radius = 0.3
	mesh_coin.bottom_radius = 0.3
	mesh_coin.height = 0.09
	mesh_coin.radial_segments = 12
	mesh_coin.material = mat_coin
	mesh_ball = SphereMesh.new()
	mesh_ball.radius = 1.0
	mesh_ball.height = 2.0
	mesh_ball.radial_segments = 16
	mesh_ball.rings = 8
	# 병사: 작은 창병 셋이 한 조 (세모꼴). 병영 하나에 최대 9조 = 27명이 둘러선다
	mesh_soldier = _squad_mesh(Color(0.25, 0.45, 0.95), Color(0.78, 0.80, 0.85), "spear",
			[Vector3(0, -0.1, 0.30), Vector3(-0.28, -0.1, -0.18), Vector3(0.28, -0.1, -0.18)], 0.7)
	mesh_knight = _pawn_mesh(Color(0.78, 0.79, 0.84), Color(0.95, 0.78, 0.30), "shield")   # 기사: 은빛 갑옷 + 금 투구 + 방패
	mat_white = _unshaded(Color(1, 1, 1))
	mat_ice = _mat(Color(0.55, 0.8, 1.0))
	mesh_arrow = BoxMesh.new()
	mesh_arrow.size = Vector3(0.16, 0.16, 1.7)
	mat_arrow = _unshaded(Color(1.0, 0.95, 0.7))
	for type in Data.TOWERS:
		shot_mats[type] = _unshaded(Data.TOWERS[type].color)

	# 적: 종류마다 모형 하나와 그리기 묶음 하나. 새 적은 stages.gd UNITS에 한 줄 더하면 여기서 저절로 만들어진다.
	# 투구는 몸통 색을 어둡게 한 것 (위에서 내려다보면 투구가 제일 크게 보이므로 부대 색이 살아야 한다)
	var unit_mat := ShaderMaterial.new()
	unit_mat.shader = Shader.new()
	unit_mat.shader.code = UNIT_SHADER
	for kind in Data.UNITS:
		var u: Dictionary = Data.UNITS[kind]
		var body: Color = u.color
		unit_meshes[kind] = _pawn_mesh(body, u.get("helmet", body.darkened(0.35)), str(u.get("extra", "")))
		unit_kinds.append(kind)
		unit_mm.append(_make_multimesh(unit_meshes[kind], MAX_ENEMIES + DYING_SLOTS, unit_mat, true, false))
	unit_alive.resize(unit_kinds.size())
	# 코인
	coin_mat = ShaderMaterial.new()
	coin_mat.shader = Shader.new()
	coin_mat.shader.code = COIN_SHADER
	coin_mm = _make_multimesh(mesh_coin, MAX_COINS_ON_GROUND, coin_mat, false, false)
	pile_mm = _make_multimesh(mesh_coin, MAX_COINS_ON_GROUND, mat_coin, false, false)
	# 섬광: 공 하나를 색·크기만 바꿔 가며 그린다 (색은 묶음 안의 번호마다 따로 준다)
	var flash_mat := _unshaded(Color(1, 1, 1))
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.vertex_color_use_as_albedo = true
	flash_mat.vertex_color_is_srgb = true
	flash_mm = _make_multimesh(mesh_ball, FLASH_SLOTS, flash_mat, false, true, false)


## 그리기 묶음(MultiMesh)을 만들어 장면에 넣는다. capacity = 한 번에 그릴 수 있는 최대 개수.
## 처음에는 0개를 그린다. 그릴 때 set_instance_transform으로 자리를 적고 visible_instance_count로 개수를 정한다.
func _make_multimesh(mesh: Mesh, capacity: int, material: Material, custom: bool, colors: bool, shadows: bool = true) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = custom
	mm.use_colors = colors or custom   # 개체별 값(custom)만 켜면 적이 검게 나온다. 색도 같이 켜고 흰색(= 원래 색 그대로)으로 채워 둔다
	mm.mesh = mesh
	mm.instance_count = capacity
	if custom and not colors:
		for k in capacity:
			mm.set_instance_color(k, Color(1, 1, 1))
	mm.visible_instance_count = 0
	# 맵 전체를 덮는 상자를 "보이는 범위"로 정해 둔다 (안 정하면 엔진이 매 프레임 범위를 다시 잰다)
	mm.custom_aabb = AABB(Vector3(-150, -5, -150), Vector3(300, 60, 300))
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = material
	if not shadows:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return mm


## 지금 월드의 땅·흙길·하늘 색 (stages.gd의 WORLD_THEMES)
func _theme() -> Dictionary:
	var w := current_stage / Data.STAGES_PER_WORLD
	return Data.WORLD_THEMES[w] if w < Data.WORLD_THEMES.size() else Data.WORLD_THEMES[0]


func _build_world() -> void:
	# 하늘색·조명
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = _theme().sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC   # 밝은 색이 하얗게 날아가지 않게 눌러준다
	env.tonemap_white = 2.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.95, 0.85)   # 살짝 따뜻한 햇빛
	sun.shadow_enabled = shadows_on                # 모형 아래 그림자 (미니어처 느낌의 절반은 그림자)
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

	# 풀밭 (돌아다닐 수 있는 범위보다 넉넉하게)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(bounds_max.x - bounds_min.x + 80.0, bounds_max.z - bounds_min.z + 80.0)
	ground.mesh = gm
	ground.material_override = _mat(_theme().ground)
	ground.position = (bounds_min + bounds_max) * 0.5
	add_child(ground)

	# 흙길: 꺾이는 점 사이마다 납작한 상자 하나 + 꺾이는 점마다 원판 하나
	var dirt := _mat(_theme().dirt)
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			var seg := MeshInstance3D.new()
			var sm := BoxMesh.new()
			sm.size = Vector3(3.0, 0.04, a.distance_to(b))
			seg.mesh = sm
			seg.material_override = dirt
			add_child(seg)
			seg.look_at_from_position((a + b) * 0.5 + Vector3(0, 0.02, 0), b + Vector3(0, 0.02, 0), Vector3.UP)
		for p in pts:
			var joint := MeshInstance3D.new()
			var jm := CylinderMesh.new()
			jm.top_radius = 1.5
			jm.bottom_radius = 1.5
			jm.height = 0.04
			joint.mesh = jm
			joint.material_override = dirt
			joint.position = p + Vector3(0, 0.02, 0)
			add_child(joint)

	# 마을 회관 (길의 끝, 길보다 조금 아래쪽)
	# 작은 성채 모양: 돌 본관 + 빨간 지붕 + 양쪽 둥근 망루 + 문 + 깃발
	var first: PackedVector3Array = lanes[0].pts
	var hall_pos := first[first.size() - 1]
	var stone := Color(0.72, 0.70, 0.64)
	var roof_red := Color(0.62, 0.22, 0.18)
	var prism := PrismMesh.new()
	prism.size = Vector3(5.4, 1.6, 4.4)
	var parts := [
		[_box(5.0, 3.0, 4.0), Vector3(0, 1.5, 0), stone],
		[prism, Vector3(0, 3.8, 0), roof_red],
		[_box(1.3, 1.9, 0.12), Vector3(0, 0.95, -2.02), Color(0.38, 0.25, 0.15)],
		[_box(0.06, 1.6, 0.06), Vector3(0, 5.3, 0), Color(0.35, 0.25, 0.18)],
		[_box(0.9, 0.55, 0.04), Vector3(0.48, 5.8, 0), Color(0.20, 0.40, 0.90)],
	]
	for sx in [-1.0, 1.0]:
		parts.append([_cyl(0.85, 0.95, 4.4, 12), Vector3(2.7 * sx, 2.2, -1.7), stone.darkened(0.08)])
		parts.append([_cyl(0.0, 1.15, 1.7, 12), Vector3(2.7 * sx, 5.25, -1.7), roof_red])
	var hall := MeshInstance3D.new()
	hall.mesh = _compose(parts)
	hall.position = hall_pos + Vector3(0, 0, 2.5)
	add_child(hall)
	_build_hall_bar(hall_pos + Vector3(0, 0, HALL_BAR_BACK))

	_scatter_decor(hall_pos)

	cam = Camera3D.new()
	add_child(cam)
	cam.current = true


## 회관 뒤 바닥에 깔린 체력바: 어두운 판 + 파란 막대 + 바닥에 누운 숫자
func _build_hall_bar(at: Vector3) -> void:
	var plate := MeshInstance3D.new()
	plate.mesh = _box(HALL_BAR_LEN + 0.4, 0.10, 1.3)
	plate.material_override = _unshaded(Color(0.10, 0.10, 0.12))
	plate.position = at + Vector3(0, 0.05, 0)
	add_child(plate)
	hall_bar_fill = MeshInstance3D.new()
	hall_bar_fill.mesh = _box(HALL_BAR_LEN, 0.12, 0.95)
	hall_bar_fill.material_override = _unshaded(Color(0.25, 0.55, 0.95))
	hall_bar_fill.position = at + Vector3(0, 0.07, 0)
	add_child(hall_bar_fill)
	lbl_hall = Label3D.new()
	lbl_hall.font = font
	lbl_hall.font_size = 72
	lbl_hall.outline_size = 18
	lbl_hall.pixel_size = 0.011
	lbl_hall.rotation_degrees.x = -90.0   # 바닥에 눕힌다 (글자 위쪽이 화면 위쪽)
	lbl_hall.position = at + Vector3(0, 0.16, 0)
	add_child(lbl_hall)


## 남은 체력에 맞춰 바닥 체력바를 줄인다 (왼쪽 끝 고정)
func _update_hall_bar() -> void:
	var r := clampf(float(hall_hp) / maxf(1.0, float(hall_max)), 0.0, 1.0)
	var left := lbl_hall.position.x - HALL_BAR_LEN * 0.5
	hall_bar_fill.visible = r > 0.0
	hall_bar_fill.scale.x = maxf(r, 0.001)
	hall_bar_fill.position.x = left + HALL_BAR_LEN * r * 0.5
	var mat := hall_bar_fill.material_override as StandardMaterial3D
	mat.albedo_color = Color(0.25, 0.55, 0.95) if r > 0.3 else Color(0.90, 0.25, 0.20)
	lbl_hall.text = "회관 %d" % hall_hp


## 길·칸·회관을 피해서 나무와 바위를 흩뿌린다. 스테이지마다 같은 배치가 나오도록 스테이지 번호를 씨앗으로 쓴다.
## 움직이지 않는 장식이라 모형 종류(나무 3 + 덤불 + 바위)마다 그리기 묶음 하나로 합친다.
func _scatter_decor(hall_pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + current_stage
	var rock := _compose([
		[_ball(0.6, 7), Vector3(0, 0.15, 0), Color(0.58, 0.57, 0.55), Vector3(1.0, 0.55, 0.8)],
		[_ball(0.35, 6), Vector3(0.45, 0.08, 0.2), Color(0.52, 0.51, 0.50), Vector3(1.0, 0.6, 1.0)],
	])
	var bush := _compose([
		[_ball(0.45, 7), Vector3(0, 0.25, 0), Color(0.28, 0.50, 0.22)],
		[_ball(0.35, 7), Vector3(0.4, 0.2, 0.15), Color(0.32, 0.55, 0.24)],
	])
	var tree_count := 3
	var meshes: Array = [
		_tree_mesh(Color(0.16, 0.34, 0.17)), _tree_mesh(Color(0.22, 0.40, 0.16)), _tree_mesh(Color(0.13, 0.29, 0.19)),
		bush, rock,
	]
	var spots: Array = []   # 모형마다 놓일 자리(Transform3D) 목록
	for m in meshes:
		spots.append([])
	var blocked: Array = []   # [위치(Vector2), 반지름]
	for def in stage.plots:
		blocked.append([Vector2(def[0], def[1]), 2.6])
	blocked.append([Vector2(stage.star.x, stage.star.z), 2.6])
	blocked.append([Vector2(stage.king.x, stage.king.z), 2.0])
	blocked.append([Vector2(hall_pos.x, hall_pos.z + 2.5), 6.0])
	var lo := bounds_min - Vector3(14, 0, 14)
	var hi := bounds_max + Vector3(14, 0, 10)
	var placed := 0
	for attempt in 600:
		if placed >= 110:
			break
		var p := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.z, hi.z))
		var ok := true
		for b in blocked:
			if p.distance_to(b[0]) < b[1]:
				ok = false
				break
		if ok:
			for lane in lanes:
				var pts: PackedVector3Array = lane.pts
				for i in range(1, pts.size()):
					var q := Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i - 1].x, pts[i - 1].z), Vector2(pts[i].x, pts[i].z))
					if q.distance_to(p) < 3.2:
						ok = false
						break
				if not ok:
					break
		if not ok:
			continue
		var which := tree_count + 1   # 바위
		var roll := rng.randf()
		if roll < 0.6:
			which = rng.randi() % tree_count
		elif roll < 0.8:
			which = tree_count   # 덤불
		var turn := rng.randf_range(0.0, TAU)
		var size := rng.randf_range(0.8, 1.35)
		spots[which].append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(p.x, 0, p.y)))
		blocked.append([p, 1.6])
		placed += 1
	for k in meshes.size():
		var list: Array = spots[k]
		if list.is_empty():
			continue
		var mm := _make_multimesh(meshes[k], list.size(), mat_vcol, false, false)
		for j in list.size():
			mm.set_instance_transform(j, list[j])
		mm.visible_instance_count = list.size()


func _build_king() -> void:
	king = Node3D.new()
	king.position = stage.king
	add_child(king)
	# 왕 모형: 파란 옷, 빨간 망토(등 쪽 = -z), 금관, 오른손의 칼. 앞이 +z (이동 방향을 본다)
	var gold := Color(1.0, 0.80, 0.15)
	var body := MeshInstance3D.new()
	body.mesh = _compose([
		[_cyl(0.50, 0.55, 0.10, 14), Vector3(0, 0.05, 0), Color(0.30, 0.25, 0.20)],    # 받침
		[_cyl(0.30, 0.48, 1.00, 12), Vector3(0, 0.60, 0), Color(0.20, 0.40, 0.90)],    # 옷
		[_box(0.70, 1.00, 0.08), Vector3(0, 0.62, -0.36), Color(0.75, 0.12, 0.15)],    # 망토
		[_cyl(0.34, 0.34, 0.10, 12), Vector3(0, 1.12, 0), Color(0.95, 0.95, 0.90)],    # 흰 털 깃
		[_ball(0.28, 10), Vector3(0, 1.38, 0), Color(0.93, 0.78, 0.62)],               # 머리
		[_cyl(0.26, 0.22, 0.24, 10), Vector3(0, 1.66, 0), gold],                      # 관
		[_box(0.08, 0.90, 0.05), Vector3(0.52, 0.85, 0.15), Color(0.85, 0.87, 0.92)],  # 칼날
		[_box(0.30, 0.06, 0.08), Vector3(0.52, 0.42, 0.15), gold],                    # 칼자루
	])
	king.add_child(body)
	# 발밑 고리 = 코인이 끌려오는 범위 (이 안에 들어온 코인만 줍는다)
	king_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = COIN_PULL_RANGE - 0.1
	tor.outer_radius = COIN_PULL_RANGE
	tor.rings = 48
	king_ring.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(1.0, 0.85, 0.25, 0.5)
	king_ring.material_override = rm
	king_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	king_ring.position = Vector3(0, 0.06, 0)
	king_ring.scale = Vector3(1, 0.05, 1)
	king.add_child(king_ring)
	# 횃불 오라: 불 오라 범위의 주황 고리 + 둘레의 불꽃 8개 (횃불을 주웠을 때만 보인다)
	torch_ring = MeshInstance3D.new()
	var flames := []
	for k in 8:
		var a := TAU * k / 8.0
		flames.append([_ball(0.28, 6), Vector3(cos(a), 0.3, sin(a)) * TORCH_RADIUS, Color(1.0, 0.5, 0.08)])
		flames.append([_ball(0.16, 6), Vector3(cos(a) * TORCH_RADIUS, 0.6, sin(a) * TORCH_RADIUS), Color(1.0, 0.9, 0.4)])
	torch_ring.mesh = _compose(flames)
	var flame_mat := _unshaded(Color(1, 1, 1))
	flame_mat.vertex_color_use_as_albedo = true
	torch_ring.material_override = flame_mat
	var fire_line := MeshInstance3D.new()
	var ft := TorusMesh.new()
	ft.inner_radius = TORCH_RADIUS - 0.12
	ft.outer_radius = TORCH_RADIUS
	ft.rings = 48
	fire_line.mesh = ft
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.albedo_color = Color(1.0, 0.45, 0.08, 0.7)
	fire_line.material_override = fm
	fire_line.scale = Vector3(1, 0.05, 1)
	fire_line.position.y = 0.08
	torch_ring.add_child(fire_line)
	torch_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torch_ring.visible = false
	king.add_child(torch_ring)
	# 카메라: 비스듬히 내려다본다. 적이 위에서 오니까 왕보다 조금 위쪽(-z)을 바라본다.
	cam_base = king.position + Vector3(0, 30, 15)
	cam.position = cam_base
	cam.look_at(king.position + Vector3(0, 0, -5), Vector3.UP)


# ───────────── 화면 UI ─────────────
func _make_label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	return l


func _make_button(text: String, on_press: Callable, disabled: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(480, 88)   # 손가락으로 누르기 좋은 크기
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 30)
	b.pressed.connect(on_press)
	return b


func _make_circle(diameter: float, color: Color) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(diameter * 0.5))
	p.add_theme_stylebox_override("panel", sb)
	p.size = Vector2(diameter, diameter)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.visible = false
	return p


func _build_hud() -> void:
	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	lbl_info = _make_label("", 20, Color(1, 1, 1))
	lbl_info.position = Vector2(24, 24)
	hud_layer.add_child(lbl_info)

	lbl_coins = _make_label("", 48, Color(1.0, 0.86, 0.25))
	lbl_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_coins.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	lbl_coins.offset_left = -320
	lbl_coins.offset_right = -24
	lbl_coins.offset_top = 14
	lbl_coins.offset_bottom = 80
	lbl_coins.pivot_offset = Vector2(296, 33)
	hud_layer.add_child(lbl_coins)

	# 코인 숫자 아래: 배속(x1/x2), 일시정지
	btn_speed = _hud_button("x1", _toggle_speed, Vector2(-196, 92))
	_hud_button("II", _pause_game, Vector2(-104, 92))

	lbl_center = _make_label("", 36, Color(1, 1, 1))
	lbl_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_center.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lbl_center.visible = false
	hud_layer.add_child(lbl_center)

	joy_ring = _make_circle(JOY_RADIUS * 2.0, Color(1, 1, 1, 0.18))
	joy_knob = _make_circle(70.0, Color(1, 1, 1, 0.55))
	hud_layer.add_child(joy_ring)
	hud_layer.add_child(joy_knob)


## 판 안의 작은 버튼 (오른쪽 위 기준 위치). 누르는 입력은 조이스틱으로 가지 않는다.
func _hud_button(text: String, on_press: Callable, offset: Vector2) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 30)
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	b.offset_left = offset.x
	b.offset_right = offset.x + 80.0
	b.offset_top = offset.y
	b.offset_bottom = offset.y + 64.0
	b.pressed.connect(on_press)
	hud_layer.add_child(b)
	return b


func _toggle_speed() -> void:
	Engine.time_scale = 1.0 if Engine.time_scale > 1.0 else 2.0
	btn_speed.text = "x%d" % int(Engine.time_scale)


func _pause_game() -> void:
	if not playing:
		return
	_release_joystick()
	get_tree().paused = true
	var box := _make_overlay(Color(0, 0, 0, 0.6))
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS   # 멈춘 동안에도 버튼이 눌려야 한다
	box.add_child(_centered_label("일시정지", 48, Color(1, 1, 1)))
	box.add_child(_make_button("계속하기", _resume_game, false))
	box.add_child(_settings_row())
	box.add_child(_make_button("다시 하기", _start_stage.bind(current_stage), false))
	box.add_child(_make_button("스테이지 선택", _go_menu, false))


func _resume_game() -> void:
	get_tree().paused = false
	menu_layer.queue_free()


## 화면 가운데 세로로 쌓이는 상자를 만들어 돌려준다 (메뉴·결과 화면 공용)
func _make_overlay(bg_color: Color) -> VBoxContainer:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var bg := ColorRect.new()
	bg.color = bg_color
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	center.add_child(box)
	menu_layer = layer
	return box


func _centered_label(text: String, size: int, color: Color) -> Label:
	var l := _make_label(text, size, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## 홈 화면. menu_page에 따라 스테이지 고르기 쪽이나 강화 쪽을 그린다.
## 쪽을 바꿀 때는 장면을 다시 읽지 않고 이 화면만 지우고 다시 그린다 (_show_menu_page).
func _build_menu() -> void:
	var box := _make_overlay(Color(0.22, 0.48, 0.32))
	if menu_page == "upgrades":
		_build_upgrade_page(box)
	else:
		_build_stage_page(box)
	# 화면 맨 아래 가운데에 버전 표기
	var ver := _make_label(VERSION, 22, Color(1, 1, 1, 0.8))
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	ver.offset_top = -64
	ver.offset_bottom = -24
	# 버전 글자를 5번 누르면 테스트용 "전부 열기" 버튼이 나타난다
	ver.mouse_filter = Control.MOUSE_FILTER_STOP
	ver.gui_input.connect(_on_version_tap)
	menu_layer.add_child(ver)


func _show_menu_page(page: String, world: int) -> void:
	menu_page = page
	if page != "upgrades":
		refund_armed = false
	menu_world = world
	menu_layer.queue_free()
	_build_menu()


func _build_stage_page(box: VBoxContainer) -> void:
	box.add_child(_centered_label("Coin Castle", 64, Color(1.0, 0.86, 0.25)))
	box.add_child(_centered_label("◆ 보석 %d" % gems, 28, Color(0.75, 0.9, 1.0)))
	# 월드 고르기: ◀ 월드 1 · 푸른 들판 ▶
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var world_count: int = Data.WORLDS.size()
	var prev := _make_button("◀", _show_menu_page.bind("stages", menu_world - 1), menu_world <= 0)
	prev.custom_minimum_size = Vector2(88, 72)
	row.add_child(prev)
	var wl := _centered_label("월드 %d · %s" % [menu_world + 1, Data.WORLDS[menu_world]], 30, Color(1, 1, 1))
	wl.custom_minimum_size = Vector2(280, 72)
	wl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(wl)
	var nxt := _make_button("▶", _show_menu_page.bind("stages", menu_world + 1), menu_world >= world_count - 1)
	nxt.custom_minimum_size = Vector2(88, 72)
	row.add_child(nxt)
	box.add_child(row)
	# 보통 판 -> 어려움 판 -> 끝없는 판 -> 보통 판 ... (누를 때마다 바뀐다)
	var mode_text := "보통 판 (누르면 어려움)"
	if hard:
		mode_text = "어려움 판 (조건이 붙음, 보석 2배)"
	elif endless:
		mode_text = "끝없는 판 (깬 스테이지에서 얼마나 버티나)"
	var mode_btn := _make_button(mode_text, _cycle_mode, false)
	mode_btn.custom_minimum_size = Vector2(480, 60)
	mode_btn.add_theme_font_size_override("font_size", 24)
	if endless:
		mode_btn.add_theme_color_override("font_color", Color(1.0, 0.80, 0.45))
	elif hard:
		mode_btn.add_theme_color_override("font_color", Color(1.0, 0.55, 0.55))
	box.add_child(mode_btn)
	# 이 월드의 스테이지 5칸
	for k in Data.STAGES_PER_WORLD:
		var i: int = menu_world * Data.STAGES_PER_WORLD + k
		var text := ""
		var disabled := true
		if i >= Data.STAGES.size():
			text = "%s   준비 중" % _stage_id(i)
		elif i >= _unlocked_count():
			text = "%s   %s   (잠김)" % [_stage_id(i), Data.STAGES[i].name]
		else:
			var s: Dictionary = Data.STAGES[i]
			disabled = false
			# 별을 이름 앞에 둔다 (뒤에 두면 오른쪽의 "새 탑·새 적" 딱지에 가린다)
			text = "%s %s %s" % [_stage_id(i), _star_text(int(stars.get(i, 0))), s.name]
			if endless:
				var best := int(endless_best.get(i, 0))
				disabled = int(stars.get(i, 0)) == 0   # 보통 판으로 먼저 깨야 열린다
				text = "%s %s   %s" % [_stage_id(i), s.name, "(먼저 깨야 열림)" if disabled else (("최고 %d초" % best) if best > 0 else "기록 없음")]
		if hard and i < Data.STAGES.size():
			# 어려움 판: 별은 따로 센다. 두 번째 줄에 도전 조건
			disabled = not _hard_open(i)
			var why := ""
			if i >= cleared:
				why = "  (보통 먼저)"
			elif disabled:
				why = "  (앞 판 먼저)"
			text = "%s %s %s%s\n   %s" % [_stage_id(i), _star_text(int(hard_stars.get(i, 0))), Data.STAGES[i].name, why, _rules_text(Data.HARD[i])]
		var btn := _make_button(text, _start_stage.bind(i), disabled)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if hard:
			btn.add_theme_font_size_override("font_size", 25)
			btn.custom_minimum_size = Vector2(480, 96)
		if not endless and not hard and i < _unlocked_count() and str(Data.STAGES[i]["new"]) != "":
			btn.add_child(_new_badge(str(Data.STAGES[i]["new"])))
		box.add_child(btn)
	box.add_child(_make_button("◆ 강화", _show_menu_page.bind("upgrades", menu_world), false))
	box.add_child(_settings_row())
	if cheat_taps >= 5 and _unlocked_count() < Data.STAGES.size():
		var cheat := _make_button("전부 열기 (테스트용)", _unlock_all, false)
		cheat.custom_minimum_size = Vector2(480, 56)
		cheat.add_theme_font_size_override("font_size", 20)
		box.add_child(cheat)


func _build_upgrade_page(box: VBoxContainer) -> void:
	box.add_child(_centered_label("강화", 56, Color(1.0, 0.86, 0.25)))
	box.add_child(_centered_label("◆ 보석 %d" % gems, 28, Color(0.75, 0.9, 1.0)))
	box.add_child(_centered_label("모든 스테이지에 적용됩니다", 22, Color(1, 1, 1)))
	for key in Data.UPGRADES:
		var u: Dictionary = Data.UPGRADES[key]
		var level: int = upgrades.get(key, 0)
		var costs: Array = u.costs
		var now := "+%s%s" % [_fmt_amount(float(u.per) * level), u.unit]
		var text := ""
		var disabled := true
		if level >= costs.size():
			text = "%s %s  (최대)" % [u.label, now]
		else:
			var cost: int = costs[level]
			var after := "+%s%s" % [_fmt_amount(float(u.per) * (level + 1)), u.unit]
			text = "%s %s → %s   ◆%d" % [u.label, now, after, cost]
			disabled = gems < cost
		var b := _make_button(text, _buy_upgrade.bind(key), disabled)
		b.add_theme_font_size_override("font_size", 26)
		box.add_child(b)
	var spent := _spent_gems()
	var refund_text := "정말 되돌릴까요? 한 번 더 누르세요" if refund_armed else "강화 되돌리기 (◆%d 돌려받기)" % spent
	var rb := _make_button(refund_text, _refund_upgrades, spent == 0)
	rb.add_theme_font_size_override("font_size", 24)
	if refund_armed:
		rb.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	box.add_child(rb)
	box.add_child(_make_button("돌아가기", _show_menu_page.bind("stages", menu_world), false))


## 결과 화면 아래에 붙는 이번 판의 강화 단계. 준기님이 결과 화면을 찍어 보내면 어떤 강화로 깼는지 바로 알 수 있게.
## 예: "강화 (보석 520 투자)\n코인 2/5 · 체력 1/5 · 베기 4/4\n이동 2/4 · 결제 0/4 · 기사 0/4"
func _upgrade_summary() -> String:
	var parts: Array = []
	for key in Data.UPGRADES:
		var name := str(Data.UPGRADES[key].get("short", Data.UPGRADES[key].label))
		parts.append("%s %d/%d" % [name, int(upgrades.get(key, 0)), Data.UPGRADES[key].costs.size()])
	var half := ceili(parts.size() / 2.0)
	return "강화 (보석 %d 투자)\n%s\n%s" % [_spent_gems(), " · ".join(parts.slice(0, half)), " · ".join(parts.slice(half))]


## 이긴 판의 별: 남은 회관 체력 비율로 1~3개 (기준은 stages.gd의 STAR_HP_RATIOS)
func _star_count() -> int:
	var r := float(hall_hp) / maxf(1.0, float(hall_max))
	var n := 1
	for need in Data.STAR_HP_RATIOS:
		if r >= float(need):
			n += 1
	return n


func _star_text(n: int) -> String:
	return "★".repeat(n) + "☆".repeat(3 - n)


## 지금까지 강화에 쓴 보석 합계
func _spent_gems() -> int:
	var total := 0
	for key in Data.UPGRADES:
		var costs: Array = Data.UPGRADES[key].costs
		for k in mini(int(upgrades.get(key, 0)), costs.size()):
			total += int(costs[k])
	return total


## 강화를 전부 0단계로 되돌리고 쓴 보석을 다 돌려준다. 실수 방지로 두 번 눌러야 한다.
func _refund_upgrades() -> void:
	if not refund_armed:
		refund_armed = true
		_show_menu_page("upgrades", menu_world)
		return
	refund_armed = false
	gems += _spent_gems()
	for key in Data.UPGRADES:
		upgrades[key] = 0
	_save_progress()
	_show_menu_page("upgrades", menu_world)


## 0.25 -> "0.25", 10.0 -> "10"
func _fmt_amount(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return str(snappedf(v, 0.01))


func _buy_upgrade(key: String) -> void:
	var level: int = upgrades.get(key, 0)
	var costs: Array = Data.UPGRADES[key].costs
	if level >= costs.size() or gems < int(costs[level]):
		return
	gems -= int(costs[level])
	upgrades[key] = level + 1
	refund_armed = false
	_save_progress()
	_show_menu_page("upgrades", menu_world)


func _build_end_overlay(text: String, show_next: bool) -> void:
	var box := _make_overlay(Color(0, 0, 0, 0.6))
	var msg := _make_label(text, 34, Color(1, 1, 1))
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(msg)
	if show_next:
		box.add_child(_make_button("다음 스테이지", _start_stage.bind(current_stage + 1), false))
	box.add_child(_make_button("다시 하기", _start_stage.bind(current_stage), false))
	box.add_child(_make_button("스테이지 선택", _go_menu, false))


func _update_camera(delta: float) -> void:
	# 세로 화면은 좌우가 좁으니 시야각을 넓힌다
	var vp := get_viewport().get_visible_rect().size
	cam.fov = 60.0 if vp.x < vp.y else 42.0
	var want := (test_cam_at if test_cam_on else king.position) + Vector3(0, 30, 15)   # --camat=x:z 이면 그 자리를 비춘다 (화면 찍기용)
	cam_base = cam_base.lerp(want, clampf(delta * 5.0, 0.0, 1.0))
	cam.position = cam_base + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * shake


## 스테이지 버튼 오른쪽에 붙는 딱지. 새 탑은 초록 "새 탑 · 화살탑", 새 적은 빨강 "새 적 · 방패병".
func _new_badge(what: String) -> Label:
	var tower := _new_is_tower(what)
	var lb := _make_label("%s · %s" % ["새 탑" if tower else "새 적", what], 22, Color(1, 1, 1))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.55, 0.25) if tower else Color(0.70, 0.18, 0.16)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	lb.add_theme_stylebox_override("normal", sb)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lb.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, 14)
	lb.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	return lb


## 스테이지의 "new"(처음 나오는 것)가 탑이면 true, 적이면 false. 탑 이름은 "화살탑"처럼 label + "탑"이거나 "병영".
func _new_is_tower(what: String) -> bool:
	for t in Data.TOWERS.values():
		if what == str(t.label) or what == str(t.label) + "탑":
			return true
	return false


func _update_hud() -> void:
	lbl_coins.text = "● %d" % coins
	lbl_coins.scale = Vector2.ONE * (1.0 + 0.3 * hud_pop)
	_update_hall_bar()
	var cap := ("   탑 %d/%d" % [towers.size(), int(rules.max_towers)]) if rules.has("max_towers") else ""
	lbl_info.text = "%s%s   회관 %d/%d   %s %d초\n적 체력 %d   탑 +%d   공속 +%d%%   처치 %d" % [
			"어려움 " if hard else "", _stage_id(current_stage) + cap, hall_hp, hall_max, "버틴" if endless else "남은", int(elapsed) if endless else maxi(0, int(float(stage.time) - elapsed)),
			_hp_level(), tower_bonus, roundi(RATE_STEP * 100.0 * rate_bonus), kills]


# ───────────── 첫 판 안내 ─────────────
## 1-1을 아직 못 깬 사람에게만, 화면 아래쪽에 지금 할 일을 한 가지씩 보여준다.
## 보여주기만 하고 게임 진행에는 손대지 않는다 (봇 결과가 안 바뀐다).
func _start_tutorial() -> void:
	tut_step = 0
	tut_timer = 0.0
	tut_start = king.position
	tut_label = _centered_label("", 30, Color(1, 1, 1))
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.16, 0.78)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	tut_label.add_theme_stylebox_override("normal", sb)
	tut_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tut_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	tut_label.offset_left = 40
	tut_label.offset_right = -40
	tut_label.offset_top = -330
	tut_label.offset_bottom = -220
	tut_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hud_layer.add_child(tut_label)
	tut_arrow = _make_pickup_arrow(Color(1.0, 0.88, 0.25))
	tut_arrow.visible = false
	tut_finger = _make_circle(64.0, Color(1, 1, 1, 0.75))
	hud_layer.add_child(tut_finger)
	_set_tutorial_text()


func _set_tutorial_text() -> void:
	var texts := [
		"화면을 누른 채 끌면\n그 방향으로 왕이 움직입니다",
		"적에게 다가가면 왕이 알아서 벱니다\n떨어진 코인을 주우세요",
		"숫자가 적힌 칸 위에 서 있으면\n코인을 내고 탑을 짓습니다",
		"탑 옆의 '강화' 칸을 밟으면 더 세집니다\n시간이 끝날 때까지 회관을 지키세요",
	]
	tut_label.text = texts[tut_step]


## 가장 싼 건설 칸 (안내 화살표가 가리킬 곳). 없으면 -1.
func _cheapest_build_plot() -> int:
	var best := -1
	for i in plots.size():
		if plots[i].kind == "build" and (best == -1 or int(plots[i].left) < int(plots[best].left)):
			best = i
	return best


func _update_tutorial(delta: float) -> void:
	if tut_step < 0:
		return
	tut_timer += delta
	var next := false
	var target := _cheapest_build_plot()
	if tut_step == 0:
		# 손가락 흉내: 화면 아래쪽에서 좌우로 오간다
		var vp := get_viewport().get_visible_rect().size
		tut_finger.visible = true
		tut_finger.position = Vector2(vp.x * 0.5 + sin(tut_timer * 2.5) * 110.0, vp.y * 0.60) - tut_finger.size * 0.5
		next = king.position.distance_to(tut_start) > 3.0
	elif tut_step == 1:
		next = not towers.is_empty() or (target != -1 and coins >= int(plots[target].left))
	elif tut_step == 2:
		tut_arrow.visible = target != -1 and towers.is_empty()
		if tut_arrow.visible:
			_place_pickup_arrow(tut_arrow, plots[target].pos, tut_timer)
		next = not towers.is_empty()
	else:
		next = tut_timer > 7.0
	if not next:
		return
	tut_finger.visible = false
	tut_arrow.visible = false
	tut_timer = 0.0
	tut_step += 1
	if tut_step > 3:
		_end_tutorial()
	else:
		_set_tutorial_text()


func _end_tutorial() -> void:
	if tut_label == null:
		return
	tut_step = -1
	tut_label.queue_free()
	tut_arrow.queue_free()
	tut_finger.queue_free()
	tut_label = null


# ───────────── 소리 켜고 끄기 · 숨긴 버튼 ─────────────
func _sound_text() -> String:
	return "소리: 켜짐" if sound_on else "소리: 꺼짐"


## 모든 소리가 지나가는 통로(0번 = Master)를 통째로 막는다. 설정은 저장 파일에 남는다.
func _toggle_sound() -> void:
	sound_on = not sound_on
	AudioServer.set_bus_mute(0, not sound_on)
	_save_progress()


## 홈 화면 맨 아래 버전 글자를 5번 누르면 "전부 열기 (테스트용)" 버튼이 나타난다
func _on_version_tap(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		cheat_taps += 1
		if cheat_taps == 5:
			_show_menu_page(menu_page, menu_world)


## 소리·그림자 버튼 한 줄 (홈 화면과 일시정지 화면 공용)
func _settings_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var snd := _make_button(_sound_text(), _toggle_sound, false)
	snd.pressed.connect(func() -> void: snd.text = _sound_text())
	var shd := _make_button(_shadow_text(), _toggle_shadows, false)
	shd.pressed.connect(func() -> void: shd.text = _shadow_text())
	for b in [snd, shd]:
		b.custom_minimum_size = Vector2(234, 60)
		b.add_theme_font_size_override("font_size", 24)
		row.add_child(b)
	return row


func _shadow_text() -> String:
	return "그림자: 켜짐" if shadows_on else "그림자: 꺼짐"


## 그림자를 끄면 그리기 명령이 거의 절반으로 준다 (폰에서 버벅일 때)
func _toggle_shadows() -> void:
	shadows_on = not shadows_on
	if sun != null:
		sun.shadow_enabled = shadows_on
	_save_progress()


## 홈 화면 모드 버튼: 보통 -> 어려움 -> 끝없는 판 -> 보통
func _cycle_mode() -> void:
	if not hard and not endless:
		hard = true
	elif hard:
		hard = false
		endless = true
	else:
		endless = false
	_show_menu_page("stages", menu_world)
