class_name Vehicles
extends RefCounted
## Animated road traffic for the isometric city view.
##
## Spawns simple cars that hop from one transport tile to an orthogonally
## adjacent transport tile, interpolating their isometric screen position so
## the renderer (Main.gd) can draw them sliding along the roads. Everything is
## fully deterministic: movement variety comes from per-car incrementing
## counters, never from RNG (Godot headless blocks Math.random-style calls and
## the project avoids RandomNumberGenerator here).

const TileSpritesScript = preload("res://scripts/render/TileSprites.gd")

## Iso projection half-dimensions, matching Main.gd (HW=64, HH=32).
const HW := 64
const HH := 32
## Seconds for a car to traverse one tile.
const TRAVEL_TIME := 1.2
## How many sim updates between rebuilds of the cached transport-tile list.
const RESCAN_INTERVAL := 30
## Small upward nudge so the car sits on top of the road diamond.
const ROAD_OFFSET := Vector2(0, -6)

## The four orthogonal grid steps, in a fixed order. Index also selects the
## sprite frame for that direction.
const _STEPS := [
	Vector2i(1, 0),   # +x : moves screen-right & down (SE)
	Vector2i(0, 1),   # +y : moves screen-left  & down (SW)
	Vector2i(-1, 0),  # -x : moves screen-left  & up   (NW)
	Vector2i(0, -1),  # -y : moves screen-right & up   (NE)
]

## Frame filename per direction, indexed the same way as _STEPS. The frame index
## must match lincity's Vehicle direction numbering (Vehicles.cpp): +x screen-SE is
## dir 2, +y SW is dir 0, -x NW is dir 6, -y NE is dir 4. (Previously these were
## swapped within each pair, so cars faced the wrong way.)
const _DIR_FRAMES := [
	"car01-0002.png",  # +x  (screen SE / "lower right",  lincity dir 2)
	"car01-0000.png",  # +y  (screen SW / "lower left",   lincity dir 0)
	"car01-0006.png",  # -x  (screen NW / "upper left",   lincity dir 6)
	"car01-0004.png",  # -y  (screen NE / "upper right",  lincity dir 4)
]

class Car:
	var tile: Vector2i           # tile the car is leaving
	var target: Vector2i         # adjacent transport tile being entered
	var progress: float = 0.0    # 0..1 along the current hop
	var frame: String = ""       # current sprite frame filename
	var step_counter: int = 0    # per-car index for deterministic neighbour choice

var world: World

var _cars: Array[Car] = []
var _transport_tiles: Array[Vector2i] = []
var _rescan_timer: int = RESCAN_INTERVAL
var _spawn_counter: int = 0      # increments to vary spawn positions

func _init(w: World) -> void:
	world = w

## Per-frame tick.
##   delta    : seconds since last update
##   enabled  : when false, clears all cars and does nothing
##   max_cars : desired number of live cars
func update(delta: float, enabled: bool, max_cars: int) -> void:
	if not enabled:
		_cars.clear()
		return
	if world == null or max_cars <= 0:
		_cars.clear()
		return

	_rescan_timer += 1
	if _rescan_timer >= RESCAN_INTERVAL or _transport_tiles.is_empty():
		_rebuild_transport_tiles()
		_rescan_timer = 0

	if _transport_tiles.is_empty():
		_cars.clear()
		return

	# Advance existing cars.
	var i := 0
	while i < _cars.size():
		var car: Car = _cars[i]
		if not _advance_car(car, delta):
			_cars.remove_at(i)
		else:
			i += 1

	# Top up to max_cars.
	while _cars.size() < max_cars:
		var car := _spawn_car()
		if car == null:
			break
		_cars.append(car)

	# If we somehow have too many (max_cars lowered), trim.
	while _cars.size() > max_cars:
		_cars.remove_at(_cars.size() - 1)

## Returns false if the car can no longer move (should be removed/respawned).
func _advance_car(car: Car, delta: float) -> bool:
	car.progress += delta / TRAVEL_TIME
	while car.progress >= 1.0:
		car.progress -= 1.0
		# Arrived at target: it becomes the new current tile. Remember the tile we
		# just left FIRST — once we overwrite car.tile, that information is gone.
		var came_from: Vector2i = car.tile
		car.tile = car.target
		if not _is_transport(car.tile):
			return false  # road was bulldozed under us
		var next := _pick_neighbour(car, came_from)
		if next == car.tile:
			return false  # dead end / isolated tile -> respawn elsewhere
		car.target = next
		car.frame = _frame_for_step(next - car.tile)
	return true

## Deterministically choose an orthogonal transport neighbour. Uses the car's
## own incrementing counter so different cars (and successive hops) vary without
## any RNG. Prefers not to immediately reverse direction when alternatives exist.
## `came_from` is the tile the car just left, so we can avoid an instant U-turn.
func _pick_neighbour(car: Car, came_from: Vector2i) -> Vector2i:
	var valid: Array[Vector2i] = []
	for s_i in range(_STEPS.size()):
		var step: Vector2i = _STEPS[s_i]
		var n: Vector2i = car.tile + step
		if _is_transport(n):
			valid.append(n)
	if valid.is_empty():
		return car.tile

	# Prefer neighbours other than where we just came from.
	var forward: Array[Vector2i] = []
	for n in valid:
		if n != came_from:
			forward.append(n)
	var pool: Array[Vector2i] = forward if not forward.is_empty() else valid

	car.step_counter += 1
	var pick: int = car.step_counter % pool.size()
	return pool[pick]

## Build a fresh car on some transport tile, varied by an internal counter.
func _spawn_car() -> Car:
	if _transport_tiles.is_empty():
		return null
	var attempts := 0
	while attempts < _transport_tiles.size():
		_spawn_counter += 1
		var start: Vector2i = _transport_tiles[_spawn_counter % _transport_tiles.size()]
		var car := Car.new()
		car.tile = start
		car.step_counter = _spawn_counter
		var next := _pick_neighbour_from(start, _spawn_counter)
		if next != start:
			car.target = next
			car.frame = _frame_for_step(next - start)
			return car
		attempts += 1
	return null

## Neighbour pick for a freshly spawned car (no came-from to avoid).
func _pick_neighbour_from(tile: Vector2i, counter: int) -> Vector2i:
	var valid: Array[Vector2i] = []
	for s_i in range(_STEPS.size()):
		var step: Vector2i = _STEPS[s_i]
		var n: Vector2i = tile + step
		if _is_transport(n):
			valid.append(n)
	if valid.is_empty():
		return tile
	return valid[counter % valid.size()]

func _frame_for_step(step: Vector2i) -> String:
	for s_i in range(_STEPS.size()):
		var s: Vector2i = _STEPS[s_i]
		if s == step:
			return _DIR_FRAMES[s_i]
	return _DIR_FRAMES[0]

## Is the tile in bounds and occupied by a transport construction?
func _is_transport(t: Vector2i) -> bool:
	if not world.in_bounds(t.x, t.y):
		return false
	var c: Construction = world.at(t.x, t.y)
	if c == null:
		return false
	return c.is_transport()

## Cache the list of transport tiles (one entry per transport-construction
## footprint tile). Cheap enough to do every RESCAN_INTERVAL ticks.
func _rebuild_transport_tiles() -> void:
	_transport_tiles.clear()
	for i in range(world.constructions.size()):
		var c: Construction = world.constructions[i]
		if c == null or not c.is_transport():
			continue
		for t in c.tiles():
			_transport_tiles.append(t)

## Isometric screen-center for a tile, matching Main.gd's projection.
func _tile_center(t: Vector2i) -> Vector2:
	return Vector2((t.x - t.y) * HW, (t.x + t.y) * HH)

## Returns an Array of { "pos": Vector2, "tex": Texture2D } for the renderer.
## `pos` is the interpolated iso screen position; cars with no texture are
## skipped.
func render_list() -> Array:
	var out := []
	for car_v in _cars:
		var car: Car = car_v
		var tex: Texture2D = TileSpritesScript.texture_for(car.frame)
		if tex == null:
			continue
		var a := _tile_center(car.tile)
		var b := _tile_center(car.target)
		var pos: Vector2 = a.lerp(b, car.progress) + ROAD_OFFSET
		out.append({"pos": pos, "tex": tex})
	return out
