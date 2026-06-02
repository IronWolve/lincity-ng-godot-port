class_name SaveLoad
extends RefCounted
## Serialize/deserialize a World to/from JSON for save games.
## Terrain arrays are stored as base64 of their raw bytes; constructions are
## stored as plain dicts. Derived Construction fields (def, network_id,
## active_ratio, desirability) are NOT saved — they are recomputed.

const C = preload("res://scripts/sim/Commodities.gd")

const SAVE_VERSION := 1

# --- serialization ---

## Serialize the full game state to a plain (JSON-safe) Dictionary.
static func to_dict(world: World) -> Dictionary:
	var constructions := []
	for c in world.constructions:
		# JSON object keys must be strings, so stringify the commodity ids.
		var inv := {}
		for k in range(C.COUNT):
			if c.inv[k] != 0.0:
				inv[str(k)] = c.inv[k]
		constructions.append({
			"id": c.id,
			"x": c.origin.x,
			"y": c.origin.y,
			"size": c.size,
			"inv": inv,
			"population": c.population,
			"water_fraction": c.water_fraction,
		})
	return {
		"version": SAVE_VERSION,
		"width": World.WIDTH,
		"height": World.HEIGHT,
		# terrain: raw bytes -> base64 (compact, round-trips exactly)
		"underground_water": Marshalls.raw_to_base64(world.underground_water),
		"is_river": Marshalls.raw_to_base64(world.is_river),
		"pollution": Marshalls.raw_to_base64(world.pollution.to_byte_array()),
		# global economy
		"total_money": world.total_money,
		"tech_level": world.tech_level,
		"people_pool": world.people_pool,
		"total_time": world.total_time,
		"stats": world.stats.duplicate(),
		"constructions": constructions,
	}

## Build a fresh World and overwrite its terrain/state from `data`.
static func from_dict(data: Dictionary) -> World:
	# restore the map size first so the world builds correctly-sized arrays
	if data.has("width"):
		World.WIDTH = int(data["width"])
	if data.has("height"):
		World.HEIGHT = int(data["height"])
	var world := World.new()

	# --- terrain (overwrite the generated terrain) ---
	if data.has("underground_water"):
		var uw: String = data["underground_water"]
		world.underground_water = Marshalls.base64_to_raw(uw)
	if data.has("is_river"):
		var ir: String = data["is_river"]
		world.is_river = Marshalls.base64_to_raw(ir)
	if data.has("pollution"):
		var poll_b64: String = data["pollution"]
		var poll_bytes := Marshalls.base64_to_raw(poll_b64)
		world.pollution = poll_bytes.to_float32_array()

	# --- global economy (JSON numbers come back as float; cast ints) ---
	if data.has("total_money"):
		world.total_money = int(data["total_money"])
	if data.has("tech_level"):
		world.tech_level = float(data["tech_level"])
	if data.has("people_pool"):
		world.people_pool = int(data["people_pool"])
	if data.has("total_time"):
		world.total_time = int(data["total_time"])
	if data.has("stats"):
		var stats: Dictionary = data["stats"]
		# merge into the existing stats so any missing keys keep defaults
		for k in stats:
			world.stats[k] = stats[k]

	# --- constructions & occupancy grid ---
	world.grid.resize(World.WIDTH * World.HEIGHT)
	world.grid.fill(null)
	world.constructions = []
	if data.has("constructions"):
		var cons: Array = data["constructions"]
		for entry in cons:
			var cd: Dictionary = entry
			var cid: String = cd["id"]
			var px: int = int(cd["x"])
			var py: int = int(cd["y"])
			var c := Construction.new(cid, Vector2i(px, py))
			c.size = int(cd.get("size", c.size))
			c.population = int(cd.get("population", 0))

			# refill inventory: JSON keys are strings -> back to int commodity ids
			if cd.has("inv"):
				var inv: Dictionary = cd["inv"]
				for sk in inv:
					var ck: int = int(sk)
					if ck >= 0 and ck < C.COUNT:
						c.inv[ck] = float(inv[sk])

			# water_fraction: use saved value, else recompute from terrain
			if cd.has("water_fraction"):
				c.water_fraction = float(cd["water_fraction"])
			else:
				c.water_fraction = world._water_fraction(c)

			# insert directly (do NOT call World.place — no cost/validation)
			for t in c.tiles():
				if world.in_bounds(t.x, t.y):
					world.grid[world.idx(t.x, t.y)] = c
			world.constructions.append(c)

	return world

# --- file I/O ---

static func _path(slot: String) -> String:
	return "user://%s.json" % slot

## Write the world to user://<slot>.json. Returns true on success.
static func save_game(world: World, slot: String = "save1") -> bool:
	var text := JSON.stringify(to_dict(world))
	var f := FileAccess.open(_path(slot), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true

## Lightweight metadata for a slot (without a full load): {exists, year, money, pop}.
static func slot_info(slot: String) -> Dictionary:
	var path := _path(slot)
	if not FileAccess.file_exists(path):
		return {"exists": false}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"exists": false}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return {"exists": false}
	var d: Dictionary = parsed
	var stats: Dictionary = d.get("stats", {})
	return {
		"exists": true,
		"year": int(d.get("total_time", 0)) / 1200,
		"money": int(d.get("total_money", 0)),
		"pop": int(stats.get("population", 0)),
	}

## Read a world from user://<slot>.json, or null on missing/parse failure.
static func load_game(slot: String = "save1") -> World:
	var path := _path(slot)
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return null
	return from_dict(parsed)

static func has_save(slot: String = "save1") -> bool:
	return FileAccess.file_exists(_path(slot))
