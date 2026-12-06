# Сборка Соборної площі без Blender владельца: Blender как модуль Python (bpy) в облаке.
#   GAME_ROOT=<папка как Game_01_UNTITLED> python tools/pilot/cloud_square.py
# В GAME_ROOT нужны: 03_source_assets/blender/pilot/sobornaya_levels.json и oblrada_post.py,
# 02_godot — папка игры (туда пишутся world/pilot/sobornaya.glb и sobornaya_walk.json).
# Здание Обласної ради собирается тут же (только для тени у фасада), его glb не перезаписывается.
import os, sys, time
import bpy

T = os.path.dirname(os.path.abspath(__file__))
ROOT = os.environ.get("GAME_ROOT")
if not ROOT:
    sys.exit("нужна переменная GAME_ROOT")

def run(path, name):
    g = {"__name__": name, "__file__": path}
    exec(compile(open(path, encoding="utf-8").read(), path, "exec"), g)
    return g

t = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.threads_mode = "AUTO"
run(os.path.join(T, "oblrada_build.py"), "__oblrada__")
g = run(os.path.join(T, "sobornaya_build.py"), "__sobornaya__")
print("сборка:", g.get("RESULT"), round(time.time() - t, 1), "с")
p = run(os.path.join(T, "sobornaya_post.py"), "__post__")
print("после:", p["run_post"]())
out = os.path.join(ROOT, "03_source_assets", "blender", "pilot", "sobornaya_v2.blend")
bpy.ops.wm.save_as_mainfile(filepath=out)
print("файл:", out, "всего", round(time.time() - t, 1), "с")
