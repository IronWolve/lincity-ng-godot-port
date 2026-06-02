extends SceneTree
## Integration test: save/load round-trip + sprite/texture resolution.
## Run: godot4 --headless -s res://scripts/test_systems.gd

func _init() -> void:
	var ok := true

	# --- build a city and run it ---
	var world := World.new()
	var sim := Simulation.new(world)
	var cx := World.WIDTH / 2
	var cy := World.HEIGHT / 2
	for i in range(10):
		world.place("road", cx + i, cy)
	world.place("water_well", cx, cy + 1)
	world.place("farm", cx + 2, cy + 1)
	world.place("residence_ll", cx + 6, cy + 1)
	world.place("market", cx + 4, cy - 2)
	world.place("monument", cx + 8, cy - 2)   # staged construction
	world.total_money = 50000
	world.people_pool = 120
	for d in range(500):
		sim.tick()
	var money_before := world.total_money
	var pop_before: int = world.stats["population"]
	var n_before := world.constructions.size()
	print("after 500 ticks: money=%d pop=%d cons=%d tech=%.2f" % [
		money_before, pop_before, n_before, world.tech_level])

	# --- save / load round-trip ---
	if not SaveLoad.save_game(world, "test"):
		push_error("FAIL: save_game returned false"); ok = false
	var w2 := SaveLoad.load_game("test")
	if w2 == null:
		push_error("FAIL: load_game returned null"); ok = false
	else:
		if w2.total_money != money_before:
			push_error("FAIL: money mismatch %d vs %d" % [w2.total_money, money_before]); ok = false
		if w2.constructions.size() != n_before:
			push_error("FAIL: construction count %d vs %d" % [w2.constructions.size(), n_before]); ok = false
		# grid references must be rebuilt
		var any_grid := false
		for c in w2.constructions:
			var con: Construction = c
			if w2.at(con.origin.x, con.origin.y) == con:
				any_grid = true
		if not any_grid:
			push_error("FAIL: grid refs not rebuilt"); ok = false
		# loaded world must keep simulating
		var sim2 := Simulation.new(w2)
		for d in range(50):
			sim2.tick()
		print("loaded world ticked OK: money=%d pop=%d" % [w2.total_money, w2.stats["population"]])

	# --- sprite / texture resolution ---
	var missing_sprite: Array = []
	var missing_tex: Array = []
	for id in BuildingDefs.all_ids():
		var sid: String = id
		var frames: Array = TileSprites.frames_for(sid)
		if frames.is_empty():
			missing_sprite.append(sid)
			continue
		var fn: String = frames[0]
		var tex: Texture2D = TileSprites.texture_for(fn)
		if tex == null:
			missing_tex.append("%s->%s" % [sid, fn])
	print("buildings with no sprite mapping: %s" % str(missing_sprite))
	print("buildings whose first texture failed to load: %s" % str(missing_tex))
	# terrain textures
	for k in ["green", "water", "desert"]:
		var f: Array = TileSprites.frames_for(k)
		var tx: Texture2D = TileSprites.texture_for(f[0]) if not f.is_empty() else null
		if tx == null:
			push_error("FAIL: terrain texture %s missing" % k); ok = false

	# --- scenarios apply and run ---
	for sid in Scenarios.ids():
		var scid: String = sid
		var sc: Dictionary = Scenarios.by_id(scid)
		var sw := World.new(int(sc.get("seed", 1)))
		var ssim := Simulation.new(sw)
		var bx := World.WIDTH / 2
		var by := World.HEIGHT / 2
		var blds: Array = sc.get("buildings", [])
		for b in blds:
			var bd: Dictionary = b
			sw.place(bd["id"], bx + int(bd["dx"]), by + int(bd["dy"]))
		sw.total_money = int(sc.get("money", 1000))
		sw.people_pool = int(sc.get("people_pool", 100))
		for d in range(30):
			ssim.tick()
		print("scenario %-11s ok: cons=%d money=%d" % [scid, sw.constructions.size(), sw.total_money])

	# --- directional power-line + bridge resolvers point at real files ---
	var pl: String = TileSprites.power_line_frame(["l", "u", "d", "r"], true)
	var br: String = TileSprites.bridge_frame("road", ["l", "r"])
	if TileSprites.texture_for(pl) == null:
		push_error("FAIL: power-line frame %s missing" % pl); ok = false
	if TileSprites.texture_for(br) == null:
		push_error("FAIL: bridge frame %s missing" % br); ok = false
	print("power-line cross -> %s   road bridge -> %s" % [pl, br])

	# --- help browser parses without crashing ---
	var hb := HelpBrowser.new()
	root.add_child(hb)
	for topic in ["help", "economy", "market", "residential", "power"]:
		hb.open(topic)
	hb.toggle()
	print("help browser opened %d topics OK" % 5)
	hb.queue_free()

	# --- GUI icons (dock + speed) resolve to real textures ---
	var missing_icons: Array = []
	for id in BuildingDefs.all_ids():
		var iid: String = id
		if not BuildingDefs.get_def(iid).get("buildable", true):
			continue
		if UiIcons.build_icon(iid) == null:
			missing_icons.append(iid)
	for nm in ["pause", "normal", "fast", "faster"]:
		if UiIcons.speed_icon(nm) == null:
			missing_icons.append("speed:" + nm)
	if UiIcons.tool_icon("inspect") == null or UiIcons.tool_icon("bulldoze") == null:
		missing_icons.append("tool-icons")
	print("missing GUI icons: %s" % str(missing_icons))
	if not missing_icons.is_empty():
		push_error("FAIL: missing GUI icons"); ok = false

	# --- widget construction smoke (EcoGraph/Minimap build with a live world) ---
	var eg := EcoGraph.new()
	eg.world = world
	root.add_child(eg)
	var mm := Minimap.new()
	mm.world = world
	root.add_child(mm)
	print("eco/minimap widgets constructed OK")
	eg.queue_free()
	mm.queue_free()

	print("SYSTEMS TEST: %s" % ("PASS" if ok else "FAIL"))
	quit()
