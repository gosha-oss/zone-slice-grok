class_name CityTex
extends RefCounted
## Сделано tools/textures/make_city_arrays.py — руками не править.
## Номера слоёв в листах textures/city/*.webp, размер плитки в метрах (по горизонтали, по вертикали)
## и средний цвет слоя (линейный), чтобы перекрашивать под цвет из паспорта.

const A01 := 0
const A02 := 1
const A03 := 2
const A04 := 3
const A05 := 4
const A06 := 5
const A07 := 6
const A08 := 7
const A09 := 8
const A10 := 9
const A11 := 10
const A12 := 11
const B01 := 12
const B02 := 13
const B03 := 14
const B04 := 15
const B05 := 16
const B06 := 17
const B07 := 18
const B08 := 19
const B09 := 20
const B10 := 21
const B11 := 22
const B12 := 23
const V01 := 24
const V02 := 25
const V03 := 26
const V04 := 27
const G01 := 28
const G02 := 29
const G03 := 30
const G04 := 31
const G05 := 32
const G06 := 33
const G07 := 34
const G08 := 35
const Z01 := 36
const Z02 := 37
const Z03 := 38
const Z04 := 39
const Z05 := 40
const Z06 := 41
const Z07 := 42
const WIN1 := 43
const WIN2 := 44
const WIN3 := 45
const WIN4 := 46
const WIN5 := 47
const WIN6 := 48
const DOOR1 := 49
const DOOR2 := 50
const DOOR3 := 51
const DOOR4 := 52
const DOOR5 := 53
const DOOR6 := 54
const COUNT := 56
const SCALES: Array[Vector2] = [Vector2(4, 4), Vector2(4, 4), Vector2(4, 4), Vector2(4, 4), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(4, 4), Vector2(4, 4), Vector2(4, 4), Vector2(4, 4), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(3, 3), Vector2(3, 3), Vector2(1, 1), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(2, 2), Vector2(4, 4), Vector2(2, 2), Vector2(1, 1), Vector2(2, 2), Vector2(2, 2), Vector2(1, 1), Vector2(2, 1.705), Vector2(1, 1), Vector2(1, 1), Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(0.5, 0.5), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1), Vector2(1, 1)]
const MEANS: Array[Color] = [Color(0.5601, 0.5193, 0.4873), Color(0.2944, 0.2727, 0.2628), Color(0.1028, 0.1014, 0.0973), Color(0.6164, 0.4558, 0.3288), Color(0.2589, 0.2531, 0.2537), Color(0.7294, 0.6025, 0.4621), Color(0.3364, 0.3083, 0.2645), Color(0.3577, 0.2418, 0.2176), Color(0.4091, 0.3946, 0.3653), Color(0.2710, 0.2926, 0.0745), Color(0.2129, 0.1525, 0.1179), Color(0.1874, 0.1159, 0.0704), Color(0.3984, 0.1695, 0.1115), Color(0.3512, 0.3421, 0.3371), Color(0.5447, 0.3878, 0.2255), Color(0.1453, 0.0942, 0.0817), Color(0.3980, 0.3666, 0.3310), Color(0.2681, 0.2227, 0.1576), Color(0.4910, 0.3856, 0.3252), Color(0.6989, 0.6989, 0.6989), Color(0.7537, 0.7537, 0.7537), Color(0.7488, 0.7488, 0.7488), Color(0.5663, 0.5437, 0.5122), Color(0.2267, 0.2125, 0.1509), Color(0.2808, 0.2265, 0.1753), Color(0.7086, 0.7086, 0.7085), Color(0.6148, 0.6098, 0.6060), Color(0.1097, 0.1077, 0.1114), Color(0.4428, 0.4284, 0.4053), Color(0.2804, 0.2678, 0.2467), Color(0.7524, 0.7524, 0.7524), Color(0.1557, 0.1877, 0.2039), Color(0.0403, 0.0860, 0.0586), Color(0.0342, 0.0342, 0.0342), Color(0.5928, 0.1509, 0.0479), Color(0.3703, 0.3549, 0.3451), Color(0.1668, 0.1447, 0.1124), Color(0.2067, 0.1766, 0.1356), Color(0.0563, 0.0425, 0.0340), Color(0.1948, 0.1850, 0.1687), Color(0.5809, 0.5660, 0.5527), Color(0.2922, 0.1589, 0.1159), Color(0.1658, 0.1371, 0.1040), Color(0.3307, 0.3427, 0.3637), Color(0.1957, 0.2394, 0.2961), Color(0.4953, 0.5433, 0.6145), Color(0.2807, 0.2523, 0.2693), Color(0.1856, 0.1793, 0.1901), Color(0.2243, 0.2285, 0.2298), Color(0.2631, 0.2625, 0.2701), Color(0.2713, 0.2027, 0.1391), Color(0.5297, 0.5414, 0.5558), Color(0.2622, 0.2743, 0.2973), Color(0.1631, 0.1618, 0.1700), Color(0.2661, 0.2217, 0.1931)]
