"""모든 모형을 GLB로: python export_all.py <출력 폴더> [bevel]"""
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import models as M
out = sys.argv[1]
if len(sys.argv) > 2:
    M.STYLE["bevel"] = float(sys.argv[2])
os.makedirs(out, exist_ok=True)
for name, fn in M.ALL.items():
    M.reset_scene()
    root = fn().build()
    M.export_glb(root, os.path.join(out, name + ".glb"))
    print("exported", name)
