# Паспорта районов — состояние и способ (обновлять после каждого района)
Рабочая папка /home/claude/walk/pass2. Скрипты также в GitHub zone-slice-grok, ветка survey-tools, tools/survey/passport2.
Способ на район (slug): worklist.py и entr.py уже прогнаны для ВСЕХ районов (есть slug_work.json с номерами n и slug_entr.json).
1) выбрать здания: Т1/«?» с адресом, названием, этажами или типом, либо площадь >700; python3 pick.py slug n1,n2,... 1 → печатает списки путей на ПК (по 50) для device_stage_files; кадры для районов 5+ могут уже лежать в /home/claude/walk/city/q/slug/shots (проверить, копировать в shots_<slug>).
2) python3 psheets.py slug <папка кадров> → slug_ps/pNN.jpg (6 кадров на лист, подпись «кадр здание:сторона камеры, метры»), смотреть Read.
3) наблюдения в slug_obs.txt: n|что|эт.|вход|уверенность|стены и приметы|кадры
4) slug_rows.py (образец blahovisnyi_rows.py) → python3 mkdoc.py slug → slug_passport.md → project_write claude/игра-01-паспорт-района-NN-<имя>.md
5) строка в штаб (абзац «Игры (чат 07.2), паспорта зданий»), скрипты в GitHub.
Правила: без вывесок-брендов и имён, Google только справка; закрытые здания = «низкая» (решение владельца 23.11); владелец 02.12: «делай по полной, пока до Blender/Godot не дойдём» — не останавливаться на вопросы.
Готово: 1 Соснівський, 2 Дахнівський, 3 Перемога, 4 Благовісний, 5 Південний, 7 Митниця. Район 6 (Центральний, 518 зд.) отложен на после 7–11: prep.py slug готовит всё одной командой. Для жилых домов без кадра — autorows.py (строка по карте).
Дальше по плану: 6 tsentralnyi (после 11), 8 bohdanivskyi, 9 pryportovyi, 10 sobornyi, 11 zelenyi, 12 pryvokzalnyi, 13 khimselyshche, 14 kryvalivskyi, 15 kalynovyi, 16 dniprovskyi, 17 cherkaskyi, 18 yablunevyi, 19 vne.
После паспортов: деревья по районам (карта высот крон), затем сборка домов = Blender/Godot → сказать владельцу.

## Прогресс 02.12 (продолжение)
- Готовы паспорта: 1, 2, 3, 4, 5, 7, 8 (bohdanivskyi), 9 (pryportovyi), 10 (sobornyi). Документы проекта: claude/игра-01-паспорт-района-NN-<имя>.md
- Дальше: 11 zelenyi, затем 6 tsentralnyi, 12–19.
