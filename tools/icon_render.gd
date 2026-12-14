extends SceneTree
## 앱 아이콘 시안을 Godot로 찍는다 (PC에 Blender·파이썬이 없어서, tools/blockart/icon.py의 A안 배치를 옮겨 왔다).
## 실행: Godot(창 있는 실행, --headless 아님) --path . --script res://tools/icon_render.gd -- <A|A2|F> <저장할 png>
## F = 스토어 대표 그래픽 1024x500 (v0.99: 세운 큰 코인이 금 판처럼 보여서 뺌 → 눕힌 코인 더미. 제목·문구 뒤는 하늘만 남김)
## 좌표는 Godot 기준(위 = +y, 앞 = +z). Blender (x, y, z) = Godot (x, z, -y)

const SKY := Color(0.45, 0.72, 0.95)
const GRASS := Color(0.42, 0.75, 0.30)
const SIZE := 1024

var vp: SubViewport


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var variant: String = args[0] if args.size() > 0 else "A"
	var out: String = args[1] if args.size() > 1 else "icon.png"
	vp = SubViewport.new()
	vp.size = Vector2i(1024, 500) if variant == "F" else Vector2i(SIZE, SIZE)
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = SKY
	env.ambient_light_energy = 0.45
	env.tonemap_exposure = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.rotation_degrees = Vector3(-45, -40, 0)
	vp.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = GRASS
	ground.material_override = gm
	vp.add_child(ground)
	var cam := Camera3D.new()
	vp.add_child(cam)
	if variant == "F":
		_feature(cam)
	elif variant == "A2":   # 왕 왼쪽, 회관 오른쪽으로 벌리고 더 가까이 (빈 곳 줄이기)
		_put("hall", Vector3(0.55, 0, -1.7), 0.0, 0.62)
		_put("king", Vector3(-0.42, 0, 0.0), 14.0, 1.0)
		_put("coin", Vector3(0.32, 0, 0.05), -25.0, 0.62)
		for c in [[0.05, 0.55, 0.0], [0.05, 0.55, 0.085], [0.05, 0.55, 0.17], [-0.85, 0.45, 0.0], [0.75, 0.45, 0.0], [-0.35, 0.7, 0.0]]:
			_flat(Vector3(c[0], c[2], c[1]), 0.28, c[0] * 97.0 + c[1] * 53.0)
		var cam_at := Vector3(0.55, 1.45, 3.05)
		cam.fov = 44.0
		cam.look_at_from_position(cam_at, Vector3(0.05, 0.72, -0.25))
	else:   # A: icon.py 그대로 (왕 + 세운 큰 코인 + 바닥 코인 + 뒤에 회관)
		_put("hall", Vector3(-0.2, 0, -2.6), 20.0, 0.55)
		_put("king", Vector3(-0.05, 0, 0), 12.0, 1.0)
		_put("coin", Vector3(0.62, 0, 0.05), -25.0, 0.62)
		var i := 0
		for c in [[0.35, -0.55, 0.0], [0.35, -0.55, 0.085], [0.35, -0.55, 0.17], [-0.5, -0.5, 0.0], [0.85, -0.5, 0.0], [-0.15, -0.75, 0.0]]:
			_flat(Vector3(c[0], c[2], -c[1]), 0.28, i * 41.0)
			i += 1
		var cam_at := Vector3(0.9, 1.55, 3.4)
		cam.fov = 43.6
		cam.look_at_from_position(cam_at, Vector3(0.05, 0.62, -0.1))
	cam.current = true
	for k in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.save_png(out)
	print("ICON ", variant, " -> ", out)
	quit()


func _put(name: String, pos: Vector3, yaw: float, s: float) -> Node3D:
	var n: Node3D = (load("res://art/block/%s.glb" % name) as PackedScene).instantiate()
	n.position = pos
	n.rotation_degrees.y = yaw
	n.scale = Vector3.ONE * s
	vp.add_child(n)
	return n


func _flat(pos: Vector3, s: float, yaw: float) -> void:
	var n := _put("coin", pos, 0.0, s)
	n.basis = Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(-90.0)) * Basis.from_scale(Vector3.ONE * s)


## 스토어 대표 그래픽: 왼쪽 절반에 왕·코인·회관·탑, 오른쪽 절반은 하늘·풀밭만 두고 제목과 문구를 얹는다
func _feature(cam: Camera3D) -> void:
	_put("hall", Vector3(-2.9, 0, -2.4), 25.0, 0.6)
	_put("tower_arrow", Vector3(-1.25, 0, -3.6), -15.0, 0.8)
	_cloud(Vector3(-2.6, 3.4, -9.0), 1.4)
	_cloud(Vector3(1.2, 3.9, -10.0), 1.2)
	_cloud(Vector3(4.2, 3.2, -9.0), 1.3)
	_put("king", Vector3(-1.25, 0, 0), 22.0, 1.0)
	# 바닥에 쌓인 코인 더미 + 흩어진 코인 (눕힌 금화)
	var i := 0
	for c in [[-0.45, 0.45, 0.0], [-0.45, 0.45, 0.085], [-0.45, 0.45, 0.17], [-0.40, 0.42, 0.255], [-1.8, 0.5, 0.0], [-0.95, 0.75, 0.0], [0.15, 0.3, 0.0], [0.45, 0.75, 0.0], [-0.1, 0.9, 0.0]]:
		_flat(Vector3(c[0], c[2], c[1]), 0.28, i * 41.0)
		i += 1
	# 왕 오른쪽 코인 더미 두 개 (정면으로 세운 큰 코인은 금 판처럼 보여서 눕혀 쌓는다)
	for h in 6:
		_flat(Vector3(-0.35 + (h % 2) * 0.02, h * 0.085, 0.55), 0.3, h * 23.0)
	for h in 3:
		_flat(Vector3(0.05, h * 0.085, 0.95), 0.3, 40.0 + h * 31.0)
	for n in vp.get_children():   # 대표 그래픽은 하늘·풀이 덜 바래게 조금 어둡게
		if n is WorldEnvironment:
			n.environment.tonemap_exposure = 0.72
	cam.fov = 40.0
	cam.look_at_from_position(Vector3(0.6, 1.25, 3.6), Vector3(0.45, 1.0, -0.4))
	# 글자 (게임 글꼴 주아). 문구는 어두운 알약 위에 얹어 뒤 그림과 안 섞이게
	var jua := load("res://fonts/Jua-Regular.ttf") as FontFile
	var title := Label.new()
	title.text = "Coin Castle"
	title.add_theme_font_override("font", jua)
	title.add_theme_font_size_override("font_size", 92)
	title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.2))
	title.add_theme_color_override("font_outline_color", Color(0.26, 0.16, 0.07))
	title.add_theme_constant_override("outline_size", 22)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.35))
	title.add_theme_constant_override("shadow_offset_y", 6)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(484, 60)
	title.size = Vector2(520, 120)
	vp.add_child(title)
	var pill := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.08, 0.04, 0.72)
	sb.set_corner_radius_all(30)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	pill.add_theme_stylebox_override("panel", sb)
	var tag := Label.new()
	tag.text = "코인 줍고, 탑 짓고, 마을 지키기!"
	tag.add_theme_font_override("font", jua)
	tag.add_theme_font_size_override("font_size", 40)
	tag.add_theme_color_override("font_color", Color(1, 1, 1))
	pill.add_child(tag)
	vp.add_child(pill)
	await process_frame
	pill.position = Vector2(744 - pill.size.x / 2, 190)


## 블록 구름 (icon.py의 구름과 같은 모양: 상자 3개)
func _cloud(at: Vector3, k: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.97, 0.98, 1.0)
	for b in [[0.0, 0.0, 1.3, 0.30], [-0.2, 0.2, 0.55, 0.3], [0.25, 0.14, 0.5, 0.28]]:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(b[2] * k, b[3] * k, 0.35 * k)
		m.mesh = bm
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = at + Vector3(b[0] * k, b[1] * k, 0)
		vp.add_child(m)
