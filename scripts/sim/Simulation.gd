class_name Simulation
extends RefCounted
## The daily tick engine. A pragmatic-but-faithful port of lincity-ng's
## simulate.cpp + the per-module update() logic, on a connected-network
## shared-pool distribution model (see README "Distribution model").
##
## Systems: commodity distribution (transport) + a separate high-voltage power
## network (power lines), production with ground-reserve depletion and staged
## construction, residence desirability/migration, range-accurate service cover,
## fire, shanty towns, port trade, rocket launches, pollution, tech, money, and
## sustainability win-tracking.

const C = preload("res://scripts/sim/Commodities.gd")

# Behavioural constants (mirroring lincity where practical).
const WORK_PCT := 0.58
const HEALTH_WORK_BONUS := 0.08
const SPORT_WORK_BONUS := 0.03
const POWER_OVERHEAD := 30
const POWER_PER_PERSON := 3
const REFILL := 3.0

const INCOME_TAX := 0.08
const GOODS_TAX := 0.01
const COAL_TAX := 1.5
const DOLE := 15
const INTEREST := 0.015

const TECH_DECAY := 0.001
const TECH_GAIN_SCHOOL := 0.01
const TECH_GAIN_UNIV := 0.02
const TECH_GAIN_MONUMENT := 0.002

const MIN_RES_POPULATION := 10      # residences don't shed below this
# residence birth/death rates (lincity residence.cpp). Birth/death happen when
# rand()%N == 0, so larger N = rarer. brm (birth-rate modifier) only ever raises
# births (>=100) — high-density/healthy tiers breed slower; drm (death-rate
# modifier) lowers the death interval — low tiers (slums) churn fastest.
const RES_BASE_BR := 100
const RES_BASE_DR := 816            # 68*12
const RES_BRM_HEALTH := 300
const BURNT_DURATION := 1200        # ticks a burnt ruin lingers (~1 year)
const CREDIT_FLOOR := -2000000000   # debt is capped here
const FIRE_DURATION := 80           # ticks a fire burns
const FIRE_SPREAD_CHANCE := 12      # % per tick a burning building ignites a neighbour
                                    # (only when the Catastrophes option is enabled)
const SHANTY_MIN_POOL := 200        # unhoused before slums appear
const SHANTY_INTERVAL := 600        # ticks between shanty checks
const ROCKET_CAPACITY := 1000
const LAUNCHES_TO_EVACUATE := 5     # successful unmanned launches first
const MARKET_LINK_CAP := 2000.0     # throughput for market-served (roadless) buildings
# per-tile transport (lincity-style level equilibration). A link can move at most
# its capacity/RATE per sub-step; ITER sub-steps run per tick. Low-capacity links
# (track) throttle heavy flows -> real congestion; rail is effectively unlimited.
const TRANSPORT_RATE := 4.0
const EQUILIBRATE_ITER := 6

# port sell price per unit (scaled from lincity rates)
const PORT_PRICE := {C.FOOD: 1.0, C.COAL: 5.0, C.ORE: 1.0, C.GOODS: 3.0, C.STEEL: 10.0}

var world: World

# month accumulators
var _m_income := 0.0
var _m_goods := 0.0
var _m_coal := 0.0
var _m_upkeep := 0.0
var _m_export := 0.0
var _tech_gain := 0.0

# yearly trackers for sustainability
var _year_mined := false
var _year_traded := false
var _year_start_pop := 0
var _year_start_tech := 0.0
var _successful_launches := 0
var _evacuated := 0
var _embargo := {}              # commodity -> tick when the embargo ends
var _transportable: Array = []  # commodity ids that move on transport (all but HIVOLT)

# Cached network topology — rebuilt only when world.topology_dirty (a building was
# added/removed). The expensive union-find + market-range edge build no longer runs
# every tick; only the commodity flow over the cached edges does.
var _groups := {}               # root -> Array[Construction]
var _edges_by_root := {}        # root -> Array[edge]  (edge = [a, b, carrier_cap])
var _power_groups := {}

signal message(text: String)        # surfaced to the UI (events, win/lose)

func _init(w: World) -> void:
	world = w
	world.stats["game_over"] = ""
	world.stats["launches"] = 0
	world.stats["evacuated"] = 0
	world.stats["sustain"] = {"mining": 0, "trade": 0, "money": 0,
		"pop": 0, "tech": 0, "fire": 0}
	_year_start_pop = 0
	_year_start_tech = 0.0
	for cc in range(C.COUNT):
		if cc != C.HIVOLT:
			_transportable.append(cc)

## Advance one day.
func tick() -> void:
	world.total_time += 1
	_recompute_cover()
	if world.topology_dirty:
		_rebuild_topology()
		world.topology_dirty = false
	_distribute_power(_power_groups)
	_run_production(_groups)
	_run_residences(_groups)
	_run_port(_groups)
	_update_fire()
	_maybe_spawn_shanty()
	_update_pollution()
	_update_tech()
	_settle_money()
	_update_sustainability()
	_collect_stats()
	_record_history()

# ---------------------------------------------------------------- union-find

func _uf_find(uf: Dictionary, a: int) -> int:
	if not uf.has(a):
		uf[a] = a
		return a
	while uf[a] != a:
		uf[a] = uf[uf[a]]
		a = uf[a]
	return a

func _uf_union(uf: Dictionary, a: int, b: int) -> void:
	var ra := _uf_find(uf, a)
	var rb := _uf_find(uf, b)
	if ra != rb:
		uf[rb] = ra

func _orth(t: Vector2i) -> Array:
	return [t + Vector2i(1, 0), t + Vector2i(-1, 0),
		t + Vector2i(0, 1), t + Vector2i(0, -1)]

# ---------------------------------------------------------------- transport net

## Rebuild the cached groups + per-group diffusion edges + power groups. Called
## only when the building layout changed (world.topology_dirty).
func _rebuild_topology() -> void:
	_groups = _build_networks()
	_edges_by_root = {}
	for root in _groups:
		_edges_by_root[root] = _network_edges(_groups[root])
	_power_groups = _build_power_networks()

## network_id -> Array[Construction] over the transport (track/road/rail) graph.
func _build_networks() -> Dictionary:
	var uf := {}
	var cons := world.constructions
	var off := World.WIDTH * World.HEIGHT
	for c in cons:
		if not c.is_transport():
			continue
		var ti := world.idx(c.origin.x, c.origin.y)
		_uf_find(uf, ti)
		for n in _orth(c.origin):
			var nc := world.at(n.x, n.y)
			if nc != null and nc.is_transport():
				_uf_union(uf, ti, world.idx(n.x, n.y))
	for i in range(cons.size()):
		var c: Construction = cons[i]
		var bnode := off + i
		_uf_find(uf, bnode)
		if c.is_transport():
			_uf_union(uf, bnode, world.idx(c.origin.x, c.origin.y))
			continue
		c.link_capacity = 0.0   # capped by the best transport tile we touch
		for t in c.tiles():
			for n in _orth(t):
				if c.origin.x <= n.x and n.x < c.origin.x + c.size \
						and c.origin.y <= n.y and n.y < c.origin.y + c.size:
					continue
				var nc := world.at(n.x, n.y)
				if nc != null and nc.is_transport():
					_uf_union(uf, bnode, world.idx(n.x, n.y))
					c.link_capacity = max(c.link_capacity, float(nc.def.get("capacity", 0)))
	# markets extend service to in-range buildings (no road needed)
	for i in range(cons.size()):
		var m: Construction = cons[i]
		if not m.is_market():
			continue
		var rng: int = m.def.get("range", 0)
		var mc := m.center()
		for j in range(cons.size()):
			if i == j:
				continue
			var other: Construction = cons[j]
			if other.is_transport():
				continue
			if mc.distance_to(other.center()) <= float(rng):
				_uf_union(uf, off + i, off + j)
				other.link_capacity = max(other.link_capacity, MARKET_LINK_CAP)
	# isolated / unconnected buildings: no throttle (they only use their own pool)
	for c in cons:
		var con: Construction = c
		if not con.is_transport() and con.link_capacity <= 0.0:
			con.link_capacity = 1e12
	var groups := {}
	for i in range(cons.size()):
		var root := _uf_find(uf, off + i)
		if not groups.has(root):
			groups[root] = []
		groups[root].append(cons[i])
	return groups

# ---------------------------------------------------------------- power net

## High-voltage network over power lines; members = lines + adjacent
## generators (is_power) + adjacent substations.
func _build_power_networks() -> Dictionary:
	var uf := {}
	var cons := world.constructions
	var off := World.WIDTH * World.HEIGHT
	for c in cons:
		if not c.is_power_line():
			continue
		var ti := world.idx(c.origin.x, c.origin.y)
		_uf_find(uf, ti)
		for n in _orth(c.origin):
			var nc := world.at(n.x, n.y)
			if nc != null and nc.is_power_line():
				_uf_union(uf, ti, world.idx(n.x, n.y))
	var members := {}    # root -> Array[Construction]
	for i in range(cons.size()):
		var c: Construction = cons[i]
		if c.is_power_line():
			var root := _uf_find(uf, world.idx(c.origin.x, c.origin.y))
			_add_member(members, root, c)
			continue
		var is_gen: bool = c.def.get("is_power", false)
		if not (is_gen or c.id == "substation"):
			continue
		for t in c.tiles():
			for n in _orth(t):
				var nc := world.at(n.x, n.y)
				if nc != null and nc.is_power_line():
					var root := _uf_find(uf, world.idx(n.x, n.y))
					_add_member(members, root, c)
	return members

func _add_member(members: Dictionary, root: int, c: Construction) -> void:
	if not members.has(root):
		members[root] = []
	if not (c in members[root]):
		members[root].append(c)

## Pool high-voltage among each power group and feed it to substations.
func _distribute_power(power_groups: Dictionary) -> void:
	for root in power_groups:
		var grp: Array = power_groups[root]
		var pool := 0.0
		for c in grp:
			pool += c.inv[C.HIVOLT]
			c.inv[C.HIVOLT] = 0.0
		# substations request hivolt; lines keep the remainder as buffer
		var subs := []
		var total := 0.0
		for c in grp:
			if c.id == "substation":
				var want: float = min(c.space(C.HIVOLT), c.def["consumes"][C.HIVOLT] * REFILL)
				subs.append([c, want])
				total += want
		if total > 0.0:
			var scale: float = min(1.0, pool / total)
			for s in subs:
				var amt: float = s[1] * scale
				(s[0] as Construction).inv[C.HIVOLT] += amt
				pool -= amt
		# leftover hivolt parked back on the lines
		for c in grp:
			if pool <= 0.0:
				break
			if c.is_power_line():
				var took: float = min(c.space(C.HIVOLT), pool)
				c.inv[C.HIVOLT] += took
				pool -= took

# ---------------------------------------------------------------- production

const COVER_WARMUP := 300       # DAYS_BETWEEN_COVER — service warm-up (~3 months)
const COMMUNE_IDLE_LIMIT := 10 * World.DAYS_PER_YEAR  # idle commune -> parkland

func _run_production(groups: Dictionary) -> void:
	var to_remove := []
	for root in groups:
		var members: Array = groups[root]
		_equilibrate(members, _edges_by_root.get(root, []))
		for c in members:
			var con: Construction = c
			if con.is_residence() or con.is_transport() or con.is_power_line():
				continue
			if con.burning:
				continue
			_produce(con, to_remove)
			if con.active_ratio > 0.0:
				con.active_age += 1
				con.idle_ticks = 0
			else:
				con.active_age = 0
				con.idle_ticks += 1
			# an idle forest reverts to parkland after ~10 years
			if con.id == "commune" and con.idle_ticks > COMMUNE_IDLE_LIMIT:
				to_remove.append(con)
	for c in to_remove:
		var con: Construction = c
		var was_ore := con.id == "ore_mine"
		var was_commune := con.id == "commune"
		var ox := con.origin.x
		var oy := con.origin.y
		_remove(con)
		if was_ore:
			world.make_lake(con)
		elif was_commune:
			world.place_free("park", ox, oy)   # forest grows into a park

# allocation priority for scarce inputs (lower = served first). Keeps residents
# fed and food/water producers running before greedy consumers get leftovers.
const _PRIORITY := {
	"residence_ll": 0, "residence_ml": 0, "residence_hl": 0, "residence_hh": 0, "shanty": 0,
	# food & water first — survival; power is optional so unpowered farms still feed people
	"farm": 1, "water_well": 1, "commune": 1,
	"windmill": 2, "wind_power": 2, "coal_power": 2, "solar_power": 2, "substation": 2,
	"pottery": 3, "blacksmith": 3, "mill": 3, "light_industry": 3, "heavy_industry": 3,
	"market": 4, "health": 4, "fire_station": 4, "cricket": 4,
	"coal_mine": 5, "ore_mine": 5, "recycle": 5,
	"school": 6, "university": 6, "monument": 6, "port": 6, "rocket": 6,
}
# buildings where electricity boosts output but isn't required (run at a penalty without it)
const _POWER_OPTIONAL := {"farm": true, "mill": true, "light_industry": true, "heavy_industry": true}
const UNPOWERED_FACTOR := 0.25   # output multiplier when a power-optional building has no power

func _prio(id: String) -> int:
	return _PRIORITY.get(id, 5)

# Per-tile commodity routing (lincity-style). Instead of pooling a connected
# network into one shared store, commodities diffuse tile-to-tile toward an equal
# fill-ratio, with each transfer metered by the carrier's capacity/RATE. Producers
# fill their own inventory; transport tiles act as buffers; markets bridge to
# in-range buildings. Short, well-roaded clusters equilibrate fully each tick
# (feels like the old pool); long thin track lines bottleneck (real congestion).
func _equilibrate(members: Array, edges: Array) -> void:
	if edges.is_empty():
		return
	# Only diffuse commodities the network actually holds — a quick per-commodity
	# total skips the (expensive) edge sweep for everything absent from this network.
	var active := []
	for cc in _transportable:
		var total := 0.0
		for c in members:
			total += c.inv[cc]
			if total > 0.0:
				break
		if total > 0.0:
			active.append(cc)
	if active.is_empty():
		return
	for _it in range(EQUILIBRATE_ITER):
		for cc in active:
			for e in edges:
				_eq_pair(e[0], e[1], cc, e[2])

# Build the diffusion edge list for one connected network:
#   transport<->transport, transport<->adjacent building, market<->in-range building.
func _network_edges(members: Array) -> Array:
	var edges := []
	for c in members:
		var con: Construction = c
		if con.is_transport():
			var cap_c: float = float(con.def.get("capacity", 0))
			var ox := con.origin.x
			var oy := con.origin.y
			# transport-to-transport (right & down only, to avoid duplicate edges)
			var r := world.at(ox + 1, oy)
			if r != null and r.is_transport():
				edges.append([con, r, min(cap_c, float(r.def.get("capacity", 0)))])
			var d := world.at(ox, oy + 1)
			if d != null and d.is_transport():
				edges.append([con, d, min(cap_c, float(d.def.get("capacity", 0)))])
			# transport-to-adjacent-building (the building's link to the network)
			for n in _orth(con.origin):
				var nc := world.at(n.x, n.y)
				if nc != null and not nc.is_transport() and not nc.is_power_line():
					edges.append([con, nc, cap_c])
		elif con.is_market():
			var rng: int = con.def.get("range", 0)
			var mc := con.center()
			for other in members:
				var oc: Construction = other
				if oc == con or oc.is_transport() or oc.is_power_line():
					continue
				if mc.distance_to(oc.center()) <= float(rng):
					edges.append([con, oc, MARKET_LINK_CAP])
	return edges

# Storage capacity of a store for a commodity. Transport tiles buffer up to their
# (scalar) throughput capacity for every transportable commodity.
func _store_cap(c: Construction, cc: int) -> float:
	if c.is_transport():
		return float(c.def.get("capacity", 0))
	# a market won't buffer/relay a commodity its trade config has disabled
	if c.is_market() and not c.market_trade.get(cc, true):
		return 0.0
	return c.cap(cc)

# Move one commodity between two stores toward equal fill-ratio, limited by the
# carrier throughput (carrier_cap/RATE) and by available stock / free room.
func _eq_pair(a: Construction, b: Construction, cc: int, carrier_cap: float) -> void:
	var ia: float = a.inv[cc]
	var ib: float = b.inv[cc]
	if ia <= 0.0 and ib <= 0.0:
		return   # nothing to move on this link for this commodity (the common case)
	# fast cap lookup from the precomputed arrays; markets gate by trade config
	var capa: float = a.caps[cc]
	var capb: float = b.caps[cc]
	if a._market and not a.market_trade.get(cc, true):
		capa = 0.0
	if b._market and not b.market_trade.get(cc, true):
		capb = 0.0
	if capa <= 0.0 or capb <= 0.0:
		return
	var common := (ia + ib) / (capa + capb)   # target fill-ratio for the pair
	var flow := common * capb - ib            # >0 => a feeds b
	var meter := carrier_cap / TRANSPORT_RATE
	if flow > 0.0:
		flow = min(flow, meter, ia, capb - ib)
	elif flow < 0.0:
		flow = max(flow, -meter, -ib, -(capa - ia))
	else:
		return
	a.inv[cc] = ia - flow
	b.inv[cc] = ib + flow

func _produce(c: Construction, to_remove: Array) -> void:
	# staged construction (monument/rocket) consumes inputs into build_progress
	if not c.complete:
		_build_step(c)
		return

	var consumes: Dictionary = c.def.get("consumes", {})
	var produces: Dictionary = c.def.get("produces", {})
	if consumes.is_empty() and produces.is_empty():
		c.active_ratio = 0.0
		return

	var reserve_kind: String = c.def.get("uses_reserve", "")
	if reserve_kind != "":
		var avail := world.ore_reserve_at(c) if reserve_kind == "ore" else world.coal_reserve_at(c)
		if avail <= 0.0:
			c.active_ratio = 0.0
			if c.inv[C.ORE] <= 1.0 and c.inv[C.COAL] <= 1.0:
				to_remove.append(c)   # exhausted: becomes lake/cleared
			return

	var power_opt: bool = _POWER_OPTIONAL.has(c.id)
	var ratio := 1.0
	for cc in consumes:
		# power is optional for some buildings: it boosts output but isn't required
		if power_opt and (cc == C.LOVOLT or cc == C.HIVOLT):
			continue
		var amt: float = consumes[cc]
		if amt > 0.0:
			ratio = min(ratio, c.inv[cc] / amt)
	for cc in produces:
		var amt: float = produces[cc]
		if amt > 0.0 and c.cap(cc) > 0.0:
			ratio = min(ratio, c.space(cc) / amt)
	ratio = clampf(ratio, 0.0, 1.0)

	if c.def.get("needs_water_tiles", false):
		ratio *= max(c.water_fraction, 0.15)

	if ratio <= 0.0:
		c.active_ratio = 0.0
		return

	# power-optional buildings run at a penalty (and consume no power) when unpowered
	var use_power := true
	var power_mult := 1.0
	if power_opt:
		for cc in consumes:
			if (cc == C.LOVOLT or cc == C.HIVOLT) and c.inv[cc] < consumes[cc] * ratio:
				use_power = false
				break
		if not use_power:
			power_mult = UNPOWERED_FACTOR

	for cc in consumes:
		if power_opt and (cc == C.LOVOLT or cc == C.HIVOLT) and not use_power:
			continue
		c.inv[cc] -= consumes[cc] * ratio
	var eff := power_mult
	if c.id == "recycle":
		eff = clampf(0.1 + 0.005 * world.tech_level, 0.1, 0.8)
	elif c.id == "windmill":
		# low-tech windmills get more efficient as tech rises (lincity: up to 2x)
		eff *= 1.0 + world.tech_level / 100.0
	for cc in produces:
		var made: float = produces[cc] * ratio * eff
		if reserve_kind != "" and ((reserve_kind == "ore" and cc == C.ORE) \
				or (reserve_kind == "coal" and cc == C.COAL)):
			made = world.draw_reserve(c, reserve_kind, made)
			_year_mined = true
		c.deposit(cc, made)
	c.active_ratio = ratio

	# economy bookkeeping
	_m_income += float(consumes.get(C.LABOR, 0)) * ratio * INCOME_TAX
	_m_goods += float(produces.get(C.GOODS, 0)) * ratio * GOODS_TAX
	_m_coal += float(produces.get(C.COAL, 0)) * ratio * COAL_TAX
	_m_upkeep += float(c.def.get("running_cost", 0))

	if c.id == "school":
		_tech_gain += TECH_GAIN_SCHOOL * ratio
	elif c.id == "university":
		_tech_gain += TECH_GAIN_UNIV * ratio
	elif c.id == "monument" and world.tech_level < 40.0:
		_tech_gain += TECH_GAIN_MONUMENT * ratio

	var pol: int = c.def.get("pollution", 0)
	if pol > 0:
		_emit_pollution(c, float(pol) * ratio)

func _build_step(c: Construction) -> void:
	var consumes: Dictionary = c.def.get("consumes", {})
	var total_labor: float = c.def.get("build_labor", 1)
	var ratio := 1.0
	for cc in consumes:
		var amt: float = consumes[cc]
		if amt > 0.0:
			ratio = min(ratio, c.inv[cc] / amt)
	ratio = clampf(ratio, 0.0, 1.0)
	if ratio <= 0.0:
		c.active_ratio = 0.0
		return
	for cc in consumes:
		c.inv[cc] -= consumes[cc] * ratio
	c.build_progress += consumes.get(C.LABOR, 1) * ratio / total_labor
	c.active_ratio = ratio
	_m_upkeep += float(c.def.get("running_cost", 0))
	if c.build_progress >= 1.0:
		c.build_progress = 1.0
		c.complete = true
		if c.id == "rocket":
			c.launch_ready = true
			message.emit("Rocket ready to launch at (%d,%d)." % [c.origin.x, c.origin.y])
		elif c.id == "monument":
			message.emit("Monument completed.")

# ---------------------------------------------------------------- cover

func _recompute_cover() -> void:
	world.cover_health.fill(0)
	world.cover_fire.fill(0)
	world.cover_cricket.fill(0)
	world.cover_market.fill(0)
	for c in world.constructions:
		if c.burning or not c.complete:
			continue
		var ctr: Vector2 = c.center()
		var warm: bool = c.active_age >= COVER_WARMUP   # ~3 months before cover activates
		match c.id:
			"health":
				if warm:
					world.stamp_cover(world.cover_health, ctr.x, ctr.y, c.def["range"])
			"fire_station":
				if warm:
					world.stamp_cover(world.cover_fire, ctr.x, ctr.y, c.def["range"])
			"cricket":
				if warm:
					world.stamp_cover(world.cover_cricket, ctr.x, ctr.y, c.def["range"])
			"market":
				world.stamp_cover(world.cover_market, ctr.x, ctr.y, c.def["range"])

# ---------------------------------------------------------------- residences

func _run_residences(groups: Dictionary) -> void:
	for root in groups:
		var members: Array = groups[root]
		var supply := 0.0
		var consumed := 0.0
		for c in members:
			if c.is_residence():
				supply += c.population * WORK_PCT
			else:
				consumed += float(c.def.get("consumes", {}).get(C.LABOR, 0)) * c.active_ratio
		var employed_frac := 1.0 if supply <= 0.0 else clampf(consumed / supply, 0.0, 1.0)
		for c in members:
			if c.is_residence():
				_update_residence(c, employed_frac)

func _update_residence(c: Construction, employed_frac: float) -> void:
	var pop := c.population
	var good := 30.0
	var bad := 35.0
	var has_health := world.covered(world.cover_health, c)
	var has_fire := world.covered(world.cover_fire, c)
	var has_sport := world.covered(world.cover_cricket, c)

	var fed := false
	if pop > 0 and c.inv[C.FOOD] >= pop and c.inv[C.WATER] >= pop:
		c.inv[C.FOOD] -= pop
		c.inv[C.WATER] -= pop
		fed = true
		good += 10
	elif pop > 0:
		bad += 200
		if randi() % 20 == 0:
			c.population -= 1
		world.stats["starving"] += pop

	var need_pow := POWER_OVERHEAD + POWER_PER_PERSON * pop
	var powered := false
	if c.inv[C.LOVOLT] >= need_pow:
		c.inv[C.LOVOLT] -= need_pow
		powered = true
		good += 10

	var employed := employed_frac > 0.5
	if employed:
		good += 20
		var want_goods := pop * 0.25
		if c.inv[C.GOODS] >= want_goods and c.space(C.WASTE) >= pop / 12.0:
			c.inv[C.GOODS] -= want_goods
			c.deposit(C.WASTE, pop / 12.0)
			good += 10
			if powered and c.inv[C.GOODS] >= want_goods:
				c.inv[C.GOODS] -= want_goods
				c.deposit(C.WASTE, pop / 12.0)
				good += 5
	else:
		bad += 70
		world.stats["unemployed"] += int(pop * (1.0 - employed_frac))

	var wp := WORK_PCT + (HEALTH_WORK_BONUS if has_health else 0.0) \
		+ (SPORT_WORK_BONUS if has_sport else 0.0)
	c.deposit(C.LABOR, pop * wp)

	if has_health: good += 15
	if has_fire: good += 15
	else: bad += 5
	if has_sport: good += 20

	# Per-tier birth/death-rate modifiers (lincity residence.cpp). brm starts at
	# the health bonus; starvation raised the death rate (handled above) — here we
	# add the tier's own churn. Low tiers die fast & breed slow (slum turnover);
	# high tiers are stable. HL/HH also carry an innate desirability bonus.
	var fpop := float(pop)
	var brm := float(RES_BRM_HEALTH) if has_health else 0.0
	var drm := 100.0 if (not fed and pop > 0) else 0.0
	match c.id:
		"residence_ll": drm += fpop * 7.0 * 50.0 / 24.0; brm += 1200.0
		"residence_ml": drm += fpop * 5.0
		"residence_hl": drm += fpop * 2.0; brm += 125.0; good += 40
		"residence_lh": drm += fpop * 7.0; brm += 1800.0
		"residence_mh": drm += fpop / 2.0 * 4.0 / 3.0; brm += 50.0
		"residence_hh": drm += fpop * 4.0 / 3.0; good += 100
	drm += fpop / 4.0                 # overcrowding raises deaths
	brm += fpop / 4.0                 # overcrowding slows births
	drm = minf(drm, float(RES_BASE_DR) - 1.0)

	var pol := world.pollution[world.idx(int(c.center().x), int(c.center().y))]
	bad += pol / 20.0
	good += world.people_pool / 27.0

	# Deaths: normal + pollution. Health cover quarters the death rate.
	var po := int(pol / 16.0) + 1
	var pol_deaths := 95 if po > 100 else (po - 5 if po - 5 > 0 else 1)
	var deaths := int(float(RES_BASE_DR) - drm - 3.0 * po)
	if deaths < 1: deaths = 1
	if has_health: deaths *= 4
	if pop > 0 and randi() % deaths == 0:
		c.population -= 1
		if randi() % 100 < pol_deaths:
			bad += 100
			world.total_money -= 500

	# Births: need FED + EMPLOYED.
	var births := int(RES_BASE_BR + brm)
	if births < 1: births = 1
	if fed and employed and pop > 0 and randi() % births == 0:
		c.population += 1
		good += 50

	c.desirability = good - bad

	var span := maxf(good + bad, 1.0)
	var roll := randf() * span
	if (roll < bad or pop > c.max_pop()) and pop > MIN_RES_POPULATION:
		c.population -= 1
		world.people_pool += 1
	elif world.people_pool > 0 and pop < c.max_pop() and roll > span - good:
		c.population += 1
		world.people_pool -= 1
	c.population = clampi(c.population, 0, c.max_pop())

# ---------------------------------------------------------------- port

func _update_embargoes() -> void:
	# expire old embargoes
	for cc in _embargo.keys():
		if world.total_time >= int(_embargo[cc]):
			_embargo.erase(cc)
	# occasionally start a new multi-year embargo on a random commodity
	if world.total_time % World.DAYS_PER_YEAR == 0 and randi() % 4 == 0:
		var keys := PORT_PRICE.keys()
		var cc: int = keys[randi() % keys.size()]
		_embargo[cc] = world.total_time + (1 + randi() % 4) * World.DAYS_PER_YEAR
		message.emit("Trade embargo on %s." % C.name_of(cc))

func _run_port(groups: Dictionary) -> void:
	_update_embargoes()
	for root in groups:
		var members: Array = groups[root]
		for c in members:
			if c.id != "port" or c.burning:
				continue
			if c.inv[C.LABOR] < 100:
				c.active_ratio = 0.0
				continue
			var traded := false
			var sold := 0.0
			for cc in PORT_PRICE:
				if _embargo.has(cc):
					continue
				var price: float = PORT_PRICE[cc]
				var cap: float = c.cap(cc)
				var qty: float = c.inv[cc] * 0.5
				if qty > 1.0 and c.port_export.get(cc, true):       # export surplus
					c.inv[cc] -= qty
					sold += qty * price
				elif cap > 0.0 and c.inv[cc] < cap * 0.1 and world.total_money > 0 \
						and c.port_import.get(cc, true):            # import to restock
					var buy: float = cap * 0.25
					c.inv[cc] += buy
					world.total_money -= int(buy * price)
					traded = true
			if sold > 0.0:
				world.total_money += int(sold)
				_m_export += sold
				traded = true
			if traded:
				c.inv[C.LABOR] -= 100
				_year_traded = true
				_tech_gain += 0.0002
				c.active_ratio = 1.0
			else:
				c.active_ratio = 0.0

# ---------------------------------------------------------------- rocket

func can_launch(c: Construction) -> bool:
	return c != null and c.id == "rocket" and c.launch_ready

func launch_rocket(c: Construction) -> void:
	if not can_launch(c):
		return
	c.launch_ready = false
	c.complete = false           # spent; would need rebuilding
	c.build_progress = 0.0
	var success := randf() * 100.0 <= world.tech_level or world.tech_level >= 100.0
	if not success:
		_emit_pollution(c, 200.0)
		message.emit("Rocket launch FAILED! (tech %.0f%%)" % world.tech_level)
		return
	_successful_launches += 1
	world.stats["launches"] = _successful_launches
	if _successful_launches <= LAUNCHES_TO_EVACUATE:
		message.emit("Successful test launch %d/%d." % [_successful_launches, LAUNCHES_TO_EVACUATE])
		return
	# evacuate people
	var n := ROCKET_CAPACITY
	var taken: int = min(n, world.people_pool)
	world.people_pool -= taken
	n -= taken
	for r in world.constructions:
		if n <= 0:
			break
		if r.is_residence() and r.population > 0:
			var t: int = min(n, r.population)
			r.population -= t
			n -= t
	_evacuated += (ROCKET_CAPACITY - n)
	world.stats["evacuated"] = _evacuated
	message.emit("Evacuated %d people (total %d)." % [ROCKET_CAPACITY - n, _evacuated])
	if world.stats["population"] <= 0 and _evacuated > 0:
		world.stats["game_over"] = "evacuated"
		message.emit("VICTORY: your people have escaped to a new world!")

# ---------------------------------------------------------------- fire

func _update_fire() -> void:
	var to_remove := []
	for c in world.constructions:
		if c.is_transport() or c.is_power_line():
			continue
		if c.burning:
			_emit_pollution(c, 30.0)
			c.fire_ticks -= 1
			if world.covered(world.cover_fire, c):
				c.fire_ticks -= 3   # fire crews put it out faster
			elif Config.catastrophes:
				_spread_fire(c)     # uncovered fires can jump to neighbours
			if c.fire_ticks <= 0:
				to_remove.append(c)
			continue
		# Spontaneous fires only happen when Catastrophes are enabled. With the
		# option off there are NO fires at all (neither ignition nor spread).
		if not Config.catastrophes:
			continue
		var fc: int = c.def.get("fire_chance", 0)
		if fc <= 0 or world.covered(world.cover_fire, c):
			continue
		if randi() % 2000000 < fc:
			c.burning = true
			c.fire_ticks = FIRE_DURATION
			message.emit("Fire broke out at (%d,%d)!" % [c.origin.x, c.origin.y])
	for c in to_remove:
		var nm: String = c.def.get("name", c.id)
		if c.is_residence():
			var casualties: int = c.population / 2
			world.people_pool += c.population - casualties
			c.population = 0
			message.emit("Fire destroyed %s at (%d,%d) — %d lost." % [nm, c.origin.x, c.origin.y, casualties])
		else:
			message.emit("Fire destroyed %s at (%d,%d)." % [nm, c.origin.x, c.origin.y])
		world.set_burnt(c, world.total_time + BURNT_DURATION)   # leave a ruin
		_remove(c)
	# clear ruins whose time has come
	for key in world.burnt.keys():
		if world.total_time >= int(world.burnt[key]):
			world.burnt.erase(key)

## A burning building tries to ignite one flammable, uncovered neighbour.
## Only called when the Catastrophes option is on.
func _spread_fire(c: Construction) -> void:
	if randi() % 100 >= FIRE_SPREAD_CHANCE:
		return
	for t in c.tiles():
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nc := world.at(t.x + dx, t.y + dy)
				if nc == null or nc == c or nc.burning:
					continue
				if nc.is_transport() or nc.is_power_line():
					continue
				if int(nc.def.get("fire_chance", 0)) <= 0:
					continue
				if world.covered(world.cover_fire, nc):
					continue
				nc.burning = true
				nc.fire_ticks = FIRE_DURATION
				message.emit("Fire spread to (%d,%d)!" % [nc.origin.x, nc.origin.y])
				return   # one ignition per burning building per tick

# ---------------------------------------------------------------- shanties

func _maybe_spawn_shanty() -> void:
	if world.total_time % SHANTY_INTERVAL != 0:
		return
	if world.people_pool < SHANTY_MIN_POOL:
		return
	# find an empty 2x2 next to a road
	for c in world.constructions:
		if not c.is_transport():
			continue
		for n in _orth(c.origin):
			if world.can_place("shanty", n.x, n.y):
				var s := Construction.new("shanty", Vector2i(n.x, n.y))
				for t in s.tiles():
					world.grid[world.idx(t.x, t.y)] = s
				world.constructions.append(s)
				s.population = min(50, world.people_pool)
				world.people_pool -= s.population
				message.emit("A shanty town appeared near (%d,%d)." % [n.x, n.y])
				return

# ---------------------------------------------------------------- pollution

func _emit_pollution(c: Construction, amount: float) -> void:
	var cx := int(c.center().x)
	var cy := int(c.center().y)
	if world.in_bounds(cx, cy):
		world.pollution[world.idx(cx, cy)] += amount
	if world.in_bounds(cx + 1, cy - 1):
		world.pollution[world.idx(cx + 1, cy - 1)] += amount * 0.5

func _update_pollution() -> void:
	for c in world.constructions:
		if c.id == "park":
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var px := int(c.center().x) + dx
					var py := int(c.center().y) + dy
					if world.in_bounds(px, py):
						var i := world.idx(px, py)
						world.pollution[i] = maxf(0.0, world.pollution[i] - 4.0)
		elif c.id == "tip" and c.inv[C.WASTE] > 0.0:
			# buried waste slowly leaches pollution into the ground (worse when full)
			_emit_pollution(c, minf(c.inv[C.WASTE] * 0.00001, 8.0))
	for i in range(world.pollution.size()):
		if world.pollution[i] > 0.0:
			world.pollution[i] *= 0.97

# ---------------------------------------------------------------- tech / money

func _update_tech() -> void:
	world.tech_level += _tech_gain
	world.tech_level -= world.tech_level * TECH_DECAY
	world.tech_level = clampf(world.tech_level, 0.0, 100.0)
	_tech_gain = 0.0

func _settle_money() -> void:
	world.total_money -= int(_m_upkeep)
	world.stats["upkeep"] += int(_m_upkeep)
	_m_upkeep = 0.0
	if world.total_time % World.DAYS_PER_MONTH == 0:
		var income := int(_m_income + _m_goods + _m_coal + _m_export)
		world.total_money += income
		world.stats["income_tax"] += int(_m_income)
		world.stats["goods_tax"] += int(_m_goods)
		world.stats["coal_tax"] += int(_m_coal)
		world.stats["export"] += int(_m_export)
		_m_income = 0.0; _m_goods = 0.0; _m_coal = 0.0; _m_export = 0.0
		var dole: int = int(world.stats["unemployed"]) / World.DAYS_PER_MONTH * DOLE
		world.total_money -= dole
		world.stats["dole"] += dole
		if world.total_money < 0:
			var interest := int(min(-world.total_money * INTEREST, 1000000))
			world.total_money -= interest
			world.stats["interest"] += interest
		# the unhoused pool slowly bleeds away
		if world.people_pool > 100:
			world.people_pool -= maxi(1, world.people_pool / 100)
	world.total_money = clampi(world.total_money, CREDIT_FLOOR, 2000000000)
	if world.total_time % World.DAYS_PER_YEAR == 0:
		for k in ["income_tax", "goods_tax", "coal_tax", "export",
				"dole", "interest", "upkeep", "construction"]:
			world.stats[k] = 0

# ---------------------------------------------------------------- sustainability

func _update_sustainability() -> void:
	if world.total_time % World.DAYS_PER_YEAR != 0:
		return
	var s: Dictionary = world.stats["sustain"]
	var pop: int = world.stats["population"]
	# mining: no ore/coal dug this year and no waste tipped (approximate: no mining)
	s["mining"] = (s["mining"] + 1) if not _year_mined else 0
	s["trade"] = (s["trade"] + 1) if not _year_traded else 0
	s["money"] = (s["money"] + 1) if world.total_money >= 0 else 0
	var pop_ok: bool = pop >= 5000 and abs(pop - _year_start_pop) <= _year_start_pop * 0.02
	s["pop"] = (s["pop"] + 1) if pop_ok else 0
	var tech_ok := world.tech_level >= 50.0 \
		and world.tech_level >= _year_start_tech - 1.0
	s["tech"] = (s["tech"] + 1) if tech_ok else 0
	var fire_ok := _all_have_fire_cover()
	s["fire"] = (s["fire"] + 1) if fire_ok else 0
	# required years: mining 180 trade 180 money 60 pop 60 tech 120 fire 60
	if s["mining"] >= 180 and s["trade"] >= 180 and s["money"] >= 60 \
			and s["pop"] >= 60 and s["tech"] >= 120 and s["fire"] >= 60:
		if world.stats["game_over"] == "":
			world.stats["game_over"] = "sustainable"
			message.emit("VICTORY: you have built a sustainable economy!")
	_year_mined = false
	_year_traded = false
	_year_start_pop = pop
	_year_start_tech = world.tech_level

const HISTORY_CAP := 240   # 20 years of monthly samples

func _record_history() -> void:
	if world.total_time % World.DAYS_PER_MONTH != 0:
		return
	_push_history("Population", world.stats["population"])
	_push_history("Money", world.total_money)
	_push_history("Tech", world.tech_level)
	_push_history("Pollution", world.stats["pollution_total"])
	_push_history("Unemployed", world.stats["unemployed"])

func _push_history(key: String, value: float) -> void:
	var arr: PackedFloat32Array = world.history[key]
	arr.append(value)
	if arr.size() > HISTORY_CAP:
		arr = arr.slice(arr.size() - HISTORY_CAP)
	world.history[key] = arr

func _all_have_fire_cover() -> bool:
	for c in world.constructions:
		var fc: int = c.def.get("fire_chance", 0)
		if fc <= 0 or c.is_transport() or c.is_power_line():
			continue
		if not world.covered(world.cover_fire, c):
			return false
	return true

# ---------------------------------------------------------------- helpers

func _remove(c: Construction) -> void:
	if not (c in world.constructions):
		return
	for t in c.tiles():
		if world.in_bounds(t.x, t.y) and world.grid[world.idx(t.x, t.y)] == c:
			world.grid[world.idx(t.x, t.y)] = null
	world.constructions.erase(c)

func _collect_stats() -> void:
	var pop := 0
	var housed := 0
	var shanties := 0
	for c in world.constructions:
		if c.is_residence():
			pop += c.population
			housed += c.population
		elif c.is_shanty():
			pop += c.population
			shanties += 1
	world.stats["population"] = pop + world.people_pool
	world.stats["housed"] = housed
	world.stats["shanties"] = shanties
	if world.total_time % World.DAYS_PER_MONTH == 0:
		world.stats["unemployed"] = 0
		world.stats["starving"] = 0
	var pt := 0.0
	for i in range(world.pollution.size()):
		pt += world.pollution[i]
	world.stats["pollution_total"] = pt
	# city-wide commodity inventory totals (for the Stats panel)
	var totals := {}
	for cc in range(C.COUNT):
		totals[cc] = 0.0
	for c in world.constructions:
		var con: Construction = c
		for cc in range(C.COUNT):
			totals[cc] += con.inv[cc]
	world.stats["commodity_totals"] = totals
