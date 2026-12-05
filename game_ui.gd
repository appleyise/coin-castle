@abstract
extends "res://game_play.gd"
## 화면 UI: HUD, 홈 화면(스테이지·강화·설정), 결과 화면, 첫 판 안내
## (파일 구성은 game_base.gd 맨 위)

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


## 글 사이에 아이콘을 넣을 수 있는 글상자 (v0.48). 아이콘은 _img("coin", 크기)로 만든 글을 끼운다
func _make_rich(size: int, color: Color) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("normal_font", font)
	l.add_theme_font_size_override("normal_font_size", size)
	l.add_theme_color_override("default_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", maxi(4, size / 5))
	return l


## RichTextLabel 글 안에 넣는 아이콘 (그림이 없으면 빈 글)
func _img(key: String, size: int) -> String:
	var t := _icon(key)
	return "[img=%dx%d]%s[/img]" % [size, size, t.resource_path] if t != null else ""


func _make_button(text: String, on_press: Callable, disabled: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.disabled = disabled
	b.custom_minimum_size = Vector2(480, 88)   # 손가락으로 누르기 좋은 크기
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 30)
	_style_button(b, false)
	b.pressed.connect(on_press)
	return b


## 버튼 글자를 아이콘이 섞인 글(bbcode)로 바꾼다. Button은 글 사이에 그림을 못 넣어서 위에 RichTextLabel을 얹는다
func _button_rich(b: Button, bbcode: String, size: int, color := Color(1, 1, 1)) -> void:
	b.text = ""
	var l := _make_rich(size, color)
	l.fit_content = false
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.text = "[center]%s[/center]" % bbcode
	if b.disabled:
		l.modulate.a = 0.45
	b.add_child(l)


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

	# 왼쪽 위: 반투명 상자 안에 큰 줄(스테이지·시간) + 작은 줄(탑·공속·처치·적 체력). 어두운 맵에서도 읽히게 (v0.33)
	var info_box := PanelContainer.new()
	info_box.add_theme_stylebox_override("panel", _round_box(Color(0, 0, 0, 0.45), 14, 14))
	info_box.position = Vector2(16, 16)
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(info_box)
	var info_col := VBoxContainer.new()
	info_col.add_theme_constant_override("separation", 0)
	info_box.add_child(info_col)
	lbl_info = _make_rich(30, Color(1, 1, 1))
	info_col.add_child(lbl_info)
	lbl_info_sub = _make_rich(20, Color(0.85, 0.85, 0.85))
	info_col.add_child(lbl_info_sub)

	lbl_coins = _make_rich(48, Color(1.0, 0.86, 0.25))
	lbl_coins.fit_content = false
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
	box.add_child(_make_button("설정", _pause_settings, false))
	box.add_child(_make_button("다시 하기", _start_stage.bind(current_stage), false))
	box.add_child(_make_button("스테이지 선택", _go_menu, false))


## 일시정지 화면에서 설정 열기 (v0.44). 돌아가기를 누르면 일시정지 화면으로
func _pause_settings() -> void:
	menu_layer.queue_free()
	var box := _make_overlay(Color(0, 0, 0, 0.6))
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_build_settings_page(box, _leave_settings_pause)


func _leave_settings_pause() -> void:
	_save_progress()
	menu_layer.queue_free()
	_pause_game()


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


## 가운데 맞춘 RichTextLabel (아이콘을 글 사이에 넣을 때)
func _centered_rich(text: String, size: int, color: Color) -> RichTextLabel:
	var l := _make_rich(size, color)
	l.text = "[center]%s[/center]" % text
	return l


## 별 아이콘 3개. 못 딴 별은 흐리게
func _star_icons(n: int, size: int) -> String:
	var s := ""
	for i in 3:
		var t := _icon("star")
		if t == null:
			return _star_text(n)
		s += "[img=%dx%d color=#%s]%s[/img]" % [size, size, "ffffff" if i < n else "ffffff38", t.resource_path]
	return s


## 홈 화면. menu_page에 따라 스테이지 고르기 쪽이나 강화 쪽을 그린다.
## 쪽을 바꿀 때는 장면을 다시 읽지 않고 이 화면만 지우고 다시 그린다 (_show_menu_page).
func _build_menu() -> void:
	var box := _make_overlay(Color(0.22, 0.48, 0.32))
	if menu_page == "upgrades":
		_build_upgrade_page(box)
	elif menu_page == "settings":
		_build_settings_page(box, _leave_settings_home)
	else:
		_build_stage_page(box)
	# 화면 맨 아래 가운데에 버전 표기
	var ver := _make_label(_version(), 22, Color(1, 1, 1, 0.8))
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
	box.add_child(_centered_rich("%s %d" % [_img("gem", 36), gems], 30, Color(0.75, 0.9, 1.0)))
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
		btn.custom_minimum_size = Vector2(600, 88)   # 오른쪽 "새 탑·새 적" 딱지가 긴 이름을 가리지 않게 넓힌다 (v0.33)
		if hard:
			btn.add_theme_font_size_override("font_size", 25)
			btn.custom_minimum_size = Vector2(600, 96)
		if not endless and not hard and i < _unlocked_count() and str(Data.STAGES[i]["new"]) != "":
			btn.add_child(_new_badge(str(Data.STAGES[i]["new"])))
		box.add_child(btn)
	# 강화·설정 버튼 한 줄 (v0.44: 소리·그림자·절전 버튼은 설정 화면으로 옮김)
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 12)
	var up_btn := _make_button("", _show_menu_page.bind("upgrades", menu_world), false)
	_button_rich(up_btn, "%s 강화" % _img("gem", 36), 30)
	var set_btn := _make_button("설정", _show_menu_page.bind("settings", menu_world), false)
	for b in [up_btn, set_btn]:
		b.custom_minimum_size = Vector2(294, 88)
		bottom.add_child(b)
	box.add_child(bottom)
	if cheat_taps >= 5 and _unlocked_count() < Data.STAGES.size():
		var cheat := _make_button("전부 열기 (테스트용)", _unlock_all, false)
		cheat.custom_minimum_size = Vector2(480, 56)
		cheat.add_theme_font_size_override("font_size", 20)
		box.add_child(cheat)


func _build_upgrade_page(box: VBoxContainer) -> void:
	box.add_child(_centered_label("강화", 56, Color(1.0, 0.86, 0.25)))
	box.add_child(_centered_rich("%s %d" % [_img("gem", 36), gems], 30, Color(0.75, 0.9, 1.0)))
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
			text = "%s %s → %s   %s%d" % [u.label, now, after, _img("gem", 30), cost]
			disabled = gems < cost
		var b := _make_button("", _buy_upgrade.bind(key), disabled)
		_button_rich(b, text, 26)
		box.add_child(b)
	var spent := _spent_gems()
	var refund_text := "정말 되돌릴까요? 한 번 더 누르세요" if refund_armed else "강화 되돌리기 (%s%d 돌려받기)" % [_img("gem", 26), spent]
	var rb := _make_button("", _refund_upgrades, spent == 0)
	_button_rich(rb, refund_text, 24, Color(1.0, 0.55, 0.45) if refund_armed else Color(1, 1, 1))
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


## 결과 화면 (v0.33): 게임 화면을 어둡게 덮고, 가운데 불투명한 카드에 중요한 것부터 크기를 나눠 보여준다.
## r의 키: title, won, stars(이긴 판만, 없으면 -1), stats, earned(보석), notes(보석 내역 Array), news(다음 판 소식), hint(진 판의 강화 권유)
func _build_end_overlay(r: Dictionary, show_next: bool) -> void:
	var box := _make_overlay(Color(0, 0, 0, 0.55))
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _round_box(Color(0.10, 0.11, 0.14, 0.96), 24, 28))
	card.custom_minimum_size = Vector2(620, 0)
	box.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	var won: bool = r.won
	col.add_child(_centered_label(str(r.title), 44, Color(1.0, 0.86, 0.25) if won else Color(1.0, 0.55, 0.45)))
	if int(r.get("stars", -1)) >= 0:
		col.add_child(_centered_rich(_star_icons(int(r.stars), 80), 72, Color(1.0, 0.82, 0.2)))
	col.add_child(_centered_label(str(r.stats), 28, Color(0.9, 0.9, 0.9)))
	col.add_child(_gap(8))
	col.add_child(_centered_rich("%s +%d" % [_img("gem", 56), int(r.earned)], 48, Color(0.6, 0.85, 1.0)))
	var notes: Array = r.get("notes", [])
	if not notes.is_empty():
		col.add_child(_centered_label(" · ".join(notes), 22, Color(0.7, 0.75, 0.8)))
	if str(r.get("news", "")) != "":
		col.add_child(_gap(4))
		col.add_child(_centered_label(str(r.news), 26, Color(1.0, 0.9, 0.55)))
	var hint := str(r.get("hint", ""))
	if hint != "":
		col.add_child(_gap(4))
		col.add_child(_centered_rich(hint, 26, Color(1.0, 0.8, 0.6)))
	col.add_child(_gap(10))
	# 가장 먼저 누를 버튼(다음 판이 있으면 "다음 스테이지", 없으면 "다시 하기")을 금색으로
	var first: Button = null
	if show_next:
		first = _make_button("다음 스테이지", _start_stage.bind(current_stage + 1), false)
		col.add_child(first)
	var retry := _make_button("다시 하기", _start_stage.bind(current_stage), false)
	col.add_child(retry)
	_style_button(first if first != null else retry, true)
	if hint.begins_with("추천"):
		var go_up := _make_button("", _go_upgrades, false)
		_button_rich(go_up, "%s 강화하러 가기" % _img("gem", 36), 30)
		col.add_child(go_up)
	col.add_child(_make_button("스테이지 선택", _go_menu, false))
	# 이번 판의 강화 단계: 준기님이 결과 화면을 찍어 보내면 어떤 강화로 했는지 알 수 있게 (작게)
	col.add_child(_gap(4))
	col.add_child(_centered_label(_upgrade_summary(), 20, Color(0.55, 0.58, 0.62)))


## 결과 화면의 빈 줄 (높이 px)
func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


## 둥근 모서리 상자 (반지름, 안쪽 여백)
func _round_box(color: Color, radius: int, margin: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	return sb


## 버튼 겉모양: 어두운 불투명 상자 (primary = 금색, 가장 먼저 누를 버튼). 뒤의 게임 화면이 비쳐 글자와 섞이지 않게 (v0.33)
func _style_button(b: Button, primary: bool) -> void:
	var base := Color(0.85, 0.62, 0.15) if primary else Color(0.17, 0.19, 0.24)
	b.add_theme_stylebox_override("normal", _round_box(base, 16, 16))
	b.add_theme_stylebox_override("hover", _round_box(base.lightened(0.12), 16, 16))
	b.add_theme_stylebox_override("pressed", _round_box(base.darkened(0.25), 16, 16))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", _round_box(Color(base, 0.45), 16, 16))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.4))
	if primary:
		b.add_theme_color_override("font_color", Color(0.12, 0.08, 0.02))
		b.add_theme_color_override("font_hover_color", Color(0.12, 0.08, 0.02))
		b.add_theme_color_override("font_pressed_color", Color(0.12, 0.08, 0.02))


## 진 판의 결과 화면에 붙는 강화 권유. stages.gd의 UPGRADE_HINT 순서대로, 아직 끝까지 안 올린 첫 강화를 권한다.
## 보석이 모자라면 몇 개 더 필요한지 말한다. 다 올렸으면 빈 문자열.
func _upgrade_hint() -> String:
	for key in Data.UPGRADE_HINT:
		var level := int(upgrades.get(key, 0))
		var costs: Array = Data.UPGRADES[key].costs
		if level >= costs.size():
			continue
		var cost := int(costs[level])
		if gems >= cost:
			return "추천: 강화 '%s' (%s%d)" % [Data.UPGRADES[key].label, _img("gem", 28), cost]
		return "보석 %d개 더 모으면 강화 '%s'" % [cost - gems, Data.UPGRADES[key].label]
	return ""


func _go_upgrades() -> void:
	get_tree().paused = false
	show_menu = true
	menu_page = "upgrades"
	menu_world = current_stage / Data.STAGES_PER_WORLD
	get_tree().reload_current_scene()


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
	lbl_coins.text = "[right]%s %d[/right]" % [_img("coin", 44), coins]
	lbl_coins.scale = Vector2.ONE * (1.0 + 0.3 * hud_pop)
	_update_hall_bar()
	# 큰 줄: 스테이지 · 회관 · 시간. 작은 줄: 판 안 강화 · 처치 · 적 체력 (준기님이 결과 사진을 보낼 때 같이 찍힌다)
	# v0.48: 낱말 대신 아이콘 + 숫자 (회관 = 성, 시간 = 시계, 탑 +n = 칼, 공속 = 빨리 감기, 처치 = 해골, 적 체력 = 하트)
	lbl_info.text = "%s%s   %s %d   %s %d" % [
			"어려움 " if hard else "", _stage_id(current_stage), _img("hall", 40), hall_hp,
			_img("time", 28), int(elapsed) if endless else maxi(0, int(float(stage.time) - elapsed))]
	lbl_info.add_theme_color_override("default_color", Color(1, 1, 1) if hall_hp * 10 > hall_max * 3 else Color(1.0, 0.5, 0.4))
	var sub := "%s +%d   %s +%d%%   %s %d   %s %d" % [_img("attack", 22), tower_bonus, _img("rate", 22), roundi(RATE_STEP * 100.0 * rate_bonus),
			_img("kills", 22), kills, _img("enemy_hp", 22), _hp_level()]
	if rules.has("max_towers"):
		sub = "%s %d/%d   " % [_img("tower_arrow", 22), towers.size(), int(rules.max_towers)] + sub
	lbl_info_sub.text = sub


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


## 설정 화면 (v0.44). 홈 화면의 한 쪽이자 일시정지 화면에서도 연다. back = "돌아가기"가 할 일
func _build_settings_page(box: VBoxContainer, back: Callable) -> void:
	box.add_child(_centered_label("설정", 56, Color(1.0, 0.86, 0.25)))
	box.add_child(_gap(8))
	box.add_child(_volume_row("음악", music_volume, func(v: float) -> void: music_volume = v; _apply_volumes()))
	box.add_child(_volume_row("효과음", sfx_volume, func(v: float) -> void: sfx_volume = v; _apply_volumes(); _play_sfx_preview()))
	box.add_child(_gap(8))
	box.add_child(_settings_row())
	box.add_child(_gap(8))
	box.add_child(_make_button("돌아가기", back, false))


func _leave_settings_home() -> void:
	_save_progress()
	_show_menu_page("stages", menu_world)


## 이름 + 크기 막대 한 덩어리. 막대를 움직이면 on_change(0~1)를 부르고, 손을 떼면 저장한다
func _volume_row(title: String, value: float, on_change: Callable) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	var label := _centered_label("", 30, Color(1, 1, 1))
	col.add_child(label)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(560, 64)   # 손가락으로 잡기 좋게 높게
	s.add_theme_stylebox_override("slider", _bar_box(Color(0.12, 0.13, 0.17)))
	s.add_theme_stylebox_override("grabber_area", _bar_box(Color(0.85, 0.62, 0.15)))
	s.add_theme_stylebox_override("grabber_area_highlight", _bar_box(Color(0.95, 0.72, 0.22)))
	var knob := _knob_texture(48)
	s.add_theme_icon_override("grabber", knob)
	s.add_theme_icon_override("grabber_highlight", knob)
	s.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var show := func(v: float) -> void: label.text = "%s  %d%%" % [title, roundi(v * 100.0)]
	show.call(value)
	s.value_changed.connect(func(v: float) -> void:
		show.call(v)
		on_change.call(v))
	s.drag_ended.connect(func(_changed: bool) -> void: _save_progress())
	col.add_child(s)
	return col


## 크기 막대의 줄 (둥근 모서리, 위아래 여백이 줄 두께가 된다)
func _bar_box(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(10)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


## 크기 막대의 손잡이: 테두리가 금색인 흰 동그라미
func _knob_texture(d: int) -> ImageTexture:
	var img := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d / 2.0
	for y in d:
		for x in d:
			var dist := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var c := Color(0, 0, 0, 0)
			if dist <= r - 0.5:
				c = Color(0.95, 0.72, 0.22) if dist > r - 6.0 else Color(1, 1, 1)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## 효과음 막대를 움직이면 코인 소리를 한 번 울려 크기를 들려준다. 일시정지 중에도 울리게 따로 만든 재생기
func _play_sfx_preview() -> void:
	if sfx_preview == null:
		sfx_preview = _sfx_player("coin")
		sfx_preview.process_mode = Node.PROCESS_MODE_ALWAYS
	sfx_preview.play()


## 소리·그림자·절전 버튼 한 줄 (설정 화면)
func _settings_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var snd := _make_button(_sound_text(), _toggle_sound, false)
	snd.pressed.connect(func() -> void: snd.text = _sound_text(); _style_toggle(snd, sound_on))
	var shd := _make_button(_shadow_text(), _toggle_shadows, false)
	shd.pressed.connect(func() -> void: shd.text = _shadow_text(); _style_toggle(shd, shadows_on))
	var pwr := _make_button(_power_text(), _toggle_power_save, false)
	pwr.pressed.connect(func() -> void: pwr.text = _power_text(); _style_toggle(pwr, power_save))
	for b in [snd, shd, pwr]:
		b.custom_minimum_size = Vector2(196, 60)
		b.add_theme_font_size_override("font_size", 22)
		row.add_child(b)
	_style_toggle(snd, sound_on)
	_style_toggle(shd, shadows_on)
	_style_toggle(pwr, power_save)
	return row


## 켜고 끄는 버튼의 겉모양 (v0.45): 켜짐 = 초록 상자에 흰 글자, 꺼짐 = 어두운 상자에 흐린 글자
func _style_toggle(b: Button, on: bool) -> void:
	var base := Color(0.20, 0.58, 0.32) if on else Color(0.12, 0.13, 0.16)
	b.add_theme_stylebox_override("normal", _round_box(base, 16, 16))
	b.add_theme_stylebox_override("hover", _round_box(base.lightened(0.12), 16, 16))
	b.add_theme_stylebox_override("pressed", _round_box(base.darkened(0.25), 16, 16))
	var fc := Color(1, 1, 1) if on else Color(1, 1, 1, 0.45)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(key, fc)


func _shadow_text() -> String:
	return "그림자: 켜짐" if shadows_on else "그림자: 꺼짐"


## 그림자를 끄면 그리기 명령이 거의 절반으로 준다 (폰에서 버벅일 때)
func _toggle_shadows() -> void:
	shadows_on = not shadows_on
	if sun != null:
		sun.shadow_enabled = shadows_on
	_save_progress()


func _power_text() -> String:
	return "절전: 켜짐" if power_save else "절전: 꺼짐"


## 절전 켜고 끄기 (v0.34). 폰이 뜨거울 때 켠다: 화면을 1초에 30번만 그린다 (게임 속도는 그대로)
func _toggle_power_save() -> void:
	power_save = not power_save
	_apply_frame_limit()
	_save_progress()


## 1초에 그리는 횟수 상한. 홈 화면은 바뀔 때만 다시 그린다 (low_processor_usage_mode: 가만히 있으면 거의 쉰다).
## 테스트 실행(--fixed-fps)은 빨리 돌아야 하니 건드리지 않는다
func _apply_frame_limit() -> void:
	if test_mode:
		return
	Engine.max_fps = FPS_POWER_SAVE if power_save else FPS_NORMAL
	OS.low_processor_usage_mode = show_menu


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
