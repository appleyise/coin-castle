@abstract
extends Node3D
## Coin Castle 게임 코드의 맨 아래층: 상수, 게임 상태(변수), 진행 상황을 읽는 작은 함수.
##
## 파일 구성 (v0.33에서 main.gd 하나를 다섯으로 나눴다. 아래 파일이 위 파일을 물려받는다 = extends)
##   stages.gd      스테이지·탑·적·강화의 숫자와 좌표 (데이터만. 밸런스는 여기서 고친다)
##   game_base.gd   상수, 게임 상태 변수, 아래 파일에 있는 함수의 이름표(@abstract)  <- 이 파일
##   game_world.gd  세상 만들기: 재질·모형·땅·나무·회관·왕·소리·길·집 자리 (판 시작 때 한 번)
##   game_play.gd   판 진행: 왕 이동·공격, 적, 코인, 보스 아이템, 기사, 칸, 탑, 불바닥, 병사, 연출
##   game_ui.gd     화면 UI: HUD, 홈 화면(스테이지·강화), 결과 화면, 첫 판 안내, 설정 버튼
##   main.gd        장면에 붙는 파일. VERSION, 시작(_ready), 매 프레임(_process), 판 끝, 저장, 테스트 옵션, 배치 검사
## 아래 파일은 위 파일의 변수·함수를 그냥 쓴다. 위 파일이 아래 파일의 함수를 부를 때는
## 이 파일 끝의 @abstract 줄에 그 함수 이름을 적어 둔다 (C의 함수 선언과 같다. 빠지면 Godot가 실행 전에 알려준다).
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
static var menu_page := "stages"   # 홈 화면 안의 쪽: "stages" = 스테이지 고르기, "upgrades" = 강화, "settings" = 설정 (v0.44)
static var menu_pick := -1       # 홈 화면에서 고른 스테이지 (-1 = 이 월드에서 다음에 할 판을 저절로 고른다, v0.50)
static var update_code := 0      # v0.17.0: 플레이 스토어에 나온 새 버전의 versionCode (0 = 없음·모름). 게임을 켤 때 한 번 물어본다. 테스트: --fakeupdate
static var update_asked := false
static var update_checker: Object = null   # 답을 기다리는 동안의 자바 쪽 (장면을 다시 읽어도 이어서 기다린다)
static var update_later := false # "나중에"를 눌렀다 (이번에 켜 둔 동안만)
static var cheat_taps := 0       # 홈 화면 맨 아래 버전 글자를 누른 횟수. 5번 누르면 "전부 열기"가 나타난다 (데모에서는 숨겨 둔다)
static var endless := false      # 끝없는 판: 시간 제한 없이 회관이 무너질 때까지. 홈 화면에서 고른다 (테스트: --endless)
static var hard := false         # 어려움 판 (v0.31): 같은 맵에 적 체력 배수 + 판마다 도전 조건 (stages.gd HARD). 테스트: --hard
static var hard_tier := 1        # v0.89: 어려움 판의 도전 단계 1~3 (stages.gd HARD_TIERS). 홈 어려움 탭에서 고른다. 테스트: --tier=2
static var weekly := false       # v0.25.0: 주간 도전 (무한 판 + 이번 주 규칙, stages.gd WEEKLY). endless도 켜져 있다. 테스트: --weekly=n
static var king_look := 0        # v0.90: 고른 왕 겉모습 (KING_LOOKS 번호). 저장 [settings] king_look. 테스트: --kinglook=3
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
#   --tier=N      (--hard와 같이) 어려움 도전 단계 2·3 (v0.89). RESULT 줄 끝에 tier=N
#   --kinglook=N  왕 겉모습 N번으로 (v0.90, KING_LOOKS). --gallery --kinglooks는 겉모습 전부를 한 줄로 늘어놓는다
#   --end=win:3   3초 뒤 이긴 것으로 판을 끝낸다 (lose면 진 것으로). 결과 화면을 --shot으로 찍을 때
#   --art=skeleton 아트 테스트: 쫄몹만 KayKit 해골로 (art_test/art_swap.gd, git에 없음. 인수인계.md)
#   --perf        판이 끝날 때 PERF 한 줄: 프레임당 게임 코드 시간(script_ms)·최대(script_max)·엔진까지 합친 프레임 시간(frame_ms)
#                 (시간은 --headless --fixed-fps 60에서만 믿을 만하다. 버전끼리 비교는 sh tools/perf_check.sh),
#                 최대 적·코인 수, 그리기 명령 수(peak_draws, 창을 띄워야 나온다), 노드 수
# 10개를 한 번에 돌리려면 tools/run_all.sh (Git Bash에서: sh tools/run_all.sh)
# --fixed-fps 60 은 Godot 자체 옵션으로, 실제 시간과 상관없이 1/60초씩 진행시켜 빨리 돌게 한다.
static var test_parsed := false
static var test_mode := false
static var test_bot := false
static var test_quit := false
## 셰이더 묶음 (v0.79): 같은 코드의 셰이더는 하나만 만들어 계속 쓴다. 판·홈을 다시 읽어도(static) 남아서
## 그래픽 카드가 셰이더를 다시 번역(컴파일)하지 않는다. 전에는 탑 종류·단계마다 새로 만들어 탑이 처음 보일 때 끊겼다
static var shader_cache := {}
static var finish_mats := {}   # v0.85: 원래 재질 -> 공통 마감 재질 (_finish_model). 판을 다시 읽어도 같은 재질이라 셰이더를 다시 번역하지 않는다
static var mat_keep := {}   # 재질 종류(셰이더를 가르는 설정) -> 재질 하나. 장면을 다시 읽어도 붙잡아 둔다 (v0.80: 놓으면 셰이더를 다시 번역해 월드 전환이 3~6초 걸렸다)
const WARM_SCALE := 0.02   # 미리 그리기(_warm_up): 카메라 앞 WARM_DIST m에 이 크기로 (거의 안 보인다)
const WARM_DIST := 4.0
const WARM_PER_FRAME := 1      # 홈 화면·로딩 화면에서 한 프레임에 미리 그릴 개수 (v0.81). 새 셰이더 하나 번역이 0.3~1초라 하나씩
const WARM_KEEP_EVERY := 4     # 이만큼 프레임마다 재질을 붙잡아 둔다 (홈에서 도중에 시작을 눌러도 번역한 것이 남게)
const WARM_LOADING_PER_FRAME := 4   # 로딩 화면에서는 한 프레임에 이만큼 (4·12·40을 재 봤는데 전체 시간은 17~18초로 거의 같아 막대가 자주 움직이는 4)
static var warm_done := false  # 모든 탑·보스·묶음을 한 번씩 그려 셰이더 번역을 마쳤다 (v0.81). 게임을 켤 때마다 처음부터
var mat_checked := {}          # _keep_materials가 이미 본 재질 (같은 재질의 설정을 다시 읽지 않게)
var loading_layer: CanvasLayer = null   # 로딩 화면 (v0.81)
var loading_fill: ColorRect
const LOADING_BAR_SIZE := Vector2(440, 40)
static var test_perk := ""             # --perk= : 봇이 늘 받는 끝없음 카드 (_force_perk)
var test_branch := 0       # --branch=N: 봇이 고를 강화 갈래 (v0.76 시험)
static var test_gems := -1        # --gems=N: 판이 끝날 때 갖고 있던 보석, -1이면 안 씀 (v0.13.7 시험)
const UPGRADE_TIP_GEMS := 80     # 강화를 한 번도 안 산 사람에게 이만큼 모이면 한 번 알려 준다 (UPGRADE_HINT 첫 항목 "베기" 1단계 값)
static var test_upgrades := 0
static var test_upg_overrides := {}   # --upg=키:N 으로 강화 하나만 따로 정한다 (--upgrades보다 우선)
static var test_rule_overrides := {}  # --rule=hp:2.0 처럼 어려움 판 조건 하나를 바꿔서 돌려볼 때 (값 - 는 빼기)
static var test_overrides := {}   # --set=hp_ramp:10 처럼 스테이지 숫자 하나를 바꿔서 돌려볼 때
static var test_seed := -1        # --seed=N: 난수 씨앗을 고정한다. --fixed-fps와 같이 쓰면 같은 판이 그대로 다시 나온다
static var test_perf := false     # --perf: 판이 끝날 때 프레임 시간·그리기 횟수·최대 적 수를 PERF 한 줄로 찍는다
static var test_safe_top := -1.0   # --safetop=N: 카메라 구멍(노치) 높이를 흉내 낸다 (v0.98, 화면 확인용)
static var test_give_up_at := -1.0   # --giveupat=초: 이 시각에 포기 (v0.13.0). --shot=이 있으면 포기 확인 창을 띄워 찍고 끝낸다
static var test_shot_at := -1.0   # --shotat=초: 판 시간(elapsed)이 이만큼 되면 화면을 찍고 끝낸다 (--shot= 경로와 같이, v0.83 색 맞추기. --fixed-fps 60이면 같은 장면)
static var test_shot_path := ""
static var test_end_at := 0.0      # --end=win:3 / --end=lose:3 : 3초 뒤 이기거나 진 것으로 판을 끝낸다 (결과 화면 찍기용)
static var test_end_won := false
static var test_art := ""           # --art=skeleton : 쫄몹 아트 테스트 (art_test/art_swap.gd, git에 안 올림)
var art_swap = null

const SAVE_PATH := "user://save.cfg"
const FPS_NORMAL := 60      # 1초에 그리는 횟수 상한. 120Hz 폰도 60번까지만 그린다 (발열·배터리, v0.34)
const FPS_POWER_SAVE := 30  # 절전을 켰을 때
const PLOT_HINT_SCALE := 1.12   # 탑 수 제한 판에서 여러 길에 닿는 칸이 커졌다 작아지는 크기 (v0.98)
const POWER_SAVE_3D_SCALE := 0.75   # 절전을 켰을 때 3D 화면 해상도 비율 (v0.98, 저사양 폰용)
# 저장 형식 번호. 저장 파일의 [meta] save_version에 적힌다 (v0.26까지의 파일에는 없다 = 0).
# 형식을 바꿀 때 이 번호를 올리고, _load_progress에서 "읽은 번호 < 새 번호"일 때 옮기는 코드를 넣는다.
const SAVE_VERSION := 5   # v0.11.0: [stats] 업적용 누적 값·[achieve] 받은 업적 (옛 파일에는 없다 = 0·안 받음. 깬 판·별 같은 업적은 저장에서 바로 세므로 옮길 것 없음). v0.89: [hard_t2]·[hard_t3] 어려움 2·3단계 별 추가 ([hard]는 그대로 1단계 별이라 옮길 것 없음). v0.28: [settings] sound 추가 (없으면 켜짐). v0.31: [hard] 어려움 판 별 추가 (없으면 0 = 안 깸이라 옮길 것 없음). v0.34: [settings] power_save (없으면 꺼짐, 옮길 것 없음). v0.44: [settings] music_volume·sfx_volume (없으면 1, 옮길 것 없음)

# ───────────── 스테이지와 무관한 밸런스 숫자 ─────────────
const KING_SPEED := 9.0            # 왕 이동 속도 (m/s)
const KING_RANGE := 2.3            # 왕이 휘두르는 범위(반지름)
const KING_SLASH_TIME := 0.18      # 베는 섬광이 보이는 시간(초)
const KING_SLASH_Y := 0.9          # 베는 섬광 높이(m, 허리쯤)
const KING_SLASH_COLOR := Color(1.0, 0.80, 0.30, 0.9)
const KING_ATTACK_INTERVAL := 0.35 # 휘두르는 간격(초)
const KING_MAX_HITS := 3           # 한 번에 맞히는 쫄몹 수 (보스는 별개로 항상 맞는다). 영구 강화로 늘어난다
const KING_ARROW_FLY := 0.22      # v0.28.0 궁수왕 화살이 날아가는 시간(초)
const KING_ARROW_BLAST := 1.0    # 화살이 닿은 자리에서 맞는 반지름
const KING_ARROW_HITS := 2        # 화살 한 발이 한 방에 잡는 쫄몹 수
# 왕 공격력 = 지금 나오는 쫄몹 체력 (항상 한 방)

const ENEMY_SPEED := 2.4
# 한 줄에 서는 자리: x = 길 중심에서 좌우 거리, y = 앞뒤(음수 = 뒤).
# v0.63에 지그재그 2열 [(-0.4,0),(0.4,-0.55),(-0.1,-1.1)]을 해 봤더니 범위 공격이 더 맞아 봇 5-5 회관 40→124로 크게 쉬워져서,
# 월드 4~5 밸런스를 맞출 때(다른 사람 결과를 받은 뒤)까지 원래 가로 3명을 유지한다
const ROW_SLOTS := [Vector2(-0.75, 0.0), Vector2(0.0, 0.0), Vector2(0.75, 0.0)]
const PATH_WIDTH := 2.2            # 흙길 그림 폭(m, v0.63까지 3.0). 보기만, 판정 없음
const MAX_ENEMIES := 500
const SLOW_FACTOR := 0.45          # 얼음에 맞은 적의 속도 배수
const SLOW_SECONDS := 2.5
const HEAL_EVERY := 2.0           # 치료사가 주변 적을 치료하는 간격(초)
const HEAL_RADIUS := 3.0          # 치료 범위

const BOSS_HP_PER_LEVEL := 40      # 보스 체력 = 이 값 x 그 시점의 쫄몹 체력
const BOSS_SPEED := 1.4
const BOSS_HALL_DAMAGE := 25
const BOSS_COINS := 30

const PLOT_MAX_FROM_PATH := 4.6   # 탑 칸은 길 중심에서 이 거리 안에 둔다 (v0.45, 배치 검사가 본다. 멀면 탑이 길 끝만 겨우 닿는다)
const KING_START_CLEAR := 3.0     # 왕 시작 자리는 모든 칸(탑·별·공속·집)에서 이만큼 떨어진다 (배치 검사가 본다)
const KING_START_OFFSET := Vector3(-4, 0, 3.5)   # 왕 시작 자리 = 길 끝에서 이만큼, 회관 왼쪽 옆 (v0.57, 모든 판 같은 자리. 회관 바로 앞은 지붕에 가리고 1-1~1-4 첫 탑 칸과 겹친다)
const COIN_PULL_SPEED := 10.0      # 끌려오는 코인의 처음 빠르기(m/s). 왕이 더 빠르면 왕 속도 x1.6 (v0.94)
const COIN_PULL_RANGE := 1.6       # 이 안에 들어온 코인만 왕에게 끌려온다 (직접 걸어가서 먹는다). 강화 전 값, 실제로는 coin_pull_range
const COIN_PICKUP_RANGE := 0.8
const MAX_COINS_ON_GROUND := 500   # 넘치면 가장 오래된 코인의 값을 옆 코인에 더한다 (_absorb_oldest_coins)

# 보스가 떨구는 아이템 (셋 중 하나가 랜덤으로 나온다. v0.95 자석 추가)
const PICKUP_RANGE := 1.3          # 아이템을 줍는 거리
const HOURGLASS_SECONDS := 3.5     # 모래시계: 화면의 모든 적이 멈춰 있는 시간
const TORCH_SECONDS := 9.0         # 횃불: 왕 주변에 불 오라가 도는 시간
const TORCH_RADIUS := 3.2          # 불 오라 반지름
const TORCH_TICK := 0.4            # 불 오라 피해 간격. 피해 = 지금 쫄몹 체력 (쫄몹은 한 방)
const MAGNET_SECONDS := 4.0        # 자석: 이 시간 동안 맵의 모든 코인이 왕에게 끌려온다 (v0.95)
const PICKUP_FLOAT := 2.2          # 아이템이 떠 있는 높이(m). 바닥에 두면 탑·나무에 가려서 공중에 띄운다 (v0.95, 준기님)

# 회관 위험 알림 (v0.95, 준기님: 반대 길에서 오는 적을 놓쳐 회관이 많이 깎였다)
const HALL_DANGER_TIME := 5.0      # 적이 회관에 닿기까지 이 시간(초) 안이고 화면 밖이면 빨간 화살표로 가리킨다 (v0.15.1, 그 전엔 12m라 빠른 적은 2초 전에야 떴다)
const HALL_DANGER_LEAD := 3.0      # 왕이 멀리 있으면 더 일찍: 왕이 회관까지 뛰어가는 시간 + 이만큼(초) (단비님: 쫓아가면 이미 늦다)
const HALL_DANGER_COLOR := Color(1.0, 0.15, 0.15)
const HALL_ALARM_GAP := 1.0        # 회관 맞는 경보음 최소 간격(초)

# 기사 (보석 강화로 늘어난다. 왕을 따라다니며 근처 적을 친다)
const KNIGHT_INTERVAL := 1.1       # 기사 한 명의 공격 간격. 피해 = 지금 쫄몹 체력, 한 번에 한 마리
const KNIGHT_LEASH := 4.5          # 왕에게서 이 거리 안의 적만 쫓는다
const KNIGHT_HIT_RANGE := 1.3
const KNIGHT_SPEED_MULT := 1.15    # 왕보다 조금 빨라야 뒤처지지 않는다
# 기사가 쉴 때 서는 자리 (v0.68, research-ad-art 모양 4-2): 왕 뒤 작은 삼각 대형. (옆, 뒤) m, 왕이 보는 방향 기준.
# 왕의 앞·옆을 가리지 않고 "왕 + 호위대" 한 덩어리로 보이게. 기사가 더 많으면 뒷줄을 반복한다
const KNIGHT_SLOTS := [Vector2(-0.9, 1.3), Vector2(0.9, 1.3), Vector2(0.0, 2.1), Vector2(-1.8, 2.1), Vector2(1.8, 2.1)]

const BRANCH_PLOT_RINGS := [3.4, 4.4, 5.4]   # v0.76 시험: 강화 갈래 칸은 탑에서 이만큼 떨어진 둘레에서 빈 자리를 찾는다 (가까운 것부터)
const BRANCH_PLOT_GAP := 3.2        # 갈래 칸끼리·다른 칸과 이만큼 떨어뜨린다 (배치 검사의 칸 겹침 기준과 같게)
const BRANCH_PLOT_LANE_CLEAR := 2.4 # 길 중심에서 이만큼은 떨어뜨린다 (길 위에 칸이 깔리지 않게)
const BRANCH_PLOT_HALL_CLEAR := 7.5 # 회관 가운데에서 이만큼 (회관 모형·울타리에 칸이 묻히지 않게)
const BRANCH_PLOT_OFFSET := Vector3(1.8, 0, 2.3)   # 빈 자리를 못 찾았을 때: 탑 앞(카메라 쪽) 양옆
const PLOT_PAY_RATE := 30.0        # 칸에 처음 올라섰을 때 초당 빠져나가는 코인 수
const PLOT_PAY_ACCEL := 3.0        # 서 있는 1초마다 속도가 300%씩 더해진다
const PLOT_PAY_DELAY := 0.3         # 칸에 이만큼 머물러야 결제가 시작된다 (지나가다 코인이 새지 않게)
const MINIMAP_SIZE := Vector2(150, 200)   # 작은 지도의 가장 큰 크기(px). 맵 모양에 맞춰 한쪽이 줄어든다 (v0.15.0, 단비님)
const MINIMAP_GAP := 0.15           # 이 초마다 다시 그린다
const PLOT_REARM_DELAY := 1.0       # 방금 산 자리에 새로 생긴 칸(강화·전체 칸): 안 나가고 이만큼 더 서 있으면 이어서 결제한다 (v0.13.6, 단비님). 바로 떠나면 코인이 안 나간다
const PLOT_REARM_KINDS := ["upgrade", "star", "rate", "gold"]   # 갈래(고르는 칸)와 증원(한 번에 하나씩 부르는 칸)은 나갔다 와야 한다
const TUT_TOWERS := 3               # 첫 판 안내: 탑을 이만큼 지을 때까지 "더 지으세요"를 보여 준다 (v0.13.8)
const TOWER_MAX_LEVEL := 3         # 강화 가격: 2단계 = 원가x2, 3단계 = 원가x4
const NEWS_MAX_VERSIONS := 3    # v0.30.0 새 소식 창에 보이는 최근 버전 수 (더 오래된 건 "그 전 업데이트 N개"로)
const GOLD_TOWER_BASE := 1000     # v0.29.0 금탑(후반 코인 쓸 곳, 디자이너 설계): 3단계 탑 위 칸. 값 = 1000 + 원가 x 20
const GOLD_TOWER_PER := 20
const GOLD_TOWER_MULT := 1.5     # 금탑 공격력 배수. 판에서 코인 DRAGON.open개를 모으면 열린다 (드래곤과 같은 때)
const TOWER_STONE := [Color(0.96, 0.90, 0.82), Color(1.0, 1.0, 1.0), Color(1.0, 0.92, 0.66)]   # 탑의 돌("stone*" 재질) 색에 곱하는 단계별 색 (나무빛, 돌, 금빛)
const TOWER_BLOCK_SCALE := 1.75    # v0.88 블록 탑 모형(폭 약 1.25m) 배수
const TOWER_LEVEL_WIDEN := 0.12    # 단계마다 탑 전체가 이만큼 넓어진다 (v0.62까지 0.06 + 층 추가)
const TOWER_LIFT_PART := 0.5       # 강화할 때 탑 높이의 이만큼이 땅 밑에서 다시 밀려 올라온다
const TOWER_RISE_SECONDS := 0.55   # 탑을 지을 때 땅에서 솟아오르는 시간 (v0.41, 보기만. 탑은 바로 쏜다)
const TOWER_LIFT_SECONDS := 0.35   # 강화할 때 새 층이 아래에서 밀려 올라오는 시간
const TOWER_DUST := Color(0.78, 0.68, 0.52, 0.75)   # 지을 때 밑동에서 이는 흙먼지 색
# v0.88 블록 모형 (art/block/, tools/blockart/models.py로 Blender에서 만든 것). 캐릭터는 부위 노드(hips·head·arm_l·arm_r·leg_l·leg_r)를
# 코드가 돌려 움직인다(_block_character). 재질 이름이 색 이름이고, "tint"·"tint_dk" 재질은 종류 색으로 바꿔 칠한다
const ART_KING := "res://art/block/king.glb"
const ART_KNIGHT := "res://art/block/knight.glb"
const ART_BOSS := "res://art/block/boss.glb"
const KING_ART_SCALE := 1.55       # 블록 왕 크기 (모형 키 약 1.36m → 약 2.1m)
const KNIGHT_ART_SCALE := 1.05
const BOSS_ART_SCALE := 0.75       # 보스 노드 크기(3~5.5배)에 곱해진다 (모형 키 약 1.5m)
const ENEMY_ART_SCALE := 1.3       # v0.69: 쫄몹 모형만 이만큼 크게 그린다 (판정·자리는 그대로)
const ENEMY_MODEL := "res://art/block/minion.glb"     # 작은 적의 몸 (발 = 원점). 거인(big)도 같은 몸을 크게
const SOLDIER_MODEL := "res://art/block/soldier.glb"  # 병영 병사
const PAWN_MODEL_SCALE := 0.62     # 블록 졸병·병사 모형(키 약 0.8m) 배수. 머리가 커서 예전 졸병 키보다 조금 작게 (왕 머리의 절반쯤)
const PAWN_FOOT_Y := -0.35         # 졸병 노드의 발 높이 (노드 중심 = 땅에서 0.35 위)
const ENEMY_TINT_DK := 0.7         # 적 투구 챙·허리띠 = 종류 색 x 이 값
# v0.90 왕 겉모습 (어려움 3단계 보상, 2026-12-11 준기님 결정): 월드 하나의 어려움 3단계 다섯 판을 다 깨면 하나씩 열린다.
# 홈 화면 "왕" 버튼에서 고른다. 보기만 바뀌고 판정·밸런스는 그대로. world = 여는 월드(0부터, -1 = 처음부터 있음)
# crown은 KING_CROWNS의 키. 새 겉모습은 여기에 한 줄 더하면 된다 (_apply_king_look이 블록 왕에 칠한다)
# v0.90 Test: 블록 왕(v0.88)에 맞춤. 기본은 모형 그대로의 보라 망토 (옷이 파래서 푸른 망토는 묻힌다)
const KING_LOOKS := [
	{"name": "보라 망토", "cape": Color(0.50, 0.25, 0.70), "crown": "gold", "world": -1},   # 기본 = 블록 왕 그대로
	{"name": "붉은 망토", "cape": Color(0.80, 0.12, 0.12), "crown": "gold", "world": 0},
	{"name": "숲빛 망토", "cape": Color(0.13, 0.55, 0.22), "crown": "gold", "world": 1},
	{"name": "금빛 망토 + 은관", "cape": Color(0.95, 0.70, 0.16), "crown": "silver", "world": 2},
	{"name": "얼음 망토", "cape": Color(0.40, 0.86, 0.95), "crown": "gold", "world": 3},
	{"name": "검은 망토 + 큰 금관", "cape": Color(0.09, 0.09, 0.11), "crown": "big_gold", "world": 4, "tier": 1},
	# v0.23.0: 보석으로만 사는 겉모습 (world -2). 위의 월드 겉모습도 gems만큼 내면 바로 살 수 있다 (단비님: 보석 쓸 곳이 없다)
	{"name": "분홍 망토", "cape": Color(0.95, 0.45, 0.68), "crown": "gold", "world": -2},
	{"name": "흰 망토 + 은관", "cape": Color(0.93, 0.93, 0.90), "crown": "silver", "world": -2},
	{"name": "하늘 망토 + 큰 금관", "cape": Color(0.30, 0.55, 0.95), "crown": "big_gold", "world": -2, "tier": 1},
	{"name": "보랏빛 망토 + 은관", "cape": Color(0.36, 0.20, 0.55), "crown": "silver", "world": 5},   # v0.24.0 월드 6
	{"name": "우왕", "cape": Color(0.12, 0.11, 0.12), "crown": "gold", "world": -2, "cow": true, "tier": 3, "fx": "cow"},   # v0.28.0 준기님 유머: 소 왕 (흰 몸·검은 얼룩·뿔·코). _apply_cow
	{"name": "눈이왕", "cape": Color(0.85, 0.15, 0.15), "crown": "silver", "world": -2, "snow": true, "tier": 2},   # v0.28.3 준기님 이름: 눈사람 왕 (흰 몸·당근 코·석탄 단추·빨간 목도리). _apply_snow
]
const KING_LOOK_GEMS := 800        # v0.23.0: 월드 겉모습을 보석으로 사는 값 (어려움 3단계로 열면 공짜)
# v0.28.1 겉모습 등급 (준기님: 오버워치 스킨 등급처럼). 0 일반 = 색만 바꿈, 1 희귀 = 부착물·무늬, 2 전설 = 캐릭터가 바뀜, 3 신화 = 전설 + 효과(소리·그림)
# 표에 tier가 없으면 일반. 보석 값은 등급으로 정한다 (월드 겉모습도 어려움 3단계로 열면 공짜)
const LOOK_TIERS := [
	{"name": "일반", "color": Color(0.55, 0.58, 0.62)},
	{"name": "희귀", "color": Color(0.22, 0.52, 0.95)},
	{"name": "전설", "color": Color(0.62, 0.30, 0.90)},
	{"name": "신화", "color": Color(0.98, 0.52, 0.10)},
]
const KING_LOOK_TIER_GEMS := [800, 1500, 2500, 4000]
const KNIGHT_LOOK_TIER_GEMS := [600, 1000, 1800, 3000]
const KING_LOOK_SHOP_GEMS := 1200  # 보석으로만 사는 겉모습(world -2) 값
const COW_RECOLOR := {"skin": Color(0.97, 0.95, 0.92), "wood": Color(0.12, 0.11, 0.12), "blue": Color(0.97, 0.95, 0.92), "navy": Color(0.12, 0.11, 0.12)}   # v0.28.0 우왕: 살·머리털·옷·바지
const SNOW_RECOLOR := {"skin": Color(0.96, 0.98, 1.0), "wood": Color(0.96, 0.98, 1.0), "blue": Color(0.93, 0.96, 1.0), "navy": Color(0.9, 0.94, 1.0)}   # v0.28.3 눈이왕: 살·머리·옷·바지 = 눈 (white는 눈 반짝이에도 쓰여 안 칠한다)
const KING_CROWNS := {   # 관: color = 머리의 금관 재질을 칠할 색(null이면 모형 그대로), spikes = 꼭대기에 더 세우는 높은 블록 뾰족 수
	"gold": {"color": null, "spikes": 0},
	"silver": {"color": Color(0.82, 0.86, 0.94), "spikes": 0},
	"big_gold": {"color": Color(1.0, 0.80, 0.12), "spikes": 5},
}
# v0.28.0 기사 겉모습: 모형의 blue(옷)·silver(갑옷) 재질을 칠한다. 보석으로 산다 (단비님 "쫄따구 스킨")
const KNIGHT_LOOKS := [
	{"name": "파란 기사", "cloth": Color(0.2, 0.42, 0.88), "armor": Color(0.82, 0.84, 0.9)},
	{"name": "붉은 기사", "cloth": Color(0.82, 0.16, 0.14), "armor": Color(0.82, 0.84, 0.9)},
	{"name": "숲 기사", "cloth": Color(0.16, 0.56, 0.24), "armor": Color(0.74, 0.70, 0.55)},
	{"name": "금빛 기사", "cloth": Color(0.97, 0.96, 0.92), "armor": Color(1.0, 0.78, 0.22)},
	{"name": "검은 기사", "cloth": Color(0.40, 0.18, 0.55), "armor": Color(0.20, 0.20, 0.24)},
	{"name": "요정 기사", "cloth": Color(0.45, 0.92, 0.78), "armor": Color(1.0, 0.72, 0.86)},
]
const KING_CAPE_MAT := "purple"                 # 블록 왕 모형에서 망토 재질 이름 (tools/blockart/models.py king)
const KING_CROWN_MATS := ["gold", "gold_dk"]    # 머리(head)에 붙은 이 재질 = 관
const KING_CROWN_SPIKE_H := 0.26                # 큰 관 뾰족 높이 (모형 단위, 가운데가 가장 높다)
const STAR_COST := 300             # "모든 탑 공격력 +1" 첫 가격. 다음 값 = 지금 값 x BONUS_COST_MULT + BONUS_COST_ADD (v0.11까지는 2배)
const RATE_COST := 300             # "모든 탑 공격속도" 첫 가격. 오르는 법은 전체+1 칸과 같다. 칸은 회관을 사이에 두고 전체+1 칸 반대편
const BONUS_COST_MULT := 1.0       # v0.12.0 전체+1·공속 칸 값 오르는 법 (준기님·혜정님: 후반에 코인이 1만 넘게 남는다). 2배씩이면 300·600·1200·2400…이라 몇 번 못 산다
const BONUS_COST_ADD := 300        #   지금: 300·600·900·1200… (1만6천이면 열 번 가까이)
const BOT_RAIN_CROWD := 8          # 봇: 회관 둘레 적이 이보다 많으면 화살비를 부른다 (v0.12.0)
const BOT_RAIN_REACH := 12.0      # 봇: 그 둘레(m)
const RATE_STEP := 0.10            # 한 번 살 때마다 탑·병사 공격 횟수 +10% (간격 = 원래 간격 / (1 + 0.1 x 산 횟수))
const HOUSE_COSTS := [150, 250, 400]   # 울타리 안 집: 한 채씩 차례로 열린다 (최대 3채)
const PLAY_LOG_PATH := "user://playlog.txt"   # 판 기록 (v0.96, 폰 안에만. 설정에서 복사)
const PLAY_LOG_MAX := 400                    # 이보다 많으면 오래된 줄부터 지운다
# v0.97 판 기록 구글 시트 전송: 구글 시트에 붙인 Apps Script 웹 앱 주소(…/exec). 비어 있으면 보내지 않는다 (받는 쪽 코드: tools/sheet_log.gs)
const LOG_URL := "https://script.google.com/macros/s/AKfycbxc3nupZUmmDs5YVLunJwN41rZ5QBvjxKvfluNgwR2un2M4_EpbD9-u5g8iJw73MWUw/exec"   # 2026-12-14 준기님 배포 (amesroom 쪽 시트, 버전 1)
const STORE_URL := "market://details?id=com.amesroom.coincastle"
const UPDATE_FLAG_PATH := "user://update_check.flag"   # 새 버전 확인 중에 게임이 꺼졌으면 남는다 → 그 버전에서는 다시 묻지 않는다
const PRIVACY_URL := "https://flash-fight-130.notion.site/Coin-Castle-Privacy-Policy-434dd3eea54b81498685f9677b29c0b9"   # v0.13.4: 설정 화면 "개인정보처리방침". 플레이 스토어가 앱 안에도 링크를 두라고 한다
const LOG_QUEUE_PATH := "user://log_queue.json"   # 아직 못 보낸 판 기록 (인터넷이 없을 때 쌓아 둔다)
const LOG_QUEUE_MAX := 300
const NICK_MAX := 12                               # 닉네임 최대 글자 수
const LOSE_COIN_TIP := 1500             # 지고 끝났을 때 코인이 이만큼 넘게 남았으면 "탑을 더 지으라"는 한 줄을 붙인다 (v0.92)
const HUD_RULES_BG := Color(0.62, 0.22, 0.10, 0.88)   # 어려움 조건 알약 바탕 (주황 갈색)
const HOUSE_GEM_BONUS := 0.15          # 집 한 채마다 판 끝 보석 +15% (이기든 지든)
const ENDLESS_BOSS_GAP := 35.0         # 끝없는 판: 적힌 보스가 다 나온 뒤에는 이 간격으로 길을 돌아가며 보스가 나온다
const ENDLESS_GEM_KNEE := 1.5          # 끝없는 판 보석: 진 판과 같은 식(버틴 시간 / 스테이지 시간). 이 비율까지는 그대로, 넘은 만큼은 ENDLESS_GEM_SLOPE배로 천천히 는다 (v0.13.2, 전엔 여기서 멈췄다)
const ENDLESS_GEM_SLOPE := 0.5         # 꺾인 뒤 느는 속도. 상한은 없다
const ENDLESS_RAMP := 15.0             # 끝없는 판: 스테이지 시간을 넘긴 뒤 적 체력이 (넘긴 초 / 이 값)의 제곱만큼 더 오른다
const ENDLESS_RAMP_LATE := 52.0        # 끝없는 판 후반 (v0.22.0): (넘긴 초 / 이 값)의 네제곱이 위 제곱보다 커지면(넘긴 지 209초쯤) 그쪽을 쓴다. 강화를 다 한 사람도 10분쯤에는 밀리게

const FIRE_SECONDS := 2.5          # 불바닥이 남는 시간
const FIRE_TICK := 0.5             # 불바닥이 피해를 주는 간격

const SOLDIERS_PER_LEVEL := 3
const SOLDIER_SPEED := 6.0
const SOLDIER_INTERVAL := 0.5      # 병사 한 명의 공격 간격
const SOLDIER_HIT_RANGE := 1.5

const FENCE_MAX_DIST := 14.0       # 이 거리 안의 가장 가까운 탑과 울타리로 이어진다
const HALL_FENCE_CORNERS := [Vector3(-4.4, 0, 1.2), Vector3(-4.4, 0, 5.5), Vector3(4.4, 0, 5.5), Vector3(4.4, 0, 1.2)]   # 회관 울타리 ㄷ자 모서리 (길 끝 기준, 앞은 열림)
const HALL_POST_GAP := 4.0         # 판 시작 말뚝 간격(m, 모서리 사이를 이 길이 이하로 나눈다)
const HALL_POST_SIZE := Vector2(0.28, 1.4)   # 말뚝 굵기·높이(m)

const JOY_RADIUS := 80.0           # 조이스틱 반지름(화면 픽셀)
const HALL_BAR_LEN := 6.0          # 회관 뒤(적이 오는 반대편) 바닥에 깔린 체력바 길이(월드 단위)
const HALL_BAR_BACK := 6.6         # 회관 문 쪽 끝에서 체력바까지 거리(+z, 화면 아래쪽)
const ARROW_EDGE := 56.0           # 아이템 화살표가 화면 가장자리에서 떨어진 거리(픽셀)

# ───────────── 한꺼번에 그리기용 ─────────────
# 코인 모양 (v0.59: 광고처럼 주황빛 금색에 두툼하게. 전엔 노란 0.3m·두께 0.09라 노란 점으로 보였다)
const COIN_GOLD := Color(0.95, 0.64, 0.14)   # v0.84: 노랑 안 (화면 #EBCE32, 준기님). v0.83 금색 안은 (0.90, 0.44, 0.12) → 화면 #E59F29 (광고 #D6902D 쪽)
const COIN_RADIUS := 0.34        # v0.64: 0.4→0.34 (후반에 코인이 화면을 덮었다)
const COIN_THICK := 0.13
const PILE_CELL := 0.8             # 코인 무더기: 바닥을 이 크기 칸으로 나눠 같은 칸의 코인을 위로 쌓는다
const PILE_MAX := 30               # 한 무더기에 쌓이는 높이 한도(개). 넘는 코인은 맨 위에 겹쳐 그린다
# 큰 코인 (v0.57): 한 무더기 칸에 같은 코인이 COIN_MERGE_COUNT개 모이면 한 단계 큰 코인 하나로 합친다.
# 땅에 코인이 너무 많아지면(최대 MAX_COINS_ON_GROUND) 오래된 것이 사라지던 것을 줄이고, 그리는 개수도 줄인다.
# value = 주웠을 때 코인 수, color = 색(sRGB), size = 크기 배율. 0번은 보통 코인이다
const COIN_MERGE_COUNT := 10
const COIN_MERGE_CELL := 2.4       # 합칠 코인을 세는 바닥 칸 크기(m). 무더기 칸(PILE_CELL) 3x3
const COIN_TIERS := [
	{"value": 1, "color": COIN_GOLD, "size": 1.0},
	{"value": 10, "color": Color(0.15, 0.80, 0.85), "size": 1.3},
	{"value": 100, "color": Color(0.95, 0.35, 1.0), "size": 1.6},
]
const COIN_MERGE_AGE := 0.6        # 떨어진 지 이만큼 지난 코인만 합친다 (떨어지자마자 사라지면 어색하다)
const COIN_MERGE_EVERY := 0.25    # 합칠 코인을 이 간격(초)마다 찾는다
const MERGE_FX_TIME := 0.35        # 합쳐지는 코인이 큰 코인 자리로 날아가는 시간 (v0.18.0, 단비님: 코인이 시간이 지나면 사라지는 줄 알았다)
const MERGE_FX_MAX := 120          # 한꺼번에 날아가는 개수 한도
const GAIN_POP_EVERY := 0.25       # 큰 코인을 주우면 이 간격으로 모아 왕 위에 "+10"을 띄운다
const COIN_ABSORB_RANGE := 8.0     # 코인이 꽉 차서 합칠 때 날아가는 모습을 보여 줄 거리(m). 더 멀면 값만 옮긴다
# 울타리 등급: 양쪽 탑의 단계 중 낮은 쪽을 따른다 (1단계 나무 말뚝, 2단계 돌벽, 3단계 금빛 성벽).
# model = KayKit 조각(art/kaykit/village/), thick·height = 두께·높이(m), tint = 모형 색에 곱하는 색, post = 회관 울타리 모서리 기둥 색
# v0.66: Kenney 조각으로 바꿈 (research-kenney-swap.md). "/"가 든 이름은 res://art/ 아래 파일 경로, 아니면 KayKit 마을 모형
const FENCE_STYLES := [   # v0.88: 블록 조각 (art/block/, 길이 1m 조각을 이어 붙인다)
	{"model": "block/fence_wood.glb", "thick": 0.16, "height": 1.1, "tint": Color(1, 1, 1), "post": Color(0.45, 0.30, 0.18)},
	{"model": "block/wall_half.glb", "thick": 0.6, "height": 1.2, "tint": Color(1, 1, 1), "post": Color(0.62, 0.63, 0.68)},
	{"model": "block/wall_gold.glb", "thick": 0.7, "height": 1.7, "tint": Color(1, 1, 1), "post": Color(0.90, 0.68, 0.20)},
]
const HOUSE_MODELS := ["block/house_1.glb", "block/house_2.glb", "block/house_3.glb"]   # 집 1·2·3채째 모형 (v0.88 블록)
# 조각을 모아 만드는 모형 (v0.66): 이름 -> [[파일, 자리, y축 회전(도)], ...]. v0.88 블록 모형으로 바꾸며 지금은 비어 있다
const KIT_MODELS := {}
const HALL_MODEL := "block/hall.glb"
# 맵 장식 [KayKit 모형, 높이(m)]: 나무 3종, 작은 나무 무리(예전 덤불 자리), 바위. 놓이는 비율은 _scatter_decor
const DECOR_MODELS := [   # v0.88: 블록 나무 3종, 덤불(작은 나무 무리 자리), 바위
	["block/tree_round.glb", 2.6], ["block/tree_tall.glb", 3.2], ["block/pine.glb", 2.8], ["block/bush.glb", 1.3], ["block/rock.glb", 0.8],
]
# 땅에 흩뿌리는 작은 장식 (v0.88, 준기님 "휑하다"): [모형, 높이(m), 개수]. 길·칸·회관 둘레는 비운다 (_scatter_ground_bits)
const GROUND_BITS := [["block/grass_tuft.glb", 0.45, 260], ["block/flowers.glb", 0.45, 90], ["block/mushroom.glb", 0.32, 30]]
const GROUND_BITS_CLEAR := 1.6     # 길 가장자리에서 이만큼(m) 더 떨어져야 풀을 둔다
const GROUND_CHECKER := 2.0        # 풀밭 바둑판 칸 크기(m). 블록 느낌
const GROUND_CHECKER_DIM := 0.94   # 바둑판 어두운 칸 = 풀 색 x 이 값
const PATH_CURB := "block/curb.glb"   # v0.89 (준기님 "디딤돌 대신 연석"): 흙길 양옆 가장자리 돌
const PATH_CURB_GAP := 0.56        # 연석 하나 길이(m)
const LANE_ARROW_GAP := 1.6        # 적 길 안내 화살표 간격(m)
const LANE_ARROW_SPEED := 24.0     # 화살표 불빛이 길을 따라 달려가는 빠르기(m/s)
const LANE_ARROW_TRAIL := 9.0      # 불빛 꼬리 길이(m)
const LANE_ARROW_PASSES := 2       # 길을 몇 번 훑고 사라지나
const LANE_ARROW_COLOR := Color(1.0, 0.42, 0.18)
const LANE_WARN_LEAD := 5.0        # 새 길이 열리기 몇 초 전부터 화면 화살표로 입구를 가리키나
const LANE_WARN_AFTER := 4.0       # 열린 뒤 몇 초 더 가리키나
const LANE_WARN_COLOR := Color(1.0, 0.25, 0.2)
# Kenney Nature 재질 색 바꾸기 (v0.66): 원래 잎이 민트색(#70e6d6)·바위가 살구색이라 우리 풀밭(#44A670)과 따로 논다.
# 재질 이름 -> 색(sRGB). 없는 재질은 원래 색. 여기에 월드 색(WORLD_THEMES decor)이 다시 곱해진다
const DECOR_RECOLOR := {
	"leafsGreen": Color(0.45, 0.60, 0.55), "woodBark": Color(0.55, 0.40, 0.28),
	"grass": Color(0.40, 0.68, 0.42), "dirt": Color(0.66, 0.64, 0.62),
}
# 장식 배치 (v0.59, 광고 비교 7번)
const DECOR_CLEAR_LANE := 4.0      # 길에서 이만큼(m) 안에는 장식을 두지 않는다 (전엔 3.2)
const DECOR_CLEAR_PLOT := 3.5      # 칸에서 이만큼(m) 안에는 장식을 두지 않는다 (전엔 2.6)
const DECOR_CLEAR_PLOT_NEAR := 2.0 # 칸보다 카메라 쪽(+z)은 이만큼 더 비운다 (앞 나무가 칸을 가리지 않게)
const DECOR_GROUPS := 45           # 나무 무리·바위 수
const DECOR_GROUP_TREES := Vector2i(5, 10)   # 무리 하나의 나무 수
const DECOR_GROUP_SPREAD := 2.6    # 무리가 퍼지는 반지름(m)
const DECOR_TREE_SIZE := Vector2(0.55, 0.9)   # 무리 나무 크기 배율 (전엔 혼자 선 나무 0.8~1.35)
const DECOR_EDGE_OUT := 5.0        # 가장자리 바위를 걸어 다니는 범위에서 이만큼 바깥에
const DECOR_EDGE_GAP := 7.0        # 가장자리 바위 간격(m)
const DECOR_EDGE_NEAR := 10.0      # 옆 가장자리 바위는 걸어 다니는 범위 아래 끝에서 이만큼 위에서 멈춘다 (카메라 앞을 가리지 않게)
const DECOR_ROCK_SHARE := 0.15     # 안쪽 장식 중 바위 비율 (v0.62까지 0.3)
const DECOR_EDGE_SIZE := Vector2(3.2, 4.8)   # 가장자리 바위 크기 배율
const HALL_WIDTH := 6.0            # 회관 모형 폭(m)
const HALL_TURN := PI              # 회관 모형을 돌리는 각도 (문이 길 쪽 = -z를 보게)
# 소리 (v0.40). 파일 출처는 docs/credits.md. 파일이 없으면 수식으로 만든 소리를 대신 쓴다(_sfx_player)
const SOUND_DIR := "res://sounds/"
const SFX := {   # 이름 -> [sounds/sfx/ 파일들, 볼륨(dB), 동시에 울릴 수 있는 수]
	"swing": [["impactPunch_medium_000.ogg", "impactPunch_medium_001.ogg", "impactPunch_medium_002.ogg", "impactPunch_medium_003.ogg", "impactPunch_medium_004.ogg"], -20.0, 2],   # 왕·기사가 때림
	"boom": [["impactSoft_heavy_000.ogg", "impactSoft_heavy_001.ogg", "impactSoft_heavy_002.ogg", "impactSoft_heavy_003.ogg", "impactSoft_heavy_004.ogg"], -12.0, 4],   # 포탄·불 터짐
	"build": [["impactWood_heavy_000.ogg", "impactWood_heavy_001.ogg", "impactWood_heavy_002.ogg", "impactWood_heavy_003.ogg", "impactWood_heavy_004.ogg"], -10.0, 2],   # 탑·집 짓기, 강화
	"shoot": [["drawKnife1.ogg", "drawKnife2.ogg", "drawKnife3.ogg"], -24.0, 4],   # 탑이 쏨
	"win": [["jingles_NES03.ogg"], -10.0, 1],    # 클리어 징글 (v0.42 준기님 고름)
	"lose": [["jingles_NES00.ogg"], -10.0, 1],   # 실패 징글
	"coin": [["metalClick.ogg"], -16.0, 8],    # 코인 줍기 (v0.43 준기님 고름, 연달아 주우면 음이 올라감)
	"tick": [["handleCoins.ogg"], -18.0, 3],   # 칸에 코인 냄 (남은 값이 줄수록 음이 올라감)
}
const PAY_FX_GAP := 0.04     # 칸에 코인을 낼 때 날아가는 코인 하나 사이 간격(초). 내는 액수와 상관없이 이 속도로만 (v0.79)
const PAY_FX_TIME := 0.32    # 왕에게서 칸까지 날아가는 시간(초)
const PAY_FX_ARC := 2.0      # 날아가는 포물선 높이(m). 왕이 칸 위에 서 있어 거리가 짧으니 높이 튀어 오르게
const PAY_FX_FROM_Y := 1.6   # 왕 머리 위에서 나간다
const PAY_FX_SIZE := 1.6     # 바닥 코인보다 조금 크게
const PAY_FX_SPREAD := 0.9   # 칸 가운데에서 이만큼 둘레에 떨어진다
const PAY_FX_MAX := 30       # 한꺼번에 떠 있는 최대 개수
const TICK_SOUND_GAP := 0.12        # 칸에 코인 낼 때 소리 사이 최소 간격(초). 동전 소리가 0.85초라 너무 자주 울리면 시작만 반복된다 (v0.43)
const BUS_MUSIC := "Music"   # 음악이 지나가는 통로(bus = 소리를 모아 크기를 한꺼번에 바꾸는 줄). 둘 다 Master로 흘러간다 (v0.44)
const BUS_SFX := "SFX"       # 효과음·징글 통로
const ICON_DIR := "res://art/icons/"   # UI 아이콘 그림 (v0.48, main.gd --make-icons로 만든다. v0.49부터 전부 코드로 그림, tower_<종류>는 TOWERS의 icon 기호)
const ICON_PX := 128                   # 아이콘 그림 한 변(px)
const PLOT_ICON_SIZE := 1.3           # 칸 위 아이콘 크기(월드 m). 코인 아이콘은 이것의 0.6배
const PLOT_ROW_GAP := 1.6            # v0.89: 칸 아이콘 줄이 코인·값 줄보다 이만큼(m) 위 (카메라가 내려다봐서 화면에선 짧아 보인다)
const PLOT_ROW_SPACE := 0.26         # 코인 아이콘과 값 사이(m). 글자 검은 테두리가 아이콘에 닿지 않게
# v0.89 빈 땅 칸: 아이콘·값을 바닥 사각형 안에 눕혀 그린다 (안쪽 한 변 약 2.86m)
const PLOT_FLAT_Y := 0.11            # 칸 바닥 판(윗면 0.09) 바로 위
const PLOT_FLAT_ICON := 1.2         # 눕힌 칸 아이콘 한 변(m)
const PLOT_FLAT_ICON_Z := 0.62       # 아이콘 가운데가 칸 가운데보다 화면 위(-z)로 이만큼
const PLOT_FLAT_ROW_Z := 0.78        # 코인·값 줄이 칸 가운데보다 화면 아래(+z)로 이만큼
const PLOT_FLAT_TEXT := 0.014       # 눕힌 값 글자 크기(글자 1px = m). 줄이 칸 안쪽보다 넓으면 _center_plot_row가 줄인다
const PLOT_FLAT_STRETCH := 1.3       # 눕힌 것은 비스듬히 보여 납작해지므로 화면 세로 방향으로 이만큼 늘린다
const PLOT_SIZE := 2.6                # 칸 한 변(m). 갈래 칸 자리 찾기 등 배치 계산용
const DECOR_CANOPY := 0.6             # v0.13.0: 나무 자리(줄기) 반지름 바깥으로 잎이 퍼지는 만큼(m). 갈래 칸이 나무와 이만큼 더 떨어진다
const PLOT_DRAW_SIZE := 3.3           # v0.89: 칸 바닥 사각형 한 변(m). 이 사각형 안에 서 있으면 결제된다 (전엔 가운데에서 1.5m 원)
const PLOT_RIM := 0.22                # 칸 테두리 두께(m)
const PLOT_RIM_WHITE := 0.55          # 테두리 = 칸 종류 색을 이만큼 크림색 쪽으로
const PLOT_INNER_DARK := 0.4          # 칸 안쪽 = 땅색을 이만큼 어둡게
const PLOT_INNER_TINT := 0.15         # 칸 안쪽에 섞는 칸 종류 색
const ICON_2D := ["coin", "gem", "star", "upgrade", "rate", "attack", "kills", "enemy_hp", "time", "hall", "house", "lock", "infinity", "gear", "enemy", "pause", "pip", "up_hits", "up_speed", "up_pay", "up_knight", "up_magnet", "crown", "trophy", "rain", "dragon"]   # 코드로 그리는 아이콘 (_draw_icon)
# 버튼·창 겉모양 (v0.50, docs/research-ui.md): 아이콘처럼 굵은 어두운 테두리 + 밝은 면 + 아래 두께. 색의 뜻: 금 = 돈·시작, 파랑 = 우리 편, 빨강 = 적·위험
const UI_INK := Color(0.10, 0.07, 0.05)      # 테두리 (아이콘 테두리와 같은 색)
const UI_GOLD := Color(1.0, 0.76, 0.18)      # 가장 먼저 누를 버튼 (시작, 다음 스테이지)
const UI_CREAM := Color(0.99, 0.95, 0.86)    # 보통 버튼
const UI_GRAY := Color(0.66, 0.66, 0.64)     # 못 누르는 버튼
const UI_RED := Color(0.96, 0.52, 0.42)      # v0.13.0: 판을 버리는 버튼 (포기하기)
const UI_TEXT := Color(0.26, 0.16, 0.07)     # 밝은 버튼 위 글자
const UI_BORDER := 4                          # 테두리 두께(px)
const UI_DEPTH := 7                           # 버튼 아래 두께(px). 누르면 2
const HUD_PILL := Color(0.05, 0.04, 0.03, 0.5)  # 판 화면 글자 받침 (반투명 어두운 알약)
const MENU_CAM_FROM := Vector3(0, 26, 6)    # 홈 화면 배경 카메라 자리 (회관 기준). 회관이 화면 아래쪽 버튼 뒤에 온다
const MENU_CAM_AT := Vector3(0, 0, -16)     # 카메라가 보는 곳 (회관 기준, 길이 위로 뻗어 보이게)
# 판 카메라 (v0.58: 광고처럼 낮고 가깝게. 전에는 (0,30,15)에서 왕 앞 5m, 약 56도)
const CAM_OFFSET := Vector3(0, 17, 16)      # 왕 기준 카메라 자리
const CAM_LOOK := Vector3(0, 0, -3)         # 왕 기준 바라보는 곳 (적이 오는 위쪽을 조금 더)
const CAM_FOV_PORTRAIT := 52.0
const CAM_FOV_LANDSCAPE := 40.0
# 조명 (v0.58: 전에는 햇빛 1.1 + 흰 주변광 0.45라 모든 색이 하얗게 떴다)
const SUN_ENERGY := 0.55           # v0.83: 0.9→0.55, 광고처럼 그림자를 밝게 하려고 주변광과 나눠 가짐 (research-ad-art.md "v0.83 색 맞추기")
const SUN_COLOR := Color(1.0, 0.95, 0.85)   # 살짝 따뜻한 햇빛
const AMBIENT_COLOR := Color(0.55, 0.75, 0.9)   # 하늘빛 청록 주변광 = 그림자 색
const AMBIENT_ENERGY := 1.05        # v0.83: 0.3→1.05 (그림자가 거의 검정이던 것을 광고의 청록 그림자 #12624B 쪽으로)
const ENV_TONEMAP := "filmic"      # v0.83: "aces"→"filmic". 넷(aces·filmic·agx·linear)을 같은 장면에서 재보니 filmic이 광고 색에 가장 가까웠다
const ENV_ACES_WHITE := 6.0
const ENV_EXPOSURE := 0.85         # v0.83: 화면 전체 밝기 배수 (톤매핑 앞)
const ENV_GLOW := 0.35             # 글로우 세기 (0 = 끔)
const ENV_GLOW_THRESHOLD := 0.9    # 이보다 밝은 곳만 번진다
const ENV_FOG := 0.0               # 안개 짙기 (0 = 끔). v0.67: 0.0015만 줘도 카메라가 멀어(약 50m) 화면 전체가 뿌옇게 떠서 끔
const HUD_TOWER_ICON := "tower_arrow"       # HUD "탑 n/최대" 칸의 아이콘 (어려움 판 탑 개수 제한)
const MUSIC_HOME := "kings_feast.ogg"   # 홈 화면 음악
const MUSIC_STAGE := "battle.ogg"       # 판 음악
const MUSIC_DB := -16.0                 # 음악 볼륨(dB). 효과음보다 작게
const DYING_SLOTS := 96           # 종류마다 쓰러지는 연출용으로 더 잡아두는 자리
const FLASH_SLOTS := 160           # 동시에 보이는 섬광 수의 한도
const RAIN_SLOTS := 420           # 동시에 보이는 화살비 화살 수의 한도 (v0.14.0)
const RAIN_FALL := 0.32           # 화살이 하늘에서 땅까지 떨어지는 시간(초)
const RAIN_STICK := 0.35          # 땅에 꽂혀 있는 시간(초)
const RAIN_FROM := Vector3(-3.5, 15.0, -2.5)   # 떨어질 자리에서 이만큼 떨어진 하늘에서 온다
const RAIN_ARROW := 1.35          # 화살 모형(길이 1.9m) 크기
const DRAGON_HEIGHT := 5.0        # 드래곤이 나는 높이(m) (v0.20.0)
const DRAGON_SCALE := 0.85
const DRAGON_SIDE := 3.2          # 왕을 가리지 않게 맵 가운데 쪽으로 이만큼 비껴 난다
const DRAGON_FAST := 36.0         # 왕에게서 먼 곳을 나는 속도(m/초)
const DRAGON_SLOW := 12.0         # 왕 둘레 DRAGON_NEAR m 안에서 나는 속도. 화면에 보이는 동안은 천천히
const DRAGON_NEAR := 16.0
const DRAGON_REACH := 5.0         # 불이 드래곤보다 이만큼 앞(아래쪽)에 떨어진다
const DRAGON_HINT := 8.0          # 칸이 열린 뒤 화살표로 가리키는 시간(초)
const FLAME_SLOTS := 420          # 동시에 보이는 길 불꽃 수의 한도
const FLAME_GAP := 1.5            # 길에 불꽃이 서는 간격(m)
const BREATH_PUFFS := 26          # 드래곤 입에서 땅까지 이어지는 불덩이 수
const DEATH_SECONDS := 0.17        # 쓰러진 적이 튕겨 오르며 사라지는 시간
const FLASH_SECONDS := 0.18        # 섬광이 커지며 사라지는 시간
const FX_NONE := Color(0, 0, 0, 0) # 적 한 마리의 표시 상태 (셰이더로 넘어간다): 평소
const FX_FLASH := Color(1, 0, 0, 0)   # 방금 맞음 (하얗게)
const FX_ICE := Color(0, 1, 0, 0)     # 얼음·모래시계 (하늘색)
# v0.85 공통 마감 (A안): 모형이 땅에 붙어 보이고 풀밭에서 떨어져 보이게, 여러 셰이더가 같이 쓰는 조각.
#  ① 땅 쪽일수록 어둡게: 월드 높이 0에서 FIN_LOW(0.65)배, fin_h(m) 높이에서 원래 밝기
#  ② 가장자리 빛: 비스듬히 보이는 면(실루엣 근처)에 따뜻한 흰빛을 살짝 (EMISSION)
#  ③ 해 반대쪽 면을 청록으로 살짝 (v0.83 하늘빛 주변광과 같은 방향). fin_sun = 해 쪽 방향, SUN_ROT(-65, -35)의 +z
# 함수에서는 varying을 못 읽어서 값으로 넘긴다. 숫자를 바꾸면 이 조각을 쓰는 셰이더가 모두 바뀐다
const FINISH_HEAD := "
uniform float fin_h = 1.0;
const vec3 FIN_SUN = vec3(-0.2424, 0.9063, 0.3462);
varying float fin_y;
varying vec3 fin_n;
vec3 fin_albedo(vec3 c, float y, vec3 wn) {
	float ground = mix(0.65, 1.0, smoothstep(0.0, fin_h, y));
	float away = smoothstep(0.15, -0.35, dot(normalize(wn), FIN_SUN));
	return c * ground * mix(vec3(1.0), vec3(0.80, 0.97, 1.02), away * 0.6);
}
vec3 fin_rim(vec3 n, vec3 v, vec3 c) {
	float f = pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 3.0);
	return (vec3(1.0, 0.95, 0.85) * 0.5 + c * 0.5) * f * 0.22;
}
"
const FINISH_VERTEX := "
	fin_y = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	fin_n = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
"
# 셰이더 = 그래픽카드에서 도는 작은 프로그램. 적 모형의 꼭짓점 색을 그대로 칠하되, 위 상태에 따라 하얗게/하늘색으로 바꾼다.
const UNIT_SHADER := "
shader_type spatial;
uniform vec3 ice : source_color = vec3(0.55, 0.8, 1.0);
varying vec2 fx;
" + FINISH_HEAD + "
void vertex() {
	fx = INSTANCE_CUSTOM.xy;
" + FINISH_VERTEX + "
}
void fragment() {
	float white = step(0.5, fx.x);
	vec3 c = fin_albedo(COLOR.rgb, fin_y, fin_n);
	ALBEDO = mix(c, ice, step(0.5, fx.y)) * (1.0 - white);
	EMISSION = vec3(white) + fin_rim(NORMAL, VIEW, c) * (1.0 - white);
	ROUGHNESS = 1.0;
}
"
# v0.88 풀밭: 월드 좌표로 GROUND_CHECKER m 바둑판을 아주 옅게 칠한다 (블록 느낌, 판정과 무관)
const GROUND_SHADER := "
shader_type spatial;
uniform vec3 albedo : source_color = vec3(0.3, 0.6, 0.4);
uniform float cell = 2.0;
uniform float dim = 0.94;
varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float c = mod(floor(wp.x / cell) + floor(wp.z / cell), 2.0);
	ALBEDO = albedo * mix(1.0, dim, c);
	ROUGHNESS = 1.0;
}
"
const DECOR_SHADER := "
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gray = 0.0;   // v0.66: Kenney Nature는 원래 색이 차분해 채도를 안 뺀다 (KayKit 땐 0.35)
" + FINISH_HEAD + "
void vertex() {
" + FINISH_VERTEX + "
}
void fragment() {
	vec3 c = texture(tex, UV).rgb * COLOR.rgb;   // v0.66: 텍스처 없는 모형(Kenney Nature)은 재질 색을 꼭짓점 색으로 구워 둔다
	c = mix(c, vec3(dot(c, vec3(0.3, 0.59, 0.11))), gray);
	c = fin_albedo(c * tint, fin_y, fin_n);
	ALBEDO = c;
	EMISSION = fin_rim(NORMAL, VIEW, c);
	ROUGHNESS = 1.0;
}
"
# v0.85: 회관·병영·집(glb 안의 StandardMaterial3D, 텍스처 + 색)을 공통 마감이 붙은 이 셰이더로 바꿔 그린다 (_finish_model)
const MODEL_SHADER := "
shader_type spatial;
uniform sampler2D tex : source_color, filter_linear_mipmap, hint_default_white;
uniform vec4 albedo : source_color = vec4(1.0);
" + FINISH_HEAD + "
void vertex() {
" + FINISH_VERTEX + "
}
void fragment() {
	vec3 c = fin_albedo(texture(tex, UV).rgb * albedo.rgb, fin_y, fin_n);
	ALBEDO = c;
	EMISSION = fin_rim(NORMAL, VIEW, c);
	ROUGHNESS = 1.0;
}
"
const ENEMY_FIN_H := 0.6           # v0.85: 적은 키가 작아 아래 어둡기를 0.6m까지만
const KING_XRAY_COLOR := Color(0.35, 0.55, 1.0, 0.6)   # v0.71: 탑·회관에 가려진 왕을 이 색으로 (반투명 파랑)
# 코인: 눕혀 만든 원통을 세워서(x축 90도) y축으로 빙글 돌린다. 도는 각도 spin은 매 프레임 한 번만 넘긴다.
# v0.12.1 (준기님 "코인 안쪽에 아이콘처럼 왕관"): 앞뒤 면에 왕관 무늬를 셰이더로 칠한다(삼각형 안 늘어남. v0.12.2 안쪽 원을 빼서 124개).
# 왕관 꼭짓점은 아이콘(main.gd "coin")과 같은 값을 금화 면 반지름(0.395)으로 나눠 1.2배. v0.12.2 (준기님 "더 진하게"): 진한 금색 왕관 + 오른쪽 아래 밝은 턱.
# v0.12.3 (준기님 시안 F "선으로 새긴 왕관" + 더 크게): 속을 비우고 테두리 선(굵기 0.14)만, 크기 1.25배(가로 약 코인 지름의 70%).
# stand = false면 세우지 않는다(바닥에 쌓인 코인), use_color = true면 개체 색(큰 코인 등급 색)을 곱한다.
const COIN_CROWN := [Vector2(-0.570, 0.475), Vector2(-0.645, -0.284), Vector2(-0.285, 0.058), Vector2(0.0, -0.474), Vector2(0.285, 0.058), Vector2(0.645, -0.284), Vector2(0.570, 0.475)]   # 왕관 꼭짓점 (코인 반지름 1, 위가 -). 2D 코인 아이콘용, 셰이더 CROWN과 같은 값
const COIN_SHADER := "
shader_type spatial;
uniform vec3 albedo : source_color = vec3(1.0, 0.8, 0.15);
uniform float spin = 0.0;
uniform bool stand = true;
uniform bool use_color = false;
uniform float radius = 0.34;
varying vec3 lp;
varying vec3 ln;
varying vec3 tint;
const vec2 CROWN[7] = vec2[](vec2(-0.570, 0.475), vec2(-0.645, -0.284), vec2(-0.285, 0.058), vec2(0.000, -0.474), vec2(0.285, 0.058), vec2(0.645, -0.284), vec2(0.570, 0.475));
float crown_d(vec2 p) {
	float d = dot(p - CROWN[0], p - CROWN[0]);
	float s = 1.0;
	for (int i = 0, j = 6; i < 7; j = i, i++) {
		vec2 e = CROWN[j] - CROWN[i];
		vec2 w = p - CROWN[i];
		vec2 b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
		d = min(d, dot(b, b));
		bvec3 c = bvec3(p.y >= CROWN[i].y, p.y < CROWN[j].y, e.x * w.y > e.y * w.x);
		if (all(c) || all(not(c))) s *= -1.0;
	}
	return s * sqrt(d);
}
void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	tint = use_color ? mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045))) : vec3(1.0);   // 개체 색은 sRGB로 들어온다
	if (stand) {
		vec3 v = vec3(VERTEX.x, -VERTEX.z, VERTEX.y);
		vec3 n = vec3(NORMAL.x, -NORMAL.z, NORMAL.y);
		float c = cos(spin);
		float s = sin(spin);
		VERTEX = vec3(c * v.x + s * v.z, v.y, c * v.z - s * v.x);
		NORMAL = vec3(c * n.x + s * n.z, n.y, c * n.z - s * n.x);
	}
}
void fragment() {
	vec3 base = albedo * tint;
	vec3 col = base;
	if (abs(ln.y) > 0.9) {
		vec2 p = vec2(lp.x * sign(ln.y), lp.z) / radius;   // 눕힌 코인 면 위 자리 (반지름 1), 위쪽이 -z
		float aa = fwidth(p.x) * 1.2;
		float hi = 1.0 - smoothstep(-aa, aa, abs(crown_d(p - vec2(0.035, 0.035))) - 0.07);   // 선 굵기 0.14 (반지름 기준, 0.10은 게임 크기에서 흐렸다), 꺾이는 곳은 저절로 둥글다
		float cr = 1.0 - smoothstep(-aa, aa, abs(crown_d(p)) - 0.07);
		col = mix(col, mix(base, vec3(1.0, 0.95, 0.65), 0.55), hi);   // 오른쪽 아래 밝은 턱 (새긴 느낌)
		col = mix(col, base * vec3(0.55, 0.40, 0.22), cr);   // 진한 금색 왕관 테두리 (속은 비운다)
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"

# ───────────── 게임 상태 ─────────────
var stage: Dictionary          # 지금 스테이지 데이터 (stages.gd의 한 덩어리)
var playing := false

# 저장되는 것
var cleared := 0               # 앞에서부터 깬 스테이지 수 (다음 스테이지 하나가 더 열려 있다)
var gems := 0                  # 영구 재화
var test_unlock := false        # v0.9.3: 테스트용 "전부 열기"를 눌렀다 → 어려움 판·단계를 별 없이 연다 ([settings] test_unlock, 옛 파일엔 없음 = false)
var upgrade_tip := false       # v0.14.0: "왕을 강화해 보세요" 창을 이미 보여 줬다 ([settings] upgrade_tip)
var menu_popup := false        # 홈에 창(새 소식·강화 안내·업데이트)이 떠 있다
var merge_fx: Array = []       # 큰 코인으로 합쳐지며 날아가는 코인 [{from, to, t, color 단계}]
var gain_pop := 0              # 아직 안 띄운 큰 코인 값
var gain_pop_cd := 0.0
var coin_tip := false          # v0.18.0: "코인은 합쳐진다" 안내를 이미 봤다 ([settings] coin_tip)
var open_logged := ""          # v0.19.0: 마지막으로 "켜기"를 기록한 날짜·버전·닉네임 ([settings] open_logged, 옛 저장에는 없다)
var news_seen := 0             # v0.16.0: 마지막으로 새 소식을 본 VERSION_CODE ([settings] news_seen, 옛 저장에는 없다 = 0 = 전부 보여 줌)
var upgrades := {}             # 강화 이름 -> 단계 (stages.gd의 UPGRADES)
var stars := {}                # 스테이지 번호(0부터) -> 가장 많이 받은 별 (0~3)

# 영구 강화가 반영된 값 (판 시작 때 정해진다)
var king_hits := KING_MAX_HITS
var king_speed := KING_SPEED
var coin_pull_range := COIN_PULL_RANGE   # 코인이 끌려오는 범위. "코인 끌어오기" 강화로 넓어진다 (v0.45)
var king_ring: MeshInstance3D  # 왕 발밑의 공격 범위 표시
var king_slash: MeshInstance3D  # 왕이 벨 때 번쩍이는 금빛 반원 (v0.59)
var king_slash_t := -1.0         # 반원 섬광 진행(0~1), 음수 = 안 보임
var pay_mult := 1.0            # 칸 결제 속도 배수 (강화)
var pickups: Array = []        # 보스가 떨군 아이템 {node, age, kind} kind = "hourglass" / "torch" / "magnet"
var magnet_left := 0.0         # 자석: 코인을 전부 끌어오는 남은 시간 (v0.95)
var hall_flash := 0.0          # 회관이 맞으면 1, 화면 가장자리 빨간 번쩍임이 줄어든다 (v0.95)
var hall_alarm_cd := 0.0
var gave_up := false             # v0.13.0: 일시정지에서 "포기하기"로 끝낸 판 (진 판처럼 보석을 받는다)
var hall_vignette: ColorRect   # 화면 가장자리 빨간 테두리
var snd_alarm: AudioStreamPlayer   # 회관 맞는 경보음 (수식으로 만든 소리)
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
var hall_bar_plate: MeshInstance3D # 그 아래 어두운 판 (홈 화면 배경에서 숨긴다, v0.50)
var elapsed := 0.0
var kills := 0
var tower_bonus := 0           # 전체+1 칸으로 산 "모든 탑 공격력 +N"
var rate_bonus := 0            # 공격속도 칸을 산 횟수
var rain_bought := 0           # 화살비 칸을 산 횟수 (판 기록·RESULT 줄에서는 예전 이름 reinf 그대로, v0.14.0)
var rains: Array = []          # 내리는 중인 화살비 {center, wave, t}
var rain_falls: Array = []     # 떨어지는 화살 {to, t}  t = 떨어지기 시작한 뒤 지난 초 (음수 = 아직)
var rain_mm: MultiMesh
var rain_rng := RandomNumberGenerator.new()   # 화살 자리만 정한다 (판의 난수를 안 건드리게)
var dragon_bought := 0         # 드래곤 칸을 산 횟수 (v0.20.0)
var dragon_open := false       # 드래곤 칸이 열렸는가 (코인을 Data.DRAGON.open개 모으면)
var gold_open := false         # v0.29.0 금탑 칸이 열렸는가
var king_power := "rain"         # v0.30.0 이번 판 왕의 파워 (Data.POWERS key)
var power_open := false        # 파워 칸이 열렸는가
var power_at := Vector3.INF     # 파워 칸 자리 (화살비 칸 자리)
var power_t := 0.0             # 지금 켜진 파워(분노·폭풍·돌격)의 남은 초
var power_bought := 0          # 새 파워를 산 횟수
var power_saved := {}           # 분노가 바꾼 왕 값 (끝나면 되돌린다)
var dragon_at := Vector3.INF      # 열린 드래곤 칸의 자리
var dragon_open_t := 0.0       # 열린 때(초)
var dragon_arrow: Polygon2D = null
var dragons: Array = []        # 나는 중이거나 불이 남은 드래곤 {node, wings, x, z, t, left, tick, hit}
var dragon_flames: Array = []  # 길에 불꽃이 설 자리 [자리, 크기, 박자]
var flame_mm: MultiMesh
var breath_mm: MultiMesh
var houses_built := 0          # 이번 판에 지은 집 수
var nickname := ""             # v0.97: 판 기록에 같이 보내는 이름 (처음 켤 때 정하고 설정에서 바꾼다)
var device_id := ""            # v0.97: 기기마다 처음 한 번 만드는 무작위 ID (누가 누군지 가르는 용도, 개인정보 아님)
var log_http: HTTPRequest      # 판 기록 보내는 중이면 남아 있다
var log_sending := 0           # 지금 보내는 기록 수 (성공하면 큐 앞에서 그만큼 지운다)
static var log_busy_until := 0  # v0.10.1: 이 시각(엔진 밀리초)까지는 보내는 중으로 본다. static이라 장면을 다시 만들어도 남는다
const LOG_TIMEOUT := 30.0         # 판 기록 보내기 기다리는 초 (v0.10.1: 15 → 30, Apps Script가 처음 깨어날 때 느리다)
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
var coin_list: Array = []  # {pos, vel, landed, age, basis, jit, tier, value}  value = 주우면 얻는 코인 수, tier = 그 값의 COIN_TIERS 번호(색·크기)

# 한꺼번에 그리기. MultiMesh = 같은 모형 수백 개를 그리기 명령 한 번으로 그리는 묶음.
# 적·코인·섬광·나무는 노드를 하나씩 만들지 않고, 매 프레임 "몇 번째 것은 어디에"만 적어 넣는다.
var unit_kinds: Array = []         # 적 종류 이름 (stages.gd UNITS의 순서). enemies[i].ki가 이 배열의 번호
var unit_mm: Array = []            # 종류별 MultiMesh
var unit_alive := PackedInt32Array()   # 이번 프레임에 종류별로 그린 살아 있는 적 수
var dying: Array = []              # 쓰러지는 연출 중인 쫄몹 {ki, from, to, sc, rot, t}
var coin_mm: MultiMesh             # 날아가는·끌려오는 코인
var pile_mm: MultiMesh             # 바닥에 쌓인 코인
var big_coin_mm: MultiMesh         # 큰 코인 (합쳐진 것). 색이 단계마다 달라 따로 그린다
var coin_merge := {}               # 이번 프레임에 합칠 수 있는 코인 (칸·단계 -> 코인 Dictionary들)
var coins_vanished := 0             # v0.25.4 시험용: 바닥이 꽉 차서 오래된 코인을 지운 수 (RESULT 줄에 찍는다)
var coins_compacted := 0
var coin_merge_timer := 0.0        # 다음에 합칠 코인을 찾을 때까지 남은 초
var pile_heights := {}             # 이번 프레임에 바닥 칸마다 쌓은 높이 (칸 번호 -> m)
var hall_fence: Node3D             # 회관 둘레 울타리 (건설 칸을 다 지으면 생긴다)
var hall_fence_tier := 0           # 지금 회관 울타리 등급 (0 = 없음, 1 나무, 2 돌, 3 금)
var hall_posts: Node3D             # 회관 둘레 말뚝 (판 시작부터, 울타리가 생기면 치운다. v0.61)
var coin_mat: ShaderMaterial
var coin_serial := 0               # 코인마다 도는 각도를 다르게 하려고 센다
var flash_mm: MultiMesh
var flashes: Array = []            # 섬광 {pos, r, color, flat, t}
var plots: Array = []      # {pos, left, cost, node, label, stand, acc, armed, kind, type, tower}
static var icon_tex := {}    # 아이콘 그림 캐시: 이름 -> Texture2D (_icon, v0.48)
var lane_arrows: Array = []   # v0.89 적 길 안내 화살표 [{node, marks: [[MeshInstance3D, 길 위 거리]], len, t}]
var decor_spots: Array = []  # 나무·바위 자리 [Vector2, 반지름] (v0.76 시험: 강화 갈래 칸이 나무 위에 깔리지 않게)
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
var pay_fx: Array = []   # 칸에 내는 코인 연출 {from, to, t, spin} (v0.79)
var pay_fx_cd := 0.0
var pay_fx_n := 0.0     # 지금까지 날린 개수 (떨어지는 자리를 돌려 가며 고른다. 난수를 안 써서 --seed 판이 그대로)
var last_hits := 0
var notice_timer := 0.0

# 공용 자원
var font: Font                      # 화면 글꼴: 주아(fonts/Jua-Regular.ttf, OFL). 없는 기호(★◆▶)는 기기 글꼴로 채운다
var mesh_coin: Mesh
var mesh_ball: SphereMesh
var mesh_debris: BoxMesh
var mesh_spark: BoxMesh
var mesh_arrow: BoxMesh
var mesh_soldier: Mesh
var king_model: Node3D               # 왕의 KayKit 모형 (달리기·서기 동작을 바꾼다)
static var tower_meshes := {}      # Kenney 탑 모형 (종류+단계마다 한 번 합쳐 둔다. static = 판을 다시 읽어도 남는다)
static var tower_mats := {}
static var fence_mats := {}       # 울타리 재질 (모형+색마다 하나)
static var fence_pieces := {}     # 울타리 조각 (모형마다 한 번 읽어 둔다)
static var art_keep := {}         # 미리 읽어 둔 모형 파일 (경로 -> 파일. 지워지지 않게 붙잡아 둔다)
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
var snd_moo: AudioStreamPlayer      # v0.28.1 우왕
var snd_cowbell: AudioStreamPlayer
var cow_moo_cd := 0.0             # 우왕 음머 소리 남은 쉬는 시간(초)
var cow_bell_cd := 0.0
var snd_win: AudioStreamPlayer     # 클리어 징글
var snd_lose: AudioStreamPlayer    # 실패 징글
var music: AudioStreamPlayer       # 배경 음악 (v0.40). 홈은 MUSIC_HOME, 판은 MUSIC_STAGE
static var music_file := ""        # 지금 흐르는 곡 파일 이름. 장면을 다시 읽어도 같은 곡이면 이어서 튼다 (v0.52, 홈에서 월드 바꿀 때)
static var music_at := 0.0         # 장면을 떠날 때의 재생 위치(초)
var sound_on := true              # 소리 켜짐 여부. 저장 파일 [settings] sound
var music_volume := 1.0           # 음악 크기 0~1 (v0.44, 설정 화면). 저장 파일 [settings] music_volume
var sfx_volume := 1.0             # 효과음 크기 0~1 (v0.44). 저장 파일 [settings] sfx_volume
var sfx_preview: AudioStreamPlayer   # 설정 화면에서 효과음 크기를 들려주는 재생기 (v0.44)
var shadows_on := true            # 그림자 켜짐 여부. 저장 파일 [settings] shadows. 폰에서 느리면 끈다
var power_save := false           # 절전 (v0.34): 화면을 1초에 30번만 그린다 (보통 60번). 저장 파일 [settings] power_save. 폰이 뜨거우면 켠다
var endless_best := {}            # 끝없는 판 최고 기록: 스테이지 번호(0부터) -> 버틴 시간(초). 저장 파일 [endless]
var endless_boss_at := 0.0        # 끝없는 판: 스테이지에 적힌 보스가 다 나온 뒤 다음 보스가 나올 시각
var perks := {}                  # v0.10.0 끝없음 카드: 카드 id("dmg:arrow", "king_hits" ...) -> {"n": 고른 횟수, "icon", "badge"}. 판마다 비운다
var perk_order: Array = []        # 고른 카드 id 차례 (HUD 아이콘 줄 순서·판 기록)
var lbl_perks: RichTextLabel      # HUD: 고른 카드 아이콘 줄 (끝없는 판만)
var perk_dirty := false           # 카드를 골라 HUD 아이콘 줄을 다시 써야 한다
var perk_layer: CanvasLayer = null   # 카드 고르는 창 (열려 있으면)
var perk_queue: Array = []        # 고르는 동안 또 잡은 보스 몫 (다 고른 뒤 이어서 띄운다)
var hard_stars := {}              # 어려움 판 별: 스테이지 번호(0부터) -> 1~3 (없으면 안 깸). 저장 파일 [hard]
var hard_tier_stars := {2: {}, 3: {}}   # v0.89: 어려움 2·3단계 별 (단계 -> {스테이지 번호 -> 1~3}). 저장 파일 [hard_t2]·[hard_t3]
var achieve_stats := {}           # v0.11.0 업적용 누적 값 (stages.gd ACHIEVE_STATS의 키 -> 수). 저장 파일 [stats]
var achieve_claimed := {}         # v0.11.0 보석을 받은 업적 key -> true. 저장 파일 [achieve]
var rules := {}                   # 이번 판의 도전 조건 (어려움 판이면 stages.gd HARD[스테이지], 보통 판은 비어 있다)
var weekly_best := {}             # v0.25.0: 주간 도전 최고 기록: 주 번호 -> 버틴 초. 저장 파일 [weekly]
var daily_day := ""                # v0.25.2: 오늘의 첫 판 보석 x2를 받은 날 ("2026-12-18"). 저장 [settings] daily_day, 옛 파일엔 없음 = 아직 안 받음
var daily_hard_day := ""           # v0.25.7: 어려움 첫 승리 x2를 받은 날. 보통(daily_day)과 따로. 저장 [settings] daily_hard_day
const DAILY_GEM_MULT := 2
static var test_week := -1        # --weekly=n: 이 주의 도전으로 (시험용)
static var rank_data := {}        # v0.25.1: 주간 순위 (시트 doGet 답). week·n·rank·top + at(받은 시각 ms)
static var rank_busy := false
const RANK_REFRESH_MS := 60000    # 홈을 다시 그릴 때 이보다 오래됐으면 다시 묻는다
var branch_drop: Array = []       # v0.76 시험: 갈래를 막 고른 탑들. 다음 칸 처리 때 남은 갈래 칸을 없앤다
var close_builds := false         # 어려움 판 "탑 N개까지"를 채웠다: 다음 칸 처리 때 남은 건설 칸을 닫는다

# HUD
var hud_layer: CanvasLayer
var minimap: Control = null      # 오른쪽 위 작은 지도 (v0.15.0)
var minimap_t := 0.0
var danger_spots: Array = []    # 회관이 위험한 길마다 맨 앞 적의 자리 (작은 지도에서 깜박인다)
var lbl_coins: RichTextLabel     # 오른쪽 위 코인 (v0.48: 아이콘을 글 안에 넣으려고 RichTextLabel)
var lbl_info: RichTextLabel
var lbl_rules: RichTextLabel     # v0.94: 어려움 판 조건을 왼쪽 위 알약 아래에 판 내내 보여 준다 (준기님 "조건을 제대로 못 읽었다")
var lbl_info_sub: RichTextLabel   # 왼쪽 위 두 번째 줄 (작은 글씨: 탑 +n, 공속, 처치, 적 체력. v0.48부터 아이콘 + 숫자)
var lbl_center: Label
var lbl_hall: Label3D           # 회관 뒤 바닥 체력바 위의 숫자
var refund_armed := false       # 보석 되돌리기: 한 번 누르면 확인 상태, 한 번 더 누르면 실행
var looks_bought := {}           # v0.23.0: 보석으로 산 왕 겉모습 번호 -> true. 저장 [settings] looks_bought ("1,6")
var king_kind := "basic"          # v0.27.0: 고른 왕 종류 (Data.KINGS key). 저장 [settings] king_kind, 옛 파일엔 없음 = 블록 왕. 테스트: --king=merchant
var kings_bought := {}           # v0.27.0: 보석으로 산 왕 key -> true. 저장 [settings] kings_bought ("merchant,warrior")
var king_play := "basic"          # 이번 판에 쓰는 왕 (주간 도전 king 규칙이면 그 왕)
var king_tab := "kind"            # 왕 화면 탭 (kind = 왕 고르기, look = 겉모습)
var knight_look := 0               # v0.28.0 고른 기사 겉모습. 저장 [settings] knight_look
var king_looks_worn := {}         # v0.28.2 왕마다 입은 겉모습 (왕 key -> 번호). 지금 고른 왕(king_kind)의 것은 king_look. 저장 [settings] king_looks_worn
var look_for := ""                # 겉모습 탭에서 보고 있는 왕 key
var king_look_play := 0            # 이번 판 왕이 입은 겉모습 (우왕 효과 등)
var knight_looks_bought := {}      # 산 기사 겉모습 번호 -> true. 저장 [settings] knight_looks_bought
var knight_buy_armed := -1
var king_buy_armed := ""          # 두 번 눌러 사기
var king_range := KING_RANGE
var king_gap := KING_ATTACK_INTERVAL
var king_shots := 0               # v0.28.0 궁수왕: 한 번에 쏘는 화살 수 (0 = 베는 왕)
var king_rain_mult := 1.0          # v0.28.0 용왕: 화살비 칸 값 배수
var king_dragon_cut := 0.0         # 용왕: 드래곤 값·여는 코인 할인(%). 강화와 더해 KING_DRAGON_CUT_MAX까지
var king_tower_mult := 1.0         # 용왕: 모든 탑 공격력 배수
var knight_leash := KNIGHT_LEASH    # 기사단장: 기사가 쫓는 거리
var look_buy_armed := -1         # 겉모습 사기: 한 번 누르면 이 번호가 확인 상태, 한 번 더 누르면 산다

# 첫 판 안내 (1-1을 아직 못 깬 사람에게만). 단계: 0 움직이기 -> 1 코인 줍기 -> 2 칸에 서기 -> 3 강화 안내 -> 끝(-1)
var tut_step := -1                # 첫 판 안내 단계 0~6 (-1 = 안내 없음)
var tut_target := Vector3.INF      # 안내 화살표가 가리키는 자리
var tut_buying := false            # 안내: 지금 칸에 코인을 내는 중 (화살표가 칸과 코인 사이를 오락가락하지 않게)
var tut_timer := 0.0
var tut_start := Vector3.ZERO      # 안내를 시작할 때 왕이 있던 자리 (움직였는지 보려고)
var tut_label: Label
var tut_arrow: Polygon2D           # 지을 칸을 가리키는 화살표 (보스 아이템 화살표와 같은 것)
var tut_finger: Panel              # 끄는 손가락 흉내 (좌우로 움직이는 동그라미)
var hud_last: Array = []          # 지난번 HUD에 쓴 숫자들 (바뀔 때만 다시 쓰려고, v0.52)
var hud_img := {}                 # HUD 아이콘 글 ([img]...) 한 번 만들어 둔다
var perf := {"frames": 0, "sum_ms": 0.0, "max_ms": 0.0, "frame_sum": 0.0, "frame_n": 0, "last": 0, "enemies": 0, "coins": 0, "draws": 0, "nodes": 0}   # --perf 측정값



# ───────────── 진행 상황을 읽기만 하는 작은 함수 (여러 파일이 쓴다) ─────────────
## 0부터 세는 스테이지 순번 -> "1-1" 같은 번호
func _stage_id(index: int) -> String:
	return "%d-%d" % [index / Data.STAGES_PER_WORLD + 1, index % Data.STAGES_PER_WORLD + 1]


## 열려 있는 스테이지 수 (깬 것 + 다음 하나)
func _unlocked_count() -> int:
	return mini(cleared + 1, Data.STAGES.size())


## v0.10.0 끝없음 카드: 탑 종류 type에 붙은 stat 카드 값의 합 (예 화살탑 공격력 카드 2장 = 0.5). 카드가 없으면 0
func _perk_sum(stat: String, type: String) -> float:
	if perks.is_empty():
		return 0.0
	var n := int(perks[stat + ":" + type].n) if perks.has(stat + ":" + type) else 0
	if n == 0:
		return 0.0
	for d in Data.ENDLESS_PERKS:
		if str(d.get("stat", "")) == stat:
			return float(d.value) * n
	return 0.0


## 어려움 판 i가 열렸나: 보통으로 깼고, 어려움 바로 앞 판을 깼다 (어려움 1-1은 보통 1-1만 깨면 된다)
func _hard_open(i: int) -> bool:
	if i >= Data.STAGES.size() or i >= cleared:
		return false
	return test_unlock or i == 0 or int(hard_stars.get(i - 1, 0)) > 0


## v0.89 어려움 사다리: 이 단계의 별 기록 (1단계는 예전 어려움 별 그대로)
func _hard_stars_for(tier: int) -> Dictionary:
	return hard_stars if tier <= 1 else hard_tier_stars[tier]


## v0.11.0 업적 a의 [지금, 목표]. 저장 값에서 바로 센다 (예전에 한 것도 달성으로 친다). 종류는 stages.gd ACHIEVEMENTS 위 설명
func _achieve_progress(a: Dictionary) -> Vector2i:
	var target := int(a.get("target", 1))
	var now := 0
	match str(a.kind):
		"cleared":
			if target < 0:
				target = Data.STAGES.size()
			now = cleared
		"stars3":
			var w := int(a.world)
			var first := 0 if w < 0 else w * Data.STAGES_PER_WORLD
			var last := Data.STAGES.size() if w < 0 else mini(first + Data.STAGES_PER_WORLD, Data.STAGES.size())
			target = last - first
			for i in range(first, last):
				if int(stars.get(i, 0)) >= 3:
					now += 1
		"hard_tier":
			for i in _hard_stars_for(int(a.tier)):
				if int(_hard_stars_for(int(a.tier))[i]) > 0:
					now += 1
		"endless_secs":
			for i in endless_best:
				now = maxi(now, int(endless_best[i]))
			for w in weekly_best:   # v0.26.0 무한 탭을 빼서 주간 도전 기록도 센다
				now = maxi(now, int(weekly_best[w]))
		"stat":
			now = int(achieve_stats.get(str(a.stat), 0))
		"upgrade_max":
			for key in Data.UPGRADES:
				if int(upgrades.get(key, 0)) >= Data.UPGRADES[key].costs.size():
					now += 1
	return Vector2i(mini(now, target), target)


## 달성했는데 아직 보석을 안 받은 업적 수 (홈 트로피 버튼의 빨간 점)
func _achieve_ready_count() -> int:
	var n := 0
	for a in Data.ACHIEVEMENTS:
		var p := _achieve_progress(a)
		if p.x >= p.y and not achieve_claimed.has(str(a.key)):
			n += 1
	return n


## 판이 끝날 때 업적용 누적 값을 더한다 (stages.gd ACHIEVE_STATS: sum은 더하고 max는 큰 값만)
func _add_achieve_stat(key: String, value: int) -> void:
	if str(Data.ACHIEVE_STATS.get(key, "sum")) == "max":
		achieve_stats[key] = maxi(int(achieve_stats.get(key, 0)), value)
	else:
		achieve_stats[key] = int(achieve_stats.get(key, 0)) + value


## 어려움 판 i의 tier 단계가 열렸나: 1단계는 _hard_open, 2·3단계는 같은 판의 앞 단계를 깼다
func _hard_tier_open(i: int, tier: int) -> bool:
	if tier <= 1:
		return _hard_open(i)
	if test_unlock:
		return i < Data.STAGES.size()
	return _hard_tier_open(i, tier - 1) and int(_hard_stars_for(tier - 1).get(i, 0)) > 0


## 판 i의 tier 단계 조건 = HARD[i]에 HARD_TIERS[i]의 앞 (tier-1)개를 더한 것
func _tier_rules(i: int, tier: int) -> Dictionary:
	var r: Dictionary = Data.HARD[i].duplicate()
	for t in range(1, tier):
		var add: Dictionary = Data.HARD_TIERS[i][t - 1]
		for key in add:
			if not r.has(key):
				r[key] = add[key]
			elif key in ["max_towers", "start_coins"]:
				r[key] = mini(int(r[key]), int(add[key]))
			elif key in ["hp", "speed", "boss_hp", "hall", "coins"]:
				r[key] = float(r[key]) * float(add[key])
			else:
				r[key] = add[key]
	return r


## 월드 w(0부터)의 어려움 3단계를 다 깼나. 깨면 왕 겉모습 하나가 열린다 (v0.90, KING_LOOKS)
func _tier3_world_done(w: int) -> bool:
	for k in Data.STAGES_PER_WORLD:
		if int(hard_tier_stars[3].get(w * Data.STAGES_PER_WORLD + k, 0)) == 0:
			return false
	return true


## v0.90 왕 겉모습 i가 열렸나: 처음부터 있는 것이거나 그 월드의 어려움 3단계를 다 깼다
func _king_look_open(i: int) -> bool:
	var w := int(KING_LOOKS[i].world)
	return w == -1 or looks_bought.has(i) or (w >= 0 and _tier3_world_done(w))


## 겉모습 i를 보석으로 사는 값 (v0.23.0)
func _king_look_price(i: int) -> int:
	return int(KING_LOOK_TIER_GEMS[int(KING_LOOKS[i].get("tier", 0))])   # v0.28.1 등급으로


## 월드 w의 어려움 3단계를 다 깨면 열리는 겉모습 번호 (없으면 -1)
func _king_look_of_world(w: int) -> int:
	for i in KING_LOOKS.size():
		if int(KING_LOOKS[i].world) == w:
			return i
	return -1


## "어려움 2단계" (결과 화면 제목·판 시작 안내)
func _hard_label() -> String:
	return "어려움 %d단계" % hard_tier


## 지금 단계의 보석 배수 (stages.gd HARD_TIER_GEM_MULT, 1단계 = 예전 HARD_GEM_MULT 2배)
func _hard_gem_mult() -> float:
	return float(Data.HARD_TIER_GEM_MULT[clampi(hard_tier, 1, 3) - 1])


## 도전 조건 목록 -> "적 속도 x1.3 · 탑 5개까지" (문구는 stages.gd HARD_RULES)
func _rules_text(r: Dictionary) -> String:
	var parts: Array = []
	for key in r:
		var v: Variant = r[key]
		var shown := ""
		if key == "king":
			shown = str(_king_def(str(v)).name)
		elif v is String:
			shown = str(Data.TOWERS[v].label) if Data.TOWERS.has(v) else str(v)
		elif v is float:
			shown = _fmt_amount(v)
		else:
			shown = str(v)
		parts.append(str(Data.HARD_RULES[key].text).replace("%s", shown))
	return " · ".join(parts)


## v0.27.0 왕 종류 표 한 줄 (없는 key면 블록 왕)
func _king_def(key: String) -> Dictionary:
	for k in Data.KINGS:
		if str(k.key) == key:
			return k
	return Data.KINGS[0]


func _king_owned(key: String) -> bool:
	return int(_king_def(key).cost) <= 0 or kings_bought.has(key)


## 강화 key가 지금 단계에서 더해주는 양
func _upgrade_value(key: String) -> float:
	return float(Data.UPGRADES[key].per) * int(upgrades.get(key, 0))


## 드래곤 칸 값·열리는 코인 (v0.23.0 "드래곤 할인" 강화만큼 싸진다)
func _dragon_price(base: float) -> int:
	return roundi(base * (1.0 - minf(_upgrade_value("dragon_cost") + king_dragon_cut, Data.KING_DRAGON_CUT_MAX) / 100.0))   # v0.28.0 용왕 할인을 더하고 합은 50%까지


## 탑 공격력 배수 (v0.23.0 "모든 탑 공격력" 강화 x 끝없음 카드)
func _tower_dmg_mult(type: String) -> float:
	return (1.0 + _upgrade_value("tower_dmg") / 100.0) * (1.0 + _perk_sum("dmg", type)) * king_tower_mult


## 이 스테이지를 이겼을 때 받는 보석 (처음 깬 것이면 2배)
func _gem_reward(index: int, first_clear: bool) -> int:
	var base := Data.GEM_WIN_BASE + Data.GEM_WIN_STEP * index
	return base * (2 if first_clear else 1)


## 0.25 -> "0.25", 10.0 -> "10"
func _fmt_amount(v: float) -> String:
	if is_equal_approx(v, roundf(v)):
		return str(int(roundf(v)))
	return str(snappedf(v, 0.01))




# ───────────── 아래 파일(main.gd)에 있는 함수의 이름표 ─────────────
# 위 파일(game_world·game_play·game_ui)이 main.gd의 함수를 부를 수 있게 이름만 적어 둔다. 몸통은 main.gd에 있다.
@abstract func _version() -> String
@abstract func _show_notice(text: String, seconds: float) -> void
@abstract func _hint_shared_plots() -> void
@abstract func _read_play_log() -> Array
@abstract func _log_open() -> void
@abstract func _flush_log_queue(on_done: Callable) -> void
@abstract func _log_queue_size() -> int
@abstract func _end_game(won: bool) -> void
@abstract func _give_up_gems() -> int
@abstract func _rate_pos(s: Dictionary) -> Vector3
@abstract func _rain_pos(s: Dictionary) -> Vector3
@abstract func _dragon_pos(s: Dictionary) -> Vector3
@abstract func _house_spots(s: Dictionary) -> Array
@abstract func _start_stage(index: int) -> void
@abstract func _go_menu() -> void
@abstract func _unlock_all() -> void
@abstract func _show_perk_cards(offers: Array) -> void   # game_ui.gd (v0.10.0)
@abstract func _open_perk_cards(offers: Array) -> void
@abstract func _release_joystick() -> void
@abstract func _save_progress() -> void
# game_world.gd가 부르는 game_play.gd 함수 (v0.57)
@abstract func _king_start(s: Dictionary) -> Vector3
@abstract func _pickup_node(kind: String) -> MeshInstance3D
@abstract func _show_loading(frac: float) -> void
@abstract func _hide_loading() -> void


## 화면 맨 위에서 카메라 구멍·노치를 피할 높이 (UI 좌표, v0.98). 전체 화면이라 폰에 따라 구멍 밑까지 그려진다
func _safe_top() -> float:
	if test_safe_top >= 0.0:
		return test_safe_top
	if not OS.has_feature("mobile"):
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return 0.0
	var top_px := float(safe.position.y - DisplayServer.window_get_position().y)
	var vp_h := get_viewport().get_visible_rect().size.y
	return clampf(top_px * vp_h / float(win.y), 0.0, 160.0)


# ───────────── 주간 도전 (v0.25.0) ─────────────
## 이번 주 번호 (2026-12-14 월요일 한국 시간 0시 = 0주)
func _week_id() -> int:
	if test_week >= 0:
		return test_week
	return maxi(0, floori((Time.get_unix_time_from_system() - Data.WEEKLY_EPOCH) / float(Data.WEEK_SECS)))


func _weekly_def(week: int = -1) -> Dictionary:
	var w := _week_id() if week < 0 else week
	return Data.WEEKLY[w % Data.WEEKLY.size()]


## "2-2" -> 6
func _stage_index(id: String) -> int:
	var p := id.split("-")
	return (int(p[0]) - 1) * Data.STAGES_PER_WORLD + int(p[1]) - 1


## 이번 주가 끝나기까지 남은 시간 글 ("3일 4시간", "5시간")
func _week_left_text() -> String:
	var left := int(Data.WEEKLY_EPOCH + (_week_id() + 1) * Data.WEEK_SECS - Time.get_unix_time_from_system())
	left = maxi(left, 0)
	var d := left / 86400
	var h := (left % 86400) / 3600
	return ("%d일 %d시간" % [d, h]) if d > 0 else ("%d시간" % maxi(h, 1))


func _weekly_open() -> bool:
	return cleared >= Data.WEEKLY_OPEN_CLEARED or test_unlock


## 오늘의 첫 승리 보석 x2 (v0.25.2 첫 판 → v0.25.7 첫 승리, 보통·어려움 하루 1번씩. 무한·주간은 없음): 오늘(폰 시각 기준) 아직 안 받았나
func _daily_ready(for_hard: bool) -> bool:
	return (daily_hard_day if for_hard else daily_day) != Time.get_date_string_from_system()


## v0.28.1 겉모습 등급 (LOOK_TIERS 번호)
func _look_tier(look: Dictionary) -> int:
	return clampi(int(look.get("tier", 0)), 0, LOOK_TIERS.size() - 1)


func _knight_look_price(i: int) -> int:
	return int(KNIGHT_LOOK_TIER_GEMS[_look_tier(KNIGHT_LOOKS[i])])


## 등급이 높은 것부터, 같은 등급은 표 순서대로 (상점 목록 순서)
func _looks_by_tier(list: Array) -> Array:
	var order: Array = range(list.size())
	order.sort_custom(func(a, b):
		var ta := _look_tier(list[a])
		var tb := _look_tier(list[b])
		return ta > tb or (ta == tb and a < b))
	return order


## v0.28.2 왕 key가 입은 겉모습 번호 (안 입혀 본 왕은 지금 왕의 것을 그대로)
func _worn_look(key: String) -> int:
	if key == king_kind:
		return king_look
	var i := clampi(int(king_looks_worn.get(key, king_look)), 0, KING_LOOKS.size() - 1)
	return i if _king_look_open(i) else 0
