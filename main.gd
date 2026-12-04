extends "res://game_ui.gd"
## Coin Castle 장면(main.tscn)에 붙는 파일: 시작, 매 프레임, 판 끝, 저장, 화면 전환, 입력, 테스트 옵션, 배치 검사.
## 나머지는 물려받은 파일들에 있다 (파일 구성은 game_base.gd 맨 위).

const VERSION := "v0.45"        # 홈 화면 하단에 표시된다. 고칠 때마다 올린다


func _version() -> String:
	return VERSION


func _ready() -> void:
	randomize()
	Engine.time_scale = 1.0   # 배속은 판마다 x1에서 시작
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
	else:
		_load_progress()
		AudioServer.set_bus_mute(0, not sound_on)
		_apply_frame_limit()
	_setup_buses()   # 음악·효과음 통로 (v0.44). 크기는 저장 파일에서 읽은 값
	if show_menu:
		_start_music(MUSIC_HOME)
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
	coin_pull_range = COIN_PULL_RANGE + _upgrade_value("coin_reach")
	pay_mult = 1.0 + _upgrade_value("pay_speed") / 100.0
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
	if test_end_at > 0.0:   # --end=win:3 : 결과 화면을 찍어 보려고 몇 초 뒤 판을 바로 끝낸다
		get_tree().create_timer(test_end_at).timeout.connect(func() -> void:
			if playing:
				_end_game(test_end_won))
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
		elif arg.begins_with("--end="):
			var ev := arg.substr(6).split(":")
			test_end_won = ev[0] == "win"
			test_end_at = float(ev[1])
		elif arg.begins_with("--art="):
			test_art = arg.substr(6)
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
			if best > PLOT_MAX_FROM_PATH and spot[0] != "star" and spot[0] != "rate":
				print("  %s: %s 칸이 길에서 %.1f나 떨어져 있다 (%.1f 이하로)" % [_stage_id(si), spot[0], best, PLOT_MAX_FROM_PATH])
				problems += 1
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
	power_save = bool(cfg.get_value("settings", "power_save", false))
	# v0.44: 음악·효과음 크기. 옛 저장 파일에는 없으므로 가장 큰 값(1)으로 둔다 (옮길 것 없음)
	music_volume = clampf(float(cfg.get_value("settings", "music_volume", 1.0)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("settings", "sfx_volume", 1.0)), 0.0, 1.0)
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
	cfg.set_value("settings", "power_save", power_save)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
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
	var perf_t0 := Time.get_ticks_usec()   # --perf: 이 프레임 게임 코드 시작 시각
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
		var had := int(hard_stars.get(current_stage, 0))
		var first_clear := had == 0
		var got := _star_count()
		earned = int(_gem_reward(current_stage, first_clear) * Data.HARD_GEM_MULT)
		var star_gems := maxi(0, got - had) * Data.GEM_PER_STAR
		hard_stars[current_stage] = maxi(got, had)
		earned += star_gems
		r.title = "어려움 클리어!"
		r.stars = got
		r.stats = "처치 %d · 남은 회관 체력 %d" % [kills, hall_hp]
		r.notes.append("어려움 2배")
		if first_clear:
			r.notes.append("첫 클리어 2배")
		if star_gems > 0:
			r.notes.append("새 별 +%d" % star_gems)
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
		r.stats = "처치 %d · 남은 회관 체력 %d" % [kills, hall_hp]
		if first_clear:
			r.notes.append("첫 클리어 2배")
		if star_gems > 0:
			r.notes.append("새 별 +%d" % star_gems)
		if has_next:
			var nxt := str(Data.STAGES[current_stage + 1]["new"])
			if nxt != "":
				r.news = "다음 스테이지에 새로 등장: %s" % nxt
		else:
			r.news = "지금 있는 스테이지를 모두 깼습니다"
	elif endless:
		var secs := int(elapsed)
		var best := int(endless_best.get(current_stage, 0))
		earned = int(_gem_reward(current_stage, false) * Data.GEM_LOSE_RATE * minf(elapsed / float(stage.time), ENDLESS_GEM_CAP))
		r.title = "끝없는 판 · %d초 버팀" % secs
		r.stats = "처치 %d" % kills
		if secs > best:
			r.news = "새 기록!" + ((" (전 기록 %d초)" % best) if best > 0 else "")
			endless_best[current_stage] = secs
		else:
			r.news = "최고 기록 %d초" % best
	else:
		earned = int(_gem_reward(current_stage, false) * Data.GEM_LOSE_RATE * elapsed / float(stage.time) * (Data.HARD_GEM_MULT if hard else 1.0))
		r.title = "마을 회관이 무너졌습니다"
		r.stats = "%d초 버팀 · 처치 %d" % [int(elapsed), kills]
	if houses_built > 0:
		var house_gems := roundi(earned * HOUSE_GEM_BONUS * houses_built)
		earned += house_gems
		r.notes.append("집 %d채 +%d" % [houses_built, house_gems])
	r.earned = earned
	gems += earned
	if not won and not endless:
		r.hint = _upgrade_hint()   # 받은 보석까지 더한 뒤에 고른다
	_save_progress()
	if test_mode:
		print(("RESULT %s won=%s stars=%d hall=%d/%d time=%d/%d kills=%d towers=%d levels=%d star=%d rate=%d houses=%d coins_left=%d gems=%d" % [
				_stage_id(current_stage), won, (_star_count() if won else 0), hall_hp, hall_max, int(elapsed), int(stage.time), kills,
				towers.size(), _total_tower_levels(), tower_bonus, rate_bonus, houses_built, coins, earned]) + (" endless=1" if endless else "") + (" hard=1" if hard else ""))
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
	_build_end_overlay(r, won and has_next and not endless and (not hard or _hard_open(current_stage + 1)))


func _total_tower_levels() -> int:
	var n := 0
	for t in towers:
		n += int(t.level)
	return n
