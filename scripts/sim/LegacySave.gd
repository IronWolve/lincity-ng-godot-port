class_name LegacySave
extends RefCounted
## Reads (and writes) the original lincity-ng save format: gzip-compressed XML
## (`<lc-game ldsv-version="2130">`), used by the bundled .scn.gz scenarios and
## the original game's .sav files. Maps the original GROUP_* numbers + per-tile
## terrain onto this port's World.

const C = preload("res://scripts/sim/Commodities.gd")

# original GROUP_* number -> this port's building id ("" = terrain/skip)
const GROUP_TO_ID := {
	1: "power_line", 2: "solar_power", 3: "substation", 4: "residence_ll", 5: "farm",
	6: "market", 7: "track", 8: "coal_mine", 9: "rail", 10: "coal_power", 11: "road",
	12: "light_industry", 13: "university", 14: "commune", 15: "ore_mine", 16: "tip",
	17: "port", 18: "heavy_industry", 19: "park", 20: "recycle", 22: "health",
	23: "rocket", 24: "windmill", 25: "monument", 26: "school", 27: "blacksmith",
	28: "mill", 29: "pottery", 30: "fire_station", 31: "cricket", 33: "shanty",
	36: "residence_ml", 37: "residence_hl", 38: "residence_lh", 39: "residence_mh",
	40: "residence_hh", 41: "water_well", 46: "track", 47: "road", 48: "rail",
	49: "wind_power", 50: "park",
}
# id -> original group (for saving). First match wins for shared ids.
const ID_TO_GROUP := {
	"power_line": 1, "solar_power": 2, "substation": 3, "residence_ll": 4, "farm": 5,
	"market": 6, "track": 7, "coal_mine": 8, "rail": 9, "coal_power": 10, "road": 11,
	"light_industry": 12, "university": 13, "commune": 14, "ore_mine": 15, "tip": 16,
	"port": 17, "heavy_industry": 18, "park": 19, "recycle": 20, "health": 22,
	"rocket": 23, "windmill": 24, "monument": 25, "school": 26, "blacksmith": 27,
	"mill": 28, "pottery": 29, "fire_station": 30, "cricket": 31, "shanty": 33,
	"residence_ml": 36, "residence_hl": 37, "residence_lh": 38, "residence_mh": 39,
	"residence_hh": 40, "water_well": 41,
	"wind_power": 49,
}
# original commodity tag name -> this port's Commodity enum
const COMMOD := {
	"food": C.FOOD, "labor": C.LABOR, "coal": C.COAL, "goods": C.GOODS, "ore": C.ORE,
	"steel": C.STEEL, "waste": C.WASTE, "lovolt": C.LOVOLT, "hivolt": C.HIVOLT, "water": C.WATER,
}
const STD_NAME := {
	C.FOOD: "food", C.LABOR: "labor", C.COAL: "coal", C.GOODS: "goods", C.ORE: "ore",
	C.STEEL: "steel", C.WASTE: "waste", C.LOVOLT: "lovolt", C.HIVOLT: "hivolt", C.WATER: "water",
}

const F_LAKE := 0x01000000
const F_RIVER := 0x02000000
const F_UGW := 0x20000000

static func is_legacy(path: String) -> bool:
	var p := path.to_lower()
	return p.ends_with(".scn.gz") or p.ends_with(".sav") or p.ends_with(".scn") \
		or p.ends_with(".gz") or p.ends_with(".xml")

# ------------------------------------------------------------------ load

static func load_file(path: String) -> World:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var bytes := f.get_buffer(f.get_length())
	f.close()
	var text: String
	if bytes.size() >= 2 and bytes[0] == 0x1f and bytes[1] == 0x8b:   # gzip magic
		var raw := bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_GZIP)
		text = raw.get_string_from_utf8()
	else:
		text = bytes.get_string_from_utf8()
	if text == "" or not text.contains("lc-game"):
		return null
	return _parse(text)

static func _glob_int(text: String, tag: String, def_val: int) -> int:
	var a := text.find("<" + tag + ">")
	if a < 0:
		return def_val
	a += tag.length() + 2
	var b := text.find("</" + tag + ">", a)
	if b < 0:
		return def_val
	return int(text.substr(a, b - a))

static func _parse(text: String) -> World:
	var side := _glob_int(text, "world_side_len", 100)
	World.WIDTH = side
	World.HEIGHT = side
	var world := World.new()
	world.total_time = _glob_int(text, "total_time", 0)
	world.people_pool = _glob_int(text, "people_pool", 100)
	world.total_money = _glob_int(text, "total_money", 100000)
	world.tech_level = clampf(_glob_int(text, "tech_level", 0) / 10000.0, 0.0, 100.0)
	world.coal_surveyed = true
	# clear generated terrain (we overwrite from the file)
	world.underground_water.fill(0)
	world.is_river.fill(0)
	world.trees.fill(0)
	for i in range(world.pollution.size()):
		world.pollution[i] = 0.0

	var p := XMLParser.new()
	if p.open_buffer(text.to_utf8_buffer()) != OK:
		return world
	var cur := ""           # "MapTile" / "Construction" / ""
	var cur_field := ""
	var ax := 0
	var ay := 0
	var grp := 0
	var fields := {}
	while p.read() == OK:
		var nt := p.get_node_type()
		if nt == XMLParser.NODE_ELEMENT:
			var nm := p.get_node_name()
			if nm == "MapTile" or nm == "Construction":
				cur = nm
				cur_field = ""
				fields = {}
				ax = int(p.get_named_attribute_value_safe("map-x"))
				ay = int(p.get_named_attribute_value_safe("map-y"))
				grp = int(p.get_named_attribute_value_safe("group"))
				if p.is_empty():
					_apply(world, cur, ax, ay, grp, fields)
					cur = ""
			elif cur != "":
				cur_field = nm
		elif nt == XMLParser.NODE_TEXT:
			if cur != "" and cur_field != "":
				fields[cur_field] = p.get_node_data().strip_edges()
		elif nt == XMLParser.NODE_ELEMENT_END:
			var en := p.get_node_name()
			if en == cur:
				_apply(world, cur, ax, ay, grp, fields)
				cur = ""
			elif en == cur_field:
				cur_field = ""
	return world

static func _apply(world: World, kind: String, x: int, y: int, grp: int, fields: Dictionary) -> void:
	if not world.in_bounds(x, y):
		return
	var i := world.idx(x, y)
	if kind == "MapTile":
		world.ore_reserve[i] = float(fields.get("ore", "0"))
		world.coal_reserve[i] = float(fields.get("coal", "0"))
		world.altitude[i] = float(fields.get("altitude", "0"))
		world.pollution[i] = float(fields.get("air_pol", "0"))
		var flags := int(fields.get("flags", "0"))
		var ttype := int(fields.get("type", "0"))
		if flags & F_UGW:
			world.underground_water[i] = 1
		if ttype == 21 or (flags & (F_RIVER | F_LAKE)):
			world.is_river[i] = 1
		if ttype == 43 or ttype == 44 or ttype == 45:
			world.trees[i] = 1
	else:   # Construction
		var id: String = GROUP_TO_ID.get(grp, "")
		if id == "":
			return
		var c := world.place_free(id, x, y)
		if c == null:
			return
		for tag in COMMOD:
			if fields.has(tag):
				c.inv[COMMOD[tag]] = float(fields[tag])
		if fields.has("local_population"):
			c.population = int(fields["local_population"])
		if fields.has("flags") and (int(fields["flags"]) & 0x100) == 0:
			pass   # not evacuating; nothing to do

# ------------------------------------------------------------------ save

## Write the world in the original gzip-XML format (best effort: fields this port
## doesn't model are written as sensible defaults).
static func save_file(world: World, path: String) -> bool:
	var sb := PackedStringArray()
	sb.append('<?xml version="1.0" encoding="UTF-8"?>\n')
	sb.append('<lc-game ldsv-version="2130"><globals>')
	sb.append("<world_side_len>%d</world_side_len>" % World.WIDTH)
	sb.append("<total_time>%d</total_time>" % world.total_time)
	sb.append("<people_pool>%d</people_pool>" % world.people_pool)
	sb.append("<total_money>%d</total_money>" % world.total_money)
	sb.append("<tech_level>%d</tech_level>" % int(world.tech_level * 10000.0))
	sb.append("<highest_tech_level>%d</highest_tech_level>" % int(world.tech_level * 10000.0))
	sb.append("</globals>")
	# tiles
	for y in range(World.HEIGHT):
		for x in range(World.WIDTH):
			var i := world.idx(x, y)
			var c: Construction = world.grid[i]
			var ttype := 0
			if c != null:
				ttype = ID_TO_GROUP.get(c.id, 0)
			elif world.is_river[i] != 0:
				ttype = 21
			elif world.trees[i] != 0:
				ttype = 43
			var flags := 0
			if world.underground_water[i] != 0:
				flags |= F_UGW
			if world.is_river[i] != 0:
				flags |= F_RIVER
			sb.append('<MapTile group="%d" map-x="%d" map-y="%d"><type>%d</type><flags>%d</flags><air_pol>%d</air_pol><ore>%d</ore><coal>%d</coal><altitude>%d</altitude><ecotable>0</ecotable><wastes>0</wastes><grd_pol>0</grd_pol><water_alt>0</water_alt><water_pol>0</water_pol><water_next>0</water_next><int1>0</int1><int2>0</int2><int3>0</int3><int4>0</int4></MapTile>' % [
				ttype, x, y, ttype, flags, int(world.pollution[i]),
				int(world.ore_reserve[i]), int(world.coal_reserve[i]), int(world.altitude[i])])
	# constructions (one per building, anchored at its origin)
	for cc in world.constructions:
		var con: Construction = cc
		if not ID_TO_GROUP.has(con.id):
			continue
		var inner := ""
		for ci in range(C.COUNT):
			if con.inv[ci] > 0.0:
				inner += "<%s>%d</%s>" % [STD_NAME[ci], int(con.inv[ci]), STD_NAME[ci]]
		inner += "<flags>0</flags>"
		if con.is_residence() or con.is_shanty():
			inner += "<local_population>%d</local_population>" % con.population
		sb.append('<Construction group="%d" map-x="%d" map-y="%d">%s</Construction>' % [
			ID_TO_GROUP[con.id], con.origin.x, con.origin.y, inner])
	sb.append("</lc-game>\n")

	var text := "".join(sb)
	var gz := text.to_utf8_buffer().compress(FileAccess.COMPRESSION_GZIP)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_buffer(gz)
	f.close()
	return true
