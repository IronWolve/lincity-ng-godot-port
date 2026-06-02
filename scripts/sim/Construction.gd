class_name Construction
extends RefCounted
## A single placed building instance. Holds its definition plus runtime state
## (commodity inventory, population, activity). Analogous to lincity's
## Construction subclasses, but data-driven from BuildingDefs.

const C = preload("res://scripts/sim/Commodities.gd")

var id: String                 # building def id
var def: Dictionary            # cached BuildingDefs.get_def(id)
var origin: Vector2i           # top-left tile of footprint
var size: int = 1

var inv: PackedFloat32Array    # commodity -> current amount (indexed by C.* id)
var caps: PackedFloat32Array   # per-commodity store capacity (precomputed from def)
var _market := false           # cached def flags (hot-loop fast paths)
var _transport := false
var population: int = 0        # residences only
var active_ratio: float = 0.0  # 0..1 how fully it worked last tick (for visuals)
var desirability: float = 0.0  # residences
var network_id: int = -1       # assigned each tick by the simulation
var link_capacity: float = 1e12  # transport throughput cap (set each tick)
var active_age: int = 0        # consecutive ticks active (for service warm-up)
var idle_ticks: int = 0        # consecutive ticks idle (for commune->park)
var water_fraction: float = 1.0  # fraction of footprint over underground water

# construction progress (monument/rocket): 0..1, then `complete`
var build_progress: float = 1.0
var complete: bool = true
# disaster state
var burning: bool = false
var fire_ticks: int = 0
# rocket
var launch_ready: bool = false
# port trade toggles (commodity -> bool); missing key = enabled
var port_export := {}
var port_import := {}
# market relay toggles (commodity -> bool); missing key = enabled. A disabled
# commodity is not buffered or relayed by this market (its store cap drops to 0).
var market_trade := {}

func _init(building_id: String, at: Vector2i) -> void:
	id = building_id
	def = BuildingDefs.get_def(building_id)
	origin = at
	size = def.get("size", 1)
	inv = C.new_store()
	_market = def.get("is_market", false)
	_transport = def.get("is_transport", false)
	# precompute per-commodity store capacity: transport tiles buffer up to their
	# throughput for every commodity; everything else uses its storage table.
	caps = PackedFloat32Array()
	caps.resize(C.COUNT)
	var cap_scalar: float = float(def.get("capacity", 0)) if _transport else 0.0
	var storage: Dictionary = def.get("storage", {})
	for cc in range(C.COUNT):
		caps[cc] = cap_scalar if _transport else float(storage.get(cc, 0))
	if def.get("build_labor", 0) > 0:
		build_progress = 0.0
		complete = false

func is_residence() -> bool: return def.get("is_residence", false)
func is_transport() -> bool: return _transport
func is_market() -> bool: return _market
func is_power_line() -> bool: return def.get("is_power_line", false)
func is_shanty() -> bool: return def.get("is_shanty", false)

func max_pop() -> int: return def.get("max_pop", 0)

## Capacity for a commodity (0 if this building doesn't stock it).
func cap(c: int) -> float:
	return float(def.get("storage", {}).get(c, 0))

func space(c: int) -> float:
	return max(0.0, cap(c) - inv[c])

## Add up to capacity; returns the amount actually accepted.
func deposit(c: int, amount: float) -> float:
	var room := space(c)
	var took: float = min(room, amount)
	inv[c] += took
	return took

## Remove up to what's available; returns the amount actually taken.
func withdraw(c: int, amount: float) -> float:
	var got: float = min(inv[c], amount)
	inv[c] -= got
	return got

## All footprint tiles this construction covers.
func tiles() -> Array:
	var out := []
	for dy in range(size):
		for dx in range(size):
			out.append(origin + Vector2i(dx, dy))
	return out

func center() -> Vector2:
	return Vector2(origin) + Vector2(size, size) * 0.5
