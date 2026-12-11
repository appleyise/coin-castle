extends SceneTree
## 아이콘 시안을 실제 모양으로 늘어놓은 비교 그림 (tools/icon_render.gd로 찍은 1024 png들).
## 줄마다: 스토어(둥근 네모 512 → 260) | 폰 홈 화면 적응형(가운데 72/108만 동그라미로 보임) 큰·보통·작은 크기
## 실행: Godot --headless --path . --script res://tools/icon_sheet.gd -- <out.png> <A.png> <A2.png> ...

const BG := Color(0.16, 0.18, 0.24)   # 폰 바탕화면 비슷한 어두운 색
const ROW := 300


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var srcs: Array = args.slice(1)
	var sheet := Image.create(20 + 280 + 3 * 210, ROW * srcs.size() + 20, false, Image.FORMAT_RGBA8)
	sheet.fill(BG)
	for r in srcs.size():
		var src := Image.load_from_file(srcs[r])
		src.convert(Image.FORMAT_RGBA8)
		var y := 20 + r * ROW
		_blend(sheet, _masked(src, 260, 1.0, false), Vector2i(20, y))   # 스토어: 전체, 둥근 네모
		var x := 320
		for s in [192, 120, 72]:
			var ic := _masked(src, s, 72.0 / 108.0, true)   # 적응형: 가운데 2/3만, 동그라미
			_blend(sheet, ic, Vector2i(x + (192 - s) / 2, y + 30 + (192 - s) / 2))
			x += 210
	sheet.save_png(out)
	print("SHEET -> ", out)
	quit()


## size 크기로 줄이고 모양을 씌운다. keep = 가운데 이만큼만 남김(적응형 아이콘의 보이는 부분), circle이면 동그라미, 아니면 둥근 네모(모서리 20%)
func _masked(src: Image, size: int, keep: float, circle: bool) -> Image:
	var crop := int(src.get_width() * keep)
	var off := (src.get_width() - crop) / 2
	var img := src.get_region(Rect2i(off, off, crop, crop))
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	var rad := size * 0.2
	for py in size:
		for px in size:
			var a := 1.0
			if circle:
				var d := Vector2(px + 0.5, py + 0.5).distance_to(Vector2(size, size) * 0.5)
				a = clampf(size * 0.5 - d, 0.0, 1.0)
			else:
				var cx := clampf(px + 0.5, rad, size - rad)
				var cy := clampf(py + 0.5, rad, size - rad)
				a = clampf(rad - Vector2(px + 0.5, py + 0.5).distance_to(Vector2(cx, cy)), 0.0, 1.0)
			var c := img.get_pixel(px, py)
			c.a = a
			img.set_pixel(px, py, c)
	return img


func _blend(dst: Image, src: Image, at: Vector2i) -> void:
	dst.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), at)
