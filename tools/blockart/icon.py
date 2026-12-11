"""앱 아이콘 렌더: python icon.py <variant> <out.png> [transparent]"""
import sys, os, math
sys.path.insert(0, "/home/user/coin-castle/tools/blockart")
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
    ob = M.ALL[name]().build(loc); ob.rotation_euler.z = math.radians(rz); ob.scale = (s, s, s); return ob
if not trans:
    M.Model("g").box((40, 40, 0.3), (0, 10, -0.15), "grass_g", bevel=0).build()
def flat(loc, s=0.28, rz=0):
    c = put("coin", loc, rz, s); c.rotation_euler = (math.radians(90), 0, math.radians(rz)); return c
if var == "A":   # 왕 + 옆에 세운 큰 코인 + 바닥 코인 + 뒤에 탑
    put("hall", (-0.2, 2.6, 0), 20, 0.55)
    put("king", (-0.05, 0, 0), 12, 1.0)
    put("coin", (0.62, -0.05, 0), -25, 0.62)
    for i, (x, y, z) in enumerate([(0.35, -0.55, 0.0), (0.35, -0.55, 0.085), (0.35, -0.55, 0.17), (-0.5, -0.5, 0), (0.85, -0.5, 0), (-0.15, -0.75, 0)]):
        flat((x, y, z + 0.0), 0.28, i * 41)
    target = Vector((0.05, 0.1, 0.62)); cam_loc = (0.9, -3.4, 1.55); lens = 45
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
sc.render.resolution_x = sc.render.resolution_y = 1024
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
