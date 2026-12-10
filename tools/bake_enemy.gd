extends SceneTree
## v0.86: KayKit 캐릭터를 한 자세로 굳혀 가벼운 모형(.res)으로 저장한다. 적(졸병)은 수백 마리를 묶음(MultiMesh)으로
## 그리므로 뼈대·애니메이션 없이 삼각형이 적은 모형 하나가 필요하다.
## 텍스처 색은 꼭짓점 색으로 옮기고(게임에서 종류 색으로 다시 칠한다), 면 수를 target까지 줄인다.
## 사용: $G --path . --headless -s res://tools/bake_enemy.gd -- --src=res://art/kaykit/enemy/Skeleton_Minion.glb
##       --anim=Walking_A --t=0.35 --tris=600 --height=0.75 --out=res://art/kaykit/enemy/minion_walk.res [--skip=이름,이름]

var args := {}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var model: Node3D = (load(args.get("src", "")) as PackedScene).instantiate()
	root.add_child(model)
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	ap.play(args.get("anim", "Walking_A"))
	ap.seek(float(args.get("t", "0.35")), true)
	await process_frame
	await process_frame
	_bake(model)
	quit()


func _local_xf(node: Node, top: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n := node
	while n != top and n != null:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf


func _bake(model: Node3D) -> void:
	var skip: PackedStringArray = str(args.get("skip", "")).split(",", false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris_in := 0
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.is_visible_in_tree() or mi.name in skip:
			continue
		var skel := mi.get_node_or_null(mi.skeleton) as Skeleton3D
		var mat := mi.get_active_material(0) as StandardMaterial3D
		var img: Image = null
		if mat and mat.albedo_texture:
			img = mat.albedo_texture.get_image()
			if img.is_compressed():
				img.decompress()
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var out := PackedVector3Array()
			out.resize(pv.size())
			if mi.skin and skel:
				var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
				var per := bones.size() / pv.size()
				var bind_xf := []
				for b in mi.skin.get_bind_count():
					var bi := mi.skin.get_bind_bone(b)
					if bi < 0:
						bi = skel.find_bone(mi.skin.get_bind_name(b))
					bind_xf.append(skel.get_bone_global_pose(bi) * mi.skin.get_bind_pose(b))
				var to_top := _local_xf(skel, model)
				for v in pv.size():
					var p := Vector3.ZERO
					for k in per:
						var w := weights[v * per + k]
						if w > 0.0:
							p += ((bind_xf[bones[v * per + k]] as Transform3D) * pv[v]) * w
					out[v] = to_top * p
			else:
				var xf := _local_xf(mi, model)
				for v in pv.size():
					out[v] = xf * pv[v]
			for k in idx.size():
				var v := idx[k]
				var c := Color(0.8, 0.8, 0.8)
				if img and uv.size() > v:
					var u := uv[v]
					c = img.get_pixel(clampi(int(fposmod(u.x, 1.0) * img.get_width()), 0, img.get_width() - 1), clampi(int(fposmod(u.y, 1.0) * img.get_height()), 0, img.get_height() - 1))
				st.set_color(c)
				st.add_vertex(out[v])
			tris_in += idx.size() / 3
	st = _weld(st)
	var target := int(args.get("tris", "600")) * 3
	var m0 := st.commit_to_arrays()
	var lod := _lod(m0, target)
	if lod.size() > 0 and lod.size() < (m0[Mesh.ARRAY_INDEX] as PackedInt32Array).size():
		m0[Mesh.ARRAY_INDEX] = lod
	# 키를 height로, 발을 y = -0.35(졸병 노드 중심이 땅 위 0.35), 가운데를 원점에
	var pv: PackedVector3Array = m0[Mesh.ARRAY_VERTEX]
	var box := AABB(pv[0], Vector3.ZERO)
	for p in pv:
		box = box.expand(p)
	var sc := float(args.get("height", "0.75")) / box.size.y
	for i in pv.size():
		var p := pv[i]
		pv[i] = Vector3((p.x - box.get_center().x) * sc, (p.y - box.position.y) * sc - 0.35, (p.z - box.get_center().z) * sc)
	m0[Mesh.ARRAY_VERTEX] = pv
	# 쓰이는 꼭짓점만 남기고 부드러운 법선을 다시 만든다
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: PackedColorArray = m0[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = m0[Mesh.ARRAY_INDEX]
	for k in ix.size():
		st2.set_color(cols[ix[k]])
		st2.add_vertex(pv[ix[k]])
	st2.index()
	st2.generate_normals()
	var mesh := st2.commit()
	var tris_out := 0
	for s in mesh.get_surface_count():
		tris_out += (mesh.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var path: String = args.get("out", "res://art/kaykit/enemy/baked.res")
	ResourceSaver.save(mesh, path)
	print("BAKE ", path, " tris ", tris_in, " -> ", tris_out, " size ", box.size * sc)


## 같은 자리의 꼭짓점을 하나로 합친다 (색이 달라도 앞의 것을 쓴다). 그래야 면 줄이기가 경계에 막히지 않는다
func _weld(src: SurfaceTool) -> SurfaceTool:
	var a := src.commit_to_arrays()
	var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(pv.size()))
	var key_to := {}
	var nv := PackedVector3Array()
	var nc := PackedColorArray()
	var remap := PackedInt32Array()
	remap.resize(pv.size())
	for i in pv.size():
		var k := Vector3i((pv[i] * 10000.0).round())
		if not key_to.has(k):
			key_to[k] = nv.size()
			nv.append(pv[i])
			nc.append(cols[i])
		remap[i] = key_to[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in nv.size():
		st.set_color(nc[i])
		st.add_vertex(nv[i])
	for k in ix.size():
		st.add_index(remap[ix[k]])
	return st


## 면 줄이기 (엔진이 가져올 때 쓰는 LOD 만들기를 빌려 쓴다): 단계 중 target 이상인 가장 작은 것
func _lod(arrays: Array, target: int) -> PackedInt32Array:
	var im := ImporterMesh.new()
	var a := arrays.duplicate()
	a[Mesh.ARRAY_NORMAL] = null
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a)
	im.generate_lods(180.0, 180.0, [])
	var best := PackedInt32Array()
	for i in im.get_surface_lod_count(0):
		var li := im.get_surface_lod_indices(0, i)
		print("  lod ", i, " tris ", li.size() / 3)
		if li.size() >= target and (best.is_empty() or li.size() < best.size()):
			best = li
	return best
