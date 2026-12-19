@abstract
extends "res://game_base.gd"
## 세상 만들기: 재질·모형·땅·나무·회관·왕·소리·길. 판 시작 때 한 번 부른다
## (파일 구성은 game_base.gd 맨 위)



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
			"timer": 0.0, "announced": false, "rows": 0, "warn": null, "danger": null, "idx": lanes.size(),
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
## 잡음은 난수 대신 고정된 수식으로 만든다 (--seed로 돌린 판의 난수 순서를 건드리지 않게)
func _make_sound(freq: float, dur: float, noise: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * dur)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var envelope := pow(1.0 - float(i) / float(n), 2.0)
		var hiss := fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0
		var s := sin(TAU * freq * t) * (1.0 - noise) + hiss * noise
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
	p.bus = BUS_SFX
	add_child(p)
	return p


## 음악·효과음 통로를 만든다 (v0.44). 통로는 장면을 다시 읽어도 남으므로 없을 때만 만든다.
## 둘 다 Master로 흘러가서, "소리 끄기"(Master 막기)는 예전처럼 전부 끈다
func _setup_buses() -> void:
	for bus_name in [BUS_MUSIC, BUS_SFX]:
		if AudioServer.get_bus_index(bus_name) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus_name)
			AudioServer.set_bus_send(i, "Master")
	_apply_volumes()


## 설정의 음악·효과음 크기(0~1)를 통로에 반영한다. 0이면 아예 막는다
func _apply_volumes() -> void:
	for pair in [[BUS_MUSIC, music_volume], [BUS_SFX, sfx_volume]]:
		var i := AudioServer.get_bus_index(str(pair[0]))
		var v: float = pair[1]
		AudioServer.set_bus_mute(i, v <= 0.001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


## 녹음된 효과음 (v0.40, Kenney CC0). SFX의 한 줄 = [파일 이름들, 볼륨(dB), 동시에 울릴 수 있는 수].
## 파일이 여러 개면 울릴 때마다 차례로 바꿔 같은 소리가 반복되는 느낌을 줄인다 (_play).
## 파일마다 재생기를 따로 둔다 (v0.47). 재생기 하나에서 소리 파일을 바꿔 끼우면 그 재생기에서 울리던 소리가 전부 멈춰서,
## 탑 여러 개가 한꺼번에 쏘면 앞 소리가 끊겼다. 돌려주는 재생기가 첫 번째이고, 나머지는 meta "players"에 있다.
func _sfx_player(key: String) -> AudioStreamPlayer:
	var def: Array = SFX[key]
	var players: Array = []
	for f in def[0]:
		var s := load(SOUND_DIR + "sfx/" + str(f)) as AudioStream
		if s != null:
			players.append(_make_player(s, float(def[1]), int(def[2])))
	if players.is_empty():
		return _make_player(_make_sound(440.0, 0.05, 0.5), float(def[1]), int(def[2]))   # 파일이 없을 때 대신 울릴 소리
	var p: AudioStreamPlayer = players[0]
	if players.size() > 1:
		p.set_meta("players", players)
	return p


## 효과음 하나를 울린다. 파일이 여러 개면 다음 파일의 재생기로 울린다 (난수를 안 써서 --seed 판이 안 바뀐다).
## 부르는 쪽이 첫 재생기에 정한 음높이(pitch_scale)를 그대로 옮긴다
func _play(p: AudioStreamPlayer) -> void:
	if p.has_meta("players"):
		var v: Array = p.get_meta("players")
		var k := (int(p.get_meta("next", 0)) + 1) % v.size()
		p.set_meta("next", k)
		var q: AudioStreamPlayer = v[k]
		q.pitch_scale = p.pitch_scale
		q.play()
		return
	p.play()


## 배경 음악을 튼다 (장면마다 한 번 부른다). 파일이 없으면 조용히 넘어간다
func _start_music(file: String) -> void:
	var s := load(SOUND_DIR + "music/" + file) as AudioStream
	if s == null:
		return
	if s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	if music == null:
		music = _make_player(s, MUSIC_DB, 1)
		music.bus = BUS_MUSIC
		music.process_mode = Node.PROCESS_MODE_ALWAYS   # 일시정지 중에도 흐른다 (설정 화면에서 음악 크기를 들으며 맞추게, v0.44)
	music.stream = s
	music.play(music_at if file == music_file else 0.0)
	music_file = file


func _build_sounds() -> void:
	snd_alarm = _make_player(_make_alarm(), -12.0, 1)
	snd_coin = _sfx_player("coin")
	snd_tick = _sfx_player("tick")
	snd_boom = _sfx_player("boom")
	snd_swing = _sfx_player("swing")
	snd_build = _sfx_player("build")
	snd_shoot = _sfx_player("shoot")
	snd_win = _sfx_player("win")
	snd_lose = _sfx_player("lose")
	snd_moo = _make_player(_make_moo(), -6.0, 1)       # v0.28.1 우왕(신화) 효과음: 만든 소리라 파일이 없다
	snd_cowbell = _make_player(_make_cowbell(), -14.0, 1)


## 회관 경보음 (v0.95): '삐-삐' 두 번, 낮은 음→높은 음. 맑은 사각파라 다른 효과음 사이에서도 들린다
func _make_alarm() -> AudioStreamWAV:
	var rate := 22050
	var beep := 0.11
	var gap := 0.05
	var n := int(rate * (beep * 2.0 + gap))
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := float(i) / float(rate)
		var s := 0.0
		var local := t if t < beep else t - beep - gap
		if local >= 0.0 and local < beep:
			var freq := 740.0 if t < beep else 988.0
			var env := minf(1.0, minf(local, beep - local) * 80.0)
			s = (1.0 if sin(TAU * freq * local) >= 0.0 else -1.0) * env * 0.6
		data.encode_s16(i * 2, int(s * 12000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


# ───────────── 세상 만들기 (시작할 때 한 번) ─────────────
## 코드가 같은 셰이더는 하나만 (shader_cache, v0.79)
func _shader(code: String) -> Shader:
	if not shader_cache.has(code):
		var sh := Shader.new()
		sh.code = code
		shader_cache[code] = sh
	return shader_cache[code]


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
		var xf := Transform3D(Basis(), part[1])
		if part.size() > 3:
			xf = xf.scaled_local(part[3])
		var baked := part[0] is ArrayMesh   # v0.88: 미리 구운 블록 모형(꼭짓점 색 있음, _bake_block)은 그 색 그대로
		var arr: Array = (part[0] as ArrayMesh).surface_get_arrays(0) if baked else (part[0] as PrimitiveMesh).get_mesh_arrays()
		var pc: PackedColorArray = arr[Mesh.ARRAY_COLOR] if baked else PackedColorArray()
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var pi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var start := verts.size()
		for k in pv.size():
			verts.append(xf * pv[k])
			norms.append((xf.basis * pn[k]).normalized())
			cols.append(pc[k] if baked else part[2])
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
func _pawn_parts(body: Color, helmet: Color, extra: String, model: Mesh = null) -> Array:
	var skin := Color(0.93, 0.78, 0.62)
	var parts := [
		[_cyl(0.26, 0.28, 0.06, 12), Vector3(0, -0.32, 0), Color(0.30, 0.25, 0.20)],   # 받침
		[_cyl(0.15, 0.24, 0.40, 10), Vector3(0, -0.10, 0), body],                     # 몸통
		[_ball(0.14, 8), Vector3(0, 0.20, 0), skin],                                   # 머리
		[_cyl(0.10, 0.16, 0.12, 8), Vector3(0, 0.30, 0), helmet],                     # 투구
	]
	if model:   # v0.88: 몸은 미리 구운 블록 모형 하나 (투구·옷은 이미 종류 색, _bake_block), 무기·방패·말은 아래 그대로
		parts = [[model, Vector3(0, PAWN_FOOT_Y, 0), Color(1, 1, 1), Vector3.ONE * PAWN_MODEL_SCALE]]
	if extra == "shield":
		parts.append([_box(0.40, 0.42, 0.06), Vector3(0, -0.08, 0.24), Color(0.55, 0.42, 0.25)])
		parts.append([_box(0.12, 0.12, 0.06), Vector3(0, -0.08, 0.28), Color(0.75, 0.70, 0.60)])
	elif extra == "cavalry":
		parts.append([_box(0.30, 0.18, 0.50), Vector3(0, -0.18, 0.0), Color(0.45, 0.30, 0.18)])   # 말 몸
		parts.append([_box(0.14, 0.20, 0.14), Vector3(0, -0.02, 0.28), Color(0.40, 0.26, 0.15)])  # 말 머리
	elif extra == "club":
		parts.append([_box(0.10, 0.60, 0.10), Vector3(0.26, 0.05, 0.08), Color(0.45, 0.30, 0.18)])
		parts.append([_box(0.20, 0.22, 0.20), Vector3(0.26, 0.38, 0.08), Color(0.40, 0.27, 0.16)])
	elif extra == "staff":
		parts.append([_box(0.04, 0.80, 0.04), Vector3(0.24, 0.05, 0.05), Color(0.55, 0.42, 0.28)])
		parts.append([_box(0.15, 0.15, 0.15), Vector3(0.24, 0.48, 0.05), Color(0.45, 1.0, 0.55)])
	elif extra == "spear":
		parts.append([_box(0.04, 0.80, 0.04), Vector3(0.22, 0.05, 0.05), Color(0.55, 0.42, 0.28)])
		parts.append([_box(0.08, 0.14, 0.08), Vector3(0.22, 0.50, 0.05), Color(0.80, 0.82, 0.85)])
	elif extra == "ram":   # v0.24.0 공성추: 앞으로 뻗은 통나무 + 쇠 머리
		parts.append([_box(0.16, 0.16, 0.80), Vector3(0, 0.02, 0.36), Color(0.45, 0.30, 0.18)])
		parts.append([_box(0.22, 0.22, 0.12), Vector3(0, 0.02, 0.78), Color(0.55, 0.57, 0.62)])
		parts.append([_box(0.40, 0.12, 0.50), Vector3(0, -0.24, 0.10), Color(0.35, 0.24, 0.15)])
	elif extra == "horns":
		parts.append([_box(0.08, 0.18, 0.08), Vector3(-0.12, 0.44, 0), Color(0.95, 0.90, 0.80)])
		parts.append([_box(0.08, 0.18, 0.08), Vector3(0.12, 0.44, 0), Color(0.95, 0.90, 0.80)])
	return parts


func _pawn_mesh(body: Color, helmet: Color, extra: String) -> ArrayMesh:
	return _compose(_pawn_parts(body, helmet, extra))


## 작은 졸병 여럿을 한 덩어리로 묶은 모형 (병영의 병사 한 "명"이 작은 부대처럼 보이게. 보이는 것만 바뀐다).
## offsets = 한 명씩 설 자리, size = 한 명의 크기 배수
func _squad_mesh(body: Color, helmet: Color, extra: String, offsets: Array, size: float, model: Mesh = null) -> ArrayMesh:
	var all := []
	for off in offsets:
		for part in _pawn_parts(body, helmet, extra, model):
			var at: Vector3 = part[1]
			var own: Vector3 = part[3] if part.size() > 3 else Vector3.ONE   # v0.88: 블록 모형은 제 크기 배수(PAWN_MODEL_SCALE)를 갖고 온다
			all.append([part[0], off + at * size, part[2], own * size])
	return _compose(all)


## 나무 한 그루 (줄기 + 뾰족한 잎 두 겹)
func _build_shared_resources() -> void:
	mat_vcol = _vcol_mat(Color(1, 1, 1))
	mesh_debris = BoxMesh.new()
	mesh_debris.size = Vector3(0.2, 0.2, 0.2)
	mesh_debris.material = _mat(Color(0.93, 0.87, 0.74))   # v0.13.5: 빨강 → 먼지색. 피로 보일 수 있어서 (등급 설문에 "선혈 없음"으로 답함)
	mesh_spark = BoxMesh.new()
	mesh_spark.size = Vector3(0.16, 0.16, 0.16)
	mesh_spark.material = _unshaded(Color(1.0, 0.92, 0.4))
	mat_coin = _mat(COIN_GOLD)
	mesh_coin = _coin_mesh()
	mesh_ball = SphereMesh.new()
	mesh_ball.radius = 1.0
	mesh_ball.height = 2.0
	mesh_ball.radial_segments = 16
	mesh_ball.rings = 8
	# 병사: 작은 창병 셋이 한 조 (세모꼴). 병영 하나에 최대 9조 = 27명이 둘러선다
	var blue := Color(0.25, 0.45, 0.95)
	mesh_soldier = _squad_mesh(blue, Color(0.78, 0.80, 0.85), "spear",
			[Vector3(0, -0.1, 0.30), Vector3(-0.28, -0.1, -0.18), Vector3(0.28, -0.1, -0.18)], 0.7,
			_bake_block(SOLDIER_MODEL, Transform3D.IDENTITY, {"tint": blue, "tint_dk": blue * 0.75}, false))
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
	unit_mat.shader = _shader(UNIT_SHADER)
	unit_mat.set_shader_parameter("fin_h", ENEMY_FIN_H)
	for kind in Data.UNITS:
		var u: Dictionary = Data.UNITS[kind]
		var body: Color = u.color
		var art := 1.0 if u.get("big", false) else ENEMY_ART_SCALE   # v0.69: 작은 적만 보기로 키운다 (거인은 이미 크다)
		var model := _bake_block(ENEMY_MODEL, Transform3D.IDENTITY, {"tint": body, "tint_dk": body * ENEMY_TINT_DK}, false)   # v0.88: 거인도 같은 블록 몸
		unit_meshes[kind] = _squad_mesh(body, u.get("helmet", body.darkened(0.35)), str(u.get("extra", "")), [Vector3(0, 0.35 * (art - 1.0), 0)], art, model)
		unit_kinds.append(kind)
		unit_mm.append(_make_multimesh(unit_meshes[kind], MAX_ENEMIES + DYING_SLOTS, unit_mat, true, false))
	unit_alive.resize(unit_kinds.size())
	# 코인 (v0.12.1: 셋 다 왕관 무늬 셰이더. 도는 코인 / 쌓인 코인 / 큰 코인)
	coin_mat = _coin_shader_mat(true, false)
	coin_mm = _make_multimesh(mesh_coin, MAX_COINS_ON_GROUND, coin_mat, false, false)
	pile_mm = _make_multimesh(mesh_coin, MAX_COINS_ON_GROUND, _coin_shader_mat(false, false), false, false)
	big_coin_mm = _make_multimesh(mesh_coin, MAX_COINS_ON_GROUND, _coin_shader_mat(false, true), false, true)
	# 섬광: 공 하나를 색·크기만 바꿔 가며 그린다 (색은 묶음 안의 번호마다 따로 준다)
	var flash_mat := _unshaded(Color(1, 1, 1))
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.vertex_color_use_as_albedo = true
	flash_mat.vertex_color_is_srgb = true
	flash_mm = _make_multimesh(mesh_ball, FLASH_SLOTS, flash_mat, false, true, false)
	var rain_mat := _vcol_mat(Color(1, 1, 1))
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mm = _make_multimesh(_rain_arrow_mesh(), RAIN_SLOTS, rain_mat, false, false, false)
	var fire_mat := _vcol_mat(Color(1, 1, 1))   # 드래곤 불 (v0.20.0)
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mm = _make_multimesh(_flame_mesh(), FLAME_SLOTS, fire_mat, false, false, false)
	var breath_mat := _unshaded(Color(1, 1, 1))
	breath_mat.vertex_color_use_as_albedo = true
	breath_mat.vertex_color_is_srgb = true
	breath_mm = _make_multimesh(mesh_ball, BREATH_PUFFS * 2, breath_mat, false, true, false)


## 그리기 묶음(MultiMesh)을 만들어 장면에 넣는다. capacity = 한 번에 그릴 수 있는 최대 개수.
## 처음에는 0개를 그린다. 그릴 때 set_instance_transform으로 자리를 적고 visible_instance_count로 개수를 정한다.
## 길 위 불꽃 하나 (v0.20.0): 주황 큰 불 + 노란 속불 + 곁불 둘. 아래가 원점
func _flame_mesh() -> ArrayMesh:
	var cone := func(r: float, h: float) -> CylinderMesh:
		var m := CylinderMesh.new()
		m.top_radius = 0.0
		m.bottom_radius = r
		m.height = h
		m.radial_segments = 5
		m.rings = 1
		return m
	return _compose([
		[cone.call(0.50, 1.7), Vector3(0, 0.85, 0), Color(1.0, 0.42, 0.08)],
		[cone.call(0.36, 1.0), Vector3(0.48, 0.5, 0.1), Color(1.0, 0.30, 0.06)],
		[cone.call(0.34, 0.9), Vector3(-0.42, 0.45, -0.2), Color(1.0, 0.34, 0.06)],
		[cone.call(0.34, 1.0), Vector3(0.0, 0.5, 0.32), Color(1.0, 0.86, 0.25)],
	])


## 드래곤 (v0.20.0): 코드로 만든 블록 드래곤. 앞이 +z(카메라 쪽). 자식 0 = 몸, 1·2 = 오른·왼 날개(날갯짓은 _pose_dragon)
func _dragon_node() -> Node3D:
	var root := Node3D.new()
	root.scale = Vector3.ONE * DRAGON_SCALE
	var blue := Color(0.16, 0.48, 0.92)
	var deep := Color(0.10, 0.30, 0.68)
	var cream := Color(1.0, 0.88, 0.58)
	var gold := Color(1.0, 0.74, 0.16)
	var dark := Color(0.06, 0.06, 0.10)
	var box := func(x: float, y: float, z: float) -> BoxMesh:
		var m := BoxMesh.new()
		m.size = Vector3(x, y, z)
		return m
	var parts: Array = [
		[box.call(1.7, 1.4, 3.0), Vector3(0, 0, 0), blue],
		[box.call(1.3, 0.3, 2.8), Vector3(0, -0.75, 0), cream],
		[box.call(1.0, 1.0, 1.0), Vector3(0, 0.25, 1.8), blue],      # 목
		[box.call(1.5, 1.2, 1.4), Vector3(0, 0.6, 2.8), blue],       # 머리
		[box.call(1.1, 0.5, 0.9), Vector3(0, 0.5, 3.8), blue],       # 윗주둥이
		[box.call(0.95, 0.22, 0.8), Vector3(0, -0.02, 3.65), cream], # 아래턱
		[box.call(0.16, 0.16, 0.1), Vector3(0.3, 0.66, 4.28), dark],
		[box.call(0.16, 0.16, 0.1), Vector3(-0.3, 0.66, 4.28), dark],
		[box.call(0.4, 0.42, 0.2), Vector3(0.48, 0.98, 3.48), Color(1, 1, 1)],
		[box.call(0.4, 0.42, 0.2), Vector3(-0.48, 0.98, 3.48), Color(1, 1, 1)],
		[box.call(0.2, 0.28, 0.1), Vector3(0.42, 0.96, 3.60), dark],
		[box.call(0.2, 0.28, 0.1), Vector3(-0.42, 0.96, 3.60), dark],
		[box.call(0.26, 0.8, 0.26), Vector3(0.5, 1.55, 2.4), gold],  # 뿔
		[box.call(0.26, 0.8, 0.26), Vector3(-0.5, 1.55, 2.4), gold],
		[box.call(1.1, 0.95, 1.3), Vector3(0, 0.05, -2.1), blue],    # 꼬리
		[box.call(0.75, 0.65, 1.3), Vector3(0, 0.1, -3.3), blue],
		[box.call(0.45, 0.4, 1.2), Vector3(0, 0.15, -4.4), blue],
		[box.call(1.1, 0.2, 0.7), Vector3(0, 0.15, -5.2), gold],
		[box.call(0.5, 0.6, 0.6), Vector3(0.65, -0.95, 0.9), deep],  # 발
		[box.call(0.5, 0.6, 0.6), Vector3(-0.65, -0.95, 0.9), deep],
		[box.call(0.5, 0.6, 0.6), Vector3(0.65, -0.95, -0.9), deep],
		[box.call(0.5, 0.6, 0.6), Vector3(-0.65, -0.95, -0.9), deep],
	]
	for k in 5:   # 등 가시
		parts.append([box.call(0.25, 0.45, 0.45), Vector3(0, 0.85 - 0.1 * maxf(0.0, k - 2.0), 1.1 - 0.95 * k), gold])
	var mat := _vcol_mat(Color(1, 1, 1))
	var body := MeshInstance3D.new()
	body.mesh = _compose(parts)
	body.material_override = mat
	root.add_child(body)
	for side in [1.0, -1.0]:
		var wing := MeshInstance3D.new()
		wing.mesh = _compose([
			[box.call(2.4, 0.22, 0.35), Vector3(1.2 * side, 0, 0.95), deep],
			[box.call(2.2, 0.22, 0.30), Vector3(3.4 * side, 0, 0.65), deep],
			[box.call(2.2, 0.12, 2.1), Vector3(1.2 * side, 0, -0.2), Color(0.40, 0.72, 1.0)],
			[box.call(1.2, 0.12, 1.6), Vector3(2.9 * side, 0, -0.1), Color(0.40, 0.72, 1.0)],
			[box.call(0.9, 0.12, 1.0), Vector3(3.95 * side, 0, 0.1), Color(0.40, 0.72, 1.0)],
		])
		wing.material_override = mat
		wing.position = Vector3(0.75 * side, 0.5, 0.2)
		root.add_child(wing)
	return root


## 화살비 화살 한 대 (v0.14.0): 갈색 대 + 흰 촉 + 파란 깃. 앞(-z)이 촉
func _rain_arrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := func(lo: Vector3, hi: Vector3, col: Color) -> void:
		st.set_color(col)
		var p := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(lo.x, hi.y, lo.z),
				Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
		for q in [[0, 1, 2, 3], [5, 4, 7, 6], [4, 0, 3, 7], [1, 5, 6, 2], [3, 2, 6, 7], [4, 5, 1, 0]]:
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(p[q[k]])
	box.call(Vector3(-0.05, -0.05, -0.55), Vector3(0.05, 0.05, 0.85), Color(0.55, 0.34, 0.16))
	box.call(Vector3(-0.19, -0.03, 0.50), Vector3(0.19, 0.03, 0.90), Color(0.30, 0.55, 1.0))
	box.call(Vector3(-0.03, -0.19, 0.50), Vector3(0.03, 0.19, 0.90), Color(0.40, 0.65, 1.0))
	st.set_color(Color(0.95, 0.97, 1.0))
	var tip := Vector3(0, 0, -1.0)
	var r := [Vector3(-0.17, -0.17, -0.5), Vector3(0.17, -0.17, -0.5), Vector3(0.17, 0.17, -0.5), Vector3(-0.17, 0.17, -0.5)]
	for k in 4:
		for v in [tip, r[(k + 1) % 4], r[k]]:
			st.add_vertex(v)
	for k in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(r[k])
	return st.commit()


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
	env.ambient_light_color = AMBIENT_COLOR
	env.ambient_light_energy = AMBIENT_ENERGY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC   # 밝은 색이 하얗게 날아가지 않게 눌러준다
	env.tonemap_white = 2.2
	# v0.67 분위기 보정 (research-kenney-swap.md "분위기 보정"): 약한 글로우(밝은 곳이 살짝 번짐), 먼 곳이 하늘색으로 옅어지는 안개
	match ENV_TONEMAP:   # v0.83: 광고 색 맞추기에서 넷을 비교 (research-ad-art.md "v0.83 색 맞추기")
		"aces":
			env.tonemap_mode = Environment.TONE_MAPPER_ACES
			env.tonemap_white = ENV_ACES_WHITE
		"agx":
			env.tonemap_mode = Environment.TONE_MAPPER_AGX
		"linear":
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = ENV_EXPOSURE
	env.glow_enabled = ENV_GLOW > 0.0 and not power_save   # 절전이면 끈다 (v0.73, 폰에서 화면 전체를 한 번 더 그리는 일이라)
	env.glow_intensity = ENV_GLOW
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = ENV_GLOW_THRESHOLD
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = ENV_FOG > 0.0
	env.fog_density = ENV_FOG
	env.fog_light_color = _theme().sky
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-65, -35, 0)   # v0.59: -55→-65, 그림자를 짧게
	sun.light_energy = SUN_ENERGY
	sun.light_color = SUN_COLOR
	sun.shadow_enabled = shadows_on                # 모형 아래 그림자 (미니어처 느낌의 절반은 그림자)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL   # v0.98: 4번 나눠 그리던 그림자를 1번으로 (카메라가 위에서 고정이라 차이가 거의 없음, 저사양 폰용)
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)

	# 풀밭 (돌아다닐 수 있는 범위보다 넉넉하게)
	var ground := MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = Vector2(bounds_max.x - bounds_min.x + 80.0, bounds_max.z - bounds_min.z + 80.0)
	ground.mesh = gm
	var gmat := ShaderMaterial.new()   # v0.88: 옅은 바둑판 풀밭 (GROUND_SHADER)
	gmat.shader = _shader(GROUND_SHADER)
	gmat.set_shader_parameter("albedo", _theme().ground)
	gmat.set_shader_parameter("cell", GROUND_CHECKER)
	gmat.set_shader_parameter("dim", GROUND_CHECKER_DIM)
	ground.material_override = gmat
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
			sm.size = Vector3(PATH_WIDTH, 0.04, a.distance_to(b))
			seg.mesh = sm
			seg.material_override = dirt
			add_child(seg)
			seg.look_at_from_position((a + b) * 0.5 + Vector3(0, 0.02, 0), b + Vector3(0, 0.02, 0), Vector3.UP)
		for p in pts:
			var joint := MeshInstance3D.new()
			var jm := CylinderMesh.new()
			jm.top_radius = PATH_WIDTH * 0.5
			jm.bottom_radius = PATH_WIDTH * 0.5
			jm.height = 0.04
			joint.mesh = jm
			joint.material_override = dirt
			joint.position = p + Vector3(0, 0.02, 0)
			add_child(joint)

	_lay_path_stones()

	# 마을 회관 (길의 끝, 길보다 조금 아래쪽): KayKit 성 (v0.37)
	var first: PackedVector3Array = lanes[0].pts
	var hall_pos := first[first.size() - 1]
	var hall := _village_model(HALL_MODEL, HALL_WIDTH)
	hall.rotation.y = HALL_TURN
	hall.position = hall_pos + Vector3(0, 0, 2.5)
	add_child(hall)
	_build_hall_bar(hall_pos + Vector3(0, 0, HALL_BAR_BACK))
	_build_hall_posts(hall_pos)

	_scatter_decor(hall_pos)

	cam = Camera3D.new()
	add_child(cam)
	cam.current = true


## 회관 뒤 바닥에 깔린 체력바: 어두운 판 + 파란 막대 + 바닥에 누운 숫자
func _build_hall_bar(at: Vector3) -> void:
	hall_bar_plate = MeshInstance3D.new()
	hall_bar_plate.mesh = _box(HALL_BAR_LEN + 0.4, 0.10, 1.3)
	hall_bar_plate.material_override = _unshaded(Color(0.10, 0.10, 0.12))
	hall_bar_plate.position = at + Vector3(0, 0.05, 0)
	add_child(hall_bar_plate)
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
	lbl_hall.text = str(hall_hp)   # v0.53: "회관" 글자 없이 숫자만 (회관 바로 옆이라 무엇인지 보인다)


## 길·칸·회관을 피해서 나무와 바위를 흩뿌린다. 스테이지마다 같은 배치가 나오도록 스테이지 번호를 씨앗으로 쓴다.
## 움직이지 않는 장식이라 모형 종류(나무 3 + 덤불 + 바위)마다 그리기 묶음 하나로 합친다.
## 회관 둘레 말뚝 (v0.61, 준기님 결정): 판 시작부터 울타리 자리에 말뚝만 띄엄띄엄 서서 "지킬 안쪽"을 보여 준다.
## 건설 칸을 다 지으면 _build_hall_fence가 말뚝을 치우고 이어진 울타리를 두른다. 장식이라 판정 없음
func _build_hall_posts(hall_pos: Vector3) -> void:
	hall_posts = Node3D.new()
	hall_posts.position = hall_pos
	add_child(hall_posts)
	var style: Dictionary = FENCE_STYLES[0]
	var post_mesh := _box(HALL_POST_SIZE.x, HALL_POST_SIZE.y, HALL_POST_SIZE.x)
	var post_mat := _mat(style.post as Color)
	var spots: Array = [HALL_FENCE_CORNERS[0]]
	for k in range(1, HALL_FENCE_CORNERS.size()):
		var a: Vector3 = HALL_FENCE_CORNERS[k - 1]
		var b: Vector3 = HALL_FENCE_CORNERS[k]
		var n := maxi(1, int(a.distance_to(b) / HALL_POST_GAP))
		for i in range(1, n + 1):
			spots.append(a.lerp(b, float(i) / n))
	for i in spots.size():
		var p: Vector3 = spots[i]
		var post := MeshInstance3D.new()
		post.mesh = post_mesh
		post.material_override = post_mat
		post.position = p + Vector3(0, HALL_POST_SIZE.y * 0.5, 0)
		post.rotation.y = 0.2 * sin(i * 2.3)   # 조금씩 비뚤게 (randf를 쓰면 --seed 판이 달라진다)
		hall_posts.add_child(post)


func _scatter_decor(hall_pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + current_stage
	# 나무·바위: KayKit Medieval Hexagon (v0.38). 앞 3개 = 나무, 넷째 = 작은 나무 무리, 다섯째 = 바위
	# v0.59(광고 비교 7번): 길·칸 둘레는 비우고, 나무는 작은 나무 무리로 모으고, 걸어 다니는 범위 가장자리에 큰 바위를 줄 세운다
	var tree_count := 3
	var rock := tree_count + 1
	var meshes: Array = []
	for def in DECOR_MODELS:
		meshes.append(_decor_mesh(def[0], def[1]))
	var spots: Array = []   # 모형마다 놓일 자리(Transform3D) 목록
	for m in meshes:
		spots.append([])
	var blocked: Array = []   # [위치(Vector2), 반지름]
	decor_spots.clear()
	for def in stage.plots:
		blocked.append([Vector2(def[0], def[1]), DECOR_CLEAR_PLOT])
		blocked.append([Vector2(def[0], def[1] + DECOR_CLEAR_PLOT_NEAR), DECOR_CLEAR_PLOT])
	blocked.append([Vector2(stage.star.x, stage.star.z), DECOR_CLEAR_PLOT])
	blocked.append([Vector2(stage.star.x, stage.star.z + DECOR_CLEAR_PLOT_NEAR), DECOR_CLEAR_PLOT])
	# v0.13.0 (준기님 폰: 공속 칸 위에 나무): 저절로 놓이는 공속·증원·집 칸 자리도 비운다
	var auto_spots: Array = [_rate_pos(stage), _rain_pos(stage), _dragon_pos(stage)]
	auto_spots.append_array(_house_spots(stage))
	for a in auto_spots:
		blocked.append([Vector2(a.x, a.z), DECOR_CLEAR_PLOT])
		blocked.append([Vector2(a.x, a.z + DECOR_CLEAR_PLOT_NEAR), DECOR_CLEAR_PLOT])   # v0.13.1: 탑 칸처럼 카메라 쪽도 더 비운다
	blocked.append([Vector2(_king_start(stage).x, _king_start(stage).z), 2.0])
	blocked.append([Vector2(hall_pos.x, hall_pos.z + 2.5), 6.0])
	# 가장자리 바위: 걸어 다니는 범위 바깥 위·왼쪽·오른쪽에 DECOR_EDGE_GAP m마다.
	# 카메라 쪽(아래, +z)은 두지 않고, 옆줄도 아래 끝 DECOR_EDGE_NEAR m 앞에서 멈춘다 (v0.61: 회관이 아래 끝인 판에서 화면 아래를 가렸다)
	var e_lo := bounds_min - Vector3(DECOR_EDGE_OUT, 0, DECOR_EDGE_OUT)
	var e_hi := bounds_max + Vector3(DECOR_EDGE_OUT, 0, 0)
	var side_end := bounds_max.z - DECOR_EDGE_NEAR
	var edge: Array = []
	for side in 3:
		var a := Vector2(e_lo.x, e_lo.z) if side < 2 else Vector2(e_hi.x, e_lo.z)
		var b := Vector2(e_hi.x, e_lo.z) if side == 0 else Vector2(a.x, side_end)
		var n := maxi(1, int(a.distance_to(b) / DECOR_EDGE_GAP))
		for k in n:
			edge.append(a.lerp(b, (k + rng.randf_range(0.2, 0.8)) / n))
	for p in edge:
		if _decor_free(p, blocked):
			var size := rng.randf_range(DECOR_EDGE_SIZE.x, DECOR_EDGE_SIZE.y)
			spots[rock].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size), Vector3(p.x, 0, p.y)))
			blocked.append([p, 1.2 * size])
			decor_spots.append(blocked.back())
	# 나머지: 나무 무리(85%)와 바위 하나(15%). v0.63: 바위는 크고 적게 (research-ad-art 모양 6번)
	var lo := bounds_min - Vector3(14, 0, 14)
	var hi := bounds_max + Vector3(14, 0, 10)
	var groups := 0
	for attempt in 400:
		if groups >= DECOR_GROUPS:
			break
		var p := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.z, hi.z))
		if not _decor_free(p, blocked):
			continue
		groups += 1
		if rng.randf() < DECOR_ROCK_SHARE:
			var size := rng.randf_range(0.8, 1.4)
			spots[rock].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size), Vector3(p.x, 0, p.y)))
			blocked.append([p, 1.6])
			decor_spots.append(blocked.back())
			continue
		var count := rng.randi_range(DECOR_GROUP_TREES.x, DECOR_GROUP_TREES.y)
		for k in count:
			var q := p + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * DECOR_GROUP_SPREAD
			if not _decor_free(q, blocked):
				continue
			var which := rng.randi() % tree_count if rng.randf() < 0.8 else tree_count
			var size := rng.randf_range(DECOR_TREE_SIZE.x, DECOR_TREE_SIZE.y)
			spots[which].append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size), Vector3(q.x, 0, q.y)))
			blocked.append([q, 0.7])
			decor_spots.append(blocked.back())
	var tinted := ShaderMaterial.new()   # 채도를 낮추고 월드 색으로 눌러 칠한다 (DECOR_SHADER)
	tinted.shader = _shader(DECOR_SHADER)
	tinted.set_shader_parameter("tint", _theme().get("decor", Color(1, 1, 1)))
	for k in meshes.size():
		var list: Array = spots[k]
		if list.is_empty():
			continue
		var mm := _make_multimesh(meshes[k], list.size(), tinted, false, false)
		for j in list.size():
			mm.set_instance_transform(j, list[j])
		mm.visible_instance_count = list.size()
	_scatter_ground_bits(rng, blocked, lo, hi, tinted)


## 땅에 작은 풀·꽃·버섯을 흩뿌린다 (v0.88, 준기님 "휑하다"). 길·칸·회관·나무 자리는 비운다. 보기만, 그림자 없음
func _scatter_ground_bits(rng: RandomNumberGenerator, blocked: Array, lo: Vector3, hi: Vector3, mat: Material) -> void:
	for def in GROUND_BITS:
		var mesh := _decor_mesh(str(def[0]), float(def[1]))
		var list: Array = []
		for attempt in int(def[2]) * 3:
			if list.size() >= int(def[2]):
				break
			var p := Vector2(rng.randf_range(lo.x, hi.x), rng.randf_range(lo.z, hi.z))
			if not _bit_free(p, blocked):
				continue
			var size := rng.randf_range(0.8, 1.3)
			list.append(Transform3D(Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size), Vector3(p.x, 0, p.y)))
		if list.is_empty():
			continue
		var mm := _make_multimesh(mesh, list.size(), mat, false, false, false)
		for j in list.size():
			mm.set_instance_transform(j, list[j])
		mm.visible_instance_count = list.size()


## 작은 장식 자리: 길 가장자리에서 GROUND_BITS_CLEAR m, 막힌 곳(칸·회관·나무)의 절반 반지름 밖
func _bit_free(p: Vector2, blocked: Array) -> bool:
	for b in blocked:
		if p.distance_to(b[0]) < float(b[1]) * 0.6:
			return false
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i - 1].x, pts[i - 1].z), Vector2(pts[i].x, pts[i].z))
			if q.distance_to(p) < PATH_WIDTH * 0.5 + GROUND_BITS_CLEAR:
				return false
	return true


## 흙길 양옆 가장자리에 연석을 PATH_CURB_GAP m마다 놓는다 (v0.89, 준기님 "디딤돌 대신 연석"). 꺾이는 점은 둥글게 두르고,
## 다른 길 위로 들어가는 조각(갈림길·꺾인 안쪽)은 뺀다. 보기만, 판정 없음
func _lay_path_stones() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2000 + current_stage
	var mesh := _decor_mesh(PATH_CURB, 0.14)
	var edge := PATH_WIDTH * 0.5 + 0.12
	var list: Array = []
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var a := pts[i - 1]
			var b := pts[i]
			var dir := (b - a).normalized()
			var side := Vector3(-dir.z, 0, dir.x)
			var yaw := atan2(dir.x, dir.z)
			var n := maxi(1, int(a.distance_to(b) / PATH_CURB_GAP))
			for k in n:
				var at := a.lerp(b, (k + 0.5) / n)
				for sgn in [-1.0, 1.0]:
					_add_curb(list, at + side * edge * sgn, yaw, rng)
		for p in pts:   # 꺾이는 점: 둘레를 돌아가며
			var steps := int(TAU * edge / PATH_CURB_GAP)
			for k in steps:
				var ang := TAU * k / steps
				_add_curb(list, p + Vector3(sin(ang), 0, cos(ang)) * edge, ang + PI * 0.5, rng)
	if list.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = _shader(DECOR_SHADER)
	mat.set_shader_parameter("tint", Color(0.95, 0.93, 0.90))
	var mm := _make_multimesh(mesh, list.size(), mat, false, false, false)
	for j in list.size():
		mm.set_instance_transform(j, list[j])
	mm.visible_instance_count = list.size()


## 연석 하나를 넣는다. 어느 길이든 흙 위(가장자리 안쪽)에 들어가면 넣지 않는다. 이미 바로 옆에 있으면 넣지 않는다
func _add_curb(list: Array, at: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var p := Vector2(at.x, at.z)
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i - 1].x, pts[i - 1].z), Vector2(pts[i].x, pts[i].z))
			if q.distance_to(p) < PATH_WIDTH * 0.5 + 0.05:
				return
	for t in list:
		if Vector2(t.origin.x, t.origin.z).distance_to(p) < PATH_CURB_GAP * 0.55:
			return
	var h := rng.randf_range(0.85, 1.15)
	list.append(Transform3D(Basis(Vector3.UP, yaw + rng.randf_range(-0.06, 0.06)).scaled(Vector3(1, h, 1)), at))


## 장식을 이 자리에 놓아도 되나: 막힌 곳(칸·회관·이미 놓인 장식)과 길에서 떨어져 있어야 한다
func _decor_free(p: Vector2, blocked: Array) -> bool:
	for b in blocked:
		if p.distance_to(b[0]) < b[1]:
			return false
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i - 1].x, pts[i - 1].z), Vector2(pts[i].x, pts[i].z))
			if q.distance_to(p) < DECOR_CLEAR_LANE:
				return false
	return true


# ───────────── 블록 모형 (v0.88, art/block/, tools/blockart/models.py) ─────────────

## 블록 모형 하나를 한 덩어리 메시로 굽는다. 재질 이름이 곧 색 이름이고 그 색(albedo)을 꼭짓점 색으로 넣는다.
## recolor = 재질 이름 -> 바꿀 색 ("tint"·"tint_dk" = 종류 색 자리), stone_mul = 이름이 stone으로 시작하는 재질에 곱할 색.
## linear = true면 선형 색으로 넣는다(DECOR_SHADER 등 COLOR를 선형으로 읽는 셰이더), false면 _compose처럼 sRGB 값 그대로
func _bake_block(file: String, xf: Transform3D, recolor: Dictionary = {}, linear: bool = true, stone_mul: Color = Color(1, 1, 1)) -> ArrayMesh:
	var inst: Node3D = (load(file if file.begins_with("res://") else _art_path(file)) as PackedScene).instantiate()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for node in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var m := mi.mesh
		var mxf := xf * _local_xf(mi, inst)
		for k in m.get_surface_count():
			var arrays := m.surface_get_arrays(k)
			var mat := m.surface_get_material(k)
			var col := Color(1, 1, 1)
			var mname := ""
			if mat is BaseMaterial3D:
				col = (mat as BaseMaterial3D).albedo_color
				mname = mat.resource_name
			if recolor.has(mname):
				col = recolor[mname]
			if mname.begins_with("stone"):
				col *= stone_mul
			if linear:
				col = col.srgb_to_linear()
			var cols := PackedColorArray()
			cols.resize((arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
			cols.fill(col)
			arrays[Mesh.ARRAY_COLOR] = cols
			var one := ArrayMesh.new()
			one.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			st.append_from(one, 0, mxf)
	inst.free()
	return st.commit()


## 탑 모형 (v0.88): stages.gd TOWERS의 body(블록 모형 파일) 하나를 굽는다. 깃발·지붕("tint")은 탑 종류 색,
## 돌은 단계 색(TOWER_STONE). 단계는 돌 색과 넓이(_tower_grow)로 보인다. 종류+단계마다 한 번만 만든다
func _tower_mesh(type: String, level: int) -> ArrayMesh:
	var key := "%s%d" % [type, level]
	if tower_meshes.has(key):
		return tower_meshes[key]
	var info: Dictionary = Data.TOWERS[type]
	var c: Color = info.color
	var mesh := _bake_block(str(info.body), Transform3D(Basis.from_scale(Vector3.ONE * TOWER_BLOCK_SCALE), Vector3.ZERO),
			{"tint": c, "tint_dk": c.darkened(0.3)}, true, TOWER_STONE[mini(level, TOWER_STONE.size()) - 1])
	tower_meshes[key] = mesh
	return mesh


## 탑 재질: 꼭짓점 색 + 공통 마감 (DECOR_SHADER, 색 그대로). 모든 탑이 하나를 같이 쓴다
func _tower_mat(_type: String, _level: int) -> ShaderMaterial:
	if tower_mats.has("all"):
		return tower_mats["all"]
	var mat := ShaderMaterial.new()
	mat.shader = _shader(DECOR_SHADER)
	mat.set_shader_parameter("tint", Color(1, 1, 1))
	tower_mats["all"] = mat
	return mat


## node가 root 안에서 놓인 자리 (장면에 올리기 전이라 global_transform을 못 쓴다)
func _local_xf(node: Node, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n := node
	while n != root and n != null:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


## 블록 캐릭터 하나 (왕·기사·보스, v0.88). 발이 원점, 앞이 +z. 모형은 부위 노드(hips·head·arm_l·arm_r·leg_l·leg_r)로 나뉘어 있고,
## 그 노드를 돌리는 동작을 여기서 만들어 AnimationPlayer에 넣는다. 동작 이름은 예전 KayKit 이름 그대로(_play_anim이 부른다)
func _block_character(path: String, size: float) -> Node3D:
	var model: Node3D = (load(path) as PackedScene).instantiate()
	model.scale = Vector3.ONE * size
	var p := {}
	for part in ["hips", "head", "arm_l", "arm_r", "leg_l", "leg_r"]:
		var n := model.find_child(part, true, false) as Node3D
		if n:
			p[part] = [NodePath(str(model.get_path_to(n))), n.position]
	var lib := AnimationLibrary.new()
	lib.add_animation("Idle", _limb_anim(p, 1.2, 0.0, 8.0, 0.02))
	lib.add_animation("Walking_A", _limb_anim(p, 0.8, 30.0, 25.0, 0.03))
	lib.add_animation("Running_A", _limb_anim(p, 0.42, 45.0, 45.0, 0.05))
	lib.add_animation("1H_Melee_Attack_Chop", _chop_anim(p))
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	model.add_child(ap)   # 기준 노드(root_node 기본 "..") = model
	ap.add_animation_library("", lib)
	return model


## 걷기·달리기·서 있기: 다리 legs도, 팔 arms도 만큼 앞뒤로 흔들고(왼쪽·오른쪽 반대), 몸(hips)은 한 걸음마다 bob m 튄다.
## 앞으로 흔들기 = x축 음의 회전 (+z가 앞)
func _limb_anim(p: Dictionary, period: float, legs: float, arms: float, bob: float) -> Animation:
	var anim := Animation.new()
	anim.length = period
	var swing := [0.0, 1.0, 0.0, -1.0, 0.0]
	for part in ["leg_l", "leg_r", "arm_l", "arm_r"]:
		if not p.has(part):
			continue
		var amp := deg_to_rad(legs if part.begins_with("leg") else arms)
		var sgn := 1.0 if part in ["leg_l", "arm_r"] else -1.0
		var t := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(t, NodePath(str(p[part][0]) + ":rotation"))
		anim.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
		for k in 5:
			anim.track_insert_key(t, period * k / 4.0, Vector3(-amp * sgn * swing[k], 0, 0))
	if p.has("hips"):
		var base: Vector3 = p.hips[1]
		var t := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(t, NodePath(str(p.hips[0]) + ":position"))
		anim.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC)
		for k in 5:
			anim.track_insert_key(t, period * k / 4.0, base + Vector3(0, bob * float(k % 2), 0))
	return anim


## 한손 베기: 오른팔을 앞 위로 들었다가 내려친다. 몸은 살짝 숙인다
func _chop_anim(p: Dictionary) -> Animation:
	var anim := Animation.new()
	anim.length = 0.6
	if p.has("arm_r"):
		var t := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(t, NodePath(str(p.arm_r[0]) + ":rotation"))
		for key in [[0.0, 0.0], [0.18, -2.5], [0.32, 0.6], [0.6, 0.0]]:
			anim.track_insert_key(t, key[0], Vector3(key[1], 0, 0))
	if p.has("hips"):
		var t := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(t, NodePath(str(p.hips[0]) + ":rotation"))
		for key in [[0.0, 0.0], [0.18, -0.15], [0.32, 0.25], [0.6, 0.0]]:
			anim.track_insert_key(t, key[0], Vector3(key[1], 0, 0))
	return anim


## 캐릭터 동작 바꾸기 (같은 동작이면 그대로 둔다). 반복 동작은 loop = true
func _play_anim(model: Node3D, anim: String, loop: bool = true, speed: float = 1.0) -> void:
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null or (ap.current_animation == anim and loop):
		return
	if loop:
		ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
	ap.play(anim, 0.15, speed)
	if not loop:
		ap.queue("Idle")


## 기사(보석 강화): 은 갑옷·파란 겉옷의 블록 기사, 한손 칼 (v0.88).
## 노드는 예전 말 모형처럼 땅에서 0.8 위에 두고(적을 고르는 거리 계산이 그대로이게) 모형만 그만큼 내린다
func _knight_model(look := -1) -> Node3D:
	var node := Node3D.new()
	var model := _block_character(ART_KNIGHT, KNIGHT_ART_SCALE)
	_paint_knight(model, KNIGHT_LOOKS[clampi(knight_look if look < 0 else look, 0, KNIGHT_LOOKS.size() - 1)])
	model.position.y = -0.8
	node.add_child(model)
	return node


## 보스: 블록 도깨비 대장 (v0.88). 노드 = 자리·크기(체력에 따라 줄어든다), 그 안의 모형은 발이 노드 중심보다 아래에 오게 내린다
func _boss_model() -> Node3D:
	var node := Node3D.new()
	var model := _block_character(ART_BOSS, BOSS_ART_SCALE)
	model.position.y = -0.35   # 적 노드의 중심은 땅에서 0.35 위 (_move_enemies)
	model.name = "model"
	node.add_child(model)
	return node


## 맞았을 때 하얗게 / 얼었을 때 하늘색: 캐릭터의 모든 조각에 같은 재질을 덮는다 (null이면 원래 색)
func _overlay(model: Node3D, mat: Material) -> void:
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat


## ───── 마을 모형: 회관·병영·집·울타리 (v0.88 블록, art/block/) ─────
const VILLAGE := "res://art/kaykit/village/%s.gltf"

## 코인 모형 (v0.88): 블록 금화(둥근 네모)를 눕혀(앞면이 위) 폭 2 x COIN_RADIUS로 맞춘다.
## 예전 원통처럼 누운 모양이라 코인 셰이더(COIN_SHADER)가 세워서 돌리고, 코인 무더기는 그대로 쌓인다
const COIN_MODEL := "res://art/block/coin.glb"
func _coin_mesh() -> Mesh:
	var inst: Node3D = (load(COIN_MODEL) as PackedScene).instantiate()
	var mi := inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var src := mi.mesh
	var xf0 := _local_xf(mi, inst)
	var box := _mesh_bounds(src, xf0)
	var s := COIN_RADIUS * 2.0 / maxf(box.size.x, box.size.y)
	# 세워진 코인(앞면 +z) -> 누운 코인(앞면 +y): (x, y, z) -> (x, z, -y), 가운데를 원점에
	var lay := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
	var xf := Transform3D(lay.scaled(Vector3.ONE * s), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -box.get_center()) * xf0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in src.get_surface_count():
		st.append_from(src, k, xf)
	st.set_material(mat_coin)
	inst.free()
	return st.commit()


## 모형 이름 -> 파일 경로 (v0.66): "/"가 들어 있으면 res://art/ 아래 경로, 아니면 KayKit 마을 모형 이름
func _art_path(file: String) -> String:
	return "res://art/" + file if "/" in file else VILLAGE % file


## 모형 하나를 장면 노드로 (v0.66): KIT_MODELS에 있으면 조각들을 모아 세우고, 아니면 파일을 읽는다
func _art_instance(file: String) -> Node3D:
	if not KIT_MODELS.has(file):
		return (load(_art_path(file)) as PackedScene).instantiate()
	var root := Node3D.new()
	for part in KIT_MODELS[file]:
		var n: Node3D = (load(_art_path(part[0])) as PackedScene).instantiate()
		n.position = part[1]
		n.rotation.y = deg_to_rad(float(part[2]))
		root.add_child(n)
	return root


## 모형(조립 모형이면 그 조각들)을 읽어 붙잡아 둔다
func _keep_art(file: String) -> void:
	if KIT_MODELS.has(file):
		for part in KIT_MODELS[file]:
			_keep(_art_path(part[0]))
	else:
		_keep(_art_path(file))


## 모형 파일을 읽어 붙잡아 둔다 (한 번 읽으면 다시 읽지 않는다)
func _keep(path: String) -> void:
	if not art_keep.has(path):
		art_keep[path] = load(path)


## 납작한 부채꼴 고리 (바닥과 나란히, 가운데가 +z). 왕이 베는 섬광용
func _arc_mesh(r_in: float, r_out: float, angle: float, steps: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in steps:
		var a0 := -angle * 0.5 + angle * k / steps
		var a1 := -angle * 0.5 + angle * (k + 1) / steps
		var i0 := Vector3(sin(a0), 0, cos(a0)) * r_in
		var o0 := Vector3(sin(a0), 0, cos(a0)) * r_out
		var i1 := Vector3(sin(a1), 0, cos(a1)) * r_in
		var o1 := Vector3(sin(a1), 0, cos(a1)) * r_out
		for v in [i0, o0, o1, i0, o1, i1]:
			st.add_vertex(v)
	return st.commit()


## 판 중에 처음 쓰는 모형을 판 시작 때 미리 읽고 합쳐 둔다 (판 중 처음 쓸 때 한 프레임이 60ms쯤 끊기던 것, v0.39)
## 보스 모형, 이 판에 나오는 탑 종류의 1~3단계 모형, 집, 울타리 조각
func _preload_art() -> void:
	_keep(ART_BOSS)
	for def in stage.plots:
		var type := str(def[3])
		var info: Dictionary = Data.TOWERS[type]
		if info.has("body"):
			for lv in range(1, TOWER_MAX_LEVEL + 1):
				_tower_mesh(type, lv)
				_tower_mat(type, lv)
		elif info.has("building"):
			_keep_art(str(info.building))
	for file in HOUSE_MODELS:
		_keep_art(file)
	for style in FENCE_STYLES:
		_fence_piece(style.model)


## 미리 한 번 그리기 (v0.79): 판 중에 처음 나오는 모형·묶음(탑, 병영, 집, 울타리, 섬광·파편·코인 묶음)을
## 판 시작 3프레임 동안 카메라 바로 앞에 아주 작게 그려 둔다. 그래픽 카드가 처음 그릴 때 셰이더를 번역하느라
## 판 중간(탑을 처음 지을 때 등)에 끊기던 것을 판을 읽는 순간으로 옮긴다. 보기만, 판 진행·난수와 무관
func _warm_up() -> void:
	await _warm_run(_warm_list(false), 0, false)


## 미리 그릴 것 목록 (v0.81): 하나씩 노드를 만들어 돌려주는 함수들. all = 모든 탑 종류(홈 화면·로딩 화면),
## 아니면 이 판에 나오는 탑만(판 시작 한꺼번에, 봇 판). 묶음 복사본은 목록을 만들 때 장면에 있는 묶음 기준
func _warm_list(all: bool) -> Array:
	var items: Array = []
	var types: Array = []
	for type in (Data.TOWERS.keys() if all else stage.plots.map(func(d): return str(d[3]))):
		if not types.has(type):
			types.append(type)
	for type in types:
		var info: Dictionary = Data.TOWERS[type]
		if info.has("body"):
			for lv in range(1, TOWER_MAX_LEVEL + 1):
				items.append(func() -> Node:
					var mi := MeshInstance3D.new()
					mi.mesh = _tower_mesh(type, lv)
					mi.material_override = _tower_mat(type, lv)
					return mi)
	var files: Array = HOUSE_MODELS.duplicate()
	for style in FENCE_STYLES:
		files.append(style.model)
	for type in types:
		var info: Dictionary = Data.TOWERS[type]
		if info.has("building") and not files.has(info.building):
			files.append(info.building)
	var fence_files := FENCE_STYLES.map(func(s): return s.model)
	for file in files:
		items.append(func() -> Node:
			var n := _art_instance(str(file))
			if not fence_files.has(file):
				_finish_model(n)   # v0.85: 판에서는 공통 마감 재질로 그린다 (_village_model)
			return n)
	# v0.80: PC에서 창을 띄워 재 보니 아래가 처음 나올 때도 0.3~1.1초 멈췄다 (1-3 봇: 첫 적 파편 6초, 보스 45초, 보스 아이템 79초)
	items.append(func() -> Node:   # 보스: 뼈대로 움직이는 모형 + 머리 위 큰 숫자
		var boss := _boss_model()
		_play_anim(boss.get_node("model"), "Walking_A")
		var label := Label3D.new()
		label.text = "0123456789"
		label.font = font
		label.font_size = 96
		label.outline_size = 24
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		boss.add_child(label)
		return boss)
	items.append(func() -> Node:   # 기사
		var kn := _knight_model()
		_play_anim(kn, "Idle")
		return kn)
	for kind in ["hourglass", "torch", "magnet"]:   # 보스 아이템
		items.append(func() -> Node: return _pickup_node(kind))
	for hidden in [torch_ring, king_slash]:   # 평소 숨겨 둔 것: 횃불 불 고리, 왕이 베는 섬광
		items.append(func() -> Node:
			var copy := hidden.duplicate() as Node3D
			copy.visible = true
			copy.transform = Transform3D.IDENTITY
			return copy)
	var shots: Array = [[mesh_arrow, mat_arrow]]   # 탑 탄
	for type in shot_mats:
		shots.append([mesh_ball, shot_mats[type]])
	for s in shots:
		items.append(func() -> Node:
			var mi := MeshInstance3D.new()
			mi.mesh = s[0]
			mi.material_override = s[1]
			return mi)
	# 묶음(적·코인·섬광): 판 코드가 매 프레임 그릴 개수를 다시 정해서, 원래 묶음의 개수를 1로 바꿔 두면 다음 프레임에 0으로 돌아가
	# 그려지지 않았다(v0.79). 같은 모양·재질의 1개짜리 묶음을 따로 만들어 같이 그린다 (v0.80)
	for n in find_children("*", "MultiMeshInstance3D", true, false):
		var src := n as MultiMeshInstance3D
		if src.multimesh == null or src.multimesh.mesh == null:
			continue
		items.append(func() -> Node:
			var mm := MultiMesh.new()
			mm.transform_format = src.multimesh.transform_format
			mm.use_custom_data = src.multimesh.use_custom_data
			mm.use_colors = src.multimesh.use_colors
			mm.mesh = src.multimesh.mesh
			mm.instance_count = 1
			mm.set_instance_transform(0, Transform3D.IDENTITY)
			if mm.use_colors:
				mm.set_instance_color(0, Color(1, 1, 1))
			var copy := MultiMeshInstance3D.new()
			copy.multimesh = mm
			copy.material_override = src.material_override
			copy.cast_shadow = src.cast_shadow
			return copy)
	return items


## 목록을 카메라 바로 앞에 아주 작게 그린다. per_frame = 한 프레임에 더할 개수(0 = 한꺼번에).
## 다 더한 뒤 몇 프레임 그려 두었다가 재질을 붙잡고(_keep_materials) 지운다.
## loading = 로딩 화면 막대를 채운다. 도중에 장면이 바뀌면(홈에서 시작을 누름) 거기서 멈춘다
func _warm_run(items: Array, per_frame: int, loading: bool) -> void:
	var root := Node3D.new()
	root.transform = Transform3D(Basis.from_scale(Vector3.ONE * WARM_SCALE), Vector3(0, 0, -WARM_DIST))
	cam.add_child(root)
	for i in items.size():
		var n: Node = items[i].call()
		if n != null:
			root.add_child(n)
		if per_frame > 0 and (i + 1) % per_frame == 0:
			if loading:
				_show_loading(float(i + 1) / float(items.size()))
			await get_tree().process_frame
			if not is_instance_valid(root) or not root.is_inside_tree():
				return
			if (i + 1) % (per_frame * WARM_KEEP_EVERY) == 0:
				_keep_materials()   # 홈에서 도중에 시작을 눌러도 여기까지 번역한 것은 남게
	for k in 3:
		await get_tree().process_frame
		if not is_instance_valid(root) or not root.is_inside_tree():
			return
	_keep_materials()
	root.queue_free()


## 홈 화면에 있는 동안 판에 쓸 것을 조금씩 미리 그린다 (v0.81). 다 하면 warm_done = true라 판은 로딩 화면 없이 바로 시작한다.
## 홈에는 적·코인 묶음과 왕이 없으니 여기서 만든다 (왕은 카메라 앞 미리 그리기 자리에 옮겨 같이 그려진다)
func _warm_in_menu() -> void:
	if warm_done:
		return
	for k in 2:   # 홈 화면이 먼저 뜨게
		await get_tree().process_frame
	_build_shared_resources()
	_build_king()
	var items := _warm_list(true)
	items.push_front(func() -> Node:
		king.get_parent().remove_child(king)
		king.position = Vector3.ZERO
		return king)
	await _warm_run(items, WARM_PER_FRAME, false)
	if is_inside_tree():
		warm_done = true


## 판 시작: 아직 다 번역 안 했으면(홈에서 바로 시작) 로딩 화면을 띄우고 조금씩 그린 뒤 판을 연다 (v0.81)
func _warm_with_loading() -> void:
	playing = false
	var intro: String = lbl_center.text   # 판 시작 안내 글: 로딩 화면에 가리니 끝난 뒤 다시 띄운다
	_show_loading(0.0)
	# 판 장면도 처음 그릴 때 이 PC에서 약 9초 번역한다. 한꺼번에 그리면 홈 화면이 멈춘 채로 보이므로,
	# 3D를 전부 숨겨 첫 프레임엔 로딩 화면만 그리고, 조금씩 다시 보이게 하며 막대를 채운다
	var items: Array = []
	for c in get_children():
		var n3 := c as Node3D
		if n3 != null and n3 != cam and n3 != sun and n3.visible:
			n3.visible = false
			items.append(func() -> Node:
				n3.visible = true
				return null)
	items.append_array(_warm_list(true))
	await _warm_run(items, WARM_LOADING_PER_FRAME, true)
	if not is_inside_tree():
		return
	warm_done = true
	_hide_loading()
	playing = true
	if intro != "":
		_show_notice(intro, 3.0)


## 이 장면이 쓰는 재질을 종류마다 하나씩 mat_keep에 붙잡아 둔다 (놓지 않는다). 장면을 다시 읽어도(월드 바꾸기·다시 하기)
## 같은 종류의 재질이 살아 있으면 엔진이 번역해 둔 셰이더를 그대로 쓴다 (v0.80)
func _keep_materials() -> void:
	var seen := {}
	for n in find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		var list: Array = [g.material_override]
		var mesh: Mesh = null
		if g is MeshInstance3D:
			var mi := g as MeshInstance3D
			mesh = mi.mesh
			for s in mi.get_surface_override_material_count():
				list.append(mi.get_surface_override_material(s))
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh != null:
			mesh = (g as MultiMeshInstance3D).multimesh.mesh
		elif g is CPUParticles3D:
			mesh = (g as CPUParticles3D).mesh
		if mesh != null:
			for s in mesh.get_surface_count():
				list.append(mesh.surface_get_material(s))
		for m in list:
			if m != null and not seen.has(m) and not mat_checked.has(m):
				seen[m] = true
				mat_checked[m] = true
				var key := _material_kind(m)
				if not mat_keep.has(key):
					mat_keep[key] = m


## 재질의 셰이더를 가르는 설정만 모은 글자 (켜고 끄는 값·고르는 값·그림이 있는지). 색·숫자는 셰이더가 같아서 뺀다
func _material_kind(m: Material) -> String:
	if m is ShaderMaterial:
		return "S%d" % (m as ShaderMaterial).shader.get_instance_id() if (m as ShaderMaterial).shader else "S"
	var parts: PackedStringArray = [m.get_class()]
	for p in m.get_property_list():
		if not (int(p.usage) & PROPERTY_USAGE_STORAGE):
			continue
		var v: Variant = m.get(p.name)
		match typeof(v):
			TYPE_BOOL, TYPE_INT:
				parts.append(str(v))
			TYPE_OBJECT:
				parts.append("T" if v != null else "-")
	return ",".join(parts)


## 모형의 실제 크기 (꼭짓점을 직접 잰다. 파일에 적힌 크기가 실제보다 큰 모형이 있다)
func _mesh_bounds(m: Mesh, xf: Transform3D) -> AABB:
	var box := AABB()
	var first := true
	for s in m.get_surface_count():
		for v in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = xf * v
			if first:
				box = AABB(p, Vector3.ZERO)
				first = false
			else:
				box = box.expand(p)
	return box


## 마을 모형 하나: 좌우·앞뒤 중 긴 쪽이 width m가 되게 키우고, 바닥 가운데를 원점에 둔다. 앞(문)이 +z
func _village_model(file: String, width: float) -> Node3D:
	var model: Node3D = _art_instance(file)
	var box := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var b := _mesh_bounds((mi as MeshInstance3D).mesh, _local_xf(mi, model))
		box = b if first else box.merge(b)
		first = false
	_finish_model(model)
	var s := width / maxf(box.size.x, box.size.z)
	model.scale = Vector3.ONE * s
	model.position = -Vector3(box.get_center().x, box.position.y, box.get_center().z) * s
	var root := Node3D.new()
	root.add_child(model)
	return root


## 울타리 조각 하나를 읽어 길이 방향을 z로 돌리고 바닥 가운데를 원점에 맞춘 값 (모형마다 한 번. 울타리는 탑을 지을 때마다 다시 만든다)
func _fence_piece(file: String) -> Dictionary:
	if fence_pieces.has(file):
		return fence_pieces[file]
	var inst: Node3D = _art_instance(file)
	var mi := inst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var box := _mesh_bounds(mi.mesh, _local_xf(mi, inst))
	var turn := Basis.IDENTITY
	var piece := box.size.z
	var thick := box.size.x
	if box.size.x > box.size.z:
		turn = Basis(Vector3.UP, PI * 0.5)   # 길이 방향이 x인 조각은 z로 돌린다
		piece = box.size.x
		thick = box.size.z
	var p := {
		"mesh": mi.mesh, "piece": piece, "thick": thick, "height": box.size.y,
		"base": Transform3D(turn, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -Vector3(box.get_center().x, box.position.y, box.get_center().z)) * _local_xf(mi, inst),
	}
	inst.free()
	fence_pieces[file] = p
	return p


## 울타리 한 구간 모형: 조각(길이 방향을 z로 돌려 가운데·바닥에 맞춘 것)을 a~b 길이만큼 이어 붙여 한 덩어리로 합친다
func _fence_mesh(style: Dictionary, length: float) -> ArrayMesh:
	var p: Dictionary = _fence_piece(style.model)
	var piece: float = p.piece
	var n := maxi(1, roundi(length / piece))
	var stretch := length / (n * piece)
	var size := Vector3(float(style.thick) / float(p.thick), float(style.height) / float(p.height), stretch)
	var m: Mesh = p.mesh
	var base: Transform3D = p.base
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in n:
		var xf := Transform3D(Basis.from_scale(size), Vector3(0, 0, -length * 0.5 + (k + 0.5) * piece * stretch)) * base
		for s in m.get_surface_count():
			st.append_from(_baked_colors(m, s), 0, xf)   # v0.88: 블록 조각은 색마다 면이 따로라 꼭짓점 색으로 합친다
	if not fence_mats.has(style.model + str(style.tint)):
		var mat := ShaderMaterial.new()
		mat.shader = _shader(DECOR_SHADER)
		mat.set_shader_parameter("tint", style.tint)
		fence_mats[style.model + str(style.tint)] = mat
	st.set_material(fence_mats[style.model + str(style.tint)])
	return st.commit()


## 모형의 면 하나를 재질 색(albedo_color)을 꼭짓점 색으로 넣은 메시로 (v0.66: 재질이 여러 개인 Kenney Nature 모형을 한 덩어리로 합치려고).
## 텍스처는 재질마다 다를 수 있어 버리고, 나무·바위 셰이더(DECOR_SHADER)는 꼭짓점 색만 쓴다
func _baked_colors(m: Mesh, k: int) -> ArrayMesh:
	var arrays := m.surface_get_arrays(k)
	var col := Color(1, 1, 1)
	var mat := m.surface_get_material(k)
	if mat is StandardMaterial3D:
		col = DECOR_RECOLOR.get(mat.resource_name, (mat as StandardMaterial3D).albedo_color).srgb_to_linear()   # 셰이더의 COLOR는 선형 색이라 바꿔 넣는다
	var n: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var cols := PackedColorArray()
	cols.resize(n)
	cols.fill(col)
	arrays[Mesh.ARRAY_COLOR] = cols
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


## 맵 장식 모형 하나(나무·바위): 바닥 가운데를 원점에 맞추고 높이가 height m가 되게 합쳐 둔다 (MultiMesh로 수십 개 그린다)
func _decor_mesh(file: String, height: float) -> ArrayMesh:
	var inst: Node3D = _art_instance(file)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var box := AABB()
	var first := true
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var b := _mesh_bounds((mi as MeshInstance3D).mesh, _local_xf(mi, inst))
		box = b if first else box.merge(b)
		first = false
	var s := height / box.size.y
	var xf := Transform3D(Basis.from_scale(Vector3.ONE * s), -Vector3(box.get_center().x, box.position.y, box.get_center().z) * s)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		for k in m.get_surface_count():
			st.append_from(_baked_colors(m, k), 0, xf * _local_xf(mi, inst))
	inst.free()
	return st.commit()


## v0.90 왕 모형 하나 (겉모습 look = KING_LOOKS 번호). 판의 왕과 진열장(--gallery --kinglooks)이 같이 쓴다
## 블록 왕(v0.88, 파란 옷·큰 금관·금 홀) 위에 겉모습의 망토 색과 관을 입힌다. 앞이 +z (이동 방향을 본다)
func _king_model(look: int, kind := "basic") -> Node3D:
	var m := _block_character(ART_KING, KING_ART_SCALE)
	_apply_king_look(m, KING_LOOKS[clampi(look, 0, KING_LOOKS.size() - 1)])
	_apply_king_kind(m, kind)   # v0.28.2 왕마다 소품
	return m


## 왕 겉모습을 입힌다 (v0.90 블록 왕): 망토 재질(KING_CAPE_MAT)을 look.cape 색으로, 머리의 금관 재질을 관 색으로 칠하고,
## 관 모양이 spikes를 더 달면 머리 꼭대기에 금 블록 뾰족을 그만큼 세운다. 모형 파일은 그대로 (보기만)
func _apply_king_look(model: Node3D, look: Dictionary) -> void:
	var style: Dictionary = KING_CROWNS[look.crown]
	var head := model.find_child("head", true, false) as Node3D
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var on_head := head != null and (m == head or head.is_ancestor_of(m))
		for k in m.mesh.get_surface_count():
			var src := m.get_active_material(k)
			if not (src is StandardMaterial3D):
				continue
			var col: Variant = null
			if src.resource_name == KING_CAPE_MAT:
				col = look.cape
			elif look.get("cow", false) and src.resource_name in COW_RECOLOR:
				col = COW_RECOLOR[src.resource_name]
			elif look.get("snow", false) and src.resource_name in SNOW_RECOLOR:
				col = SNOW_RECOLOR[src.resource_name]
			elif on_head and src.resource_name in KING_CROWN_MATS and style.color != null:
				col = style.color
			if col != null:
				var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = col
				m.set_surface_override_material(k, mat)
	if look.get("cow", false) and head != null:
		_apply_cow(model, head)
	if look.get("snow", false) and head != null:
		_apply_snow(model, head)
	var extra := int(style.spikes)
	if extra <= 0 or head == null:
		return
	# 큰 관: 머리 위 금관 둘레에 높은 블록 뾰족을 더 세운다 (머리 모형의 맨 위를 재서 얹는다)
	var top := 0.0
	var mid := Vector3.ZERO
	for mi in [head] + head.find_children("*", "MeshInstance3D", true, false):
		if mi is MeshInstance3D:
			var box: AABB = (mi as MeshInstance3D).get_aabb()
			box = (head.global_transform.affine_inverse() * (mi as Node3D).global_transform) * box if mi != head else box
			top = maxf(top, box.end.y)
			mid = box.get_center()
	var crown := Node3D.new()
	crown.name = "crown"
	head.add_child(crown)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = style.color if style.color != null else Color(1.0, 0.76, 0.18)
	mat.roughness = 0.6
	for i in extra:
		var x := (float(i) - (extra - 1) / 2.0) * 0.1
		var h := KING_CROWN_SPIKE_H * (1.0 - absf(x) * 1.6)
		var spike := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.07, h, 0.07)
		spike.mesh = bm
		spike.material_override = mat
		spike.position = Vector3(mid.x + x, top + h * 0.5 - 0.04, mid.z + 0.12)
		crown.add_child(spike)


func _build_king() -> void:
	king = Node3D.new()
	king.position = _king_start(stage)
	add_child(king)
	king_look_play = _worn_look(king_play)   # v0.28.2 왕마다 입은 겉모습 + 왕 소품
	king_model = _king_model(king_look_play, king_play)
	king.add_child(king_model)
	_play_anim(king_model, "Idle")
	# v0.71: 탑·회관 뒤에 가려도 왕이 보이게, 가려진 부분만 파란 그림자로 그린다 (엔진의 스텐실 X-Ray, 판정과 무관).
	# 왕 자신의 부위끼리 가린 곳(투구 속 머리 등)은 스텐실이 막아서 안 그린다
	for mi in king_model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for k in m.mesh.get_surface_count():   # v0.88: 블록 모형은 색마다 면이 따로라 면마다 바꾼다
			var src := m.get_active_material(k)
			if not (src is StandardMaterial3D):
				continue
			var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
			mat.stencil_mode = BaseMaterial3D.STENCIL_MODE_XRAY
			mat.stencil_color = KING_XRAY_COLOR
			m.set_surface_override_material(k, mat)
	# 발밑 고리 = 코인이 끌려오는 범위 (이 안에 들어온 코인만 줍는다)
	king_ring = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = coin_pull_range - 0.1
	tor.outer_radius = coin_pull_range
	tor.rings = 48
	king_ring.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(1.0, 0.85, 0.25, 0.3)   # 옅게 (v0.59: 베는 섬광보다 눈에 띄지 않게)
	king_ring.material_override = rm
	king_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	king_ring.position = Vector3(0, 0.06, 0)
	king_ring.scale = Vector3(1, 0.05, 1)
	king.add_child(king_ring)
	# 왕이 벨 때 적 쪽으로 번쩍이는 금빛 반원 (v0.59, 왕이 싸우는 게 보이게). 평소엔 숨김
	king_slash = MeshInstance3D.new()
	king_slash.mesh = _arc_mesh(KING_RANGE * 0.45, KING_RANGE * 1.05, PI, 16)
	var slash_mat := _unshaded(KING_SLASH_COLOR)
	slash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	slash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	slash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	king_slash.material_override = slash_mat
	king_slash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	king_slash.visible = false
	king.add_child(king_slash)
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
	cam_base = king.position + CAM_OFFSET
	cam.position = cam_base
	cam.look_at(king.position + CAM_LOOK, Vector3.UP)




## UI 아이콘 그림 (v0.48, art/icons/<key>.png). 한 번 읽은 것은 캐시에 둔다. 없으면 null (그림 없이 숫자만 보인다)
func _icon(key: String) -> Texture2D:
	if not icon_tex.has(key):
		var path := ICON_DIR + key + ".png"
		icon_tex[key] = load(path) as Texture2D if ResourceLoader.exists(path) else null
	return icon_tex[key]


## 장면이 한 번 그려진 뒤 재질을 붙잡는다 (홈 화면용. 판은 _warm_up 끝에서 한다)
func _keep_materials_soon() -> void:
	for k in 2:
		await get_tree().process_frame
	_keep_materials()


## v0.85 공통 마감: 모형 안의 보통 재질(텍스처 + 색)을 MODEL_SHADER 재질로 바꾼다. 같은 원래 재질은 같은 새 재질 하나를 쓴다(finish_mats)
func _finish_model(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		for k in mi.mesh.get_surface_count():
			var src := mi.get_active_material(k) as StandardMaterial3D
			if src == null or src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			if not finish_mats.has(src):
				var m := ShaderMaterial.new()
				m.shader = _shader(MODEL_SHADER)
				if src.albedo_texture:
					m.set_shader_parameter("tex", src.albedo_texture)
				m.set_shader_parameter("albedo", src.albedo_color)
				finish_mats[src] = m
			mi.set_surface_override_material(k, finish_mats[src])


## 왕관 무늬 코인 재질 (v0.12.1). stand = 세워서 돌리기, use_color = 개체 색 곱하기(큰 코인은 흰색 바탕)
func _coin_shader_mat(stand: bool, use_color: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(COIN_SHADER)
	m.set_shader_parameter("albedo", Color(1, 1, 1) if use_color else COIN_GOLD)
	m.set_shader_parameter("stand", stand)
	m.set_shader_parameter("use_color", use_color)
	m.set_shader_parameter("radius", COIN_RADIUS)
	return m


## v0.28.0 기사 겉모습: blue 재질 = 옷, silver 재질 = 갑옷
func _paint_knight(model: Node3D, look: Dictionary) -> void:
	if look.cloth == KNIGHT_LOOKS[0].cloth and look.armor == KNIGHT_LOOKS[0].armor:
		return
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for k in m.mesh.get_surface_count():
			var src := m.get_active_material(k)
			if not (src is StandardMaterial3D):
				continue
			var col: Variant = null
			if src.resource_name == "blue":
				col = look.cloth
			elif src.resource_name == "silver":
				col = look.armor
			if col != null:
				var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = col
				m.set_surface_override_material(k, mat)


## v0.28.0 우왕: 머리에 뿔 둘·귀 둘·분홍 코·검은 얼룩을 블록으로 붙인다 (머리 모형을 재서 얹는다)
func _cow_box(node: Node3D, deep: bool) -> AABB:
	var box := AABB()
	var first := true
	var list: Array = [node] + (node.find_children("*", "MeshInstance3D", true, false) if deep else [])
	for mi in list:
		if mi is MeshInstance3D:
			var b: AABB = (mi as MeshInstance3D).get_aabb()
			if mi != node:
				b = (node.global_transform.affine_inverse() * (mi as Node3D).global_transform) * b
			box = b if first else box.merge(b)
			first = false
	return box


func _cow_block(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rot_z := 0.0) -> void:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.7
	m.material_override = mat
	m.position = pos
	m.rotation.z = rot_z
	parent.add_child(m)


## v0.28.0 우왕: 머리에 뿔·귀·분홍 코, 몸통 앞에 검은 얼룩 (모형을 재서 블록을 붙인다)
func _apply_cow(model: Node3D, head: Node3D) -> void:
	var box := _cow_box(head, false)   # 머리 블록만 (관은 빼고)
	var c := box.get_center()
	var w := box.size.x
	var h := box.size.y
	var white := Color(0.97, 0.95, 0.92)
	var ink := Color(0.12, 0.11, 0.12)
	for s in [-1.0, 1.0]:
		_cow_block(head, Vector3(w * 0.17, h * 0.24, w * 0.17), Vector3(c.x + s * w * 0.58, box.end.y - h * 0.08, c.z), Color(0.96, 0.90, 0.72), -s * 0.75)   # 뿔
		_cow_block(head, Vector3(w * 0.26, h * 0.14, w * 0.14), Vector3(c.x + s * w * 0.62, c.y + h * 0.12, c.z), white)   # 귀
	_cow_block(head, Vector3(w * 0.5, h * 0.2, w * 0.1), Vector3(c.x, box.position.y + h * 0.14, box.end.z + w * 0.03), Color(1.0, 0.68, 0.72))   # 코
	for d in [w * 0.1, -w * 0.1]:   # 콧구멍
		_cow_block(head, Vector3(w * 0.07, h * 0.06, w * 0.02), Vector3(c.x + d, box.position.y + h * 0.14, box.end.z + w * 0.085), Color(0.55, 0.25, 0.3))
	var hips := model.find_child("hips", true, false) as MeshInstance3D
	if hips != null:
		var hb := _cow_box(hips, false)
		var hc := hb.get_center()
		_cow_block(hips, Vector3(hb.size.x * 0.32, hb.size.y * 0.3, 0.02), Vector3(hc.x - hb.size.x * 0.2, hc.y + hb.size.y * 0.15, hb.end.z + 0.01), ink)
		_cow_block(hips, Vector3(hb.size.x * 0.22, hb.size.y * 0.22, 0.02), Vector3(hc.x + hb.size.x * 0.24, hc.y - hb.size.y * 0.05, hb.end.z + 0.01), ink)


func _wav16(samples: PackedFloat32Array, rate: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


## v0.28.1 "음머~": 낮은 음이 살짝 올랐다 내려가는 소리. 배음마다 '우' 모음 자리(350Hz·800Hz) 근처를 키운다.
## 처음 0.15초는 입을 다문 '음'이라 높은 배음을 줄인다
func _make_moo() -> AudioStreamWAV:
	var rate := 22050
	var dur := 1.15
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / rate
		var f0: float = lerpf(125.0, 150.0, t / 0.2) if t < 0.2 else lerpf(150.0, 98.0, (t - 0.2) / (dur - 0.2))
		f0 *= 1.0 + 0.012 * sin(TAU * 5.5 * t)
		phase += f0 / rate
		var mouth := clampf((t - 0.08) / 0.15, 0.0, 1.0)   # 0 = 다문 입, 1 = 벌린 입
		var s := 0.0
		for h in range(1, 16):
			var fh := f0 * h
			if fh > 3000.0:
				break
			var a := exp(-pow((fh - 350.0) / 160.0, 2.0)) + 0.55 * exp(-pow((fh - 820.0) / 220.0, 2.0)) * mouth + 0.25 / h
			if fh > 300.0:
				a *= lerpf(0.25, 1.0, mouth)
			s += a * sin(TAU * phase * h)
		var env := minf(1.0, t / 0.1) * minf(1.0, (dur - t) / 0.35)
		out[i] = s * env * 0.32
	return _wav16(out, rate)


## v0.28.1 카우벨 '땡': 어긋난 두 사각파(540Hz·800Hz)가 빠르게 줄고 꼬리가 짧게 남는다
func _make_cowbell() -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.45
	var n := int(rate * dur)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / rate
		var sq := (1.0 if sin(TAU * 540.0 * t) >= 0.0 else -1.0) + (1.0 if sin(TAU * 800.0 * t) >= 0.0 else -1.0)
		lp += (sq - lp) * 0.35   # 거친 모서리를 조금 깎는다
		var env := minf(1.0, t / 0.002) * (0.7 * exp(-t / 0.025) + 0.3 * exp(-t / 0.16))
		out[i] = lp * env * 0.45
	return _wav16(out, rate)


## 우왕 소리. moo = true면 "음머~", 아니면 카우벨
func _cow_sound(moo: bool) -> void:
	if snd_moo == null:
		return
	if moo:
		snd_moo.pitch_scale = randf_range(0.95, 1.05)
		_play(snd_moo)
	else:
		snd_cowbell.pitch_scale = randf_range(0.97, 1.03)
		_play(snd_cowbell)


## v0.28.2 왕마다 다른 기본 모습 (준기님: 왕별 겉모습). 겉모습(망토·관)과 따로, 몸에 블록 소품을 붙인다.
## 좌표는 블록 왕 모형(tools/blockart king)의 부위 기준: hips 앞 = +z, 등 = -z(z -0.27), head 꼭대기(관 포함) y 0.86
func _apply_king_kind(model: Node3D, key: String) -> void:
	var hips := model.find_child("hips", true, false) as Node3D
	var head := model.find_child("head", true, false) as Node3D
	var arm_l := model.find_child("arm_l", true, false) as Node3D
	if hips == null or head == null or arm_l == null:
		return
	var wood := Color(0.55, 0.36, 0.2)
	var gold := Color(1.0, 0.78, 0.2)
	match key:
		"merchant":   # 등에 큰 돈자루, 위로 금화가 삐져나온다 (디자이너 검토 12-19)
			_prop(hips, Vector3(0.5, 0.5, 0.3), Vector3(0, 0.36, -0.4), Color(0.62, 0.42, 0.22))
			_prop(hips, Vector3(0.22, 0.08, 0.16), Vector3(0, 0.64, -0.4), Color(0.4, 0.26, 0.14))
			for c in [[-0.12, 0.62, 0.3], [0.12, 0.7, -0.35], [0.0, 0.74, 0.1]]:
				_prop(hips, Vector3(0.14, 0.05, 0.14), Vector3(c[0], c[1], -0.4), gold, Vector3(c[2], 0, c[2]))
		"warrior":   # 등에 큰 칼, 손잡이가 머리 옆으로
			var sw := _prop_group(hips, Vector3(0, 0.5, -0.33), Vector3(0, 0, 0.8 + PI))
			_prop(sw, Vector3(0.14, 0.8, 0.04), Vector3(0, 0.2, 0), Color(0.86, 0.88, 0.94))
			_prop(sw, Vector3(0.32, 0.06, 0.08), Vector3(0, -0.22, 0), gold)
			_prop(sw, Vector3(0.06, 0.16, 0.06), Vector3(0, -0.33, 0), Color(0.4, 0.22, 0.12))
			_prop(sw, Vector3(0.09, 0.08, 0.09), Vector3(0, -0.44, 0), gold)
		"archer":   # 등에 활 + 화살통 (깃 청록)
			var bow := _prop_group(hips, Vector3(0.06, 0.4, -0.33), Vector3(0, 0, -0.55))
			_prop(bow, Vector3(0.06, 0.34, 0.06), Vector3(-0.07, 0, 0), wood)
			_prop(bow, Vector3(0.06, 0.26, 0.06), Vector3(-0.02, 0.28, 0), wood, Vector3(0, 0, -0.45))
			_prop(bow, Vector3(0.06, 0.26, 0.06), Vector3(-0.02, -0.28, 0), wood, Vector3(0, 0, 0.45))
			_prop(bow, Vector3(0.03, 0.8, 0.03), Vector3(0.05, 0, 0), Color(0.95, 0.95, 0.9))
			var q := _prop_group(hips, Vector3(-0.16, 0.3, -0.36), Vector3(0, 0, 0.35))
			_prop(q, Vector3(0.15, 0.38, 0.15), Vector3.ZERO, Color(0.45, 0.28, 0.16))
			for k in 3:
				_prop(q, Vector3(0.05, 0.1, 0.05), Vector3(-0.045 + 0.045 * k, 0.24, 0), Color(0.23, 0.65, 0.64))
		"dragon":   # 관 위로 솟은 아이보리 뿔, 등에 위로 벌린 주홍 날개
			var wing := Color(0.89, 0.33, 0.23)
			for s in [-1.0, 1.0]:
				_prop(head, Vector3(0.12, 0.3, 0.12), Vector3(s * 0.24, 0.82, -0.08), Color(0.95, 0.88, 0.7), Vector3(-0.4, 0, -s * 0.35))
				var wg := _prop_group(hips, Vector3(s * 0.12, 0.5, -0.32), Vector3(0, s * 0.35, -s * 0.4))
				_prop(wg, Vector3(0.34, 0.28, 0.05), Vector3(s * 0.15, 0, 0), wing)
				_prop(wg, Vector3(0.12, 0.12, 0.05), Vector3(s * 0.34, 0.12, 0), wing)
		"captain":   # 왼팔에 방패(가로 금띠), 관 뒤에 크림색 깃털
			_prop(arm_l, Vector3(0.04, 0.4, 0.34), Vector3(-0.1, -0.16, 0.02), gold)
			_prop(arm_l, Vector3(0.03, 0.34, 0.28), Vector3(-0.125, -0.16, 0.02), Color(0.2, 0.36, 0.85))
			_prop(arm_l, Vector3(0.01, 0.05, 0.28), Vector3(-0.14, -0.16, 0.02), gold)
			_prop(arm_l, Vector3(0.02, 0.1, 0.1), Vector3(-0.15, -0.16, 0.02), gold, Vector3(PI / 4, 0, 0))
			_prop(head, Vector3(0.07, 0.36, 0.14), Vector3(0, 0.9, -0.15), Color(0.95, 0.91, 0.85), Vector3(-0.6, 0, 0))


func _prop_group(parent: Node3D, pos: Vector3, rot: Vector3) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation = rot
	parent.add_child(g)
	return g


func _prop(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.7
	m.material_override = mat
	m.position = pos
	m.rotation = rot
	parent.add_child(m)
	return m


## v0.28.3 눈이왕(전설): 얼굴 앞 당근 코, 몸통 앞 석탄 단추 셋, 목에 빨간 목도리
func _apply_snow(model: Node3D, head: Node3D) -> void:
	var box := _cow_box(head, false)
	var c := box.get_center()
	var w := box.size.x
	var h := box.size.y
	_cow_block(head, Vector3(w * 0.12, w * 0.12, w * 0.42), Vector3(c.x, box.position.y + h * 0.3, box.end.z + w * 0.18), Color(1.0, 0.5, 0.12))   # 당근 코
	var hips := model.find_child("hips", true, false) as MeshInstance3D
	if hips != null:
		var hb := _cow_box(hips, false)
		for k in 3:
			_cow_block(hips, Vector3(0.07, 0.07, 0.03), Vector3(0, hb.end.y - 0.1 - 0.12 * k, hb.end.z + 0.01), Color(0.12, 0.11, 0.12))   # 석탄 단추
		_cow_block(hips, Vector3(hb.size.x + 0.04, 0.09, hb.size.z + 0.04), Vector3(hb.get_center().x, hb.end.y - 0.03, hb.get_center().z), Color(0.85, 0.15, 0.15))   # 빨간 목도리
		_cow_block(hips, Vector3(0.12, 0.3, 0.05), Vector3(0.16, hb.end.y - 0.18, hb.end.z + 0.02), Color(0.85, 0.15, 0.15))   # 목도리 늘어진 끝
