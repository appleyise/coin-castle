extends "res://game_ui.gd"
## Coin Castle 장면(main.tscn)에 붙는 파일: 시작, 매 프레임, 판 끝, 저장, 화면 전환, 입력, 테스트 옵션, 배치 검사.
## 나머지는 물려받은 파일들에 있다 (파일 구성은 game_base.gd 맨 위).

const VERSION := "v0.30.1 Test"        # 홈 화면 하단에 표시된다. 고칠 때마다 올린다. 체계(2026-12-14): 공개 출시 전 0.MINOR.PATCH (기능 추가 = 가운데, 버그·작은 수정 = 끝), 공개 출시 날 1.0.0, 그 뒤 1.1.0·1.0.1
const VERSION_CODE := 157              # 안드로이드 versionCode. 이름과 따로, 고칠 때마다 VERSION과 같이 1씩 올린다 (스토어는 같은 값을 두 번 안 받는다)
const PERF_HITCH_US := 50000      # --perf: 한 프레임이 이보다(마이크로초) 길면 HITCH 줄을 찍는다


func _version() -> String:
	return VERSION


func _ready() -> void:
	randomize()
	Engine.time_scale = 1.0   # 옛 배속 버튼(v0.95에 뺌)이 남긴 값이 없게
	# 글꼴 (v0.34): 주아. ★☆◆●▶◀ 같은 기호는 주아에 없을 수 있어 기기 글꼴로 채운다 (fallbacks)
	var sys := SystemFont.new()
	sys.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Apple SD Gothic Neo", "sans-serif"])
	var jua := load("res://fonts/Jua-Regular.ttf") as FontFile
	if jua != null:
		jua.fallbacks = [sys]
		font = jua
	else:
		font = sys
	_parse_test_args()
	if test_seed >= 0:
		seed(test_seed)
	if test_mode:
		for key in Data.UPGRADES:
			upgrades[key] = mini(test_upgrades, Data.UPGRADES[key].costs.size())
		for key in test_upg_overrides:
			upgrades[key] = mini(int(test_upg_overrides[key]), Data.UPGRADES[key].costs.size())
		_apply_frame_limit()   # --powersave 확인용 (테스트에선 그리는 횟수 상한은 안 건드린다)
	else:
		_load_progress()
		AudioServer.set_bus_mute(0, not sound_on)
		_apply_frame_limit()
	_setup_buses()   # 음악·효과음 통로 (v0.44). 크기는 저장 파일에서 읽은 값
	if show_menu:
		_start_music(MUSIC_HOME)
		_build_menu_scene()
		_build_menu()
		if not test_mode:
			# v0.99: --shot으로 찍을 땐 홈 화면이 가려지지 않게 닉네임 창을 띄우지 않는다 (창을 찍으려면 --nick)
			if nickname == "" and (test_shot_path == "" or "--nick" in OS.get_cmdline_user_args()):
				_show_nickname_dialog(true)   # v0.97: 처음 켤 때 닉네임
			_check_update()
			_log_open()
			_flush_log_queue(Callable())   # 지난번에 못 보낸 판 기록
			_cloud_hook()   # v0.31.0 클라우드 저장
		_keep_materials_soon()   # v0.80: 월드를 바꿔 장면을 다시 읽어도 셰이더를 다시 번역하지 않게
		_warm_in_menu()   # v0.81: 홈에 있는 동안 판에 쓸 것을 조금씩 미리 그린다
		return
	stage = Data.STAGES[current_stage].duplicate()
	if weekly:   # v0.25.0 주간 도전: 이번 주 적 구성·규칙을 덮는다 (무한 판으로 돈다)
		var wd := _weekly_def()
		for key in wd.spawn:
			stage[key] = wd.spawn[key]
		rules = (wd.rules as Dictionary).duplicate()
	for key in test_overrides:
		stage[key] = test_overrides[key]
	if hard:
		rules = _tier_rules(current_stage, hard_tier)   # v0.89: 도전 단계만큼 조건을 더한다 (1단계 = HARD 그대로)
		for key in test_rule_overrides:   # --rule=키:값 (어려움 배율 맞출 때만)
			if str(test_rule_overrides[key]) == "-":
				rules.erase(key)
			else:
				rules[key] = test_rule_overrides[key]
	# 영구 강화 반영 (어려움 판 조건이 있으면 그 위에 덮는다)
	hall_max = maxi(1, roundi((int(stage.hall_hp) + int(_upgrade_value("hall_hp"))) * float(rules.get("hall", 1.0))))
	hall_hp = hall_max
	coins = int(rules.get("start_coins", _upgrade_value("start_coins")))
	perks = {}
	perk_order = []
	perk_dirty = false
	perk_queue = []
	perk_layer = null
	king_hits = KING_MAX_HITS + int(_upgrade_value("king_hits")) + int(rules.get("king_hits", 0))
	king_speed = KING_SPEED + _upgrade_value("king_speed")
	coin_pull_range = COIN_PULL_RANGE + _upgrade_value("coin_reach")
	pay_mult = 1.0 + _upgrade_value("pay_speed") / 100.0
	# v0.27.0 왕 종류: 강화 위에 더하거나 곱한다. 주간 도전 king 규칙이면 그 왕을 빌려 쓴다
	king_play = str(rules.get("king", king_kind)) if (weekly and rules.has("king")) else (king_kind if _king_owned(king_kind) else "basic")
	var kd := _king_def(king_play)
	king_hits = maxi(1, king_hits + int(kd.get("hits", 0)))
	king_range = float(kd.get("range", KING_RANGE))
	king_gap = float(kd.get("gap", KING_ATTACK_INTERVAL))
	king_shots = ceili(king_hits / 3.0) if kd.get("archer", false) else 0   # 궁수왕: 베기 수(강화 포함)의 1/3만큼 화살 (봇: 절반이면 어려움3이 거의 다 회관 그대로)
	king_rain_mult = float(kd.get("rain", 1.0))
	king_dragon_cut = float(kd.get("dragon_cut", 0.0))
	king_tower_mult = float(kd.get("tower", 1.0))
	knight_leash = float(kd.get("leash", KNIGHT_LEASH))
	coin_pull_range = minf(Data.KING_PULL_MAX, maxf(0.6, coin_pull_range + float(kd.get("pull", 0.0))))
	pay_mult *= float(kd.get("pay", 1.0))
	_build_shared_resources()
	if test_art != "":
		art_swap = load("res://art_test/art_swap.gd").new()
		art_swap.swap_units(self)
	_build_spawn_rules()
	_build_sounds()
	_start_music(MUSIC_STAGE)
	_build_lanes()
	_build_world()
	_build_king()
	_preload_art()
	if not rules.has("no_knights"):
		_add_knights(int(_upgrade_value("knights")) + int(_king_def(king_play).get("knights", 0)))   # v0.28.0 기사단장 +2
	for def in stage.plots:
		if str(def[3]) == str(rules.get("ban", "")):
			continue   # 어려움 판: 이 탑 종류는 칸이 없다
		var ptype := str(def[3])
		if rules.has("only") and ptype != "treasury":
			ptype = str(rules.only)   # 주간 도전: 싸우는 탑 칸이 모두 이 탑
		_make_plot(Vector3(def[0], 0, def[1]), int(def[2]), "build", ptype, null)
	_make_plot(stage.star, STAR_COST, "star", "", null)
	_make_plot(_rate_pos(stage), RATE_COST, "rate", "", null)
	power_at = _rain_pos(stage)   # v0.30.0 파워 칸 자리 (전엔 처음부터 화살비 칸). 열리는 건 _update_dragon
	king_power = str(_king_def(king_play).get("power", "rain"))
	if king_power == "rain" and power_at != Vector3.INF:   # 화살비는 싸고 급할 때 쓰는 칸이라 전처럼 처음부터 연다
		power_open = true
		_make_plot(power_at, roundi(Data.RAIN.cost * king_rain_mult), "rain", "", null)
	house_spots = _house_spots(stage)
	if not house_spots.is_empty():
		_make_plot(house_spots[0], HOUSE_COSTS[0], "house", "", null)
	if rules.has("max_towers"):
		_hint_shared_plots()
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
		_show_notice("%s  %s  (%s)\n%s" % [_stage_id(current_stage), stage.name, _hard_label(), _rules_text(rules)], 3.5)
	if endless:
		if weekly:
			_show_notice("주간 도전 · %s\n%s" % [_weekly_def().name, _weekly_def().text], 3.0)
		else:
			_show_notice("%s  %s\n무한: 회관이 무너질 때까지" % [_stage_id(current_stage), stage.name], 3.0)
		var last_boss := 0.0
		for b in stage.bosses:
			last_boss = maxf(last_boss, float(b[0]))
		endless_boss_at = last_boss + ENDLESS_BOSS_GAP
	if test_mode or warm_done:
		playing = true
		_warm_up()   # v0.79: 처음 그릴 때 끊기는 것을 판 시작으로 당긴다 (봇 판은 늘 이 길이라 --seed 결과가 그대로)
	else:
		_warm_with_loading()   # v0.81: 홈에서 다 못 그렸으면 로딩 화면을 띄우고 마저 그린 뒤 판을 연다
	if test_end_at > 0.0:   # --end=win:3 : 결과 화면을 찍어 보려고 몇 초 뒤 판을 바로 끝낸다
		get_tree().create_timer(test_end_at).timeout.connect(func() -> void:
			if playing:
				_end_game(test_end_won))
	if "--gallery" in OS.get_cmdline_user_args():
		_build_gallery()
	if "--icon" in OS.get_cmdline_user_args():
		_build_icon()
	if "--make-icons" in OS.get_cmdline_user_args():
		_make_icons()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rainat="):   # 테스트용 (v0.14.0): 몇 초 뒤 왕 자리에서 화살비를 한 번 부른다 (사진 찍기)
			get_tree().create_timer(float(arg.substr(9))).timeout.connect(func() -> void:
				if playing:
					_start_rain(king.position))
		if arg.begins_with("--dragonat="):   # 테스트용 (v0.20.0): 몇 초 뒤 드래곤을 부른다 (사진 찍기)
			get_tree().create_timer(float(arg.substr(11))).timeout.connect(func() -> void:
				if playing:
					_start_dragon())
	if "--perkcards" in OS.get_cmdline_user_args():
		# 테스트용 (v0.10.0): 끝없는 판에서 1.5초 뒤 카드 두 장을 미리 고른 채(HUD 줄) 카드 창을 띄우고, --shot이 있으면 찍고 끈다
		get_tree().create_timer(1.5, true).timeout.connect(func() -> void:
			for c in _perk_offers().slice(0, 2):
				_apply_perk(c)
			_open_perk_cards(_perk_offers())
			if test_shot_path != "":
				get_tree().create_timer(0.6, true).timeout.connect(func() -> void:
					await _shot_now()
					get_tree().quit()))
	if "--cointest" in OS.get_cmdline_user_args():
		# 테스트용 (v0.57): 왕 위쪽 풀밭 두 곳에 코인 15개·130개를 떨궈 큰 코인으로 합쳐지는 것을 본다
		for k in 15:
			_drop_coin(king.position + Vector3(-3, 0, -9))
		for k in 130:
			_drop_coin(king.position + Vector3(1, 0, -13))
	if "--droptest" in OS.get_cmdline_user_args():
		# 테스트용: 화면 안(왕 옆)과 화면 밖(적이 나오는 곳)에 아이템을 하나씩 떨구고, 회관 체력을 깎아둔다
		_drop_pickup(king.position + Vector3(3, 0, -4), "hourglass")
		_drop_pickup(lanes[0].pts[0], "torch")
		_drop_pickup(king.position + Vector3(-2, 0, -5), "magnet")
		hall_hp = int(hall_max * 0.6)
		for k in house_spots.size():   # 집도 미리 다 지어둔다
			_build_house(house_spots[k])
		for i in range(plots.size() - 1, -1, -1):
			if plots[i].kind == "house":
				plots[i].node.queue_free()
				plots.remove_at(i)


## UI 아이콘 그림 만들기 (v0.48). 전부 2D로 그려(v0.49부터 탑도 기호) art/icons/*.png로 저장한 뒤 끝낸다.
## 창이 떠야 그림이 나온다(--headless 안 됨). 사용: $G --path . -- --stage=1-1 --make-icons
## 그림을 바꾸려면 여기를 고치고 다시 돌린 뒤, 새 PNG를 가져오게 $G --headless --path . --import
func _make_icons() -> void:
	playing = false
	hud_layer.visible = false
	var dir := ProjectSettings.globalize_path(ICON_DIR)
	DirAccess.make_dir_recursive_absolute(dir)
	# v0.49: 전부 코드로 그린다. 탑은 동그라미(탑 색) 안에 기호(TOWERS의 icon). 모형을 찍은 그림은 작게 줄이면 알아보기 어려웠다
	var keys: Array = ICON_2D.duplicate()
	for type in Data.TOWERS:
		keys.append("tower_" + type)
	for key in keys:
		await _shoot_2d(str(key), dir + str(key) + ".png")
	print("ICONS saved ", dir)
	get_tree().quit()


## 2D 아이콘 하나를 그려 저장한다. 모양은 _draw_icon
func _shoot_2d(key: String, path: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(ICON_PX, ICON_PX) * 4   # 4배로 그려 줄인다 (테두리를 매끄럽게. 모바일 렌더러는 2D MSAA가 없다)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var n := Node2D.new()
	n.scale = Vector2(4, 4)
	n.draw.connect(_draw_icon.bind(n, key))
	vp.add_child(n)
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.resize(ICON_PX, ICON_PX, Image.INTERPOLATE_LANCZOS)
	img.save_png(path)
	vp.queue_free()


## 2D 아이콘 모양 (그림 한 변 ICON_PX, 가운데 c). 테두리는 검정으로 둘러 어느 바닥에서도 보이게
func _draw_icon(n: Node2D, key: String) -> void:
	var s := float(ICON_PX)
	var c := Vector2(s, s) * 0.5
	var ink := Color(0.08, 0.06, 0.04)
	if key.begins_with("tower_"):   # 탑: 탑 색 동그라미 + 기호
		var info: Dictionary = Data.TOWERS[key.substr(6)]
		n.draw_circle(c, s * 0.46, ink)
		n.draw_circle(c, s * 0.41, Color(info.color).darkened(0.2))
		n.draw_arc(c, s * 0.37, 0, TAU, 48, Color(1, 1, 1, 0.25), s * 0.03)
		n.draw_set_transform_matrix(Transform2D(0.0, c))
		_draw_symbol(n, str(info.icon), s, ink)
		n.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	match key:
		"coin":   # 두께가 보이는 금화: 옆면 → 앞면 → 왕관 테두리(새긴 선, v0.12.3 게임 코인과 같은 모양) → 반짝임
			var face := c + Vector2(0, -s * 0.02)
			n.draw_circle(c + Vector2(0, s * 0.02), s * 0.45, ink)
			n.draw_circle(c + Vector2(0, s * 0.045), s * 0.395, Color(0.70, 0.42, 0.06))
			n.draw_circle(face, s * 0.395, Color(1.0, 0.78, 0.18))
			var crown := PackedVector2Array()
			for v in COIN_CROWN:   # 코인 반지름 1 기준 → 앞면 반지름 0.395
				crown.append(face + v * s * 0.395)
			crown.append(crown[0])
			var w := s * 0.395 * 0.14
			for pass_i in 2:   # 오른쪽 아래 밝은 턱, 그 위에 진한 선
				var off := Vector2(s * 0.014, s * 0.014) if pass_i == 0 else Vector2.ZERO
				var col := Color(1.0, 0.93, 0.62) if pass_i == 0 else Color(0.62, 0.37, 0.05)
				var pts := PackedVector2Array()
				for v in crown:
					pts.append(v + off)
				n.draw_polyline(pts, col, w, true)
				for v in pts:   # 꺾이는 곳 둥글게
					n.draw_circle(v, w * 0.5, col)
			n.draw_arc(face, s * 0.345, deg_to_rad(195), deg_to_rad(250), 16, Color(1, 1, 0.9, 0.9), s * 0.035)
		"gem":
			var g := PackedVector2Array([c + Vector2(0, -s * 0.4), c + Vector2(s * 0.36, -s * 0.08), c + Vector2(0, s * 0.42), c + Vector2(-s * 0.36, -s * 0.08)])
			n.draw_colored_polygon(_grow(g, c, s * 0.05), ink)
			n.draw_colored_polygon(g, Color(0.35, 0.75, 1.0))
			n.draw_colored_polygon(PackedVector2Array([g[0], g[1], c + Vector2(0, -s * 0.08), g[3]]), Color(0.7, 0.92, 1.0))
		"star":
			var p := _star_points(c + Vector2(0, s * 0.03), s * 0.44, s * 0.19)
			n.draw_colored_polygon(_grow(p, c, s * 0.05), ink)
			n.draw_colored_polygon(p, Color(1.0, 0.82, 0.2))
		"upgrade":   # 초록 동그라미에 위 화살표 (탑 강화 칸)
			n.draw_circle(c, s * 0.44, ink)
			n.draw_circle(c, s * 0.39, Color(0.25, 0.7, 0.35))
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.27), c + Vector2(s * 0.22, -s * 0.02), c + Vector2(s * 0.08, -s * 0.02),
					c + Vector2(s * 0.08, s * 0.25), c + Vector2(-s * 0.08, s * 0.25), c + Vector2(-s * 0.08, -s * 0.02), c + Vector2(-s * 0.22, -s * 0.02)]), Color(1, 1, 1))
		"rate":   # 초록 동그라미에 빨리 감기 (모든 탑 공격 속도)
			n.draw_circle(c, s * 0.44, ink)
			n.draw_circle(c, s * 0.39, Color(0.3, 0.75, 0.45))
			for dx in [-0.17, 0.05]:
				var o := c + Vector2(s * dx, 0)
				n.draw_colored_polygon(PackedVector2Array([o + Vector2(0, -s * 0.18), o + Vector2(s * 0.17, 0), o + Vector2(0, s * 0.18)]), Color(1, 1, 1))
		"attack":   # 분홍 동그라미에 칼 (모든 탑 공격력 +1, 판 위쪽 줄의 탑 +N)
			n.draw_circle(c, s * 0.44, ink)
			n.draw_circle(c, s * 0.39, Color(0.85, 0.4, 0.75))
			var blade := Transform2D(-PI / 4.0, c)
			n.draw_set_transform_matrix(blade)
			n.draw_colored_polygon(PackedVector2Array([Vector2(-s * 0.05, -s * 0.05), Vector2(-s * 0.05, -s * 0.25), Vector2(0, -s * 0.31), Vector2(s * 0.05, -s * 0.25), Vector2(s * 0.05, -s * 0.05)]), Color(1, 1, 1))
			n.draw_rect(Rect2(-s * 0.14, -s * 0.06, s * 0.28, s * 0.06), Color(1, 0.85, 0.4))
			n.draw_rect(Rect2(-s * 0.035, 0, s * 0.07, s * 0.16), Color(0.55, 0.32, 0.15))
			n.draw_set_transform_matrix(Transform2D.IDENTITY)
		"kills":   # 해골 (처치 수)
			n.draw_circle(c + Vector2(0, -s * 0.06), s * 0.34, ink)
			n.draw_rect(Rect2(c.x - s * 0.2, c.y + s * 0.08, s * 0.4, s * 0.28), ink)
			n.draw_circle(c + Vector2(0, -s * 0.06), s * 0.29, Color(0.95, 0.93, 0.88))
			n.draw_rect(Rect2(c.x - s * 0.15, c.y + s * 0.1, s * 0.3, s * 0.21), Color(0.95, 0.93, 0.88))
			n.draw_circle(c + Vector2(-s * 0.11, -s * 0.04), s * 0.08, ink)
			n.draw_circle(c + Vector2(s * 0.11, -s * 0.04), s * 0.08, ink)
			for dx in [-0.08, 0.0, 0.08]:
				n.draw_rect(Rect2(c.x + s * dx - s * 0.012, c.y + s * 0.18, s * 0.024, s * 0.13), ink)
		"enemy_hp":   # 뿔 달린 보라 괴물 머리 (적 체력, v0.56). 빨간 하트는 내 목숨으로 읽혀서 바꿈. 처치 수의 흰 해골과 헷갈리지 않게 해골은 피함
			var head := c + Vector2(0, s * 0.07)
			for side in [-1.0, 1.0]:   # 뿔: 머리 위 양옆에서 바깥 위로 휘어 오른다
				var horn := PackedVector2Array([head + Vector2(side * 0.13, -0.22) * s, head + Vector2(side * 0.36, -0.50) * s,
						head + Vector2(side * 0.33, -0.27) * s, head + Vector2(side * 0.27, -0.13) * s])
				n.draw_colored_polygon(_grow(horn, head + Vector2(side * 0.25, -0.27) * s, s * 0.045), ink)
				n.draw_colored_polygon(horn, Color(1.0, 0.62, 0.2))
			n.draw_circle(head, s * 0.35, ink)
			n.draw_circle(head, s * 0.30, Color(0.58, 0.30, 0.82))
			n.draw_circle(head + Vector2(-0.08, -0.10) * s, s * 0.09, Color(0.72, 0.48, 0.92))   # 윗부분 밝은 빛
			for side in [-1.0, 1.0]:   # 화난 눈: 안쪽이 내려간 노란 사다리꼴
				var eye := PackedVector2Array([head + Vector2(side * 0.05, -0.01) * s, head + Vector2(side * 0.21, -0.07) * s,
						head + Vector2(side * 0.20, 0.04) * s, head + Vector2(side * 0.07, 0.05) * s])
				n.draw_colored_polygon(_grow(eye, head + Vector2(side * 0.13, 0.0) * s, s * 0.03), ink)
				n.draw_colored_polygon(eye, Color(1.0, 0.86, 0.2))
			n.draw_rect(Rect2(head + Vector2(-0.14, 0.13) * s, Vector2(0.28, 0.07) * s), ink)   # 입
			for side in [-1.0, 1.0]:   # 송곳니
				n.draw_colored_polygon(PackedVector2Array([head + Vector2(side * 0.10, 0.13) * s, head + Vector2(side * 0.04, 0.13) * s,
						head + Vector2(side * 0.07, 0.21) * s]), Color(0.97, 0.95, 0.9))
		"time":   # 시계 (남은 시간)
			n.draw_circle(c, s * 0.42, ink)
			n.draw_circle(c, s * 0.36, Color(0.97, 0.97, 0.95))
			n.draw_line(c, c + Vector2(0, -s * 0.25), ink, s * 0.06)
			n.draw_line(c, c + Vector2(s * 0.17, 0), ink, s * 0.06)
			n.draw_circle(c, s * 0.05, ink)
		"lock":   # 자물쇠 (잠긴 스테이지)
			var body := Rect2(c + Vector2(-0.26, -0.04) * s, Vector2(0.52, 0.40) * s)
			n.draw_arc(c + Vector2(0, -0.08) * s, 0.17 * s, PI, TAU, 24, ink, 0.17 * s)
			n.draw_rect(body.grow(0.045 * s), ink)
			n.draw_arc(c + Vector2(0, -0.08) * s, 0.17 * s, PI, TAU, 24, Color(0.75, 0.76, 0.8), 0.08 * s)
			n.draw_rect(body, Color(1.0, 0.78, 0.2))
			n.draw_circle(c + Vector2(0, 0.1) * s, 0.06 * s, ink)
			n.draw_rect(Rect2(c + Vector2(-0.025, 0.12) * s, Vector2(0.05, 0.12) * s), ink)
		"infinity":   # 보라 동그라미에 무한 기호 (끝없는 판)
			n.draw_circle(c, s * 0.44, ink)
			n.draw_circle(c, s * 0.39, Color(0.55, 0.38, 0.85))
			var lem := PackedVector2Array()
			for i in 65:
				var t := TAU * i / 64.0
				var d := 1.0 + sin(t) * sin(t)
				lem.append(c + Vector2(cos(t) / d, sin(t) * cos(t) / d) * 0.27 * s)
			n.draw_polyline(lem, Color(1, 1, 1), 0.07 * s)
		"gear":   # 톱니바퀴 (설정)
			var g := Color(0.62, 0.64, 0.70)
			for pass_i in 2:
				var col := ink if pass_i == 0 else g
				var grow := 0.045 * s if pass_i == 0 else 0.0
				for k in 8:
					n.draw_set_transform_matrix(Transform2D(k * PI / 4.0, c))
					n.draw_rect(Rect2(Vector2(-0.075 * s - grow, -0.42 * s - grow), Vector2(0.15 * s + grow * 2.0, 0.2 * s)), col)
				n.draw_set_transform_matrix(Transform2D.IDENTITY)
				n.draw_circle(c, 0.3 * s + grow, col)
			n.draw_circle(c, 0.13 * s, ink)
			n.draw_circle(c, 0.09 * s, Color(0.3, 0.32, 0.36))
		"enemy":   # 빨간 동그라미에 졸병 (새 적)
			n.draw_circle(c, s * 0.44, ink)
			n.draw_circle(c, s * 0.39, Color(0.86, 0.2, 0.18))
			n.draw_circle(c + Vector2(0, -0.12) * s, 0.12 * s, Color(1, 1, 1))
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.08, 0.0) * s, c + Vector2(0.08, 0.0) * s, c + Vector2(0.19, 0.26) * s, c + Vector2(-0.19, 0.26) * s]), Color(1, 1, 1))
		"pause":   # 일시정지: 어두운 막대 둘 (밝은 버튼 위)
			for dx in [-0.17, 0.07]:
				n.draw_rect(Rect2(c + Vector2(dx, -0.28) * s, Vector2(0.10, 0.56) * s), Color(0.26, 0.16, 0.07))
		"hall":   # 성 (회관): 양쪽 망루 + 가운데 건물 + 파란 지붕 + 문
			var stone := Color(0.82, 0.82, 0.86)
			var parts := [Rect2(-0.40, -0.18, 0.22, 0.56), Rect2(0.18, -0.18, 0.22, 0.56), Rect2(-0.20, 0.0, 0.40, 0.38),
					Rect2(-0.40, -0.26, 0.06, 0.1), Rect2(-0.24, -0.26, 0.06, 0.1), Rect2(0.18, -0.26, 0.06, 0.1), Rect2(0.34, -0.26, 0.06, 0.1)]
			var roof := PackedVector2Array([c + Vector2(-0.16, 0.02) * s, c + Vector2(0, -0.40) * s, c + Vector2(0.16, 0.02) * s])
			for r in parts:
				n.draw_rect(Rect2(c + (r.position - Vector2(0.035, 0.035)) * s, (r.size + Vector2(0.07, 0.07)) * s), ink)
			n.draw_colored_polygon(_grow(roof, c + Vector2(0, -0.12) * s, s * 0.05), ink)
			for r in parts:
				n.draw_rect(Rect2(c + r.position * s, r.size * s), stone)
			n.draw_colored_polygon(roof, Color(0.3, 0.5, 0.95))
			n.draw_rect(Rect2(c + Vector2(-0.08, 0.16) * s, Vector2(0.16, 0.22) * s), Color(0.45, 0.28, 0.15))
		"rain":   # 화살비 (v0.14.0): 비스듬히 내리꽂히는 화살 셋
			var d := Vector2(0.34, 0.94).normalized()
			var side := Vector2(-d.y, d.x)
			for pass_ink in [true, false]:
				for tip in [Vector2(-0.16, 0.24), Vector2(0.13, 0.42), Vector2(0.37, 0.20)]:
					var g := 0.05 if pass_ink else 0.0
					var a: Vector2 = c + (tip - d * 0.50) * s
					var b: Vector2 = c + (tip - d * 0.14) * s
					var end: Vector2 = c + (tip + d * g * 1.6) * s
					n.draw_line(a - d * g * s, b, ink if pass_ink else Color(0.80, 0.56, 0.32), (0.075 + g * 2.0) * s)
					n.draw_colored_polygon(PackedVector2Array([end, c + (tip - d * (0.22 + g) + side * (0.125 + g * 1.5)) * s, c + (tip - d * (0.22 + g) - side * (0.125 + g * 1.5)) * s]), ink if pass_ink else Color(0.90, 0.93, 1.0))
					for sgn in [-1.0, 1.0]:   # 깃
						var f0 := a + d * 0.03 * s
						n.draw_line(f0, f0 + (side * sgn * 0.11 - d * 0.10) * s, ink if pass_ink else Color(0.35, 0.62, 1.0), (0.065 + g * 2.0) * s)
		"dragon":   # 드래곤 얼굴 (v0.20.0): 금색 뿔 + 파란 얼굴 + 흰 눈 + 크림색 주둥이
			for sgn in [-1.0, 1.0]:
				var horn := PackedVector2Array([c + Vector2(0.14 * sgn, -0.18) * s, c + Vector2(0.34 * sgn, -0.46) * s, c + Vector2(0.34 * sgn, -0.10) * s])
				n.draw_colored_polygon(_grow(horn, c + Vector2(0.27 * sgn, -0.25) * s, s * 0.06), ink)
				n.draw_colored_polygon(horn, Color(1.0, 0.76, 0.18))
				var ear := PackedVector2Array([c + Vector2(0.30 * sgn, -0.06) * s, c + Vector2(0.47 * sgn, -0.02) * s, c + Vector2(0.30 * sgn, 0.16) * s])
				n.draw_colored_polygon(_grow(ear, c + Vector2(0.36 * sgn, 0.03) * s, s * 0.05), ink)
				n.draw_colored_polygon(ear, Color(0.45, 0.75, 1.0))
			var face := Rect2(c + Vector2(-0.31, -0.24) * s, Vector2(0.62, 0.46) * s)
			var snout := Rect2(c + Vector2(-0.23, 0.08) * s, Vector2(0.46, 0.34) * s)
			n.draw_rect(face.grow(s * 0.045), ink)
			n.draw_rect(snout.grow(s * 0.045), ink)
			n.draw_rect(face, Color(0.20, 0.52, 0.95))
			n.draw_rect(snout, Color(1.0, 0.88, 0.58))
			for sgn in [-1.0, 1.0]:
				n.draw_rect(Rect2(c + Vector2(0.16 * sgn - 0.075, -0.14) * s, Vector2(0.15, 0.17) * s), Color(1, 1, 1))
				n.draw_rect(Rect2(c + Vector2(0.14 * sgn - 0.04, -0.10) * s, Vector2(0.08, 0.13) * s), ink)
				n.draw_rect(Rect2(c + Vector2(0.10 * sgn - 0.03, 0.15) * s, Vector2(0.06, 0.07) * s), ink)
			n.draw_rect(Rect2(c + Vector2(-0.15, 0.30) * s, Vector2(0.30, 0.045) * s), ink)
		"house":   # 집: 빨간 지붕 + 벽 + 문
			var roof := PackedVector2Array([c + Vector2(-0.40, 0.0) * s, c + Vector2(0, -0.36) * s, c + Vector2(0.40, 0.0) * s])
			var wall := Rect2(c + Vector2(-0.28, -0.04) * s, Vector2(0.56, 0.40) * s)
			n.draw_rect(wall.grow(s * 0.04), ink)
			n.draw_colored_polygon(_grow(roof, c + Vector2(0, -0.12) * s, s * 0.06), ink)
			n.draw_rect(wall, Color(0.96, 0.88, 0.70))
			n.draw_colored_polygon(roof, Color(0.85, 0.3, 0.2))
			n.draw_rect(Rect2(c + Vector2(-0.08, 0.14) * s, Vector2(0.16, 0.22) * s), Color(0.5, 0.3, 0.15))
		"crown":   # 왕관 (v0.90 왕 꾸미기): 뾰족 셋 + 띠, 끝에 작은 구슬
			var top := PackedVector2Array([c + Vector2(-0.36, 0.22) * s, c + Vector2(-0.38, -0.22) * s, c + Vector2(-0.18, 0.0) * s,
					c + Vector2(0, -0.32) * s, c + Vector2(0.18, 0.0) * s, c + Vector2(0.38, -0.22) * s, c + Vector2(0.36, 0.22) * s])
			var band := Rect2(c + Vector2(-0.36, 0.16) * s, Vector2(0.72, 0.16) * s)
			n.draw_colored_polygon(_grow(top, c, s * 0.05), ink)
			n.draw_rect(band.grow(s * 0.045), ink)
			for p in [Vector2(-0.38, -0.22), Vector2(0, -0.32), Vector2(0.38, -0.22)]:
				n.draw_circle(c + p * s, 0.09 * s, ink)
			n.draw_colored_polygon(top, Color(1.0, 0.80, 0.2))
			n.draw_rect(band, Color(0.92, 0.62, 0.12))
			for p in [Vector2(-0.38, -0.22), Vector2(0, -0.32), Vector2(0.38, -0.22)]:
				n.draw_circle(c + p * s, 0.055 * s, Color(1.0, 0.92, 0.55))
		"trophy":   # 트로피 (v0.11.0 업적): 금 잔 + 양쪽 손잡이 + 기둥 + 받침
			var cup := PackedVector2Array([c + Vector2(-0.27, -0.36) * s, c + Vector2(0.27, -0.36) * s, c + Vector2(0.22, -0.08) * s,
					c + Vector2(0.10, 0.06) * s, c + Vector2(-0.10, 0.06) * s, c + Vector2(-0.22, -0.08) * s])
			var stem := Rect2(c + Vector2(-0.06, 0.04) * s, Vector2(0.12, 0.18) * s)
			var base := Rect2(c + Vector2(-0.24, 0.22) * s, Vector2(0.48, 0.14) * s)
			for side in [-1.0, 1.0]:
				n.draw_arc(c + Vector2(side * 0.27, -0.2) * s, 0.12 * s, 0, TAU, 24, ink, 0.12 * s)
			n.draw_colored_polygon(_grow(cup, c + Vector2(0, -0.15) * s, s * 0.05), ink)
			n.draw_rect(stem.grow(s * 0.045), ink)
			n.draw_rect(base.grow(s * 0.045), ink)
			for side in [-1.0, 1.0]:
				n.draw_arc(c + Vector2(side * 0.27, -0.2) * s, 0.12 * s, 0, TAU, 24, Color(0.92, 0.62, 0.12), 0.05 * s)
			n.draw_colored_polygon(cup, Color(1.0, 0.80, 0.2))
			n.draw_rect(stem, Color(0.92, 0.62, 0.12))
			n.draw_rect(base, Color(0.92, 0.62, 0.12))
			n.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.19, -0.32) * s, c + Vector2(-0.10, -0.32) * s, c + Vector2(-0.11, -0.10) * s, c + Vector2(-0.16, -0.12) * s]), Color(1.0, 0.92, 0.55))
		"pip":   # 강화 단계 점: 흰 동그라미 (bbcode color로 금색·흐린 색을 입힌다)
			n.draw_circle(c, s * 0.42, ink)
			n.draw_circle(c, s * 0.30, Color(1, 1, 1))
	if key.begins_with("up_"):   # 왕 강화 (v0.53): 파란 동그라미(파랑 = 우리 편) + 흰 기호
		n.draw_circle(c, s * 0.46, ink)
		n.draw_circle(c, s * 0.41, Color(0.26, 0.48, 0.88))
		n.draw_arc(c, s * 0.37, 0, TAU, 48, Color(1, 1, 1, 0.25), s * 0.03)
		n.draw_set_transform_matrix(Transform2D(0.0, c))
		_draw_up_symbol(n, key.substr(3), s, ink)
		n.draw_set_transform_matrix(Transform2D.IDENTITY)


## 왕 강화 아이콘 안의 기호. 가운데가 (0, 0), 한 변 s
func _draw_up_symbol(n: Node2D, sym: String, s: float, ink: Color) -> void:
	var white := Color(1, 1, 1)
	var pts := func(list: Array) -> PackedVector2Array:
		var p := PackedVector2Array()
		for v in list:
			p.append(Vector2(v[0], v[1]) * s)
		return p
	match sym:
		"hits":   # 한 번에 여러 마리: 칼 + 휘두른 자국
			n.draw_arc(Vector2(0.02, 0.04) * s, 0.27 * s, deg_to_rad(190), deg_to_rad(330), 24, Color(1, 1, 1, 0.55), 0.06 * s)
			n.draw_set_transform_matrix(Transform2D(PI / 4.0, Vector2(s, s) * 0.5 + Vector2(0.02, 0.06) * s))
			n.draw_colored_polygon(pts.call([[-0.05, 0.06], [-0.05, -0.2], [0, -0.27], [0.05, -0.2], [0.05, 0.06]]), white)
			n.draw_rect(Rect2(Vector2(-0.13, 0.05) * s, Vector2(0.26, 0.06) * s), Color(1, 0.85, 0.4))
			n.draw_rect(Rect2(Vector2(-0.035, 0.11) * s, Vector2(0.07, 0.14) * s), Color(0.55, 0.32, 0.15))
		"speed":   # 이동 속도: 장화 + 뒤쪽 바람 줄
			for k in 3:
				var y := -0.12 + k * 0.12
				n.draw_line(Vector2(-0.33, y) * s, Vector2(-0.17, y) * s, Color(1, 1, 1, 0.8), 0.045 * s)
			n.draw_colored_polygon(pts.call([[-0.08, -0.27], [0.1, -0.27], [0.1, 0.04], [0.3, 0.11], [0.3, 0.25], [-0.08, 0.25]]), white)
			n.draw_rect(Rect2(Vector2(-0.08, -0.2) * s, Vector2(0.18, 0.05) * s), Color(0.55, 0.32, 0.15))
		"pay":   # 결제 속도: 아래 화살표 + 금화 (칸에 돈이 빨리 들어간다)
			n.draw_circle(Vector2(0, 0.15) * s, 0.17 * s, ink)
			n.draw_circle(Vector2(0, 0.15) * s, 0.13 * s, Color(1.0, 0.78, 0.18))
			n.draw_rect(Rect2(Vector2(-0.045, -0.32) * s, Vector2(0.09, 0.17) * s), white)
			n.draw_colored_polygon(pts.call([[-0.14, -0.16], [0.14, -0.16], [0, -0.03]]), white)
		"knight":   # 기사: 투구 + 빨간 깃털
			n.draw_colored_polygon(pts.call([[0.0, -0.2], [0.08, -0.34], [0.2, -0.3], [0.1, -0.18]]), Color(0.9, 0.3, 0.25))
			n.draw_circle(Vector2(0, -0.04) * s, 0.2 * s, white)
			n.draw_rect(Rect2(Vector2(-0.2, -0.04) * s, Vector2(0.4, 0.3) * s), white)
			n.draw_rect(Rect2(Vector2(-0.15, 0.03) * s, Vector2(0.3, 0.055) * s), ink)
			n.draw_rect(Rect2(Vector2(-0.025, 0.03) * s, Vector2(0.05, 0.17) * s), ink)
		"magnet":   # 코인 끌어오기: 말굽자석 (빨간 몸 + 흰 끝)
			var red := Color(0.92, 0.28, 0.25)
			n.draw_arc(Vector2(0, 0.02) * s, 0.17 * s, 0.0, PI, 24, red, 0.13 * s)
			for dx in [-0.235, 0.105]:
				n.draw_rect(Rect2(Vector2(dx, -0.18) * s, Vector2(0.13, 0.2) * s), red)
				n.draw_rect(Rect2(Vector2(dx, -0.29) * s, Vector2(0.13, 0.11) * s), white)


## 탑 아이콘 안의 기호. 가운데가 (0, 0), 한 변 s. 기호 이름은 stages.gd TOWERS의 icon
func _draw_symbol(n: Node2D, sym: String, s: float, ink: Color) -> void:
	var white := Color(1, 1, 1)
	var pts := func(list: Array) -> PackedVector2Array:
		var p := PackedVector2Array()
		for v in list:
			p.append(Vector2(v[0], v[1]) * s)
		return p
	match sym:
		"arrow":   # 비스듬한 화살
			n.draw_set_transform_matrix(Transform2D(PI / 4.0, Vector2(s, s) * 0.5))
			n.draw_rect(Rect2(-0.03 * s, -0.14 * s, 0.06 * s, 0.42 * s), white)
			n.draw_colored_polygon(pts.call([[0, -0.33], [0.12, -0.12], [-0.12, -0.12]]), white)
			n.draw_colored_polygon(pts.call([[-0.03, 0.14], [-0.13, 0.22], [-0.13, 0.32], [-0.03, 0.24]]), Color(1.0, 0.55, 0.5))
			n.draw_colored_polygon(pts.call([[0.03, 0.14], [0.13, 0.22], [0.13, 0.32], [0.03, 0.24]]), Color(1.0, 0.55, 0.5))
		"bomb":   # 심지 달린 포탄
			n.draw_line(Vector2(0.1, -0.12) * s, Vector2(0.2, -0.24) * s, Color(0.75, 0.6, 0.4), 0.05 * s)
			n.draw_colored_polygon(_star_points(Vector2(0.22, -0.26) * s, 0.1 * s, 0.04 * s), Color(1.0, 0.85, 0.3))
			n.draw_circle(Vector2(-0.03, 0.05) * s, 0.24 * s, white)
			n.draw_circle(Vector2(-0.03, 0.05) * s, 0.2 * s, Color(0.12, 0.12, 0.15))
			n.draw_circle(Vector2(-0.1, -0.02) * s, 0.05 * s, Color(1, 1, 1, 0.7))
		"flame":   # 불꽃: 바깥 주황 + 안쪽 노랑
			var outer: Array = [[0, -0.33], [0.1, -0.17], [0.2, -0.03], [0.22, 0.12], [0.14, 0.25], [0, 0.29], [-0.14, 0.25], [-0.22, 0.12], [-0.19, -0.05], [-0.1, 0.03], [-0.07, -0.15]]
			n.draw_colored_polygon(pts.call(outer), Color(1.0, 0.82, 0.25))
			var inner: Array = []
			for v in outer:
				inner.append([v[0] * 0.55, 0.12 + (v[1] - 0.12) * 0.55])
			n.draw_colored_polygon(pts.call(inner), Color(1.0, 0.98, 0.8))
		"snow":   # 눈꽃: 6갈래 + 가지
			for i in 6:
				var a := i * PI / 3.0 - PI / 2.0
				var d := Vector2(cos(a), sin(a))
				n.draw_line(Vector2.ZERO, d * 0.3 * s, white, 0.055 * s)
				var m := d * 0.18 * s
				for side in [-1.0, 1.0]:
					n.draw_line(m, m + d.rotated(side * PI / 3.0) * 0.09 * s, white, 0.045 * s)
			n.draw_circle(Vector2.ZERO, 0.06 * s, white)
		"rock":   # 날아가는 바위 + 뒤쪽 바람 줄
			for k in 3:
				var y := (-0.02 + k * 0.1) * s
				n.draw_line(Vector2(-0.32 * s + k * 0.03 * s, y + 0.08 * s), Vector2(-0.12 * s, y), Color(1, 1, 1, 0.8), 0.04 * s)
			var rock: PackedVector2Array = pts.call([[0.02, -0.12], [0.16, -0.2], [0.28, -0.08], [0.27, 0.1], [0.13, 0.2], [-0.03, 0.12], [-0.06, -0.02]])
			n.draw_colored_polygon(_grow(rock, Vector2(0.11, -0.02) * s, 0.04 * s), ink)
			n.draw_colored_polygon(rock, Color(0.82, 0.78, 0.72))
			n.draw_line(Vector2(0.1, -0.08) * s, Vector2(0.17, 0.04) * s, Color(0.55, 0.5, 0.45), 0.03 * s)
		"bolt":   # 번개
			var bolt: PackedVector2Array = pts.call([[0.07, -0.33], [-0.17, 0.04], [-0.01, 0.04], [-0.09, 0.33], [0.18, -0.07], [0.02, -0.07], [0.12, -0.33]])
			n.draw_colored_polygon(bolt, Color(1.0, 0.93, 0.35))
		"bag":   # 돈주머니: 둥근 몸통 + 끈으로 묶은 목 + 벌어진 윗부분 + 동전 무늬
			var cloth := Color(0.88, 0.66, 0.38)
			var body := Vector2(0, 0.1) * s
			var top: PackedVector2Array = pts.call([[-0.07, -0.13], [-0.18, -0.28], [-0.05, -0.23], [0, -0.29], [0.05, -0.23], [0.18, -0.28], [0.07, -0.13]])
			var neck := Rect2(Vector2(-0.09, -0.14) * s, Vector2(0.18, 0.12) * s)
			n.draw_circle(body, 0.255 * s, ink)
			n.draw_colored_polygon(_grow(top, Vector2(0, -0.2) * s, 0.04 * s), ink)
			n.draw_rect(neck.grow(0.035 * s), ink)
			n.draw_circle(body, 0.215 * s, cloth)
			n.draw_rect(neck, cloth)
			n.draw_colored_polygon(top, cloth)
			n.draw_rect(Rect2(Vector2(-0.11, -0.13) * s, Vector2(0.22, 0.05) * s), Color(0.55, 0.3, 0.12))
			n.draw_circle(body + Vector2(0, 0.02) * s, 0.1 * s, Color(0.7, 0.45, 0.08))
			n.draw_circle(body + Vector2(0, 0.01) * s, 0.085 * s, Color(1.0, 0.82, 0.22))
		"shield":   # 방패 + 금빛 V 띠 (빨간 십자는 적십자 표장이라 쓰지 않는다)
			var sh: PackedVector2Array = pts.call([[-0.22, -0.26], [0.22, -0.26], [0.22, 0.02], [0.14, 0.18], [0, 0.3], [-0.14, 0.18], [-0.22, 0.02]])
			n.draw_colored_polygon(sh, white)
			n.draw_colored_polygon(pts.call([[-0.22, -0.12], [0, 0.06], [0.22, -0.12], [0.22, 0.0], [0, 0.18], [-0.22, 0.0]]), Color(1.0, 0.78, 0.2))


func _star_points(c: Vector2, r_out: float, r_in: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 10:
		var a := -PI / 2.0 + i * PI / 5.0
		p.append(c + Vector2(cos(a), sin(a)) * (r_out if i % 2 == 0 else r_in))
	return p


## 테두리용: 다각형을 가운데에서 바깥으로 d만큼 키운다 (볼록하지 않아도 대충 맞는다)
func _grow(p: PackedVector2Array, c: Vector2, d: float) -> PackedVector2Array:
	var q := PackedVector2Array()
	for v in p:
		q.append(v + (v - c).normalized() * d)
	return q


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
	_gallery_towers_later(o)   # 탑은 화면이 그려지기 시작하고 1초 뒤에 짓는다 (짓는 연출을 --shotwait=1.2 쯤으로 찍어 보려고)
	var kinds: Array = Data.UNITS.keys()
	for i in kinds.size():
		var n := MeshInstance3D.new()
		n.mesh = unit_meshes[kinds[i]]
		n.scale = Data.UNITS[kinds[i]].shape * 1.6
		n.position = o + Vector3(-6 + i * 2.2, 0.35 * 1.6, 8)
		add_child(n)
	var b := _boss_model()
	b.scale = Vector3.ONE * 4.0
	b.position = o + Vector3(3.5, 0.35 * 4.0, 8)
	add_child(b)
	_play_anim(b.get_node("model"), "Walking_A")
	var s := MeshInstance3D.new()
	s.mesh = mesh_soldier
	s.scale = Vector3.ONE * 1.6
	s.position = o + Vector3(7, 0.56, 8)
	add_child(s)
	king.position = o + Vector3(-3.0, 0, 12)
	_drop_pickup(o, "hourglass")
	pickups.back().node.position = o + Vector3(4.0, 1.0, 12)   # 진열용: 맵 범위 밖이라 직접 옮긴다
	_drop_pickup(o, "torch")
	pickups.back().node.position = o + Vector3(7.0, 1.0, 12)
	var kn := _knight_model()
	kn.position = o + Vector3(1.0, 0.8, 12)
	add_child(kn)
	_play_anim(kn, "Idle")
	for tier in FENCE_STYLES.size():   # 울타리 3등급
		add_child(_fence_segment(o + Vector3(-9, 0, 14.5 + tier * 1.6), o + Vector3(-4, 0, 14.5 + tier * 1.6), tier + 1))
	cam.position = o + Vector3(0, 20, 22)
	cam.look_at(o + Vector3(0, 0, 2), Vector3.UP)
	for k in HOUSE_MODELS.size():   # v0.66: 집 3종 (Kenney 조립)
		var h := _village_model(HOUSE_MODELS[k], 2.0)
		h.scale = Vector3.ONE * 1.3
		h.position = o + Vector3(10 + k * 3.6, 0, 13)
		h.rotation.y = -0.5
		add_child(h)
	for arg in OS.get_cmdline_user_args():   # v0.71: --kingat=x:z 왕을 진열장의 그 자리로 (o 기준, 탑 뒤 투시 확인용)
		if arg.begins_with("--kingat="):
			var kz := arg.trim_prefix("--kingat=").split(":")
			king.position = o + Vector3(float(kz[0]), 0, float(kz[1]))
			king.rotation.y = 0.6
	for arg in OS.get_cmdline_user_args():   # v0.66: --galcam=x:z 진열장의 그 자리를 가까이 (o 기준)
		if arg.begins_with("--galcam="):
			var xz := arg.trim_prefix("--galcam=").split(":")
			var at := o + Vector3(float(xz[0]), 0.5, float(xz[1]))
			cam.position = at + Vector3(0, 9, 11)
			cam.look_at(at, Vector3.UP)
	if "--villagecam" in OS.get_cmdline_user_args():   # v0.66: 집·울타리를 가까이
		cam.position = o + Vector3(13, 8, 21)
		cam.look_at(o + Vector3(13, 0.8, 13), Vector3.UP)
	if "--kinglooks" in OS.get_cmdline_user_args():   # v0.90: 왕 겉모습 전부를 한 줄로 (어려움 3단계 보상 확인용)
		for i in KING_LOOKS.size():
			var km := _king_model(i)
			km.position = o + Vector3(3.0 - 3.0 * (i % 3), 0, -9.0 + 2.6 * (i / 3))   # 세 개씩 두 줄 (진열장 앞 빈 풀밭)
			km.rotation.y = 0.9   # 등을 비스듬히 보여 망토와 관이 같이 보이게
			add_child(km)
			_play_anim(km, "Idle")
		king.position = o + Vector3(-12, 0, 0)   # 판의 왕은 비킨다
		cam.position = o + Vector3(0, 6.0, -15.0)
		cam.look_at(o + Vector3(0, 0.9, -7.6), Vector3.UP)
	if "--kingcam" in OS.get_cmdline_user_args():   # v0.65: 왕·기사를 가까이 (왕 다듬기 확인용)
		cam.position = king.position + Vector3(2.0, 4.5, 6.5)
		cam.look_at(king.position + Vector3(2.0, 1.0, 0), Vector3.UP)


## 첫 화면은 셰이더를 만드느라 한 프레임이 몇 초 걸린다. 몇 프레임 지난 뒤부터 1초를 센다
func _gallery_towers_later(o: Vector3) -> void:
	for i in 5:
		await get_tree().process_frame
	await get_tree().create_timer(1.0, true, false, true).timeout
	_gallery_towers(o)


## 진열용 탑: 종류마다 1·2·3단계 (2·3단계는 지은 뒤 바로 강화하므로 새 층이 올라오는 연출이 보인다)
func _gallery_towers(o: Vector3) -> void:
	var types: Array = Data.TOWERS.keys()
	for i in types.size():
		for lv in 3:
			var t := _build_tower(o + Vector3(-9 + i * 4.5, 0, -6 + lv * 4.5), types[i], 10)
			for k in lv:
				_upgrade_tower(t)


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
		elif arg.begins_with("--safetop="):   # v0.98: 노치 흉내
			test_safe_top = float(arg.substr(10))
		elif arg == "--powersave":   # v0.98: 절전 켠 화면 확인
			power_save = true
		elif arg == "--quit":
			test_quit = true
		elif arg.begins_with("--upgrades="):
			test_upgrades = int(arg.substr(11))
		elif arg.begins_with("--fakeupdate="):   # 새 버전 안내 창 보기 (v0.17.0)
			update_code = int(arg.substr(13))
		elif arg.begins_with("--page="):
			menu_page = arg.substr(7)
		elif arg.begins_with("--giveupat="):
			test_give_up_at = float(arg.substr(11))
		elif arg.begins_with("--shotat="):
			test_shot_at = float(arg.substr(9))
		elif arg.begins_with("--shot="):
			test_shot_path = arg.substr(7)
			if not Array(OS.get_cmdline_user_args()).any(func(a): return str(a).begins_with("--shotat=")):
				_take_screenshot_later(test_shot_path)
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
		elif arg.begins_with("--gems="):   # v0.13.7 시험: 판이 끝날 때 갖고 있던 보석 (진 화면의 강화 안내 확인)
			test_gems = int(arg.substr(7))
		elif arg.begins_with("--perk="):   # v0.21.0 시험: 끝없는 판에서 봇이 늘 받는 카드
			test_perk = arg.substr(7)
		elif arg.begins_with("--branch="):   # v0.76 시험: 봇이 고를 강화 갈래 번호 (0 왼쪽, 1 오른쪽)
			test_branch = int(arg.substr(9))
		elif arg.begins_with("--camat="):
			var cv := arg.substr(8).split(":")
			test_cam_at = Vector3(float(cv[0]), 0, float(cv[1]))
			test_cam_on = true
		elif arg.begins_with("--weekly="):   # v0.25.0: 주간 도전 n주째 규칙으로 (n = WEEKLY 순서)
			test_week = int(arg.substr(9))
			weekly = true
			endless = true
			start = _stage_index(str(_weekly_def().stage))
		elif arg == "--endless":
			endless = true
		elif arg.begins_with("--end="):
			var ev := arg.substr(6).split(":")
			test_end_won = ev[0] == "win"
			test_end_at = float(ev[1])
		elif arg.begins_with("--art="):
			test_art = arg.substr(6)
		elif arg == "--hard":
			hard = true
		elif arg.begins_with("--tier="):
			hard_tier = clampi(int(arg.substr(7)), 1, 3)
		elif arg.begins_with("--king="):   # v0.27.0 봇·화면 시험: 왕 종류 (산 것으로 친다)
			king_kind = arg.substr(7)
			kings_bought[king_kind] = true
		elif arg.begins_with("--knightlook="):   # v0.28.0 화면 시험: 기사 겉모습
			knight_look = clampi(int(arg.substr(13)), 0, KNIGHT_LOOKS.size() - 1)
		elif arg.begins_with("--kinglook="):
			king_look = clampi(int(arg.substr(11)), 0, KING_LOOKS.size() - 1)
		elif arg == "--perf":
			test_perf = true
		elif arg == "--validate":
			_validate_stages()
			get_tree().quit()
	if start >= 0:
		test_mode = true
		current_stage = clampi(start, 0, Data.STAGES.size() - 1)
		show_menu = false


## 플레이 스토어에 새 버전이 나왔는지 물어본다 (v0.17.0, 준기님). 켤 때 한 번, 플레이에서 받은 앱(AAB, 기능 표시 "play")에서만.
## 구글이 승인해서 이 폰이 실제로 받을 수 있는 버전만 알려 준다. 답이 오면 홈 화면에 안내 창을 띄운다 (_show_update)
func _check_update() -> void:
	if not update_asked:
		update_asked = true
		_ask_update()
	if update_checker == null:
		return
	for i in 20:   # 최대 10초 기다린다. 그사이 판을 시작하면 다음에 홈에 올 때 이어서 본다
		await get_tree().create_timer(0.5).timeout
		var got: Variant = update_checker.call("result") if update_checker != null else 0
		if got != null and int(got) < 0:
			continue
		update_checker = null
		if got != null and int(got) > VERSION_CODE:
			update_code = int(got)
		break
	if _should_show_update() and menu_page == "stages" and not menu_popup and nickname != "":
		_show_menu_page("stages", menu_world)   # 홈을 보고 있으면 바로, 아니면 다음에 홈에 올 때


## 자바 쪽에 확인을 시킨다. 부르는 동안만 표시 파일을 두어, 혹시 여기서 게임이 꺼지면 이 버전에서는 다시 부르지 않는다
func _ask_update() -> void:
	if not OS.has_feature("play") or not Engine.has_singleton("AndroidRuntime"):
		return
	if FileAccess.file_exists(UPDATE_FLAG_PATH) and FileAccess.get_file_as_string(UPDATE_FLAG_PATH) == str(VERSION_CODE):
		return
	var flag := FileAccess.open(UPDATE_FLAG_PATH, FileAccess.WRITE)
	if flag == null:
		return
	flag.store_string(str(VERSION_CODE))
	flag.close()
	var checker: Object = JavaClassWrapper.wrap("com.amesroom.coincastle.UpdateCheck")
	if checker != null:
		checker.call("start", Engine.get_singleton("AndroidRuntime").call("getActivity"))
		checker.call("result")
		update_checker = checker
	DirAccess.remove_absolute(UPDATE_FLAG_PATH)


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
	for i in 5:   # 첫 화면을 그리는 몇 초짜리 프레임은 빼고 센다
		await get_tree().process_frame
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
		var rfp := _rain_pos(s)   # 화살비 칸
		if rfp == Vector3.INF:
			print("  %s: 증원 칸 자리를 못 찾았다" % _stage_id(si))
			problems += 1
		else:
			spots.append(["rain", Vector2(rfp.x, rfp.z)])
		var dgp := _dragon_pos(s)   # 드래곤 칸
		if dgp == Vector3.INF:
			print("  %s: 드래곤 칸 자리를 못 찾았다" % _stage_id(si))
			problems += 1
		else:
			spots.append(["dragon", Vector2(dgp.x, dgp.z)])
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
			if best > PLOT_MAX_FROM_PATH and not spot[0] in ["star", "rate", "rain", "dragon"]:
				print("  %s: %s 칸이 길에서 %.1f나 떨어져 있다 (%.1f 이하로)" % [_stage_id(si), spot[0], best, PLOT_MAX_FROM_PATH])
				problems += 1
			if best < 2.8:
				print("  %s: %s 칸이 길과 %.1f밖에 안 떨어져 있다" % [_stage_id(si), spot[0], best])
				problems += 1
		# 왕 시작 자리가 칸(탑·별·공속·집) 위면 시작하자마자 코인이 빠져나간다 (v0.57, 준기님 폰에서 겪음)
		var ks := _king_start(s)
		for spot in spots + hs.map(func(h): return ["house", Vector2(h.x, h.z)]):
			var kd: float = Vector2(ks.x, ks.z).distance_to(spot[1])
			if kd < KING_START_CLEAR:
				print("  %s: 왕 시작 자리가 %s 칸과 %.1f밖에 안 떨어져 있다 (%.1f 이상)" % [_stage_id(si), spot[0], kd, KING_START_CLEAR])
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
	# v0.89 어려움 사다리: 개수, 단계마다 조건 2개, 조건 이름, 두 번째 금지 탑 없음
	if Data.HARD_TIERS.size() != Data.STAGES.size():
		print("  HARD_TIERS가 %d개, STAGES가 %d개다" % [Data.HARD_TIERS.size(), Data.STAGES.size()])
		problems += 1
	for si in mini(Data.HARD_TIERS.size(), Data.HARD.size()):
		var tiers: Array = Data.HARD_TIERS[si]
		if tiers.size() != 2:
			print("  %s: HARD_TIERS는 [2단계, 3단계] 두 개여야 한다" % _stage_id(si))
			problems += 1
		for add in tiers:
			for key in add:
				if not Data.HARD_RULES.has(key):
					print("  %s: 단계 조건 \"%s\"가 HARD_RULES에 없다" % [_stage_id(si), key])
					problems += 1
				if key == "ban" and Data.HARD[si].has("ban"):
					print("  %s: 금지 탑은 판마다 하나만 (HARD에 이미 있다)" % _stage_id(si))
					problems += 1
	# v0.11.0 업적: 종류 이름, 누적 값 이름, key 겹침, 아이콘
	var ach_kinds := ["cleared", "stars3", "hard_tier", "endless_secs", "stat", "upgrade_max"]
	var ach_keys := {}
	var ach_gems := 0
	for a in Data.ACHIEVEMENTS:
		ach_gems += int(a.gems)
		if not ach_kinds.has(str(a.kind)):
			print("  업적 %s: kind \"%s\"를 모른다" % [a.key, a.kind])
			problems += 1
		if str(a.kind) == "stat" and not Data.ACHIEVE_STATS.has(str(a.get("stat", ""))):
			print("  업적 %s: stat \"%s\"가 ACHIEVE_STATS에 없다" % [a.key, a.get("stat", "")])
			problems += 1
		if ach_keys.has(str(a.key)):
			print("  업적 key \"%s\"가 두 번 있다" % a.key)
			problems += 1
		ach_keys[str(a.key)] = true
		if not ICON_2D.has(str(a.icon)):
			print("  업적 %s: 아이콘 \"%s\"가 ICON_2D에 없다" % [a.key, a.icon])
			problems += 1
	print("ACHIEVEMENTS %d, gems %d" % [Data.ACHIEVEMENTS.size(), ach_gems])
	# v0.25.0 주간 도전: 맵이 있고, 규칙 이름이 HARD_RULES에 있고, only 탑이 있고, 적 구성 키가 아는 것인지
	var spawn_keys := ["row_start", "row_end", "hp_ramp", "hp_start"]
	for kind in Data.UNITS:
		var uk := str(Data.UNITS[kind].get("key", ""))
		if uk != "":
			spawn_keys.append_array([uk + "_from", uk + "_gap", uk + "_count", uk + "_every"])
	for wd in Data.WEEKLY:
		var si := _stage_index(str(wd.stage))
		if (wd.rules as Dictionary).has("king") and str(_king_def(str(wd.rules.king)).key) != str(wd.rules.king):
			print("  주간 %s: 왕 %s가 KINGS에 없다" % [wd.name, wd.rules.king])
			problems += 1
		if si < 0 or si >= Data.STAGES.size():
			print("  주간 %s: 맵 %s가 없다" % [wd.name, wd.stage])
			problems += 1
			continue
		for key in wd.rules:
			if not Data.HARD_RULES.has(key):
				print("  주간 %s: 규칙 %s가 HARD_RULES에 없다" % [wd.name, key])
				problems += 1
		if wd.rules.has("only") and not Data.TOWERS.has(str(wd.rules.only)):
			print("  주간 %s: 탑 %s가 없다" % [wd.name, wd.rules.only])
			problems += 1
		for key in wd.spawn:
			if not key in spawn_keys:
				print("  주간 %s: 적 구성 키 %s를 모른다" % [wd.name, key])
				problems += 1
	print("VALIDATE %d stages, %d problems" % [Data.STAGES.size(), problems])

# ───────────── 저장 ─────────────
func _load_progress() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		device_id = Crypto.new().generate_random_bytes(6).hex_encode()   # 처음 켠 폰: 첫 "켜기" 기록에 번호가 비어 있었다 (v0.21.0)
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
	power_save = bool(cfg.get_value("settings", "power_save", false))
	# v0.44: 음악·효과음 크기. 옛 저장 파일에는 없으므로 가장 큰 값(1)으로 둔다 (옮길 것 없음)
	music_volume = clampf(float(cfg.get_value("settings", "music_volume", 1.0)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("settings", "sfx_volume", 1.0)), 0.0, 1.0)
	# v0.90 왕 겉모습 (옛 파일에는 없다 = 0, 기본 푸른 망토). 열렸는지는 아래 어려움 별을 읽은 뒤에 본다
	# v0.23.0 보석으로 산 겉모습 (옛 파일에는 없다 = 산 것 없음)
	for part in str(cfg.get_value("settings", "looks_bought", "")).split(",", false):
		if part.is_valid_int() and int(part) > 0 and int(part) < KING_LOOKS.size():
			looks_bought[int(part)] = true
	king_look = clampi(int(cfg.get_value("settings", "king_look", 0)), 0, KING_LOOKS.size() - 1)
	for part in str(cfg.get_value("settings", "kings_bought", "")).split(",", false):   # v0.27.0
		kings_bought[part] = true
	king_kind = str(cfg.get_value("settings", "king_kind", "basic"))
	for part in str(cfg.get_value("settings", "knight_looks_bought", "")).split(",", false):   # v0.28.0
		knight_looks_bought[int(part)] = true
	knight_look = clampi(int(cfg.get_value("settings", "knight_look", 0)), 0, KNIGHT_LOOKS.size() - 1)
	if knight_look > 0 and not knight_looks_bought.has(knight_look):
		knight_look = 0
	if not _king_owned(king_kind):
		king_kind = "basic"
	test_unlock = bool(cfg.get_value("settings", "test_unlock", false))
	upgrade_tip = bool(cfg.get_value("settings", "upgrade_tip", false))
	news_seen = int(cfg.get_value("settings", "news_seen", 0))
	open_logged = str(cfg.get_value("settings", "open_logged", ""))
	coin_tip = bool(cfg.get_value("settings", "coin_tip", false))
	daily_day = str(cfg.get_value("settings", "daily_day", ""))
	daily_hard_day = str(cfg.get_value("settings", "daily_hard_day", ""))
	nickname = str(cfg.get_value("settings", "nickname", ""))   # v0.97부터. 옛 파일에는 없다 (= 처음 켤 때 묻는다)
	device_id = str(cfg.get_value("meta", "device_id", ""))
	if device_id == "":   # 전역 난수를 건드리지 않게 Crypto로 만든다 (--seed 판이 안 바뀐다)
		device_id = Crypto.new().generate_random_bytes(6).hex_encode()
		_save_progress()
	if cfg.has_section("weekly"):   # v0.25.0. 옛 파일에는 없다
		for k in cfg.get_section_keys("weekly"):
			weekly_best[int(k)] = int(cfg.get_value("weekly", k, 0))
	for i in Data.STAGES.size():
		var best := int(cfg.get_value("endless", str(i), 0))
		if best > 0:
			endless_best[i] = best
	for i in Data.STAGES.size():
		var hs := clampi(int(cfg.get_value("hard", str(i), 0)), 0, 3)   # v0.31부터. 옛 파일에는 없다 (= 안 깸)
		if hs > 0:
			hard_stars[i] = hs
		for t in [2, 3]:   # v0.89: 어려움 2·3단계 (옛 파일에는 없다 = 안 깸)
			var ts := clampi(int(cfg.get_value("hard_t%d" % t, str(i), 0)), 0, 3)
			if ts > 0:
				hard_tier_stars[t][i] = ts
	# v0.11.0 업적: 누적 값과 받은 업적 (옛 파일에는 없다 = 0·안 받음)
	for key in Data.ACHIEVE_STATS:
		var v := int(cfg.get_value("stats", key, 0))
		if v > 0:
			achieve_stats[key] = v
	for a in Data.ACHIEVEMENTS:
		if bool(cfg.get_value("achieve", str(a.key), false)):
			achieve_claimed[str(a.key)] = true
	if not _king_look_open(king_look):   # v0.90: 안 열린 겉모습이면 기본으로
		king_look = 0
	for part in str(cfg.get_value("settings", "king_looks_worn", "")).split(",", false):   # v0.28.2
		var kv := part.split(":")
		if kv.size() == 2 and _king_look_open(clampi(int(kv[1]), 0, KING_LOOKS.size() - 1)):
			king_looks_worn[kv[0]] = clampi(int(kv[1]), 0, KING_LOOKS.size() - 1)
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
	cfg.set_value("settings", "power_save", power_save)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "king_look", king_look)
	cfg.set_value("settings", "looks_bought", ",".join(looks_bought.keys().map(func(k): return str(k))))
	cfg.set_value("settings", "king_kind", king_kind)
	cfg.set_value("settings", "kings_bought", ",".join(kings_bought.keys()))
	cfg.set_value("settings", "knight_look", knight_look)
	var worn: Array = []
	for k in king_looks_worn:
		worn.append("%s:%d" % [k, int(king_looks_worn[k])])
	cfg.set_value("settings", "king_looks_worn", ",".join(worn))
	cfg.set_value("settings", "knight_looks_bought", ",".join(knight_looks_bought.keys().map(func(k): return str(k))))
	cfg.set_value("settings", "nickname", nickname)
	cfg.set_value("settings", "test_unlock", test_unlock)
	cfg.set_value("settings", "upgrade_tip", upgrade_tip)
	cfg.set_value("settings", "news_seen", news_seen)
	cfg.set_value("settings", "open_logged", open_logged)
	cfg.set_value("settings", "coin_tip", coin_tip)
	cfg.set_value("settings", "daily_day", daily_day)
	cfg.set_value("settings", "daily_hard_day", daily_hard_day)
	cfg.set_value("meta", "device_id", device_id)
	for i in endless_best:
		cfg.set_value("endless", str(i), endless_best[i])
	for w in weekly_best:   # v0.25.0
		cfg.set_value("weekly", str(w), weekly_best[w])
	for i in stars:
		if int(stars[i]) > 0:
			cfg.set_value("stars", str(i), stars[i])
	for i in hard_stars:
		cfg.set_value("hard", str(i), hard_stars[i])
	for t in [2, 3]:
		for i in hard_tier_stars[t]:
			cfg.set_value("hard_t%d" % t, str(i), hard_tier_stars[t][i])
	for key in upgrades:
		cfg.set_value("upgrades", key, upgrades[key])
	for key in achieve_stats:
		cfg.set_value("stats", key, achieve_stats[key])
	for key in achieve_claimed:
		cfg.set_value("achieve", key, true)
	cfg.save(SAVE_PATH)
	CloudSave.update(cfg.encode_to_text(), _cloud_progress())   # v0.31.0 클라우드 저장


# ───────────── 화면 전환 ─────────────
func _start_stage(index: int) -> void:
	get_tree().paused = false
	current_stage = index
	show_menu = false
	get_tree().reload_current_scene()


func _go_menu() -> void:
	get_tree().paused = false
	show_menu = true
	menu_pick = -1   # 홈에 오면 이 월드에서 다음에 할 판을 다시 저절로 고른다 (v0.52)
	menu_page = "stages"
	menu_world = current_stage / Data.STAGES_PER_WORLD
	get_tree().reload_current_scene()


## 테스트용 (홈 버전 글자 5번 탭). 판을 다 열고, 강화를 끝까지 살 만큼 보석을 채운다 (v0.9.3). 공개 출시 전에 버튼째 뺀다
func _unlock_all() -> void:
	cleared = Data.STAGES.size()
	test_unlock = true   # 어려움 판·단계도 별 없이 연다 (별 기록은 건드리지 않는다)
	var need := 0
	for key in Data.UPGRADES:
		var costs: Array = Data.UPGRADES[key].costs
		for i in range(int(upgrades.get(key, 0)), costs.size()):
			need += int(costs[i])
	gems = maxi(gems, need)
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
		if not show_menu and flash_mm != null:   # v0.81: 홈에서 시작을 누른 그 프레임엔 아직 홈 장면이다
			if Input.is_physical_key_pressed(KEY_R):
				get_tree().reload_current_scene()
			_draw_dying(delta)     # 결과 화면 뒤에서도 쓰러지던 적과 섬광은 마저 사라지게
			_draw_flashes(delta)
		return
	var perf_t0 := Time.get_ticks_usec()   # --perf: 이 프레임 게임 코드 시작 시각
	if tut_step == 0 and not test_bot:   # v0.13.8 첫 판: 왕을 움직여 볼 때까지 시간도 적도 멈춰 있는다
		if notice_timer > 0.0:
			notice_timer -= delta
			if notice_timer <= 0.0:
				lbl_center.visible = false
		_move_king(delta)
		_update_camera(delta)
		_update_hud()
		_update_tutorial(delta)
		return
	elapsed += delta
	if test_shot_at >= 0.0 and elapsed >= test_shot_at:
		test_shot_at = -1.0
		_shot_now()
	if test_give_up_at >= 0.0 and elapsed >= test_give_up_at:
		test_give_up_at = -1.0
		if test_shot_path != "":
			_pause_game()
			_ask_give_up()
			await _shot_now()
			get_tree().quit()
		else:
			gave_up = true
			_end_game(false)
		return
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
	_update_rain(delta)
	_update_dragon(delta)
	_update_soldiers(delta)
	_update_knights(delta)
	_update_healers(delta)
	_update_pickups(delta)
	_update_hall_alert(delta)
	_update_coins(delta)
	_update_plots(delta)
	_update_dusk()
	_update_camera(delta)
	_update_hud()
	_update_tutorial(delta)
	_draw_flashes(delta)
	if test_perf:
		_perf_sample(perf_t0)


## --perf: 매 프레임 재는 값을 모은다 (마이크로초 시계로 직접 잰다).
## script = 이 프레임에 게임 코드(_process)가 쓴 시간. frame = 지난 프레임부터 이번 프레임까지 걸린 시간
## (엔진의 애니메이션·물리·그리기 준비까지 전부. --headless --fixed-fps에서는 쉬지 않고 돌므로 곧 한 프레임의 비용이다).
## Performance.TIME_PROCESS는 v0.36부터 뼈대 애니메이션 모델이 있으면 실제보다 몇 배 크게 나와서 쓰지 않는다.
func _perf_sample(t0: int) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - t0) / 1000.0
	perf.frames += 1
	perf.sum_ms += ms
	perf.max_ms = maxf(perf.max_ms, ms)
	if perf.last > 0:
		perf.frame_sum += (now - perf.last) / 1000.0
		if (now - perf.last) > PERF_HITCH_US and perf.frame_n > 30:   # 끊김: 한 프레임이 길게 걸림 (창을 띄워야 셰이더 번역이 잡힌다, v0.80)
			print("HITCH t=%.1f ms=%.0f" % [elapsed, (now - perf.last) / 1000.0])
		perf.frame_n += 1
	perf.last = now
	perf.enemies = maxi(perf.enemies, enemies.size())
	perf.coins = maxi(perf.coins, coin_list.size())
	perf.draws = maxi(perf.draws, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	perf.nodes = maxi(perf.nodes, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))


func _show_notice(text: String, seconds: float) -> void:
	lbl_center.text = text
	lbl_center.visible = true
	notice_timer = seconds


## 끝없는 판 보석에 쓰는 시간 비율 (v0.13.2 준기님: 오래 버티면 느리게 계속 늘게)
func _endless_gem_ratio() -> float:
	var r := elapsed / float(stage.time)
	return minf(r, ENDLESS_GEM_KNEE) + maxf(r - ENDLESS_GEM_KNEE, 0.0) * ENDLESS_GEM_SLOPE


## 진 판(끝없음 포함)에서 받는 보석, 집 보너스 빼고 (v0.13.0: 포기 확인 창도 같은 값을 미리 보여 준다)
func _lose_gems_base() -> int:
	if endless:
		return int(_gem_reward(current_stage, false) * Data.GEM_LOSE_RATE * _endless_gem_ratio())
	return int(_gem_reward(current_stage, false) * Data.GEM_LOSE_RATE * elapsed / float(stage.time) * (_hard_gem_mult() if hard else 1.0))


## 지금 판을 버리면 받는 보석 (집 보너스까지). _end_game의 진 판 계산과 같다
func _give_up_gems() -> int:
	var earned := _lose_gems_base()
	if houses_built > 0:
		earned += roundi(earned * HOUSE_GEM_BONUS * houses_built)
	return earned   # 포기는 진 판이라 오늘 첫 승리 x2가 없다 (v0.25.7)


func _end_game(won: bool) -> void:
	playing = false
	_release_joystick()
	lbl_center.visible = false
	_update_hud()
	var has_next := current_stage + 1 < Data.STAGES.size()
	# 결과 화면에 넘길 내용 (그리는 것은 game_ui.gd의 _build_end_overlay)
	var r := {"won": won, "stars": -1, "notes": [], "news": "", "hint": ""}
	var earned := 0
	if won and hard:
		var tier_stars := _hard_stars_for(hard_tier)   # v0.89: 단계마다 별을 따로 센다
		var had := int(tier_stars.get(current_stage, 0))
		var first_clear := had == 0
		var got := _star_count()
		var world_was_done := _tier3_world_done(current_stage / Data.STAGES_PER_WORLD)
		earned = int(_gem_reward(current_stage, first_clear) * _hard_gem_mult())
		var star_gems := maxi(0, got - had) * Data.GEM_PER_STAR
		tier_stars[current_stage] = maxi(got, had)
		earned += star_gems
		r.title = "%s 클리어!" % _hard_label()
		r.stars = got
		r.stats = "%s %d     %s %d" % [_img("kills", 34), kills, _img("hall", 36), hall_hp]
		r.notes.append("어려움 x%s" % _fmt_amount(_hard_gem_mult()))
		if hard_tier == 3 and not world_was_done and _tier3_world_done(current_stage / Data.STAGES_PER_WORLD):
			var look := _king_look_of_world(current_stage / Data.STAGES_PER_WORLD)   # v0.90: 3단계 보상 = 왕 겉모습
			if look >= 0:
				r.news = "새 왕 겉모습: %s (홈 화면 \"왕\"에서 고르기)" % KING_LOOKS[look].name
		if first_clear:
			r.notes.append("첫 클리어 x2")
		if star_gems > 0:
			r.notes.append("%s +%d" % [_img("star", 24), star_gems])
	elif won:
		var first_clear := current_stage >= cleared
		earned = _gem_reward(current_stage, first_clear)
		cleared = maxi(cleared, current_stage + 1)
		var got := _star_count()
		var had := int(stars.get(current_stage, 0))
		var star_gems := maxi(0, got - had) * Data.GEM_PER_STAR   # 처음 받는 별마다 보석
		stars[current_stage] = maxi(got, had)
		earned += star_gems
		r.title = "버텨냈습니다!"
		r.stars = got
		r.stats = "%s %d     %s %d" % [_img("kills", 34), kills, _img("hall", 36), hall_hp]
		if first_clear:
			r.notes.append("첫 클리어 x2")
		if star_gems > 0:
			r.notes.append("%s +%d" % [_img("star", 24), star_gems])
		if has_next:
			var nxt := str(Data.STAGES[current_stage + 1]["new"])
			if nxt != "":
				r.news = "다음 스테이지에 새로 등장: %s" % nxt
		else:
			r.news = "지금 있는 스테이지를 모두 깼습니다"
	elif weekly:   # v0.25.0 주간 도전: 기록은 주마다 따로, 보석은 무한 판의 WEEKLY_GEM_MULT배
		var secs := int(elapsed)
		var wk := _week_id()
		var best := int(weekly_best.get(wk, 0))
		earned = roundi(_lose_gems_base() * Data.WEEKLY_GEM_MULT)
		r.title = "주간 도전 · %d초 버팀" % secs
		r.stats = "%s %d" % [_img("kills", 34), kills]
		if secs > best:
			r.news = "이번 주 새 기록!" + ((" (전 기록 %d초)" % best) if best > 0 else "")
			weekly_best[wk] = secs
		else:
			r.news = "이번 주 최고 %d초" % best
	elif endless:
		var secs := int(elapsed)
		var best := int(endless_best.get(current_stage, 0))
		earned = _lose_gems_base()
		r.title = "무한 · %d초 버팀" % secs
		r.stats = "%s %d" % [_img("kills", 34), kills]
		if secs > best:
			r.news = "새 기록!" + ((" (전 기록 %d초)" % best) if best > 0 else "")
			endless_best[current_stage] = secs
		else:
			r.news = "최고 기록 %d초" % best
	else:
		earned = _lose_gems_base()
		r.title = "포기했습니다" if gave_up else "마을 회관이 무너졌습니다"
		r.stats = "%s %d초     %s %d" % [_img("time", 32), int(elapsed), _img("kills", 34), kills]
	if houses_built > 0:
		var house_gems := roundi(earned * HOUSE_GEM_BONUS * houses_built)
		earned += house_gems
		r.notes.append("%s %d +%d" % [_img("house", 24), houses_built, house_gems])
	if won and not endless and earned > 0 and _daily_ready(hard):   # v0.25.7 오늘의 첫 승리 (보통·어려움 하루 1번씩, 준기님: 어려움을 강제하지 않게)
		if hard:
			daily_hard_day = Time.get_date_string_from_system()
		else:
			daily_day = Time.get_date_string_from_system()
		r.notes.append("오늘 첫 승리 x%d" % DAILY_GEM_MULT)
		earned *= DAILY_GEM_MULT
	r.earned = earned
	# v0.11.0 업적용 누적 값 (봇·테스트 판도 세지만 테스트는 저장하지 않는다)
	_add_achieve_stat("kills", kills)
	if won and hall_hp >= hall_max:
		_add_achieve_stat("full_hall_wins", 1)
	if won:   # v0.26.0 새 업적용
		_add_achieve_stat("wins", 1)
	_add_achieve_stat("towers", towers.size())
	_add_achieve_stat("rains", rain_bought)
	_add_achieve_stat("dragons", dragon_bought)
	if weekly:
		_add_achieve_stat("weekly_plays", 1)
	if endless:
		var picked := 0
		for id in perks:
			picked += int(perks[id].n)
		_add_achieve_stat("best_perks", picked)
	if test_gems >= 0:
		gems = test_gems
	gems += earned
	if not test_mode:
		_append_play_log(won, earned)
		_flush_log_queue(Callable())
	if not won and not endless:
		r.hint = _upgrade_hint()   # 받은 보석까지 더한 뒤에 고른다
		if coins >= LOSE_COIN_TIP:   # v0.92: 코인을 못 쓰고 진 판 (준기님 5-5, 코인 10256 남김)
			var tip := "%s %d 남음  탑을 더 짓고 올려 보세요" % [_img("coin", 28), coins]
			r.hint = tip if r.hint == "" else r.hint + "\n" + tip
	_save_progress()
	if test_mode:
		print(("RESULT %s won=%s stars=%d hall=%d/%d time=%d/%d kills=%d towers=%d levels=%d star=%d rate=%d houses=%d reinf=%d dragon=%d coins_left=%d gems=%d" % [
				_stage_id(current_stage), won, (_star_count() if won else 0), hall_hp, hall_max, int(elapsed), int(stage.time), kills,
				towers.size(), _total_tower_levels(), tower_bonus, rate_bonus, houses_built, rain_bought, dragon_bought, coins, earned]) + ((" endless=1 perks=%s" % _perk_summary()) if endless else "") + (" hard=1" if hard else "") + ((" tier=%d" % hard_tier) if hard and hard_tier > 1 else "") + " vanished=%d compacted=%d" % [coins_vanished, coins_compacted])
		if test_perf and perf.frames > 0:
			print("PERF %s frames=%d script_ms=%.3f script_max=%.2f frame_ms=%.3f peak_enemies=%d peak_coins=%d peak_draws=%d peak_nodes=%d" % [
					_stage_id(current_stage), perf.frames, perf.sum_ms / perf.frames, perf.max_ms, perf.frame_sum / maxi(1, perf.frame_n),
					perf.enemies, perf.coins, perf.draws, perf.nodes])
		if test_quit:
			get_tree().quit()
	_end_tutorial()
	if music != null:
		music.stop()   # 징글이 잘 들리게 음악을 끈다
	(snd_win if won else snd_lose).play()
	_build_end_overlay(r, won and has_next and not endless and (not hard or _hard_tier_open(current_stage + 1, hard_tier)))


func _total_tower_levels() -> int:
	var n := 0
	for t in towers:
		n += int(t.level)
	return n


## 장면을 떠날 때(판 시작·홈 이동·월드 바꾸기) 음악 위치를 적어 둔다. 다음 장면이 같은 곡이면 이어서 튼다 (v0.52)
func _exit_tree() -> void:
	music_at = music.get_playback_position() if music != null and music.playing else 0.0


## --shotat: 이 프레임이 다 그려진 뒤 찍고 끝낸다 (v0.83)
func _shot_now() -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(test_shot_path)
	print("SHOT saved ", test_shot_path)
	if test_perf:   # v0.98: 화면 찍는 순간의 그리기 횟수 (판 끝까지 돌리기엔 클라우드 소프트웨어 렌더링이 너무 느려서)
		print("SHOTPERF draws=%d objects=%d prims=%d nodes=%d enemies=%d" % [
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
				int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), enemies.size()])
		var tally := {}
		_tally_tris(self, tally)
		var keys := tally.keys()
		keys.sort_custom(func(a, b): return tally[a][0] > tally[b][0])
		for k in keys.slice(0, 12):
			print("SHOTTRIS %s tris=%d count=%d" % [k, tally[k][0], tally[k][1]])
	get_tree().quit()


## --perf --shot: 모형별 삼각형 수 합계 (보이는 것만, 그림자 패스 제외)
func _tally_tris(n: Node, tally: Dictionary) -> void:
	var tris := 0
	var count := 1
	var key := ""
	if n is MultiMeshInstance3D and n.visible and n.multimesh != null and n.multimesh.mesh != null:
		count = n.multimesh.visible_instance_count if n.multimesh.visible_instance_count >= 0 else n.multimesh.instance_count
		tris = _mesh_tris(n.multimesh.mesh) * count
		key = "MM:" + str(n.get_path()).get_file()
	elif n is MeshInstance3D and n.is_visible_in_tree() and n.mesh != null:
		tris = _mesh_tris(n.mesh)
		key = str(n.mesh.resource_path).get_file() if n.mesh.resource_path != "" else n.name.rstrip("0123456789@")
	if tris > 0:
		var cur: Array = tally.get(key, [0, 0])
		tally[key] = [cur[0] + tris, cur[1] + count]
	for c in n.get_children():
		_tally_tris(c, tally)


func _mesh_tris(m: Mesh) -> int:
	var t := 0
	for i in m.get_surface_count():
		var arr := m.surface_get_arrays(i)
		var idx = arr[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
	return t


# ───────────── 판 기록 (v0.96) ─────────────
## 판이 끝날 때마다 한 줄씩 폰 안(user://playlog.txt)에 쌓는다. 인터넷으로 보내지 않는다.
## 설정의 "판 기록 복사"로 전부 복사해서 카톡에 붙여 넣는다 (준기님: 결과 스샷을 매번 받기 번거롭다)
func _append_play_log(won: bool, earned: int) -> void:
	var mode := "보통"
	if endless:
		mode = "끝없음"
	if weekly:
		mode = "주간%d" % _week_id()
	elif hard:
		mode = "어려움%d" % hard_tier
	var result := "끝없음" if endless else ("승" if won else "패")
	if gave_up:   # v0.13.0: 일시정지에서 포기
		result = "끝없음 포기" if endless else "포기"
	var ups: Array = []
	for key in Data.UPGRADES:
		ups.append(str(int(upgrades.get(key, 0))))
	var t := Time.get_datetime_dict_from_system()
	var line := "%02d/%02d %02d:%02d %s %s %s %s 별%d 회관%d/%d %d초 처치%d 코인%d 보석+%d 집%d 탑%d 강화%s" % [
			t.month, t.day, t.hour, t.minute, VERSION, _stage_id(current_stage), mode, result,
			(_star_count() if won else 0), hall_hp, hall_max, int(elapsed), kills, coins, earned, houses_built,
			towers.size(), "·".join(ups)]
	if tower_bonus + rate_bonus + rain_bought > 0:   # v0.12.0
		line += " 전체+1:%d 공속%d 화살비%d" % [tower_bonus, rate_bonus, rain_bought]
	if dragon_bought > 0:   # v0.20.0
		line += " 드래곤%d" % dragon_bought
	if endless and not perk_order.is_empty():
		line += " 카드" + _perk_summary()
	var rec := {"t": "%04d-%02d-%02d %02d:%02d" % [t.year, t.month, t.day, t.hour, t.minute], "ver": VERSION,
			"stage": _stage_id(current_stage), "mode": mode, "result": result, "stars": (_star_count() if won else 0),
			"hall": hall_hp, "hall_max": hall_max, "secs": int(elapsed), "kills": kills, "coins": coins, "gems": earned,
			"houses": houses_built, "towers": towers.size(), "ups": "·".join(ups), "perks": _log_perks(),
			"rid": _log_rid(_stage_id(current_stage)), "star": tower_bonus, "rate": rate_bonus, "reinf": rain_bought}
	var q := _read_log_queue()
	q.append(rec)
	if q.size() > LOG_QUEUE_MAX:
		q = q.slice(q.size() - LOG_QUEUE_MAX)
	_write_log_queue(q)
	var lines := _read_play_log()
	lines.append(line)
	if lines.size() > PLAY_LOG_MAX:
		lines = lines.slice(lines.size() - PLAY_LOG_MAX)
	var f := FileAccess.open(PLAY_LOG_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")


## 게임을 켠 것도 시트에 한 줄 남긴다 (v0.19.0, 준기님: 깔고 한 판도 안 끝낸 테스터가 보이게). 모드 "켜기", 판 숫자는 비어 있다.
## 날짜·버전·닉네임이 같으면 한 번만. 닉네임을 정하기 전에는 남기지 않는다 (정하면 _show_nickname_dialog가 다시 부른다)
func _log_open() -> void:
	if test_mode or nickname == "":
		return
	var t := Time.get_datetime_dict_from_system()
	var key := "%04d-%02d-%02d %s %s" % [t.year, t.month, t.day, VERSION, nickname]
	if open_logged == key:
		return
	open_logged = key
	_save_progress()
	var q := _read_log_queue()
	q.append({"t": "%04d-%02d-%02d %02d:%02d" % [t.year, t.month, t.day, t.hour, t.minute], "ver": VERSION,
			"stage": "-", "mode": "켜기", "result": "-", "rid": _log_rid("open")})
	if q.size() > LOG_QUEUE_MAX:
		q = q.slice(q.size() - LOG_QUEUE_MAX)
	_write_log_queue(q)


## 시트의 카드 칸에 드래곤을 산 횟수도 같이 적는다 (v0.20.0). 시트에 칸을 새로 만들려면 Apps Script를 다시 배포해야 해서
func _log_perks() -> String:
	if dragon_bought == 0:
		return _perk_summary()
	return (_perk_summary() + ",dragon*%d" % dragon_bought).trim_prefix(",")


func _read_play_log() -> Array:
	var out: Array = []
	if not FileAccess.file_exists(PLAY_LOG_PATH):
		return out
	for l in FileAccess.get_file_as_string(PLAY_LOG_PATH).split("\n", false):
		out.append(l)
	return out


# ───────────── 판 기록 구글 시트로 보내기 (v0.97) ─────────────
func _read_log_queue() -> Array:
	if not FileAccess.file_exists(LOG_QUEUE_PATH):
		return []
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(LOG_QUEUE_PATH))
	return v if v is Array else []


func _write_log_queue(q: Array) -> void:
	var f := FileAccess.open(LOG_QUEUE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(q))


func _log_queue_size() -> int:
	return _read_log_queue().size()


## 쌓인 판 기록을 한꺼번에 보낸다. 인터넷이 없거나 실패하면 그대로 두었다가 다음에 다시 보낸다.
## on_done(보낸 수: int, 성공: bool). 주소가 비었거나 이미 보내는 중이면 바로 끝낸다
## v0.10.1 중복 전송 막기 (준기님 폰에서 1-1 한 판이 시트에 8줄): 판이 끝나 보내는 중에 홈·다음 판으로 가면 장면을 다시 만들면서
## 요청이 끊기고(시트에는 이미 적힘) 응답을 못 받아 큐에 남은 줄을 다음 홈에서 또 보냈다. 그래서
## (1) 보내는 중 표시를 장면을 넘어 남는 static 값(log_busy_until)으로 두고, (2) 성공하면 보낸 줄(rid)만 큐에서 지우고,
## (3) 줄마다 고유 rid를 달아 받는 쪽(tools/sheet_log.gs)이 같은 rid를 다시 받으면 건너뛴다.
func _flush_log_queue(on_done: Callable) -> void:
	var q := _read_log_queue()
	var busy := Time.get_ticks_msec() < log_busy_until
	if LOG_URL == "" or busy or q.is_empty() or test_mode:
		if on_done.is_valid():
			on_done.call(-1 if busy else 0, LOG_URL != "" and q.is_empty() and not busy)   # -1 = 이미 보내는 중
		return
	var changed := false
	for r in q:   # v0.10.1 전에 쌓인 줄에도 rid를 붙여 둔다 (다시 보내도 받는 쪽에서 걸러지게)
		if not r.has("rid"):
			r.rid = _log_rid(str(r.get("stage", "")))
			changed = true
	if changed:
		_write_log_queue(q)
	var sent_ids := {}
	for r in q:
		sent_ids[str(r.rid)] = true
	log_http = HTTPRequest.new()
	log_http.timeout = LOG_TIMEOUT
	log_http.max_redirects = 0   # 넘겨주는 주소는 _log_confirm이 따로 읽는다
	add_child(log_http)
	log_sending = q.size()
	log_busy_until = Time.get_ticks_msec() + int(LOG_TIMEOUT * 2000.0) + 5000
	var body := JSON.stringify({"id": device_id, "nick": nickname, "rows": q})
	log_http.request_completed.connect(func(_r: int, code: int, h: PackedStringArray, _b: PackedByteArray) -> void:
		var ok: bool = await _log_confirm(code, h)
		var sent := 0
		if ok:   # 보낸 줄만 지운다 (그 사이 새로 쌓인 줄은 남긴다)
			var keep: Array = []
			for r in _read_log_queue():
				if sent_ids.has(str(r.get("rid", ""))):
					sent += 1
				else:
					keep.append(r)
			_write_log_queue(keep)
		log_http.queue_free()
		log_http = null
		log_sending = 0
		log_busy_until = 0
		if on_done.is_valid():
			on_done.call(sent, ok))
	if log_http.request(LOG_URL, ["Content-Type: application/json"], HTTPClient.METHOD_POST, body) != OK:
		log_http.queue_free()
		log_http = null
		log_sending = 0
		log_busy_until = 0
		if on_done.is_valid():
			on_done.call(0, false)


## Apps Script는 줄을 적은 뒤 답을 다른 주소로 넘긴다(302). 그 주소를 GET으로 읽어 {"ok":true}면 성공이다 (v0.19.0).
## 전에는 HTTPRequest가 알아서 따라가게 뒀는데, 본문을 그대로 들고 가서 400이 왔다. 시트에는 적혔는데 실패로 알고
## 홈에 올 때마다 쌓인 기록을 전부 다시 보냈다 (시트 쪽은 rid로 걸러서 겹치지 않았다)
func _log_confirm(code: int, headers: PackedStringArray) -> bool:
	if code != 302:
		return false
	var to := ""
	for line in headers:
		if line.to_lower().begins_with("location:"):
			to = line.substr(9).strip_edges()
	if not to.begins_with("https://script.googleusercontent.com/"):
		return false
	var req := HTTPRequest.new()
	req.timeout = LOG_TIMEOUT
	add_child(req)
	if req.request(to) != OK:
		req.queue_free()
		return false
	var got: Array = await req.request_completed
	req.queue_free()
	return got[0] == HTTPRequest.RESULT_SUCCESS and got[1] == 200 and (got[3] as PackedByteArray).get_string_from_utf8().contains("\"ok\":true")


## 판 기록 한 줄의 고유 id: 기기 id + 지금 시각(밀리초) + 스테이지 + 작은 난수
func _log_rid(stage_id: String) -> String:
	return "%s-%d-%s-%d" % [device_id, int(Time.get_unix_time_from_system() * 1000.0), stage_id, randi() % 1000]


# ───────────── v0.31.0 클라우드 저장 (cloud_save.gd 자동 로드) ─────────────
## 진행 크기: 깬 스테이지가 먼저, 같으면 모은 보석(가진 것 + 쓴 것). 어느 폰 진행이 앞섰는지 고를 때 쓴다
func _cloud_progress() -> int:
	return cleared * 100000 + gems + _spent_gems()


func _cloud_hook() -> void:
	if not CloudSave.cloud_ahead.is_connected(_on_cloud_ahead):
		CloudSave.cloud_ahead.connect(_on_cloud_ahead)
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		CloudSave.start(cfg.encode_to_text(), _cloud_progress())
	else:
		CloudSave.start("", _cloud_progress())
	if CloudSave.pending_text != "":
		_on_cloud_ahead(CloudSave.pending_text, CloudSave.pending_progress)


## 다른 폰(또는 지우기 전)에 더 앞선 진행이 있다. 처음 하는 폰이면 바로 가져오고, 아니면 묻는다
func _on_cloud_ahead(text: String, _progress: int) -> void:
	if not show_menu or not is_inside_tree():
		return   # 판 중이면 홈에 돌아왔을 때 _cloud_hook이 다시 부른다
	var cfg := ConfigFile.new()
	if cfg.parse(text) != OK:
		CloudSave.keep_local()
		return
	if cleared == 0 and gems == 0 and _spent_gems() == 0:
		_take_cloud(text)
		return
	var box := _make_overlay(Color(0, 0, 0, 0.5))
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var col := _make_card(box, 620)
	col.add_child(_centered_label("저장된 진행 찾음", 44, Color(1.0, 0.86, 0.25)))
	col.add_child(_centered_label("구글 계정에 더 앞선 진행이 있어요\n\n저장된 진행: 스테이지 %d개, 보석 %d\n이 폰: 스테이지 %d개, 보석 %d" % [int(cfg.get_value("progress", "cleared", 0)), int(cfg.get_value("progress", "gems", 0)), cleared, gems], 26, Color(1, 1, 1)))
	col.add_child(_gap(6))
	var take := _make_button("불러오기", _take_cloud.bind(text), false)
	_style_button(take, true)
	col.add_child(take)
	col.add_child(_make_button("이 폰 진행 쓰기", func() -> void:
		CloudSave.keep_local()
		_show_menu_page("stages", menu_world), false))


func _take_cloud(text: String) -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(text)
	f.close()
	CloudSave.taken()
	get_tree().reload_current_scene()   # 새 진행으로 홈을 다시 연다
