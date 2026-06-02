class_name Scenarios
extends RefCounted
## Scenario catalogue + the "what to start" hand-off between the main menu and
## the main scene. The main scene reads `Scenarios.pending` in its _ready() to
## decide which scenario (or saved game) to start.
##
## Each scenario lays out a small pre-built settlement as offsets from the map
## centre (World.WIDTH/2, World.HEIGHT/2). The consumer places each building at
## (World.WIDTH/2 + dx, World.HEIGHT/2 + dy). Footprints are kept non-overlapping
## with a road spine the buildings attach to.

## Set by the main menu before changing to the main scene.
## "" = nothing pending (fall back to default).
## "__load__" = load the saved game instead of starting a scenario.
## otherwise = a scenario id from LIST.
static var pending: String = ""

# "__newgame__" free-play configuration (set by the New Game screen)
static var pending_generator: String = "delta"
static var pending_trees: bool = true
static var pending_village: bool = true
# "__legacy__" loads a legacy .scn.gz / .sav from this path
static var pending_legacy_path: String = ""
# "__loadslot__" loads this named save slot (slot1..slot6 / quicksave / continue)
static var pending_slot: String = ""

const LIST: Array = [
	{
		"id": "sandbox",
		"name": "Sandbox",
		"desc": "No pressure, no objective. A generous treasury to experiment with.",
		"seed": 1,
		"money": 5000000,
		"people_pool": 200,
		"objective": "Build whatever you like.",
		"buildings": [],
	},
	{
		"id": "village",
		"name": "Village Start",
		"desc": "A tiny hamlet with a thin treasury. Grow it into a town.",
		"seed": 2,
		"money": 30000,
		"people_pool": 80,
		"objective": "Reach a population of 500.",
		"buildings": [
			# road spine running west-east through the centre
			{"id": "road", "dx": -4, "dy": 0},
			{"id": "road", "dx": -3, "dy": 0},
			{"id": "road", "dx": -2, "dy": 0},
			{"id": "road", "dx": -1, "dy": 0},
			{"id": "road", "dx": 0, "dy": 0},
			{"id": "road", "dx": 1, "dy": 0},
			{"id": "road", "dx": 2, "dy": 0},
			{"id": "road", "dx": 3, "dy": 0},
			# residence south of the road (3x3)
			{"id": "residence_ll", "dx": -3, "dy": 1},
			# water well north of the road (2x2)
			{"id": "water_well", "dx": 0, "dy": -2},
			# farm south-east (4x4)
			{"id": "farm", "dx": 1, "dy": 1},
			# market north (2x2)
			{"id": "market", "dx": 2, "dy": -2},
		],
	},
	{
		"id": "bad_times",
		"name": "Hard Times",
		"desc": "A broke town with a flood of unhoused people. Dig your way out.",
		"seed": 3,
		"money": 8000,
		"people_pool": 900,
		"objective": "House the population and restore a positive balance.",
		"buildings": [
			# short road spine
			{"id": "road", "dx": -3, "dy": 0},
			{"id": "road", "dx": -2, "dy": 0},
			{"id": "road", "dx": -1, "dy": 0},
			{"id": "road", "dx": 0, "dy": 0},
			{"id": "road", "dx": 1, "dy": 0},
			# one overcrowded residence (3x3)
			{"id": "residence_ll", "dx": -3, "dy": 1},
			# a lone well (2x2)
			{"id": "water_well", "dx": 0, "dy": -2},
			# a struggling farm (4x4)
			{"id": "farm", "dx": 1, "dy": 1},
		],
	},
	{
		"id": "good_times",
		"name": "Boom Town",
		"desc": "A flush treasury and a developed core. Push for the stars.",
		"seed": 4,
		"money": 2000000,
		"people_pool": 300,
		"objective": "Grow the metropolis and launch a rocket.",
		"buildings": [
			# long road spine west-east
			{"id": "road", "dx": -6, "dy": 0},
			{"id": "road", "dx": -5, "dy": 0},
			{"id": "road", "dx": -4, "dy": 0},
			{"id": "road", "dx": -3, "dy": 0},
			{"id": "road", "dx": -2, "dy": 0},
			{"id": "road", "dx": -1, "dy": 0},
			{"id": "road", "dx": 0, "dy": 0},
			{"id": "road", "dx": 1, "dy": 0},
			{"id": "road", "dx": 2, "dy": 0},
			{"id": "road", "dx": 3, "dy": 0},
			{"id": "road", "dx": 4, "dy": 0},
			{"id": "road", "dx": 5, "dy": 0},
			# residences south of the road (each 3x3)
			{"id": "residence_ml", "dx": -6, "dy": 1},
			{"id": "residence_ml", "dx": -2, "dy": 1},
			{"id": "residence_hl", "dx": 2, "dy": 1},
			# services & supply north of the road
			{"id": "market", "dx": -6, "dy": -2},
			{"id": "water_well", "dx": -3, "dy": -2},
			{"id": "windmill", "dx": -1, "dy": -2},
			{"id": "market", "dx": 1, "dy": -3},
			# a farm at the east end (4x4)
			{"id": "farm", "dx": 6, "dy": 1},
		],
	},
	{
		"id": "industrial",
		"name": "Industrial Seam",
		"desc": "A medium budget and a mining start: ore, pottery, road and homes.",
		"seed": 5,
		"money": 150000,
		"people_pool": 250,
		"objective": "Turn raw ore into a thriving industrial economy.",
		"buildings": [
			# road spine
			{"id": "road", "dx": -5, "dy": 0},
			{"id": "road", "dx": -4, "dy": 0},
			{"id": "road", "dx": -3, "dy": 0},
			{"id": "road", "dx": -2, "dy": 0},
			{"id": "road", "dx": -1, "dy": 0},
			{"id": "road", "dx": 0, "dy": 0},
			{"id": "road", "dx": 1, "dy": 0},
			{"id": "road", "dx": 2, "dy": 0},
			{"id": "road", "dx": 3, "dy": 0},
			# ore mine south-west (4x4)
			{"id": "ore_mine", "dx": -5, "dy": 1},
			# pottery turning ore into goods (2x2), north of road
			{"id": "pottery", "dx": -2, "dy": -2},
			# market to distribute (2x2)
			{"id": "market", "dx": 0, "dy": -2},
			# residence for the workforce (3x3), south-east
			{"id": "residence_ll", "dx": 0, "dy": 1},
			# water + food support
			{"id": "water_well", "dx": 2, "dy": -2},
			{"id": "farm", "dx": 4, "dy": 1},
		],
	},
]

## Return the scenario with the given id, or the sandbox scenario as fallback.
static func by_id(id: String) -> Dictionary:
	for i in range(LIST.size()):
		var sc: Dictionary = LIST[i]
		var sid: String = sc["id"]
		if sid == id:
			return sc
	return LIST[0]

## Return the scenario ids, in list order.
static func ids() -> Array:
	var out: Array = []
	for i in range(LIST.size()):
		var sc: Dictionary = LIST[i]
		var sid: String = sc["id"]
		out.append(sid)
	return out
