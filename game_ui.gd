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
func _button_rich(b: Button, bbcode: String, size: int, color := UI_TEXT) -> void:
	b.text = ""
	var l := _make_rich(size, color)
	l.fit_content = false
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 0)   # 밝은 버튼 위 어두운 글자라 테두리 없이
	l.text = "[center]%s[/center]" % bbcode
	if b.disabled:
		l.modulate.a = 0.45
	b.add_child(l)


## 버튼 안에 왼쪽 맞춘 글과 오른쪽 맞춘 글을 함께 얹는다 (강화 줄, v0.53)
func _button_two_sides(b: Button, left: String, right: String, size: int) -> void:
	b.text = ""
	for side in [["left", left], ["right", right]]:
		var l := _make_rich(size, UI_TEXT)
		l.fit_content = false
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.offset_left = 18
		l.offset_right = -22
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_constant_override("outline_size", 0)
		l.text = "[%s]%s[/%s]" % [side[0], side[1], side[0]]
		if b.disabled:
			l.modulate.a = 0.45
		b.add_child(l)


## 강화 단계 점: 올린 만큼 금색, 남은 만큼 흐리게
func _pips(level: int, top: int, size: int, empty: String = "ffffff50") -> String:   # empty = 아직 안 찬 점 색 (v0.99: 크림 버튼 위에선 흰색이 안 보여 어둡게)
	var t := _icon("pip")
	if t == null:
		return "%d/%d" % [level, top]
	var s := ""
	for i in top:
		s += "[img=%dx%d color=#%s]%s[/img]" % [size, size, UI_GOLD.to_html() if i < level else empty, t.resource_path]
	return s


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

	# 회관이 맞으면 화면 가장자리가 빨갛게 번쩍인다 (v0.95). 맨 먼저 넣어 다른 UI 뒤에 깔린다
	hall_vignette = ColorRect.new()
	hall_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	hall_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = _shader("""shader_type canvas_item;
uniform float a = 0.0;
void fragment() {
	vec2 d = abs(UV - 0.5) * 2.0;
	float e = max(d.x, d.y);
	COLOR = vec4(0.95, 0.08, 0.05, smoothstep(0.72, 1.0, e) * 0.75 * a);
}""")
	hall_vignette.material = vm
	hall_vignette.visible = false
	hud_layer.add_child(hall_vignette)

	# 왼쪽 위: 반투명 어두운 알약 안에 큰 줄(스테이지·회관·시간) + 작은 줄(적 체력, 산 것만 공격력·공속). 어두운 맵에서도 읽히게 (v0.33, v0.50 알약)
	# v0.89 (준기님 "숫자가 너무 많다"): 글자를 키우고(30→40, 20→28), 처치 수는 뺐다(결과 화면에 있다). 공격력·공속은 0이면 안 보인다
	var info_box := PanelContainer.new()
	info_box.add_theme_stylebox_override("panel", _round_box(HUD_PILL, 26, 18))
	info_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var top_col := VBoxContainer.new()   # 알약 + (어려움 판이면) 조건 알약을 위아래로
	top_col.position = Vector2(16, 16 + _safe_top())
	top_col.add_theme_constant_override("separation", 8)
	top_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer.add_child(top_col)
	top_col.add_child(info_box)
	var info_col := VBoxContainer.new()
	info_col.add_theme_constant_override("separation", 0)
	info_box.add_child(info_col)
	lbl_info = _make_rich(40, Color(1, 1, 1))
	info_col.add_child(lbl_info)
	lbl_info_sub = _make_rich(28, Color(0.85, 0.85, 0.85))
	info_col.add_child(lbl_info_sub)
	# v0.94: 어려움 판 조건 (한 줄에 하나씩). 판 시작에 두근거리고, 탑 수 제한을 다 채우면 그 줄이 빨개진다
	if (hard or weekly) and not rules.is_empty():
		var rules_box := PanelContainer.new()
		rules_box.add_theme_stylebox_override("panel", _round_box(HUD_RULES_BG, 20, 14))
		rules_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rules_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		top_col.add_child(rules_box)
		lbl_rules = _make_rich(26, Color(1, 0.95, 0.85))
		rules_box.add_child(lbl_rules)
		lbl_rules.text = _rules_lines(false)
		rules_box.pivot_offset = Vector2(20, 20)
		var tw := rules_box.create_tween().set_loops(3)
		tw.tween_property(rules_box, "scale", Vector2.ONE * 1.12, 0.35)
		tw.tween_property(rules_box, "scale", Vector2.ONE, 0.35)

	# v0.10.0 끝없는 판: 고른 카드를 작은 그림 줄로 (처음엔 숨김, 카드를 고르면 보인다)
	lbl_perks = null
	if endless:
		var perk_box := PanelContainer.new()
		perk_box.add_theme_stylebox_override("panel", _round_box(HUD_PILL, 20, 12))
		perk_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		perk_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		perk_box.visible = false
		top_col.add_child(perk_box)
		lbl_perks = _make_rich(30, Color(1, 1, 1))
		lbl_perks.autowrap_mode = TextServer.AUTOWRAP_WORD
		lbl_perks.custom_minimum_size = Vector2(440, 0)   # 카드가 많아지면 줄을 바꾼다
		perk_box.add_child(lbl_perks)

	# 오른쪽 위: 코인 수 (화면에서 가장 큰 글자, 홈 화면 보석 알약과 같은 받침)
	lbl_coins = _make_rich(50, Color(1.0, 0.86, 0.25))
	lbl_coins.fit_content = false
	lbl_coins.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_coins.add_theme_stylebox_override("normal", _round_box(HUD_PILL, 34, 20))
	lbl_coins.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	lbl_coins.offset_left = -236
	lbl_coins.offset_right = -16
	lbl_coins.offset_top = 16 + _safe_top()
	lbl_coins.offset_bottom = 92 + _safe_top()
	lbl_coins.pivot_offset = Vector2(220, 38)
	hud_layer.add_child(lbl_coins)

	# 코인 숫자 아래: 일시정지 (v0.95 배속 버튼은 뺐다. 준기님: 자동 전투가 아니라 필요 없다)
	var pause := _hud_button("", _pause_game, Vector2(-100, 108 + _safe_top()))
	pause.icon = _icon("pause")
	pause.expand_icon = true
	pause.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause.add_theme_constant_override("icon_max_width", 40)

	_build_minimap()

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


## 오른쪽 위 작은 지도 (v0.15.0, 단비님: 갈림길이 몇 개였는지, 내가 어디 있는지 모르겠다). 길·회관·탑·적·왕을 점으로 그린다.
## 1-1을 처음 할 때(안내가 나오는 판)만 없다 (v0.22.1: 깬 뒤의 1-1·어려움·끝없음에는 보인다). 누르는 입력은 그대로 조이스틱으로 간다
func _build_minimap() -> void:
	minimap = null
	if current_stage == 0 and cleared == 0 and not hard and not endless:
		return
	var span := Vector2(bounds_max.x - bounds_min.x, bounds_max.z - bounds_min.z)
	var pad := 8.0
	var k := minf((MINIMAP_SIZE.x - pad * 2.0) / span.x, (MINIMAP_SIZE.y - pad * 2.0) / span.y)
	minimap = Control.new()
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.clip_contents = true
	var sz := span * k + Vector2.ONE * pad * 2.0
	minimap.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -16.0 - sz.x
	minimap.offset_right = -16.0
	minimap.offset_top = 204.0 + _safe_top()
	minimap.offset_bottom = minimap.offset_top + sz.y
	minimap.draw.connect(_draw_minimap.bind(k, pad))
	hud_layer.add_child(minimap)


func _draw_minimap(k: float, pad: float) -> void:
	var at := func(p: Vector3) -> Vector2:
		return Vector2(p.x - bounds_min.x, p.z - bounds_min.z) * k + Vector2.ONE * pad
	minimap.draw_style_box(_round_box(Color(0.08, 0.10, 0.12, 0.62), 14, 0), Rect2(Vector2.ZERO, minimap.size))
	# 길: 아직 안 열린 길은 흐리게
	for open in [false, true]:
		for lane in lanes:
			if (elapsed >= float(lane.open_at)) != open:
				continue
			var line := PackedVector2Array()
			for p in lane.pts:
				line.append(at.call(p))
			minimap.draw_polyline(line, Color(0.93, 0.84, 0.62, 0.95 if open else 0.35), 6.0, true)
	for t in towers:
		minimap.draw_circle(at.call(t.pos), 3.5, Color(0.55, 0.85, 1.0))
	# 적: 많을 때는 500마리라 같은 자리(3px 칸)는 한 번만 찍는다
	var seen := {}
	for e in enemies:
		var q: Vector2 = at.call(e.pos)
		if e.boss:
			minimap.draw_circle(q, 6.0, Color(0.75, 0.10, 0.85))
			continue
		var cell := Vector2i(q / 3.0)
		if not seen.has(cell):
			seen[cell] = true
			minimap.draw_rect(Rect2(q - Vector2(2, 2), Vector2(4, 4)), Color(0.95, 0.15, 0.12))
	for d in danger_spots:   # 회관이 곧 맞을 길: 빨간 고리가 커졌다 작아진다 (v0.15.1)
		var beat := 0.5 + 0.5 * sin(elapsed * 10.0)
		minimap.draw_arc(at.call(d), 8.0 + 5.0 * beat, 0.0, TAU, 20, Color(1.0, 0.25, 0.2), 3.5, true)
	var hall: Vector2 = at.call(lanes[0].pts[lanes[0].pts.size() - 1])
	minimap.draw_rect(Rect2(hall - Vector2(8, 8), Vector2(16, 16)), Color(1, 1, 1))
	minimap.draw_rect(Rect2(hall - Vector2(6, 6), Vector2(12, 12)), Color(0.20, 0.45, 0.95))
	if dragon_at != Vector3.INF:   # 드래곤 칸 (v0.20.0): 주황 마름모
		var dq: Vector2 = at.call(dragon_at)
		for r in [[8.0, Color(0.10, 0.08, 0.05)], [5.5, Color(1.0, 0.55, 0.15)]]:
			minimap.draw_colored_polygon(PackedVector2Array([dq + Vector2(0, -r[0]), dq + Vector2(r[0], 0), dq + Vector2(0, r[0]), dq + Vector2(-r[0], 0)]), r[1])
	var me: Vector2 = at.call(king.position)
	minimap.draw_circle(me, 8.5, Color(0.10, 0.08, 0.05))
	minimap.draw_circle(me, 6.5, Color(1.0, 0.82, 0.15))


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
	b.offset_bottom = offset.y + 80.0
	_style_states(b, UI_CREAM, 40)   # 동그라미 버튼 (v0.50)
	b.pressed.connect(on_press)
	hud_layer.add_child(b)
	return b


func _pause_game() -> void:
	if not playing:
		return
	_release_joystick()
	get_tree().paused = true
	var box := _make_overlay(Color(0, 0, 0, 0.6))
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS   # 멈춘 동안에도 버튼이 눌려야 한다
	var col := _make_card(box, 560)
	col.add_child(_centered_label("일시정지", 48, Color(1, 1, 1)))
	var go := _make_button("계속하기", _resume_game, false)
	_style_button(go, true)
	col.add_child(go)
	col.add_child(_make_button("설정", _pause_settings, false))
	col.add_child(_make_button("다시 하기", _start_stage.bind(current_stage), false))
	var quit := _make_button("포기하기", _ask_give_up, false)   # v0.13.0 (준기님): 스테이지 선택 대신. 버틴 만큼 보석을 받고 끝낸다
	_style_states(quit, UI_RED, 18)
	col.add_child(quit)


## 포기 확인 창 (v0.13.0). 지금 끝내면 받을 보석을 같이 보여 준다
func _ask_give_up() -> void:
	menu_layer.queue_free()
	var box := _make_overlay(Color(0, 0, 0, 0.6))
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var col := _make_card(box, 560)
	col.add_child(_centered_label("정말 포기할까요?", 44, Color(1, 1, 1)))
	col.add_child(_centered_rich("지금까지 버틴 만큼  %s +%d" % [_img("gem", 44), _give_up_gems()], 32, Color(0.6, 0.85, 1.0)))
	col.add_child(_gap(6))
	var yes := _make_button("포기하기", _give_up, false)
	_style_states(yes, UI_RED, 18)
	col.add_child(yes)
	var no := _make_button("계속하기", _back_to_pause, false)
	_style_button(no, true)
	col.add_child(no)


func _back_to_pause() -> void:
	menu_layer.queue_free()
	_pause_game()


func _give_up() -> void:
	menu_layer.queue_free()
	get_tree().paused = false
	gave_up = true
	_end_game(false)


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
	menu_popup = false
	if menu_page == "stages" and _should_show_update():
		menu_popup = true
		_make_overlay(Color(0, 0, 0, 0.5))
		_show_update(_show_menu_page.bind("stages", menu_world))
		return
	if menu_page == "stages" and _should_show_news():
		menu_popup = true
		_make_overlay(Color(0, 0, 0, 0.5))
		_show_news(news_seen, _show_menu_page.bind("stages", menu_world))
		return
	if menu_page == "stages" and _should_tip_upgrade():
		menu_popup = true
		_make_overlay(Color(0, 0, 0, 0))
		_show_upgrade_tip(_show_menu_page.bind("stages", menu_world))
		return
	# 뒤의 마을 장면(_build_menu_scene)을 살짝 어둡게. 강화·설정은 글이 많아 더 어둡게
	var box := _make_overlay(Color(0, 0, 0, 0.15 if menu_page == "stages" else 0.5))
	if menu_page == "upgrades":
		_build_upgrade_page(box)
	elif menu_page == "settings":
		_build_settings_page(box, _leave_settings_home)
	elif menu_page == "achieve":
		_build_achieve_page(box)
	elif menu_page == "king":
		_build_king_page(box)
	else:
		_build_stage_page(box)
	# 화면 맨 아래 가운데: 버전 표기 (v0.54~v0.98엔 스튜디오 로고도 있었으나 폭 107px라 안 읽혀서 뺌, v0.99. 로고는 부팅 화면에). 뒤 마을(회관 지붕 등)과 섞이지 않게 반투명 어두운 알약 바탕
	var pill := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(UI_INK, 0.55)
	sb.set_corner_radius_all(22)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	pill.add_theme_stylebox_override("panel", sb)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(row)
	var ver := _make_label(_version(), 22, Color(1, 1, 1, 0.8))
	ver.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	# 버전 글자를 5번 누르면 테스트용 "전부 열기" 버튼이 나타난다
	ver.mouse_filter = Control.MOUSE_FILTER_STOP
	ver.gui_input.connect(_on_version_tap)
	row.add_child(ver)
	menu_layer.add_child(pill)
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pill.position.y -= 20


## 홈 화면 뒤 배경 (v0.50): 보고 있는 월드의 첫 스테이지 마을을 위에서 내려다본다.
## 움직이지 않아서 홈 화면의 "바뀔 때만 그리기"(low_processor_usage_mode)가 그대로 먹는다
func _build_menu_scene() -> void:
	var keep := current_stage
	current_stage = menu_world * Data.STAGES_PER_WORLD   # 월드 색(_theme)과 나무 배치 씨앗
	stage = Data.STAGES[current_stage].duplicate()
	# 적·코인·병사 묶음(_build_shared_resources)은 판에서만 쓰니 만들지 않는다 (v0.52, 홈 들어올 때 가볍게)
	_build_lanes()
	_build_world()
	current_stage = keep
	for n in [lbl_hall, hall_bar_fill, hall_bar_plate]:
		n.visible = false
	var path: PackedVector3Array = lanes[0].pts
	var hall_pos := path[path.size() - 1]
	cam.fov = 60.0
	cam.position = hall_pos + MENU_CAM_FROM
	cam.look_at(hall_pos + MENU_CAM_AT)


func _show_menu_page(page: String, world: int) -> void:
	if world != menu_world:   # 월드를 바꾸면 뒤 장면도 그 월드로 (장면을 다시 읽는다)
		menu_page = page
		menu_world = world
		menu_pick = -1
		get_tree().reload_current_scene()
		return
	menu_page = page
	if page != "upgrades":
		refund_armed = false
	menu_world = world
	menu_layer.queue_free()
	_build_menu()


## 홈 화면 (v0.50, docs/research-ui.md 3절): 뒤에 마을 3D 장면, 위에 제목·보석, 가운데 모드 탭 + 스테이지 지도(동그란 칸 5개) + 고른 판 설명,
## 아래에 큰 금색 "시작" 하나와 강화·설정 동그라미 버튼. 글자는 줄이고 아이콘·숫자로
func _build_stage_page(box: VBoxContainer) -> void:
	_build_home_top()
	box.add_theme_constant_override("separation", 20)
	# v0.99: 제목을 가운데 크게 (왼쪽 위 46은 뒤 마을에 묻혔다)
	box.add_child(_centered_label("Coin Castle", 64, Color(1.0, 0.86, 0.25)))
	# 월드 고르기: ◀ 월드 1 · 푸른 들판 ▶
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var world_count: int = Data.WORLDS.size()
	var prev := _make_button("◀", _show_menu_page.bind("stages", menu_world - 1), menu_world <= 0)
	var nxt := _make_button("▶", _show_menu_page.bind("stages", menu_world + 1), menu_world >= world_count - 1)
	for b in [prev, nxt]:
		b.custom_minimum_size = Vector2(80, 72)
	row.add_child(prev)
	var wl := _centered_label("월드 %d · %s" % [menu_world + 1, Data.WORLDS[menu_world]], 32, Color(1, 1, 1))
	wl.custom_minimum_size = Vector2(380, 72)
	wl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(wl)
	row.add_child(nxt)
	box.add_child(row)
	row.visible = not weekly   # 주간 탭에는 월드 고르기가 필요 없다
	box.add_child(_mode_tabs())
	if weekly:
		_build_weekly_part(box)
	else:
		_build_stage_part(box)
	_build_home_bottom(box)


## 홈: 월드 지도 + 고른 판 + 시작 (보통·어려움·무한 탭)
func _build_stage_part(box: VBoxContainer) -> void:
	# 스테이지 지도와 고른 판
	var first := menu_world * Data.STAGES_PER_WORLD
	if menu_pick < first or menu_pick >= first + Data.STAGES_PER_WORLD or not _stage_playable(menu_pick):
		menu_pick = _default_pick()
	if hard and not _hard_tier_open(menu_pick, hard_tier):
		hard_tier = _default_tier(menu_pick)   # v0.89: 고른 단계가 이 판에서 아직 안 열렸으면
	box.add_child(_stage_map(first))
	box.add_child(_stage_card(menu_pick))
	var go := _make_button("시작", _start_stage.bind(menu_pick), not _stage_playable(menu_pick) or (hard and not _hard_tier_open(menu_pick, hard_tier)))
	_style_button(go, true)
	go.custom_minimum_size = Vector2(520, 112)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.add_theme_font_size_override("font_size", 50)
	box.add_child(go)
	_add_daily_bubble(go)


## 홈 아래: 강화·왕·설정·업적 동그라미
func _build_home_bottom(box: VBoxContainer) -> void:
	# 강화·설정: 아이콘 동그라미 + 아래 작은 글자
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 36)   # v0.11.0: 버튼 4개(강화·왕·설정·업적)라 48에서 줄임
	var up_btn := _round_icon_button("gem", "강화", _show_menu_page.bind("upgrades", menu_world))
	if _spent_gems() == 0 and gems >= UPGRADE_TIP_GEMS:
		_add_ready_dot(up_btn.get_child(0) as Button, 1)   # v0.14.0: 첫 강화를 살 때까지 빨간 점
	bottom.add_child(up_btn)
	bottom.add_child(_round_icon_button("crown", "왕", _show_menu_page.bind("king", menu_world)))   # v0.90 왕 꾸미기
	bottom.add_child(_round_icon_button("gear", "설정", _show_menu_page.bind("settings", menu_world)))
	var trophy := _round_icon_button("trophy", "업적", _show_menu_page.bind("achieve", menu_world))   # v0.11.0: 받을 업적이 있으면 빨간 점 + 개수
	_add_ready_dot(trophy.get_child(0) as Button, _achieve_ready_count())
	bottom.add_child(trophy)
	box.add_child(bottom)
	if _is_test_build() and cheat_taps >= 5 and _unlocked_count() < Data.STAGES.size():
		var cheat := _make_button("전부 열기 + 보석 (테스트용)", _unlock_all, false)
		cheat.custom_minimum_size = Vector2(480, 56)
		cheat.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cheat.add_theme_font_size_override("font_size", 20)
		box.add_child(cheat)


## 홈 화면 맨 위 오른쪽: 보석 수 (판 화면 코인 수처럼 어두운 알약 받침). 제목은 v0.99부터 가운데 위(_build_stage_page)
func _build_home_top() -> void:
	var pill := _make_rich(36, Color(1, 1, 1))
	pill.fit_content = false
	pill.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pill.text = "[right]%s %d[/right]" % [_img("gem", 40), gems]
	pill.add_theme_stylebox_override("normal", _round_box(Color(0, 0, 0, 0.45), 30, 18))
	pill.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	pill.offset_left = -230
	pill.offset_right = -24
	pill.offset_top = 20 + _safe_top()
	pill.offset_bottom = 82 + _safe_top()
	menu_layer.add_child(pill)


## 보통·어려움·끝없음 탭 (아이콘: 별 · 해골 · 무한). 고른 탭은 금색
func _mode_tabs() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	# v0.25.0: 끝없음 -> 무한, 주간 도전 탭 추가. v0.26.0: 무한 탭을 뺐다 (준기님: 주간 도전으로 대체). 끝없는 판 코드는 주간 도전이 쓴다
	for m in [["normal", "star", "보통"], ["hard", "kills", "어려움"], ["weekly", "trophy", "주간 도전"]]:
		var on: bool = (m[0] == "hard" and hard) or (m[0] == "endless" and endless and not weekly) or (m[0] == "weekly" and weekly) or (m[0] == "normal" and not hard and not endless)
		var b := _make_button(str(m[2]), _set_mode.bind(str(m[0])), false)
		_style_button(b, on)
		b.custom_minimum_size = Vector2(196, 72)
		b.add_theme_font_size_override("font_size", 26)
		b.icon = _icon(str(m[1]))
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 40)
		row.add_child(b)
	return row


func _set_mode(m: String) -> void:
	hard = m == "hard"
	weekly = m == "weekly"
	endless = m == "endless" or weekly
	menu_pick = -1
	_show_menu_page("stages", menu_world)


## 이 모드에서 스테이지 i를 할 수 있나 (보통: 앞 판을 깼다, 어려움: _hard_open, 끝없음: 보통으로 깼다)
func _stage_playable(i: int) -> bool:
	if i < 0 or i >= Data.STAGES.size():
		return false
	if hard:
		return _hard_open(i)
	if endless:
		return int(stars.get(i, 0)) > 0
	return i < _unlocked_count()


## 처음 고를 판: 이 월드에서 할 수 있는 판 중 아직 별이 없는 첫 판, 다 깼으면 마지막 판
func _default_pick() -> int:
	var first := menu_world * Data.STAGES_PER_WORLD
	var last := first
	for k in Data.STAGES_PER_WORLD:
		var i := first + k
		if not _stage_playable(i):
			continue
		last = i
		if not endless and int((hard_stars if hard else stars).get(i, 0)) == 0:
			return i
	return last


func _pick_stage(i: int) -> void:
	menu_pick = i
	if hard:
		hard_tier = _default_tier(i)
	_show_menu_page("stages", menu_world)


## 스테이지 지도: 모래길로 이은 동그란 칸 5개. 칸 안에 번호(잠기면 자물쇠), 아래에 별, 오른쪽 위에 새 탑·새 적 아이콘
func _stage_map(first: int) -> Control:
	var map := Control.new()
	map.custom_minimum_size = Vector2(640, 250)
	map.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var pts := PackedVector2Array()
	for k in Data.STAGES_PER_WORLD:
		pts.append(Vector2(64 + k * 128, 78 if k % 2 == 0 else 150))
	for w in [[34.0, UI_INK], [22.0, Color(0.95, 0.86, 0.62)]]:
		var line := Line2D.new()
		line.points = pts
		line.width = w[0]
		line.default_color = w[1]
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		map.add_child(line)
	for k in Data.STAGES_PER_WORLD:
		var i := first + k
		var ok := _stage_playable(i)
		var node := Button.new()
		node.position = pts[k] - Vector2(46, 46)
		node.size = Vector2(92, 92)
		node.disabled = not ok
		node.add_theme_font_override("font", font)
		node.add_theme_font_size_override("font_size", 44)
		_style_states(node, UI_GOLD if i == menu_pick else UI_CREAM, 46)
		if ok:
			node.text = str(k + 1)
		else:
			node.icon = _icon("lock")
			node.expand_icon = true
			node.add_theme_constant_override("icon_max_width", 46)
			node.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		node.pressed.connect(_pick_stage.bind(i))
		map.add_child(node)
		if ok and not endless:
			var st := _make_rich(20, Color(1, 1, 1))
			st.fit_content = false
			st.text = "[center]%s[/center]" % (_pips(_tiers_cleared(i), 3, 24) if hard else _star_icons(int(stars.get(i, 0)), 28))   # v0.89: 어려움은 깬 단계 점 3개
			st.position = pts[k] + Vector2(-60, 50)
			st.size = Vector2(120, 36)
			map.add_child(st)
		if i < Data.STAGES.size() and str(Data.STAGES[i]["new"]) != "" and not hard and not endless and i < _unlocked_count():
			var badge := TextureRect.new()
			badge.texture = _icon(_new_icon(str(Data.STAGES[i]["new"])))
			badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			badge.position = pts[k] + Vector2(18, -64)
			badge.size = Vector2(44, 44)
			badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			map.add_child(badge)
	return map


## 고른 판 설명 카드: 이름 + 한 줄 (새 탑·새 적 / 어려움 조건 / 끝없음 기록 / 잠김)
func _stage_card(i: int) -> Control:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(600, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", _ui_box(UI_CREAM, 22, 0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	var title_lbl := _make_rich(34, UI_TEXT)
	title_lbl.add_theme_constant_override("outline_size", 0)
	title_lbl.text = "[center]%s  %s[/center]" % [_stage_id(i), Data.STAGES[i].name] if i < Data.STAGES.size() else "[center]준비 중[/center]"
	col.add_child(title_lbl)
	var line := ""
	var what := str(Data.STAGES[i]["new"]) if i < Data.STAGES.size() else ""
	if not _stage_playable(i):
		line = "%s 보통 판으로 먼저 깨기" % _img("lock", 28) if (endless or (hard and i >= cleared)) else "%s 앞 판을 깨면 열림" % _img("lock", 28)
	elif hard:
		col.add_child(_tier_row(i))   # v0.89: 도전 1·2·3단계 고르기
		line = "%s %s" % [_img("kills", 28), _rules_text(_tier_rules(i, hard_tier))]
	elif endless:
		var best := int(endless_best.get(i, 0))
		line = "%s 최고 %d초" % [_img("time", 28), best] if best > 0 else "%s 기록 없음" % _img("time", 28)
	elif what != "":
		line = "%s 새 %s · %s" % [_img(_new_icon(what), 30), "탑" if _new_is_tower(what) else "적", what]
	if line != "":
		var sub := _make_rich(24, UI_TEXT)
		sub.add_theme_constant_override("outline_size", 0)
		sub.text = "[center]%s[/center]" % line
		col.add_child(sub)
	return card


## 동그라미 아이콘 버튼 + 아래 작은 글자 (홈의 강화·설정)
func _round_icon_button(icon_key: String, caption: String, on_press: Callable) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	var b := Button.new()
	b.custom_minimum_size = Vector2(104, 104)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.icon = _icon(icon_key)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 64)
	_style_states(b, UI_CREAM, 52)
	b.pressed.connect(on_press)
	col.add_child(b)
	col.add_child(_centered_label(caption, 24, Color(1, 1, 1)))
	return col


func _build_upgrade_page(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 10)   # v0.23.0: 강화가 10줄이 되어 16:9 폰에서도 한 화면에 들게
	box.add_child(_centered_label("강화", 56, Color(1.0, 0.86, 0.25)))
	box.add_child(_centered_rich("%s %d" % [_img("gem", 36), gems], 30, Color(0.75, 0.9, 1.0)))
	# v0.53: 한 줄 = 왼쪽 [아이콘 이름 단계 점] + 오른쪽 [지금 효과  보석 가격]. 다 올리면 가격 대신 점이 전부 금색
	for key in Data.UPGRADES:
		var u: Dictionary = Data.UPGRADES[key]
		var level: int = upgrades.get(key, 0)
		var costs: Array = u.costs
		var now := "+%s%s" % [_fmt_amount(float(u.per) * level), u.unit]
		# v0.99: 아직 올릴 수 있으면 사면 어떻게 되는지("+5% → +10%", 0단계는 "→ +5%"). 전엔 0단계에 "+0%"만 보였다
		if level < costs.size():
			var nxt := "+%s%s" % [_fmt_amount(float(u.per) * (level + 1)), u.unit]
			now = ("→ %s" % nxt) if level == 0 else ("%s → %s" % [now, nxt])
		var right := "[color=#%s]%s[/color]" % [Color(UI_TEXT, 0.7).to_html(), now]
		var disabled := true
		if level < costs.size():
			var cost: int = costs[level]
			right += "    %s%d" % [_img("gem", 30), cost]
			disabled = gems < cost
		var maxed := level >= costs.size()
		var b := _make_button("", _buy_upgrade.bind(key), disabled and not maxed)
		b.custom_minimum_size = Vector2(600, 74)
		_button_two_sides(b, "%s %s  %s" % [_img(str(u.icon), 52), u.short, _pips(level, costs.size(), 22, Color(UI_TEXT, 0.35).to_html())], right, 28)
		if maxed:   # 다 올린 줄은 "보석 모자람"(회색)과 헷갈리지 않게 크림색 그대로 두고 누르지만 못하게
			b.disabled = true
			b.add_theme_stylebox_override("disabled", _ui_box(UI_CREAM, 18, UI_DEPTH))
		box.add_child(b)
	var spent := _spent_gems()
	# v0.99: 되돌릴 것이 없으면(0) 되돌리기 줄을 아예 안 보인다
	var refund_text := "한 번 더 누르면 되돌립니다" if refund_armed else "되돌리기  %s%d" % [_img("gem", 26), spent]
	var rb := _make_button("", _refund_upgrades, spent == 0)
	_button_rich(rb, refund_text, 24, Color(0.8, 0.15, 0.1) if refund_armed else UI_TEXT)
	if spent > 0:
		box.add_child(rb)
	else:
		rb.queue_free()
	box.add_child(_make_button("돌아가기", _show_menu_page.bind("stages", menu_world), false))


## 결과 화면 아래에 붙는 이번 판의 강화 단계. 준기님이 결과 화면을 찍어 보내면 어떤 강화로 깼는지 바로 알 수 있게.
## v0.53: 이름 대신 강화 화면과 같은 아이콘. 예: "강화 [보석]520" / "[코인]2/5  [회관]1/5  [베기]4/4  [이동]2/4" / "[결제]0/4  [기사]0/4  [자석]0/4"
func _upgrade_summary() -> String:
	var parts: Array = []
	for key in Data.UPGRADES:
		parts.append("%s%d/%d" % [_img(str(Data.UPGRADES[key].icon), 26), int(upgrades.get(key, 0)), Data.UPGRADES[key].costs.size()])
	var half := ceili(parts.size() / 2.0)
	# v0.9.2: 이번 판 적 체력 단계도 같이 (판 중 HUD에서는 뺐다)
	return "강화 %s%d   %s %d\n%s\n%s" % [_img("gem", 24), _spent_gems(), _img("enemy_hp", 24), _hp_level(), "   ".join(parts.slice(0, half)), "   ".join(parts.slice(half))]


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
	card.add_theme_stylebox_override("panel", _panel_box())
	card.custom_minimum_size = Vector2(620, 0)
	box.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	card.add_child(col)
	var won: bool = r.won
	col.add_child(_centered_label(str(r.title), 44, Color(1.0, 0.86, 0.25) if won else Color(1.0, 0.55, 0.45)))
	if int(r.get("stars", -1)) >= 0:
		col.add_child(_gap(6))
		col.add_child(_hall_star_bar(float(hall_hp) / maxf(1.0, float(hall_max))))
	col.add_child(_centered_rich(str(r.stats), 32, Color(0.95, 0.95, 0.95)))
	col.add_child(_gap(8))
	col.add_child(_centered_rich("%s +%d" % [_img("gem", 56), int(r.earned)], 48, Color(0.6, 0.85, 1.0)))
	var notes: Array = r.get("notes", [])
	if not notes.is_empty():
		col.add_child(_centered_rich("   ".join(notes), 24, Color(0.8, 0.85, 0.9)))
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
		first = _make_button("다음 스테이지", _next_stage, false)
		col.add_child(first)
	# v0.13.7: 강화를 한 번도 안 산 사람이 지면 "강화하러 가기"가 맨 위 금색. 그다음부터는 "다시 하기"가 금색이다
	var go_up: Button = null
	if hint.contains("추천 강화"):
		go_up = _make_button("", _go_upgrades, false)
		_button_rich(go_up, "%s 강화하러 가기" % _img("gem", 36), 30)
	var teach := go_up != null and _spent_gems() == 0
	if teach:
		col.add_child(go_up)
		first = go_up
	var retry := _make_button("다시 하기", _start_stage.bind(current_stage), false)
	col.add_child(retry)
	_style_button(first if first != null else retry, true)
	if go_up != null and not teach:
		col.add_child(go_up)
	col.add_child(_make_button("스테이지 선택", _go_menu, false))
	# 이번 판의 강화 단계: 준기님이 결과 화면을 찍어 보내면 어떤 강화로 했는지 알 수 있게 (작게)
	col.add_child(_gap(4))
	col.add_child(_centered_rich(_upgrade_summary(), 22, Color(0.86, 0.78, 0.66)))


## 새 버전 안내 (v0.17.0, 준기님): 켤 때마다 한 번. 억지로 막지 않는다 ("나중에"를 누르면 그대로 한다)
func _should_show_update() -> bool:
	return update_code > 0 and not update_later and not test_bot


func _show_update(next: Callable) -> void:
	menu_layer.queue_free()
	var col := _make_card(_make_overlay(Color(0, 0, 0, 0.5)), 600)
	col.add_child(_centered_label("새 버전이 나왔어요!", 48, Color(1.0, 0.86, 0.25)))
	col.add_child(_centered_label("플레이 스토어에서 업데이트해 주세요.\n진행 기록은 그대로 남아요", 30, Color(1, 1, 1)))
	col.add_child(_gap(8))
	var go := _make_button("업데이트하러 가기", func() -> void: OS.shell_open(STORE_URL), false)
	_style_button(go, true)
	col.add_child(go)
	col.add_child(_make_button("나중에", func() -> void:
		update_later = true
		next.call(), false))


## 새 소식 (v0.16.0, 준기님): 업데이트한 뒤 홈에 처음 오면 안 본 소식을 한 번 보여 준다. 처음 까는 사람에게는 안 보인다. 설정에서 다시 볼 수 있다
func _should_show_news() -> bool:
	if test_bot or int(Data.NEWS[0].code) <= news_seen:
		return false
	if cleared == 0 and gems == 0 and _spent_gems() == 0:
		news_seen = int(Data.NEWS[0].code)   # 처음 하는 사람: 바뀐 것이 뭔지 모르니 건너뛴다
		_save_progress()
		return false
	return true


## since보다 새 소식만 보여 준다 (0 = 전부). 닫으면 next
func _show_news(since: int, next: Callable) -> void:
	menu_layer.queue_free()
	var box := _make_overlay(Color(0, 0, 0, 0.5))
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS   # 일시정지 안의 설정에서도 눌리게
	var col := _make_card(box, 620)
	col.add_child(_centered_label("새 소식", 48, Color(1.0, 0.86, 0.25)))
	var shown := 0
	var skipped := 0
	for n in Data.NEWS:
		if int(n.code) <= since:
			break
		if shown >= NEWS_MAX_VERSIONS:   # v0.30.0 (준기님): 오래 안 켜면 소식이 쌓여 확인 버튼이 화면 밖으로 밀렸다. 최근 것만
			skipped += 1
			continue
		shown += 1
		col.add_child(_centered_label(str(n.ver), 24, Color(0.85, 0.80, 0.72)))
		for line in n.lines:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 18)
			var pic := TextureRect.new()
			pic.texture = _icon(str(line[0]))
			pic.custom_minimum_size = Vector2(64, 64)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(pic)
			row.add_child(_make_label(str(line[1]), 28, Color(1, 1, 1)))
			col.add_child(row)
	if skipped > 0:
		col.add_child(_centered_label("그 전 업데이트 %d개도 있었어요" % skipped, 22, Color(0.85, 0.80, 0.72)))
	col.add_child(_gap(6))
	var ok := _make_button("확인", func() -> void:
		news_seen = maxi(news_seen, int(Data.NEWS[0].code))
		_save_progress()
		next.call(), false)
	_style_button(ok, true)
	col.add_child(ok)


## 강화를 한 번도 안 산 사람이 살 만큼 보석을 모았고, 아직 안 알려 줬나 (v0.14.0)
## 단비님: 4-1까지 강화를 한 번도 안 샀다. 이기기만 하면 진 화면 안내를 못 본다
func _should_tip_upgrade() -> bool:
	return not upgrade_tip and not test_bot and _spent_gems() == 0 and gems >= UPGRADE_TIP_GEMS


func _next_stage() -> void:
	if _should_tip_upgrade():
		_show_upgrade_tip(_start_stage.bind(current_stage + 1))
	else:
		_start_stage(current_stage + 1)


## "왕을 강화해 보세요" 창. 버튼을 누르면 저장에 적어 두고 다시는 안 띄운다. later = "나중에"가 할 일
func _show_upgrade_tip(later: Callable) -> void:
	var done := func(next: Callable) -> void:
		upgrade_tip = true
		_save_progress()
		next.call()
	menu_layer.queue_free()
	var box := _make_overlay(Color(0, 0, 0, 0.6))
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	var col := _make_card(box, 600)
	col.add_child(_centered_label("왕을 강화해 보세요!", 48, Color(1.0, 0.86, 0.25)))
	col.add_child(_gap(4))
	col.add_child(_centered_rich("%s %d" % [_img("gem", 72), gems], 60, Color(0.6, 0.85, 1.0)))
	col.add_child(_gap(4))
	col.add_child(_centered_rich("판을 하면 모이는 보석으로\n왕과 회관을 영구히 키웁니다", 32, Color(1, 1, 1)))
	col.add_child(_gap(10))
	var go := _make_button("강화하러 가기", done.bind(_go_upgrades), false)
	_style_button(go, true)
	col.add_child(go)
	col.add_child(_make_button("나중에", done.bind(later), false))


## 결과 화면의 별 (v0.55): 남은 회관 체력바가 왼쪽부터 차오르고, 별 기준선(STAR_HP_RATIOS, 40%·80%)을 넘을 때
## 그 위의 별이 켜진다. 첫 별은 이기면 받으므로 바 왼쪽 끝(0%)에 둔다. 별 수는 _star_count와 같은 기준이라 따로 세지 않는다.
func _hall_star_bar(ratio: float) -> Control:
	const W := 540.0          # 전체 폭
	const STAR := 64.0        # 별 크기
	const BAR_H := 30.0       # 바 높이
	const PAD := STAR * 0.5   # 왼쪽 끝 별이 넘치지 않게
	const FILL_TIME := 1.2    # 0 -> 100%가 차는 시간(초)
	const DELAY := 0.35       # 창이 뜨고 차오르기 시작할 때까지
	var marks: Array = [0.0]  # 별 자리 (비율)
	for need in Data.STAR_HP_RATIOS:
		marks.append(float(need))
	ratio = clampf(ratio, 0.0, 1.0)
	var st := {"fill": 0.0, "lit_at": {}, "t": 0.0}   # 그릴 때 쓰는 상태 (람다가 같이 본다)
	var c := Control.new()
	c.custom_minimum_size = Vector2(W, STAR + 14 + BAR_H + 6)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.process_mode = Node.PROCESS_MODE_ALWAYS
	var bar_w := W - PAD * 2
	var bar_y := STAR + 14
	var back := _round_box(Color(0.16, 0.11, 0.07), 10, 0)
	back.set_border_width_all(3)
	back.border_color = UI_INK
	var front := _round_box(Color(0.25, 0.55, 0.95), 8, 0)
	var star_tex := _icon("star")
	c.draw.connect(func() -> void:
		c.draw_style_box(back, Rect2(PAD, bar_y, bar_w, BAR_H))
		var fw := bar_w * float(st.fill)
		if fw > 4.0:
			c.draw_style_box(front, Rect2(PAD + 3, bar_y + 3, maxf(fw - 6, 10.0), BAR_H - 6))
		for i in marks.size():
			var x := PAD + bar_w * float(marks[i])
			if i > 0:   # 기준선
				c.draw_line(Vector2(x, bar_y - 6), Vector2(x, bar_y + BAR_H + 4), UI_CREAM, 4.0)
			var lit: bool = st.lit_at.has(i)
			var pop := 1.0
			if lit:   # 켜질 때 잠깐 커졌다 돌아온다
				var a := clampf((float(st.t) - float(st.lit_at[i])) / 0.25, 0.0, 1.0)
				pop = 1.0 + 0.35 * sin(a * PI)
			var s := STAR * pop
			var rect := Rect2(x - s * 0.5, STAR * 0.5 - s * 0.5, s, s)
			if star_tex != null:
				c.draw_texture_rect(star_tex, rect, false, Color(1, 1, 1, 1.0 if lit else 0.22))
			else:
				c.draw_string(c.get_theme_default_font(), rect.position + Vector2(0, s * 0.8), "★" if lit else "☆", HORIZONTAL_ALIGNMENT_CENTER, s, int(s * 0.8), Color(1.0, 0.82, 0.2))
	)
	var step := func(t: float) -> void:
		st.t = t
		st.fill = clampf((t - DELAY) / FILL_TIME, 0.0, ratio)
		for i in marks.size():
			if not st.lit_at.has(i) and float(st.fill) >= float(marks[i]) and t >= DELAY:
				st.lit_at[i] = t
				if snd_coin != null:   # 별이 켜질 때마다 한 음씩 높게
					snd_coin.pitch_scale = 1.0 + 0.25 * i
					_play(snd_coin)
		c.queue_redraw()
	var total := DELAY + FILL_TIME * ratio + 0.5
	c.ready.connect(func() -> void:
		var tw := c.create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_method(step, 0.0, total, total)
	)
	return c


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


## 버튼·창 상자 (v0.50): 굵은 어두운 테두리 + 아래로 depth px 두께(그림자를 아래로 밀어서). depth 0 = 두께 없음(창)
func _ui_box(color: Color, radius: int, depth: int) -> StyleBoxFlat:
	var sb := _round_box(color, radius, 16)
	sb.set_border_width_all(UI_BORDER)
	sb.border_color = UI_INK
	if depth > 0:
		sb.shadow_color = UI_INK
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(0, depth)
	return sb


## 버튼 상태마다 상자: 보통 / 손가락 올림(조금 밝게) / 누름(두께가 줄어 눌린 것처럼) / 못 누름(회색)
func _style_states(b: Button, base: Color, radius: int) -> void:
	b.add_theme_stylebox_override("normal", _ui_box(base, radius, UI_DEPTH))
	b.add_theme_stylebox_override("hover", _ui_box(base.lightened(0.08), radius, UI_DEPTH))
	b.add_theme_stylebox_override("pressed", _ui_box(base.darkened(0.12), radius, 2))
	b.add_theme_stylebox_override("disabled", _ui_box(UI_GRAY, radius, UI_DEPTH))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(key, UI_TEXT)
	b.add_theme_color_override("font_disabled_color", Color(UI_TEXT, 0.45))


## 버튼 겉모양 (v0.50): primary = 금색(가장 먼저 누를 것), 나머지 = 크림색. 둘 다 어두운 글자
func _style_button(b: Button, primary: bool) -> void:
	_style_states(b, UI_GOLD if primary else UI_CREAM, 18)


## 창(결과·일시정지) 판 (v0.50): 나무색 면 + 버튼과 같은 굵은 테두리·아래 두께. 흰 글자(검은 테두리)가 잘 읽힌다
func _panel_box() -> StyleBoxFlat:
	var sb := _ui_box(Color(0.40, 0.27, 0.17), 26, UI_DEPTH + 3)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	sb.content_margin_bottom = 28
	return sb


## 화면 가운데 창 하나를 만들어 그 안의 세로 상자를 돌려준다
func _make_card(box: VBoxContainer, width: float) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_box())
	card.custom_minimum_size = Vector2(width, 0)
	box.add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	card.add_child(col)
	return col


## 진 판의 결과 화면에 붙는 강화 권유. stages.gd의 UPGRADE_HINT 순서대로, 아직 끝까지 안 올린 첫 강화를 권한다.
## 보석이 모자라면 몇 개 더 필요한지 말한다. 다 올렸으면 빈 문자열.
## v0.13.7: 강화를 한 번도 안 산 사람에게는 강화가 무엇인지 한 줄로 알리고, 지금 살 수 있는 것(없으면 가장 싼 것)을 권한다.
## (단비님: 보석 약 580개를 모으고도 강화를 안 삼)
func _upgrade_hint() -> String:
	var first_time := _spent_gems() == 0
	var pick := ""
	for key in Data.UPGRADE_HINT:
		var level := int(upgrades.get(key, 0))
		var costs: Array = Data.UPGRADES[key].costs
		if level >= costs.size():
			continue
		if not first_time:
			pick = key
			break
		if gems >= int(costs[level]):
			pick = key
			break
		if pick == "" or int(costs[level]) <= int(Data.UPGRADES[pick].costs[int(upgrades.get(pick, 0))]):
			pick = key
	if pick == "":
		return ""
	var cost := int(Data.UPGRADES[pick].costs[int(upgrades.get(pick, 0))])
	var what := "%s %s" % [_img(str(Data.UPGRADES[pick].icon), 36), Data.UPGRADES[pick].label if first_time else Data.UPGRADES[pick].short]   # 처음인 사람은 "결제" 같은 줄임말을 모른다
	if gems >= cost:
		return ("보석으로 강화하면 더 오래 버틸 수 있습니다\n" if first_time else "") + "추천 강화  %s  %s%d" % [what, _img("gem", 28), cost]
	return ("보석을 모으면 강화할 수 있습니다\n" if first_time else "") + "%s%d 더 모으면  %s" % [_img("gem", 28), cost - gems, what]


func _go_upgrades() -> void:
	get_tree().paused = false
	show_menu = true
	menu_pick = -1
	menu_page = "upgrades"
	menu_world = current_stage / Data.STAGES_PER_WORLD
	get_tree().reload_current_scene()


func _update_camera(delta: float) -> void:
	# 세로 화면은 좌우가 좁으니 시야각을 넓힌다
	var vp := get_viewport().get_visible_rect().size
	cam.fov = CAM_FOV_PORTRAIT if vp.x < vp.y else CAM_FOV_LANDSCAPE
	var want := (test_cam_at if test_cam_on else king.position) + CAM_OFFSET   # --camat=x:z 이면 그 자리를 비춘다 (화면 찍기용)
	cam_base = cam_base.lerp(want, clampf(delta * 5.0, 0.0, 1.0))
	cam.position = cam_base + Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * shake


## 스테이지의 "new"(처음 나오는 것)의 아이콘: 탑이면 그 탑 아이콘, 적이면 빨간 졸병 (v0.50)
func _new_icon(what: String) -> String:
	for type in Data.TOWERS:
		var label := str(Data.TOWERS[type].label)
		if what == label or what == label + "탑":
			return "tower_" + type
	return "enemy"


## 스테이지의 "new"(처음 나오는 것)가 탑이면 true, 적이면 false. 탑 이름은 "화살탑"처럼 label + "탑"이거나 "병영".
func _new_is_tower(what: String) -> bool:
	for t in Data.TOWERS.values():
		if what == str(t.label) or what == str(t.label) + "탑":
			return true
	return false


func _update_hud() -> void:
	if minimap != null and absf(elapsed - minimap_t) >= MINIMAP_GAP:
		minimap_t = elapsed
		minimap.queue_redraw()
	if perk_dirty:
		_refresh_perk_row()
	lbl_coins.scale = Vector2.ONE * (1.0 + 0.3 * hud_pop)
	_update_hall_bar()
	# 큰 줄: 스테이지 · 회관 · 시간. 작은 줄: 탑 수 제한 · 판 안 강화 (없으면 줄을 숨김)
	# v0.48: 낱말 대신 아이콘 + 숫자 (회관 = 성, 시간 = 시계, 탑 +n = 칼, 공속 = 빨리 감기, 처치 = 해골, 적 체력 = 하트)
	# v0.52: 숫자가 하나라도 바뀐 프레임에만 글을 다시 넣는다 (글을 넣으면 아이콘 글을 다시 해석하고 다시 배치한다)
	var secs := int(elapsed) if endless else maxi(0, int(float(stage.time) - elapsed))
	var now := [coins, hall_hp, secs, tower_bonus, roundi(RATE_STEP * 100.0 * rate_bonus), kills, _hp_level(), towers.size()]
	if now == hud_last:
		return
	var warn := hall_hp * 10 <= hall_max * 3
	if hud_last.is_empty() or warn != (int(hud_last[1]) * 10 <= hall_max * 3):
		lbl_info.add_theme_color_override("default_color", Color(1.0, 0.5, 0.4) if warn else Color(1, 1, 1))
	hud_last = now
	if hud_img.is_empty():   # 아이콘 글은 한 번만 만든다
		for k in [["coin", 44], ["hall", 50], ["time", 36], ["attack", 30], ["rate", 30], ["enemy_hp", 30], [HUD_TOWER_ICON, 30]]:
			hud_img[k[0]] = _img(str(k[0]), int(k[1]))
	lbl_coins.text = "[right]%s %d[/right]" % [hud_img.coin, coins]
	lbl_info.text = "%s   %s %d   %s %d" % [_stage_id(current_stage), hud_img.hall, hall_hp, hud_img.time, secs]
	# v0.9.2 (준기님): 적 체력 단계는 처음 하는 사람이 뜻을 몰라서 판 중에는 빼고 결과 화면 맨 아래 줄에만 둔다(_upgrade_summary)
	var parts: Array = []
	if rules.has("max_towers"):
		parts.append("%s %d/%d" % [hud_img[HUD_TOWER_ICON], towers.size(), int(rules.max_towers)])
		if lbl_rules != null:
			lbl_rules.text = _rules_lines(towers.size() >= int(rules.max_towers))
	if tower_bonus > 0:
		parts.append("%s +%d" % [hud_img.attack, tower_bonus])
	if int(now[4]) > 0:
		parts.append("%s +%d%%" % [hud_img.rate, now[4]])
	lbl_info_sub.text = "   ".join(parts)
	lbl_info_sub.visible = not parts.is_empty()   # 빈 줄이 알약 높이를 차지하지 않게


## 어려움 조건을 한 줄에 하나씩 ("어려움 조건" 제목 + 줄마다 조건). full = 탑 수 제한을 다 채움 -> 그 줄을 빨갛게
func _rules_lines(full: bool) -> String:
	var lines := ["[b]어려움 %d단계 조건[/b]" % hard_tier]
	if weekly:
		lines = ["[b]주간 도전 · %s[/b]" % str(_weekly_def().name)]   # v0.94: "어려움n"은 위 알약에서 여기로 옮김 (위 알약이 코인 알약과 겹쳤다)
	for key in rules:
		var one := {}
		one[key] = rules[key]
		var t := "· " + _rules_text(one)
		if key == "max_towers" and full:
			t = "[color=#ff8a7a]· %s (다 지음, 남은 칸 닫힘)[/color]" % _rules_text(one)
		lines.append(t)
	return "\n".join(lines)


# ───────────── 첫 판 안내 ─────────────
## 1-1을 아직 못 깬 사람에게만, 화면 아래쪽에 지금 할 일을 한 가지씩 보여준다.
## v0.13.8: 왕을 움직이기 전에는 시간이 멈춰 있고(`_process`, 봇은 그대로), 화살표가 적 → 코인 → 칸을 차례로 가리킨다.
## (단비님 첫 판: 처치 0, 탑 0으로 42초에 짐. 정민님: 1-1에서 3번 짐)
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
	tut_label.text = _tutorial_text()


## 지금 단계에서 화살표가 가리킬 자리. 없으면 Vector3.INF
## 살 것이 있으면 그 칸, 코인이 모자라면 가장 가까운 코인, 코인도 없으면 적 (한 번도 "할 일 없음"이 없게)
func _tutorial_target() -> Vector3:
	var buy := -1
	if tut_step == 3 or tut_step == 4:
		buy = _cheapest_plot("build")
	elif tut_step == 5:
		buy = _cheapest_plot("upgrade")
	elif tut_step == 6:   # 글이 사라진 뒤에도 이 판이 끝날 때까지, 살 수 있게 된 칸은 화살표로 알린다 (짓기를 멈춰서 60~75초에 지던 것)
		for kind in ["build", "upgrade", "branch"]:
			var k := _cheapest_plot(kind)
			if k != -1 and (buy == -1 or int(plots[k].left) < int(plots[buy].left)):
				buy = k
	if buy != -1 and coins >= int(plots[buy].left):
		tut_buying = true
	elif buy == -1 or coins <= 0:
		tut_buying = false   # 내던 중에는 다 낼 때까지 칸을 계속 가리킨다
	if buy != -1 and tut_buying:
		return plots[buy].pos
	if tut_step == 0 or tut_step > 5:
		return Vector3.INF
	if tut_step > 1:
		var at := Vector3.INF
		for c in coin_list:
			if at == Vector3.INF or king.position.distance_squared_to(c.pos) < king.position.distance_squared_to(at):
				at = c.pos
		if at != Vector3.INF:
			return at
	# 회관에 가장 가까이 온 적. 아직 없으면 적이 나오는 길 입구
	var best := -1
	for i in enemies.size():
		if best == -1 or float(enemies[i].lane.total) - float(enemies[i].dist) < float(enemies[best].lane.total) - float(enemies[best].dist):
			best = i
	return enemies[best].pos if best != -1 else lanes[0].pts[0]


func _tutorial_text() -> String:
	var t := _cheapest_plot("build")
	match tut_step:
		0: return "화면을 누른 채 끌면\n그 방향으로 왕이 움직입니다"
		1: return "노란 화살표를 따라 적에게 가세요\n가까이 가면 왕이 알아서 벱니다"
		2: return "적이 떨어뜨린 코인을 주우세요" + ("\n%d / %d" % [mini(coins, int(plots[t].left)), int(plots[t].left)] if t != -1 else "")
		3: return "화살표가 가리키는 칸 위에 서 있으세요\n코인을 내고 탑을 짓습니다"
		4: return "탑은 혼자서 적을 쏩니다\n코인을 모아 탑을 더 지으세요  %d / %d" % [towers.size(), TUT_TOWERS]
		5: return "초록 화살표가 뜬 탑에 붙어 서 있으면\n코인을 내고 탑이 더 세집니다"
	return "코인이 모이는 대로 계속 짓고 올리세요\n시간이 끝날 때까지 회관을 지키면 이깁니다"


## 종류가 kind인 가장 싼 칸 (안내 화살표가 가리킬 곳). 없으면 -1.
func _cheapest_plot(kind: String) -> int:
	var best := -1
	for i in plots.size():
		if plots[i].kind == kind and (best == -1 or int(plots[i].left) < int(plots[best].left)):
			best = i
	return best


func _update_tutorial(delta: float) -> void:
	if tut_step < 0:
		return
	tut_timer += delta
	var next := false
	if tut_step == 0:
		# 손가락 흉내: 화면 아래쪽에서 좌우로 오간다
		var vp := get_viewport().get_visible_rect().size
		tut_finger.visible = true
		tut_finger.position = Vector2(vp.x * 0.5 + sin(tut_timer * 2.5) * 110.0, vp.y * 0.60) - tut_finger.size * 0.5
		next = king.position.distance_to(tut_start) > 3.0
	elif tut_step == 1:
		next = kills > 0
	elif tut_step == 2:
		var t := _cheapest_plot("build")
		next = not towers.is_empty() or t == -1 or coins >= int(plots[t].left)
	elif tut_step == 3:
		next = not towers.is_empty()
	elif tut_step == 4:
		next = towers.size() >= TUT_TOWERS or _cheapest_plot("build") == -1
	elif tut_step == 5:
		next = towers.any(func(t): return int(t.level) > 1) or tut_timer > 12.0
	else:
		tut_label.visible = tut_timer < 8.0
	if next:
		tut_finger.visible = false
		tut_timer = 0.0
		tut_step += 1
	tut_target = _tutorial_target()
	tut_arrow.visible = tut_target != Vector3.INF
	if tut_arrow.visible:
		_place_pickup_arrow(tut_arrow, tut_target, tut_timer)
		if tut_label.visible and tut_label.get_global_rect().grow(30.0).has_point(tut_arrow.position):
			tut_arrow.position.y = tut_label.get_global_rect().position.y - 36.0   # 글상자를 가리지 않게 바로 위로
	var text := _tutorial_text()
	if tut_label.text != text:
		tut_label.text = text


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
	return "소리 켬" if sound_on else "소리 끔"   # 켜짐·꺼짐은 버튼 색(초록·회색)으로도 보인다


## 모든 소리가 지나가는 통로(0번 = Master)를 통째로 막는다. 설정은 저장 파일에 남는다.
func _toggle_sound() -> void:
	sound_on = not sound_on
	AudioServer.set_bus_mute(0, not sound_on)
	_save_progress()


## 테스트 버전인가 (VERSION에 "Test"가 있나). 공개 버전은 "v1.0.0"처럼 적으므로 테스트용 버튼이 저절로 빠진다 (v0.13.9)
func _is_test_build() -> bool:
	return _version().contains("Test")


## 홈 화면 맨 아래 버전 글자를 5번 누르면 "전부 열기 + 보석 (테스트용)" 버튼이 나타난다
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
	# v0.97: 닉네임 바꾸기, 판 기록 지금 보내기
	box.add_child(_make_button("닉네임: %s  (바꾸기)" % (nickname if nickname != "" else "없음"), _show_nickname_dialog.bind(false), false))
	box.add_child(_gap(8))
	if LOG_URL != "":
		var waiting := _log_queue_size()
		var send_btn := _make_button("판 기록 보내기 (대기 %d판)" % waiting, func() -> void: pass, false)
		send_btn.pressed.connect(func() -> void:
			send_btn.text = "보내는 중..."
			_flush_log_queue(func(sent: int, ok: bool) -> void:
				if not is_instance_valid(send_btn):
					return
				if ok:
					send_btn.text = "보냈어요! (%d판)" % sent if sent > 0 else "보낼 기록이 없어요"
				else:
					send_btn.text = "보내는 중이에요. 잠시 뒤 다시" if sent < 0 else "못 보냈어요. 인터넷 연결 후 다시"))
		box.add_child(send_btn)
		box.add_child(_gap(8))
	# v0.96: 판 기록을 통째로 복사 (테스터가 카톡에 붙여 넣어 보낸다)
	var n := _read_play_log().size()
	var copy_btn := _make_button("판 기록 복사 (%d판)" % n, func() -> void: pass, false)
	copy_btn.pressed.connect(func() -> void:
		var lines := _read_play_log()
		var head := "[Coin Castle 판 기록] %s · %d판\n날짜 버전 스테이지 모드 결과 별 회관 시간 처치 남은코인 보석 집 탑 강화(코인·체력·베기·이동·결제·기사·자석)\n" % [_version(), lines.size()]
		DisplayServer.clipboard_set(head + "\n".join(lines))
		copy_btn.text = "복사했어요! 카톡에 붙여 넣으세요")
	box.add_child(copy_btn)
	box.add_child(_gap(8))
	# 새 소식(v0.16.0)과 개인정보처리방침(v0.13.4, 폰 브라우저로 연다)은 한 줄에 나란히 (세로가 짧은 화면에서 넘치지 않게)
	var pair := HBoxContainer.new()
	pair.add_theme_constant_override("separation", 12)
	box.add_child(pair)
	for b: Button in [_make_button("새 소식", _show_news.bind(0, _reopen_settings.bind(back)), false), _make_button("개인정보처리방침", func() -> void: OS.shell_open(PRIVACY_URL), false)]:
		b.custom_minimum_size.x = 0
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pair.add_child(b)
	box.add_child(_gap(8))
	box.add_child(_make_button("돌아가기", back, false))


## 새 소식을 닫으면 보던 설정으로 돌아온다 (홈에서 열었으면 홈 설정, 판을 멈추고 열었으면 그 설정)
func _reopen_settings(back: Callable) -> void:
	if back == Callable(_leave_settings_home):
		_show_menu_page("settings", menu_world)
	else:
		_pause_settings()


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


## 켜고 끄는 버튼의 겉모양 (v0.45, v0.50 테두리): 켜짐 = 초록, 꺼짐 = 회색에 흐린 글자
func _style_toggle(b: Button, on: bool) -> void:
	_style_states(b, Color(0.45, 0.82, 0.50) if on else UI_GRAY, 18)
	var fc := UI_TEXT if on else Color(UI_TEXT, 0.5)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(key, fc)


func _shadow_text() -> String:
	return "그림자 켬" if shadows_on else "그림자 끔"


## 그림자를 끄면 그리기 명령이 거의 절반으로 준다 (폰에서 버벅일 때)
func _toggle_shadows() -> void:
	shadows_on = not shadows_on
	if sun != null:
		sun.shadow_enabled = shadows_on
	_save_progress()


func _power_text() -> String:
	return "절전 켬" if power_save else "절전 끔"


## 절전 켜고 끄기 (v0.34). 폰이 뜨거울 때 켠다: 화면을 1초에 30번만 그린다 (게임 속도는 그대로)
func _toggle_power_save() -> void:
	power_save = not power_save
	_apply_frame_limit()
	if env != null:
		env.glow_enabled = ENV_GLOW > 0.0 and not power_save   # v0.73: 절전이면 글로우도 끈다
	_save_progress()


## 1초에 그리는 횟수 상한. 홈 화면은 바뀔 때만 다시 그린다 (low_processor_usage_mode: 가만히 있으면 거의 쉰다).
## 테스트 실행(--fixed-fps)은 빨리 돌아야 하니 건드리지 않는다
func _apply_frame_limit() -> void:
	get_viewport().scaling_3d_scale = POWER_SAVE_3D_SCALE if power_save else 1.0   # v0.98: 절전이면 3D 화면을 작게 그려 늘린다 (글자·버튼은 그대로 선명)
	if test_mode:
		return
	Engine.max_fps = FPS_POWER_SAVE if power_save else FPS_NORMAL
	OS.low_processor_usage_mode = show_menu




# ───────────── 로딩 화면 (v0.81) ─────────────
## 판 시작 때 아직 미리 그리기를 다 못 했으면(홈에서 바로 시작) 남은 만큼 막대로 보여준다. frac = 0~1
func _show_loading(frac: float) -> void:
	if loading_layer == null:
		loading_layer = CanvasLayer.new()
		loading_layer.layer = 20
		add_child(loading_layer)
		var bg := ColorRect.new()
		bg.color = Color(0.07, 0.08, 0.09)   # 불투명: 뒤에서 판이 조금씩 나타나는 것과 판 시작 안내 글을 가린다
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		loading_layer.add_child(bg)
		var center := CenterContainer.new()
		center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		loading_layer.add_child(center)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 22)
		center.add_child(box)
		box.add_child(_centered_label("불러오는 중", 44, Color(1, 1, 1)))
		var bar := PanelContainer.new()   # 막대 틀
		bar.add_theme_stylebox_override("panel", _round_box(Color(0.2, 0.2, 0.22), 14, 6))
		bar.custom_minimum_size = LOADING_BAR_SIZE
		box.add_child(bar)
		var track := Control.new()
		bar.add_child(track)
		loading_fill = ColorRect.new()
		loading_fill.color = Color(1.0, 0.82, 0.25)
		loading_fill.size = Vector2(0, LOADING_BAR_SIZE.y - 12)
		track.add_child(loading_fill)
		box.add_child(_centered_label("처음 한 번만 기다려요", 24, Color(0.75, 0.75, 0.75)))
	loading_fill.size.x = (LOADING_BAR_SIZE.x - 12) * clampf(frac, 0.0, 1.0)


func _hide_loading() -> void:
	if loading_layer != null:
		loading_layer.queue_free()
		loading_layer = null


## v0.89 어려움 사다리: 판 i에서 깬 단계 수 (1·2·3단계 중 별이 있는 것)
func _tiers_cleared(i: int) -> int:
	var n := 0
	for t in [1, 2, 3]:
		if int(_hard_stars_for(t).get(i, 0)) > 0:
			n += 1
	return n


## 판 i를 고를 때 처음 보여줄 단계: 열린 단계 중 아직 안 깬 첫 단계, 다 깼으면 3단계
func _default_tier(i: int) -> int:
	for t in [1, 2, 3]:
		if _hard_tier_open(i, t) and int(_hard_stars_for(t).get(i, 0)) == 0:
			return t
	return 3 if _hard_tier_open(i, 3) else 1


func _pick_tier(t: int) -> void:
	hard_tier = t
	_show_menu_page("stages", menu_world)


## 판 설명 카드 안의 단계 버튼 3개: [1 ★★★] [2 ★☆☆] [🔒 3]. 고른 단계는 금색, 안 열린 단계는 자물쇠
func _tier_row(i: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for t in [1, 2, 3]:
		var open := _hard_tier_open(i, t)
		var b := _make_button("", _pick_tier.bind(t), not open)
		_style_button(b, t == hard_tier and open)
		b.custom_minimum_size = Vector2(180, 64)
		var label := "%d단계  %s" % [t, _star_icons(int(_hard_stars_for(t).get(i, 0)), 22)] if open else "%s %d단계" % [_img("lock", 26), t]
		_button_rich(b, label, 24, UI_TEXT)
		row.add_child(b)
	return row


## v0.90 왕 꾸미기: 겉모습 한 줄 = [망토 색 네모 + 관 이름 + 이름] / 고르기. 안 열린 것은 자물쇠 + 여는 법
## 겉모습은 어려움 3단계를 월드 하나 다 깨면 열린다 (KING_LOOKS). 보기만 바뀐다
func _build_king_page(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 10)
	box.add_child(_centered_label("왕", 56, Color(1.0, 0.86, 0.25)))
	box.add_child(_centered_rich("%s %d" % [_img("gem", 36), gems], 30, Color(0.75, 0.9, 1.0)))
	# v0.27.0: 위에 탭 둘 (왕 고르기 / 겉모습). 겉모습은 어느 왕에나 입힌다
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 12)
	for t in [["kind", "crown", "왕"], ["look", "star", "겉모습"], ["knight", "up_knight", "기사"]]:
		var tb := _make_button(str(t[2]), _set_king_tab.bind(str(t[0])), false)
		_style_button(tb, king_tab == t[0])
		tb.custom_minimum_size = Vector2(196, 72)
		tb.add_theme_font_size_override("font_size", 26)
		tb.icon = _icon(str(t[1]))
		tb.expand_icon = true
		tb.add_theme_constant_override("icon_max_width", 40)
		tabs.add_child(tb)
	box.add_child(tabs)
	box.add_child(_gap(4))
	if king_tab == "kind":
		_build_king_kinds(box)
	elif king_tab == "knight":
		_build_knight_looks(box)
	else:
		_build_king_looks(box)
	box.add_child(_gap(8))
	box.add_child(_make_button("돌아가기", _show_menu_page.bind("stages", menu_world), false))


func _set_king_tab(t: String) -> void:
	king_tab = t
	look_for = king_kind
	king_buy_armed = ""
	look_buy_armed = -1
	knight_buy_armed = -1
	_show_menu_page("king", menu_world)


## v0.27.0 왕 고르기: 카드마다 이름·설명·고르기(또는 사기) 버튼
func _build_king_kinds(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 8)
	box.add_child(_centered_label("왕마다 싸우는 방식이 달라요. 강화는 모든 왕에 적용돼요", 22, Color(1, 1, 1, 0.85)))
	for kd in Data.KINGS:
		var key := str(kd.key)
		var owned := _king_owned(key)
		var can_open := cleared >= int(kd.open)
		var panel := PanelContainer.new()
		var sb := _ui_box(UI_CREAM if key == king_kind else UI_CREAM.darkened(0.08), 18, 4)
		if key == king_kind:
			sb.bg_color = Color(1.0, 0.93, 0.66)
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		panel.add_theme_stylebox_override("panel", sb)
		panel.custom_minimum_size = Vector2(640, 0)
		panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		panel.add_child(row)
		var mid := VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.add_theme_constant_override("separation", 0)
		var nm := _make_rich(30, UI_TEXT)   # v0.30.0 이름 옆에 파워
		nm.add_theme_constant_override("outline_size", 0)
		var pw: Dictionary = Data.POWERS[str(kd.get("power", "rain"))]
		nm.text = "%s  [font_size=20][color=#7a3fc2]%s 파워: %s[/color][/font_size]" % [str(kd.name), _img(str(pw.icon), 22), str(pw.name)]
		mid.add_child(nm)
		var ds := _make_label(str(kd.desc), 19, Color(UI_TEXT, 0.8))
		ds.add_theme_constant_override("outline_size", 0)
		mid.add_child(ds)
		row.add_child(mid)
		var b := _make_button("", _pick_king_kind.bind(key), (not owned) and (not can_open or gems < int(kd.cost)))
		b.custom_minimum_size = Vector2(170, 80)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var label: String
		if key == king_kind:
			label = "고름"
			_style_button(b, true)
		elif owned:
			label = "고르기"
		elif not can_open:
			label = "%s 보통 %d판" % [_img("lock", 26), int(kd.open)]
		elif king_buy_armed == key:
			label = "[color=#c0261a]한 번 더[/color]"
		else:
			label = "%s%d" % [_img("gem", 28), int(kd.cost)]
		_button_rich(b, label, 26, UI_TEXT)
		row.add_child(b)
		box.add_child(panel)


func _pick_king_kind(key: String) -> void:
	var kd := _king_def(key)
	if not _king_owned(key):
		if cleared < int(kd.open) or gems < int(kd.cost):
			return
		if king_buy_armed != key:
			king_buy_armed = key
			_show_menu_page("king", menu_world)
			return
		gems -= int(kd.cost)
		kings_bought[key] = true
	king_buy_armed = ""
	if key != king_kind:   # v0.28.2 왕마다 입은 겉모습을 따로 둔다
		var next := _worn_look(key)
		king_looks_worn[king_kind] = king_look
		king_kind = key
		king_look = next
	king_kind = key
	_save_progress()
	_show_menu_page("king", menu_world)




## 닉네임 창 (v0.97). first = 처음 켤 때(건너뛰기 없음, 안내 문구가 다름). 확인을 누르면 저장하고 닫는다
func _show_nickname_dialog(first: bool) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_bottom = -440   # 폰 키보드가 아래 절반을 가리므로 창을 위쪽에 둔다
	layer.add_child(center)
	var panel := PanelContainer.new()
	var sb := _ui_box(Color(0.40, 0.27, 0.17), 26, 0)
	sb.content_margin_left = 36
	sb.content_margin_right = 36
	sb.content_margin_top = 32
	sb.content_margin_bottom = 32
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	col.custom_minimum_size = Vector2(560, 0)
	panel.add_child(col)
	col.add_child(_centered_label("닉네임을 정해 주세요" if first else "닉네임 바꾸기", 44, Color(1.0, 0.86, 0.25)))
	var info := _centered_label("판 기록에 같이 남아요.\n언제든 설정에서 바꿀 수 있어요.", 28, Color(1, 1, 1))
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(info)
	var edit := LineEdit.new()
	edit.text = nickname
	edit.placeholder_text = "닉네임 (최대 %d자)" % NICK_MAX
	edit.max_length = NICK_MAX
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.custom_minimum_size = Vector2(0, 84)
	edit.add_theme_font_override("font", font)
	edit.add_theme_font_size_override("font_size", 38)
	edit.add_theme_color_override("font_color", UI_TEXT)
	edit.add_theme_color_override("font_placeholder_color", Color(UI_TEXT, 0.68))   # v0.99: 대비 약 4.5:1. 0.45는 크림 바탕에서 거의 안 보였다
	var eb := _round_box(UI_CREAM, 16, 16)
	edit.add_theme_stylebox_override("normal", eb)
	edit.add_theme_stylebox_override("focus", eb)
	col.add_child(edit)
	var ok := _make_button("확인", func() -> void: pass, false)
	_style_button(ok, true)   # v0.99: 이 창에서 누를 것은 확인 하나 → 다른 화면의 주 버튼처럼 금색
	var done := func() -> void:
		var nick := edit.text.strip_edges()
		if nick == "":
			edit.placeholder_text = "한 글자 이상 써 주세요"
			return
		nickname = nick
		_save_progress()
		_log_open()
		_flush_log_queue(Callable())
		layer.queue_free()
		if menu_page == "settings" and menu_layer != null:
			_show_menu_page("settings", menu_world)   # 설정 화면의 닉네임 글자를 새로
	ok.pressed.connect(done)
	edit.text_submitted.connect(func(_t: String) -> void: done.call())
	col.add_child(ok)
	if not first:
		col.add_child(_make_button("취소", func() -> void: layer.queue_free(), false))



# ───────────── 끝없음 카드 (v0.10.0) ─────────────
## 보스를 잡으면 게임을 멈추고 카드를 세로로 쌓아 보여 준다. 카드 = 큰 그림(+작은 그림) · 이름 · 큰 숫자. 누르면 적용하고 이어서.
## 같은 프레임에 보스가 둘 죽거나 회관이 무너질 수 있어 프레임 끝으로 미룬다 (그때 판이 끝났으면 띄우지 않는다)
func _show_perk_cards(offers: Array) -> void:
	_open_perk_cards.call_deferred(offers)


func _open_perk_cards(offers: Array) -> void:
	if not playing:
		return
	if perk_layer != null and is_instance_valid(perk_layer):
		perk_queue.append(offers)   # 이미 고르는 중: 다 고른 뒤 이어서 띄운다
		return
	_release_joystick()
	get_tree().paused = true
	if perk_dirty:
		_refresh_perk_row()
	var box := _make_overlay(Color(0, 0, 0, 0.55))
	perk_layer = menu_layer
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	box.add_theme_constant_override("separation", 22)
	box.add_child(_centered_rich("%s %s" % [_img("crown", 56), _img("upgrade", 56)], 56, Color(1, 1, 1)))
	for c in offers:
		box.add_child(_perk_card(c))


## 카드 한 장 (가로 620, 세로 170). 버튼 위에 그림·글을 얹고 눌림은 버튼이 받는다
func _perk_card(c: Dictionary) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(620, 170)
	b.focus_mode = Control.FOCUS_NONE
	_style_states(b, UI_CREAM, 24)
	b.pressed.connect(_pick_perk.bind(c))
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 22
	row.offset_right = -26
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var pic := Control.new()   # 큰 그림 + 오른쪽 아래 작은 그림
	pic.custom_minimum_size = Vector2(120, 120)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pic)
	var big := TextureRect.new()
	big.texture = _icon(str(c.icon))
	big.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	big.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	big.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(big)
	var badge := str(c.def.get("badge", ""))
	if badge != "":
		var sm := TextureRect.new()
		sm.texture = _icon(badge)
		sm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sm.position = Vector2(70, 70)
		sm.size = Vector2(56, 56)
		sm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.add_child(sm)
	var name_l := _make_label(str(c.label), 32, UI_TEXT)
	name_l.add_theme_constant_override("outline_size", 0)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(name_l)
	var have := int(perks[c.id].n) if perks.has(c.id) else 0
	var num := _make_label(str(c.get("show", c.def.show)) + ("\n(%d장)" % have if have > 0 else ""), 50, Color(0.85, 0.45, 0.05))
	num.add_theme_constant_override("outline_size", 0)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if have > 0:
		num.add_theme_font_size_override("font_size", 44)
	row.add_child(num)
	return b


func _pick_perk(c: Dictionary) -> void:
	_apply_perk(c)
	perk_layer.queue_free()
	perk_layer = null
	get_tree().paused = false
	_refresh_perk_row()
	if not perk_queue.is_empty():
		perk_queue.pop_front()
		_open_perk_cards(_perk_offers())   # 두 번째 묶음은 방금 고른 것을 반영해 새로 뽑는다


## HUD 왼쪽 위 알약 아래: 고른 카드를 작은 그림 줄로 (2장 이상이면 x2)
func _refresh_perk_row() -> void:
	perk_dirty = false
	if lbl_perks == null:
		return
	var parts: Array = []
	for id in perk_order:
		var p: Dictionary = perks[id]
		var s := _img(str(p.icon), 40)
		if str(p.badge) != "":
			s += _img(str(p.badge), 26)
		if int(p.n) > 1:
			s += "x%d" % int(p.n)
		parts.append(s)
	lbl_perks.text = " ".join(parts)
	lbl_perks.get_parent().visible = not parts.is_empty()


# ───────────── 업적 (v0.11.0) ─────────────
## 홈 버튼 오른쪽 위 빨간 점 + 숫자 (n이 0이면 안 붙인다). 판 도중 알림 대신 이것만 보인다
func _add_ready_dot(b: Button, n: int) -> void:
	if n <= 0:
		return
	var dot := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.9, 0.18, 0.15)
	sb.set_corner_radius_all(20)
	sb.set_border_width_all(3)
	sb.border_color = UI_INK
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	dot.add_theme_stylebox_override("panel", sb)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _make_label(str(n), 24, Color(1, 1, 1))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_constant_override("outline_size", 0)
	dot.add_child(l)
	dot.custom_minimum_size = Vector2(40, 40)
	dot.position = Vector2(74, -8)
	b.add_child(dot)


## 업적 화면: 위에 제목·보석, 가운데 업적 줄(받을 것 → 하는 중 → 받은 것 순, 넘치면 밀어서 본다), 아래 돌아가기
func _build_achieve_page(box: VBoxContainer) -> void:
	box.add_child(_centered_label("업적", 56, Color(1.0, 0.86, 0.25)))
	box.add_child(_centered_rich("%s %d" % [_img("gem", 36), gems], 30, Color(0.75, 0.9, 1.0)))
	var order := [[], [], []]
	for a in Data.ACHIEVEMENTS:
		var p := _achieve_progress(a)
		order[2 if achieve_claimed.has(str(a.key)) else (0 if p.x >= p.y else 1)].append(a)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(660, minf(900.0, get_viewport().get_visible_rect().size.y - 380.0 - _safe_top()))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for group in order:
		for a in group:
			list.add_child(_achieve_row(a))
	_let_scroll_through(list)   # v0.25.8: 줄 위에서 끌어도 목록이 움직이게 (단비님: 업적 스와이프가 안 됨)
	box.add_child(scroll)
	box.add_child(_make_button("돌아가기", _show_menu_page.bind("stages", menu_world), false))


## v0.25.8: 스크롤 목록 안의 칸들이 손가락 끌기를 삼키지 않고 ScrollContainer로 넘기게 한다.
## 기본값(STOP)인 패널·버튼 위에서 끌면 목록이 안 움직였다. 버튼은 PASS여도 눌림은 그대로 받는다
func _let_scroll_through(n: Node) -> void:
	if n is Control and (n as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
		(n as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	for c in n.get_children():
		_let_scroll_through(c)


## 업적 한 줄: [아이콘] 이름 / 조건 / 진행 막대·숫자  |  오른쪽: 받기(금색, 보석) · 아직(회색 보석) · 받음(별)
func _achieve_row(a: Dictionary) -> Control:
	var p := _achieve_progress(a)
	var claimed := achieve_claimed.has(str(a.key))
	var ready := p.x >= p.y and not claimed
	var panel := PanelContainer.new()
	var sb := _ui_box(UI_CREAM if not claimed else UI_CREAM.darkened(0.18), 18, 0)
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	var ic := TextureRect.new()
	ic.texture = _icon(str(a.icon))
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(60, 60)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(ic)
	var mid := VBoxContainer.new()
	mid.add_theme_constant_override("separation", 2)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var name_l := _make_label(str(a.name), 28, UI_TEXT)
	name_l.add_theme_constant_override("outline_size", 0)
	mid.add_child(name_l)
	var desc := _make_label(str(a.desc), 20, Color(UI_TEXT, 0.75))
	desc.add_theme_constant_override("outline_size", 0)
	mid.add_child(desc)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 10)
	bar_row.add_child(_progress_bar(float(p.x) / maxf(1.0, float(p.y)), 250.0))
	var num := _make_label("%d / %d" % [p.x, p.y], 20, Color(UI_TEXT, 0.75))
	num.add_theme_constant_override("outline_size", 0)
	bar_row.add_child(num)
	mid.add_child(bar_row)
	row.add_child(mid)
	var b := _make_button("", _claim_achieve.bind(str(a.key)), not ready)
	b.custom_minimum_size = Vector2(150, 76)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if claimed:
		b.add_theme_stylebox_override("disabled", _ui_box(UI_CREAM.darkened(0.18), 18, 0))
		_button_rich(b, "%s 받음" % _img("star", 26), 24)
	else:
		if ready:
			_style_button(b, true)
		_button_rich(b, ("받기 " if ready else "") + "%s%d" % [_img("gem", 28), int(a.gems)], 26)
	row.add_child(b)
	return panel


## 진행 막대 (frac 0~1): 어두운 바탕 위 금색
func _progress_bar(frac: float, width: float) -> Control:
	var back := Panel.new()
	back.custom_minimum_size = Vector2(width, 16)
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(UI_TEXT, 0.2)
	bsb.set_corner_radius_all(8)
	back.add_theme_stylebox_override("panel", bsb)
	if frac > 0.0:
		var fill := Panel.new()
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = UI_GOLD.darkened(0.1)
		fsb.set_corner_radius_all(8)
		fill.add_theme_stylebox_override("panel", fsb)
		fill.position = Vector2.ZERO
		fill.size = Vector2(maxf(16.0, width * clampf(frac, 0.0, 1.0)), 16)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		back.add_child(fill)
	return back


## 받기: 보석을 더하고 받은 것으로 적은 뒤 화면을 다시 그린다
func _claim_achieve(key: String) -> void:
	for a in Data.ACHIEVEMENTS:
		if str(a.key) != key or achieve_claimed.has(key):
			continue
		var p := _achieve_progress(a)
		if p.x < p.y:
			return
		achieve_claimed[key] = true
		gems += int(a.gems)
		_save_progress()
		_show_menu_page("achieve", menu_world)
		return


# ───────────── 주간 도전 (v0.25.0) ─────────────
## 홈 주간 탭: 이번 주 도전 카드(이름·맵·규칙·내 기록·남은 시간) + 시작
func _build_weekly_part(box: VBoxContainer) -> void:
	var wd := _weekly_def()
	var si := _stage_index(str(wd.stage))
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(600, 0)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card.add_theme_stylebox_override("panel", _ui_box(UI_CREAM, 22, 0))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	card.add_child(col)
	var lines: Array = [
		["[b]이번 주 도전[/b]", 26, Color(UI_TEXT, 0.7)],
		[str(wd.name), 46, UI_TEXT],
		["%s  %s" % [_stage_id(si), Data.STAGES[si].name], 26, Color(UI_TEXT, 0.7)],
		["%s %s" % [_img("kills", 28), wd.text], 28, UI_TEXT],
	]
	var best := int(weekly_best.get(_week_id(), 0))
	lines.append(["%s %s" % [_img("time", 28), ("내 최고 %d초" % best) if best > 0 else "아직 기록 없음"], 26, UI_TEXT])
	lines.append_array(_rank_lines())
	lines.append(["%s 남음 · 회관이 무너질 때까지 버티기" % _week_left_text(), 22, Color(UI_TEXT, 0.6)])
	for l in lines:
		var lb := _make_rich(int(l[1]), l[2])
		lb.add_theme_constant_override("outline_size", 0)
		lb.text = "[center]%s[/center]" % l[0]
		col.add_child(lb)
	box.add_child(card)
	var open := _weekly_open()
	if not open:
		box.add_child(_centered_rich("%s 보통 판 1-5를 깨면 열려요" % _img("lock", 28), 26, Color(1, 1, 1)))
	var go := _make_button("시작", _start_weekly, not open)
	_style_button(go, true)
	go.custom_minimum_size = Vector2(520, 112)
	go.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	go.add_theme_font_size_override("font_size", 50)
	box.add_child(go)


func _start_weekly() -> void:
	weekly = true
	endless = true
	hard = false
	_start_stage(_stage_index(str(_weekly_def().stage)))


## 주간 카드 안 순위 줄: 위 5명 + 내 순위. 아직 답이 없으면 "불러오는 중"
func _rank_lines() -> Array:
	_fetch_rank()
	var out: Array = []
	var faint := Color(UI_TEXT, 0.7)
	if int(rank_data.get("week", -1)) != _week_id():
		out.append(["순위 불러오는 중…", 22, faint])
		return out
	if rank_data.get("error", false):
		out.append(["순위를 못 불러왔어요 (인터넷 확인)", 22, faint])
		return out
	var top: Array = rank_data.get("top", [])
	if top.is_empty():
		out.append(["아직 이번 주 기록이 없어요. 1등 해 보세요!", 22, faint])
		return out
	out.append(["[b]이번 주 순위[/b] · %d명" % int(rank_data.get("n", 0)), 24, UI_TEXT])
	for k in mini(5, top.size()):
		var t: Dictionary = top[k]
		var medal: String = ["#d4a017", "#9aa3ad", "#b87333", "#5b4a3a", "#5b4a3a"][k]
		out.append(["[color=%s]%d위[/color]  %s  %d초" % [medal, k + 1, str(t.get("nick", "")).replace("[", ""), int(t.get("secs", 0))], 24, UI_TEXT])
	var r := int(rank_data.get("rank", 0))
	if r > 0:
		out.append(["[b]내 순위 %d위[/b]" % r, 26, Color(0.75, 0.35, 0.1)])
	return out


# ───────────── 주간 도전 순위 (v0.25.1) ─────────────
## 판 기록 시트(tools/sheet_log.gs doGet)에 이번 주 순위를 묻는다. 답이 오면 rank_data에 두고, 아직 주간 탭이면 홈을 다시 그린다.
## 보내는 것은 주 번호와 내 기록(초)뿐 (기기 번호·닉네임은 보내지 않는다)
func _fetch_rank() -> void:
	var wk := _week_id()
	if LOG_URL == "" or rank_busy or test_mode:
		return
	if int(rank_data.get("week", -1)) == wk and Time.get_ticks_msec() - int(rank_data.get("at", 0)) < RANK_REFRESH_MS:
		return
	rank_busy = true
	var http := HTTPRequest.new()
	http.timeout = LOG_TIMEOUT
	add_child(http)
	http.request_completed.connect(func(res: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
		rank_busy = false
		http.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			rank_data = {"week": wk, "at": Time.get_ticks_msec(), "error": true}
		else:
			var v: Variant = JSON.parse_string(body.get_string_from_utf8())
			if v is Dictionary and bool(v.get("ok", false)):
				rank_data = v
				rank_data["week"] = wk
				rank_data["at"] = Time.get_ticks_msec()
			else:
				rank_data = {"week": wk, "at": Time.get_ticks_msec(), "error": true}
		if show_menu and weekly and menu_page == "stages" and not menu_popup and is_instance_valid(menu_layer):
			_show_menu_page("stages", menu_world))
	if http.request("%s?week=%d&secs=%d" % [LOG_URL, wk, int(weekly_best.get(wk, 0))]) != OK:
		rank_busy = false
		http.queue_free()


## v0.25.2 시작 버튼 오른쪽 위에 걸친 작은 말풍선: 오늘 첫 판 보석 x2가 남아 있으면 (준기님: 따로 알약은 싸 보인다, 버튼에 말풍선)
func _add_daily_bubble(go: Button) -> void:
	# v0.25.5: 흰 말풍선 → 주홍 스티커 배지 (디자이너 1안). 다른 UI처럼 검은 4px 테두리와 아래 두께, 꼬리 없음
	if endless or not _daily_ready(hard) or go.disabled:   # 무한·주간엔 없다
		return
	var holder := Control.new()   # 버튼 오른쪽 위 모서리에 붙는 0 크기 자리
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	go.add_child(holder)
	var bub := PanelContainer.new()
	bub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := _round_box(Color(0.886, 0.333, 0.227), 16, 16)
	sb.set_border_width_all(UI_BORDER)
	sb.border_color = UI_INK
	sb.shadow_color = UI_INK
	sb.shadow_size = 1
	sb.shadow_offset = Vector2(0, 4)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	bub.add_theme_stylebox_override("panel", sb)
	var lb := _make_rich(26, Color(1, 1, 1))
	lb.fit_content = true
	lb.autowrap_mode = TextServer.AUTOWRAP_OFF
	lb.text = "오늘 첫 승리 %s [font_size=30]x%d[/font_size]" % [_img("gem", 30), DAILY_GEM_MULT]
	bub.add_child(lb)
	holder.add_child(bub)
	# 크기가 정해진 뒤 자리 잡기: 배지 가운데를 버튼 오른쪽 위 모서리에서 (-28, +16)에. 왼쪽 위가 살짝 들린 스티커
	var place := func() -> void:
		var s := bub.get_combined_minimum_size()
		bub.size = s
		bub.pivot_offset = s / 2
		bub.position = Vector2(-28 - s.x / 2, 16 - s.y / 2)
	bub.resized.connect(place)
	place.call_deferred()
	bub.rotation_degrees = 6   # v0.25.6: 준기님 요청으로 왼쪽이 들리게 (전에는 -6)
	var tw := bub.create_tween().set_loops()   # 가만히 있다가 2초마다 한 번 톡
	tw.tween_interval(2.0)
	tw.tween_property(bub, "scale", Vector2(1.12, 1.12), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(bub, "rotation_degrees", 2.0, 0.12)
	tw.tween_property(bub, "scale", Vector2.ONE, 0.2)
	tw.parallel().tween_property(bub, "rotation_degrees", 6.0, 0.2)





# ───────────── v0.28.1 겉모습 상점: 등급·미리보기 (준기님: 오버워치 스킨 등급처럼) ─────────────
## 위에 돌아가는 미리보기, 아래에 3칸 카드. 등급이 높은 것부터. 카드를 누르면 미리보기가 바뀌고,
## 가진 것이면 바로 입고, 아니면 한 번 더 눌러 보석으로 산다
func _build_king_looks(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 6)
	if look_for == "":
		look_for = king_kind
	_look_king_chips(box)   # v0.28.2 왕마다 따로 입힌다
	var worn := _worn_look(look_for)
	var show := look_buy_armed if look_buy_armed >= 0 else worn
	var model := _king_model(show, look_for)
	_look_preview(box, model, KING_LOOKS[show], 1.0)
	if str(KING_LOOKS[show].get("fx", "")) == "cow" and look_buy_armed >= 0:
		_cow_sound(true)
	var cards: Array = []
	for i in _looks_by_tier(KING_LOOKS):
		var look: Dictionary = KING_LOOKS[i]
		var owned: bool = _king_look_open(i)
		var status: String
		if owned:
			status = "입는 중" if i == worn else "가짐"
		elif look_buy_armed == i:
			status = "[color=#c0261a]한 번 더 눌러 사기[/color]" if gems >= _king_look_price(i) else "[color=#c0261a]보석이 모자라요[/color]"
		else:
			var how := ("월드%d 어려움3 · " % (int(look.world) + 1)) if int(look.world) >= 0 else ""
			status = "%s%s%d" % [how, _img("gem", 20), _king_look_price(i)]
		cards.append([i, look, status, i == show])
	_look_grid(box, cards, _pick_king_look)


func _pick_king_look(i: int) -> void:
	if not _king_look_open(i):
		if look_buy_armed != i or gems < _king_look_price(i):
			look_buy_armed = i   # 처음 누르면 미리보기만
			_show_menu_page("king", menu_world)
			return
		gems -= _king_look_price(i)
		looks_bought[i] = true
	look_buy_armed = -1
	if look_for == "" or look_for == king_kind:
		king_look = i
	else:
		king_looks_worn[look_for] = i
	_save_progress()
	_show_menu_page("king", menu_world)


func _build_knight_looks(box: VBoxContainer) -> void:
	box.add_theme_constant_override("separation", 6)
	var show := knight_buy_armed if knight_buy_armed >= 0 else knight_look
	_look_preview(box, _knight_model(show), KNIGHT_LOOKS[show], 1.0)
	if _upgrade_value("knights") <= 0 and not _king_def(king_kind).has("knights"):
		box.add_child(_centered_label("기사는 강화에서 \"기사\"를 사면 생겨요", 22, Color(1, 1, 1, 0.85)))
	var cards: Array = []
	for i in _looks_by_tier(KNIGHT_LOOKS):
		var owned: bool = i == 0 or knight_looks_bought.has(i)
		var status: String
		if owned:
			status = "입는 중" if i == knight_look else "가짐"
		elif knight_buy_armed == i:
			status = "[color=#c0261a]한 번 더 눌러 사기[/color]" if gems >= _knight_look_price(i) else "[color=#c0261a]보석이 모자라요[/color]"
		else:
			status = "%s%d" % [_img("gem", 20), _knight_look_price(i)]
		cards.append([i, KNIGHT_LOOKS[i], status, i == show])
	_look_grid(box, cards, _pick_knight_look)


func _pick_knight_look(i: int) -> void:
	if i > 0 and not knight_looks_bought.has(i):
		if knight_buy_armed != i or gems < _knight_look_price(i):
			knight_buy_armed = i
			_show_menu_page("king", menu_world)
			return
		gems -= _knight_look_price(i)
		knight_looks_bought[i] = true
	knight_buy_armed = -1
	knight_look = i
	_save_progress()
	_show_menu_page("king", menu_world)


## 미리보기: 따로 떨어진 3D 세상(SubViewport)에서 모형이 천천히 돈다. 아래에 등급·이름
func _look_preview(box: VBoxContainer, model: Node3D, look: Dictionary, zoom: float) -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(300, 230)
	holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.size = Vector2i(300, 230)
	holder.add_child(vp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.55
	vp.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	var spin := Node3D.new()
	vp.add_child(spin)
	spin.add_child(model)
	_play_anim(model, "Idle")
	var tw := spin.create_tween().set_loops()   # v0.28.2: 등의 왕 소품도 보이게 한 바퀴씩 천천히 돈다 (앞에서 시작)
	tw.tween_property(spin, "rotation_degrees:y", 360.0, 7.0).from(0.0)
	var back := PanelContainer.new()   # 뒤 배경(마을)과 섞이지 않게 어두운 둥근 판
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.35)
	sb.set_corner_radius_all(24)
	back.add_theme_stylebox_override("panel", sb)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(holder)
	box.add_child(back)
	# 모형 크기를 재서 화면에 꽉 차게 (왕·기사는 노드 중심이 발 위치와 달라서)
	var fit := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		fit = b if first else fit.merge(b)
		first = false
	var c := fit.get_center()
	model.position -= Vector3(c.x, 0.0, c.z)
	var h := maxf(fit.size.y, 0.5)
	cam.position = Vector3(0, c.y + h * 0.12, h * 2.3 / zoom)
	cam.look_at(Vector3(0, c.y, 0))
	var tier: Dictionary = LOOK_TIERS[_look_tier(look)]
	box.add_child(_centered_rich("[color=#%s]%s[/color]  %s" % [Color(tier.color).lightened(0.25).to_html(false), tier.name, look.name], 28, Color.WHITE))


## 카드 3칸 격자. cards = [[번호, 겉모습, 상태 글자(bbcode), 보는 중?], ...]. 테두리 색 = 등급
func _look_grid(box: VBoxContainer, cards: Array, on_pick: Callable) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for c in cards:
		var look: Dictionary = c[1]
		var tier: Dictionary = LOOK_TIERS[_look_tier(look)]
		var b := _make_button("", on_pick.bind(int(c[0])), false)
		b.custom_minimum_size = Vector2(204, 112)
		_style_button(b, bool(c[3]))
		for st in ["normal", "hover", "pressed"]:
			var sb := (b.get_theme_stylebox(st) as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.border_color = tier.color
			sb.set_border_width_all(5)
			b.add_theme_stylebox_override(st, sb)
		var sw: String
		if look.has("cape"):
			sw = "[img=26x26 color=#%s]%s[/img]" % [Color(look.cape).to_html(false), _icon("pip").resource_path]
		else:
			sw = "[img=26x26 color=#%s]%s[/img][img=26x26 color=#%s]%s[/img]" % [Color(look.cloth).to_html(false), _icon("pip").resource_path, Color(look.armor).to_html(false), _icon("pip").resource_path]
		var label := "[font_size=17][color=#%s]%s[/color][/font_size]\n%s %s\n[font_size=18]%s[/font_size]" % [Color(tier.color).darkened(0.1).to_html(false), tier.name, sw, look.name, c[2]]
		_button_rich(b, label, 20, UI_TEXT)
		grid.add_child(b)
	box.add_child(grid)


## v0.28.2 겉모습 탭 위 왕 고르기 줄: 누른 왕에게 입힐 겉모습을 보고 고른다 (안 산 왕도 미리보기는 된다)
func _look_king_chips(box: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	for k in Data.KINGS:
		var key := str(k.key)
		var b := _make_button("", _set_look_for.bind(key), false)
		b.custom_minimum_size = Vector2(106, 54)
		_style_button(b, key == look_for)
		var nm := str(k.name)
		_button_rich(b, nm if _king_owned(key) else "%s[color=#00000088]%s[/color]" % [_img("lock", 18), nm], 19 if nm.length() > 3 else 21, UI_TEXT)
		row.add_child(b)
	box.add_child(row)


func _set_look_for(key: String) -> void:
	look_for = key
	look_buy_armed = -1
	_show_menu_page("king", menu_world)
