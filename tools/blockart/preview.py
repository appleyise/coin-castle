"""모든 모형을 격자로 늘어놓고 한 장 렌더: python preview.py <out.png>"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
from mathutils import Vector
import models as M
M.reset_scene()
sc = bpy.context.scene
sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"; sc.cycles.samples = 32; sc.cycles.use_denoising = True
sc.view_settings.view_transform = "Standard"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.70, 0.85, 1)
sun = bpy.data.lights.new("sun", "SUN"); sun.energy = 3.2; sun.angle = math.radians(8)
so = bpy.data.objects.new("sun", sun); so.rotation_euler = (math.radians(50), 0, math.radians(-35)); sc.collection.objects.link(so)
M.PAL["g"] = (0.86, 0.90, 0.86)
M.Model("g").box((40, 40, 0.2), (0, 0, -0.1), "g", bevel=0).build()
rows = [["hall", "barracks", "house_1", "house_2", "house_3"],
        ["tower_arrow", "tower_cannon", "tower_fire", "tower_frost", "tower_catapult", "tower_lightning", "tower_treasury"],
        ["king", "knight", "boss", "minion", "soldier", "coin", "fence_wood", "wall_half", "wall_gold"],
        ["tree_round", "tree_tall", "pine", "bush", "rock", "grass_tuft", "flowers", "mushroom", "path_stone"]]
gap = {0: 3.3, 1: 1.7, 2: 1.25, 3: 1.25}
for r, row in enumerate(rows):
    x = -(len(row) - 1) * gap[r] / 2
    for name in row:
        ob = M.ALL[name]().build((x, r * 3.0 - 1.0 if r else -1.0, 0))
        ob.rotation_euler.z = math.radians(-20)
        x += gap[r]
    pass
# 줄마다 y: 0 앞(-1) ... 뒤로 갈수록 +
cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = 17
co = bpy.data.objects.new("c", cam); co.location = (0, -16, 14)
co.rotation_euler = (Vector((0, 4.0, 0)) - Vector(co.location)).to_track_quat("-Z", "Y").to_euler()
sc.collection.objects.link(co); sc.camera = co
sc.render.resolution_x, sc.render.resolution_y = 1800, 1400
sc.render.filepath = sys.argv[-1]
bpy.ops.render.render(write_still=True)
