"""시안 렌더: python render.py <bevel> <out_prefix>
lineup = 모형 6개를 나란히(앞 3/4), scene = 게임 카메라 각도의 작은 판 장면"""
import sys, math, random
sys.path.insert(0, "/home/user/blockart")
import bpy
from mathutils import Vector
import models as M

bevel = float(sys.argv[1])
out = sys.argv[2]
M.STYLE["bevel"] = bevel


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    M._mats.clear()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 48
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "Standard"
    sc.view_settings.look = "None"
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.55, 0.70, 0.85, 1)
    bg.inputs["Strength"].default_value = 0.9
    sc.world = w
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.2
    sun.angle = math.radians(8)
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(50), 0, math.radians(-35))
    sc.collection.objects.link(so)
    return sc


def ground(size, color, z=0.0, loc=(0, 0)):
    M.PAL["_g%s" % str(color)] = color
    m = M.Model("ground").box((size[0], size[1], 0.2), (loc[0], loc[1], z - 0.1), "_g%s" % str(color), bevel=0.0)
    return m.build()


def camera(loc, target, lens=50, ortho=None):
    cam = bpy.data.cameras.new("cam")
    cam.lens = lens
    if ortho:
        cam.type = "ORTHO"
        cam.ortho_scale = ortho
    co = bpy.data.objects.new("cam", cam)
    co.location = loc
    d = Vector(target) - Vector(loc)
    co.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(co)
    bpy.context.scene.camera = co


# ── 1. 나란히 ──
sc = reset()
sc.render.resolution_x, sc.render.resolution_y = 1600, 700
ground((20, 12), (0.86, 0.90, 0.86))
xs = {"tower": -3.3, "house": -1.55, "king": -0.15, "minion": 0.75, "tree": 1.85, "pine": 3.05, "rock": 3.95}
for name, x in xs.items():
    ob = M.ALL[name]().build((x, 0, 0))
    ob.rotation_euler.z = math.radians(-20 if name not in ("king", "minion") else -15)
camera((1.2, -9.0, 4.2), (0.3, 0, 0.75), ortho=8.4)
sc.render.filepath = out + "-lineup.png"
bpy.ops.render.render(write_still=True)

# ── 2. 판 장면 (게임처럼 위에서 비스듬히) ──
sc = reset()
sc.render.resolution_x, sc.render.resolution_y = 900, 1200
ground((30, 30), (0.28, 0.62, 0.42))
# 흙길
for (x0, y0, x1, y1) in ((-6, 3.2, 0.5, 3.2), (0.5, 3.2, 0.5, -1.0), (0.5, -1.0, 6, -1.0)):
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    w = abs(x1 - x0) + 1.4
    h = abs(y1 - y0) + 1.4
    M.PAL["path"] = (0.80, 0.68, 0.54)
    M.Model("path").box((w, h, 0.04), (cx, cy, 0.0 + 0.003 * len(bpy.data.objects)), "path", bevel=0.0).build()
M.tower().build((-1.4, 1.0, 0)).rotation_euler.z = math.radians(-10)
M.house().build((2.5, 1.6, 0)).rotation_euler.z = math.radians(-5)
M.house().build((-2.6, -1.4, 0)).rotation_euler.z = math.radians(8)
k = M.king().build((-0.6, -2.2, 0))
k.rotation_euler.z = math.radians(20)
rnd = random.Random(5)
for i, (x, y) in enumerate(((-4.6, 3.0), (-3.9, 3.5), (-3.3, 2.9), (-2.6, 3.4), (-1.9, 3.0), (0.4, 2.0), (0.8, 1.2))):
    mo = M.minion().build((x, y, 0))
    mo.rotation_euler.z = math.radians(90 + rnd.uniform(-15, 15) if i < 5 else rnd.uniform(-15, 15))
for i, (x, y) in enumerate(((-4.5, 0.2), (4.2, 3.6), (3.6, -3.4), (-4.2, -3.6), (4.6, 0.6), (-3.8, 5.8), (1.8, 5.4))):
    (M.pine(i) if i % 3 == 1 else M.tree(seed=i + 1, big=i % 3 != 2)).build((x, y, 0)).rotation_euler.z = rnd.uniform(0, 6.28)
for (x, y) in ((2.0, -2.8), (-4.8, 1.6)):
    M.rock().build((x, y, 0)).rotation_euler.z = rnd.uniform(0, 6.28)
camera((0.0, -11.5, 13.0), (0.0, 0.6, 0.0), lens=56)
sc.render.filepath = out + "-scene.png"
bpy.ops.render.render(write_still=True)
print("done")
