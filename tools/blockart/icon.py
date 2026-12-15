"""앱 아이콘 렌더: python icon.py <variant> <out.png> [transparent]"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))   # PC(Windows)·클라우드 어디서나
import bpy
from mathutils import Vector
import models as M
var, out = sys.argv[-2], sys.argv[-1]
trans = os.environ.get("TRANS") == "1"
M.reset_scene()
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 48; sc.cycles.use_denoising = True
sc.view_settings.view_transform = "Standard"
sc.render.film_transparent = trans
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.72, 0.95, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
sun = bpy.data.lights.new("sun", "SUN"); sun.energy = 3.4; sun.angle = math.radians(10)
so = bpy.data.objects.new("sun", sun); so.rotation_euler = (math.radians(45), 0, math.radians(-40)); sc.collection.objects.link(so)
M.PAL["grass_g"] = (0.42, 0.75, 0.30)
M.PAL["tint"] = (0.30, 0.45, 0.85); M.PAL["tint_dk"] = (0.18, 0.28, 0.60)
def put(name, loc, rz=0, s=1.0):
    fn = M.coin_icon if name == "coin" else M.ALL[name]   # v0.12.3: 그림 속 코인은 새긴 선 왕관 코인
    ob = fn().build(loc); ob.rotation_euler.z = math.radians(rz); ob.scale = (s, s, s); return ob
if not trans:
    M.Model("g").box((40, 40, 0.3), (0, 10, -0.15), "grass_g", bevel=0).build()
def flat(loc, s=0.28, rz=0):
    c = put("coin", loc, rz, s); c.rotation_euler = (math.radians(90), 0, math.radians(rz)); return c
if var == "A":   # 왕 + 옆에 세운 큰 코인 + 바닥 코인 + 뒤 왼쪽 회관
    put("hall", (-1.25, 2.0, 0), 25, 0.55)
    if os.environ.get("CLOUDS") == "1":   # 블록 구름 (아이콘에만)
        M.PAL["cloud"] = (0.97, 0.98, 1.0)
        def cloud(cx, cy, cz, k):
            m = M.Model("cloud")
            for dx, dz, w, h in [(0, 0, 1.3, 0.30), (-0.2, 0.2, 0.55, 0.3), (0.25, 0.14, 0.5, 0.28)]:
                m.box((w * k, 0.35 * k, h * k), (cx + dx * k, cy - abs(dz) * 0.3 * k, cz + dz * k), "cloud", bevel=0.05)
            ob = m.build()
            for o in [ob] + list(ob.children_recursive):
                o.visible_shadow = False
        for c in [(-1.9, 6.0, 3.05, 1.3), (1.6, 6.5, 3.35, 1.1), (-0.2, 7.0, 3.6, 0.8)]:
            cloud(*c)
    if os.environ.get("TOWER") == "1":
        put("tower_arrow", (0.95, 2.3, 0), -20, 0.85)
    put("king", (0.15, 0, 0), 10, 1.0)
    put("coin", (0.78, -0.05, 0), -25, 0.62)
    for i, (x, y, z) in enumerate([(0.5, -0.55, 0.0), (0.5, -0.55, 0.085), (0.5, -0.55, 0.17), (-0.35, -0.5, 0), (0.98, -0.5, 0), (0.05, -0.72, 0)]):
        flat((x, y, z), 0.28, i * 41)
    target = Vector(tuple(float(v) for v in os.environ.get("TGT", "-0.05,0.3,0.78").split(","))); cam_loc = (0.75, -2.9, float(os.environ.get("CAMZ", 1.5))); lens = float(os.environ.get("LENS", 40))
elif var == "F":   # 스토어 대표 그래픽 1024x500: 왼쪽에 왕·코인, 뒤에 회관·탑, 오른쪽은 제목 자리
    put("hall", (-2.3, 3.2, 0), 25, 0.6)
    put("tower_arrow", (-0.2, 3.6, 0), -15, 0.8)
    put("tower_cannon", (2.6, 3.0, 0), -25, 0.8)
    put("king", (-1.0, 0, 0), 18, 1.0)
    put("coin", (-0.4, -0.05, 0), -25, 0.62)
    for i, (x, y, z) in enumerate([(-0.65, -0.55, 0.0), (-0.65, -0.55, 0.085), (-1.5, -0.5, 0), (-0.15, -0.5, 0), (-1.1, -0.75, 0), (0.3, -0.2, 0), (0.7, -0.6, 0)]):
        flat((x, y, z), 0.28, i * 41)
    M.PAL["cloud"] = (0.97, 0.98, 1.0)
    for cx, cy, cz, k in [(-2.6, 9, 3.9, 1.5), (0.9, 10, 4.3, 1.2), (3.6, 9, 3.6, 1.4), (5.6, 11, 4.6, 1.0)]:
        m = M.Model("cloud")
        for dx, dz, w, h in [(0, 0, 1.3, 0.30), (-0.2, 0.2, 0.55, 0.3), (0.25, 0.14, 0.5, 0.28)]:
            m.box((w * k, 0.35 * k, h * k), (cx + dx * k, cy - abs(dz) * 0.3 * k, cz + dz * k), "cloud", bevel=0.05)
        ob = m.build()
        for o in [ob] + list(ob.children_recursive):
            o.visible_shadow = False
    target = Vector((0.3, 0.6, 0.95)); cam_loc = (0.6, -3.6, 1.05); lens = 30
else:            # 왕 얼굴 가까이 + 큰 코인을 들고
    put("king", (0, 0, 0), 12, 1.0)
    put("coin", (0.5, -0.1, 0.05), -25, 0.7)
    for i, (x, y) in enumerate([(-0.35, -0.45), (0.2, -0.55), (0.0, -0.45)]):
        flat((x, y, 0), 0.28, i * 50)
    target = Vector((0.12, 0, 0.75)); cam_loc = (0.6, -2.4, 1.25); lens = 50
cam = bpy.data.cameras.new("c"); cam.lens = lens
co = bpy.data.objects.new("c", cam); co.location = cam_loc
co.rotation_euler = (target - Vector(co.location)).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(co); sc.camera = co
sc.render.resolution_x = int(os.environ.get("RX", 1024)); sc.render.resolution_y = int(os.environ.get("RY", 1024))
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
