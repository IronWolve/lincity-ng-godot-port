class_name BuildingDefs
extends RefCounted
## Data-driven catalogue of building types, ported from the lincity-ng source
## (src/lincity/modules/*.hpp).
##
## Each def is a Dictionary. Recipe amounts are per simulation tick (1 day).
## `tech` is the required tech level as a percentage (0..100), matching the
## in-game help. Final build cost = cost * (1 + cost_mul * tech_level/100).
##
## Categories drive the build toolbar grouping.

const C = preload("res://scripts/sim/Commodities.gd")

# --- category ids ---
const CAT_HOUSING := "Housing"
const CAT_FOOD := "Food & Raw"
const CAT_INDUSTRY := "Industry"
const CAT_POWER := "Power"
const CAT_TRANSPORT := "Transport"
const CAT_SERVICE := "Services"
const CAT_TECH := "Technology"
const CAT_WASTE := "Waste"
const CAT_SPECIAL := "Special"

# Defaults applied to every def when a key is missing.
const _DEFAULTS := {
	"size": 1,
	"cost": 0,
	"cost_mul": 0.0,
	"bul_cost": 1,
	"tech": 0.0,
	"fire_chance": 0,
	"pollution": 0,        # base pollution emitted per tick when active
	"running_cost": 0,     # quid per tick while active
	"range": 0,            # service radius (0 = none)
	"max_pop": 0,
	"produces": {},        # {commodity: amount per tick}
	"consumes": {},        # {commodity: amount per tick}
	"storage": {},         # {commodity: max capacity}
	"is_residence": false,
	"is_transport": false,
	"is_market": false,
	"is_power": false,           # high-voltage generator
	"is_power_line": false,      # carries high-voltage
	"is_shanty": false,
	"buildable": true,           # shown in the build toolbar
	"capacity": 0.0,             # transport throughput per commodity per tick
	"build_labor": 0,            # total labor to construct (monument/rocket); 0 = instant
	"needs_water_tiles": false,  # output scales with underground water (farm/commune/well)
	"uses_reserve": "",          # "ore" or "coal": depletes ground reserve under footprint
}

# Master table. Keys are stable string ids used in save files & UI.
static var _DEFS := {

	# ---------------- Housing ----------------
	"residence_ll": {
		"name": "Residence (low)", "cat": CAT_HOUSING, "color": Color("c98f5a"),
		"size": 3, "cost": 1000, "cost_mul": 25.0, "bul_cost": 1000,
		"fire_chance": 75, "max_pop": 50, "is_residence": true,
		"storage": {C.FOOD: 5000, C.WATER: 5000, C.LOVOLT: 8000,
			C.GOODS: 2500, C.LABOR: 2900, C.WASTE: 800},
	},
	"residence_ml": {
		"name": "Residence (med)", "cat": CAT_HOUSING, "color": Color("d4a05a"),
		"size": 3, "cost": 2000, "cost_mul": 25.0, "bul_cost": 1000,
		"fire_chance": 75, "max_pop": 100, "is_residence": true,
		"storage": {C.FOOD: 10000, C.WATER: 10000, C.LOVOLT: 16000,
			C.GOODS: 5000, C.LABOR: 5800, C.WASTE: 1600},
	},
	"residence_hl": {
		"name": "Residence (high)", "cat": CAT_HOUSING, "color": Color("e0b060"),
		"size": 3, "cost": 4000, "cost_mul": 25.0, "bul_cost": 1000,
		"fire_chance": 75, "max_pop": 200, "is_residence": true,
		"storage": {C.FOOD: 20000, C.WATER: 20000, C.LOVOLT: 32000,
			C.GOODS: 10000, C.LABOR: 11600, C.WASTE: 3200},
	},
	"residence_hh": {
		"name": "Tower block (hi-tech)", "cat": CAT_HOUSING, "color": Color("f0d070"),
		"size": 3, "cost": 3200, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 30.0, "fire_chance": 75, "max_pop": 400, "is_residence": true,
		"storage": {C.FOOD: 40000, C.WATER: 40000, C.LOVOLT: 64000,
			C.GOODS: 20000, C.LABOR: 23200, C.WASTE: 6400},
	},
	"residence_lh": {
		"name": "Residence (hi-tech, low)", "cat": CAT_HOUSING, "color": Color("d0c080"),
		"size": 3, "cost": 800, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 30.0, "fire_chance": 75, "max_pop": 100, "is_residence": true,
		"storage": {C.FOOD: 10000, C.WATER: 10000, C.LOVOLT: 16000,
			C.GOODS: 5000, C.LABOR: 5800, C.WASTE: 1600},
	},
	"residence_mh": {
		"name": "Apartments (hi-tech, med)", "cat": CAT_HOUSING, "color": Color("e0c878"),
		"size": 3, "cost": 1600, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 30.0, "fire_chance": 75, "max_pop": 200, "is_residence": true,
		"storage": {C.FOOD: 20000, C.WATER: 20000, C.LOVOLT: 32000,
			C.GOODS: 10000, C.LABOR: 11600, C.WASTE: 3200},
	},

	# ---------------- Food & raw materials ----------------
	"farm": {
		"name": "Organic Farm", "cat": CAT_FOOD, "color": Color("9acb5a"),
		"size": 4, "cost": 1000, "cost_mul": 20.0, "bul_cost": 100,
		"fire_chance": 20, "needs_water_tiles": true,
		"consumes": {C.LABOR: 13, C.LOVOLT: 50},
		"produces": {C.FOOD: 550},
		"storage": {C.LABOR: 260, C.LOVOLT: 1000, C.FOOD: 11000, C.WASTE: 120, C.WATER: 16000},
	},
	"water_well": {
		"name": "Water Well", "cat": CAT_FOOD, "color": Color("5aa0c9"),
		"size": 2, "cost": 1, "cost_mul": 2.0, "bul_cost": 1,
		"needs_water_tiles": true,
		"produces": {C.WATER: 1600},
		"storage": {C.WATER: 32000},
	},
	"commune": {
		"name": "Forest / Commune", "cat": CAT_FOOD, "color": Color("3f7d3f"),
		"size": 4, "cost": 1, "cost_mul": 2.0, "bul_cost": 1000,
		"fire_chance": 30, "needs_water_tiles": true,
		"produces": {C.COAL: 3, C.ORE: 6, C.STEEL: 2},
		"consumes": {C.WASTE: 20},
		"storage": {C.COAL: 60, C.ORE: 140, C.STEEL: 40, C.WASTE: 400, C.WATER: 1600},
	},
	"ore_mine": {
		"name": "Ore Mine", "cat": CAT_FOOD, "color": Color("8a6a4a"),
		"size": 4, "cost": 500, "cost_mul": 10.0, "bul_cost": 500000,
		"consumes": {C.LABOR: 209}, "uses_reserve": "ore",
		"produces": {C.ORE: 250},   # scaled down from 5000/batch for daily cadence
		"storage": {C.ORE: 100000, C.LABOR: 4180},
	},
	"coal_mine": {
		"name": "Coal Mine", "cat": CAT_FOOD, "color": Color("3a3a3a"),
		"size": 4, "cost": 10000, "cost_mul": 25.0, "bul_cost": 10000,
		"tech": 8.5, "fire_chance": 85, "pollution": 3, "uses_reserve": "coal",
		"consumes": {C.LABOR: 91},
		"produces": {C.COAL: 100},  # scaled down from 1000/batch
		"storage": {C.COAL: 20000, C.LABOR: 18360},
	},

	# ---------------- Industry (goods & steel) ----------------
	"pottery": {
		"name": "Pottery", "cat": CAT_INDUSTRY, "color": Color("b5651d"),
		"size": 2, "cost": 1000, "cost_mul": 25.0, "bul_cost": 1000,
		"fire_chance": 50,
		"consumes": {C.ORE: 11, C.COAL: 2, C.LABOR: 35},
		"produces": {C.GOODS: 35},
		"storage": {C.ORE: 220, C.COAL: 40, C.LABOR: 700, C.GOODS: 700},
	},
	"blacksmith": {
		"name": "Blacksmith", "cat": CAT_INDUSTRY, "color": Color("8a5a2a"),
		"size": 2, "cost": 5000, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 0.3, "fire_chance": 60, "pollution": 1,
		"consumes": {C.COAL: 1, C.STEEL: 1, C.LABOR: 35},
		"produces": {C.GOODS: 50},
		"storage": {C.COAL: 20, C.STEEL: 20, C.LABOR: 700, C.GOODS: 1000},
	},
	"mill": {
		"name": "Textile Mill", "cat": CAT_INDUSTRY, "color": Color("9a7a4a"),
		"size": 2, "cost": 10000, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 2.5, "fire_chance": 60,
		"consumes": {C.LOVOLT: 60, C.FOOD: 37, C.LABOR: 35},
		"produces": {C.GOODS: 75},
		"storage": {C.LOVOLT: 1200, C.FOOD: 740, C.COAL: 20, C.LABOR: 700, C.GOODS: 1500},
	},
	"light_industry": {
		"name": "Light Industry", "cat": CAT_INDUSTRY, "color": Color("c0c060"),
		"size": 3, "cost": 20000, "cost_mul": 25.0, "bul_cost": 20000,
		"tech": 16.0, "fire_chance": 70, "pollution": 6,
		"consumes": {C.LABOR: 59, C.ORE: 250, C.STEEL: 12, C.LOVOLT: 9000},
		"produces": {C.GOODS: 1800, C.WASTE: 90},
		"storage": {C.ORE: 2500, C.STEEL: 240, C.LABOR: 700, C.GOODS: 14400,
			C.WASTE: 720, C.LOVOLT: 144000, C.HIVOLT: 72000},
	},
	"heavy_industry": {
		"name": "Steel Works", "cat": CAT_INDUSTRY, "color": Color("707080"),
		"size": 4, "cost": 50000, "cost_mul": 20.0, "bul_cost": 70000,
		"tech": 17.0, "fire_chance": 80, "pollution": 10,
		"consumes": {C.LABOR: 46, C.ORE: 612, C.LOVOLT: 7200},
		"produces": {C.STEEL: 36, C.WASTE: 90},
		"storage": {C.ORE: 12240, C.COAL: 1440, C.STEEL: 720, C.LABOR: 1700,
			C.WASTE: 180, C.LOVOLT: 144000, C.HIVOLT: 144000},
	},

	# ---------------- Power ----------------
	"windmill": {
		"name": "Windmill (low-tech)", "cat": CAT_POWER, "color": Color("c8c8a0"),
		"size": 2, "cost": 20000, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 3.0, "fire_chance": 10, "running_cost": 1,
		"consumes": {C.LABOR: 10},
		"produces": {C.LOVOLT: 450},
		"storage": {C.LABOR: 200, C.LOVOLT: 9000},
	},
	"wind_power": {
		"name": "Wind Farm", "cat": CAT_POWER, "color": Color("d8d8c0"),
		"size": 2, "cost": 20000, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 45.0, "fire_chance": 10, "running_cost": 1, "is_power": true,
		"consumes": {C.LABOR: 15},
		"produces": {C.HIVOLT: 450},
		"storage": {C.LABOR: 300, C.HIVOLT: 9000},
	},
	"coal_power": {
		"name": "Coal Power Station", "cat": CAT_POWER, "color": Color("4a4a4a"),
		"size": 4, "cost": 100000, "cost_mul": 5.0, "bul_cost": 200000,
		"tech": 20.0, "fire_chance": 80, "pollution": 20, "is_power": true,
		"consumes": {C.LABOR: 100, C.COAL: 44},
		"produces": {C.HIVOLT: 11000},
		"storage": {C.COAL: 880, C.LABOR: 2000, C.HIVOLT: 220000},
	},
	"solar_power": {
		"name": "Solar Power Station", "cat": CAT_POWER, "color": Color("3a5a8a"),
		"size": 4, "cost": 500000, "cost_mul": 5.0, "bul_cost": 100000,
		"tech": 50.0, "fire_chance": 33, "is_power": true,
		"consumes": {C.LABOR: 50},
		"produces": {C.HIVOLT: 900},
		"storage": {C.LABOR: 1000, C.HIVOLT: 18000},
	},
	"substation": {
		"name": "Substation", "cat": CAT_POWER, "color": Color("6a6a3a"),
		"size": 2, "cost": 500, "cost_mul": 2.0, "bul_cost": 100,
		"tech": 20.0, "fire_chance": 50,
		"consumes": {C.HIVOLT: 1500},
		"produces": {C.LOVOLT: 3000},
		"storage": {C.HIVOLT: 30000, C.LOVOLT: 60000},
	},
	"power_line": {
		"name": "Power Line", "cat": CAT_POWER, "color": Color("c0a020"),
		"size": 1, "cost": 20, "cost_mul": 1.0, "bul_cost": 10, "is_power_line": true,
		"storage": {C.HIVOLT: 30000},
	},

	# ---------------- Transport ----------------
	"track": {
		"name": "Track", "cat": CAT_TRANSPORT, "color": Color("9a9a7a"),
		"size": 1, "cost": 10, "cost_mul": 1.0, "bul_cost": 1, "is_transport": true,
		"capacity": 200.0,
	},
	"road": {
		"name": "Road", "cat": CAT_TRANSPORT, "color": Color("555555"),
		"size": 1, "cost": 20, "cost_mul": 1.0, "bul_cost": 10, "is_transport": true,
		"pollution": 1, "running_cost": 1, "capacity": 2000.0,
	},
	"rail": {
		"name": "Railway", "cat": CAT_TRANSPORT, "color": Color("404040"),
		"size": 1, "cost": 50, "cost_mul": 1.0, "bul_cost": 20, "is_transport": true,
		"pollution": 1, "running_cost": 2, "capacity": 20000.0,
	},

	# ---------------- Services ----------------
	"market": {
		"name": "Market", "cat": CAT_SERVICE, "color": Color("d05050"),
		"size": 2, "cost": 100, "cost_mul": 25.0, "bul_cost": 100,
		"fire_chance": 80, "range": 9, "is_market": true,
		# Markets are the hub that relays commodities to in-range (roadless) buildings,
		# so they must buffer everything residents need — including water & power.
		"storage": {C.FOOD: 10000, C.WATER: 20000, C.LABOR: 2000, C.COAL: 2000,
			C.GOODS: 2000, C.ORE: 6000, C.STEEL: 1000, C.WASTE: 2000, C.LOVOLT: 40000},
	},
	"health": {
		"name": "Health Centre", "cat": CAT_SERVICE, "color": Color("e87070"),
		"size": 2, "cost": 100000, "cost_mul": 2.0, "bul_cost": 1000,
		"tech": 11.0, "fire_chance": 10, "range": 14, "running_cost": 18,
		"consumes": {C.LABOR: 6, C.GOODS: 40},
		"produces": {C.WASTE: 13},
		"storage": {C.LABOR: 120, C.GOODS: 800, C.WASTE: 267},
	},
	"fire_station": {
		"name": "Fire Station", "cat": CAT_SERVICE, "color": Color("c03020"),
		"size": 2, "cost": 20000, "cost_mul": 10.0, "bul_cost": 1000,
		"tech": 2.2, "range": 17, "running_cost": 6,
		"consumes": {C.LABOR: 6, C.GOODS: 3},
		"produces": {C.WASTE: 1},
		"storage": {C.LABOR: 120, C.GOODS: 60, C.WASTE: 20},
	},
	"cricket": {
		"name": "Sports Court", "cat": CAT_SERVICE, "color": Color("50a050"),
		"size": 2, "cost": 2000, "cost_mul": 3.0, "bul_cost": 1000,
		"tech": 1.2, "fire_chance": 20, "range": 9, "running_cost": 1,
		"consumes": {C.LABOR: 8, C.GOODS: 3},
		"produces": {C.WASTE: 1},
		"storage": {C.LABOR: 160, C.GOODS: 60, C.WASTE: 20},
	},
	"park": {
		"name": "Park", "cat": CAT_SERVICE, "color": Color("3a8a3a"),
		"size": 1, "cost": 1000, "cost_mul": 25.0, "bul_cost": 1000,
		"tech": 0.2, "fire_chance": 1,
	},

	# ---------------- Technology ----------------
	"school": {
		"name": "School", "cat": CAT_TECH, "color": Color("c0a070"),
		"size": 2, "cost": 10000, "cost_mul": 25.0, "bul_cost": 10000,
		"tech": 0.1, "fire_chance": 40, "running_cost": 2,
		"consumes": {C.LABOR: 200, C.GOODS: 75},
		"produces": {C.WASTE: 25},
		"storage": {C.LABOR: 4000, C.GOODS: 1500, C.WASTE: 500},
	},
	"university": {
		"name": "University", "cat": CAT_TECH, "color": Color("d0b080"),
		"size": 3, "cost": 20000, "cost_mul": 25.0, "bul_cost": 20000,
		"tech": 15.0, "fire_chance": 40, "running_cost": 23,
		"consumes": {C.LABOR: 250, C.GOODS: 750},
		"produces": {C.WASTE: 250},
		"storage": {C.LABOR: 5000, C.GOODS: 15000, C.WASTE: 5000},
	},
	"monument": {
		"name": "Monument", "cat": CAT_TECH, "color": Color("b0b0c0"),
		"size": 2, "cost": 10000, "cost_mul": 25.0, "bul_cost": 1000000,
		"build_labor": 35000,
		"consumes": {C.LABOR: 100},
		"storage": {C.LABOR: 2000},
	},

	# ---------------- Waste ----------------
	"tip": {
		"name": "Landfill Tip", "cat": CAT_WASTE, "color": Color("7a7a5a"),
		"size": 4, "cost": 10000, "cost_mul": 25.0, "bul_cost": 1000000,
		"fire_chance": 50,
		"consumes": {C.WASTE: 200},
		"storage": {C.WASTE: 1000000},
	},
	"recycle": {
		"name": "Recycle Centre", "cat": CAT_WASTE, "color": Color("4a8a8a"),
		"size": 2, "cost": 100000, "cost_mul": 5.0, "bul_cost": 1000,
		"tech": 23.2, "fire_chance": 10, "running_cost": 3,
		"consumes": {C.LABOR: 34, C.LOVOLT: 250, C.WASTE: 500},
		"produces": {C.ORE: 250, C.STEEL: 5},  # * efficiency, applied in sim
		"storage": {C.LABOR: 680, C.WASTE: 10000, C.ORE: 8000, C.STEEL: 160, C.LOVOLT: 5000},
	},

	# ---------------- Special ----------------
	"port": {
		"name": "Port", "cat": CAT_SPECIAL, "color": Color("4a6a9a"),
		"size": 4, "cost": 100000, "cost_mul": 2.0, "bul_cost": 1000,
		"tech": 3.5, "fire_chance": 50,
		"storage": {C.FOOD: 10000, C.LABOR: 2000, C.COAL: 2000, C.GOODS: 2000,
			C.ORE: 6000, C.STEEL: 1000},
	},
	"rocket": {
		"name": "Rocket Pad", "cat": CAT_SPECIAL, "color": Color("d0d0e0"),
		"size": 4, "cost": 700000, "cost_mul": 2.0, "bul_cost": 1,
		"tech": 75.0, "fire_chance": 0, "running_cost": 200, "build_labor": 100000,
		"consumes": {C.LABOR: 200, C.GOODS: 10000, C.STEEL: 240},
		"produces": {C.WASTE: 3333},
		"storage": {C.LABOR: 4000, C.GOODS: 200000, C.STEEL: 4800, C.WASTE: 66680},
	},

	# ---------------- Non-buildable (spawned by the sim) ----------------
	"shanty": {
		"name": "Shanty Town", "cat": CAT_SPECIAL, "color": Color("6a5a4a"),
		"size": 2, "bul_cost": 100000, "fire_chance": 25, "pollution": 2,
		"is_shanty": true, "buildable": false, "max_pop": 50,
		"consumes": {C.FOOD: 50, C.GOODS: 50, C.LOVOLT: 50},
		"produces": {C.WASTE: 10},
		"storage": {C.FOOD: 1000, C.GOODS: 1000, C.LOVOLT: 1000, C.WASTE: 200},
	},
}

## Returns a fully-defaulted copy of a building definition, or {} if unknown.
static func get_def(id: String) -> Dictionary:
	if not _DEFS.has(id):
		return {}
	var d := _DEFAULTS.duplicate(true)
	for k in _DEFS[id]:
		d[k] = _DEFS[id][k]
	d["id"] = id
	return d

static func all_ids() -> Array:
	return _DEFS.keys()

static func ids_in_category(cat: String) -> Array:
	var out := []
	for id in _DEFS:
		if _DEFS[id].get("cat", "") == cat:
			out.append(id)
	return out

static func categories() -> Array:
	return [CAT_HOUSING, CAT_FOOD, CAT_INDUSTRY, CAT_POWER,
		CAT_TRANSPORT, CAT_SERVICE, CAT_TECH, CAT_WASTE, CAT_SPECIAL]

## Final monetary cost to build, scaled by current tech level (percent).
static func build_cost(id: String, tech_level: float) -> int:
	var d := get_def(id)
	if d.is_empty():
		return 0
	return int(round(d["cost"] * (1.0 + d["cost_mul"] * tech_level / 100.0)))
