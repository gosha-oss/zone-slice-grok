# Прогон текстур (04.12.2026)

Из 67 картинок Flow (`03_source_assets\textures\01_generated_2K`) делает пакет `03_source_assets\textures\02_processed`
(карты, вырезки, наборы, наклейки, серые версии, `materials.json`). Пути в скриптах — для облачной сессии
(`/mnt/user-data/outputs/raw|fixed`, `/tmp/pk/prompts.json`); на другой машине поправить константы в начале `run_tiles.py`.

Порядок:
1. `run_tiles.py OUT ID…` — 40 плиток: цвет (fixed_v2 → fixed → raw), нормали 1K с калибровкой крутизны (`maps2.TILT`), ORM, height.
2. `run_tint.py OUT` — серые B08 B09 B10 V02 V03 G03 + маска покраски.
3. `run_special.py OUT ID…` — вырезки G04 G06 Z08–Z17, наборы Z18 Z19 D01–D04, панель G02.
4. `run_decals.py OUT` — наклейки E01–E08.
5. `shrink.py OUT` — ORM и нормали до 1024 (нормали — усреднением, с перенормировкой).
6. `build_index.py OUT` — `materials.json`.
7. `blender_check_scene.py` — материалы в Blender и функции для пробной сцены (рендеры в `02_processed\_check`).

Нормали: OpenGL (Y+), как ждут Godot и Blender. ORM: R = AO, G = шероховатость, B = металл (ORMMaterial3D, Decal в Godot).
