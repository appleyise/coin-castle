extends SceneTree
## 앱 아이콘 시안을 Godot로 찍는다 (PC에 Blender·파이썬이 없어서, tools/blockart/icon.py의 A안 배치를 옮겨 왔다).
## 실행: Godot(창 있는 실행, --headless 아님) --path . --script res://tools/icon_render.gd -- <A|A2> <저장할 png>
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
	vp.size = Vector2i(SIZE, SIZE)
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
	if variant == "A2":   # 왕 왼쪽, 회관 오른쪽으로 벌리고 더 가까이 (빈 곳 줄이기)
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
