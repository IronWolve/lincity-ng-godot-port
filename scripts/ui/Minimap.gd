class_name Minimap
extends Control
## Isometric overview of the whole map (terrain + buildings), with the current
## camera viewport outlined — matching the original's diamond minimap shape.

signal jump_to(tile: Vector2i)

const C = preload("res://scripts/sim/Commodities.gd")

# overlay modes (must match Main.OV_*)
const OV_NONE := 0
const OV_POLLUTION := 1
const OV_POWER := 2
const OV_FIRE := 3
const OV_HEALTH := 4
const OV_FOOD := 5
const OV_SPORT := 6
const OV_COAL := 7
const OV_ORE := 8
const OV_TRAFFIC := 9
const OV_STARVE := 10
const OV_UNEMP := 11
const OV_HEIGHT := 12
const OV_FLOW_FOOD := 13
const OV_FLOW_GOODS := 14
const OV_FLOW_ORE := 15
const OV_FLOW_COAL := 16

var world: World
var overlay := 0                # set by Main each frame
var get_view: Callable          # optional: returns Rect2 of visible tiles
var _blink := true              # toggled in _draw for blinking overlays (sport cover)

func _ready() -> void:
	custom_minimum_size = Vector2(248, 196)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true   # keep the viewport outline (and everything) inside the box

func _gui_input(event: InputEvent) -> void:
	if world == null:
		return
	if event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		var hw: float = size.x / float(World.WIDTH + World.HEIGHT)
		var hh: float = size.y / float(World.WIDTH + World.HEIGHT)
		var sum: float = (mb.position.y - hh) / hh          # tx + ty
		var diff: float = mb.position.x / hw - World.HEIGHT  # tx - ty
		var tx := int(round((sum + diff) * 0.5))
		var ty := int(round((sum - diff) * 0.5))
		if world.in_bounds(tx, ty):
			jump_to.emit(Vector2i(tx, ty))

func _iso(tx: float, ty: float, hw: float, hh: float) -> Vector2:
	return Vector2((tx - ty + World.HEIGHT) * hw, (tx + ty) * hh + hh)

# overlay tint for a tile; alpha 0 = no tint (returned Color is blended over base)
func _overlay_color(i: int, c: Construction) -> Color:
	match overlay:
		OV_POLLUTION:
			var p := world.pollution[i]
			if p > 0.5:
				return Color(1, 0.15, 0.15, clampf(p / 80.0, 0.25, 1.0))
		OV_FIRE:
			if world.cover_fire[i] != 0: return Color(0.3, 0.4, 1.0, 0.85)
		OV_HEALTH:
			if world.cover_health[i] != 0: return Color(0.3, 1.0, 0.4, 0.85)
		OV_FOOD:
			if world.cover_market[i] != 0: return Color(1.0, 0.7, 0.2, 0.85)
		OV_SPORT:
			# sport (cricket) cover blinks, matching the original minimap
			if world.cover_cricket[i] != 0 and _blink: return Color(0.7, 0.3, 1.0, 0.85)
		OV_COAL:
			if world.coal_surveyed and world.coal_reserve[i] > 1.0:
				return Color(0.05, 0.05, 0.05, clampf(world.coal_reserve[i] / 12000.0, 0.3, 1.0))
		OV_ORE:
			if world.ore_reserve[i] > 1.0:
				return Color(0.6, 0.4, 0.2, clampf(world.ore_reserve[i] / 6000.0, 0.25, 0.9))
		OV_POWER:
			if c != null and (c.is_power_line() or c.id == "substation"
					or c.def.get("is_power", false)):
				return Color(1.0, 0.9, 0.1, 0.95)
		OV_TRAFFIC:
			if c != null and c.is_transport():
				return Color(0.2, 0.85, 1.0, 0.95)
		OV_STARVE:
			if c != null and c.is_residence() and c.population > 0 \
					and c.inv[C.FOOD] < c.population:
				return Color(1, 0.1, 0.1, 0.95)
		OV_UNEMP:
			if c != null and c.is_residence() and c.population > 0 and c.desirability < 0:
				return Color(1.0, 0.9, 0.2, 0.95)
		OV_HEIGHT:
			var h := clampf((world.altitude[i] + 3.0) / 6.0, 0.0, 1.0)
			return Color(h, h, h, 0.7)
		OV_FLOW_FOOD:
			return _flow_tint(c, C.FOOD, Color(0.3, 1.0, 0.3))
		OV_FLOW_GOODS:
			return _flow_tint(c, C.GOODS, Color(1.0, 0.8, 0.2))
		OV_FLOW_ORE:
			return _flow_tint(c, C.ORE, Color(0.75, 0.45, 0.2))
		OV_FLOW_COAL:
			return _flow_tint(c, C.COAL, Color(0.2, 0.2, 0.25))
	return Color(0, 0, 0, 0)

## Tint a transport tile by how loaded it is with one commodity (its per-tile
## buffer fill ratio) — visualises congestion / what's actually moving where.
func _flow_tint(c: Construction, cc: int, base: Color) -> Color:
	if c != null and c.is_transport():
		var cap: float = float(c.def.get("capacity", 0))
		if cap > 0.0:
			var r: float = clampf(c.inv[cc] / cap, 0.0, 1.0)
			if r > 0.01:
				return Color(base.r, base.g, base.b, clampf(0.3 + r * 0.65, 0.0, 0.95))
	return Color(0, 0, 0, 0)

func _draw() -> void:
	if world == null:
		return
	# ~2 Hz blink phase for blinking overlays (sport cover)
	_blink = (Time.get_ticks_msec() / 400) % 2 == 0
	var span := float(World.WIDTH + World.HEIGHT)
	var hw := size.x / span
	var hh := size.y / span
	for ty in range(World.HEIGHT):
		for tx in range(World.WIDTH):
			var i := world.idx(tx, ty)
			var col: Color
			var c: Construction = world.grid[i]
			if c != null:
				col = c.def.get("color", Color.GRAY)
			elif world.is_river[i] != 0:
				col = Color("3a6ea5")
			elif world.underground_water[i] != 0:
				col = Color("5a8a4a")
			else:
				col = Color("b9a878")
			# apply the active overlay tint
			if overlay != OV_NONE:
				var oc := _overlay_color(i, c)
				if oc.a > 0.0:
					col = col.lerp(Color(oc.r, oc.g, oc.b), oc.a)
			var ctr := _iso(tx, ty, hw, hh)
			draw_colored_polygon(PackedVector2Array([
				ctr + Vector2(0, -hh), ctr + Vector2(hw, 0),
				ctr + Vector2(0, hh), ctr + Vector2(-hw, 0)]), col)
	# camera viewport outline
	if get_view.is_valid():
		var v: Rect2 = get_view.call()
		var p := PackedVector2Array([
			_iso(v.position.x, v.position.y, hw, hh),
			_iso(v.position.x + v.size.x, v.position.y, hw, hh),
			_iso(v.position.x + v.size.x, v.position.y + v.size.y, hw, hh),
			_iso(v.position.x, v.position.y + v.size.y, hw, hh)])
		p.append(p[0])
		draw_polyline(p, Color(1, 1, 1, 0.9), 1.0)
