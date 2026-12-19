extends Node
## v0.31.0 클라우드 저장 (준기님: 폰을 바꾸면 진행이 사라졌다 — 정혜정님).
## 구글 플레이 게임즈 "저장된 게임"에 save.cfg 글자를 통째로 올린다. 플레이어 각자의 구글 계정 숨은 공간이고 서버 비용은 없다.
## 판이 바뀔 때 main 장면이 다시 만들어지므로, 한 번만 연결하고 계속 남아 있도록 자동 로드로 둔다.
## 안드로이드가 아니거나(PC·봇) 플러그인이 없으면 아무 일도 안 한다.

signal cloud_ahead(text: String, progress: int)   # 다른 폰에 더 앞선 진행이 있다

const SNAPSHOT_NAME := "coincastle_save"
const PUSH_GAP := 20.0   # 저장이 잦아도 이 초마다 한 번만 올린다

var ready_ok := false      # 로그인했고 클라우드 진행을 한 번 받아 봤다
var signed_in := false
var pending_text := ""     # 아직 main이 못 받은 "더 앞선 진행"
var pending_progress := 0
var local_text := ""       # 올릴 차례를 기다리는 저장 글자
var local_progress := 0
var dirty := false
var last_push := -100.0
var sign_in: Node
var snaps: Node


func start(text: String, progress: int) -> void:
	local_text = text
	local_progress = progress
	if OS.get_name() != "Android" or sign_in != null:
		return
	var pgs := get_node_or_null("/root/GodotPlayGameServices")
	if pgs == null or pgs.initialize() != 0:
		return
	sign_in = PlayGamesSignInClient.new()
	snaps = PlayGamesSnapshotsClient.new()
	add_child(sign_in)
	add_child(snaps)
	sign_in.user_authenticated.connect(_on_auth)
	snaps.game_loaded.connect(_on_loaded)
	snaps.conflict_emitted.connect(_on_conflict)
	snaps.game_saved.connect(func(ok: bool, _n: String, _d: String) -> void:
		print("[cloud] saved ", ok))
	sign_in.is_authenticated()


func _on_auth(ok: bool) -> void:
	signed_in = ok
	print("[cloud] signed in ", ok)
	if ok and not ready_ok:
		snaps.load_game(SNAPSHOT_NAME, false)


func _on_loaded(snap: PlayGamesSnapshot) -> void:
	ready_ok = true
	if snap == null or snap.content.is_empty():
		_push(true)   # 클라우드에 아직 없다: 이 폰 진행을 올린다
		return
	var cloud_progress := snap.metadata.progress_value if snap.metadata != null else 0
	if cloud_progress > local_progress:
		pending_text = snap.content.get_string_from_utf8()
		pending_progress = cloud_progress
		cloud_ahead.emit(pending_text, pending_progress)
	else:
		_push(true)


## 두 폰이 따로 올렸다: 더 앞선 쪽을 받은 것처럼 다룬다
func _on_conflict(c: PlayGamesSnapshotConflict) -> void:
	var best: PlayGamesSnapshot = c.server_snapshot
	if c.conflicting_snapshot != null and (best == null or best.metadata == null or (c.conflicting_snapshot.metadata != null and c.conflicting_snapshot.metadata.progress_value > best.metadata.progress_value)):
		best = c.conflicting_snapshot
	_on_loaded(best)


## main이 저장할 때마다 부른다
func update(text: String, progress: int) -> void:
	local_text = text
	local_progress = progress
	dirty = true
	_push(false)


func _push(force: bool) -> void:
	if not ready_ok or not signed_in or local_text == "" or pending_text != "":
		return   # 더 앞선 진행을 불러올지 묻는 중에는 덮어쓰지 않는다
	var now := Time.get_ticks_msec() / 1000.0
	if not force and now - last_push < PUSH_GAP:
		return
	last_push = now
	dirty = false
	snaps.save_game(SNAPSHOT_NAME, "코인캐슬 진행", local_text.to_utf8_buffer(), 0, local_progress)


## "불러오지 않기"를 고르면 이 폰 진행을 올린다
func keep_local() -> void:
	pending_text = ""
	_push(true)


func taken() -> void:
	pending_text = ""


func _process(_delta: float) -> void:
	if dirty:
		_push(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED and dirty:
		_push(true)   # 앱을 내릴 때 남은 것을 올린다
