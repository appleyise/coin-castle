"""블록 느낌 귀여운 모형 (Blender 5, bpy). 상자(모서리 둥글림)만으로 만든다.
- 단위 m. 발/바닥 가운데가 원점, 앞이 Blender -Y (= glTF/Godot +Z), 위가 +Z (= Godot +Y).
- STYLE['bevel'] = 모서리 둥글림 폭 (A안 0.035, 0이면 각진 B안).
- 재질 이름이 곧 색 이름(PAL). "tint"·"tint_dk"는 게임이 종류 색으로 바꿔 칠하는 자리.
- 캐릭터는 부위(parts)마다 따로 된 노드로 내보내고, 게임 코드가 그 노드를 돌려 걷기·베기 동작을 만든다.
"""
import bpy, bmesh, math, random
from mathutils import Vector, Matrix

STYLE = {"bevel": 0.035}

# ── 색 (sRGB) ──
PAL = {
    "skin": (1.00, 0.80, 0.64), "cheek": (1.00, 0.55, 0.55), "eye": (0.10, 0.08, 0.12),
    "white": (0.97, 0.96, 0.92), "gold": (1.00, 0.76, 0.18), "gold_dk": (0.85, 0.55, 0.10),
    "ruby": (0.90, 0.15, 0.25), "sapph": (0.25, 0.55, 1.00), "emerald": (0.25, 0.85, 0.45),
    "blue": (0.20, 0.42, 0.88), "blue_dk": (0.13, 0.22, 0.52), "navy": (0.14, 0.16, 0.30),
    "purple": (0.50, 0.25, 0.70),
    "red": (0.86, 0.14, 0.20), "red_dk": (0.55, 0.06, 0.12), "goblin": (0.55, 0.78, 0.36),
    "goblin_dk": (0.38, 0.60, 0.26),
    "horn": (0.98, 0.92, 0.78), "wood": (0.60, 0.40, 0.24), "wood_dk": (0.40, 0.25, 0.15),
    "wall": (0.98, 0.90, 0.74), "roof": (0.90, 0.38, 0.28), "roof_dk": (0.72, 0.26, 0.20),
    "roof_b": (0.28, 0.48, 0.90), "roof_b_dk": (0.20, 0.34, 0.72),
    "glass": (0.55, 0.85, 1.00), "stone": (0.76, 0.74, 0.78), "stone_dk": (0.52, 0.52, 0.60),
    "stone_lt": (0.88, 0.86, 0.88), "iron": (0.42, 0.44, 0.50), "iron_dk": (0.24, 0.25, 0.30),
    "silver": (0.82, 0.84, 0.90),
    "leaf": (0.42, 0.72, 0.30), "leaf_lt": (0.62, 0.84, 0.36), "leaf_dk": (0.26, 0.56, 0.30),
    "pine": (0.16, 0.46, 0.34), "pine_lt": (0.24, 0.58, 0.40),
    "bark": (0.55, 0.36, 0.22), "rock": (0.66, 0.68, 0.74), "rock_dk": (0.52, 0.54, 0.62),
    "flower": (1.00, 0.85, 0.30), "flower_p": (1.00, 0.55, 0.70),
    "fire": (1.00, 0.55, 0.12), "fire_lt": (1.00, 0.85, 0.30),
    "ice": (0.60, 0.90, 1.00), "ice_lt": (0.85, 0.97, 1.00), "bolt": (0.78, 0.68, 1.00),
    "tint": (0.86, 0.14, 0.20), "tint_dk": (0.55, 0.06, 0.12),   # 게임에서 종류 색으로 바뀐다
}

_mats = {}
def _lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

def mat(name):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    r, g, bl = PAL[name]
    b.inputs["Base Color"].default_value = (_lin(r), _lin(g), _lin(bl), 1)
    b.inputs["Roughness"].default_value = 0.6
    b.inputs["Metallic"].default_value = 0.0
    m.diffuse_color = (_lin(r), _lin(g), _lin(bl), 1)
    _mats[name] = m
    return m


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()


class Model:
    """상자들을 모아 메시로. part를 주면 부위마다 따로 된 노드가 된다."""
    def __init__(self, name, parts=None):
        self.name = name
        self.parts = parts or {}   # 부위 이름 -> (회전 중심, 부모 부위 이름 또는 None)
        self.boxes = []

    def box(self, size, loc, color, rz=0.0, rx=0.0, ry=0.0, bevel=None, part=None):
        """size = (가로 x, 깊이 y, 높이 z), loc = 상자 가운데 (모형 기준 절대 좌표)"""
        self.boxes.append((size, loc, color, rz, rx, ry, bevel, part, "box"))
        return self

    def cyl(self, size, loc, color, seg=20, bevel=None, part=None):
        """납작한 원기둥: size = (지름 x, 두께 y, 지름 z), 앞뒤 면이 -Y/+Y (v0.11.1 둥근 코인)"""
        self.boxes.append((size, loc, color, 0.0, 0.0, 0.0, bevel, part, "cyl%d" % seg))
        return self

    def _mesh(self, name, boxes, origin):
        me = bpy.data.meshes.new(name)
        bm = bmesh.new()
        colors = []
        for size, loc, color, rz, rx, ry, bevel, _, shape in boxes:
            if color not in colors:
                colors.append(color)
            mi = colors.index(color)
            sub = bmesh.new()
            bw = STYLE["bevel"] if bevel is None else bevel
            bw = min(bw, min(size) * 0.3)
            if shape.startswith("cyl"):   # 납작한 원기둥 (둥근 코인, v0.11.1). 축 = y(깊이), "cyl20" = 둘레 20칸. 앞뒤 원 테두리만 둥글린다
                seg = int(shape[3:] or 20)
                bmesh.ops.create_cone(sub, cap_ends=True, cap_tris=False, segments=seg, radius1=0.5, radius2=0.5, depth=1.0)
                bmesh.ops.rotate(sub, verts=sub.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
                bmesh.ops.scale(sub, vec=Vector(size), verts=sub.verts)
                if bw >= 0.012:
                    rim = [e for e in sub.edges if abs(e.verts[0].co.y - e.verts[1].co.y) < 1e-6]
                    bmesh.ops.bevel(sub, geom=rim, offset=bw, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
            else:
                bmesh.ops.create_cube(sub, size=1.0)
                bmesh.ops.scale(sub, vec=Vector(size), verts=sub.verts)
                if bw >= 0.012:   # 아주 작은 조각(눈·볼)은 둥글리지 않는다 (면 수 줄이기, 적은 수백 마리를 그린다)
                    bmesh.ops.bevel(sub, geom=list(sub.edges) + list(sub.verts), offset=bw, segments=1,
                                    profile=0.5, affect="EDGES", clamp_overlap=True)
            rot = (Matrix.Rotation(math.radians(rz), 4, "Z") @ Matrix.Rotation(math.radians(ry), 4, "Y")
                   @ Matrix.Rotation(math.radians(rx), 4, "X"))
            bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(loc) - Vector(origin)) @ rot, verts=sub.verts)
            for f in sub.faces:
                f.material_index = mi
                f.smooth = False
            tmp = bpy.data.meshes.new("tmp")
            sub.to_mesh(tmp)
            sub.free()
            bm.from_mesh(tmp)
            bpy.data.meshes.remove(tmp)
        bm.to_mesh(me)
        bm.free()
        for c in colors:
            me.materials.append(mat(c))
        return me

    def build(self, at=(0, 0, 0)):
        coll = bpy.context.scene.collection
        if not self.parts:
            ob = bpy.data.objects.new(self.name, self._mesh(self.name, self.boxes, (0, 0, 0)))
            ob.location = at
            coll.objects.link(ob)
            return ob
        root = bpy.data.objects.new(self.name, None)
        root.location = at
        coll.objects.link(root)
        objs = {}
        for pname, (pivot, parent) in self.parts.items():
            bx = [b for b in self.boxes if b[7] == pname]
            ob = bpy.data.objects.new(pname, self._mesh(pname, bx, pivot) if bx else None)
            coll.objects.link(ob)
            objs[pname] = ob
        for pname, (pivot, parent) in self.parts.items():
            ob = objs[pname]
            if parent:
                ob.parent = objs[parent]
                ob.location = Vector(pivot) - Vector(self.parts[parent][0])
            else:
                ob.parent = root
                ob.location = pivot
        return root


def export_glb(root, path):
    bpy.ops.object.select_all(action="DESELECT")
    stack = [root]
    while stack:
        o = stack.pop()
        o.select_set(True)
        stack.extend(o.children)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
                              export_animations=False, export_materials="EXPORT", export_texcoords=False,
                              export_normals=True, export_extras=False)


# ───────── 캐릭터 공통: 큰 머리(키의 거의 절반), 짧은 몸, 짧은 다리 ─────────
def _face(m, z, d=0.50, eye_gap=0.12, angry=False, part=None, cheeks=True):
    fy = -d / 2 - 0.004
    for s in (-1, 1):
        m.box((0.075, 0.03, 0.12), (s * eye_gap, fy, z + 0.01), "eye", bevel=0.02, part=part)
        m.box((0.03, 0.01, 0.035), (s * eye_gap + 0.015, fy - 0.016, z + 0.04), "white", bevel=0.0, part=part)
        if cheeks:
            m.box((0.09, 0.015, 0.05), (s * (eye_gap + 0.08), fy, z - 0.07), "cheek", bevel=0.01, part=part)
        if angry:
            m.box((0.12, 0.03, 0.035), (s * (eye_gap + 0.005), fy - 0.005, z + 0.10), "eye", ry=-s * 20, bevel=0.0, part=part)


def _rig(hip=0.2, shoulder=0.54, arm_x=0.30, leg_x=0.10, neck=0.6):
    return {
        "leg_l": ((-leg_x, 0, hip), None), "leg_r": ((leg_x, 0, hip), None),
        "hips": ((0, 0, hip), None),
        "head": ((0, 0, neck), "hips"),
        "arm_l": ((-arm_x, 0, shoulder), "hips"), "arm_r": ((arm_x, 0, shoulder), "hips"),
    }


def _body(m, robe, robe_dk, legs, shoes, hands="skin", sleeve=None):
    sleeve = sleeve or robe
    for s, p in ((-1, "leg_l"), (1, "leg_r")):
        m.box((0.16, 0.18, 0.16), (s * 0.1, 0, 0.12), legs, part=p)
        m.box((0.17, 0.22, 0.07), (s * 0.1, -0.02, 0.035), shoes, part=p)
    m.box((0.46, 0.34, 0.34), (0, 0, 0.36), robe, part="hips")
    m.box((0.48, 0.36, 0.06), (0, 0, 0.27), robe_dk, part="hips")
    for s, p in ((-1, "arm_l"), (1, "arm_r")):
        m.box((0.13, 0.16, 0.26), (s * 0.30, 0, 0.42), sleeve, part=p)
        m.box((0.12, 0.13, 0.11), (s * 0.30, -0.01, 0.25), hands, part=p)


def king():
    """왕: 파란 옷, 흰 털 깃, 보라 망토, 큰 금관, 금 홀. 키 약 1.36"""
    m = Model("king", _rig())
    _body(m, "blue", "gold", "navy", "wood_dk")
    m.box((0.07, 0.02, 0.05), (0, -0.19, 0.27), "ruby", bevel=0.01, part="hips")
    m.box((0.52, 0.40, 0.09), (0, 0, 0.55), "white", part="hips")
    m.box((0.50, 0.07, 0.46), (0, 0.21, 0.35), "purple", rx=-6, part="hips")   # 망토
    m.box((0.54, 0.09, 0.08), (0, 0.22, 0.58), "white", part="hips")
    hz = 0.84
    m.box((0.58, 0.50, 0.50), (0, 0, hz), "skin", part="head")
    m.box((0.60, 0.52, 0.12), (0, 0.0, hz + 0.25), "wood", part="head")
    m.box((0.60, 0.20, 0.30), (0, 0.17, hz + 0.08), "wood", part="head")
    _face(m, hz - 0.02, part="head")
    cz = hz + 0.36
    m.box((0.50, 0.44, 0.12), (0, 0, cz), "gold", part="head")
    for x, h in ((-0.2, 0.12), (-0.1, 0.16), (0.0, 0.2), (0.1, 0.16), (0.2, 0.12)):
        m.box((0.08, 0.08, h), (x, -0.18, cz + 0.06 + h / 2), "gold", bevel=0.015, part="head")
    for x in (-0.2, 0.2):
        m.box((0.08, 0.36, 0.12), (x, 0.03, cz + 0.12), "gold", bevel=0.015, part="head")
    m.box((0.08, 0.03, 0.07), (0, -0.23, cz), "ruby", bevel=0.01, part="head")
    for x in (-0.15, 0.15):
        m.box((0.05, 0.03, 0.05), (x, -0.23, cz), "sapph", bevel=0.01, part="head")
    # 홀 (오른손)
    m.box((0.05, 0.05, 0.55), (0.30, -0.1, 0.40), "gold_dk", bevel=0.01, part="arm_r")
    m.box((0.12, 0.12, 0.12), (0.30, -0.1, 0.70), "gold", part="arm_r")
    m.box((0.06, 0.03, 0.06), (0.30, -0.165, 0.70), "sapph", bevel=0.01, part="arm_r")
    return m


def knight():
    """기사(우리 편): 은 갑옷 + 파란 겉옷, 얼굴이 보이는 투구와 파란 깃털, 한손 칼"""
    m = Model("knight", _rig())
    _body(m, "blue", "silver", "iron", "iron_dk", hands="silver", sleeve="silver")
    m.box((0.50, 0.38, 0.10), (0, 0, 0.54), "silver", part="hips")   # 어깨 갑옷
    m.box((0.14, 0.02, 0.14), (0, -0.18, 0.38), "white", bevel=0.01, part="hips")
    hz = 0.84
    m.box((0.56, 0.48, 0.48), (0, 0, hz), "skin", part="head")
    _face(m, hz - 0.03, d=0.48, part="head")
    m.box((0.62, 0.54, 0.16), (0, 0.0, hz + 0.24), "silver", part="head")    # 투구 위
    m.box((0.62, 0.20, 0.50), (0, 0.17, hz + 0.02), "silver", part="head")   # 투구 뒤
    for s in (-1, 1):
        m.box((0.08, 0.50, 0.40), (s * 0.29, 0.0, hz + 0.02), "silver", part="head")   # 볼 덮개
    m.box((0.10, 0.10, 0.10), (0, -0.25, hz + 0.24), "silver", part="head")
    m.box((0.12, 0.38, 0.14), (0, 0.05, hz + 0.38), "blue", part="head")     # 깃털
    m.box((0.12, 0.14, 0.14), (0, 0.24, hz + 0.32), "blue", part="head")
    # 칼 (오른손, 앞으로)
    m.box((0.06, 0.06, 0.12), (0.30, -0.08, 0.25), "wood_dk", part="arm_r")
    m.box((0.20, 0.06, 0.05), (0.30, -0.08, 0.32), "gold", part="arm_r")
    m.box((0.08, 0.04, 0.50), (0.30, -0.08, 0.59), "silver", part="arm_r")
    return m


def boss():
    """보스: 도깨비 대장. 뿔 달린 짙은 투구 + 금 뾰족, 큰 배, 커다란 몽둥이 (졸병과 같은 얼굴)"""
    m = Model("boss", _rig(hip=0.22, shoulder=0.56, arm_x=0.36, leg_x=0.13, neck=0.62))
    for s, p in ((-1, "leg_l"), (1, "leg_r")):
        m.box((0.20, 0.22, 0.18), (s * 0.13, 0, 0.13), "goblin_dk", part=p)
        m.box((0.22, 0.26, 0.08), (s * 0.13, -0.02, 0.04), "wood_dk", part=p)
    m.box((0.60, 0.46, 0.38), (0, 0, 0.40), "red_dk", part="hips")
    m.box((0.44, 0.10, 0.26), (0, -0.22, 0.38), "goblin", part="hips")        # 배
    m.box((0.64, 0.50, 0.07), (0, 0, 0.26), "wood_dk", part="hips")
    m.box((0.12, 0.03, 0.10), (0, -0.26, 0.26), "gold", bevel=0.01, part="hips")
    for s in (-1, 1):
        m.box((0.18, 0.20, 0.14), (s * 0.34, 0, 0.58), "iron", part="hips")   # 어깨 쇠
        m.box((0.06, 0.06, 0.08), (s * 0.34, 0, 0.68), "horn", bevel=0.015, part="hips")
    for s, p in ((-1, "arm_l"), (1, "arm_r")):
        m.box((0.16, 0.18, 0.30), (s * 0.36, 0, 0.42), "goblin", part=p)
        m.box((0.15, 0.15, 0.13), (s * 0.36, -0.01, 0.24), "goblin_dk", part=p)
    hz = 0.90
    m.box((0.62, 0.54, 0.50), (0, 0, hz), "goblin", part="head")
    for s in (-1, 1):
        m.box((0.12, 0.08, 0.16), (s * 0.36, 0.02, hz + 0.02), "goblin", ry=s * 20, part="head")
        m.box((0.05, 0.03, 0.07), (s * 0.07, -0.285, hz - 0.17), "horn", bevel=0.01, part="head")   # 송곳니
    _face(m, hz - 0.02, d=0.54, eye_gap=0.13, angry=True, part="head")
    m.box((0.66, 0.58, 0.18), (0, 0, hz + 0.28), "red_dk", part="head")
    m.box((0.68, 0.14, 0.06), (0, -0.25, hz + 0.20), "eye", part="head")
    for s in (-1, 1):
        m.box((0.10, 0.10, 0.22), (s * 0.26, 0, hz + 0.47), "horn", ry=-s * 25, bevel=0.02, part="head")
        m.box((0.08, 0.08, 0.10), (s * 0.34, 0, hz + 0.60), "horn", ry=-s * 45, bevel=0.02, part="head")
    for x in (-0.12, 0.0, 0.12):
        m.box((0.07, 0.07, 0.12 if x else 0.16), (x, -0.22, hz + 0.43), "gold", bevel=0.015, part="head")
    # 몽둥이
    m.box((0.10, 0.10, 0.50), (0.36, -0.12, 0.42), "wood", rx=25, part="arm_r")
    m.box((0.22, 0.22, 0.26), (0.36, -0.25, 0.70), "wood_dk", rx=25, part="arm_r")
    for dz in (0.62, 0.76):
        m.box((0.26, 0.06, 0.05), (0.36, -0.30, dz), "iron", rx=25, bevel=0.01, part="arm_r")
    return m


def minion():
    """졸병(적, 묶음 그리기용 한 덩어리): 초록 도깨비 얼굴 + 종류 색 투구·옷(tint) + 투구 볏.
    무기·방패·말은 게임이 종류마다 붙인다. 걷는 자세(다리 앞뒤로)"""
    m = Model("minion")
    m.box((0.14, 0.16, 0.14), (-0.09, -0.04, 0.07), "wood_dk", rx=-15)
    m.box((0.14, 0.16, 0.14), (0.09, 0.04, 0.07), "wood_dk", rx=15)
    m.box((0.38, 0.30, 0.24), (0, 0, 0.26), "tint")
    m.box((0.40, 0.32, 0.05), (0, 0, 0.17), "tint_dk")
    m.box((0.11, 0.13, 0.18), (-0.25, 0.03, 0.27), "goblin", rx=15)
    m.box((0.11, 0.13, 0.18), (0.25, -0.03, 0.27), "goblin", rx=-15)
    hz = 0.56
    m.box((0.50, 0.44, 0.40), (0, 0, hz), "goblin")
    for s in (-1, 1):
        m.box((0.10, 0.06, 0.12), (s * 0.29, 0.02, hz + 0.02), "goblin", ry=s * 20)
    _face(m, hz - 0.03, d=0.44, eye_gap=0.11, angry=True)
    m.box((0.54, 0.48, 0.16), (0, 0, hz + 0.22), "tint")
    m.box((0.56, 0.12, 0.05), (0, -0.20, hz + 0.15), "tint_dk")
    m.box((0.12, 0.40, 0.08), (0, 0.02, hz + 0.33), "tint_dk")   # 투구 볏 (위에서 볼 때 무늬. 흰 뿔은 무리 지으면 점처럼 지저분해 뺐다)
    return m


def soldier():
    """병영 병사(우리 편, 한 덩어리): 사람 얼굴 + 종류 색 투구·옷(tint). 창은 게임이 붙인다"""
    m = Model("soldier")
    m.box((0.14, 0.16, 0.14), (-0.09, 0, 0.07), "navy")
    m.box((0.14, 0.16, 0.14), (0.09, 0, 0.07), "navy")
    m.box((0.38, 0.30, 0.24), (0, 0, 0.26), "tint")
    m.box((0.40, 0.32, 0.05), (0, 0, 0.17), "wood_dk")
    for s in (-1, 1):
        m.box((0.11, 0.13, 0.18), (s * 0.25, 0, 0.27), "tint_dk")
    hz = 0.56
    m.box((0.48, 0.42, 0.40), (0, 0, hz), "skin")
    _face(m, hz - 0.04, d=0.42, eye_gap=0.10)
    m.box((0.54, 0.48, 0.14), (0, 0, hz + 0.22), "silver")
    m.box((0.54, 0.14, 0.30), (0, 0.17, hz + 0.08), "silver")
    m.box((0.10, 0.30, 0.10), (0, 0.04, hz + 0.33), "tint")
    return m


# ───────── 탑: 받침 + 몸통 + 꼭대기 + 무기. "stone*" 재질은 단계 색이 곱해지고 "tint"는 탑 종류 색 ─────────
def _tower_body(m, square=False, H=1.15):
    S = 0.95
    m.box((1.20, 1.20, 0.25), (0, 0, 0.125), "stone_dk")
    m.box((S, S, H), (0, 0, 0.25 + H / 2), "stone")
    m.box((S + 0.06, S + 0.06, 0.10), (0, 0, 0.25 + H * 0.45), "stone_dk")
    rnd = random.Random(3 if square else 4)
    for k in range(12):   # 튀어나온 돌 벽돌
        face = rnd.choice(((0, -1), (0, 1), (-1, 0), (1, 0)))
        a = rnd.uniform(-0.3, 0.3)
        z = rnd.uniform(0.40, 0.25 + H - 0.1)
        x = face[0] * (S / 2 + 0.015) + (a if face[0] == 0 else 0)
        y = face[1] * (S / 2 + 0.015) + (a if face[1] == 0 else 0)
        sz = (0.04, 0.22, 0.12) if face[0] else (0.22, 0.04, 0.12)
        m.box(sz, (x, y, z), rnd.choice(("stone_lt", "stone_dk")), bevel=0.012)
    if square:   # 나무 모서리 기둥
        for sx in (-1, 1):
            for sy in (-1, 1):
                m.box((0.12, 0.12, H), (sx * S / 2, sy * S / 2, 0.25 + H / 2), "wood")
    m.box((0.26, 0.06, 0.36), (0, -S / 2 - 0.02, 0.43), "wood_dk")
    m.box((0.36, 0.05, 0.42), (0.0, -S / 2 - 0.03, 0.25 + H - 0.30), "tint")   # 종류 색 깃발
    m.box((0.36, 0.06, 0.08), (0.0, -S / 2 - 0.03, 0.25 + H - 0.06), "gold")
    return 0.25 + H


def _battlement(m, top):
    m.box((1.25, 1.25, 0.18), (0, 0, top + 0.09), "stone_lt")
    for i in range(4):
        for j in (-1, 0):
            a = math.radians(90 * i)
            x, y = 0.52 * j, -0.52
            xr, yr = x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)
            m.box((0.22, 0.22, 0.22), (xr, yr, top + 0.29), "stone_lt")
    return top + 0.18


def _roof(m, top, col="tint", col_dk="tint_dk", steps=4, w=1.35):
    z = top
    for i in range(steps):
        s = w * (1 - i / steps)
        m.box((s, s, 0.20), (0, 0, z + 0.10), col if i % 2 == 0 else col_dk)
        z += 0.18
    m.box((0.12, 0.12, 0.22), (0, 0, z + 0.11), "gold")
    return z


def tower_arrow():
    m = Model("tower_arrow")
    t = _battlement(m, _tower_body(m))
    m.box((0.40, 0.40, 0.14), (0, 0, t + 0.07), "wood_dk")
    m.box((0.16, 0.62, 0.14), (0, -0.04, t + 0.21), "wood")
    m.box((0.78, 0.10, 0.10), (0, -0.30, t + 0.25), "wood_dk")
    for s in (-1, 1):
        m.box((0.08, 0.10, 0.08), (s * 0.40, -0.24, t + 0.25), "wood_dk")
    m.box((0.06, 0.66, 0.06), (0, -0.18, t + 0.32), "stone_lt", bevel=0.01)
    m.box((0.10, 0.10, 0.10), (0, -0.52, t + 0.32), "iron", rz=45, bevel=0.01)
    return m


def tower_cannon():
    m = Model("tower_cannon")
    t = _battlement(m, _tower_body(m, square=True))
    m.box((0.46, 0.40, 0.16), (0, 0.05, t + 0.08), "wood_dk")
    for s in (-1, 1):
        m.box((0.08, 0.26, 0.26), (s * 0.26, 0.05, t + 0.13), "wood")
    m.box((0.30, 0.62, 0.30), (0, -0.12, t + 0.30), "iron_dk", rx=-12)
    m.box((0.36, 0.10, 0.36), (0, -0.42, t + 0.36), "iron", rx=-12)
    m.box((0.18, 0.04, 0.18), (0, -0.48, t + 0.37), "eye", rx=-12, bevel=0.01)
    m.box((0.12, 0.12, 0.12), (0, 0.22, t + 0.26), "iron")
    return m


def tower_fire():
    m = Model("tower_fire")
    t = _tower_body(m)
    m.box((1.25, 1.25, 0.16), (0, 0, t + 0.08), "stone_lt")
    m.box((0.60, 0.60, 0.20), (0, 0, t + 0.26), "iron_dk")       # 화로
    m.box((0.50, 0.50, 0.26), (0, 0, t + 0.46), "fire")
    m.box((0.32, 0.32, 0.24), (0.04, -0.02, t + 0.66), "fire_lt")
    m.box((0.14, 0.14, 0.16), (-0.06, 0.04, t + 0.84), "fire_lt")
    return m


def tower_frost():
    m = Model("tower_frost")
    t = _battlement(m, _tower_body(m))
    m.box((0.36, 0.36, 0.18), (0, 0, t + 0.09), "stone_lt")
    m.box((0.30, 0.30, 0.56), (0, 0, t + 0.46), "ice", rz=45)
    m.box((0.18, 0.18, 0.30), (0, 0, t + 0.86), "ice_lt", rz=45)
    for s in (-1, 1):
        m.box((0.14, 0.14, 0.30), (s * 0.24, 0.05, t + 0.30), "ice_lt", rz=45, ry=s * 15)
    return m


def tower_catapult():
    m = Model("tower_catapult")
    t = _battlement(m, _tower_body(m, square=True))
    m.box((0.56, 0.60, 0.12), (0, 0, t + 0.06), "wood_dk")
    for s in (-1, 1):
        m.box((0.08, 0.10, 0.40), (s * 0.22, 0.05, t + 0.30), "wood")
    m.box((0.52, 0.08, 0.08), (0, 0.05, t + 0.46), "wood_dk")
    m.box((0.10, 0.80, 0.08), (0, -0.10, t + 0.56), "wood", rx=-30)
    m.box((0.26, 0.26, 0.10), (0, -0.44, t + 0.78), "wood_dk", rx=-30)
    m.box((0.18, 0.18, 0.18), (0, -0.46, t + 0.90), "rock_dk", rz=20, rx=15)
    return m


def tower_lightning():
    m = Model("tower_lightning")
    t = _battlement(m, _tower_body(m, square=True))
    m.box((0.30, 0.30, 0.40), (0, 0, t + 0.20), "iron")
    m.box((0.48, 0.48, 0.08), (0, 0, t + 0.36), "gold")
    m.box((0.36, 0.36, 0.36), (0, 0, t + 0.60), "bolt", rz=45, rx=35, ry=30)
    m.box((0.18, 0.18, 0.18), (0, 0, t + 0.60), "white", rz=45, rx=35, ry=30)
    return m


def tower_treasury():
    m = Model("tower_treasury")
    t = _tower_body(m, square=True)
    m.box((1.25, 1.25, 0.12), (0, 0, t + 0.06), "gold_dk")
    t = _roof(m, t + 0.12, "gold", "gold_dk")
    # 앞에 금화 자루
    m.box((0.36, 0.30, 0.30), (0.42, -0.70, 0.40), "wood")
    m.box((0.20, 0.18, 0.10), (0.42, -0.70, 0.60), "wood_dk")
    m.box((0.18, 0.06, 0.18), (0.42, -0.86, 0.40), "gold", bevel=0.02)
    for dx, dy, dz in ((-0.35, -0.75, 0.30), (-0.20, -0.78, 0.30), (-0.28, -0.76, 0.40)):
        m.box((0.16, 0.16, 0.06), (dx, dy, dz), "gold", bevel=0.02)
    return m


# ───────── 건물 ─────────
def _gable(m, W, D, base, col, col_dk, overhang=0.30, steps=5):
    widths = [D + 0.40 - i * (D + 0.4) / steps for i in range(steps)]
    for i, w in enumerate(widths):
        m.box((W + overhang, w, 0.16), (0, 0, base + 0.08 + i * 0.15), col if i % 2 == 0 else col_dk)
    return base + steps * 0.15


def _walls(m, W, D, H, z0=0.10, cx=0.0, wall="wall", post="wood"):
    m.box((W, D, H), (cx, 0, z0 + H / 2), wall)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((0.12, 0.12, H), (cx + sx * (W / 2 - 0.02), sy * (D / 2 - 0.02), z0 + H / 2), post)
    m.box((W + 0.04, D + 0.04, 0.08), (cx, 0, z0 + H - 0.02), post)


def _window(m, x, z, D, flowers=True):
    fy = -D / 2 - 0.02
    m.box((0.32, 0.06, 0.30), (x, fy, z), "wood")
    m.box((0.24, 0.07, 0.22), (x, fy, z), "glass")
    if flowers:
        m.box((0.40, 0.12, 0.06), (x, fy - 0.03, z - 0.17), "wood_dk")
        for i, dx in enumerate((-0.10, 0.0, 0.10)):
            m.box((0.07, 0.07, 0.07), (x + dx, fy - 0.04, z - 0.11), "flower" if i % 2 == 0 else "flower_p", bevel=0.02)


def _door(m, x, D, h=0.46):
    fy = -D / 2 - 0.02
    m.box((0.30, 0.06, h), (x, fy, 0.10 + h / 2), "wood_dk")
    m.box((0.05, 0.03, 0.05), (x + 0.08, fy - 0.03, 0.10 + h * 0.5), "gold", bevel=0.01)


def house_1():
    m = Model("house_1")
    W, D, H = 1.10, 1.00, 0.80
    m.box((W + 0.1, D + 0.1, 0.10), (0, 0, 0.05), "stone_dk")
    _walls(m, W, D, H)
    _door(m, -0.22, D)
    _window(m, 0.24, 0.55, D)
    for s in (-1, 1):
        m.box((0.06, 0.30, 0.28), (s * (W / 2 + 0.02), 0, 0.55), "wood")
        m.box((0.07, 0.22, 0.20), (s * (W / 2 + 0.02), 0, 0.55), "glass")
    top = _gable(m, W, D, 0.10 + H, "roof", "roof_dk")
    m.box((0.20, 0.20, 0.45), (0.30, 0.20, 0.10 + H + 0.45), "stone_dk")
    m.box((0.26, 0.26, 0.07), (0.30, 0.20, 0.10 + H + 0.68), "stone")
    return m


def house_2():
    m = Model("house_2")
    W, D, H = 1.90, 1.05, 0.80
    m.box((W + 0.1, D + 0.1, 0.10), (0, 0, 0.05), "stone_dk")
    _walls(m, W, D, H, wall="wall")
    m.box((0.10, 0.10, H), (0, -D / 2 - 0.01, 0.10 + H / 2), "wood")
    _door(m, -0.45, D)
    _window(m, 0.45, 0.55, D)
    _window(m, -0.05 - 0.6, 0.55, D, flowers=False) if False else None
    for s in (-1, 1):
        m.box((0.06, 0.30, 0.28), (s * (W / 2 + 0.02), 0, 0.55), "wood")
        m.box((0.07, 0.22, 0.20), (s * (W / 2 + 0.02), 0, 0.55), "glass")
    _gable(m, W, D, 0.10 + H, "roof_b", "roof_b_dk")
    m.box((0.20, 0.20, 0.45), (-0.55, 0.20, 0.10 + H + 0.45), "stone_dk")
    m.box((0.26, 0.26, 0.07), (-0.55, 0.20, 0.10 + H + 0.68), "stone")
    # 옆 장작더미
    for i in range(3):
        m.box((0.16, 0.40, 0.14), (W / 2 + 0.16, -0.1, 0.17 + i * 0.13), "wood" if i % 2 else "wood_dk")
    return m


def house_3():
    """2층 여관"""
    m = Model("house_3")
    W, D = 1.80, 1.15
    m.box((W + 0.1, D + 0.1, 0.10), (0, 0, 0.05), "stone_dk")
    m.box((W, D, 0.75), (0, 0, 0.10 + 0.375), "stone")                         # 1층 돌
    _walls(m, W + 0.12, D + 0.12, 0.75, z0=0.85)                               # 2층 나무 (조금 튀어나옴)
    _door(m, 0.0, D, h=0.50)
    m.box((0.60, 0.30, 0.06), (0, -D / 2 - 0.15, 0.68), "roof_dk")            # 문 위 차양
    for x in (-0.55, 0.55):
        _window(m, x, 0.45, D, flowers=False)
        _window(m, x, 1.25, D + 0.12)
    m.box((0.06, 0.24, 0.30), (0, -D / 2 - 0.10, 1.30), "wood_dk")             # 간판
    m.box((0.30, 0.04, 0.22), (0.12, -D / 2 - 0.20, 1.22), "wood")
    m.box((0.12, 0.02, 0.10), (0.12, -D / 2 - 0.225, 1.22), "gold", bevel=0.01)
    _gable(m, W + 0.12, D + 0.12, 1.60, "roof", "roof_dk", steps=6)
    m.box((0.22, 0.22, 0.55), (0.55, 0.25, 2.05), "stone_dk")
    m.box((0.28, 0.28, 0.07), (0.55, 0.25, 2.33), "stone")
    return m


def barracks():
    """병영: 통나무 담 + 파란 지붕 막사 + 깃발 + 방패"""
    m = Model("barracks")
    W, D = 1.60, 1.30
    m.box((W + 0.1, D + 0.1, 0.10), (0, 0, 0.05), "stone_dk")
    _walls(m, W, D, 0.85, wall="wood", post="wood_dk")
    for k in range(5):   # 통나무 무늬
        m.box((W + 0.02, D + 0.02, 0.04), (0, 0, 0.22 + k * 0.16), "wood_dk", bevel=0.01)
    fy = -D / 2 - 0.02
    m.box((0.46, 0.06, 0.56), (0, fy, 0.38), "eye")      # 큰 문 (어둠)
    m.box((0.56, 0.08, 0.08), (0, fy - 0.01, 0.68), "wood_dk")
    for s in (-1, 1):   # 방패 둘
        m.box((0.26, 0.05, 0.30), (s * 0.55, fy - 0.02, 0.58), "blue")
        m.box((0.10, 0.06, 0.10), (s * 0.55, fy - 0.04, 0.60), "silver", bevel=0.015)
    top = _gable(m, W, D, 0.95, "roof_b", "roof_b_dk", steps=5)
    m.box((0.06, 0.06, 1.10), (0.62, 0.40, 1.50), "wood_dk")    # 깃대
    m.box((0.46, 0.04, 0.28), (0.84, 0.40, 1.88), "blue")
    m.box((0.10, 0.10, 0.10), (0.62, 0.40, 2.08), "gold")
    return m


def hall():
    """마을 회관: 가운데 큰 성채(파란 지붕) + 양옆 둥근 탑 + 성문 + 깃발. 폭 약 3 → 게임에서 HALL_WIDTH로 키운다"""
    m = Model("hall")
    m.box((3.0, 2.0, 0.14), (0, 0, 0.07), "stone_dk")
    # 가운데 성채
    W, D, H = 1.50, 1.30, 1.30
    m.box((W, D, H), (0, 0, 0.14 + H / 2), "stone")
    m.box((W + 0.06, D + 0.06, 0.10), (0, 0, 0.14 + H * 0.5), "stone_dk")
    rnd = random.Random(7)
    for k in range(14):
        x = rnd.uniform(-0.6, 0.6)
        z = rnd.uniform(0.35, 1.3)
        m.box((0.22, 0.04, 0.12), (x, -D / 2 - 0.015, z), rnd.choice(("stone_lt", "stone_dk")), bevel=0.012)
    fy = -D / 2 - 0.02
    m.box((0.56, 0.08, 0.70), (0, fy, 0.14 + 0.35), "wood_dk")   # 성문
    m.box((0.62, 0.10, 0.10), (0, fy - 0.01, 0.86), "stone_lt")
    for x in (-0.12, 0.12):
        m.box((0.04, 0.03, 0.60), (x, fy - 0.04, 0.45), "iron", bevel=0.01)
    m.box((0.48, 0.05, 0.40), (0, fy - 0.01, 1.15), "blue")          # 큰 깃발
    m.box((0.18, 0.04, 0.18), (0, fy - 0.04, 1.15), "gold", rz=0, bevel=0.02)
    for x in (-0.50, 0.50):
        m.box((0.18, 0.06, 0.24), (x, fy, 1.10), "glass")
    by = D / 2 + 0.02   # 뒤쪽(게임 카메라 쪽에서 보이는 면): 창문 셋 + 깃발 둘 + 돌 무늬
    for x in (-0.50, 0.0, 0.50):
        m.box((0.18, 0.06, 0.26), (x, by, 0.95), "glass")
        m.box((0.24, 0.07, 0.05), (x, by + 0.01, 0.80), "stone_dk")
    for x in (-0.35, 0.35):
        m.box((0.26, 0.05, 0.46), (x, by + 0.01, 0.48), "blue")
        m.box((0.12, 0.04, 0.12), (x, by + 0.03, 0.50), "gold", bevel=0.02)
    for k in range(10):
        m.box((0.22, 0.04, 0.12), (rnd.uniform(-0.6, 0.6), by - 0.005, rnd.uniform(0.25, 1.3)), rnd.choice(("stone_lt", "stone_dk")), bevel=0.012)
    top = 0.14 + H
    m.box((W + 0.15, D + 0.15, 0.14), (0, 0, top + 0.07), "stone_lt")
    z = top + 0.14
    for i, s in enumerate((1.50, 1.20, 0.90, 0.60, 0.30)):   # 계단 지붕
        m.box((s, s * 0.85, 0.22), (0, 0, z + 0.11), "roof_b" if i % 2 == 0 else "roof_b_dk")
        z += 0.20
    m.box((0.06, 0.06, 0.50), (0, 0, z + 0.25), "wood_dk")
    m.box((0.40, 0.04, 0.24), (0.22, 0, z + 0.38), "blue")
    m.box((0.12, 0.12, 0.12), (0, 0, z + 0.53), "gold")
    # 양옆 탑
    for sx in (-1, 1):
        cx = sx * 1.12
        TH = 1.65
        m.box((0.78, 0.78, TH), (cx, 0.05, 0.14 + TH / 2), "stone")
        m.box((0.84, 0.84, 0.10), (cx, 0.05, 0.14 + TH * 0.45), "stone_dk")
        m.box((0.16, 0.05, 0.22), (cx, -0.36, 1.10), "glass")
        m.box((0.16, 0.05, 0.22), (cx, 0.46, 1.10), "glass")
        m.box((0.16, 0.05, 0.22), (cx, 0.46, 0.60), "glass")
        t = 0.14 + TH
        m.box((0.92, 0.92, 0.12), (cx, 0.05, t + 0.06), "stone")
        zz = t + 0.12
        for i, s in enumerate((0.92, 0.70, 0.48, 0.26)):
            m.box((s, s, 0.24), (cx, 0.05, zz + 0.12), "roof_b" if i % 2 == 0 else "roof_b_dk")
            zz += 0.22
        m.box((0.10, 0.10, 0.18), (cx, 0.05, zz + 0.09), "gold")
    # 앞 계단
    m.box((0.80, 0.30, 0.07), (0, -D / 2 - 0.22, 0.10), "stone_lt")
    return m


# ───────── 울타리 조각 (길이 1, x 방향) ─────────
def fence_wood():
    m = Model("fence_wood")
    m.box((0.14, 0.14, 0.70), (-0.43, 0, 0.35), "wood_dk")
    m.box((0.12, 0.12, 0.08), (-0.43, 0, 0.73), "wood")
    for z in (0.28, 0.54):
        m.box((1.00, 0.08, 0.10), (0, 0, z), "wood")
    return m


def wall_half():
    m = Model("wall_half")
    m.box((1.00, 0.50, 0.55), (0, 0, 0.275), "stone")
    m.box((1.00, 0.56, 0.10), (0, 0, 0.60), "stone_lt")
    m.box((0.40, 0.04, 0.12), (-0.2, -0.26, 0.20), "stone_dk", bevel=0.012)
    m.box((0.30, 0.04, 0.12), (0.25, -0.26, 0.38), "stone_lt", bevel=0.012)
    return m


def wall_gold():
    m = Model("wall_gold")
    m.box((1.00, 0.56, 0.85), (0, 0, 0.425), "stone")
    m.box((1.00, 0.62, 0.10), (0, 0, 0.90), "gold_dk")
    for x in (-0.3, 0.2):
        m.box((0.26, 0.30, 0.22), (x, 0, 1.06), "stone_lt")
    m.box((0.30, 0.04, 0.12), (-0.2, -0.29, 0.30), "stone_dk", bevel=0.012)
    return m


# ───────── 자연물 ─────────
def tree_round(seed=1, big=True):
    m = Model("tree_round")
    rnd = random.Random(seed)
    th = 0.55 if big else 0.35
    m.box((0.24, 0.24, th), (0, 0, th / 2), "bark")
    m.box((0.10, 0.10, 0.18), (0.13, 0, th * 0.6), "bark", ry=-35, bevel=0.02)
    c = 0.95 if big else 0.70
    m.box((c, c, c * 0.85), (0, 0, th + c * 0.4), "leaf")
    m.box((c * 0.68, c * 0.68, c * 0.6), (rnd.uniform(-.08, .08), rnd.uniform(-.08, .08), th + c * 0.95), "leaf_lt")
    for k in range(3):
        a = rnd.uniform(0, 6.28)
        s = rnd.uniform(0.28, 0.38) * c
        m.box((s, s, s), (math.cos(a) * c * 0.48, math.sin(a) * c * 0.48, th + rnd.uniform(0.15, 0.6) * c), "leaf_dk")
    if big:
        for k in range(2):
            a = rnd.uniform(3.6, 5.8)
            m.box((0.08, 0.08, 0.08), (math.cos(a) * c * 0.51, math.sin(a) * c * 0.51, th + c * 0.5), "ruby", bevel=0.02)
    return m


def tree_tall():
    """키 큰 나무: 잎 덩어리 셋을 위로 쌓음"""
    m = Model("tree_tall")
    m.box((0.22, 0.22, 0.70), (0, 0, 0.35), "bark")
    for i, (s, z, dx) in enumerate(((0.80, 0.85, 0.0), (0.66, 1.35, 0.06), (0.44, 1.75, -0.04))):
        m.box((s, s, s * 0.8), (dx, 0, z), "leaf_dk" if i == 0 else ("leaf" if i == 1 else "leaf_lt"))
    m.box((0.26, 0.26, 0.26), (0.36, -0.1, 0.95), "leaf_dk")
    return m


def pine():
    m = Model("pine")
    m.box((0.22, 0.22, 0.40), (0, 0, 0.20), "bark")
    z = 0.35
    for i, w in enumerate((1.00, 0.76, 0.52, 0.28)):
        m.box((w, w, 0.30), (0, 0, z + 0.15), "pine" if i % 2 == 0 else "pine_lt", rz=(i % 2) * 12)
        z += 0.27
    return m


def bush():
    """작은 나무 무리 (덤불)"""
    m = Model("bush")
    m.box((0.12, 0.12, 0.25), (-0.25, 0, 0.12), "bark")
    m.box((0.55, 0.55, 0.45), (-0.25, 0, 0.45), "leaf")
    m.box((0.40, 0.40, 0.36), (0.25, 0.1, 0.25), "leaf_lt")
    m.box((0.30, 0.30, 0.26), (0.10, -0.28, 0.16), "leaf_dk")
    m.box((0.07, 0.07, 0.07), (0.25, -0.11, 0.38), "flower_p", bevel=0.02)
    return m


def rock():
    m = Model("rock")
    m.box((0.60, 0.50, 0.34), (0, 0, 0.17), "rock", rz=10)
    m.box((0.36, 0.32, 0.26), (0.12, 0.05, 0.42), "rock_dk", rz=-15)
    m.box((0.24, 0.22, 0.16), (-0.33, -0.15, 0.08), "rock_dk", rz=30)
    m.box((0.14, 0.04, 0.10), (-0.05, -0.27, 0.22), "leaf_dk", bevel=0.01)
    return m


def coin():
    """코인: 둥근 금화 (세운 상태, 앞면 -Y). 게임이 눕혀 돌린다.
    v0.11.1 (준기님 "코인 동그랗게"): 둥근 네모 → 납작한 원기둥(둘레 16칸, 앞뒤 테두리 둥글림).
    v0.12.2 (준기님 "안쪽 원 필요 없음"): 가운데 도톰한 원을 뺐다. 면의 왕관은 게임 셰이더(COIN_SHADER)가 칠한다.
    수백 개를 그리므로 삼각형을 아낀다(옛 둥근 네모 88개, 원 두 개 184개). 20칸 + 어두운 금 테를 넣으면 388개라 뺐다"""
    m = Model("coin")
    m.cyl((1.0, 0.22, 1.0), (0, 0, 0.5), "gold", seg=16, bevel=0.08)
    return m


def grass_tuft():
    """풀 한 무더기 (땅에 흩뿌리는 작은 장식)"""
    m = Model("grass_tuft")
    for (x, y, h, c) in ((-0.10, 0.02, 0.22, "leaf"), (0.0, -0.04, 0.30, "leaf_lt"), (0.10, 0.03, 0.20, "leaf_dk"), (0.05, 0.10, 0.16, "leaf")):
        m.box((0.07, 0.07, h), (x, y, h / 2), c, bevel=0.015)
    return m


def flowers():
    m = Model("flowers")
    for (x, y, h, c) in ((-0.12, 0.0, 0.20, "flower"), (0.08, -0.06, 0.26, "flower_p"), (0.10, 0.12, 0.16, "white")):
        m.box((0.03, 0.03, h), (x, y, h / 2), "leaf_dk", bevel=0.0)
        m.box((0.10, 0.10, 0.07), (x, y, h + 0.02), c, bevel=0.02)
        m.box((0.04, 0.04, 0.04), (x, y - 0.035, h + 0.03), "gold", bevel=0.01)
    m.box((0.10, 0.06, 0.06), (-0.02, 0.0, 0.04), "leaf", bevel=0.015)
    return m


def mushroom():
    m = Model("mushroom")
    m.box((0.08, 0.08, 0.14), (0, 0, 0.07), "white", bevel=0.02)
    m.box((0.22, 0.22, 0.09), (0, 0, 0.17), "red", bevel=0.03)
    m.box((0.04, 0.02, 0.04), (0.05, -0.11, 0.18), "white", bevel=0.01)
    m.box((0.06, 0.06, 0.09), (0.13, 0.06, 0.045), "white", bevel=0.015)
    m.box((0.13, 0.13, 0.06), (0.13, 0.06, 0.11), "red", bevel=0.02)
    return m


def curb():
    """흙길 가장자리 연석 하나 (길이 0.56, 길 방향 = -Y/+Y)"""
    m = Model("curb")
    m.box((0.24, 0.52, 0.14), (0, 0, 0.07), "stone_lt", bevel=0.03)
    return m


ALL = {"grass_tuft": grass_tuft, "flowers": flowers, "mushroom": mushroom, "curb": curb,
    
    "king": king, "knight": knight, "boss": boss, "minion": minion, "soldier": soldier,
    "tower_arrow": tower_arrow, "tower_cannon": tower_cannon, "tower_fire": tower_fire, "tower_frost": tower_frost,
    "tower_catapult": tower_catapult, "tower_lightning": tower_lightning, "tower_treasury": tower_treasury,
    "house_1": house_1, "house_2": house_2, "house_3": house_3, "barracks": barracks, "hall": hall,
    "fence_wood": fence_wood, "wall_half": wall_half, "wall_gold": wall_gold,
    "tree_round": tree_round, "tree_tall": tree_tall, "pine": pine, "bush": bush, "rock": rock, "coin": coin,
}


# 스토어 그림·앱 아이콘용 코인 (v0.12.3, 시안 F): 게임 coin + 앞뒤 면에 새긴 선 왕관.
# 게임(art/block/coin.glb)은 왕관을 셰이더(COIN_SHADER)로 칠하므로 이 모형은 내보내지 않는다(ALL에 없음, icon.py만 씀).
# 꼭짓점은 game_base.gd COIN_CROWN(코인 반지름 1, 위가 -)과 같다. 선 굵기 반지름의 0.14, 오른쪽 아래 밝은 턱 0.035.
CROWN_F = [(-0.570, 0.475), (-0.645, -0.284), (-0.285, 0.058), (0.0, -0.474), (0.285, 0.058), (0.645, -0.284), (0.570, 0.475)]
PAL["crown_dk"] = (0.70, 0.40, 0.06)
PAL["crown_hi"] = (1.00, 0.86, 0.44)


def coin_icon():
    m = coin()
    m.name = "coin_icon"
    R, cz, w = 0.5, 0.5, 0.14 * 0.5
    for side in (-1, 1):   # -1 = 앞면(-Y), 1 = 뒷면(+Y). 뒷면은 좌우를 뒤집어 보는 사람 기준으로 같게
        for color, off, lift in (("crown_hi", (0.035, 0.035), 0.004), ("crown_dk", (0.0, 0.0), 0.008)):
            pts = [(side * -1 * (x + off[0]) * R if side == 1 else (x + off[0]) * R, cz - (y + off[1]) * R) for x, y in CROWN_F]
            y0 = side * (0.11 + lift / 2)
            for i in range(len(pts)):
                (x1, z1), (x2, z2) = pts[i], pts[(i + 1) % len(pts)]
                L = math.hypot(x2 - x1, z2 - z1)
                m.box((L, lift + 0.002, w), ((x1 + x2) / 2, y0, (z1 + z2) / 2), color, ry=-math.degrees(math.atan2(z2 - z1, x2 - x1)), bevel=0)
                m.cyl((w, lift + 0.002, w), (x1, y0, z1), color, seg=12, bevel=0)
    return m
