class_name World
extends RefCounted
## The game world: terrain grid, placed constructions, and global state
## (money, tech level, the unhoused people pool, and yearly stats).

const C = preload("res://scripts/sim/Commodities.gd")

# configurable map size (set before World.new() for a new game); static so
# World.WIDTH / World.HEIGHT keep working everywhere.
static var WIDTH := 64
static var HEIGHT := 64
const DAYS_PER_MONTH := 100
const DAYS_PER_YEAR := 1200

# --- terrain ---
# underground_water[idx] : bool  -> green/fertile tile (farms, wells, parks)
# is_river[idx]          : bool  -> open water (impassable, needs bridge)
var underground_water := PackedByteArray()
var is_river := PackedByteArray()
var trees := PackedByteArray()           # decorative forest on a bare tile
var altitude := PackedFloat32Array()     # terrain height (visual + gen)
var pollution := PackedFloat32Array()   # per-tile pollution level
var ore_reserve := PackedFloat32Array()  # buried ore per tile
var coal_reserve := PackedFloat32Array() # buried coal per tile (in seams)
var burnt := {}                          # idx -> tick when the ruin clears
var coal_surveyed := false               # has the $1M coal survey been done?
var gen_type := "delta"                  # terrain generator used

# service-cover grids, recomputed each tick (1 = covered)
var cover_health := PackedByteArray()
var cover_fire := PackedByteArray()
var cover_cricket := PackedByteArray()
var cover_market := PackedByteArray()

# --- occupancy --- index -> Construction (shared ref across footprint), or null
var grid := []                          # Array of Construction (null when empty)
var constructions := []                 # Array[Construction], one entry per building

# --- global economy ---
var total_money: int = 100000
var tech_level: float = 0.0             # percent 0..100
var people_pool: int = 100              # unhoused population waiting for housing
var total_time: int = 0                 # tick counter (days)

# --- running stats (refreshed by the simulation) ---
var stats := {
	"population": 0,
	"housed": 0,
	"unemployed": 0,
	"starving": 0,
	"shanties": 0,
	"pollution_total": 0.0,
	# yearly accumulators
	"income_tax": 0, "goods_tax": 0, "coal_tax": 0, "export": 0,
	"dole": 0, "interest": 0, "upkeep": 0, "construction": 0,
	"year_balance": 0,
}

var map_seed: int = 12345

# Set true whenever a construction is added/removed so the simulation rebuilds its
# cached transport/power networks (otherwise it reuses them — networks only change
# when the layout changes, not every tick).
var topology_dirty := true

# monthly time-series for the Eco graphs (capped ring of recent samples)
var history := {
	"Population": PackedFloat32Array(),
	"Money": PackedFloat32Array(),
	"Tech": PackedFloat32Array(),
	"Pollution": PackedFloat32Array(),
	"Unemployed": PackedFloat32Array(),
}

func _init(seed_value: int = 12345, generator: String = "delta") -> void:
	map_seed = seed_value
	gen_type = generator
	grid.resize(WIDTH * HEIGHT)
	grid.fill(null)
	var n := WIDTH * HEIGHT
	underground_water.resize(n)
	is_river.resize(n)
	trees.resize(n)
	altitude.resize(n)
	pollution.resize(n)
	ore_reserve.resize(n)
	coal_reserve.resize(n)
	cover_health.resize(n)
	cover_fire.resize(n)
	cover_cricket.resize(n)
	cover_market.resize(n)
	_generate_terrain()

func idx(x: int, y: int) -> int:
	return y * WIDTH + x

func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and x < WIDTH and y >= 0 and y < HEIGHT

func at(x: int, y: int) -> Construction:
	if not in_bounds(x, y):
		return null
	return grid[idx(x, y)]

func has_uground_water(x: int, y: int) -> bool:
	return in_bounds(x, y) and underground_water[idx(x, y)] != 0

func river_at(x: int, y: int) -> bool:
	return in_bounds(x, y) and is_river[idx(x, y)] != 0

# --- terrain generation with a few generator types ---
func _generate_terrain() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = map_seed
	# generator parameters: water-spread radius, fertile-patch chance, tree density
	var water_reach := 8
	var patch_chance := 0.35
	var tree_density := 0.10
	var river_width := 2
	match gen_type:
		"desert":
			water_reach = 4; patch_chance = 0.10; tree_density = 0.03; river_width = 1
		"temperate":
			water_reach = 10; patch_chance = 0.45; tree_density = 0.20
		"swamp":
			water_reach = 14; patch_chance = 0.60; tree_density = 0.28; river_width = 3
		"none_trees":
			tree_density = 0.0
		_:
			pass   # "delta" defaults
	# gentle altitude noise (visual / future slopes)
	for y in range(HEIGHT):
		for x in range(WIDTH):
			altitude[idx(x, y)] = sin(x * 0.13) * cos(y * 0.11) * 2.0 + rng.randf() * 0.5
	# a meandering river
	var rx := WIDTH / 2
	for y in range(HEIGHT):
		rx += rng.randi_range(-1, 1)
		rx = clampi(rx, 4, WIDTH - 5)
		for w in range(river_width):
			if in_bounds(rx + w, y):
				is_river[idx(rx + w, y)] = 1
	# swamp/temperate also scatter lakes
	if gen_type == "swamp" or gen_type == "temperate":
		for s in range(6 if gen_type == "swamp" else 3):
			var lx := rng.randi_range(4, WIDTH - 5)
			var ly := rng.randi_range(4, HEIGHT - 5)
			var lr := rng.randi_range(2, 4)
			for yy in range(ly - lr, ly + lr):
				for xx in range(lx - lr, lx + lr):
					if in_bounds(xx, yy) and Vector2(xx - lx, yy - ly).length() <= lr:
						is_river[idx(xx, yy)] = 1
	# underground water near water + scattered patches
	for y in range(HEIGHT):
		for x in range(WIDTH):
			if is_river[idx(x, y)] != 0:
				continue
			var near_water := false
			for d in range(water_reach):
				if river_at(x - d, y) or river_at(x + d, y) \
						or river_at(x, y - d) or river_at(x, y + d):
					near_water = true
					break
			if near_water or rng.randf() < patch_chance:
				underground_water[idx(x, y)] = 1
	# trees on fertile, dry tiles
	for y in range(HEIGHT):
		for x in range(WIDTH):
			if is_river[idx(x, y)] == 0 and underground_water[idx(x, y)] != 0 \
					and rng.randf() < tree_density:
				trees[idx(x, y)] = 1
	# ore everywhere; coal in seams
	for y in range(HEIGHT):
		for x in range(WIDTH):
			ore_reserve[idx(x, y)] = rng.randf_range(2000.0, 6000.0)
	for s in range(6):
		var sx := rng.randi_range(4, WIDTH - 5)
		var sy := rng.randi_range(4, HEIGHT - 5)
		var radius := rng.randi_range(3, 6)
		for y in range(sy - radius, sy + radius):
			for x in range(sx - radius, sx + radius):
				if in_bounds(x, y) and Vector2(x - sx, y - sy).length() <= radius:
					coal_reserve[idx(x, y)] += rng.randf_range(3000.0, 12000.0)

func tree_at(x: int, y: int) -> bool:
	return in_bounds(x, y) and trees[idx(x, y)] != 0

## Convert a construction's footprint into water (exhausted ore mine -> lake).
func make_lake(c: Construction) -> void:
	for t in c.tiles():
		if in_bounds(t.x, t.y):
			is_river[idx(t.x, t.y)] = 1
			trees[idx(t.x, t.y)] = 0

## Mark a footprint as burnt ruin until `clear_tick`.
func set_burnt(c: Construction, clear_tick: int) -> void:
	for t in c.tiles():
		if in_bounds(t.x, t.y):
			burnt[idx(t.x, t.y)] = clear_tick

func ore_reserve_at(c: Construction) -> float:
	var sum := 0.0
	for t in c.tiles():
		sum += ore_reserve[idx(t.x, t.y)]
	return sum

func coal_reserve_at(c: Construction) -> float:
	var sum := 0.0
	for t in c.tiles():
		sum += coal_reserve[idx(t.x, t.y)]
	return sum

## Draw `amount` from the named reserve under a construction; returns amount drawn.
func draw_reserve(c: Construction, kind: String, amount: float) -> float:
	var arr := ore_reserve if kind == "ore" else coal_reserve
	var drawn := 0.0
	for t in c.tiles():
		if amount <= 0.0:
			break
		var i := idx(t.x, t.y)
		var take: float = min(arr[i], amount)
		arr[i] -= take
		drawn += take
		amount -= take
	return drawn

## Stamp a filled disc of `radius` (centred on `cc`) into a cover grid.
func stamp_cover(grid_arr: PackedByteArray, cx: float, cy: float, radius: float) -> void:
	var r := int(ceil(radius))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var px := int(cx) + dx
			var py := int(cy) + dy
			if in_bounds(px, py) and Vector2(dx, dy).length() <= radius:
				grid_arr[idx(px, py)] = 1

func covered(grid_arr: PackedByteArray, c: Construction) -> bool:
	for t in c.tiles():
		if grid_arr[idx(t.x, t.y)] != 0:
			return true
	return false

# --- placement validation & mutation ---

## Can a `size`x`size` building anchored at (x,y) be placed?
func can_place(building_id: String, x: int, y: int) -> bool:
	var d := BuildingDefs.get_def(building_id)
	if d.is_empty():
		return false
	var s: int = d.get("size", 1)
	var transport: bool = d.get("is_transport", false)
	for dy in range(s):
		for dx in range(s):
			var tx := x + dx
			var ty := y + dy
			if not in_bounds(tx, ty):
				return false
			if grid[idx(tx, ty)] != null:
				return false
			# only transport may bridge a river; everything else needs dry land
			if is_river[idx(tx, ty)] != 0 and not transport:
				return false
	return true

## Place a building. Returns the Construction or null on failure.
## Deducts the (tech-scaled) cost from the treasury.
func place(building_id: String, x: int, y: int) -> Construction:
	if not can_place(building_id, x, y):
		return null
	# tech-gated: can't build until the required technology level is reached
	if tech_level < float(BuildingDefs.get_def(building_id).get("tech", 0.0)):
		return null
	var cost := BuildingDefs.build_cost(building_id, tech_level)
	# transport over a river is a (much more expensive) bridge
	var d := BuildingDefs.get_def(building_id)
	if d.get("is_transport", false) and is_river[idx(x, y)] != 0:
		cost *= 30   # bridge factor
	# can't afford new paid construction while in the red
	if cost > 0 and total_money < 0:
		return null
	var c := Construction.new(building_id, Vector2i(x, y))
	for t in c.tiles():
		var i := idx(t.x, t.y)
		grid[i] = c
		trees[i] = 0          # clear forest under the building
		burnt.erase(i)        # clear any ruin
	c.water_fraction = _water_fraction(c)
	constructions.append(c)
	total_money -= cost
	stats["construction"] += cost
	topology_dirty = true
	return c

## Place without cost / debt checks (used by scenarios & save-load).
func place_free(building_id: String, x: int, y: int) -> Construction:
	if not can_place(building_id, x, y):
		return null
	var c := Construction.new(building_id, Vector2i(x, y))
	for t in c.tiles():
		var i := idx(t.x, t.y)
		grid[i] = c
		trees[i] = 0
		burnt.erase(i)
	c.water_fraction = _water_fraction(c)
	constructions.append(c)
	topology_dirty = true
	return c

func bulldoze(x: int, y: int) -> bool:
	var c := at(x, y)
	if c == null:
		return false
	if c.is_residence():
		people_pool += c.population
	for t in c.tiles():
		grid[idx(t.x, t.y)] = null
	constructions.erase(c)
	total_money -= int(c.def.get("bul_cost", 1))
	topology_dirty = true
	return true

func _water_fraction(c: Construction) -> float:
	var wet := 0
	var total := 0
	for t in c.tiles():
		total += 1
		if has_uground_water(t.x, t.y):
			wet += 1
	return float(wet) / float(total) if total > 0 else 0.0
