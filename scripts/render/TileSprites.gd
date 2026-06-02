class_name TileSprites
extends RefCounted
## Maps BuildingDefs ids (and terrain keys) to the real isometric tile PNGs
## copied from lincity-ng into res://assets/tiles/, plus the per-image anchor
## offsets that align each sprite onto its ground diamond.
##
## The renderer asks this helper for:
##  - the ordered frame list for a building id (frames_for)
##  - the directional transport tile name (transport_frame)
##  - a loaded Texture2D (texture_for)
##  - the bottom-center anchor of an image (get_offset)
##
## Frame lists are ordered: where lincity uses numbered frames for animation
## (farm, blacksmith, mill, ...) or build stages (monument), the list is in the
## sequence the renderer should step through / select by build progress.

const TILES_DIR := "res://assets/tiles/"
const OFFSETS_PATH := "res://assets/tiles/offsets.json"

## Fallback anchor for a 128x128-ish image whose offset is unknown.
const DEFAULT_OFFSET := Vector2(64, 64)

# --- caches ---
static var _offsets: Dictionary = {}          # filename(String) -> Vector2
static var _offsets_loaded: bool = false
static var _textures: Dictionary = {}         # filename(String) -> Texture2D (or null)

# Master data table: BuildingDefs id (and terrain keys) -> {frames, anim_fps}.
# anim_fps == 0.0 means static / renderer selects a single frame by state.
static var SPRITES := {

	# ---------------- Terrain ----------------
	"green": {"frames": ["green.png"], "anim_fps": 0.0},
	"water": {"frames": ["water.png"], "anim_fps": 0.0},
	"desert": {"frames": ["desert.png"], "anim_fps": 0.0},
	"tree": {"frames": ["tree.png"], "anim_fps": 0.0},
	"tree2": {"frames": ["tree2.png"], "anim_fps": 0.0},
	"tree3": {"frames": ["tree3.png"], "anim_fps": 0.0},

	# ---------------- Housing ----------------
	# lincity res sprites: <low|med|hi><low|hi>. The hh def is the hi-tech
	# tower block, mapped to reshihi.
	"residence_ll": {"frames": ["reslowlow.png"], "anim_fps": 0.0},
	"residence_ml": {"frames": ["resmedlow.png"], "anim_fps": 0.0},
	"residence_hl": {"frames": ["reshilow.png"], "anim_fps": 0.0},
	"residence_hh": {"frames": ["reshihi.png"], "anim_fps": 0.0},
	"residence_lh": {"frames": ["reslowhi.png"], "anim_fps": 0.0},
	"residence_mh": {"frames": ["resmedhi.png"], "anim_fps": 0.0},

	# ---------------- Food & raw materials ----------------
	# farm fertility / growth stages 0,3,7,11,15 (renderer picks by activity).
	"farm": {"frames": ["farm0.png", "farm3.png", "farm7.png",
		"farm11.png", "farm15.png"], "anim_fps": 0.0},
	"water_well": {"frames": ["waterwell.png"], "anim_fps": 0.0},
	# commune (forest) growth stages 1..11 — these advance with the commune's age
	# (see Main._building_frame), NOT a fast loop, so the forest gradually matures.
	"commune": {"frames": ["commune1.png", "commune2.png", "commune3.png",
		"commune4.png", "commune5.png", "commune6.png", "commune7.png",
		"commune8.png", "commune9.png", "commune10.png", "commune11.png"],
		"anim_fps": 0.0},
	# ore mine animation 1..8.
	"ore_mine": {"frames": ["oremine1.png", "oremine2.png", "oremine3.png",
		"oremine4.png", "oremine5.png", "oremine6.png", "oremine7.png",
		"oremine8.png"], "anim_fps": 4.0},
	# coal mine stock level empty->full.
	"coal_mine": {"frames": ["coalmine-empty.png", "coalmine-low.png",
		"coalmine-med.png", "coalmine-full.png"], "anim_fps": 0.0},

	# ---------------- Industry ----------------
	# pottery build/anim stages 0..10.
	"pottery": {"frames": ["pottery0.png", "pottery1.png", "pottery2.png",
		"pottery3.png", "pottery4.png", "pottery5.png", "pottery6.png",
		"pottery7.png", "pottery8.png", "pottery9.png", "pottery10.png"],
		"anim_fps": 0.0},
	# blacksmith build/anim stages 0..6.
	"blacksmith": {"frames": ["blacksmith0.png", "blacksmith1.png",
		"blacksmith2.png", "blacksmith3.png", "blacksmith4.png",
		"blacksmith5.png", "blacksmith6.png"], "anim_fps": 0.0},
	# textile mill build/anim stages 0..6.
	"mill": {"frames": ["mill0.png", "mill1.png", "mill2.png", "mill3.png",
		"mill4.png", "mill5.png", "mill6.png"], "anim_fps": 0.0},
	# light industry stock level empty->full (industryl-*).
	"light_industry": {"frames": ["industryl-empty.png", "industryl-low.png",
		"industryl-med.png", "industryl-full.png"], "anim_fps": 0.0},
	# heavy industry (steel works): hh variant, animation 1..8.
	"heavy_industry": {"frames": ["industryhh1.png", "industryhh2.png",
		"industryhh3.png", "industryhh4.png", "industryhh5.png",
		"industryhh6.png", "industryhh7.png", "industryhh8.png"],
		"anim_fps": 8.0},

	# ---------------- Power ----------------
	# low-tech windmill: use the working (w) variant, blades 1..3.
	"windmill": {"frames": ["windmill1w.png", "windmill2w.png",
		"windmill3w.png"], "anim_fps": 6.0},
	# hi-tech wind farm: no dedicated sprite in this set; reuse windmill.
	"wind_power": {"frames": ["windmill1w.png", "windmill2w.png",
		"windmill3w.png"], "anim_fps": 6.0},
	# coal power station stock level empty->full (powerscoal-*).
	"coal_power": {"frames": ["powerscoal-empty.png", "powerscoal-low.png",
		"powerscoal-med.png", "powerscoal-full.png"], "anim_fps": 0.0},
	"solar_power": {"frames": ["powerssolar.png"], "anim_fps": 0.0},
	# substation: R (no green power), RG, G variants by power state.
	"substation": {"frames": ["substation-R.png", "substation-RG.png",
		"substation-G.png"], "anim_fps": 0.0},

	# ---------------- Transport ----------------
	# Directional tiles are resolved at runtime via transport_frame(); these
	# defaults are the straight (lr) variants used when no neighbours connect.
	"track": {"frames": ["tracklr.png"], "anim_fps": 0.0},
	"road": {"frames": ["roadlr.png"], "anim_fps": 0.0},
	"rail": {"frames": ["raillr.png"], "anim_fps": 0.0},

	# ---------------- Services ----------------
	# market stock level empty->full.
	"market": {"frames": ["market-empty.png", "market-low.png",
		"market-med.png", "market-full.png"], "anim_fps": 0.0},
	"health": {"frames": ["health.png"], "anim_fps": 0.0},
	# fire station animation 1..10.
	"fire_station": {"frames": ["firestation1.png", "firestation2.png",
		"firestation3.png", "firestation4.png", "firestation5.png",
		"firestation6.png", "firestation7.png", "firestation8.png",
		"firestation9.png", "firestation10.png"], "anim_fps": 6.0},
	# sports court animation 1..7.
	"cricket": {"frames": ["cricket1.png", "cricket2.png", "cricket3.png",
		"cricket4.png", "cricket5.png", "cricket6.png", "cricket7.png"],
		"anim_fps": 5.0},
	# park: plane (grass) variant; a lake variant also exists.
	"park": {"frames": ["parkland-plane.png", "parkland-lake.png"],
		"anim_fps": 0.0},

	# ---------------- Technology ----------------
	# school static plus the swing animation frames.
	"school": {"frames": ["school-static.png", "school0.png"], "anim_fps": 0.0},
	"university": {"frames": ["university.png"], "anim_fps": 0.0},
	# monument build stages 0..5.
	"monument": {"frames": ["monument0.png", "monument1.png", "monument2.png",
		"monument3.png", "monument4.png", "monument5.png"], "anim_fps": 0.0},

	# ---------------- Waste ----------------
	# landfill tip fill stages 0..8.
	"tip": {"frames": ["tip0.png", "tip1.png", "tip2.png", "tip3.png",
		"tip4.png", "tip5.png", "tip6.png", "tip7.png", "tip8.png"],
		"anim_fps": 0.0},
	"recycle": {"frames": ["recycle-centre.png"], "anim_fps": 0.0},

	# ---------------- Special ----------------
	"port": {"frames": ["ex_port.png"], "anim_fps": 0.0},
	# rocket build stages 1..7 (rocketflown is the post-launch sprite).
	"rocket": {"frames": ["rocket1.png", "rocket2.png", "rocket3.png",
		"rocket4.png", "rocket5.png", "rocket6.png", "rocket7.png"],
		"anim_fps": 0.0},
	"power_line": {"frames": ["powerlhl.png"], "anim_fps": 0.0},
	"shanty": {"frames": ["shanty.png"], "anim_fps": 0.0},
}

# Buildings whose (anim_fps==0) frame set represents a STOCK / FILL LEVEL rather
# than just on/off: the displayed frame should track how full the building is
# (empty → low → med → full, or a farm's crop-growth stages). Without this the
# renderer only ever shows the first or last frame, so a half-full market looks
# either empty or full. See Main._building_frame.
const LEVEL_FRAMED := {
	"farm": true, "coal_mine": true, "light_industry": true,
	"coal_power": true, "market": true, "tip": true,
}

## True if this building's static frame set encodes a stock/fill level.
static func is_level_framed(id: String) -> bool:
	return LEVEL_FRAMED.has(id)

# Direction ordering used in lincity transport filenames: l, u, d, r.
const _DIR_ORDER := ["l", "u", "d", "r"]


## Reads offsets.json once and caches {filename: Vector2}.
static func load_offsets() -> Dictionary:
	if _offsets_loaded:
		return _offsets
	_offsets_loaded = true
	_offsets = {}
	if not FileAccess.file_exists(OFFSETS_PATH):
		push_warning("TileSprites: offsets.json not found at " + OFFSETS_PATH)
		return _offsets
	var f := FileAccess.open(OFFSETS_PATH, FileAccess.READ)
	if f == null:
		push_warning("TileSprites: could not open " + OFFSETS_PATH)
		return _offsets
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("TileSprites: offsets.json did not parse to a Dictionary")
		return _offsets
	var raw: Dictionary = parsed
	for key in raw.keys():
		var pair: Variant = raw[key]
		if typeof(pair) == TYPE_ARRAY and (pair as Array).size() >= 2:
			var arr: Array = pair
			_offsets[String(key)] = Vector2(float(arr[0]), float(arr[1]))
	return _offsets


## Bottom-center anchor for an image, or DEFAULT_OFFSET if unknown.
static func get_offset(filename: String) -> Vector2:
	var offs := load_offsets()
	if offs.has(filename):
		var v: Vector2 = offs[filename]
		return v
	return DEFAULT_OFFSET


## Ordered frame filename list for a building / terrain id ([] if none).
static func frames_for(id: String) -> Array:
	if not SPRITES.has(id):
		return []
	var entry: Dictionary = SPRITES[id]
	var frames: Array = entry.get("frames", [])
	return frames


## Animation rate for an id (0.0 = static / state-selected).
static func anim_fps_for(id: String) -> float:
	if not SPRITES.has(id):
		return 0.0
	var entry: Dictionary = SPRITES[id]
	return float(entry.get("anim_fps", 0.0))


## Loads (and caches) the texture for a tile filename, or null if missing.
static func texture_for(filename: String) -> Texture2D:
	if _textures.has(filename):
		var cached: Variant = _textures[filename]
		return cached as Texture2D
	var path := TILES_DIR + filename
	if not ResourceLoader.exists(path):
		_textures[filename] = null
		return null
	var res: Variant = ResourceLoader.load(path)
	var tex: Texture2D = res as Texture2D
	_textures[filename] = tex
	return tex


## Directional transport tile filename for the given connected directions.
## `kind` is "track" / "road" / "rail"; `dirs` is a subset of
## ["l","u","d","r"]. lincity names tiles by concatenating the connected
## directions in the order l,u,d,r (e.g. roadludr, tracklud, railur). If no
## exact tile exists for that combination, falls back to the straight `lr`
## variant.
static func transport_frame(kind: String, dirs: Array) -> String:
	var suffix := ""
	for d in _DIR_ORDER:
		if dirs.has(d):
			suffix += d
	var candidate := kind + suffix + ".png"
	if ResourceLoader.exists(TILES_DIR + candidate):
		return candidate
	# Fall back to the straight (left-right) variant.
	return kind + "lr.png"

## Directional power-line tile. Names are powerl + <code> + <state>, where the
## straights use h (l+r) and v (u+d), and the state is l (live) or d (dead).
static func power_line_frame(dirs: Array, live: bool) -> String:
	var hl: bool = dirs.has("l")
	var hu: bool = dirs.has("u")
	var hd: bool = dirs.has("d")
	var hr: bool = dirs.has("r")
	var count := int(hl) + int(hu) + int(hd) + int(hr)
	var code := "h"
	if count >= 4:
		code = "ludr"
	elif count == 3:
		if not hr: code = "ldu"
		elif not hu: code = "ldr"
		elif not hd: code = "lur"
		else: code = "udr"
	elif count == 2:
		if hl and hr: code = "h"
		elif hu and hd: code = "v"
		elif hl and hu: code = "lu"
		elif hl and hd: code = "ld"
		elif hr and hu: code = "ru"
		else: code = "rd"
	else:
		code = "v" if (hu or hd) else "h"
	var state := "l" if live else "d"
	var candidate := "powerl" + code + state + ".png"
	if ResourceLoader.exists(TILES_DIR + candidate):
		return candidate
	return "powerlhl.png"

## Bridge tile for transport crossing a river. Flat spans come in _0 (horizontal)
## and _90 (vertical); the tiles where the bridge meets land are sloped ramps
## (bridge_<kind>_slope1_<angle>). `ramp_dir` is "" for a flat span, or the
## compass dir ("l"/"r"/"u"/"d") of the land the ramp climbs toward.
static func bridge_frame(kind: String, dirs: Array, ramp_dir: String = "") -> String:
	if ramp_dir != "":
		var ang: String = {"r": "0", "d": "90", "l": "180", "u": "270"}.get(ramp_dir, "0")
		var slope := "bridge_" + kind + "_slope1_" + ang + ".png"
		if ResourceLoader.exists(TILES_DIR + slope):
			return slope
		# fall through to a flat span if the slope art is missing for this kind
	var vertical: bool = (dirs.has("u") or dirs.has("d")) and not (dirs.has("l") or dirs.has("r"))
	var orient := "90" if vertical else "0"
	var candidate := "bridge_" + kind + "_" + orient + ".png"
	if ResourceLoader.exists(TILES_DIR + candidate):
		return candidate
	return "bridge_road_0.png"
