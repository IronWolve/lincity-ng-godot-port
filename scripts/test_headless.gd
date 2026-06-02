extends SceneTree
## Headless smoke test: build a small VALID starter town and assert the economy
## actually grows (population housed > 0 and rising), catching death-spirals.
## Run with:  godot4 --headless --path . -s res://scripts/test_headless.gd

func _spot(world: World, id: String, near: Vector2i) -> Vector2i:
	for r in range(0, 30):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if world.can_place(id, near.x + dx, near.y + dy):
					return Vector2i(near.x + dx, near.y + dy)
	return Vector2i(-1, -1)

func _p(world: World, id: String, near: Vector2i) -> Construction:
	var s := _spot(world, id, near)
	return world.place_free(id, s.x, s.y) if s.x >= 0 else null

func _init() -> void:
	var world := World.new()
	var sim := Simulation.new(world)
	var cx := World.WIDTH / 2
	var cy := World.HEIGHT / 2
	for i in range(18):
		world.place_free("road", cx - 6 + i, cy)
	_p(world, "water_well", Vector2i(cx - 6, cy + 1))
	_p(world, "windmill", Vector2i(cx - 6, cy - 5))
	_p(world, "farm", Vector2i(cx - 3, cy + 1))
	_p(world, "farm", Vector2i(cx - 3, cy - 6))
	_p(world, "residence_ll", Vector2i(cx + 1, cy + 1))
	_p(world, "residence_ll", Vector2i(cx + 5, cy + 1))
	_p(world, "market", Vector2i(cx + 4, cy - 4))
	_p(world, "pottery", Vector2i(cx + 9, cy + 1))
	world.total_money = 100000
	world.people_pool = 200

	print("placed constructions: %d" % world.constructions.size())
	print("year mon | money | pop housed | unemp | tech%% | pollution")
	var peak_housed := 0
	for day in range(3601):
		sim.tick()
		peak_housed = maxi(peak_housed, world.stats["housed"])
		if day % 600 == 0:
			var s := world.stats
			print("%4d %3d | %8d | %4d %4d | %4d | %5.1f | %7.1f" % [
				world.total_time / World.DAYS_PER_YEAR,
				(world.total_time % World.DAYS_PER_YEAR) / World.DAYS_PER_MONTH + 1,
				world.total_money, s["population"], s["housed"],
				s["unemployed"], world.tech_level, s["pollution_total"]])

	var ok := true
	if world.stats["population"] <= 0:
		push_error("FAIL: population collapsed to zero"); ok = false
	if peak_housed < 30:
		push_error("FAIL: residences never filled (peak housed %d) — economy not working" % peak_housed); ok = false
	print("peak housed: %d" % peak_housed)
	print("SMOKE TEST: %s" % ("PASS" if ok else "FAIL"))
	quit()
