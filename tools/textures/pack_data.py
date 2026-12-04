# -*- coding: utf-8 -*-
"""Данные пакета текстур игры 01 (v3). Каждая позиция = одна картинка для Google Flow (Nano Banana Pro, 0 бонусов).
kind: tile (бесшовная), single (одна штука, не шов), set (лист вариантов на сером фоне), decal (наклейка), cutout (вырезка с однотонного фона)
bg: фон для cutout/decal: magenta | green | white | black | grey | -
tint: 'grey' = делаем нейтрально-серой, цвет даёт паспорт дома
"""
S = "/mnt/user-data/uploads/survey"
# slug районов (папки съёмки)
D = {"Припортовий": "pryportovyi", "Калиновий": "kalynovyi", "Дніпровський": "dniprovskyi", "Привокзальний": "pryvokzalnyi",
     "Яблуневий": "yablunevyi", "Центральний": "tsentralnyi", "Черкаський": "cherkaskyi", "Богданівський": "bohdanivskyi",
     "Кривалівський": "kryvalivskyi", "Благовісний": "blahovisnyi", "Соборний": "sobornyi", "Соснівський": "sosnivskyi",
     "Митниця": "mytnytsia", "Зелений": "zelenyi", "Хімселище": "khimselyshche", "Південний": "pivdennyi",
     "Дахнівський": "dakhnivskyi", "вне города": "vne", "Перемога": "peremoha"}

TOP = "Top-down photograph, camera pointing straight down at the ground, of "
TOPR = "Top-down photograph, camera pointing straight down onto a roof surface, of "
FRONT = "Straight-on frontal photograph, flat orthographic view, camera exactly perpendicular to the surface, of "
LIGHT = " Flat overcast diffuse light, no shadows, even exposure across the whole frame, no vignette."
SEAM = " Seamless tileable texture: left and right edges and top and bottom edges continue into each other, and no single unique feature stands out that would reveal repetition."
CLEAN = " No text, no logos, no watermarks, no people, no cars. Real photographic detail, not an illustration."
BGTXT = {"magenta": "plain flat pure magenta (#FF00FF) background", "green": "plain flat pure chroma-green (#00FF00) background",
         "white": "plain flat pure white background", "black": "plain flat pure black background", "grey": "plain flat light-grey background"}

# (id, folder, имя, kind, aspect, метров, описание на английском, tint, refs[(район,кадр)], bg, где-используем, на-что-смотреть)
I = []
def add(id, folder, name, kind, aspect, m, subj, refs, use, look, tint="", bg="-", pre=None):
    I.append(dict(id=id, folder=folder, name=name, kind=kind, aspect=aspect, metres=m, subject=subj, tint=tint, bg=bg,
                  pre=pre, refs=[dict(district=d, slug=D[d], frame=f) for d, f in refs], use=use, look=look))

# ---------- А. Земля и дороги ----------
add("A01", "asphalt_old", "Асфальт старый выгоревший", "tile", "1:1", 4,
    "an old sun-faded light grey asphalt surface of a Ukrainian city street. Uniform faded grey asphalt with soft mottled variation in tone, scattered small aggregate stones showing through, fine sandy grit, a sparse network of thin hairline cracks spread evenly over the whole surface, no single large crack or feature that stands out. No patches, no potholes, no puddles, no manhole covers, no road markings, no weeds, no objects.",
    [("Припортовий", "P0786"), ("Калиновий", "P0462"), ("Дніпровський", "P1099")],
    "основные улицы, дворы, тротуары (30 % кадров упоминают асфальт)", "светло-серый выгоревший, мягкие пятна тона; заплаты и ямы НЕ в этой текстуре, они в наклейках Е02/Е03")
add("A02", "asphalt_broken", "Асфальт разбитый", "tile", "1:1", 4,
    "heavily damaged old grey asphalt: many small and medium irregular potholes with crumbling edges and loose gravel and dirt inside, spread evenly over the whole surface (about 8 to 10, none dominant), dense hairline cracks, bare crushed stone and earth where the edges have crumbled, completely dry, no puddles, no markings.",
    [("Привокзальний", "P1861"), ("Яблуневий", "P2303"), ("Дніпровський", "P0018")],
    "дворы, окраины (ямы: Привокзальний 10 %, Яблуневий 9 %, Дніпровський 8 %)", "много мелких ям вперемешку, ни одна не бросается в глаза (иначе виден повтор)")
add("A03", "asphalt_even_dark", "Асфальт ровный тёмный", "tile", "1:1", 4,
    "dark charcoal-grey asphalt that is even and well kept: fine aggregate, slight polish from tyre wear, a few hairline cracks, no patches, no road markings, no stains.",
    [("Центральний", "P1098"), ("Привокзальний", "P0599"), ("Калиновий", "P0006")],
    "проспекты и центр под разметку Е05", "ровный тёмно-серый, без ям")
add("A04", "dirt_road", "Грунтовка", "tile", "1:1", 4,
    "a compacted dry dirt road of pale sandy-brown soil: two shallow parallel wheel ruts running straight from top to bottom with a low central ridge, scattered small stones, a few dry grass tufts at the edges, fine drying cracks, no puddles, no vehicles.",
    [("Дніпровський", "P0271"), ("Черкаський", "P0020"), ("Калиновий", "P0513")],
    "частный сектор (Черкаський 38 %, Дніпровський 18 %, Яблуневий 16 %)", "песочно-коричневый, колеи вертикально по всей картинке")
add("A05", "gravel", "Щебень / отсев", "tile", "1:1", 2,
    "crushed grey granite gravel screenings of 5 to 20 mm mixed with dust, slightly packed, no large stones, no weeds.",
    [], "проезды, обочины, промзоны (щебень: Хімселище 6 %, Калиновий 6 %, вне города 7 %)", "серый щебень без сорняков")
add("A06", "sand", "Песок светлый", "tile", "1:1", 2,
    "light beige dry sand, fine grain, faintly rippled by wind, very few small pebbles, no footprints.",
    [], "набережная, пляж, детские площадки", "светло-бежевый, ровный")
add("A07", "paving_grey", "Плитка тротуарная серая", "tile", "1:1", 2,
    "grey concrete interlocking paving blocks of 20 by 10 cm laid in a herringbone pattern, narrow sand-filled joints with a little moss, slightly dirty and worn, a few chipped blocks.",
    [("Богданівський", "P0113"), ("Кривалівський", "P0496")],
    "новые тротуары, у магазинов (плитка: Богданівський 12 %)", "серый кирпичик ёлочкой, швы с песком")
add("A08", "paving_figured", "Фигурная плитка красно-серая", "tile", "1:1", 2,
    "interlocking concrete paving stones in a mix of dull red and grey, shaped 'clover' and rectangular blocks in a repeating pattern, light dirt and sand in the joints.",
    [("Припортовий", "P0934"), ("Богданівський", "P0796"), ("Благовісний", "P0238")],
    "центр, площади, у новых домов", "красно-серая, потёртая")
add("A09", "concrete_slabs", "Бетонные дорожные плиты", "tile", "1:1", 4,
    "large grey reinforced-concrete road slabs with narrow tar-filled joints: one joint runs vertically and one horizontally across the middle of the frame forming a cross, scaled and worn concrete, hairline cracks, small chips along the joints, dust.",
    [], "промзоны, гаражи, въезды (плиты: Яблуневий, Хімселище)", "серые плиты со швами крестом")
add("A10", "lawn_city", "Газон городской", "tile", "1:1", 4,
    "an uneven city lawn: short patchy grass in several shades of green and dry yellow-green, bare soil spots, dandelions, clover and plantain weeds, trampled areas, no paths, no flower beds.",
    [], "дворы, обочины, газоны (38 % кадров)", "неровный, с проплешинами, без идеальной стрижки")
add("A11", "earth_trampled", "Земля утоптанная", "tile", "1:1", 4,
    "bare trampled dry earth in a courtyard: brown-grey packed soil with a faint footpath, scattered small pebbles and bits of dry grass, a few hairline drying cracks.",
    [("Яблуневий", "P0448")], "дворы, пустыри, тропинки", "коричнево-серый, утоптанный")
add("A12", "pine_needles", "Хвоя и шишки", "tile", "1:1", 4,
    "a forest floor covered with fallen brown pine needles and a few small cones and twigs, a little moss, naturally scattered distribution.",
    [], "Дахнівський 26 %, Соснівський 17 % кадров с соснами", "бурая хвоя, шишки, без пятен света")

# ---------- Б. Стены ----------
add("B01", "brick_red", "Кирпич красный", "tile", "1:1", 1,
    "a red-orange ceramic brick wall in running bond, about 13 courses high and 4 bricks across, grey cement mortar joints, slightly varied tones between bricks, soot and light dirt, a few chipped bricks, faint efflorescence.",
    [("Богданівський", "P0602"), ("Зелений", "P0885")], "хрущёвки, школы, частные дома (269 домов с кирпичом)", "оранжево-красный, серые швы", pre=FRONT)
add("B02", "brick_silicate", "Кирпич силикатный белый", "tile", "1:1", 1,
    "an old wall of grey-white silicate sand-lime brick on a Soviet-era Ukrainian apartment block. Regular running bond with about 13 horizontal courses of brick and 4 bricks across, slightly varying grey-white tone from brick to brick, dark grey cement mortar joints, a few chipped corners, light dirt and small faint stains spread evenly over the whole wall, the same tone and dirtiness at the top and at the bottom. No windows, no doors, no pipes, no cables.",
    [("Хімселище", "P0758"), ("Черкаський", "P0088"), ("Припортовий", "P0782")],
    "5- и 9-этажки, гаражи, заборы (153 дома)", "серо-белый, тёмные швы, грязь снизу", pre=FRONT)
add("B03", "brick_yellow", "Кирпич жёлтый/песочный", "tile", "1:1", 1,
    "a wall of yellow sand-coloured facing brick, clean, slightly varied tones, neat light-grey joints, a little dirt at the lower part, running bond, about 13 courses high.",
    [("Соборний", "P0181"), ("Кривалівський", "P0538")], "новые дома, коттеджи", "песочно-жёлтый", pre=FRONT)
add("B04", "brick_old_dark", "Кирпич старый тёмно-красный", "tile", "1:1", 1,
    "an old dark red-brown pre-war brick wall: irregular hand-made bricks, uneven worn joints with lime mortar, soot stains, white salt efflorescence, a few eroded and replaced bricks.",
    [("Соборний", "P0184"), ("Кривалівський", "P0766")], "старый центр, Соборний, Кривалівський", "тёмный, неровный, с налётом", pre=FRONT)
add("B05", "panel_smooth", "Панель бетонная гладкая", "tile", "1:1", 3,
    "a smooth grey precast concrete wall panel surface of a Soviet apartment block: slightly rough cast concrete, fine pores, rust-brown and dark rain streaks running down from the top, faded paint remnants, no joints, no windows.",
    [("Митниця", None), ("Яблуневий", None)], "панельные 9-этажки (285 домов)", "серый бетон, потёки сверху вниз", pre=FRONT)
add("B06", "panel_pebble", "Панель с каменной крошкой", "tile", "1:1", 3,
    "a precast concrete wall panel with an exposed fine pebble aggregate finish: small rounded grey, beige and brown stones embedded in cement, weathered, dirt in the pores, no joints.",
    [("Яблуневий", "P2474")], "часть панельных домов", "галька в бетоне", pre=FRONT)
add("B07", "facade_tile_small", "Фасадная плитка мелкая", "tile", "1:1", 1,
    "small square ceramic facade tiles of 5 by 5 cm forming a carpet of beige and pink tone variations with white-grey grout, a few cracked or missing tiles, dirty streaks.",
    [("Кривалівський", "P0662"), ("Привокзальний", "P1465"), ("Дніпровський", "P1849")], "панельные дома (216 домов)", "бежево-розовый «ковёр»", pre=FRONT)
add("B08", "stucco_rough_grey", "Штукатурка «шуба» серая", "tile", "1:1", 2,
    "a wall of rough lumpy cement stucco (the Soviet 'shuba' finish) in neutral light grey, irregular relief, light dirt, no cracks that stand out.",
    [("Припортовий", "P0676")], "магазины, одноэтажные, пристройки", "рельефная, цвет нейтральный", tint="grey", pre=FRONT)
add("B09", "stucco_smooth_grey", "Штукатурка гладкая серая", "tile", "1:1", 2,
    "a smooth neutral light grey plaster wall with faint trowel marks, a few hairline cracks and small chips showing a darker layer, light stains.",
    [("Соборний", "P0307"), ("Соснівський", "P0355")], "частные дома, старый центр", "нейтрально-серая, потом красится паспортом", tint="grey", pre=FRONT)
add("B10", "profsheet_wall", "Профнастил стеновой", "tile", "1:1", 2,
    "a wall clad in vertical trapezoid-profile corrugated metal sheeting painted neutral light grey, slightly dented, faint scuffs spread evenly over the whole sheet, no dirt gradient, screws in rows.",
    [("Хімселище", None), ("Соборний", None)], "склады, павильоны, гаражи", "серый, вертикальные рёбра", tint="grey", pre=FRONT)
add("B11", "stone_cladding", "Облицовка камнем/керамогранитом", "tile", "1:1", 2,
    "light grey porcelain stoneware or natural stone cladding slabs of 60 by 30 cm with thin joints, clean, subtle veining, a little dust.",
    [], "центр, банки, новые фасады", "светлый камень, чистый", pre=FRONT)
add("B12", "plinth_damp", "Цоколь сырой", "tile", "1:1", 2,
    "the concrete plinth at the base of a building wall: grey concrete with green moss and dark damp stains rising from the ground, small cracks, peeling cement skim coat, dirt splashes.",
    [], "низ всех домов", "бетон с мхом и сыростью", pre=FRONT)

# ---------- В. Крыши ----------
add("V01", "slate_old", "Шифер волнистый старый", "tile", "1:1", 2,
    "old grey wavy asbestos-cement roofing sheets (shifer), rows of 8 waves, overlapping sheets, moss and lichen patches, dirty streaks, nail heads, a few cracks.",
    [("Яблуневий", "P2712"), ("Хімселище", "P1217"), ("Кривалівський", "P0255")], "частный сектор (Соборний 21 %, Зелений 19 %, Хімселище 14 %)", "серый, мох, волны", pre=TOPR)
add("V02", "metal_tile", "Металлочерепица", "tile", "1:1", 2,
    "a roof of metal roof tile with a stepped tile profile in neutral mid-grey, small scuffs, light dust, even rows.",
    [("Благовісний", None), ("Соборний", None)], "новые частные дома", "нейтрально-серая (цвет из паспорта)", tint="grey", pre=TOPR)
add("V03", "corrugated_iron", "Кровельное железо крашеное", "tile", "1:1", 2,
    "an old painted corrugated iron roof in neutral grey with rust patches, bolts, uneven overlap, a few bird-dropping stains.",
    [("Соборний", None), ("Хімселище", None)], "старые дома, сараи, гаражи", "ржавые пятна", tint="grey", pre=TOPR)
add("V04", "roof_bitumen", "Рубероид плоская крыша", "tile", "1:1", 4,
    "a flat roof covered with bitumen roofing felt: dark grey-black strips with overlapping seams, small bubbles and patches, a few specks of gravel, faint puddle stain marks, some moss at the edges.",
    [("Калиновий", "P0107")], "многоэтажки, гаражи, магазины", "тёмный, полосы с нахлёстом", pre=TOPR)

# ---------- Г. Бетон, металл, дерево, заборы ----------
add("G01", "concrete_grey", "Бетон серый с потёками", "tile", "1:1", 2,
    "a weathered grey concrete surface with rain streaks, fine pores, small chips and light stains.",
    [], "козырьки, бордюры, столбы, плиты", "серый бетон", pre=FRONT)
add("G02", "fence_panel_patterned", "Бетонный забор с узором (одна панель)", "single", "4:3", 0,
    "a single prefabricated reinforced-concrete fence panel of the common Soviet type, 2.5 metres wide and 2 metres tall, with a relief pattern of horizontal ribs and diamond shapes pressed into the surface, weathered dirty grey concrete with rain streaks, a few chips and algae near the bottom. The panel fills the entire frame edge to edge, flat on, no posts, no ground, no sky, no vegetation.",
    [("Привокзальний", "P0909"), ("Митниця", "P0558"), ("вне города", "P0724")], "промзоны, школы, гаражи (9 % кадров, Яблуневий 17 %, Хімселище 15 %)", "рёбра и ромбы, один модуль 2.5×2 м; не шов", pre=FRONT)
add("G03", "fence_profsheet", "Профнастил забора", "tile", "1:1", 2,
    "a painted corrugated profile-sheet fence panel with vertical ribs, neutral light grey, scuffs, a few dents, dust spread evenly, no dirt gradient, screws in rows.",
    [("Хімселище", "P0524"), ("Дахнівський", "P0151"), ("Центральний", "P1783")], "частный сектор (Соборний 8 %)", "вертикальные рёбра", tint="grey", pre=FRONT)
add("G04", "fence_picket", "Штакетник деревянный", "cutout", "1:1", 2,
    "a straight-on section of wooden picket fence with 8 vertical pointed pickets and two horizontal rails visible in the gaps, old chipped and peeling pale blue paint over grey wood, gaps between the pickets visible, fully inside the frame with margin",
    [("Благовісний", "P1084"), ("Митниця", "P0253")], "частный сектор, палисадники", "облупленная краска", bg="green", pre=FRONT)
add("G05", "metal_painted_peeling", "Металл крашеный облупленный", "tile", "1:1", 1,
    "a flat metal sheet painted dark green with peeling paint, scratches, scuffs, rust bleeding at the edges, a few rivets.",
    [("Привокзальний", "P1763"), ("Калиновий", "P0119")], "ворота, решётки, ограды", "зелёный облупленный", pre=FRONT)
add("G06", "chainlink", "Сетка-рабица", "cutout", "1:1", 2,
    "a section of galvanised chain-link wire mesh fence stretched between two thin steel posts, slightly sagging, a few dents, fully inside the frame with margin",
    [("Яблуневий", None), ("Хімселище", None)], "огороды, спортплощадки", "прозрачная, вырезка по фону", bg="magenta", pre=FRONT)
add("G07", "metal_rusty", "Ржавый металл", "tile", "1:1", 1,
    "a heavily rusted steel plate: orange-brown rust with flaking old paint, streaks and pitting.",
    [("Хімселище", "P0993")], "гаражи, контейнеры, трубы", "ржавчина", pre=FRONT)
add("G08", "wood_old_grey", "Дерево старое серое", "tile", "1:1", 1,
    "weathered silver-grey wooden planks arranged vertically, cracks, knots, nail heads, faded paint remnants.",
    [("Зелений", "P0409")], "сараи, деревянные столбы, лавки", "серое дерево", pre=FRONT)

# ---------- Д. Наборы ----------
SET = " arranged in a 3 by 2 grid on a plain flat light-grey background, each item shown straight-on, fully visible with space around it, evenly lit by overcast light, no shadows, no people, no text except where stated."
add("D01", "set_windows", "Окна жилые (набор)", "set", "4:3", 0,
    "a neat reference sheet of six different residential windows," + SET + " (1) old wooden double-casement window with peeling white paint, (2) old wooden window with chipped blue paint, (3) white plastic double-glazed window, (4) brown plastic window, (5) ground-floor window with a welded steel bar grille, (6) stairwell window made of glass blocks. Glass reflects a pale overcast sky, a bit of dust.",
    [("Кривалівський", "P0662"), ("Привокзальний", "P1919")], "все дома, по типу и этажу", "шесть вариантов, потом вырезаю по одному", bg="grey")
add("D02", "set_balconies", "Балконы (набор)", "set", "4:3", 0,
    "a neat reference sheet of six different balconies of Soviet apartment blocks," + SET + " (1) balcony glazed with old wooden frames, (2) balcony glazed with white plastic windows, (3) balcony clad in corrugated metal sheet, (4) balcony clad in wooden lining boards, (5) open balcony with laundry hanging, (6) open balcony with metal railing and clutter.",
    [("Припортовий", None), ("Кривалівський", None)], "многоэтажки (остеклённые: 13 % и 9 %)", "шесть видов балкона", bg="grey")
add("D03", "set_doors", "Двери (набор)", "set", "4:3", 0,
    "a neat reference sheet of six different doors," + SET + " (1) apartment-block entrance steel door with an intercom panel and a small window, (2) old wooden entrance door with peeling paint, (3) shop glass door with a metal frame, (4) grey metal roll-up garage door, (5) private house metal double gate with a small door, (6) wooden gate with a wicket door. No brand names.",
    [("Митниця", "P0451"), ("Калиновий", "P0498")], "подъезды, магазины, гаражи, частные дворы", "шесть видов дверей", bg="grey")
add("D04", "set_signs", "Вывески-заглушки (набор)", "set", "4:3", 0,
    "a neat reference sheet of six generic shop signboards," + SET + " Simple weathered rectangular signboards with plain sans-serif Ukrainian lettering reading ПРОДУКТИ, АПТЕКА, ПЕРУКАРНЯ, МАГАЗИН, КАФЕ, ШИНОМОНТАЖ. No brand names, no logos, no phone numbers. Check that the letters are spelled correctly.",
    [("Зелений", "P0220"), ("Припортовий", "P0676")], "магазины и павильоны, текст по-украински без названий", "проверить правописание букв", bg="grey")

# ---------- Е. Наклейки ----------
add("E01", "decal_cracks_grass", "Трещины + трава в трещинах", "decal", "1:1", 2,
    "old light grey asphalt with three or four prominent long dark cracks branching across the frame and clumps of green grass and weeds growing out of several cracks; the rest of the asphalt even and plain.",
    [("Привокзальний", None), ("Яблуневий", None)], "дороги, тротуары (трещины 1 %, ямы 4 % кадров)", "альфа по тёмному/зелёному относительно фона", pre=TOP)
add("E02", "decal_patches", "Заплаты асфальта", "decal", "1:1", 2,
    "old light grey asphalt with one dark rectangular asphalt repair patch in the middle with ragged edges and a tar seam around it; the rest of the asphalt even and plain.",
    [("Дніпровський", None), ("Калиновий", None)], "дороги (4 % кадров, вне города 12 %)", "альфа по тёмной зоне; первые 2 заплаты уже есть в A01 v1", pre=TOP)
add("E03", "decal_pothole", "Яма с лужей", "decal", "1:1", 2,
    "old light grey asphalt with one irregular pothole in the middle with crumbled edges and gravel, partly filled with muddy rain water that reflects the overcast sky; the rest of the asphalt even and plain.",
    [("Привокзальний", "P1861"), ("Яблуневий", "P2303")], "дворы, окраины", "круглая мягкая маска по краю", pre=TOP)
add("E04", "decal_manhole", "Люк и ливнёвая решётка", "decal", "1:1", 1,
    "a round cast-iron manhole cover with a Soviet-style pattern, slightly rusty, seated in a metal ring set into old grey asphalt, exactly centred; the rest of the frame plain asphalt.",
    [("Центральний", None), ("Калиновий", None)], "дороги, дворы", "круглая маска; второй лист: прямоугольная ливнёвая решётка", pre=TOP)
add("E05", "decal_markings", "Разметка потёртая", "decal", "1:1", 4,
    "worn faded white road markings painted on black: a solid line, a dashed line, a zebra crossing, and a stop line, chipped and scuffed with grit visible.",
    [("Центральний", "P1098"), ("Привокзальний", "P0599")], "проспекты, центр; на боковых улицах разметки нет", "белое на чёрном, альфа = яркость", bg="black", pre=TOP)
add("E06", "decal_wall_streaks", "Потёки и грязь на стенах", "decal", "1:1", 3,
    "dark brownish rain streaks and dirt running down from the top, plus splashes at the bottom, as an overlay of staining",
    [("Митниця", None), ("Яблуневий", None)], "все дома: сверху вниз от крыши и балконов, снизу брызги", "умножение на белом", bg="white", pre=FRONT)
add("E07", "decal_oil_stains", "Масляные пятна и грязь на асфальте", "decal", "1:1", 3,
    "old light grey asphalt with several dark oil stains and tyre marks, small and medium, irregular, soft edges; the rest of the asphalt plain.",
    [], "парковки, гаражи", "альфа по тёмным пятнам", pre=TOP)
add("E08", "decal_graffiti", "Граффити без слов", "decal", "1:1", 2,
    "an old concrete wall covered with abstract spray-painted scribbles, blobs and painted-over grey rectangles. Only shapes and scribbles, no letters, no words, no numbers, no symbols, no faces.",
    [("Кривалівський", None), ("Митниця", None)], "гаражи, заборы, подъезды (Кривалівський 5 %, Митниця 4 %)", "накладывается поверх стены по маске", pre=FRONT)

# ---------- Ж. Кора и листва ----------
BARK = [("Z01", "bark_poplar", "Кора тополя", "grey-brown with deep vertical furrows and flat ridges"),
        ("Z02", "bark_maple", "Кора клён", "grey-brown with shallow irregular vertical ridges"),
        ("Z03", "bark_chestnut", "Кора каштан", "dark brown scaly plates with shallow furrows"),
        ("Z04", "bark_linden", "Кора липа", "grey with deep interlacing ridges"),
        ("Z05", "bark_birch", "Кора берёза", "white papery bark with black horizontal marks and a few grey-brown cracks near the base"),
        ("Z06", "bark_pine", "Кора сосна", "red-orange and grey-brown large scaly plates with deep fissures"),
        ("Z07", "bark_willow", "Кора ива", "deeply furrowed grey-brown ridges, slightly twisted")]
for id, folder, name, d in BARK:
    add(id, folder, name, "tile", "1:1", 0.5,
        "tree bark, close-up of the trunk: " + d + ", natural weathering, some moss in the cracks, trunk filling the whole frame with vertical orientation.",
        [], "стволы деревьев (побелка низа делается в игре)", "вертикальные борозды, шов по горизонтали", pre=FRONT)
LEAF = [("Z08", "branch_poplar", "Ветка тополь", "poplar (Populus) with triangular diamond-shaped leaves"),
        ("Z09", "branch_maple", "Ветка клён", "Norway maple with palmate five-lobed leaves"),
        ("Z10", "branch_chestnut", "Ветка каштан", "horse chestnut with large fan-shaped compound leaves of 5 to 7 leaflets"),
        ("Z11", "branch_linden", "Ветка липа", "linden (Tilia) with heart-shaped leaves and a cluster of small flowers"),
        ("Z12", "branch_birch", "Ветка берёза", "silver birch with small triangular serrated leaves on thin drooping twigs"),
        ("Z13", "branch_willow", "Ветка ива", "weeping willow with long narrow drooping leaves"),
        ("Z14", "branch_acacia", "Ветка акация", "black locust acacia with pinnate compound leaves of small oval leaflets"),
        ("Z15", "branch_fruit", "Ветка абрикос/яблоня", "apricot tree with oval serrated leaves and a few small ripening apricots"),
        ("Z16", "branch_pine", "Ветка сосна", "Scots pine with bundles of long needles and a small cone"),
        ("Z17", "branch_thuja", "Ветка туя/ель", "thuja with flat scale-like foliage sprays")]
for id, folder, name, d in LEAF:
    add(id, folder, name, "cutout", "1:1", 1,
        "a single leafy branch of " + d + ", natural summer green with some leaves slightly yellowed or holed, the whole branch fully inside the frame with margin",
        [], "листва 12 видов деревьев (карточки на ветках)", "вырезка по пурпурному фону, края без фиолетовой каймы", bg="magenta", pre=FRONT)
add("Z18", "set_bushes", "Кусты: сирень и живая изгородь", "set", "4:3", 0,
    "a reference sheet of two bushes," + " one lilac bush and one trimmed green hedge section, each fully visible, arranged side by side on a plain flat pure magenta (#FF00FF) background, evenly lit, no shadows.",
    [], "кусты 21 % кадров", "вырезка по пурпурному фону", bg="magenta")
add("Z19", "set_grass_cards", "Трава-карточки: бурьян, ромашки, плющ", "set", "4:3", 0,
    "a reference sheet of vegetation clumps: tall wild grass, burdock-like weeds, a clump of ox-eye daisies, and a hanging section of wild grape vine on a fence, each separate with space around, arranged on a plain flat pure magenta (#FF00FF) background, evenly lit, no shadows.",
    [], "пустыри, обочины (38 % кадров), виноград и плющ на заборах", "вырезка по пурпурному фону", bg="magenta")

COMMON_DECAL_NOTE = {"white": "multiply", "black": "add/alpha-by-luma"}

def prompt(it):
    s = it["subject"]
    pre = it.get("pre")
    k = it["kind"]
    if k in ("tile", "decal", "single"):
        p = (pre or TOP) + s
        p += LIGHT
        if k == "tile": p += SEAM
        if k == "decal" and it["bg"] in ("white", "black"): p += " Background must be exactly " + it["bg"] + "."
        if k == "single": p += " Do not make it tileable."
        if it["metres"] and k == "tile": p += " Covers about %s by %s metres." % (it["metres"], it["metres"])
        p += CLEAN
    elif k == "cutout":
        p = (pre or FRONT) + s + ", on a " + BGTXT[it["bg"]] + ", evenly lit by flat overcast light, no shadows, no ground." + CLEAN
    else:  # set
        p = s + CLEAN
    return p
for it in I: it["prompt"] = prompt(it)
