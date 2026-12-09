# Сборка Обласної ради без Blender владельца: bpy в облаке.
#   GAME_ROOT=<папка как Game_01_UNTITLED> python tools/pilot/cloud_rada.py [сэмплы AO]
# Собирает здание (oblrada_build.py), запекает тень в цвет вершин оболочки (Cycles на процессоре — один рендер),
# пишет 02_godot/world/pilot/oblrada.glb.
import os, sys, time
import bpy

T = os.path.dirname(os.path.abspath(__file__))
if not os.environ.get("GAME_ROOT"):
    sys.exit("нужна переменная GAME_ROOT")
samples = int(sys.argv[-1]) if sys.argv[-1].isdigit() else 48

def run(path, name):
    g = {"__name__": name, "__file__": path}
    exec(compile(open(path, encoding="utf-8").read(), path, "exec"), g)
    return g

t = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.threads_mode = "AUTO"
run(os.path.join(T, "oblrada_build.py"), "__oblrada__")
post = run(os.path.join(T, "oblrada_post.py"), "__post__")
bpy.context.scene.cycles.device = "CPU"
sh = bpy.data.objects["oblrada_shell"]
print("тень:", post["bake_ao_vcol"](sh, samples=samples))
print("glb:", post["export_v"](), round(time.time() - t, 1), "с")
