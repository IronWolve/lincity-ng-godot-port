class_name EcoGraph
extends Control
## Eco tab: the six sustainability progress bars (toward a sustainable win) plus
## multi-line time-series graphs of the city's recent history.

var world: World

# sustain key -> [label, years required]   (mirrors Simulation thresholds)
const SUSTAIN := [
	["mining", "Mining", 180], ["trade", "Trade", 180], ["money", "Money", 60],
	["pop", "Population", 60], ["tech", "Technology", 120], ["fire", "Fire cover", 60],
]
const SERIES := [
	["Population", Color("c08040")], ["Money", Color("40c040")],
	["Tech", Color("e0e040")], ["Pollution", Color("d04040")],
	["Unemployed", Color("4080e0")],
]

func _ready() -> void:
	custom_minimum_size = Vector2(230, 360)

func _draw() -> void:
	if world == null:
		return
	var font := ThemeDB.fallback_font
	var fs := 11
	var w := size.x
	var y := 4.0

	# ---- Economy Overview graph (on top) ----
	draw_string(font, Vector2(4, y + 11), tr("Economy Overview"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	y += 17.0
	# legend (wraps)
	var lx := 4.0
	for s in SERIES:
		var nm: String = s[0]
		var col: Color = s[1]
		draw_rect(Rect2(lx, y, 8, 8), col)
		draw_string(font, Vector2(lx + 10, y + 8), tr(nm).substr(0, 5), HORIZONTAL_ALIGNMENT_LEFT, 44, fs, col)
		lx += 48.0
		if lx > w - 46:
			lx = 4.0
			y += 12.0
	y += 14.0

	# the graph takes the top ~52%; sustainability fills the rest below it
	var graph_h: float = maxf((size.y - y) * 0.52, 60.0)
	var graph := Rect2(4, y, w - 8, graph_h)
	draw_rect(graph, Color(0.10, 0.12, 0.15))
	for gi in range(1, 4):   # faint horizontal gridlines
		var gy: float = graph.position.y + graph.size.y * float(gi) / 4.0
		draw_line(Vector2(graph.position.x, gy), Vector2(graph.position.x + graph.size.x, gy), Color(1, 1, 1, 0.06))
	var any := false
	for s in SERIES:
		if _draw_series(s[0], s[1], graph):
			any = true
	if not any:
		draw_string(font, graph.position + Vector2(8, graph.size.y * 0.5),
			tr("(collecting data…)"), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.6, 0.65, 0.7))
	y += graph_h + 10.0

	# ---- Sustainability (below) ----
	draw_string(font, Vector2(4, y + 11), tr("Sustainability"), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)
	y += 18.0
	var sustain: Dictionary = world.stats.get("sustain", {})
	var met := 0
	for entry in SUSTAIN:
		var key: String = entry[0]
		var label: String = entry[1]
		var req: int = entry[2]
		var years: int = sustain.get(key, 0)
		var frac: float = clampf(float(years) / float(req), 0.0, 1.0)
		if frac >= 1.0:
			met += 1
		draw_string(font, Vector2(4, y + 9), tr(label), HORIZONTAL_ALIGNMENT_LEFT, 70, fs, Color(0.8, 0.85, 0.9))
		var bx := 78.0
		var bw := w - bx - 6.0
		draw_rect(Rect2(bx, y, bw, 11), Color(0.15, 0.17, 0.2))
		draw_rect(Rect2(bx, y, bw * frac, 11), Color(0.3, 0.85, 0.4) if frac >= 1.0 else Color(0.4, 0.6, 0.85))
		draw_string(font, Vector2(bx + 3, y + 9), "%d/%d %s" % [years, req, "✓" if frac >= 1.0 else ""],
			HORIZONTAL_ALIGNMENT_LEFT, bw, fs, Color.WHITE)
		y += 15.0
	# overall summary
	y += 2.0
	var col_sum := Color(0.3, 0.9, 0.4) if met == SUSTAIN.size() else Color(0.85, 0.9, 0.95)
	draw_string(font, Vector2(4, y + 10), "%s: %d / %d" % [tr("Goals met"), met, SUSTAIN.size()],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col_sum)

func _draw_series(key: String, col: Color, graph: Rect2) -> bool:
	var arr: PackedFloat32Array = world.history.get(key, PackedFloat32Array())
	var n := arr.size()
	if n < 2:
		return false
	# population uses a log scale (like the original), the rest are linear
	var logscale := key == "Population"
	var vals := PackedFloat32Array()
	for v in arr:
		vals.append(log(maxf(v, 1.0)) if logscale else v)
	var lo := vals[0]
	var hi := vals[0]
	for v in vals:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	var span := maxf(hi - lo, 0.0001)
	var pts := PackedVector2Array()
	for i in range(n):
		var fx: float = graph.position.x + graph.size.x * (float(i) / float(n - 1))
		var fy: float = graph.position.y + graph.size.y * (1.0 - (vals[i] - lo) / span)
		pts.append(Vector2(fx, fy))
	draw_polyline(pts, col, 1.5)
	return true
