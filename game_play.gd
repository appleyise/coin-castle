@abstract
extends "res://game_world.gd"
## 판 진행: 왕 이동·공격, 적, 코인, 보스 아이템, 기사, 칸, 탑, 불바닥, 병사, 연출, 집
## (파일 구성은 game_base.gd 맨 위)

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
		_play_anim(king_model, "Running_A")
	else:
		_play_anim(king_model, "Idle")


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
		if p.kind in ["rain", "dragon", "fury", "storm", "charge"] and not _bot_hall_in_danger():
			continue   # 봇은 회관이 깎였거나 회관 둘레에 적이 몰렸을 때만 화살비를 부른다 (v0.12.0)
		if p.kind == "dragon":
			return p.pos   # 위험할 때 살 수 있으면 다른 칸보다 먼저 (v0.20.0)
		if p.kind == "branch" and int(p.branch) != test_branch:
			continue   # 갈래는 --branch로 정한 쪽만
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
	return _king_start(stage)


## 봇: 회관이 위험한가 (회관 체력이 깎였거나, 회관 둘레 BOT_RAIN_REACH 안에 적이 BOT_RAIN_CROWD마리 넘게 있다)
func _bot_hall_in_danger() -> bool:
	if hall_hp < hall_max:
		return true
	var pts: PackedVector3Array = lanes[0].pts
	var hall: Vector3 = pts[pts.size() - 1]
	var r2: float = BOT_RAIN_REACH * BOT_RAIN_REACH
	var n := 0
	for e in enemies:
		if hall.distance_squared_to(e.pos) < r2:
			n += 1
			if n > BOT_RAIN_CROWD:
				return true
	return false


func _king_attack(delta: float) -> void:
	cow_moo_cd -= delta   # v0.28.1 우왕 소리 쉬는 시간
	cow_bell_cd -= delta
	# 베는 섬광: KING_SLASH_TIME초 동안 커지며 흐려진다
	if king_slash_t >= 0.0:
		king_slash_t += delta / KING_SLASH_TIME
		if king_slash_t >= 1.0:
			king_slash_t = -1.0
			king_slash.visible = false
		else:
			king_slash.scale = Vector3.ONE * lerpf(0.7, 1.15, king_slash_t)
			var sc := KING_SLASH_COLOR
			sc.a *= 1.0 - king_slash_t * king_slash_t
			(king_slash.material_override as StandardMaterial3D).albedo_color = sc
	king_cd -= delta
	if king_cd > 0.0:
		return
	if king_shots > 0:   # v0.28.0 궁수왕: 베지 않고 멀리 있는 적에게 화살을 쏜다
		_king_shoot()
		return
	var target := _nearest_enemy(king.position, king_range)
	if target == -1:
		return
	king_cd = king_gap
	var to: Vector3 = enemies[target].pos - king.position
	king_slash.global_rotation = Vector3(0, atan2(to.x, to.z), 0)   # 왕 몸은 달리는 쪽으로 돌아 있으니 세상 기준으로 적 쪽을 향한다
	king_slash.position = Vector3(0, KING_SLASH_Y, 0)
	king_slash_t = 0.0
	king_slash.visible = true
	var killed := _damage_area(king.position, king_range, _hp_level(false), king_hits, 1)
	_spawn_flash(king.position + Vector3(0, 0.3, 0), king_range, Color(0.75, 0.9, 1.0, 0.3), true)
	if killed > 0:
		_spawn_debris(king.position + Vector3(0, 0.5, 0), 3 + killed * 2, mesh_debris)
	elif last_hits > 0:
		_spawn_debris(king.position + Vector3(0, 0.5, 0), 4, mesh_spark)
	snd_swing.pitch_scale = randf_range(0.9, 1.15)
	_play(snd_swing)
	_cow_fx(killed)


# ───────────── 적 ─────────────
## 지금 나오는 쫄몹의 체력
## late = false: 왕·기사·횃불의 피해 (v0.22.0). 끝없는 판 후반에 더 오르는 몫은 빼서, 늦게까지 버티면 왕도 한 방에 못 벤다 (1-1을 왕과 기사만으로 24분 버텼다)
func _hp_level(late: bool = true) -> int:
	var level := int(stage.hp_start) + int(elapsed / float(stage.hp_ramp))
	if endless and elapsed > float(stage.time):
		# 끝없는 판: 원래 스테이지 시간을 넘기면 넘긴 시간의 제곱으로 더 오른다 (언젠가는 반드시 무너지게)
		var over := elapsed - float(stage.time)
		level += int(maxf(pow(over / ENDLESS_RAMP, 2.0), pow(over / ENDLESS_RAMP_LATE, 4.0) if late else 0.0))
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
	_update_lane_arrows(delta)
	# 분열병이 쓰러진 자리에서 한 줄 (적 배열을 도는 중에 늘리지 않으려고 한 프레임 미룬다)
	for sp in pending_splits:
		for slot in ROW_SLOTS:
			_spawn_unit(sp[0], sp[2], float(sp[1]) + slot.y + randf_range(-0.3, 0.3), slot.x + randf_range(-0.15, 0.15))
	pending_splits.clear()
	var ramp := clampf(elapsed / (float(stage.time) * 0.66), 0.0, 1.0)
	var interval := lerpf(float(stage.row_start), float(stage.row_end), ramp)
	var open_lanes: Array = []
	for lane in lanes:
		_update_lane_warn(lane)
		if elapsed < lane.open_at:
			continue
		open_lanes.append(lane)
		if not lane.announced:
			lane.announced = true
			_show_lane_arrows(lane)   # v0.89: 판 처음·새 길이 열릴 때 글 알림 대신 길 위 화살표로 (준기님)
		lane.timer -= delta
		while lane.timer <= 0.0:
			lane.timer += interval * lane.mult
			lane.rows += 1
			# 기본은 보병 줄. every번째 줄마다 한 줄은 방패병·분열병 같은 다른 종류의 줄 (뒤에 있는 규칙이 이긴다)
			var kind := "grunt"
			for r in row_rules:
				if elapsed >= r.from and int(lane.rows) % int(r.every) == int(r.phase):
					kind = r.kind
			for slot in ROW_SLOTS:
				_spawn_unit(lane, kind, slot.y + randf_range(0.0, 0.25), slot.x + randf_range(-0.15, 0.15))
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


## 이 판의 적 이동 속도 배수: 보통 판은 NORMAL_ENEMY_SPEED, 어려움 판은 도전 조건, 끝없는 판은 1 (v0.13.3)
func _enemy_speed_mult() -> float:
	if not hard and not endless:
		return float(Data.NORMAL_ENEMY_SPEED)
	return float(rules.get("speed", 1.0))


## 적 한 마리를 만든다. kind는 stages.gd의 UNITS에 있는 종류 이름.
func _spawn_unit(lane: Dictionary, kind: String, dist: float, side: float) -> void:
	if enemies.size() >= MAX_ENEMIES:
		return
	var unit: Dictionary = Data.UNITS[kind]
	var hp := maxi(1, int(ceil(_hp_level() * float(unit.hp_mult))))
	var e := {
		"lane": lane, "dist": dist, "seg": 1, "hp": hp, "max_hp": hp,
		"side": side, "phase": randf_range(0.0, TAU), "flash": 0.0, "slow": 0.0,
		"speed": float(unit.speed) * _enemy_speed_mult(), "boss": false, "dead": false,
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
	var node := _boss_model()
	add_child(node)
	_play_anim(node.get_node("model"), "Walking_A")
	var e := {
		"lane": lane, "dist": 0.0, "seg": 1, "hp": hp, "max_hp": hp,
		"side": 0.0, "phase": 0.0, "flash": 0.0, "slow": 0.0,
		"speed": BOSS_SPEED * _enemy_speed_mult(), "boss": true, "dead": false,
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
	label.position.y = 0.95   # 보스 모형 머리 위
	node.add_child(label)
	e["label"] = label
	enemies.append(e)
	_show_notice("보스 등장!", 2.5)
	snd_build.pitch_scale = 0.6
	_play(snd_build)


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
			var node: Node3D = e.node
			node.position = pos
			node.rotation.y = lane.yaws[seg]   # 가는 방향을 본다
			var want: Material = null
			if e.flash > 0.0:
				want = mat_white
			elif e.slow > 0.0 or frozen:
				want = mat_ice
			if e.get("look") != want:
				e["look"] = want
				_overlay(node, want)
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
		var roll := randf()
		var kind := "hourglass" if roll < 1.0 / 3.0 else ("torch" if roll < 2.0 / 3.0 else "magnet")
		_show_notice("보스 처치! %s 주우세요" % {"hourglass": "모래시계를", "torch": "횃불을", "magnet": "자석을"}[kind], 1.5)
		_drop_pickup(p, kind)
		if endless:
			_offer_perks()   # v0.10.0: 보스마다 카드 3장 중 하나
	_drop_coins(p, coin_count)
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
	var node: Node3D = e.node
	_overlay(node, mat_white)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(node, "position", to, DEATH_SECONDS)
	tw.tween_property(node, "scale", Vector3.ONE * 0.05, DEATH_SECONDS).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(node.queue_free)


func _hit_hall(dmg: int) -> void:
	hall_hp -= dmg
	shake = maxf(shake, 0.08 if dmg == 1 else 0.4)
	hall_flash = 1.0
	if hall_alarm_cd <= 0.0 and snd_alarm != null:
		hall_alarm_cd = HALL_ALARM_GAP
		snd_alarm.play()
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
	_drop_coins(pos, 1)


## 한자리에 코인 n개를 떨어뜨린다. v0.18.1: 넘치는 코인을 한 개씩이 아니라 한꺼번에 정리한다. 끝없는 판 후반에는 적 하나가
## 수백 개를 떨어뜨려서, 한 개마다 500개를 훑는 것이 게임 계산의 대부분이었다 (단비님: 폰이 겁나 뜨거움)
func _drop_coins(pos: Vector3, n: int) -> void:
	var count := mini(n, MAX_COINS_ON_GROUND)
	var over := coin_list.size() + count - MAX_COINS_ON_GROUND
	if over > 0:
		var cut := _compact_piles(over)
		if cut < over:   # 그래도 모자라면 4배 넓은 칸(약 10m)끼리, 날아가는 모습과 함께
			cut += _compact_piles(over - cut, COIN_MERGE_CELL * 4.0, true)
		coins_compacted += cut
		over -= cut
	var extra := n - count   # 개수로는 못 떨어뜨린 값
	if endless:
		extra = 0   # 끝없는 판은 넘친 값을 버린다 (_absorb_oldest_coins 설명)
	if over > 0:   # v0.25.4: 그래도 자리가 모자라면 바닥 코인을 지우는 대신 이번에 떨어뜨릴 개수를 줄여 값을 몰아 담는다 (공중에 뜬 코인이 많을 때)
		var fewer := mini(over, count - 1)
		count -= fewer
		if not endless:   # 끝없는 판은 예전처럼 넘친 값은 버린다 (안 그러면 후반 코인이 늘어 10분 목표보다 오래 버틴다)
			extra += fewer
		over -= fewer
	if over > 0:
		var back := _absorb_oldest_coins(over)
		coins_vanished += over   # 시험용: 결국 오래된 코인을 지운 수
		if not endless:
			extra += back
	for k in count:
		coin_serial += 1
		var value := 1 + extra / count + (1 if k < extra % count else 0)
		coin_list.append({
			"pos": Vector3(pos.x, 0.5, pos.z),
			"vel": Vector3(randf_range(-2.6, 2.6), randf_range(5.0, 7.5), randf_range(-2.6, 2.6)),
			"landed": false,
			"age": 0.0,
			"basis": Basis(Vector3.UP, coin_serial * 1.7),   # 코인마다 다른 각도에서 돌기 시작한다
			"jit": Vector3(cos(coin_serial * 2.4), 0.0, sin(coin_serial * 2.4)) * 0.13,   # 무더기 안에서 살짝 어긋나게 (난수를 쓰지 않는다)
			"tier": _coin_tier(value),
			"value": value,
		})


## v0.25.4 (단비님: 정신없을 때 코인이 먹으러 가는 찰나에 사라진다): 바닥 코인이 꽉 차면 예전엔 "가장 오래된" 코인을 지웠다.
## 왕이 아직 안 주운 외딴 코인이 바로 그것이라 눈앞에서 사라져 보였다. 이제 먼저 같은 칸(COIN_MERGE_CELL)에 여러 개 쌓인 무더기에서
## 오래된 것을 그 칸의 가장 새 코인에 합친다 (자리는 그대로라 사라져 보이지 않는다). 그래도 모자랄 때만 예전처럼 오래된 것부터.
func _compact_piles(over: int, cell: float = COIN_MERGE_CELL, fly: bool = false) -> int:
	var keeper := {}   # 칸 -> 그 칸의 가장 새 착지 코인 (coin_list는 오래된 것부터라 뒤에서부터 본다)
	var count := {}
	for i in range(coin_list.size() - 1, -1, -1):
		var c: Dictionary = coin_list[i]
		if not c.landed or c.get("pull", false):
			continue
		var key := floori(c.pos.x / cell) * 4096 + floori(c.pos.z / cell)
		count[key] = int(count.get(key, 0)) + 1
		if not keeper.has(key):
			keeper[key] = c
	var removed := 0
	var keep: Array = []
	for c in coin_list:
		if removed < over and c.landed and not c.get("pull", false):
			var key := floori(c.pos.x / cell) * 4096 + floori(c.pos.z / cell)
			var k: Dictionary = keeper[key]
			if k != c and int(count[key]) > 1:
				if fly:   # 넓은 칸으로 합칠 땐 옆 무더기로 날아가는 모습을 보여 준다
					_fly_merge(c.pos, k.pos)
				k.value += int(c.value)
				k.tier = _coin_tier(k.value)
				count[key] = int(count[key]) - 1
				removed += 1
				continue
		keep.append(c)
	coin_list = keep
	return removed


## 바닥 코인이 MAX_COINS_ON_GROUND개로 꽉 차면 가장 오래된 코인 over개를 없애되, 그 값은 가장 가까운 남은 코인에 더한다.
## 값이 단계 기준을 넘으면 그 코인이 큰 코인으로 바뀐다. 남은 코인이 없으면 값을 돌려준다(새로 떨어지는 코인에 나눠 담는다).
## 보통·어려움 판에서는 코인 값이 절대 안 사라진다.
## v0.18.0 (단비님 "시간 지나면 사라지는 게 맞죠?"): 전에는 8m 안에 "이미 떨어진" 코인이 없으면 값이 그냥 사라졌다.
## 적이 몰리면 500개가 전부 공중에 떠 있어서, 3-5 봇 판에서 코인 5만 개 중 3만 6천 개가 없어졌다. 이제 공중의 코인에도 더한다.
## 끝없는 판만 예전대로 사라진다: 후반에 수백만 개가 떨어져서, 다 남기면 코인이 30만 개 쌓이고 끝나지 않는다 (봇 2-2 확인)
func _absorb_oldest_coins(over: int) -> int:
	# v0.25.4: 왕에게 끌려오는 코인은 지우지 않는다 (먹으러 가는 찰나에 사라지던 것). 뒤로 보내 두고 앞에서부터 지운다
	var pulled: Array = coin_list.filter(func(c): return c.get("pull", false))
	if not pulled.is_empty():
		coin_list = coin_list.filter(func(c): return not c.get("pull", false)) + pulled
	over = mini(over, coin_list.size() - pulled.size())
	var groups := {}   # 없앨 코인을 COIN_MERGE_CELL 칸끼리 묶는다: 칸 -> [첫 코인 자리, 값 합, 떨어진 코인 자리들]
	for i in over:
		var old: Dictionary = coin_list[i]
		var key := floori(old.pos.x / COIN_MERGE_CELL) * 4096 + floori(old.pos.z / COIN_MERGE_CELL)
		if not groups.has(key):
			groups[key] = [old.pos, 0, []]
		groups[key][1] += int(old.value)
		if old.landed:
			groups[key][2].append(old.pos)
	coin_list = coin_list.slice(over)
	var homes: Array = coin_list.filter(func(c): return c.landed) if endless else coin_list
	var left := 0
	for key in groups:
		var g: Array = groups[key]
		var best: Variant = null
		var best_d := COIN_ABSORB_RANGE * COIN_ABSORB_RANGE if endless else INF
		for c in homes:
			var d: float = g[0].distance_squared_to(c.pos)
			if d < best_d:
				best_d = d
				best = c
		if best == null:
			left += int(g[1])
			continue
		if best_d < COIN_ABSORB_RANGE * COIN_ABSORB_RANGE:
			for at in g[2]:
				_fly_merge(at, best.pos)
		best.value += g[1]
		best.tier = _coin_tier(best.value)
	return left


## 코인 값 -> COIN_TIERS 번호 (값이 그 단계의 value 이상인 가장 큰 단계)
func _coin_tier(value: int) -> int:
	var t := 0
	while t + 1 < COIN_TIERS.size() and value >= int(COIN_TIERS[t + 1].value):
		t += 1
	return t


# ───────────── 보스 아이템 (모래시계·횃불) ─────────────
## 보스가 죽은 자리에 아이템을 떨군다. kind = "hourglass"(적 전체 정지) / "torch"(왕 주변 불 오라) / "magnet"(코인 전부 끌어오기)
func _drop_pickup(pos: Vector3, kind: String) -> void:
	var node := _pickup_node(kind)
	add_child(node)
	node.position = Vector3(clampf(pos.x, bounds_min.x, bounds_max.x), PICKUP_FLOAT, clampf(pos.z, bounds_min.z, bounds_max.z))
	node.scale = Vector3.ONE * 1.4
	pickups.append({"node": node, "age": 0.0, "kind": kind, "arrow": _make_pickup_arrow(node.get_meta("glow"))})


## 아이템 모형 + 바닥 빛 고리 (장면에 넣기 전). 판 시작 때 미리 그려 둘 때도 쓴다(_warm_up, v0.80)
func _pickup_node(kind: String) -> MeshInstance3D:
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
	elif kind == "magnet":
		var red := Color(0.90, 0.15, 0.15)
		var tip := Color(0.92, 0.92, 0.95)
		node.mesh = _compose([   # 자석: 빨간 말굽(아래 둥근 다리 + 두 기둥) + 흰 끝
			[_box(0.70, 0.20, 0.22), Vector3(0, 0.10, 0), red],
			[_box(0.20, 0.55, 0.22), Vector3(-0.25, 0.47, 0), red],
			[_box(0.20, 0.55, 0.22), Vector3(0.25, 0.47, 0), red],
			[_box(0.20, 0.18, 0.22), Vector3(-0.25, 0.83, 0), tip],
			[_box(0.20, 0.18, 0.22), Vector3(0.25, 0.83, 0), tip],
		])
		glow_color = Color(0.85, 0.45, 1.0, 0.7)
	else:
		node.mesh = _compose([   # 횃불: 나무 자루 + 천 감은 머리 + 불꽃
			[_cyl(0.06, 0.08, 0.80, 8), Vector3(0, 0.20, 0), Color(0.45, 0.30, 0.18)],
			[_cyl(0.13, 0.11, 0.18, 8), Vector3(0, 0.66, 0), Color(0.35, 0.28, 0.22)],
			[_ball(0.20, 8), Vector3(0, 0.86, 0), Color(1.0, 0.55, 0.10)],
			[_ball(0.12, 8), Vector3(0, 1.00, 0), Color(1.0, 0.90, 0.40)],
		])
		glow_color = Color(1.0, 0.55, 0.15, 0.7)
	node.set_meta("glow", glow_color)
	# 바닥 받침(v0.95): 아이템은 공중에 뜨고, 빛 고리와 빛기둥은 바닥에 남는다. 높이는 _update_pickups가 맞춘다
	var base := Node3D.new()
	base.name = "Base"
	node.add_child(base)
	var beam := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.18
	bm.bottom_radius = 0.30
	bm.height = PICKUP_FLOAT / 1.4
	bm.radial_segments = 10
	bm.cap_top = false
	bm.cap_bottom = false
	beam.mesh = bm
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam_mat.albedo_color = Color(glow_color, 0.28)
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = Vector3(0, bm.height * 0.5, 0)
	base.add_child(beam)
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
	glow.position = Vector3(0, 0.03, 0)
	glow.scale = Vector3(1, 0.08, 1)
	base.add_child(glow)
	base.position.y = (0.02 - PICKUP_FLOAT) / 1.4   # 장면 크기 1.4배로 넣으므로 나눈다
	return node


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
		node.position.y = PICKUP_FLOAT + 0.2 * sin(g.age * 4.0)
		var base := node.get_node_or_null("Base") as Node3D
		if base != null:   # 받침은 바닥에 붙어 있고 돌지 않게
			base.position.y = (0.02 - node.position.y) / node.scale.y
			base.rotation.y = -node.rotation.y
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
			elif g.kind == "magnet":
				magnet_left = MAGNET_SECONDS
				_spawn_flash(king.position + Vector3(0, 0.3, 0), 10.0, Color(0.85, 0.45, 1.0, 0.6), true)
				_show_notice("자석! 맵의 코인이 전부 끌려옵니다", 1.2)
			else:
				torch_left = TORCH_SECONDS
				torch_tick = 0.0
				_spawn_flash(king.position + Vector3(0, 0.3, 0), TORCH_RADIUS * 1.5, Color(1.0, 0.55, 0.15, 0.7), true)
				_show_notice("횃불! %d초 동안 왕 주변이 불탑니다" % int(TORCH_SECONDS), 1.2)
			snd_build.pitch_scale = 1.8
			_play(snd_build)
	if freeze_left > 0.0:
		freeze_left -= delta
	if magnet_left > 0.0:
		magnet_left -= delta
	torch_ring.visible = torch_left > 0.0
	if torch_left > 0.0:
		torch_left -= delta
		torch_ring.rotation.y += delta * 6.0
		torch_tick -= delta
		if torch_tick <= 0.0:
			torch_tick = TORCH_TICK
			var killed := _damage_area(king.position, TORCH_RADIUS, _hp_level(false), 999, 1)
			_spawn_flash(king.position + Vector3(0, 0.2, 0), TORCH_RADIUS, Color(1.0, 0.45, 0.08, 0.45), true)
			if killed > 0:
				_spawn_debris(king.position + Vector3(0, 0.5, 0), 3 + killed, mesh_debris)


# ───────────── 기사 (보석 강화) ─────────────
func _add_knights(count: int) -> void:
	for k in count:
		var node := _knight_model()
		add_child(node)
		_play_anim(node, "Idle")
		var slot: int = knights.size()
		node.position = _knight_slot(slot) + Vector3(0, 0.8, 0)
		knights.append({"node": node, "slot": slot, "cd": randf_range(0.0, KNIGHT_INTERVAL), "retarget": 0.0, "target": null})


## 기사가 쉴 때 설 자리 (v0.68): 왕이 보는 방향의 뒤쪽 삼각 대형 (KNIGHT_SLOTS)
func _knight_slot(slot: int) -> Vector3:
	var off: Vector2 = KNIGHT_SLOTS[slot % KNIGHT_SLOTS.size()] + Vector2(0, 0.8 * float(slot / KNIGHT_SLOTS.size()))
	var b := Basis(Vector3.UP, king.rotation.y)   # 왕의 앞 = +z (rotation.y = atan2(dir.x, dir.z))
	return king.position + b * Vector3(off.x, 0.0, -off.y)


## 기사는 왕 둘레의 제자리를 따라다니다가, 왕 가까이(KNIGHT_LEASH)에 적이 있으면 달려가서 친다.
func _update_knights(delta: float) -> void:
	var speed := king_speed * KNIGHT_SPEED_MULT
	for kn in knights:
		var node: Node3D = kn.node
		kn.retarget -= delta
		var has_target: bool = kn.target != null and not kn.target.dead
		if kn.retarget <= 0.0 or not has_target:
			kn.retarget = 0.3
			kn.target = _soldier_target(node.position, king.position, knight_leash)
			has_target = kn.target != null
		var goal: Vector3
		if has_target:
			goal = kn.target.pos
		else:
			goal = _knight_slot(int(kn.slot))
		goal.y = 0.8
		var dist := node.position.distance_to(goal)
		var stop := 0.9 if has_target else 0.05
		if dist > stop:
			var d := goal - node.position
			node.position = node.position.move_toward(goal, minf(speed * delta, dist - stop))
			node.rotation.y = atan2(d.x, d.z)
			if kn.cd < KNIGHT_INTERVAL - 0.5:   # 방금 휘두른 동작은 끝까지
				_play_anim(node, "Running_A")
		elif kn.cd < KNIGHT_INTERVAL - 0.5:
			_play_anim(node, "Idle")
		kn.cd -= delta
		if has_target and dist < KNIGHT_HIT_RANGE and kn.cd <= 0.0:
			kn.cd = KNIGHT_INTERVAL
			_play_anim(node, "1H_Melee_Attack_Chop", false, 1.6)
			var idx := _index_of(kn.target)
			if idx != -1:
				var p: Vector3 = kn.target.pos
				if _apply_damage(idx, _hp_level(false), node.position, 1):
					_spawn_debris(p, 4, mesh_debris)
				else:
					_spawn_debris(p, 2, mesh_spark)


# ───────────── 공격속도 칸 ─────────────
## 탑·병사 공격 간격을 나누는 값 (공격속도 칸을 살수록 커진다)
func _rate_mult() -> float:
	return (1.0 + RATE_STEP * rate_bonus) * (float(Data.POWERS.storm.rate) if king_power == "storm" and power_t > 0.0 else 1.0)   # v0.30.0 화살 폭풍


## 공격속도 칸 위치. stages.gd에 "rate"가 있으면 그 자리, 없으면 회관을 사이에 두고 전체+1 칸의 좌우 반대편.
func _rate_pos(s: Dictionary) -> Vector3:
	if s.has("rate"):
		return s.rate
	var pts: Array = s.lanes[0].pts
	var hall_pos: Vector3 = pts[pts.size() - 1]
	return Vector3(2.0 * hall_pos.x - s.star.x, 0.0, s.star.z)


## 왕 시작 자리 (v0.57): 스테이지마다 적던 "king" 대신 모든 판 회관 옆 같은 자리. 판마다 다르면 칸 위에서 시작하는 일이 생겼다.
func _king_start(s: Dictionary) -> Vector3:
	var pts: Array = s.lanes[0].pts
	return pts[pts.size() - 1] + KING_START_OFFSET


func _update_coins(delta: float) -> void:
	var target := king.position + Vector3(0, 0.8, 0)
	var drawn := 0    # 날아가거나 끌려오는 코인 (세워서 빙글 돈다)
	var piled := 0    # 바닥에 놓인 코인 (눕혀서 쌓는다)
	var big := 0      # 큰 코인 (합쳐진 것, 끌려올 때도 돌지 않는다)
	pile_heights.clear()
	coin_merge.clear()
	coin_merge_timer -= delta
	var check_merge := coin_merge_timer <= 0.0   # 합칠 코인 찾기는 COIN_MERGE_EVERY초마다 (매 프레임 하면 느리다)
	if check_merge:
		coin_merge_timer = COIN_MERGE_EVERY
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
		var tier: int = c.tier
		var pulled := false
		if age >= 0.25:
			var d := pos.distance_to(target)
			if d < COIN_PICKUP_RANGE:
				coin_list.remove_at(i)
				if tier > 0:
					gain_pop += int(c.value)
				_gain_coins(int(c.value), true)
				continue
			elif d < coin_pull_range or magnet_left > 0.0 or c.get("pull", false):
				# v0.94: 한 번 끌려오기 시작한 코인은 왕이 멀어져도 끝까지 따라온다 (준기님: 따라오다 땅에 떨어지는 게 이상).
				# 왕보다 빨라야 따라잡으므로 왕 속도의 1.6배 이상, 오래 끌릴수록 더 빨라진다
				c.landed = true
				c.pull = true
				pulled = true
				var pt: float = c.get("pull_t", 0.0) + delta
				c.pull_t = pt
				pos = pos.move_toward(target, maxf(COIN_PULL_SPEED, king_speed * 1.6) * (1.0 + pt) * delta)
				c.pos = pos
		if c.landed and not pulled:
			# 무더기: 바닥을 PILE_CELL 크기 칸으로 나눠, 같은 칸에 놓인 코인은 눕혀서 위로 쌓아 그린다.
			# 그리는 자리만 바꾼다. 줍는 판정은 여전히 c.pos로 하므로 규칙은 그대로다.
			var cx := floori(pos.x / PILE_CELL)
			var cz := floori(pos.z / PILE_CELL)
			var key := cx * 4096 + cz
			var size: float = COIN_TIERS[tier].size
			var h: float = pile_heights.get(key, 0.0)
			pile_heights[key] = h + COIN_THICK * size
			var jit: Vector3 = c.jit
			var at := Vector3((cx + 0.5) * PILE_CELL + jit.x, 0.025 + COIN_THICK * 0.5 * size + minf(h, COIN_THICK * PILE_MAX), (cz + 0.5) * PILE_CELL + jit.z)
			if tier == 0:
				pile_mm.set_instance_transform(piled, Transform3D(c.basis, at))
				piled += 1
			else:
				_draw_big_coin(big, c.basis, at, tier)
				big += 1
			if check_merge and age >= COIN_MERGE_AGE and tier < COIN_TIERS.size() - 1:
				var mk := (floori(pos.x / COIN_MERGE_CELL) * 4096 + floori(pos.z / COIN_MERGE_CELL)) * 4 + tier
				if not coin_merge.has(mk):
					coin_merge[mk] = []
				coin_merge[mk].append(c)
		elif tier == 0:
			coin_mm.set_instance_transform(drawn, Transform3D(c.basis, pos))
			drawn += 1
		else:
			_draw_big_coin(big, c.basis, pos, tier)
			big += 1
	pay_fx_cd -= delta
	for i in range(pay_fx.size() - 1, -1, -1):   # 칸에 내는 코인: 포물선으로 날아가 칸에 닿으면 사라진다
		var f: Dictionary = pay_fx[i]
		f.t += delta / PAY_FX_TIME
		if f.t >= 1.0 or drawn >= MAX_COINS_ON_GROUND:
			pay_fx.remove_at(i)
			continue
		var t: float = f.t
		var at: Vector3 = (f.from as Vector3).lerp(f.to, t) + Vector3(0, sin(PI * t) * PAY_FX_ARC, 0)
		coin_mm.set_instance_transform(drawn, Transform3D(Basis(Vector3.UP, f.spin).scaled(Vector3.ONE * PAY_FX_SIZE), at))
		drawn += 1
	for i in range(merge_fx.size() - 1, -1, -1):   # 합쳐지는 코인
		var f: Dictionary = merge_fx[i]
		f.t += delta / MERGE_FX_TIME
		if f.t >= 1.0 or drawn >= MAX_COINS_ON_GROUND:
			merge_fx.remove_at(i)
			continue
		var ft: float = f.t
		var fp: Vector3 = (f.from as Vector3).lerp(f.to, ft * ft) + Vector3(0, 0.3 + sin(PI * ft) * 1.1, 0)
		coin_mm.set_instance_transform(drawn, Transform3D(Basis.IDENTITY, fp))
		drawn += 1
	_update_gain_pop(delta)
	coin_mm.visible_instance_count = drawn
	pile_mm.visible_instance_count = piled
	big_coin_mm.visible_instance_count = big
	coin_mat.set_shader_parameter("spin", elapsed * 5.0)   # 모든 코인이 같은 속도로 돈다 (도는 계산은 셰이더가 한다)
	if check_merge:
		_merge_coins()


func _draw_big_coin(k: int, basis: Basis, at: Vector3, tier: int) -> void:
	big_coin_mm.set_instance_transform(k, Transform3D(basis.scaled(Vector3.ONE * float(COIN_TIERS[tier].size)), at))
	big_coin_mm.set_instance_color(k, COIN_TIERS[tier].color)


## 큰 코인 만들기 (v0.57): 바닥을 COIN_MERGE_CELL 크기 칸으로 나눠, 한 칸에 같은 단계 코인이 COIN_MERGE_COUNT개 이상
## 놓였으면 COIN_MERGE_COUNT개씩 한 단계 큰 코인 하나로 바꾼다. 값의 합은 같다 (1 x 10 = 10).
## 큰 코인은 합친 코인들의 가운데 무더기 칸에 놓인다.
func _merge_coins() -> void:
	var made: Array = []   # 새로 만들 큰 코인 [자리, 값]
	for mk in coin_merge:
		var idx: Array = coin_merge[mk]   # 이 칸의 코인들. 합친 코인에는 "gone"을 적었다가 한꺼번에 지운다
		var n := 0
		while idx.size() - n >= COIN_MERGE_COUNT:
			var sum := Vector3.ZERO
			var value := 0
			for k in COIN_MERGE_COUNT:
				sum += idx[n + k].pos
				value += int(idx[n + k].value)
				idx[n + k].gone = true
			n += COIN_MERGE_COUNT
			var p := sum / COIN_MERGE_COUNT
			var to := Vector3((floori(p.x / PILE_CELL) + 0.5) * PILE_CELL, 0.25, (floori(p.z / PILE_CELL) + 0.5) * PILE_CELL)
			for k in COIN_MERGE_COUNT:
				_fly_merge(idx[n - COIN_MERGE_COUNT + k].pos, to)
			made.append([to, value])
	if made.is_empty():
		return
	coin_list = coin_list.filter(func(c): return not c.has("gone"))
	if not coin_tip and not test_bot and not endless and current_stage > 0 and king.position.distance_to(made[0][0]) < 10.0 and notice_timer <= 0.0:
		coin_tip = true
		_show_notice("코인은 사라지지 않아요!\n10개가 파란 코인 하나로 합쳐져요", 4.0)
	for m in made:
		coin_serial += 1
		coin_list.append({
			"pos": m[0], "vel": Vector3.ZERO, "landed": true, "age": COIN_MERGE_AGE,
			"basis": Basis(Vector3.UP, coin_serial * 1.7),
			"jit": Vector3.ZERO, "tier": _coin_tier(m[1]), "value": m[1],
		})
		var t := _coin_tier(m[1])
		_spawn_flash(m[0] + Vector3(0, 0.3, 0), 0.9 * float(COIN_TIERS[t].size), COIN_TIERS[t].color, true)


## 합쳐지는 코인 한 개가 from에서 to로 포물선을 그리며 날아간다 (보기만, 값은 이미 합쳐졌다)
func _fly_merge(from: Vector3, to: Vector3) -> void:
	if merge_fx.size() < MERGE_FX_MAX:
		merge_fx.append({"from": from, "to": to, "t": 0.0})


## 큰 코인을 주웠을 때 왕 머리 위에 "+10"처럼 떠오르는 숫자. GAIN_POP_EVERY초 동안 주운 값을 모아서 띄운다
func _update_gain_pop(delta: float) -> void:
	gain_pop_cd -= delta
	if gain_pop <= 0 or gain_pop_cd > 0.0:
		return
	gain_pop_cd = GAIN_POP_EVERY
	var l := Label3D.new()
	l.text = "+%d" % gain_pop
	l.font = font
	l.font_size = 96 if gain_pop >= 100 else 76
	l.outline_size = 24
	l.pixel_size = 0.012
	l.modulate = COIN_TIERS[_coin_tier(gain_pop)].color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	add_child(l)
	l.position = king.position + Vector3(0, 3.0, 0)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", l.position.y + 1.6, 0.7)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.25).set_delay(0.45)
	tw.tween_callback(l.queue_free)
	gain_pop = 0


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


# ───────────── 적 길 안내 화살표 (v0.89) ─────────────
## 적이 나오는 곳에서 회관까지 길 위에 화살표를 깔고, 불빛이 길을 따라 LANE_ARROW_PASSES번 달려간 뒤 사라진다. 보기만
## v0.91: 새 길이 열리기 LANE_WARN_LEAD초 전부터 열린 뒤 LANE_WARN_AFTER초까지, 아이템 화살표처럼
## 화면 가장자리(화면 안이면 그 위)에서 길 입구를 가리킨다. 다른 길에 있어도 알 수 있게 (준기님)
func _update_lane_warn(lane: Dictionary) -> void:
	if lane.open_at <= 0.0:   # 처음부터 열린 길은 길 위 화살표로 충분하다
		return
	var on: bool = elapsed >= lane.open_at - LANE_WARN_LEAD and elapsed < lane.open_at + LANE_WARN_AFTER
	if on and lane.warn == null:
		lane.warn = _make_pickup_arrow(LANE_WARN_COLOR)
	if lane.warn == null:
		return
	var arrow: Polygon2D = lane.warn
	if not on:
		arrow.queue_free()
		lane.warn = null
		return
	var t: float = elapsed - (lane.open_at - LANE_WARN_LEAD)
	_place_pickup_arrow(arrow, lane.pts[0], t)
	arrow.scale = Vector2.ONE * (1.25 + 0.2 * sin(t * 10.0))   # 아이템 화살표보다 크게, 두근두근


func _show_lane_arrows(lane: Dictionary) -> void:
	var node := Node3D.new()
	add_child(node)
	var mat := _unshaded(LANE_ARROW_COLOR)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var marks: Array = []
	var pts: PackedVector3Array = lane.pts
	var walked := 0.0
	var next := LANE_ARROW_GAP * 0.5
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		var dir := (b - a) / maxf(seg, 0.001)
		while next <= walked + seg:
			var mi := MeshInstance3D.new()
			mi.mesh = _arrow_mark_mesh()
			mi.material_override = mat.duplicate()   # 화살표마다 투명도가 달라 재질을 따로 (Compatibility 렌더러는 노드 transparency를 안 먹는다)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.position = a + dir * (next - walked) + Vector3(0, 0.1, 0)
			mi.rotation.y = atan2(dir.x, dir.z)
			mi.visible = false
			node.add_child(mi)
			marks.append([mi, next])
			next += LANE_ARROW_GAP
		walked += seg
	lane_arrows.append({"node": node, "marks": marks, "len": walked, "t": 0.0})


## 납작한 갈매기(^) 모양 화살표 하나, 앞이 +z. 한 번만 만든다
var arrow_mark_mesh: ArrayMesh
func _arrow_mark_mesh() -> ArrayMesh:
	if arrow_mark_mesh:
		return arrow_mark_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var tip := Vector3(0, 0, 0.55)
	var notch := Vector3(0, 0, 0.05)
	var l_out := Vector3(-0.7, 0, -0.35)
	var l_in := Vector3(-0.7, 0, -0.75)
	var r_out := Vector3(0.7, 0, -0.35)
	var r_in := Vector3(0.7, 0, -0.75)
	for v in [tip, l_out, l_in, tip, l_in, notch, tip, notch, r_in, tip, r_in, r_out]:
		st.add_vertex(v)
	arrow_mark_mesh = st.commit()
	return arrow_mark_mesh


func _update_lane_arrows(delta: float) -> void:
	for k in range(lane_arrows.size() - 1, -1, -1):
		var fx: Dictionary = lane_arrows[k]
		fx.t += delta
		var span: float = fx.len + LANE_ARROW_TRAIL
		if fx.t * LANE_ARROW_SPEED >= span * LANE_ARROW_PASSES:
			(fx.node as Node3D).queue_free()
			lane_arrows.remove_at(k)
			continue
		var head := fmod(fx.t * LANE_ARROW_SPEED, span)
		for m in fx.marks:
			var behind: float = head - float(m[1])
			var glow := 0.0 if behind < 0.0 else clampf(1.0 - behind / LANE_ARROW_TRAIL, 0.0, 1.0)
			var mi := m[0] as MeshInstance3D
			mi.visible = glow > 0.0
			if glow > 0.0:
				(mi.material_override as StandardMaterial3D).albedo_color.a = glow


# ───────────── 칸 ─────────────
## kind: "build" = type 종류의 새 탑 / "upgrade" = tower를 강화 / "star" = 모든 탑 공격력 +1 / "rate" = 모든 탑 공격속도 +10%
func _make_plot(pos: Vector3, cost: int, kind: String, type: String, tower: Variant) -> void:
	# 칸 표시 (v0.48): 글자 대신 [무엇을 하는 칸인지 아이콘] [코인 아이콘] 남은 값. 말을 몰라도 읽히게
	var icon_key := "attack"   # "star" 칸 = 모든 탑 공격력 +1
	var tile_color := Color(1, 1, 1, 0.55)
	var text_color := Color(1.0, 0.88, 0.25)
	var label_y := 1.2
	if kind == "build":
		icon_key = "tower_" + type
	elif kind == "upgrade" or kind == "branch":
		icon_key = "upgrade"
		tile_color = Color(0.6, 0.85, 1.0, 0.5)
		text_color = Color(0.6, 0.9, 1.0)
		if kind == "upgrade":
			label_y = 4.6   # 탑 꼭대기 위. 갈래 칸은 빈 땅이라 다른 칸처럼 낮게
	elif kind == "rate":
		icon_key = "rate"
		tile_color = Color(0.5, 1.0, 0.6, 0.6)
		text_color = Color(0.55, 1.0, 0.6)
	elif kind == "rain":   # v0.14.0 화살비 칸, 파란 칸. 그림 + 칸 아래 이름 글자
		icon_key = "rain"
		tile_color = Color(0.45, 0.65, 1.0, 0.6)
		text_color = Color(0.6, 0.8, 1.0)
	elif kind == "dragon":   # v0.20.0 드래곤 칸, 주황 칸
		icon_key = "dragon"
		tile_color = Color(1.0, 0.45, 0.15, 0.6)
		text_color = Color(1.0, 0.72, 0.35)
	elif kind in ["fury", "storm", "charge"]:   # v0.30.0 새 파워 칸: 보라
		icon_key = str(Data.POWERS[kind].icon)
		tile_color = Color(0.75, 0.45, 1.0, 0.6)
		text_color = Color(0.85, 0.7, 1.0)
	elif kind == "gold":   # v0.29.0 금탑 칸: 탑 위에 금색
		icon_key = "crown"
		tile_color = Color(1.0, 0.82, 0.2, 0.6)
		text_color = Color(1.0, 0.86, 0.3)
		label_y = 4.6
	elif kind == "house":
		icon_key = "house"
		tile_color = Color(1.0, 0.80, 0.50, 0.6)
		text_color = Color(1.0, 0.82, 0.55)
	else:
		tile_color = Color(1.0, 0.6, 0.9, 0.6)
		text_color = Color(1.0, 0.65, 0.95)
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	# 칸 바닥 (v0.59): 풀보다 어두운 판 + 밝은 테두리. 전엔 풀보다 밝은 반투명 사각형이라 안개처럼 떠 보였다.
	# 테두리는 칸 종류 색을 밝게 한 것, 안쪽은 땅색을 어둡게 하고 종류 색을 조금 섞은 것
	var rim := Color(tile_color.r, tile_color.g, tile_color.b).lerp(Color(1.0, 0.96, 0.86), PLOT_RIM_WHITE)
	root.add_child(_plot_slab(PLOT_DRAW_SIZE, 0.06, rim, 0.04))
	var inner := (_theme().ground as Color).darkened(PLOT_INNER_DARK).lerp(Color(tile_color.r, tile_color.g, tile_color.b), PLOT_INNER_TINT)
	root.add_child(_plot_slab(PLOT_DRAW_SIZE - 2.0 * PLOT_RIM, 0.08, inner, 0.05))
	# v0.89 (준기님): 윗줄 = 무엇을 하는 칸인지 아이콘, 아랫줄 = 코인 아이콘 + 남은 값. 둘 다 가운데 맞춤.
	# 빈 땅 칸은 바닥 사각형 안에 눕혀 그린다(사각형과 정렬이 맞게). 강화 칸은 탑이 서 있어 탑 위에 띄운다(카메라를 본다).
	# 카메라는 돌지 않으므로(늘 -z를 본다) 화면 가로 = 월드 x, 화면 위쪽 = 월드 -z (눕힌 것) / +y (띄운 것)
	var flat := kind != "upgrade" and kind != "gold"
	var icon_at := Vector3(0, PLOT_FLAT_Y, -PLOT_FLAT_ICON_Z) if flat else Vector3(0, label_y + PLOT_ROW_GAP, 0)
	var row_at := Vector3(0, PLOT_FLAT_Y, PLOT_FLAT_ROW_Z) if flat else Vector3(0, label_y, 0)
	root.add_child(_plot_icon(icon_key, PLOT_FLAT_ICON if flat else PLOT_ICON_SIZE, icon_at, flat))
	root.add_child(_plot_icon("coin", (PLOT_FLAT_ICON if flat else PLOT_ICON_SIZE) * 0.6, row_at, flat))
	var label := Label3D.new()
	label.text = str(cost)
	label.font = font
	label.font_size = 72
	label.outline_size = 20
	label.pixel_size = PLOT_FLAT_TEXT if flat else 0.012
	label.modulate = text_color
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.position = row_at
	if flat:
		label.rotation.x = -PI * 0.5   # 바닥에 눕힌다 (글 위쪽이 화면 위 = -z)
		label.scale = Vector3(1, PLOT_FLAT_STRETCH, 1)
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
	root.add_child(label)
	_center_plot_row(root.get_child(3) as Sprite3D, label)
	if kind == "rain":
		_add_plot_name(root, "화살비", text_color)
	if kind == "dragon":
		_add_plot_name(root, "드래곤", text_color)
	plots.append({
		"pos": pos, "left": cost, "cost": cost, "node": root, "label": label,
		"stand": 0.0,   # 왕이 이 칸에 연속으로 서 있은 시간(초)
		"acc": 0.0,     # 아직 코인 1개가 못 된 소수점 누적분
		"armed": kind == "build",   # 강화·전체 칸은 칸 밖으로 나갔다 오거나, 그대로 PLOT_REARM_DELAY초 더 서 있어야 결제가 시작된다 (v0.13.6)
		"rearm": 0.0,   # armed가 아닌 칸 위에 서 있은 시간(초)
		"kind": kind, "type": type, "tower": tower,
	})


## 칸 아래쪽(화면에서 칸 밑)에 이름 글자: 갈래 칸·화살비 칸
func _add_plot_name(root: Node3D, text: String, color: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = font
	l.font_size = 56
	l.outline_size = 16
	l.pixel_size = 0.012
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(0, 0.3, PLOT_DRAW_SIZE * 0.5 + 0.6)   # 위쪽은 아이콘·값 줄
	root.add_child(l)


## 칸 아랫줄(코인 아이콘 + 값)을 글자 폭에 맞춰 가운데로 (v0.89). 윗줄 아이콘(x = 0)과 가운데가 맞는다
func _center_plot_row(coin_icon: Sprite3D, label: Label3D) -> void:
	if not label.has_meta("px"):
		label.set_meta("px", [label.pixel_size, coin_icon.pixel_size])
	var base: Array = label.get_meta("px")
	var text_w := font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.font_size).x
	var fit := 1.0
	if label.billboard == BaseMaterial3D.BILLBOARD_DISABLED:   # 눕힌 칸: 사각형 안쪽을 넘으면 줄 전체를 줄인다
		var full := float(base[1]) * ICON_PX + PLOT_ROW_SPACE + text_w * float(base[0])
		fit = minf(1.0, (PLOT_DRAW_SIZE - 2.0 * PLOT_RIM - 0.25) / full)
	label.pixel_size = float(base[0]) * fit
	coin_icon.pixel_size = float(base[1]) * fit
	var w := text_w * label.pixel_size
	var c := coin_icon.pixel_size * float(ICON_PX)
	var start := -(c + PLOT_ROW_SPACE + w) * 0.5
	coin_icon.position.x = start + c * 0.5
	label.position.x = start + c + PLOT_ROW_SPACE


## 칸 바닥 판 하나 (빛을 받지 않는 납작한 상자, 그림자 없음)
func _plot_slab(size: float, height: float, color: Color, y: float) -> MeshInstance3D:
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size, height, size)
	slab.mesh = bm
	slab.material_override = _unshaded(color)
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	slab.position.y = y
	return slab


## 칸 아이콘 하나 (art/icons). size = 월드에서 한 변 길이. flat = 바닥에 눕힘(v0.89), 아니면 늘 카메라를 본다
func _plot_icon(key: String, size: float, at: Vector3, flat: bool = false) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = _icon(key)
	sp.pixel_size = size / float(ICON_PX)
	if flat:
		sp.rotation.x = -PI * 0.5
		sp.scale = Vector3(1, PLOT_FLAT_STRETCH, 1)
		sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	else:
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.no_depth_test = true
		sp.render_priority = 1
	sp.position = at
	return sp


func _update_plots(delta: float) -> void:
	if close_builds:
		close_builds = false
		_close_build_plots()
	for t in branch_drop:   # 갈래를 고른 탑의 남은 갈래 칸
		for j in range(plots.size() - 1, -1, -1):
			if plots[j].kind == "branch" and is_same(plots[j].tower, t):
				plots[j].node.queue_free()
				plots.remove_at(j)
	branch_drop.clear()
	for i in range(plots.size() - 1, -1, -1):
		var p: Dictionary = plots[i]
		# v0.89 (준기님): 그려진 바닥 사각형 안에 서 있으면 결제 (전엔 가운데에서 1.5m 원)
		var on_plot: bool = absf(king.position.x - p.pos.x) < PLOT_DRAW_SIZE * 0.5 and absf(king.position.z - p.pos.z) < PLOT_DRAW_SIZE * 0.5
		if not on_plot:
			p.armed = true
			p.rearm = 0.0
			p.stand = 0.0
			p.acc = 0.0
			continue
		if not p.armed and PLOT_REARM_KINDS.has(p.kind):
			p.rearm += delta
			p.armed = p.rearm >= PLOT_REARM_DELAY
		if not p.armed or coins <= 0:
			continue
		# 오래 서 있을수록 초당 빠져나가는 코인 수가 늘어난다
		p.stand += delta
		if p.stand < PLOT_PAY_DELAY:
			continue
		p.acc += delta * PLOT_PAY_RATE * pay_mult * (float(Data.DRAGON.pay) if p.kind == "dragon" else 1.0) * (1.0 + PLOT_PAY_ACCEL * (p.stand - PLOT_PAY_DELAY))
		var whole := int(p.acc)
		p.acc -= float(whole)
		var n: int = mini(whole, mini(coins, int(p.left)))
		if n > 0:
			coins -= n
			p.left -= n
			p.label.text = str(p.left)
			_center_plot_row(p.node.get_child(3) as Sprite3D, p.label)
			if pay_fx_cd <= 0.0 and pay_fx.size() < PAY_FX_MAX:   # v0.79: 왕에게서 칸으로 코인이 튀어 들어간다 (보기만)
				pay_fx_cd = PAY_FX_GAP
				pay_fx.append({"from": king.position + Vector3(0, PAY_FX_FROM_Y, 0), "to": p.pos + Vector3(cos(pay_fx_n * 2.4), 0, sin(pay_fx_n * 2.4)) * PAY_FX_SPREAD + Vector3(0, 0.3, 0), "t": 0.0, "spin": pay_fx_n * 1.3})
				pay_fx_n += 1.0   # 칸 가운데는 아이콘이 가리니 칸 안 여기저기로 흩뿌린다
			if tick_snd_cd <= 0.0:
				tick_snd_cd = TICK_SOUND_GAP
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
			_play(snd_build)
			_show_notice("모든 탑 공격력 +%d" % tower_bonus, 1.5)
			_make_plot(p.pos, _bonus_next_cost(int(p.cost)), "star", "", null)
			continue
		if p.kind == "house":
			_build_house(p.pos)
			continue
		if p.kind == "gold":
			_make_gold(p.tower)
			continue
		if p.kind in ["fury", "storm", "charge"]:
			_start_power(p)
			continue
		if p.kind == "rain":
			rain_bought += 1
			_start_rain(p.pos)
			_make_plot(p.pos, int(p.cost) + roundi(Data.RAIN.cost_step * king_rain_mult), "rain", "", null)
			continue
		if p.kind == "dragon":
			dragon_bought += 1
			_start_dragon()
			_make_plot(p.pos, int(p.cost) + _dragon_price(Data.DRAGON.cost_step), "dragon", "", null)
			continue
		if p.kind == "rate":
			rate_bonus += 1
			_spawn_flash(p.pos + Vector3(0, 0.3, 0), 6.0, Color(0.5, 1.0, 0.6, 0.7), true)
			snd_build.pitch_scale = 1.7
			_play(snd_build)
			_show_notice("모든 탑 공격속도 +%d%%" % roundi(RATE_STEP * 100.0 * rate_bonus), 1.5)
			_make_plot(p.pos, _bonus_next_cost(int(p.cost)), "rate", "", null)
			continue
		var tower: Dictionary
		if p.kind == "build":
			tower = _build_tower(p.pos, p.type, p.cost)
			if rules.has("max_towers") and towers.size() >= int(rules.max_towers):
				close_builds = true   # 남은 건설 칸은 이 반복이 끝난 뒤 닫는다 (도는 중에 목록을 지우지 않게)
		else:   # "upgrade" 또는 "branch"
			tower = p.tower
			_upgrade_tower(tower)
		if p.kind == "branch":
			_apply_branch(tower, int(p.branch))
			branch_drop.append(tower)   # 같은 탑의 다른 갈래 칸은 이 반복이 끝난 뒤 없앤다 (도는 중에 지우면 번호가 밀려 범위를 벗어난다)
		if tower.level < TOWER_MAX_LEVEL:
			var next_cost: int = tower.base_cost * (2 if tower.level == 1 else 4)
			if tower.level == TOWER_MAX_LEVEL - 1 and tower.info.has("branches"):
				_make_branch_plots(tower, next_cost)
			else:
				_make_plot(tower.pos, next_cost, "upgrade", tower.type, tower)
		elif gold_open:
			_make_gold_plot(tower)
		_refresh_fences()


## 탑 수 제한 판 (v0.99): 여러 길이 합쳐진 구간 바로 옆 건설 칸을 반짝인다.
## 처음 하는 사람이 갈림길 한쪽에 다 짓고 합쳐진 길 칸이 닫혀 막히지 않게 (준기님 1-5 어려움)
func _hint_shared_plots() -> void:
	var shared := {}   # 길 조각(양 끝 좌표) -> 그 조각을 지나는 길 수
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in pts.size() - 1:
			var key := "%.1f,%.1f>%.1f,%.1f" % [pts[i].x, pts[i].z, pts[i + 1].x, pts[i + 1].z]
			shared[key] = int(shared.get(key, 0)) + 1
	var counts := {}
	var best := 1
	for p in plots:
		if p.kind != "build":
			continue
		var n := _nearest_lane_share(p.pos, shared)
		counts[p] = n
		best = maxi(best, n)
	if best < 2:
		return   # 길이 하나뿐이거나 합쳐지는 구간이 없다
	for p in counts:
		if counts[p] == best:
			var tw: Tween = (p.node as Node3D).create_tween().set_loops()
			tw.tween_property(p.node, "scale", Vector3.ONE * PLOT_HINT_SCALE, 0.45).set_trans(Tween.TRANS_SINE)
			tw.tween_property(p.node, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_SINE)


## pos에서 가장 가까운 길 조각을 몇 개의 길이 함께 지나는지
func _nearest_lane_share(pos: Vector3, shared: Dictionary) -> int:
	var at := Vector2(pos.x, pos.z)
	var best_d := INF
	var best_n := 0
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in pts.size() - 1:
			var a := Vector2(pts[i].x, pts[i].z)
			var b := Vector2(pts[i + 1].x, pts[i + 1].z)
			var d := Geometry2D.get_closest_point_to_segment(at, a, b).distance_to(at)
			if d < best_d - 0.01:
				best_d = d
				best_n = int(shared.get("%.1f,%.1f>%.1f,%.1f" % [a.x, a.y, b.x, b.y], 1))
	return best_n


## 강화 갈래 칸 두 개 (v0.76 시험): 탑 앞 양옆. 칸마다 갈래 아이콘 + 이름
func _make_branch_plots(tower: Dictionary, cost: int) -> void:
	var list: Array = tower.info.branches
	var spots := _branch_spots(tower)
	for k in list.size():
		_make_plot(spots[k], cost, "branch", tower.type, tower)
		var p: Dictionary = plots.back()
		p["branch"] = k
		(p.node.get_child(2) as Sprite3D).texture = _icon(str(list[k].icon))   # 첫 아이콘(무엇을 하는 칸)을 갈래 아이콘으로
		_add_plot_name(p.node, str(list[k].label), Color(0.6, 0.9, 1.0))


## 갈래 칸 두 자리: 탑 둘레(BRANCH_PLOT_RINGS)를 돌며 길·다른 칸·회관과 떨어진 자리를 찾는다.
## 카메라 쪽(+z)을 먼저 본다. 두 칸은 서로 BRANCH_PLOT_GAP 이상. 못 찾으면 탑 앞 양옆(고정 자리)
func _branch_spots(tower: Dictionary) -> Array:
	var c := Vector2(tower.pos.x, tower.pos.z)
	for canopy in [DECOR_CANOPY, 0.0]:   # v0.13.0: 나뭇잎까지 피해서 먼저 찾고, 없으면 예전 기준(줄기만)으로
		for ring in BRANCH_PLOT_RINGS:   # 가까운 둘레부터
			var ok: Array = []
			for step in 24:
				var a := PI * 0.5 + (1 if step % 2 == 0 else -1) * TAU / 24.0 * float((step + 1) / 2)   # +z에서 시작해 좌우로 번갈아 넓혀 간다
				var p := c + Vector2(cos(a), sin(a)) * float(ring)
				if _branch_spot_free(p, tower, canopy):
					ok.append(p)
			for i in ok.size():
				for j in range(i + 1, ok.size()):
					if ok[i].distance_to(ok[j]) >= BRANCH_PLOT_GAP:
						var l: Vector2 = ok[i] if ok[i].x < ok[j].x else ok[j]   # 왼쪽 칸 = 첫 갈래
						var r: Vector2 = ok[j] if ok[i].x < ok[j].x else ok[i]
						return [Vector3(l.x, 0, l.y), Vector3(r.x, 0, r.y)]
	if test_bot:
		print("BRANCH 자리 못 찾음: %s탑 (%.1f, %.1f)" % [str(tower.info.label), tower.pos.x, tower.pos.z])
	return [tower.pos + Vector3(-BRANCH_PLOT_OFFSET.x, 0, BRANCH_PLOT_OFFSET.z), tower.pos + BRANCH_PLOT_OFFSET]


func _branch_spot_free(p: Vector2, tower: Dictionary, canopy := 0.0) -> bool:
	var hp: Vector3 = lanes[0].pts[lanes[0].pts.size() - 1]   # 길 끝 = 회관
	if p.distance_to(Vector2(hp.x, hp.z)) < BRANCH_PLOT_HALL_CLEAR:
		return false
	for q in plots:
		if q.kind != "upgrade" or not is_same(q.tower, tower):
			if p.distance_to(Vector2(q.pos.x, q.pos.z)) < BRANCH_PLOT_GAP:
				return false
	for d in decor_spots:
		if p.distance_to(d[0]) < float(d[1]) + PLOT_SIZE * 0.6 + canopy:   # v0.13.0: canopy = 나뭇잎이 칸을 덮지 않게 여유
			return false
	for t in towers:
		if not is_same(t, tower) and p.distance_to(Vector2(t.pos.x, t.pos.z)) < BRANCH_PLOT_GAP:
			return false
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, Vector2(pts[i - 1].x, pts[i - 1].z), Vector2(pts[i].x, pts[i].z))
			if q.distance_to(p) < BRANCH_PLOT_LANE_CLEAR:
				return false
	return true


## 갈래를 고른 탑: 이 탑만의 성능 표(info)를 복사해 고친다. 다른 같은 종류 탑은 그대로
func _apply_branch(tower: Dictionary, k: int) -> void:
	var b: Dictionary = tower.info.branches[k]
	var info: Dictionary = tower.info.duplicate()
	for key in b.get("mult", {}):
		info[key] = float(info.get(key, 1.0)) * float(b.mult[key])
	for key in b.get("add", {}):
		info[key] = int(info.get(key, 0)) + int(b.add[key])
	tower.info = info
	tower["branch"] = str(b.label)
	if test_bot:
		print("BRANCH %s탑 -> %s (%.0f초)" % [str(info.label), str(b.label), elapsed])
	_show_notice("%s탑: %s" % [str(info.label), str(b.label)], 1.5)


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
	# base = Kenney 탑 모형(단계마다 층과 돌 색이 바뀐다). 건물(병영)이면 비어 있다
	var base := MeshInstance3D.new()
	var mode := str(info.get("mode", "shot"))
	if info.has("body"):
		# 망루: Kenney 조각을 쌓은 모형 (stages.gd TOWERS의 body·crown). 단계마다 층이 늘고 돌 색이 바뀐다
		base.mesh = _tower_mesh(type, 1)
		base.material_override = _tower_mat(type, 1)
	else:
		# 병영 등: KayKit 건물 하나 (stages.gd TOWERS의 building)
		root.add_child(_village_model(str(info.building), 2.6))
	root.add_child(base)
	if info.has("body"):
		_tower_rise(root, base, 0.0, TOWER_RISE_SECONDS, Vector3.ONE)
	else:
		root.scale = Vector3(1, 0.1, 1)
		create_tween().tween_property(root, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_spawn_flash(pos + Vector3(0, 0.3, 0), 3.0, Color(1.0, 0.9, 0.5, 0.6), true)
	snd_build.pitch_scale = 1.0
	_play(snd_build)
	var tower := {
		"type": type, "info": info, "pos": pos, "cd": 0.3,
		"node": root, "base": base, "level": 1, "base_cost": base_cost,
		"mode": mode, "first": str(info.get("first", "")),
	}
	towers.append(tower)
	if mode == "soldiers":
		_add_soldiers(tower, SOLDIERS_PER_LEVEL)
	return tower


## 탑이 땅 밑에서 솟아오르는 연출 (v0.41, 보기만 바꾼다. 탑은 짓자마자 쏜다).
## 모형(base)을 (새 높이 - from_h)만큼 땅 밑으로 내렸다가 끌어올린다: 지을 때는 from_h = 0이라 탑 전체가,
## 강화할 때는 예전 높이를 넘는 새 층만큼 올라온다. 올라오는 동안 밑동에 흙먼지가 일고, 다 올라오면 쿵 하고 눌렸다 편다.
## 난수를 쓰지 않는다 (--seed 판이 안 바뀌게). 연출 도중에 또 강화하면 앞 연출을 끊고 새로 한다
func _tower_rise(root: Node3D, base: MeshInstance3D, from_h: float, seconds: float, size: Vector3) -> void:
	var rise := (base.mesh as Mesh).get_aabb().end.y - from_h
	if root.has_meta("anim"):
		var old: Tween = root.get_meta("anim")
		if old != null and old.is_valid():
			old.kill()
			rise -= base.position.y   # 앞 연출이 아직 덜 올라왔으면 묻힌 만큼 더 아래에서 시작한다 (한 번에 튀어 오르지 않게, v0.47)
	root.scale = size
	base.position.y = -rise
	var pos := root.position
	var tw := create_tween()
	root.set_meta("anim", tw)
	tw.tween_property(base, "position:y", 0.0, seconds).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for k in 3:   # 올라오는 동안 흙먼지를 세 번
		tw.parallel().tween_callback(_tower_dust.bind(pos, 1.0 + 0.15 * k)).set_delay(seconds * k / 3.0)
	tw.tween_callback(_spawn_flash.bind(pos + Vector3(0, 0.3, 0), 3.0, Color(1.0, 0.9, 0.5, 0.6), true))
	tw.tween_property(root, "scale", size * Vector3(1.1, 0.88, 1.1), 0.07)
	tw.tween_property(root, "scale", size, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 탑 밑동을 둘러싸고 흙먼지 6덩이 (섬광 묶음으로 그린다)
func _tower_dust(pos: Vector3, radius: float) -> void:
	for i in 6:
		var a := TAU * (i + 0.5 * radius) / 6.0
		_spawn_flash(pos + Vector3(cos(a) * radius, 0.35, sin(a) * radius), 0.9, TOWER_DUST, false)


## 단계가 오를 때 탑이 커지는 배수 (v0.63부터 Kenney 탑도 층이 늘지 않으므로 넓이로 단계를 보인다)
func _tower_grow(t: Dictionary) -> float:
	return 1.0 + (TOWER_LEVEL_WIDEN if t.info.has("body") else 0.2) * (t.level - 1)


## 탄·번개가 나가는 높이 (탑 꼭대기 조금 아래)
func _tower_top(t: Dictionary) -> float:
	if t.info.has("body"):
		return (t.base.mesh as Mesh).get_aabb().end.y * _tower_grow(t) * 0.9
	return 2.9 * _tower_grow(t)


func _upgrade_tower(tower: Dictionary) -> void:
	tower.level += 1
	var s: float = _tower_grow(tower)
	var node: Node3D = tower.node
	var base: MeshInstance3D = tower.base
	if tower.info.has("body"):
		# Kenney 탑은 넓어지고 무기가 커지고 돌 색이 바뀐다 (나무빛 -> 돌 -> 금빛). 높이의 절반쯤 땅 밑에서 다시 밀려 올라온다
		var old_h := (base.mesh as Mesh).get_aabb().end.y * TOWER_LIFT_PART
		base.mesh = _tower_mesh(tower.type, tower.level)
		base.material_override = _tower_mat(tower.type, tower.level)
		_tower_rise(node, base, old_h, TOWER_LIFT_SECONDS, Vector3(s, s, s))
	else:
		node.scale = Vector3(s, s * 0.6, s)
		create_tween().tween_property(node, "scale", Vector3(s, s, s), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_flash(tower.pos + Vector3(0, 0.3, 0), 3.6, Color(0.6, 0.9, 1.0, 0.7), true)
	snd_build.pitch_scale = 1.0 + 0.25 * (tower.level - 1)
	_play(snd_build)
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
	var style: Dictionary = FENCE_STYLES[tier - 1]
	var seg := MeshInstance3D.new()
	seg.mesh = _fence_mesh(style, a.distance_to(b))
	seg.look_at_from_position((a + b) * 0.5, b, Vector3.UP)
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
	var style: Dictionary = FENCE_STYLES[tier - 1]
	if hall_posts != null:
		hall_posts.queue_free()   # 판 내내 서 있던 말뚝은 이어진 울타리로 바뀐다 (v0.61)
		hall_posts = null
	var corners := HALL_FENCE_CORNERS
	for k in corners.size():
		if k > 0:
			hall_fence.add_child(_fence_segment(corners[k - 1], corners[k], tier))
		var post := MeshInstance3D.new()   # 모서리 기둥
		post.mesh = _box(float(style.thick) + 0.35, float(style.height) + 0.35, float(style.thick) + 0.35)
		post.material_override = _mat((style.post as Color).darkened(0.12))
		post.position = corners[k] + Vector3(0, (float(style.height) + 0.35) * 0.5, 0)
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
		var reach: float = float(info.reach) * (1.0 + _perk_sum("reach", t.type))   # v0.10.0 끝없음 카드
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
		t.cd = maxf(0.25, float(info.interval) - float(info.interval_step) * (t.level - 1)) / _rate_mult() / (1.0 + _perk_sum("rate", t.type))
		var e: Dictionary = enemies[idx]
		var from: Vector3 = t.pos + Vector3(0, _tower_top(t), 0)
		var fly: float = info.fly
		# 탄이 날아가는 동안 적이 걸어갈 만큼 앞을 겨눈다
		var lead: float = minf(e.dist + e.speed * fly, e.lane.total)
		var to := _lane_pos(e.lane, lead, e.side)
		var dmg: int = roundi((int(info.damage) * int(t.level) + tower_bonus) * _tower_dmg_mult(t.type) * (GOLD_TOWER_MULT if t.get("gold", false) else 1.0))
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
	t.cd = maxf(0.25, float(info.interval) - float(info.interval_step) * (t.level - 1)) / _rate_mult() / (1.0 + _perk_sum("rate", t.type))
	var n := mini(cands.size(), int(info.chain) + int(t.level) - 1)
	var dmg: int = roundi((int(info.damage) * int(t.level) + tower_bonus) * _tower_dmg_mult(t.type) * (GOLD_TOWER_MULT if t.get("gold", false) else 1.0))
	var from: Vector3 = t.pos + Vector3(0, _tower_top(t), 0)
	var killed := 0
	for k in n:
		var p: Vector3 = cands[k][1] + Vector3(0, 0.4, 0)
		_spawn_bolt(from, p)
		killed += _damage_area(cands[k][1], 0.45, dmg, 1, int(info.boss_mult))
		from = p   # 다음 적으로 이어진다
	if killed > 0:
		_spawn_debris(cands[0][1], 4 + killed * 2, mesh_debris)
	snd_shoot.pitch_scale = randf_range(1.6, 2.0)
	_play(snd_shoot)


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
	_play(snd_shoot)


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
	var blast: float = float(info.blast) * (1.0 + _perk_sum("blast", type))   # v0.10.0 끝없음 카드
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
		_play(snd_boom)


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
	for si in range(soldiers.size() - 1, -1, -1):
		var s: Dictionary = soldiers[si]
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
			goal = tower.pos + Vector3(cos(s.angle), 0.0, sin(s.angle)) * float(tower.get("ring", 2.4))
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


## 작은 조각들이 한 번에 튀었다가 떨어진다 (mesh_debris = 먼지색 파편, mesh_spark = 노란 불꽃)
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




# ───────────── 집 (회관 둘레, v0.26) ─────────────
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


## v0.12.0 증원 칸 자리: 회관 둘레 후보 중 길·다른 칸(탑·전체+1·공속·집)·왕 시작 자리·회관과 안 겹치고 왕이 갈 수 있는 첫 자리.
## 스테이지에 "rain"(Vector3)가 있으면 그 자리
func _rain_pos(s: Dictionary) -> Vector3:
	if s.has("rain"):
		return s.rain
	return _side_spot(s, [])


## 드래곤 칸 자리 (v0.20.0): 화살비 칸을 정한 다음 남는 자리. 스테이지에 "dragon"(Vector3)이 있으면 그 자리
func _dragon_pos(s: Dictionary) -> Vector3:
	if s.has("dragon"):
		return s.dragon
	var r := _rain_pos(s)
	return _side_spot(s, [Vector2(r.x, r.z)])


## 회관 둘레 후보 중 길·다른 칸·왕 시작 자리·회관과 안 겹치는 첫 자리. extra = 더 피할 자리(Vector2)
func _side_spot(s: Dictionary, extra: Array) -> Vector3:
	var pts0: Array = s.lanes[0].pts
	var hall: Vector3 = pts0[pts0.size() - 1]
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for lane in s.lanes:
		for q in lane.pts:
			lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.z))
			hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.z))
	var taken: Array = extra.duplicate()
	for def in s.plots:
		lo.x = minf(lo.x, float(def[0]))
		hi.x = maxf(hi.x, float(def[0]))
		taken.append(Vector2(def[0], def[1]))
	taken.append(Vector2(s.star.x, s.star.z))
	var rp := _rate_pos(s)
	taken.append(Vector2(rp.x, rp.z))
	for h in _house_spots(s):
		taken.append(Vector2(h.x, h.z))
	var ks := _king_start(s)
	var cands := [Vector2(0, -8), Vector2(-10, 6), Vector2(10, 6), Vector2(-11, 1), Vector2(11, 1), Vector2(-11, -5), Vector2(11, -5),
			Vector2(-6, -7), Vector2(6, -7), Vector2(-15, -1), Vector2(15, -1), Vector2(-15, 4), Vector2(15, 4), Vector2(-14, -9), Vector2(14, -9),
			Vector2(-5, -12), Vector2(5, -12), Vector2(-18, 2), Vector2(18, 2)]
	for c in cands:
		var p: Vector2 = Vector2(hall.x, hall.z) + c
		if p.x < lo.x - 4.0 or p.x > hi.x + 4.0 or p.y < lo.y or p.y > hi.y + 5.0:
			continue   # 왕이 못 가는 곳 (_build_lanes의 bounds 안쪽으로 넉넉히)
		if p.distance_to(Vector2(hall.x, hall.z + 2.5)) < 6.0 or p.distance_to(Vector2(hall.x, hall.z + HALL_BAR_BACK)) < 4.5:
			continue   # 회관·바닥 체력바 자리
		if p.distance_to(Vector2(ks.x, ks.z)) < KING_START_CLEAR + 1.0:
			continue
		var ok := true
		for lane in s.lanes:
			var lp: Array = lane.pts
			for i in range(1, lp.size()):
				var q := Geometry2D.get_closest_point_to_segment(p, Vector2(lp[i - 1].x, lp[i - 1].z), Vector2(lp[i].x, lp[i].z))
				if q.distance_to(p) < 3.2:
					ok = false
		for t in taken:
			if p.distance_to(t) < 5.0:
				ok = false
		if ok:
			return Vector3(p.x, 0, p.y)
	return Vector3.INF   # 못 찾음 (배치 검사가 알린다)


## 전체+1·공속 칸을 산 뒤 다음 값 (v0.12.0, game_base.gd BONUS_COST_*)
func _bonus_next_cost(cost: int) -> int:
	return roundi(cost * BONUS_COST_MULT) + BONUS_COST_ADD


## v0.14.0 화살비: 칸이나 회관에서 RAIN.reach 안의 모든 적이 RAIN.waves번 맞는다. center = 산 칸의 자리
func _start_rain(center: Vector3) -> void:
	rains.append({"center": center, "wave": 0, "t": 0.0})
	_show_notice("화살비!", 1.2)


func _in_rain(at: Vector3, center: Vector3) -> bool:
	var r2: float = float(Data.RAIN.reach) * float(Data.RAIN.reach)
	var pts: PackedVector3Array = lanes[0].pts
	return at.distance_squared_to(center) < r2 or at.distance_squared_to(pts[pts.size() - 1]) < r2


func _update_rain(delta: float) -> void:
	for i in range(rains.size() - 1, -1, -1):
		var r: Dictionary = rains[i]
		var t0: float = r.t
		r.t = t0 + delta
		# 쏘기: wave번째는 wave x gap초에 하늘에서 출발해 RAIN_FALL초 뒤에 맞는다
		var gap := float(Data.RAIN.gap)
		for k in int(Data.RAIN.waves):
			var go := k * gap
			if t0 <= go and float(r.t) > go:
				_launch_rain_wave(r.center)
			if t0 <= go + RAIN_FALL and float(r.t) > go + RAIN_FALL:
				_land_rain_wave(r.center)
		if float(r.t) > int(Data.RAIN.waves) * gap + RAIN_FALL:
			rains.remove_at(i)
	# 떨어지는 화살 그리기
	var drawn := 0
	var dir := -RAIN_FROM.normalized()
	var basis := Basis.looking_at(dir, Vector3.RIGHT).scaled(Vector3.ONE * RAIN_ARROW)
	for i in range(rain_falls.size() - 1, -1, -1):
		var f: Dictionary = rain_falls[i]
		f.t += delta
		if float(f.t) > RAIN_FALL + RAIN_STICK:
			rain_falls.remove_at(i)
			continue
		if float(f.t) < 0.0 or drawn >= RAIN_SLOTS:
			continue
		var at: Vector3 = f.to + RAIN_FROM * maxf(0.0, 1.0 - float(f.t) / RAIN_FALL)
		rain_mm.set_instance_transform(drawn, Transform3D(basis, at))
		drawn += 1
	rain_mm.visible_instance_count = drawn


## 화살 한 묶음을 하늘에 띄운다 (보기만). 절반은 맞을 적 머리 위, 나머지는 칸 둘레 땅
func _launch_rain_wave(center: Vector3) -> void:
	var marks: Array = []
	for e in enemies:
		if _in_rain(e.pos, center):
			marks.append(e.pos)
	for k in roundi(float(Data.RAIN.arrows) * (1.0 + _upgrade_value("rain_power") / 100.0)):   # v0.23.0 "화살비 화살 수" 강화
		var to: Vector3
		if k % 2 == 0 and not marks.is_empty():
			to = marks[rain_rng.randi() % marks.size()] + Vector3(rain_rng.randf_range(-0.4, 0.4), 0.5, rain_rng.randf_range(-0.4, 0.4))
		else:
			var a := rain_rng.randf() * TAU
			var d := sqrt(rain_rng.randf()) * float(Data.RAIN.reach) * 0.8
			to = center + Vector3(cos(a) * d, 0.4, sin(a) * d)
		rain_falls.append({"to": to, "t": -rain_rng.randf() * 0.12})
	snd_shoot.pitch_scale = 0.75 + 0.08 * rain_rng.randf()
	_play(snd_shoot)


func _land_rain_wave(center: Vector3) -> void:
	var hits := 0
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		if not _in_rain(e.pos, center):
			continue
		hits += 1
		if hits % 4 == 0:
			_spawn_flash(e.pos + Vector3(0, 0.4, 0), 1.4, Color(1.0, 0.95, 0.7, 0.7), false)
		_apply_damage(i, maxi(1, ceili(float(e.max_hp) * float(Data.RAIN.boss_share if e.boss else Data.RAIN.share))), e.pos + Vector3(0.3, 0, 0.3), 1)
	shake = maxf(shake, 0.12)


## v0.20.0 드래곤: 맵 위쪽 끝에서 아래쪽 끝으로 날며 불을 뿜는다. 왕 바로 옆을 지나게 왕의 x를 따라간다
func _start_dragon() -> void:
	if dragon_flames.is_empty():
		_lay_dragon_flames()
	var node := _dragon_node()
	add_child(node)
	var z0 := bounds_min.z - 14.0
	node.position = Vector3(_dragon_x(), DRAGON_HEIGHT, z0)
	dragons.append({"node": node, "x": _dragon_x(), "z": z0, "t": 0.0, "left": float(Data.DRAGON.burn), "tick": 0.0, "hit": {}})
	_show_notice("드래곤!", 1.5)
	snd_boom.pitch_scale = 0.5
	_play(snd_boom)


func _dragon_x() -> float:
	var mid := (bounds_min.x + bounds_max.x) * 0.5
	return king.position.x + (DRAGON_SIDE if king.position.x < mid else -DRAGON_SIDE)


## 길을 따라 불꽃이 설 자리를 한 번만 정한다
func _lay_dragon_flames() -> void:
	var seen := {}   # 길이 합쳐진 구간에 두 번 세우지 않는다
	for lane in lanes:
		var pts: PackedVector3Array = lane.pts
		for i in range(1, pts.size()):
			var n := maxi(1, int(pts[i - 1].distance_to(pts[i]) / FLAME_GAP))
			for k in n:
				var at := pts[i - 1].lerp(pts[i], float(k) / n)
				var cell := Vector2i(roundi(at.x), roundi(at.z))
				if seen.has(cell):
					continue
				seen[cell] = true
				at += Vector3(rain_rng.randf_range(-1.0, 1.0), 0.0, rain_rng.randf_range(-1.0, 1.0))
				dragon_flames.append([at, rain_rng.randf_range(0.8, 1.5), rain_rng.randf() * TAU])


func _update_dragon(delta: float) -> void:
	_update_power(delta)
	if king_power == "gold" and not gold_open and coins >= _dragon_price(Data.DRAGON.open):   # v0.29.0 금탑 칸도 같은 때 열린다
		gold_open = true
		var n := 0
		for t in towers:
			if _make_gold_plot(t):
				n += 1
		if n > 0:
			_show_notice("금탑 칸이 열렸어요\n3단계 탑을 금탑으로 (공격력 x1.5)", 2.5)
	if king_power == "dragon" and not dragon_open and coins >= _dragon_price(Data.DRAGON.open):
		dragon_open = true
		var at := _dragon_pos(stage)
		if at != Vector3.INF:
			dragon_at = at
			dragon_open_t = elapsed
			_make_plot(at, _dragon_price(Data.DRAGON.cost), "dragon", "", null)
			_spawn_flash(at + Vector3(0, 0.3, 0), 5.0, Color(1.0, 0.55, 0.2, 0.7), true)
			_show_notice("드래곤 칸이 열렸어요\n코인을 내면 맵 전체에 불을 뿜어요", 2.5)
	_update_dragon_arrow()
	if dragons.is_empty():
		return
	var end_z := bounds_max.z + 16.0
	var flames := 0
	var puffs := 0
	for i in range(dragons.size() - 1, -1, -1):
		var d: Dictionary = dragons[i]
		d.t += delta
		var flying: bool = d.node != null
		if flying:
			d.z += delta * (DRAGON_SLOW if absf(float(d.z) - king.position.z) < DRAGON_NEAR else DRAGON_FAST)
			d.x = lerpf(d.x, _dragon_x(), clampf(delta * 2.5, 0.0, 1.0))
			_pose_dragon(d)
			puffs = _draw_breath(d, puffs)
			shake = maxf(shake, 0.06)
		else:
			d.left -= delta
		var front: float = float(d.z) + DRAGON_REACH
		_dragon_hit(d, front, delta)
		# 길 위의 불꽃: 드래곤이 지나간 곳만, 꺼질 때는 작아진다
		var fade := clampf(float(d.left) / 0.8, 0.0, 1.0)
		for f in dragon_flames:
			var at: Vector3 = f[0]
			if at.z > front or flames >= FLAME_SLOTS:
				continue
			var size: float = float(f[1]) * fade * clampf((front - at.z) / 2.5, 0.2, 1.0)
			var lick := 1.0 + 0.28 * sin(elapsed * 13.0 + float(f[2]))
			flame_mm.set_instance_transform(flames, Transform3D(Basis(Vector3.UP, float(f[2]) + elapsed * 2.0).scaled(Vector3(size, size * lick, size)), at))
			flames += 1
		if flying and float(d.z) > end_z:
			(d.node as Node3D).queue_free()
			d.node = null
		elif not flying and float(d.left) <= 0.0:
			dragons.remove_at(i)
	if dragons.is_empty():
		flames = 0   # 마지막 불이 꺼진 프레임: 다음부터는 여기까지 안 오므로 지금 지운다
	flame_mm.visible_instance_count = flames
	breath_mm.visible_instance_count = puffs


## 드래곤 칸이 화면 밖이면 주황 화살표로 가리킨다: 열린 뒤 DRAGON_HINT초, 그리고 값을 낼 코인이 모였을 때. 한 번 사면 자리를 아니까 끝
func _update_dragon_arrow() -> void:
	if dragon_at == Vector3.INF or hud_layer == null:
		return
	var want: bool = dragon_bought == 0 and (elapsed - dragon_open_t < DRAGON_HINT or coins >= _dragon_price(Data.DRAGON.cost)) and not _on_screen(dragon_at)
	if not want:
		if dragon_arrow != null:
			dragon_arrow.queue_free()
			dragon_arrow = null
		return
	if dragon_arrow == null:
		dragon_arrow = _make_pickup_arrow(Color(1.0, 0.55, 0.15))
	_place_pickup_arrow(dragon_arrow, dragon_at, elapsed)


## 불에 맞는 적: 앞머리(front)가 지나가는 순간 한 번 크게, 그 뒤 불이 남은 동안 tick초마다 조금씩
func _dragon_hit(d: Dictionary, front: float, delta: float) -> void:
	d.tick += delta
	var burn: bool = d.tick >= float(Data.DRAGON.tick)
	if burn:
		d.tick -= float(Data.DRAGON.tick)
	var from: float = d.get("front", -1e9)   # 지난 프레임의 앞머리
	d.front = front
	for i in range(enemies.size() - 1, -1, -1):
		var e: Dictionary = enemies[i]
		var z: float = e.pos.z
		if z > front:
			continue
		var share := 0.0
		if z > from - 1.0 and d.node != null and not (e.boss and d.hit.has(e.node)):   # 적도 조금씩 움직이니 1m 겹쳐 본다
			share = float(Data.DRAGON.boss_share if e.boss else Data.DRAGON.share)
			if e.boss:
				d.hit[e.node] = true   # 보스는 안 죽으니 한 번만 맞게 적어 둔다
		elif burn:
			share = float(Data.DRAGON.burn_boss if e.boss else Data.DRAGON.burn_share)
		if share > 0.0:
			_apply_damage(i, maxi(1, ceili(float(e.max_hp) * share)), e.pos + Vector3(0, 0, -0.5), 1)


## 나는 모습: 날갯짓 + 조금 위아래로
func _pose_dragon(d: Dictionary) -> void:
	var node := d.node as Node3D
	var beat := sin(float(d.t) * 9.0)
	node.position = Vector3(d.x, DRAGON_HEIGHT + 0.35 * beat, d.z)
	(node.get_child(1) as Node3D).rotation.z = 0.15 + 0.5 * beat
	(node.get_child(2) as Node3D).rotation.z = -0.15 - 0.5 * beat


## 입에서 땅까지 이어지는 불덩이. 입 쪽은 작고 노랗고, 땅 쪽은 크고 주황이다
func _draw_breath(d: Dictionary, n: int) -> int:
	var mouth := Vector3(d.x, DRAGON_HEIGHT - 0.2, float(d.z) + 3.9 * DRAGON_SCALE)
	for k in BREATH_PUFFS:
		if n >= breath_mm.instance_count:
			return n
		var u := fmod(float(d.t) * 2.2 + float(k) / BREATH_PUFFS, 1.0)
		var a := k * 2.4
		var spread := u * u * 2.6
		var at := mouth.lerp(Vector3(d.x, 0.4, float(d.z) + DRAGON_REACH + 3.0), u) + Vector3(cos(a) * spread, sin(a) * spread * 0.25, sin(a) * spread * 0.5)
		breath_mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * lerpf(0.22, 0.75, u)), at))
		breath_mm.set_instance_color(n, Color(1.0, lerpf(0.92, 0.36, u), lerpf(0.45, 0.06, u)))
		n += 1
	return n


## 집 한 채를 세운다. 다음 집 자리가 남았으면 그 칸을 연다.
func _build_house(pos: Vector3) -> void:
	houses_built += 1
	var node := _village_model(HOUSE_MODELS[(houses_built - 1) % HOUSE_MODELS.size()], 2.0)
	add_child(node)
	node.position = pos
	node.scale = Vector3(1, 0.1, 1)
	create_tween().tween_property(node, "scale", Vector3.ONE * 1.3, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_spawn_flash(pos + Vector3(0, 0.3, 0), 4.0, Color(1.0, 0.85, 0.5, 0.7), true)
	snd_build.pitch_scale = 1.2
	_play(snd_build)
	_show_notice("집 %d채! 판이 끝나면 보석 +%d%%" % [houses_built, roundi(HOUSE_GEM_BONUS * 100.0 * houses_built)], 1.5)
	if houses_built < house_spots.size():
		_make_plot(house_spots[houses_built], HOUSE_COSTS[houses_built], "house", "", null)


# ───────────── 회관 위험 알림 (v0.95) ─────────────
## 회관이 맞으면 화면 가장자리가 빨갛게 번쩍이고 경보음이 울린다(_hit_hall).
## 회관 가까이 온 적이 화면 밖에 있으면, 길마다 맨 앞 적을 빨간 화살표로 가리킨다 (준기님: 반대 길 적을 놓쳤다)
func _update_hall_alert(delta: float) -> void:
	hall_alarm_cd -= delta
	hall_flash = maxf(0.0, hall_flash - delta * 1.6)
	if hall_vignette != null:
		hall_vignette.visible = hall_flash > 0.0
		if hall_flash > 0.0:
			(hall_vignette.material as ShaderMaterial).set_shader_parameter("a", hall_flash)
	if hud_layer == null:
		return
	var front: Dictionary = {}   # 길 -> [회관까지 남은 시간(초), 자리]
	var hall: Vector3 = lanes[0].pts[lanes[0].pts.size() - 1]
	var limit := maxf(HALL_DANGER_TIME, king.position.distance_to(hall) / king_speed + HALL_DANGER_LEAD)
	for e in enemies:
		var lane: Dictionary = e.lane
		var rem: float = (lane.total - e.dist) / maxf(0.1, e.speed)
		if rem < limit:
			var key: int = lane.idx
			if not front.has(key) or rem < float(front[key][0]):
				front[key] = [rem, e.pos]
	danger_spots.clear()
	for key in front:
		danger_spots.append(front[key][1])
	for li in lanes.size():
		var lane: Dictionary = lanes[li]
		var show := front.has(li) and not _on_screen(front[li][1])
		if show and lane.danger == null:
			lane.danger = _make_pickup_arrow(HALL_DANGER_COLOR)
		if lane.danger == null:
			continue
		var arrow: Polygon2D = lane.danger
		if not show:
			arrow.queue_free()
			lane.danger = null
			continue
		_place_pickup_arrow(arrow, front[li][1], elapsed)
		arrow.scale = Vector2.ONE * (1.35 + 0.25 * sin(elapsed * 14.0))


## 화면 안에 보이는 자리인가 (위쪽 글자 줄·가장자리 여백은 밖으로 친다)
func _on_screen(world: Vector3) -> bool:
	if cam.is_position_behind(world):
		return false
	var vp := get_viewport().get_visible_rect().size
	var sp := cam.unproject_position(world)
	return sp.x > ARROW_EDGE and sp.x < vp.x - ARROW_EDGE and sp.y > 120.0 and sp.y < vp.y - ARROW_EDGE


# ───────────── 끝없음 카드 (v0.10.0) ─────────────
## 끝없는 판에서 보스를 잡으면 부른다. 카드 ENDLESS_PERK_PICKS장을 뽑아 사람은 고르게 하고(게임 멈춤), 봇은 아무거나 고른다
func _offer_perks() -> void:
	var offers := _perk_offers()
	if offers.is_empty():
		return
	if test_bot:
		if test_perk != "":
			_force_perk(test_perk)
			return
		_apply_perk(offers[randi() % offers.size()])
		return
	_show_perk_cards(offers)


## --perk=key: 봇이 보스를 잡을 때마다 늘 같은 카드를 받는다 (카드 세기 비교, v0.21.0). 탑 카드는 많이 지은 종류부터 돌아가며, "none" = 아무것도 안 받음
func _force_perk(key: String) -> void:
	for d in Data.ENDLESS_PERKS:
		if str(d.key) != key:
			continue
		if not d.get("tower", false):
			_apply_perk({"id": key, "def": d, "type": "", "icon": str(d.icon)})
			return
		var counts := {}
		for t in towers:
			if str(t.info.get("mode", "")) in ["coins", "soldiers"] or (d.has("need") and float(t.info.get(str(d.need), 0.0)) <= 0.0):
				continue
			counts[t.type] = int(counts.get(t.type, 0)) + 1
		var best := ""
		var score := -1.0
		for type in counts:
			var s := float(counts[type]) / (1.0 + _perk_sum(str(d.stat), type) / float(d.value))
			if s > score:
				score = s
				best = type
		if best != "":
			_apply_perk({"id": "%s:%s" % [d.stat, best], "def": d, "type": best, "icon": "tower_" + best})


## 후보 카드를 모아 무게대로 겹치지 않게 뽑는다. 한 장 = {"id", "def", "type"(탑 카드만), "icon", "label"}
func _perk_offers() -> Array:
	var built := {}
	for t in towers:
		built[t.type] = true
	var types := {}
	for p in plots:
		if p.kind == "build":
			types[p.type] = true
	for type in built:
		types[type] = true
	var pool: Array = []    # [카드, 무게]
	for d in Data.ENDLESS_PERKS:
		if not d.get("tower", false):
			var card := {"id": str(d.key), "def": d, "type": "", "icon": str(d.icon), "label": str(d.label)}
			if d.has("gift"):
				card.show = "+%d" % _perk_gift(d)
			pool.append([card, 1])
			continue
		for type in types:
			var info: Dictionary = Data.TOWERS[type]
			if str(info.get("mode", "")) in ["coins", "soldiers"]:
				continue
			if d.has("need") and float(info.get(str(d.need), 0.0)) <= 0.0:
				continue
			pool.append([{"id": "%s:%s" % [d.stat, type], "def": d, "type": type, "icon": "tower_" + type,
					"label": str(d.label) % str(info.label)}, Data.ENDLESS_PERK_BUILT_WEIGHT if built.has(type) else 1])
	var picked: Array = []
	while picked.size() < Data.ENDLESS_PERK_PICKS and not pool.is_empty():
		var total := 0
		for c in pool:
			total += int(c[1])
		var roll := randi() % total
		for k in pool.size():
			roll -= int(pool[k][1])
			if roll < 0:
				picked.append(pool[k][0])
				pool.remove_at(k)
				break
	return picked


## 코인 카드가 줄 코인 (v0.21.0): 지금 가진 코인의 gift배, 적어도 gift_min
func _perk_gift(d: Dictionary) -> int:
	return maxi(int(d.gift_min), int(coins * float(d.gift)))


## 고른 카드를 판에 적용하고 기록한다 (탑 카드는 _perk_sum으로 쏠 때마다 본다)
func _apply_perk(c: Dictionary) -> void:
	var d: Dictionary = c.def
	if d.has("add_var"):
		set(str(d.add_var), get(str(d.add_var)) + d.value)
	if d.has("knights"):
		_add_knights(int(d.knights))
	if d.has("heal"):
		hall_hp = mini(hall_max, hall_hp + ceili(hall_max * float(d.heal)))
	if d.has("gift"):
		coins += _perk_gift(d)
	var id: String = c.id
	if not perks.has(id):
		perk_order.append(id)
		perks[id] = {"n": 0, "icon": c.icon, "badge": str(d.get("badge", ""))}
	perks[id].n += 1
	perk_dirty = true


## 고른 카드 요약 (봇 RESULT 줄·판 기록): "dmg:arrow*2,king_hits*1"
func _perk_summary() -> String:
	var parts: Array = []
	for id in perk_order:
		parts.append("%s*%d" % [id, int(perks[id].n)])
	return ",".join(parts)


## v0.28.0 궁수왕: 사거리(king_range) 안 가까운 적부터 서로 다른 적 king_shots마리에게 화살을 한 발씩.
## 화살이 닿은 자리 KING_ARROW_BLAST 안에서 KING_ARROW_HITS마리까지 한 방 (보스는 블록 왕 베기와 같은 1배)
func _king_shoot() -> void:
	var r2 := king_range * king_range
	var near: Array = []
	for i in enemies.size():
		var d: float = king.position.distance_squared_to(enemies[i].pos)
		if d < r2:
			near.append([d, i])
	if near.is_empty():
		return
	near.sort_custom(func(a, b): return a[0] < b[0])
	king_cd = king_gap
	var from := king.position + Vector3(0, 1.2, 0)
	for k in mini(king_shots, near.size()):
		var e: Dictionary = enemies[int(near[k][1])]
		var to: Vector3 = e.pos + Vector3(0, 0.4, 0)
		var shot := MeshInstance3D.new()
		shot.mesh = mesh_arrow
		shot.material_override = mat_arrow
		add_child(shot)
		shot.position = from
		var tw := create_tween()
		tw.tween_method(_shot_step.bind(shot, from, to, 1.2), 0.0, 1.0, KING_ARROW_FLY)
		tw.tween_callback(_king_arrow_hit.bind(to))
		tw.tween_callback(shot.queue_free)
	snd_shoot.pitch_scale = randf_range(1.1, 1.35)
	_play(snd_shoot)


func _king_arrow_hit(pos: Vector3) -> void:
	if not playing:
		return
	var killed := _damage_area(pos, KING_ARROW_BLAST, _hp_level(false), KING_ARROW_HITS, 1)
	_cow_fx(killed)
	if killed > 0:
		_spawn_debris(pos, 3 + killed * 2, mesh_debris)
	elif last_hits > 0:
		_spawn_debris(pos + Vector3(0, 0.3, 0), 3, mesh_spark)


## v0.28.1 우왕(신화) 효과: 칠 때마다 카우벨, 잡으면 가끔 "음머~" 소리와 머리 위 글자
func _cow_fx(killed: int) -> void:
	if str(KING_LOOKS[clampi(king_look_play, 0, KING_LOOKS.size() - 1)].get("fx", "")) != "cow":
		return
	if cow_bell_cd <= 0.0:
		cow_bell_cd = 0.4
		_cow_sound(false)
	if killed <= 0 or cow_moo_cd > 0.0:
		return
	cow_moo_cd = 8.0
	_cow_sound(true)
	var l := Label3D.new()
	l.text = "음머~"
	l.font = font
	l.font_size = 64
	l.outline_size = 18
	l.pixel_size = 0.012
	l.modulate = Color(1.0, 0.75, 0.82)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.position = Vector3(0, 2.6, 0)
	king.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "position:y", 3.4, 1.3)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 1.3).set_delay(0.5)
	tw.tween_callback(l.queue_free)


## v0.29.0 금탑 칸을 3단계 탑 위에 놓는다. 쏘는 탑만 (금고·병영 빼고), 이미 금탑이면 안 놓는다. 놓았으면 true
func _make_gold_plot(t: Dictionary) -> bool:
	if int(t.level) < TOWER_MAX_LEVEL or t.get("gold", false) or not t.info.has("body") or str(t.mode) == "coins":
		return false
	for p in plots:
		if p.kind == "gold" and is_same(p.tower, t):
			return false
	_make_plot(t.pos, GOLD_TOWER_BASE + int(t.base_cost) * GOLD_TOWER_PER, "gold", t.type, t)
	return true


func _make_gold(t: Dictionary) -> void:
	t["gold"] = true
	var base: MeshInstance3D = t.base
	if not tower_mats.has("gold"):
		var mat := ShaderMaterial.new()
		mat.shader = _shader(DECOR_SHADER)
		mat.set_shader_parameter("tint", Color(1.45, 1.1, 0.25))
		tower_mats["gold"] = mat
	base.material_override = tower_mats["gold"]
	_spawn_flash(t.pos + Vector3(0, 0.3, 0), 4.5, Color(1.0, 0.85, 0.3, 0.8), true)
	snd_build.pitch_scale = 1.9
	_play(snd_build)
	_show_notice("%s탑이 금탑이 됐어요 (공격력 x1.5)" % str(t.info.label), 1.5)
	if test_bot:
		print("GOLD %s탑 (%.0f초)" % [str(t.info.label), elapsed])


# ───────────── v0.30.0 파워 (왕마다 하나) ─────────────
## 판에서 코인 DRAGON.open개를 모으면 화살비 칸 자리에 왕의 파워 칸을 연다 (금탑·드래곤은 각자 자리에서 따로 연다).
## 켜진 파워(분노·폭풍·돌격)의 남은 시간을 줄이고, 끝나면 되돌린다
func _update_power(delta: float) -> void:
	if not power_open and coins >= _dragon_price(Data.DRAGON.open) and not king_power in ["gold", "dragon"]:
		power_open = true
		if power_at != Vector3.INF:
			var pw: Dictionary = Data.POWERS[king_power]
			if king_power == "rain":
				_make_plot(power_at, roundi(Data.RAIN.cost * king_rain_mult), "rain", "", null)
			else:
				_make_plot(power_at, int(pw.cost), king_power, "", null)
			_spawn_flash(power_at + Vector3(0, 0.3, 0), 5.0, Color(0.8, 0.55, 1.0, 0.7), true)
			_show_notice("%s 칸이 열렸어요\n%s" % [str(pw.name), str(pw.desc)], 2.5)
	if power_t <= 0.0:
		return
	power_t -= delta
	if power_t > 0.0:
		return
	_end_power()


func _start_power(p: Dictionary) -> void:
	var pw: Dictionary = Data.POWERS[p.kind]
	power_bought += 1
	if power_t > 0.0:
		_end_power()   # 켜진 채로 또 사면 처음부터 다시
	power_t = float(pw.secs)
	match str(p.kind):
		"fury":
			power_saved = {"range": king_range, "hits": king_hits, "gap": king_gap}
			king_range *= float(pw.range)
			king_hits += int(pw.hits)
			king_gap *= float(pw.gap)
			create_tween().tween_property(king_model, "scale", Vector3.ONE * KING_ART_SCALE * 1.25, 0.3).set_trans(Tween.TRANS_BACK)
		"charge":
			power_saved = {"leash": knight_leash, "from": knights.size()}
			_add_knights(int(pw.knights))
			for k in range(int(power_saved.from), knights.size()):
				knights[k]["temp"] = true
			knight_leash = float(pw.leash)
	_spawn_flash(king.position + Vector3(0, 0.3, 0), 6.0, Color(0.8, 0.55, 1.0, 0.8), true)
	snd_build.pitch_scale = 1.6
	_play(snd_build)
	_show_notice("%s! (%d초)" % [str(pw.name), int(pw.secs)], 1.5)
	_make_plot(p.pos, int(p.cost) + int(pw.cost_step), str(p.kind), "", null)
	if test_bot:
		print("POWER %s (%.0f초)" % [str(pw.name), elapsed])


func _end_power() -> void:
	power_t = 0.0
	match king_power:
		"fury":
			if not power_saved.is_empty():
				king_range = float(power_saved.range)
				king_hits = int(power_saved.hits)
				king_gap = float(power_saved.gap)
			create_tween().tween_property(king_model, "scale", Vector3.ONE * KING_ART_SCALE, 0.3)
		"charge":
			for k in range(knights.size() - 1, -1, -1):
				if knights[k].get("temp", false):
					_spawn_flash(knights[k].node.position, 1.5, Color(0.8, 0.9, 1.0, 0.6), true)
					knights[k].node.queue_free()
					knights.remove_at(k)
			if not power_saved.is_empty():
				knight_leash = float(power_saved.leash)
	power_saved = {}
