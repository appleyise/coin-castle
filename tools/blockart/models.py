"""블록 느낌 귀여운 모형 시안 (Blender 5, bpy).
모든 모형은 상자(모서리 둥글림)만으로 만든다. 발/바닥 가운데가 원점, 앞이 Blender -Y (glTF/Godot +Z).
STYLE['bevel'] 로 둥근 장난감(A) / 각진 복셀(B)을 바꾼다.
"""
import bpy, bmesh, math, random
from mathutils import Vector, Matrix

STYLE = {"bevel": 0.035}

# ── 색 (sRGB) ──
PAL = {
    "skin": (1.00, 0.80, 0.64), "cheek": (1.00, 0.55, 0.55), "eye": (0.10, 0.08, 0.12),
    "white": (0.97, 0.96, 0.92), "gold": (1.00, 0.76, 0.18), "gold_dk": (0.85, 0.55, 0.10),
    "ruby": (0.90, 0.15, 0.25), "sapph": (0.25, 0.55, 1.00),
    "blue": (0.20, 0.42, 0.88), "blue_dk": (0.13, 0.22, 0.52), "navy": (0.14, 0.16, 0.30),
    "purple": (0.50, 0.25, 0.70),
    "red": (0.86, 0.14, 0.20), "red_dk": (0.55, 0.06, 0.12), "goblin": (0.55, 0.78, 0.36),
    "horn": (0.98, 0.92, 0.78), "wood": (0.60, 0.40, 0.24), "wood_dk": (0.40, 0.25, 0.15),
    "wall": (0.98, 0.90, 0.74), "roof": (0.90, 0.38, 0.28), "roof_dk": (0.72, 0.26, 0.20),
    "glass": (0.55, 0.85, 1.00), "stone": (0.76, 0.74, 0.78), "stone_dk": (0.52, 0.52, 0.60),
    "stone_lt": (0.88, 0.86, 0.88),
    "leaf": (0.42, 0.72, 0.30), "leaf_lt": (0.62, 0.84, 0.36), "leaf_dk": (0.26, 0.56, 0.30), "pine": (0.16, 0.46, 0.34), "pine_lt": (0.24, 0.58, 0.40),
    "bark": (0.55, 0.36, 0.22), "rock": (0.66, 0.68, 0.74), "rock_dk": (0.52, 0.54, 0.62),
    "flower": (1.00, 0.85, 0.30),
}

_mats = {}
def mat(name):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    r, g, bl = PAL[name]
    lin = lambda c: c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    b.inputs["Base Color"].default_value = (lin(r), lin(g), lin(bl), 1)
    b.inputs["Roughness"].default_value = 0.55
    if name in ("gold", "gold_dk"):
        b.inputs["Metallic"].default_value = 0.35
        b.inputs["Roughness"].default_value = 0.35
    if name in ("glass", "ruby", "sapph", "eye"):
        b.inputs["Roughness"].default_value = 0.2
    m.diffuse_color = (lin(r), lin(g), lin(bl), 1)
    _mats[name] = m
    return m


class Model:
    """상자들을 모아 한 메시로 만든다."""
    def __init__(self, name):
        self.name = name
        self.boxes = []   # (size, loc, color, rot_z_deg, rot_x_deg, bevel)

    def box(self, size, loc, color, rz=0.0, rx=0.0, ry=0.0, bevel=None):
        """size = (가로 x, 깊이 y, 높이 z), loc = 상자 가운데"""
        self.boxes.append((size, loc, color, rz, rx, ry, bevel))
        return self

    def build(self, at=(0, 0, 0)):
        me = bpy.data.meshes.new(self.name)
        bm = bmesh.new()
        colors = []
        for size, loc, color, rz, rx, ry, bevel in self.boxes:
            if color not in colors:
                colors.append(color)
            mi = colors.index(color)
            sub = bmesh.new()
            bmesh.ops.create_cube(sub, size=1.0)
            bmesh.ops.scale(sub, vec=Vector(size), verts=sub.verts)
            bw = STYLE["bevel"] if bevel is None else bevel
            bw = min(bw, min(size) * 0.3)
            if bw > 0.001:
                bmesh.ops.bevel(sub, geom=list(sub.edges) + list(sub.verts), offset=bw, segments=2,
                                profile=0.5, affect="EDGES", clamp_overlap=True)
            rot = (Matrix.Rotation(math.radians(rz), 4, "Z") @ Matrix.Rotation(math.radians(ry), 4, "Y")
                   @ Matrix.Rotation(math.radians(rx), 4, "X"))
            bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(loc)) @ rot, verts=sub.verts)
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
        ob = bpy.data.objects.new(self.name, me)
        ob.location = at
        bpy.context.scene.collection.objects.link(ob)
        return ob


# ───────── 캐릭터 공통: 큰 머리(키의 거의 절반), 짧은 몸, 짧은 다리 ─────────
def _face(m, z, w=0.56, d=0.50, eye_gap=0.12, angry=False, eye_col="eye"):
    fy = -d / 2 - 0.004
    for s in (-1, 1):
        m.box((0.075, 0.03, 0.12), (s * eye_gap, fy, z + 0.01), eye_col, bevel=0.02)
        m.box((0.03, 0.01, 0.035), (s * eye_gap + 0.015, fy - 0.016, z + 0.04), "white", bevel=0.0)
        m.box((0.09, 0.015, 0.05), (s * (eye_gap + 0.08), fy, z - 0.07), "cheek", bevel=0.01)
        if angry:
            m.box((0.12, 0.03, 0.035), (s * (eye_gap + 0.005), fy - 0.005, z + 0.10), "eye", ry=-s * 20, bevel=0.0)


def king():
    m = Model("king")
    for s in (-1, 1):   # 다리·신발
        m.box((0.16, 0.18, 0.16), (s * 0.1, 0, 0.12), "navy")
        m.box((0.17, 0.22, 0.07), (s * 0.1, -0.02, 0.035), "wood_dk")
    m.box((0.46, 0.34, 0.34), (0, 0, 0.36), "blue")             # 몸(옷)
    m.box((0.48, 0.36, 0.06), (0, 0, 0.27), "gold")             # 허리띠
    m.box((0.07, 0.02, 0.05), (0, -0.19, 0.27), "ruby", bevel=0.01)
    m.box((0.52, 0.40, 0.09), (0, 0, 0.55), "white")            # 털 깃
    for s in (-1, 1):   # 팔·손
        m.box((0.13, 0.16, 0.26), (s * 0.30, 0, 0.42), "blue")
        m.box((0.12, 0.13, 0.11), (s * 0.30, -0.01, 0.25), "skin")
    m.box((0.50, 0.07, 0.48), (0, 0.21, 0.36), "purple", rx=-6)   # 망토
    m.box((0.54, 0.09, 0.08), (0, 0.22, 0.58), "white")
    hz = 0.84   # 머리
    m.box((0.58, 0.50, 0.50), (0, 0, hz), "skin")
    m.box((0.60, 0.52, 0.12), (0, 0.0, hz + 0.25), "wood")      # 머리카락 띠
    m.box((0.60, 0.20, 0.30), (0, 0.17, hz + 0.08), "wood")
    _face(m, hz - 0.02)
    # 왕관: 띠 + 뾰족 5개 + 보석
    cz = hz + 0.36
    m.box((0.50, 0.44, 0.12), (0, 0, cz), "gold")
    for x, h in ((-0.2, 0.12), (-0.1, 0.16), (0.0, 0.2), (0.1, 0.16), (0.2, 0.12)):
        m.box((0.08, 0.08, h), (x, -0.18, cz + 0.06 + h / 2), "gold", bevel=0.015)
    for x in (-0.2, 0.2):
        m.box((0.08, 0.36, 0.12), (x, 0.03, cz + 0.12), "gold", bevel=0.015)
    m.box((0.08, 0.03, 0.07), (0, -0.23, cz), "ruby", bevel=0.01)
    for x in (-0.15, 0.15):
        m.box((0.05, 0.03, 0.05), (x, -0.23, cz), "sapph", bevel=0.01)
    # 홀
    m.box((0.05, 0.05, 0.55), (0.30, -0.1, 0.40), "gold_dk", bevel=0.01)
    m.box((0.12, 0.12, 0.12), (0.30, -0.1, 0.70), "gold")
    m.box((0.06, 0.03, 0.06), (0.30, -0.165, 0.70), "sapph", bevel=0.01)
    return m


def minion(tint="red", tint_dk="red_dk"):
    """졸병(적): 초록 도깨비 얼굴 + 종류 색 투구·옷 + 흰 뿔 두 개 + 나무 몽둥이. 묶음(MultiMesh)으로 수백 개 그리므로 상자 수 적게"""
    m = Model("minion")
    for s in (-1, 1):
        m.box((0.14, 0.16, 0.14), (s * 0.09, 0, 0.07), "wood_dk")
    m.box((0.38, 0.30, 0.24), (0, 0, 0.26), tint)
    m.box((0.40, 0.32, 0.05), (0, 0, 0.17), tint_dk)
    for s in (-1, 1):
        m.box((0.11, 0.13, 0.18), (s * 0.25, 0, 0.27), "goblin")
    hz = 0.56
    m.box((0.50, 0.44, 0.40), (0, 0, hz), "goblin")
    for s in (-1, 1):   # 귀
        m.box((0.10, 0.06, 0.12), (s * 0.29, 0.02, hz + 0.02), "goblin", ry=s * 20)
    _face(m, hz - 0.03, d=0.44, eye_gap=0.11, angry=True)
    m.box((0.54, 0.48, 0.16), (0, 0, hz + 0.22), tint)          # 투구
    m.box((0.56, 0.12, 0.05), (0, -0.20, hz + 0.15), tint_dk)   # 챙
    for s in (-1, 1):
        m.box((0.08, 0.08, 0.16), (s * 0.18, 0, hz + 0.37), "horn", ry=-s * 18, bevel=0.02)
    m.box((0.08, 0.08, 0.36), (0.27, -0.12, 0.36), "wood", rx=20, bevel=0.02)   # 몽둥이
    m.box((0.14, 0.14, 0.16), (0.27, -0.18, 0.54), "wood_dk", rx=20)
    return m


def house():
    m = Model("house")
    W, D, H = 1.30, 1.10, 0.80
    m.box((W + 0.1, D + 0.1, 0.10), (0, 0, 0.05), "stone_dk")      # 받침
    m.box((W, D, H), (0, 0, 0.10 + H / 2), "wall")
    for sx in (-1, 1):   # 모서리 기둥
        for sy in (-1, 1):
            m.box((0.12, 0.12, H), (sx * (W / 2 - 0.02), sy * (D / 2 - 0.02), 0.10 + H / 2), "wood")
    m.box((W + 0.04, D + 0.04, 0.08), (0, 0, 0.10 + H - 0.02), "wood")
    # 문·창문 (앞 -Y)
    fy = -D / 2 - 0.02
    m.box((0.30, 0.06, 0.46), (-0.28, fy, 0.10 + 0.23), "wood_dk")
    m.box((0.05, 0.03, 0.05), (-0.20, fy - 0.03, 0.34), "gold", bevel=0.01)
    m.box((0.32, 0.06, 0.30), (0.30, fy, 0.55), "wood")
    m.box((0.24, 0.07, 0.22), (0.30, fy, 0.55), "glass")
    m.box((0.40, 0.12, 0.06), (0.30, fy - 0.03, 0.38), "wood_dk")   # 창틀 화분
    for x in (0.20, 0.30, 0.40):
        m.box((0.07, 0.07, 0.07), (x, fy - 0.04, 0.44), "flower", bevel=0.02)
    for s in (-1, 1):   # 옆 창
        m.box((0.06, 0.30, 0.28), (s * (W / 2 + 0.02), 0, 0.55), "wood")
        m.box((0.07, 0.22, 0.20), (s * (W / 2 + 0.02), 0, 0.55), "glass")
    # 계단식 박공지붕 (용마루가 x 방향)
    base = 0.10 + H
    widths = [D + 0.40, D + 0.05, D - 0.30, D - 0.65, D - 0.95]
    for i, w in enumerate(widths):
        m.box((W + 0.30, w, 0.16), (0, 0, base + 0.08 + i * 0.15), "roof" if i % 2 == 0 else "roof_dk")
    m.box((0.20, 0.20, 0.45), (0.38, 0.22, base + 0.45), "stone_dk")   # 굴뚝
    m.box((0.26, 0.26, 0.07), (0.38, 0.22, base + 0.68), "stone")
    return m


def tower():
    """화살탑: 돌 블록 몸통 + 성가퀴 + 파란 깃발 + 블록 쇠뇌"""
    m = Model("tower")
    m.box((1.20, 1.20, 0.25), (0, 0, 0.125), "stone_dk")
    S, H = 0.95, 1.15
    m.box((S, S, H), (0, 0, 0.25 + H / 2), "stone")
    m.box((S + 0.06, S + 0.06, 0.10), (0, 0, 0.78), "stone_dk")   # 가운데 띠
    rnd = random.Random(3)
    for k in range(14):   # 튀어나온 돌 벽돌 (블록 질감)
        face = rnd.choice(((0, -1), (0, 1), (-1, 0), (1, 0)))
        a = rnd.uniform(-0.3, 0.3)
        z = rnd.uniform(0.40, 1.25)
        x = face[0] * (S / 2 + 0.015) + (a if face[0] == 0 else 0)
        y = face[1] * (S / 2 + 0.015) + (a if face[1] == 0 else 0)
        sz = (0.04, 0.22, 0.12) if face[0] else (0.22, 0.04, 0.12)
        m.box(sz, (x, y, z), rnd.choice(("stone_lt", "stone_dk")), bevel=0.012)
    m.box((0.26, 0.06, 0.36), (0, -S / 2 - 0.02, 0.43), "wood_dk")   # 문
    m.box((0.14, 0.04, 0.22), (0, -S / 2 - 0.02, 0.95), "eye")       # 화살 구멍
    top = 0.25 + H
    m.box((1.25, 1.25, 0.18), (0, 0, top + 0.09), "stone_lt")
    for i in range(4):   # 성가퀴 (모서리 + 가운데)
        for j in (-1, 0):
            a = math.radians(90 * i)
            x, y = 0.52 * j, -0.52
            xr, yr = x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)
            m.box((0.22, 0.22, 0.22), (xr, yr, top + 0.29), "stone_lt")
    m.box((0.36, 0.05, 0.50), (0.0, -S / 2 - 0.03, top - 0.30), "blue")        # 깃발
    m.box((0.36, 0.06, 0.08), (0.0, -S / 2 - 0.03, top - 0.06), "gold")
    m.box((0.12, 0.03, 0.12), (0.0, -S / 2 - 0.06, top - 0.32), "gold", rz=45, bevel=0.01)
    # 쇠뇌: 받침 + 몸통 + 활 + 화살
    m.box((0.40, 0.40, 0.14), (0, 0, top + 0.25), "wood_dk")
    m.box((0.16, 0.62, 0.14), (0, -0.04, top + 0.39), "wood")
    m.box((0.78, 0.10, 0.10), (0, -0.30, top + 0.43), "wood_dk")
    for s_ in (-1, 1):
        m.box((0.08, 0.10, 0.08), (s_ * 0.40, -0.24, top + 0.43), "wood_dk")
    m.box((0.06, 0.66, 0.06), (0, -0.18, top + 0.50), "stone_lt", bevel=0.01)
    m.box((0.10, 0.10, 0.10), (0, -0.52, top + 0.50), "stone_dk", rz=45, bevel=0.01)
    return m


def tree(seed=1, big=True):
    m = Model("tree%d" % seed)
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
        for k in range(2):   # 열매 점
            a = rnd.uniform(3.6, 5.8)
            m.box((0.08, 0.08, 0.08), (math.cos(a) * c * 0.51, math.sin(a) * c * 0.51, th + c * 0.5), "ruby", bevel=0.02)
    return m


def rock():
    m = Model("rock")
    m.box((0.60, 0.50, 0.34), (0, 0, 0.17), "rock", rz=10)
    m.box((0.36, 0.32, 0.26), (0.12, 0.05, 0.42), "rock_dk", rz=-15)
    m.box((0.24, 0.22, 0.16), (-0.33, -0.15, 0.08), "rock_dk", rz=30)
    m.box((0.14, 0.04, 0.10), (-0.05, -0.27, 0.22), "leaf_dk", bevel=0.01)   # 이끼
    return m


def pine(seed=1):
    m = Model("pine%d" % seed)
    m.box((0.22, 0.22, 0.40), (0, 0, 0.20), "bark")
    z = 0.35
    for i, w in enumerate((1.00, 0.76, 0.52, 0.28)):
        m.box((w, w, 0.30), (0, 0, z + 0.15), "pine" if i % 2 == 0 else "pine_lt", rz=(i % 2) * 12)
        z += 0.27
    return m


ALL = {"pine": pine, "king": king, "minion": minion, "house": house, "tower": tower, "tree": tree, "rock": rock}
