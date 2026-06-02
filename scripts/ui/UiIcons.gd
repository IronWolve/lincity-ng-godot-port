class_name UiIcons
extends RefCounted
## Maps building ids and UI actions to the real lincity-ng GUI icons
## (res://assets/gui/...). Textures are cached.

const BP := "res://assets/gui/buttonpanel/"
const SPEED := "res://assets/gui/speed/"
const MAPVIEW := "res://assets/gui/mapview/"

# building id -> path under buttonpanel/
const BUILD := {
	"residence_ll": "residence/residence-lotec-lo.png",
	"residence_ml": "residence/residence-lotec-med.png",
	"residence_hl": "residence/residence-lotec-high.png",
	"residence_hh": "residence/residence-hightec-high.png",
	"residence_lh": "residence/residence-hightec-lo.png",
	"residence_mh": "residence/residence-hightec-med.png",
	"farm": "parks/farm.png",
	"water_well": "waterwell.png",
	"commune": "mining/commune.png",
	"ore_mine": "mining/oremine.png",
	"coal_mine": "mining/coalmine.png",
	"pottery": "industry/pottery.png",
	"blacksmith": "industry/blacksmith.png",
	"mill": "parks/mills.png",
	"light_industry": "industry/lightindustry.png",
	"heavy_industry": "industry/heavyindustry2.png",
	"windmill": "power/windmills.png",
	"wind_power": "power/windmills.png",
	"coal_power": "power/coalpower.png",
	"solar_power": "power/solarpower.png",
	"substation": "power/substation.png",
	"power_line": "power/powerlines.png",
	"track": "transport/tracks.png",
	"road": "transport/road.png",
	"rail": "transport/rails2.png",
	"market": "industry/market.png",
	"health": "misc/health.png",
	"fire_station": "misc/fire.png",
	"cricket": "misc/sports.png",
	"park": "parks/tree.png",
	"school": "misc/book.png",
	"university": "misc/university.png",
	"monument": "parks/monument.png",
	"tip": "mining/trash.png",
	"recycle": "mining/recycling.png",
	"port": "transport/port.png",
	"rocket": "transport/rocket.png",
}

const TOOL := {
	"inspect": "base/pointer.png",
	"bulldoze": "base/bulldozer.png",
}

static var _cache := {}

# Give a button the green "primary / confirm" look (used by New Game's Start and
# the Close buttons on popups), so the main action reads clearly as a button.
static func style_primary_button(b: Button) -> void:
	var base := Color(0.20, 0.42, 0.30)
	var border := Color(0.45, 0.85, 0.55)
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		var c := base
		if state == "hover":
			c = base.lightened(0.12)
		elif state == "pressed":
			c = base.darkened(0.15)
		sb.bg_color = c
		sb.set_corner_radius_all(5)
		sb.set_border_width_all(2)
		sb.border_color = border
		sb.set_content_margin_all(6)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))

# Style a main-menu list button so its hover/focus HIGHLIGHT is green (instead of
# the default grey), with a subtle transparent rest state.
static func style_menu_button(b: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.17, 0.21, 0.55)
	normal.set_corner_radius_all(4)
	normal.set_content_margin_all(6)
	b.add_theme_stylebox_override("normal", normal)
	for state in ["hover", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.20, 0.45, 0.30)
		sb.set_corner_radius_all(4)
		sb.set_border_width_all(2)
		sb.border_color = Color(0.45, 0.85, 0.55)
		sb.set_content_margin_all(6)
		b.add_theme_stylebox_override(state, sb)
	var pressed := StyleBoxFlat.new()
	pressed.bg_color = Color(0.16, 0.36, 0.24)
	pressed.set_corner_radius_all(4)
	pressed.set_content_margin_all(6)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_focus_color", Color(1, 1, 1))

static func _load(path: String) -> Texture2D:
	if _cache.has(path):
		return _cache[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = ResourceLoader.load(path)
	_cache[path] = tex
	return tex

static func build_icon(id: String) -> Texture2D:
	if BUILD.has(id):
		return _load(BP + String(BUILD[id]))
	return null

static func tool_icon(name: String) -> Texture2D:
	if TOOL.has(name):
		return _load(BP + String(TOOL[name]))
	return null

static func speed_icon(name: String) -> Texture2D:
	return _load(SPEED + name + ".png")

static func minimap_bg() -> Texture2D:
	return _load(MAPVIEW + "minimap_bg.png")
