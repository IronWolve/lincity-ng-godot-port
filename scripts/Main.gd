extends Node2D
## Root controller: owns the World + Simulation, renders the map isometrically
## using the real lincity-ng sprites, plays audio, handles build input and the
## camera, drives ticks, and wires save/load + the HUD.

const C = preload("res://scripts/sim/Commodities.gd")

# isometric tile metrics (ground diamond 128x64)
const TILE_W := 128
const TILE_H := 64
const HW := 64    # TILE_W / 2
const HH := 32    # TILE_H / 2

var world: World
var sim: Simulation
var audio: AudioManager

var current_tool := "residence_ll"
var bulldoze_mode := false
var overlay := 0
const OVERLAY_NAMES := ["None", "Pollution", "Power", "Fire cover",
	"Health cover", "Food cover", "Sport cover", "Coal reserve", "Ore reserve",
	"Traffic", "Starvation", "Unemployment", "Terrain height",
	"Food flow", "Goods flow", "Ore flow", "Coal flow"]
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

var speed_idx := 1
const SPEEDS := [0.0, 2.0, 10.0, 40.0]
const SPEED_NAMES := ["Paused", "Slow", "Medium", "Fast"]
var _tick_accum := 0.0
var _anim_time := 0.0
const COMMUNE_GROW_TICKS := World.DAYS_PER_YEAR   # commune forest matures over ~1 year

var camera: Camera2D
var inspector: Label
var inspector_panel: PanelContainer
var _insp_page := 0               # 0 inventory, 1 production, 2 ground
var _insp_trade_btn: Button
var _trade_panel: PanelContainer
var _sound_panel: PanelContainer
var _dock_panel: PanelContainer
var _dock_moving := false
var _speed_panel: PanelContainer
var _speed_moving := false
var _saveload_panel: PanelContainer
var msglog: Label
var _msg_panel: PanelContainer
var _msg_scroll: ScrollContainer
var _msg_moving := false
var _msg_resizing := false       # dragging the message box ⤡ resize grip
var _msg_user_sized := false     # once true, stop auto-sizing the message box
# Per-panel edge affinity: panel -> {h:"left"/"right", hgap, v:"top"/"bottom", vgap}.
# Captured at startup and after each drag; re-applied on resize so floating panels
# keep their distance to the screen edges they were near (e.g. when toggling
# fullscreen) instead of drifting into the middle.
var _panel_anchor := {}
var launch_btn: Button
var hover_tile := Vector2i(-1, -1)
var selected: Construction = null
var _messages: Array[String] = []

var objective := ""
var help_browser: HelpBrowser
var game_menu: PanelContainer
var sound_btn: Button
var sound_on := true
var status_bar: Label
var minimap: Minimap
var eco_graph: EcoGraph
var _stats_panel: PanelContainer
var _stats_window: Control          # the big Gamestats popup (toggled)
var _stats_summ: Label              # the live summary line in the stats window
var _stats_rows: Array = []         # [building_id_or_"residence", value Label] for live counts
var _statswin_moving := false       # dragging the stats window
var _overlay_label: Label           # on-map "current overlay" caption
var _stats_grip: Label
var _stats_resizing := false
var stat_rows := {}    # row key -> value Label
var finance_rows := {} # finance stat key -> value Label (the $ tab)
var stat_bars := {}    # row key -> ProgressBar (fill relative to running peak)
var _stat_max := {}    # row key -> running peak (for bar normalisation)
var _stat_now := {}        # this-frame numeric values
var _stat_baseline := {}   # last month's values (for trend arrows)
var flyout: PanelContainer
var flyout_box: HBoxContainer
var flyout_cat := ""
var money_label: Label
var _ui_layer: CanvasLayer
var _tabs: TabContainer
var options_menu: OptionsMenu
var vehicles: Vehicles
var query_mode := false           # distinct query tool (vs build/inspect)
var _insp_dragging := false       # dragging the info panel
var evacuate_mode := false        # evacuate tool
var hide_buildings := false       # 'h' — hide buildings to see the ground
var _fps := 0.0
var _amb_timer := 12.0
var _unlocked := {}               # building ids already unlocked (for New Invention popup)
var _dragging := false            # drag-to-build state
var _panning := false             # middle-mouse drag-to-pan state
# representative icon per build category for the dock
const CAT_ICON := {
	"Housing": "residence_ll", "Food & Raw": "farm", "Industry": "market",
	"Power": "coal_power", "Transport": "road", "Services": "health",
	"Technology": "university", "Waste": "tip", "Special": "rocket",
}
# building id -> help topic (right-click an icon for context help)
const HELP_TOPIC := {
	"residence_ll": "residential", "residence_ml": "residential", "residence_hl": "residential",
	"residence_hh": "residential", "farm": "farm", "water_well": "waterwell",
	"commune": "commune", "ore_mine": "oremine", "coal_mine": "coalmine",
	"pottery": "pottery", "blacksmith": "blacksmith", "mill": "mill",
	"light_industry": "industryl", "heavy_industry": "industryh", "windmill": "windmill",
	"wind_power": "windmill", "coal_power": "powerscoal", "solar_power": "powerssolar",
	"substation": "substation", "power_line": "powerline", "track": "track", "road": "road",
	"rail": "rail", "market": "market", "health": "health", "fire_station": "firestation",
	"cricket": "cricket", "park": "park", "school": "school", "university": "university",
	"monument": "monument", "tip": "tip", "recycle": "recycle", "port": "port", "rocket": "rocket",
}
const STAT_KEYS := ["Population", "Tenants", "Shanties", "Tech Level", "Money",
	"Air Pollution", "Food", "Labor", "Coal", "Goods", "Ore", "Steel",
	"Waste", "Lo-Volt", "Hi-Volt", "Water"]
# $ (finance) tab rows: [world.stats key, label, is_expense].
const FINANCE_KEYS := [
	["income_tax", "Income tax", false],
	["goods_tax", "Goods tax", false],
	["coal_tax", "Coal tax", false],
	["export", "Exports", false],
	["construction", "Construction", true],
	["upkeep", "Upkeep", true],
	["dole", "Unemployment", true],
	["interest", "Interest", true],
]

func _ready() -> void:
	Config.load_cfg()
	Config.apply_locale()
	audio = AudioManager.new()
	add_child(audio)
	Config.apply_audio(audio)
	Config.apply_window()
	_apply_scenario()
	vehicles = Vehicles.new(world)
	_setup_camera()
	_build_ui()
	if Config.music_on:
		audio.start_music()   # respect the saved music on/off setting
	_init_unlocked()
	set_process(true)
	call_deferred("_clamp_panels_onscreen")   # ensure panels open fully on-screen
	call_deferred("_init_panel_anchors")      # remember initial edge positions
	if OS.has_environment("LINCITY_SELFTEST"):
		_run_selftest()

# record which buildings are already tech-unlocked so we can pop "New Invention"
func _init_unlocked() -> void:
	for id in BuildingDefs.all_ids():
		var d := BuildingDefs.get_def(id)
		if d.get("buildable", true) and world.tech_level >= d.get("tech", 0.0):
			_unlocked[id] = true

# Exercises the draw-heavy UI (Eco tab, overlays, flyout) in real frames, then
# quits — used only by the headless render test (LINCITY_SELFTEST=1).
func _run_selftest() -> void:
	# build a small road city so vehicles/traffic have content
	var cx := World.WIDTH / 2
	var cy := World.HEIGHT / 2
	for i in range(10):
		world.place_free("road", cx + i, cy)
	world.place_free("residence_ll", cx, cy + 1)
	world.place_free("market", cx + 4, cy - 3)
	world.place_free("water_well", cx + 6, cy + 1)
	world.place_free("farm", cx + 2, cy + 1)
	world.people_pool = 300
	for i in range(1300):
		sim.tick()
		_check_new_invention()
	_show_group(BUILD_GROUPS[4][2], "Power", 5)   # exercise the flyout
	_show_tools(0)
	options_menu.open()
	Dialog.info(_ui_layer, "Self-test", "Exercising dialogs.")
	if world.constructions.size() > 1:
		selected = world.constructions[1]   # exercise the inspector pages
	# cycle through every overlay (and inspector page) over a few frames, then quit
	for n in range(OVERLAY_NAMES.size()):
		var mode := n
		var tt := get_tree().create_timer(0.15 * (n + 1))
		tt.timeout.connect(func():
			overlay = mode
			_insp_page = mode % 3
			_tabs.current_tab = mode % 3)
	var done := get_tree().create_timer(0.15 * (OVERLAY_NAMES.size() + 2))
	done.timeout.connect(func(): get_tree().quit())

func _apply_scenario() -> void:
	var pending := Scenarios.pending
	if pending == "__load__" or pending == "__continue__" or pending == "__loadslot__":
		var slot := "quicksave"
		if pending == "__continue__":
			slot = "continue"
		elif pending == "__loadslot__":
			slot = Scenarios.pending_slot
		if SaveLoad.has_save(slot):
			var w := SaveLoad.load_game(slot)
			if w != null:
				world = w
				sim = Simulation.new(world)
				sim.message.connect(_on_message)
				objective = "Continue your saved city."
				return
	# load a legacy lincity-ng .scn.gz / .sav map
	if pending == "__legacy__":
		var lw := LegacySave.load_file(Scenarios.pending_legacy_path)
		if lw != null:
			world = lw
			sim = Simulation.new(world)
			sim.message.connect(_on_message)
			objective = "Legacy map: %s" % Scenarios.pending_legacy_path.get_file()
			_on_message("Loaded legacy map: %s" % Scenarios.pending_legacy_path.get_file())
			return
		# fall through to sandbox if it failed to load
	# free-play "New Game" with a chosen generator / size / village / trees
	if pending == "__newgame__":
		World.WIDTH = Config.world_size
		World.HEIGHT = Config.world_size
		world = World.new(int(Time.get_ticks_msec()), Scenarios.pending_generator)
		sim = Simulation.new(world)
		sim.message.connect(_on_message)
		if not Scenarios.pending_trees:
			world.trees.fill(0)
		world.total_money = 200000
		world.people_pool = 200
		if Scenarios.pending_village:
			_place_starter_village()
		objective = "Free play — build a thriving city."
		_on_message("New game: %s map, %d×%d." % [
			Scenarios.pending_generator.capitalize(), World.WIDTH, World.HEIGHT])
		return
	var sc := Scenarios.by_id(pending if pending != "" else "sandbox")
	World.WIDTH = Config.world_size      # configurable map size for new games
	World.HEIGHT = Config.world_size
	world = World.new(int(sc.get("seed", 12345)), sc.get("generator", "delta"))
	sim = Simulation.new(world)
	sim.message.connect(_on_message)
	var cx := World.WIDTH / 2
	var cy := World.HEIGHT / 2
	var buildings: Array = sc.get("buildings", [])
	for b in buildings:
		var bd: Dictionary = b
		var bid: String = bd["id"]
		world.place_free(bid, cx + int(bd["dx"]), cy + int(bd["dy"]))
	world.total_money = int(sc.get("money", 100000))
	world.people_pool = int(sc.get("people_pool", 150))
	objective = sc.get("objective", "")
	if objective != "":
		_on_message("Scenario: %s — %s" % [sc.get("name", ""), objective])

# a small free-play starter town, placed on valid tiles
func _place_starter_village() -> void:
	var cx := World.WIDTH / 2
	var cy := World.HEIGHT / 2
	for i in range(12):
		world.place_free("road", cx - 4 + i, cy)
	_village_place("water_well", cx - 4, cy + 1)
	_village_place("windmill", cx - 4, cy - 5)
	_village_place("farm", cx - 1, cy + 1)
	_village_place("residence_ll", cx + 3, cy + 1)
	_village_place("market", cx + 6, cy - 4)

func _village_place(id: String, near_x: int, near_y: int) -> void:
	for r in range(0, 20):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if world.can_place(id, near_x + dx, near_y + dy):
					world.place_free(id, near_x + dx, near_y + dy)
					return

func _setup_camera() -> void:
	camera = Camera2D.new()
	camera.position = Vector2(0, World.HEIGHT * HH)   # centre on the map
	add_child(camera)

# ---------------------------------------------------------------- loop

func _process(delta: float) -> void:
	_anim_time += delta
	_fps = Engine.get_frames_per_second()
	# drag the minimap panel / build dock by the global mouse delta (robust even
	# when the cursor leaves the small drag handle)
	if _stats_moving or _dock_moving or _speed_moving or _msg_moving:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			# released — snap the moved panel to the nearest screen edge, then stop
			if _stats_moving: _snap_panel(_stats_panel); _remember_anchor(_stats_panel)
			if _dock_moving: _snap_panel(_dock_panel); _remember_anchor(_dock_panel)
			if _speed_moving: _snap_panel(_speed_panel); _remember_anchor(_speed_panel)
			if _msg_moving: _snap_panel(_msg_panel); _remember_anchor(_msg_panel)
			_stats_moving = false; _dock_moving = false
			_speed_moving = false; _msg_moving = false
		else:
			var mp := get_global_mouse_position()
			var d := mp - _drag_last
			_drag_last = mp
			if _msg_moving and _msg_panel != null:
				_msg_panel.offset_left += d.x; _msg_panel.offset_right += d.x
				_msg_panel.offset_top += d.y; _msg_panel.offset_bottom += d.y
			if _stats_moving and _stats_panel != null:
				_stats_panel.offset_left += d.x; _stats_panel.offset_right += d.x
				_stats_panel.offset_top += d.y; _stats_panel.offset_bottom += d.y
			if _dock_moving and _dock_panel != null:
				_dock_panel.offset_left = maxf(0.0, _dock_panel.offset_left + d.x)
				_dock_panel.offset_top = maxf(0.0, _dock_panel.offset_top + d.y)
			if _speed_moving and _speed_panel != null:
				_speed_panel.offset_left += d.x
				_speed_panel.offset_top += d.y; _speed_panel.offset_bottom += d.y
	# resize the message box from its bottom-right ⤡ grip: top-left corner stays
	# put, the bottom-right corner follows the cursor (normal window resize).
	# Switches the box to manual sizing.
	if _msg_resizing:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or _msg_panel == null:
			_msg_resizing = false
			if _msg_panel != null: _remember_anchor(_msg_panel)
		else:
			var mp := get_global_mouse_position()
			var d := mp - _drag_last
			_drag_last = mp
			# height: extend the bottom edge downward (min 60 tall)
			_msg_panel.offset_bottom = maxf(_msg_panel.offset_top + 60.0, _msg_panel.offset_bottom + d.y)
			# width: extend the right edge (min 180 wide)
			_msg_panel.offset_right = maxf(_msg_panel.offset_left + 180.0, _msg_panel.offset_right + d.x)
			msglog.custom_minimum_size.x = _msg_panel.offset_right - _msg_panel.offset_left - 24.0
	# drag the (transient) City Statistics window — handled separately since it's
	# not one of the persistent edge-snapped panels
	if _statswin_moving:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
				or _stats_window == null or not is_instance_valid(_stats_window):
			_statswin_moving = false
		else:
			var mp := get_global_mouse_position()
			var d := mp - _drag_last
			_drag_last = mp
			_stats_window.offset_left += d.x; _stats_window.offset_right += d.x
			_stats_window.offset_top += d.y; _stats_window.offset_bottom += d.y
	var blocked := (game_menu != null and game_menu.visible) \
		or (options_menu != null and options_menu.visible) \
		or (help_browser != null and help_browser.visible)
	# modal UI pauses the simulation and map panning
	if blocked:
		_update_hud()
		queue_redraw()
		return
	var sp: float = SPEEDS[speed_idx]
	if sp > 0.0:
		_tick_accum += delta * sp
		while _tick_accum >= 1.0:
			sim.tick()
			_tick_accum -= 1.0
			_check_new_invention()
	if Config.music_by_tech:
		audio.set_track_for_tech(world.tech_level)
	vehicles.update(delta, Config.car_anim, _max_cars())
	_ambient(delta)
	_handle_pan(delta)
	_edge_scroll(delta)
	_update_hud()
	queue_redraw()

func _max_cars() -> int:
	return clampi(world.stats.get("housed", 0) / 60, 0, 40)

# Contextual ambient soundscape. Rather than one fixed priority sound, we build a
# WEIGHTED POOL of the ambiences that actually apply to the current city (road /
# track traffic, rail, harbour, working windmills & industry, open water) and play
# one at random. The busier the city, the shorter the gap between sounds, so a
# developed map feels alive without a grating constant loop. (Original lincity-ng
# plays positional ambience near each building; we approximate with this pool.)
func _ambient(delta: float) -> void:
	_amb_timer -= delta
	if _amb_timer > 0.0 or speed_idx == 0:
		return
	# survey the city once
	var has_rail := false
	var has_road := false
	var has_track := false
	var has_port := false
	var road_load := 0.0
	var road_n := 0
	var ind_light := 0
	var ind_heavy := 0
	var windmills := 0
	for c in world.constructions:
		var con: Construction = c
		match con.id:
			"rail": has_rail = true
			"road":
				has_road = true
				road_n += 1
				road_load += _building_fill_ratio(con)
			"track": has_track = true
			"port":
				if con.active_ratio > 0.0: has_port = true
			"light_industry":
				if con.active_ratio > 0.2: ind_light += 1
			"heavy_industry":
				if con.active_ratio > 0.2: ind_heavy += 1
			"windmill", "wind_power":
				if con.active_ratio > 0.2: windmills += 1
	var cars := _max_cars()
	var busy := false  # set true when traffic/industry is heavy -> sounds more often

	# Build the weighted pool: each entry is [weight, "SoundFamilyBaseName"].
	var pool: Array = []
	if has_road and cars > 0:
		# Low vs high traffic by average road congestion (fill ratio) and car count.
		var congestion: float = (road_load / road_n) if road_n > 0 else 0.0
		if congestion > 0.45 or cars >= 22:
			pool.append([4, "TraficHigh"]); busy = true
		else:
			pool.append([3, "TraficLow"])
		pool.append([1, "TruckEngine"])   # occasional lone engine
	if has_track:
		pool.append([2, "DirtTrack"])
	if has_rail and cars > 0:
		pool.append([3, "RailTrain"])
	if has_port:
		pool.append([2, "Harbor"])
	if ind_light + ind_heavy > 0:
		pool.append([2 + mini(ind_light + ind_heavy, 4), "IndustryLight" if ind_light >= ind_heavy else "IndustryHigh"])
		busy = busy or (ind_light + ind_heavy) >= 3
	if windmills > 0:
		pool.append([1 + mini(windmills, 3), "WindMill"])
	# Open water / countryside bed — always a low-weight fallback so quiet maps
	# still get the occasional gull/lap of water rather than dead silence.
	pool.append([2, "Water"])

	# weighted random pick
	var total := 0
	for e in pool:
		total += e[0]
	var roll := randi() % total
	var chosen := "Water"
	for e in pool:
		roll -= e[0]
		if roll < 0:
			chosen = e[1]
			break
	audio.play_random_in_family(chosen)
	# Busy cities chatter more often; quiet ones stay sparse.
	_amb_timer = (8.0 if busy else 16.0) + float(randi() % 6)

# pop a "New Invention!" dialog the first time a building becomes tech-available
func _check_new_invention() -> void:
	if world.total_time % World.DAYS_PER_MONTH != 0:
		return
	for id in BuildingDefs.all_ids():
		if _unlocked.has(id):
			continue
		var d := BuildingDefs.get_def(id)
		if d.get("buildable", true) and world.tech_level >= d.get("tech", 0.0) \
				and d.get("tech", 0.0) > 0.0:
			_unlocked[id] = true
			# non-blocking notice in the message log (no modal pop-up)
			_on_message("New invention: %s now available!" % d["name"])

# True if the cursor is over one of the floating UI panels (so wheel/zoom and
# edge-scroll should not affect the map — let the panel handle scrolling).
func _mouse_over_ui() -> bool:
	var mp := get_global_mouse_position()
	for p in [_stats_panel, _dock_panel, _speed_panel, _msg_panel]:
		if p != null and p.visible and p.get_global_rect().has_point(mp):
			return true
	return false

func _edge_scroll(delta: float) -> void:
	if _mouse_over_ui():
		return
	var m := get_viewport().get_mouse_position()
	var vs := get_viewport_rect().size
	var dir := Vector2.ZERO
	var edge := 12.0
	if m.x < edge: dir.x -= 1
	elif m.x > vs.x - edge: dir.x += 1
	if m.y < edge: dir.y -= 1
	elif m.y > vs.y - edge: dir.y += 1
	if dir != Vector2.ZERO:
		camera.position += dir * 600.0 * delta / camera.zoom.x

func _handle_pan(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1
	camera.position += dir * 600.0 * delta / camera.zoom.x

func _unhandled_input(event: InputEvent) -> void:
	# Esc universally means "back out / No / close": it dismisses the topmost open
	# dialog or menu. Only when nothing is open does it open the game menu.
	if event.is_action_pressed("build_cancel"):
		if not _close_topmost_overlay():
			_toggle_menu()
		return
	# while any modal panel or dialog is open, swallow all other map input
	if _any_modal_open():
		return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if not _mouse_over_ui(): _zoom_at_cursor(1.1)
			MOUSE_BUTTON_WHEEL_DOWN:
				if not _mouse_over_ui(): _zoom_at_cursor(1.0 / 1.1)
			MOUSE_BUTTON_LEFT:
				_dragging = true
				_on_click(_mouse_tile())
			MOUSE_BUTTON_MIDDLE:
				_panning = true   # grab-and-drag the map
			MOUSE_BUTTON_RIGHT:
				var t := _mouse_tile()
				# right-click = query (option) or bulldoze (default)
				if Config.right_click_query:
					_select_at(t)
				elif world.bulldoze(t.x, t.y):
					audio.play_bulldoze()
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = false
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = false
	elif event is InputEventMouseMotion and _panning:
		# middle-drag pans the map (move opposite the cursor so the map follows it)
		camera.position -= (event as InputEventMouseMotion).relative / camera.zoom
	elif event is InputEventMouseMotion and _dragging:
		# drag to lay continuous transport (track/road/rail/power line)
		var d := BuildingDefs.get_def(current_tool)
		if current_tool != "" and not bulldoze_mode and not query_mode \
				and (d.get("is_transport", false) or d.get("is_power_line", false)):
			_try_build(_mouse_tile(), true)
	elif event.is_action_pressed("toggle_pause"):
		speed_idx = 0 if speed_idx != 0 else 2
	elif event is InputEventKey and event.pressed:
		# Alt+Enter (classic fullscreen toggle), in addition to F11
		if event.keycode == KEY_ENTER and event.alt_pressed:
			_toggle_fullscreen()
			return
		match event.keycode:
			KEY_I: _select_tool(""); bulldoze_mode = false; query_mode = false; evacuate_mode = false
			KEY_Q: query_mode = true; bulldoze_mode = false; evacuate_mode = false; current_tool = ""
			KEY_H: hide_buildings = not hide_buildings
			KEY_X: selected = null   # close the info panel
			KEY_N: _insp_page = (_insp_page + 1) % 3        # next info page
			KEY_M: _insp_page = (_insp_page + 2) % 3        # prev info page
			KEY_P: overlay = OV_POLLUTION if overlay != OV_POLLUTION else OV_NONE
			KEY_O: overlay = OV_POWER if overlay != OV_POWER else OV_NONE
			KEY_V: _cycle_overlay()   # cycle minimap overlays (continuous)
			KEY_C: overlay = OV_FIRE if (overlay < OV_FIRE or overlay > OV_SPORT) \
				else (OV_NONE if overlay == OV_SPORT else overlay + 1)
			KEY_EQUAL, KEY_KP_ADD: _zoom_at_cursor(1.15)
			KEY_MINUS, KEY_KP_SUBTRACT: _zoom_at_cursor(1.0 / 1.15)
			KEY_F5: _save()
			KEY_F9: _load()
			KEY_F1: help_browser.toggle()
			KEY_F11: _toggle_fullscreen()

func _zoom_at_cursor(factor: float) -> void:
	var before := get_global_mouse_position()
	camera.zoom = (camera.zoom * factor).clamp(Vector2(0.3, 0.3), Vector2(4, 4))
	var after := get_global_mouse_position()
	camera.position += before - after   # keep the point under the cursor fixed

func _on_click(t: Vector2i) -> void:
	if bulldoze_mode:
		_try_bulldoze(t)
		return
	if evacuate_mode:
		_evacuate(world.at(t.x, t.y))
		return
	if query_mode or current_tool == "":
		_select_at(t)
		return
	_try_build(t, false)

# select & inspect a building, playing its sound once (like the original)
func _select_at(t: Vector2i) -> void:
	selected = world.at(t.x, t.y)
	if selected != null:
		audio.play_building_sound(selected.id, _building_fill_ratio(selected))

# Fraction (0..1) of a building's storage that's currently filled — used to pick
# the matching ambient clip for level-keyed sounds (market / coal power). Returns
# -1 (unknown) for buildings with no storage so the sound falls back to random.
func _building_fill_ratio(c: Construction) -> float:
	if c == null or c.caps.is_empty():
		return -1.0
	var total := 0.0
	var used := 0.0
	for i in range(c.caps.size()):
		if c.caps[i] > 0.0:
			total += c.caps[i]
			used += c.inv[i]
	if total <= 0.0:
		return -1.0
	return used / total

func _evacuate(c: Construction) -> void:
	if c == null:
		return
	if c.is_residence() or c.is_shanty():
		world.people_pool += c.population
		c.population = 0
		_on_message("Evacuated residents from (%d,%d)." % [c.origin.x, c.origin.y])
	# recover stored commodities back to the pool (just clear them here)
	for cc in range(C.COUNT):
		c.inv[cc] = 0.0
	audio.play_bulldoze()

func _try_bulldoze(t: Vector2i) -> void:
	var c := world.at(t.x, t.y)
	if c == null:
		var i := world.idx(t.x, t.y) if world.in_bounds(t.x, t.y) else -1
		# dig out water (expensive), else clear a tree/ruin if present
		if i >= 0 and world.is_river[i] != 0:
			if world.total_money >= 10000:
				world.is_river[i] = 0
				world.total_money -= 10000
				audio.play_bulldoze()
			else:
				audio.play_error()
		elif world.tree_at(t.x, t.y):
			world.trees[world.idx(t.x, t.y)] = 0
			audio.play_bulldoze()
		return
	var bcost: int = c.def.get("bul_cost", 1)
	if bcost >= 100000:   # warn before razing something expensive
		Dialog.yes_no(_ui_layer, "Confirm demolition",
			"Demolishing %s costs %s. Proceed?" % [c.def["name"], _money(bcost)],
			func():
				if world.bulldoze(t.x, t.y): audio.play_bulldoze())
		return
	if world.bulldoze(t.x, t.y):
		audio.play_bulldoze()

const WATER_TOOL_COST := 500   # per tile to lay water

func _try_build(t: Vector2i, quiet: bool) -> void:
	if current_tool == "tree":
		if world.in_bounds(t.x, t.y) and world.at(t.x, t.y) == null \
				and world.is_river[world.idx(t.x, t.y)] == 0:
			world.trees[world.idx(t.x, t.y)] = 1
		return
	if current_tool == "water":
		var i := world.idx(t.x, t.y) if world.in_bounds(t.x, t.y) else -1
		if i >= 0 and world.at(t.x, t.y) == null and world.is_river[i] == 0 \
				and world.total_money >= WATER_TOOL_COST:
			world.is_river[i] = 1
			world.underground_water[i] = 1
			world.trees[i] = 0
			world.total_money -= WATER_TOOL_COST
		elif not quiet:
			audio.play_error()
		return
	if current_tool == "terrain":
		# paint terrain: toggle a bare tile between fertile (green) and dry (desert)
		var ti := world.idx(t.x, t.y) if world.in_bounds(t.x, t.y) else -1
		if ti >= 0 and world.at(t.x, t.y) == null and world.is_river[ti] == 0:
			world.underground_water[ti] = 0 if world.underground_water[ti] != 0 else 1
			world.trees[ti] = 0
		return
	# parkpond: hold Shift while placing a Park to lay a small pond instead
	if current_tool == "park" and Input.is_key_pressed(KEY_SHIFT):
		var pi := world.idx(t.x, t.y) if world.in_bounds(t.x, t.y) else -1
		if pi >= 0 and world.at(t.x, t.y) == null and world.is_river[pi] == 0 \
				and world.total_money >= WATER_TOOL_COST:
			world.is_river[pi] = 1
			world.underground_water[pi] = 1
			world.total_money -= WATER_TOOL_COST
		elif not quiet:
			audio.play_error()
		return
	var d := BuildingDefs.get_def(current_tool)
	var req: float = d.get("tech", 0.0)
	if world.tech_level < req:
		if not quiet:
			audio.play_error()
			_on_message("%s requires %.1f%% tech (you have %.1f%%)." % [
				d["name"], req, world.tech_level])
		return
	# a university needs enough schools feeding it students (lincity: schools/4 - unis >= 1)
	if current_tool == "university" and not _university_allowed():
		if not quiet:
			audio.play_error()
			_on_message(tr("Not enough students — build more schools first (1 university per 4 schools)."))
		return
	var cost := BuildingDefs.build_cost(current_tool, world.tech_level)
	if not world.can_place(current_tool, t.x, t.y) or world.total_money < cost:
		if not quiet:
			audio.play_error()
		return
	var c := world.place(current_tool, t.x, t.y)
	if c != null:
		selected = c
		if not quiet:
			audio.play_build()

# ---------------------------------------------------------------- iso math

func tile_center(tx: int, ty: int) -> Vector2:
	return Vector2((tx - ty) * HW, (tx + ty) * HH)

func _mouse_tile() -> Vector2i:
	var p := get_global_mouse_position()
	var fx := p.x / float(HW)
	var fy := p.y / float(HH)
	return Vector2i(int(floor((fx + fy) * 0.5)), int(floor((fy - fx) * 0.5)))

func _is_transport(x: int, y: int) -> bool:
	var c := world.at(x, y)
	return c != null and c.is_transport()

# Universities need a student supply: at most one per four schools (lincity rule).
func _university_allowed() -> bool:
	var schools := 0
	var unis := 0
	for c in world.constructions:
		if c.id == "school": schools += 1
		elif c.id == "university": unis += 1
	return schools / 4 - unis >= 1

func _transport_dirs(c: Construction) -> Array:
	var o := c.origin
	var dirs := []
	if _is_transport(o.x - 1, o.y): dirs.append("l")
	if _is_transport(o.x, o.y - 1): dirs.append("u")
	if _is_transport(o.x, o.y + 1): dirs.append("d")
	if _is_transport(o.x + 1, o.y): dirs.append("r")
	return dirs

# A bridge tile is a ramp where it meets dry land: returns the compass dir of an
# adjacent on-land transport tile (the side the slope climbs toward), or "" if the
# span sits over open water on every connected side (a flat mid-bridge tile).
func _bridge_ramp_dir(c: Construction) -> String:
	var o := c.origin
	for d in [["l", Vector2i(-1, 0)], ["r", Vector2i(1, 0)],
			["u", Vector2i(0, -1)], ["d", Vector2i(0, 1)]]:
		var n: Vector2i = o + d[1]
		if not world.in_bounds(n.x, n.y):
			continue
		if world.is_river[world.idx(n.x, n.y)] == 0 and _is_transport(n.x, n.y):
			return d[0]
	return ""

func _is_power_line(x: int, y: int) -> bool:
	var c := world.at(x, y)
	return c != null and c.is_power_line()

func _power_dirs(c: Construction) -> Array:
	var o := c.origin
	var dirs := []
	if _is_power_line(o.x - 1, o.y): dirs.append("l")
	if _is_power_line(o.x, o.y - 1): dirs.append("u")
	if _is_power_line(o.x, o.y + 1): dirs.append("d")
	if _is_power_line(o.x + 1, o.y): dirs.append("r")
	return dirs

# ---------------------------------------------------------------- drawing

func _draw() -> void:
	# visible tile window (cull to camera)
	var vis := get_viewport_rect().size / camera.zoom
	var topleft := camera.position - vis * 0.5
	var botright := camera.position + vis * 0.5
	# ground
	for ty in range(World.HEIGHT):
		for tx in range(World.WIDTH):
			var ctr := tile_center(tx, ty)
			if ctr.x < topleft.x - TILE_W or ctr.x > botright.x + TILE_W \
					or ctr.y < topleft.y - TILE_W or ctr.y > botright.y + TILE_W:
				continue
			_draw_ground(tx, ty, ctr)
	# buildings, sorted back-to-front by footprint front corner
	var sorted := world.constructions.duplicate()
	sorted.sort_custom(func(a, b):
		var ca: Construction = a
		var cb: Construction = b
		return (ca.origin.x + ca.origin.y + ca.size) < (cb.origin.x + cb.origin.y + cb.size))
	if not hide_buildings:
		for item in sorted:
			_draw_building(item)
	# vehicles on the roads
	if vehicles != null:
		for v in vehicles.render_list():
			var vd: Dictionary = v
			var vpos: Vector2 = vd["pos"]
			var vtex: Texture2D = vd["tex"]
			if vtex != null:
				draw_texture(vtex, vpos - vtex.get_size() * 0.5)
	# build / bulldoze preview
	_draw_preview()
	# selection outline
	if selected != null and selected in world.constructions:
		_draw_diamond_outline(selected.origin, selected.size, Color(1, 1, 0), 2.0)

func _draw_ground(tx: int, ty: int, ctr: Vector2) -> void:
	var kind := "desert"
	if world.is_river[world.idx(tx, ty)] != 0:
		kind = "water"
	elif world.underground_water[world.idx(tx, ty)] != 0:
		kind = "green"
	var frames: Array = TileSprites.frames_for(kind)
	if frames.is_empty():
		_draw_diamond(ctr, Color("8aa86a"))
	else:
		var fn: String = frames[0]
		var tex: Texture2D = TileSprites.texture_for(fn)
		if tex == null:
			_draw_diamond(ctr, Color("8aa86a"))
		else:
			var off: Vector2 = TileSprites.get_offset(fn)
			draw_texture(tex, ctr + Vector2(0, HH) - off)
	var i := world.idx(tx, ty)
	# trees (only where no building sits)
	if world.trees[i] != 0 and world.grid[i] == null:
		var tfr: Array = TileSprites.frames_for("tree")
		var ttex: Texture2D = TileSprites.texture_for(tfr[0]) if not tfr.is_empty() else null
		if ttex != null:
			var toff: Vector2 = TileSprites.get_offset(tfr[0])
			draw_texture(ttex, ctr + Vector2(0, HH) - toff)
		else:
			_draw_diamond(ctr, Color(0.2, 0.45, 0.2))
	# burnt ruin
	if world.burnt.has(i):
		_draw_diamond(ctr, Color(0.15, 0.1, 0.08, 0.8))
	# NOTE: map overlays (pollution/fire/flow/etc.) recolour the MINIMAP only, not
	# the main isometric map — matching the original lincity behaviour.

# (unused — retained in case the main-map heatmap is ever wanted again)
func _flow_diamond(ctr: Vector2, i: int, cc: int, base: Color) -> void:
	var tc: Construction = world.grid[i]
	if tc == null or not tc.is_transport():
		return
	var cap: float = float(tc.def.get("capacity", 0))
	if cap <= 0.0:
		return
	var r: float = clampf(tc.inv[cc] / cap, 0.0, 1.0)
	if r > 0.01:
		_draw_diamond(ctr, Color(base.r, base.g, base.b, clampf(0.2 + r * 0.6, 0.0, 0.8)))

func _draw_building(c: Construction) -> void:
	var front := c.origin + Vector2i(c.size - 1, c.size - 1)
	var anchor := tile_center(front.x, front.y) + Vector2(0, HH)
	var fn := _building_frame(c)
	var tex: Texture2D = TileSprites.texture_for(fn) if fn != "" else null
	if tex == null:
		# fallback: coloured diamond over the footprint
		var col: Color = c.def.get("color", Color.GRAY)
		if c.active_ratio <= 0.01 and not c.is_residence() and not c.is_transport():
			col = col.darkened(0.4)
		_draw_footprint(c.origin, c.size, col)
	else:
		var off: Vector2 = TileSprites.get_offset(fn)
		var mod := Color.WHITE
		if c.burning:
			mod = Color(1.0, 0.5, 0.3)
		draw_texture(tex, anchor - off, mod)
	# power-line overlay marker
	if overlay == OV_POWER and c.is_power_line():
		_draw_footprint(c.origin, c.size, Color(1.0, 0.85, 0.1, 0.5))
	# per-residence overlays (starvation / unemployment)
	if c.is_residence() and c.population > 0:
		if overlay == OV_STARVE and c.inv[C.FOOD] < c.population:
			_draw_footprint(c.origin, c.size, Color(0.9, 0.1, 0.1, 0.45))
		elif overlay == OV_UNEMP and c.desirability < 0:
			_draw_footprint(c.origin, c.size, Color(0.95, 0.9, 0.2, 0.4))
	if c.burning:
		var ctr := tile_center(c.origin.x, c.origin.y)
		draw_circle(ctr, 6.0, Color(1, 0.4, 0))

# True if the tile or any 4-neighbour is river/water (used to pick the waterside
# park sprite variant).
func _touches_water(t: Vector2i) -> bool:
	for d: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var x: int = t.x + d.x
		var y: int = t.y + d.y
		if world.in_bounds(x, y) and world.is_river[world.idx(x, y)] != 0:
			return true
	return false

func _building_frame(c: Construction) -> String:
	if c.is_power_line():
		return TileSprites.power_line_frame(_power_dirs(c), c.inv[C.HIVOLT] > 0.0)
	if c.is_transport():
		if world.is_river[world.idx(c.origin.x, c.origin.y)] != 0:
			return TileSprites.bridge_frame(c.id, _transport_dirs(c), _bridge_ramp_dir(c))
		return TileSprites.transport_frame(c.id, _transport_dirs(c))
	if c.id == "substation":
		# Three power states: R (no grid power) / RG (partial) / G (fully powered).
		# The generic frame logic only ever reached R or G, leaving the RG frame
		# dead; pick by actual power flow so the partial state shows.
		var sf: Array = TileSprites.frames_for("substation")
		if sf.size() >= 3:
			var si := 0
			if c.active_ratio > 0.5:
				si = 2
			elif c.active_ratio > 0.02 or c.inv[C.HIVOLT] > 0.0:
				si = 1
			return sf[si]
	if c.id == "park":
		# Two variants: dry "plane" and waterside "lake". Parks have no activity, so
		# the generic logic always picked frame 0 (plane) and the lake frame was
		# never shown. Use the lake variant when the park borders water.
		var pf: Array = TileSprites.frames_for("park")
		if pf.size() >= 2:
			return pf[1] if _touches_water(c.origin) else pf[0]
	if c.id == "commune":
		# Forest growth stages advance with age (active ticks), maturing over ~1 year
		# and then holding at the final stage — not a fast loop.
		var cf: Array = TileSprites.frames_for("commune")
		if not cf.is_empty():
			var stage := clampi(c.active_age * cf.size() / COMMUNE_GROW_TICKS, 0, cf.size() - 1)
			return cf[stage]
	var frames: Array = TileSprites.frames_for(c.id)
	if frames.is_empty():
		return ""
	var n := frames.size()
	var idx := 0
	if not c.complete:
		idx = clampi(int(c.build_progress * n), 0, n - 1)
	elif n > 1:
		var fps: float = TileSprites.anim_fps_for(c.id)
		if fps > 0.0 and c.active_ratio > 0.0:
			# Offset each building's phase by its position so identical buildings
			# don't all animate in perfect lockstep (looks mechanical).
			var phase := c.origin.x * 3 + c.origin.y * 5
			idx = (int(_anim_time * fps) + phase) % n
		elif TileSprites.is_level_framed(c.id):
			# stock-level frame set: pick empty→low→med→full by actual fill, so
			# half-stocked markets/mines/farms show their middle frames.
			var fill := _building_fill_ratio(c)
			if fill < 0.0:
				fill = c.active_ratio
			idx = clampi(int(clampf(fill, 0.0, 0.999) * n), 0, n - 1)
		else:
			idx = (n - 1) if (c.active_ratio > 0.0 or c.is_residence()) else 0
	var fn: String = frames[idx]
	return fn

func _draw_preview() -> void:
	var t := hover_tile
	if not world.in_bounds(t.x, t.y):
		return
	if bulldoze_mode:
		_draw_footprint(t, 1, Color(1, 0, 0, 0.4))
	elif current_tool != "":
		var pd := BuildingDefs.get_def(current_tool)
		var s: int = pd.get("size", 1)
		var ok := world.can_place(current_tool, t.x, t.y)
		# show the service coverage disc for ranged buildings (fire/health/market/sport)
		var rng: float = float(pd.get("range", 0))
		if rng > 0.0:
			_draw_coverage(t, s, rng, Color(0.4, 0.8, 1.0, 0.10))
		_draw_footprint(t, s, Color(0, 1, 0, 0.3) if ok else Color(1, 0, 0, 0.3))

# Faint diamonds over every tile a building at `origin` (size `s`) would cover,
# matching World.stamp_cover's disc test, so placement shows the service radius.
func _draw_coverage(origin: Vector2i, s: int, rng: float, col: Color) -> void:
	var ctr := Vector2(origin) + Vector2(s, s) * 0.5
	var cxi := int(ctr.x)
	var cyi := int(ctr.y)
	var r := int(ceil(rng))
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if Vector2(dx, dy).length() > rng:
				continue
			var px := cxi + dx
			var py := cyi + dy
			if world.in_bounds(px, py):
				_draw_diamond(tile_center(px, py), col)

# diamond helpers (point = tile CENTER)
func _diamond_pts(ctr: Vector2) -> PackedVector2Array:
	return PackedVector2Array([
		ctr + Vector2(0, -HH), ctr + Vector2(HW, 0),
		ctr + Vector2(0, HH), ctr + Vector2(-HW, 0)])

func _draw_diamond(ctr: Vector2, col: Color) -> void:
	draw_colored_polygon(_diamond_pts(ctr), col)

func _draw_footprint(origin: Vector2i, size: int, col: Color) -> void:
	# union of the size×size tile diamonds (drawn per-tile; cheap enough)
	for dy in range(size):
		for dx in range(size):
			_draw_diamond(tile_center(origin.x + dx, origin.y + dy), col)

func _draw_diamond_outline(origin: Vector2i, size: int, col: Color, w: float) -> void:
	# outline of the whole footprint rhombus
	var n := tile_center(origin.x, origin.y) + Vector2(0, -HH)
	var e := tile_center(origin.x + size - 1, origin.y) + Vector2(HW, 0)
	var s := tile_center(origin.x + size - 1, origin.y + size - 1) + Vector2(0, HH)
	var ww := tile_center(origin.x, origin.y + size - 1) + Vector2(-HW, 0)
	draw_polyline(PackedVector2Array([n, e, s, ww, n]), col, w)

# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui_layer = layer
	# anchored panels reflow automatically on resize; close the transient flyout so
	# it can't linger at a stale position when the resolution or window mode changes.
	get_viewport().size_changed.connect(_on_viewport_resized)

	_build_icon_dock(layer)
	_build_speed_panel(layer)
	_build_stats_panel(layer)
	_build_status_bar(layer)

	help_browser = HelpBrowser.new()
	help_browser.visible = false
	layer.add_child(help_browser)

	options_menu = OptionsMenu.new()
	options_menu.audio = audio
	options_menu.visible = false
	layer.add_child(options_menu)

	# (Help/Menu live in the bottom-left speed panel, matching the original layout.)
	_build_game_menu(layer)

	launch_btn = Button.new()
	launch_btn.text = tr("LAUNCH ROCKET")
	launch_btn.visible = false
	launch_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	launch_btn.offset_top = -150
	launch_btn.pressed.connect(func():
		if sim.can_launch(selected):
			sim.launch_rocket(selected)
			audio.play_rocket_launch())
	layer.add_child(launch_btn)

	# selected-building info: top-left, just right of the dock, on a dark panel
	inspector_panel = PanelContainer.new()
	inspector_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	inspector_panel.offset_left = 4 + DOCK_W + 10
	inspector_panel.offset_top = 6
	inspector_panel.visible = false
	inspector_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	inspector_panel.gui_input.connect(_on_inspector_drag)   # drag to move
	inspector_panel.tooltip_text = tr("Drag to move")
	var insp_bg := StyleBoxFlat.new()
	insp_bg.bg_color = Color(0.02, 0.03, 0.05, 0.62)   # semi-transparent darkness
	insp_bg.set_content_margin_all(6)
	insp_bg.set_corner_radius_all(3)
	inspector_panel.add_theme_stylebox_override("panel", insp_bg)
	layer.add_child(inspector_panel)
	var insp_vb := VBoxContainer.new()
	insp_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inspector_panel.add_child(insp_vb)
	var insp_bar := HBoxContainer.new()
	insp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	insp_vb.add_child(insp_bar)
	var insp_grip := Label.new()    # drag handle
	insp_grip.text = "⠿ info"
	insp_grip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	insp_grip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	insp_grip.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	insp_bar.add_child(insp_grip)
	var insp_page := Button.new()
	insp_page.text = "›"
	insp_page.tooltip_text = tr("Next info page (Inventory / Production / Ground)")
	insp_page.pressed.connect(func(): _insp_page = (_insp_page + 1) % 3)
	insp_bar.add_child(insp_page)
	# trade settings (ports only) — shown/hidden in _update_hud
	_insp_trade_btn = Button.new()
	_insp_trade_btn.text = tr("Trade")
	_insp_trade_btn.visible = false
	_insp_trade_btn.pressed.connect(_open_trade_panel)
	insp_bar.add_child(_insp_trade_btn)
	var insp_close := Button.new()
	insp_close.text = "×"
	insp_close.tooltip_text = tr("Close") + " (X)"
	insp_close.pressed.connect(func(): selected = null)
	insp_bar.add_child(insp_close)
	inspector = Label.new()
	inspector.mouse_filter = Control.MOUSE_FILTER_IGNORE   # let drags fall through
	_readable(inspector)
	insp_vb.add_child(inspector)

	# event messages: a movable, scrollable box (bottom-left), hidden until the
	# first message arrives. Drag the ⠿ handle to move it; scroll-wheel over it.
	_msg_panel = PanelContainer.new()
	_msg_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_msg_panel.offset_left = 4 + DOCK_W + 10
	_msg_panel.offset_right = 4 + DOCK_W + 10 + 290
	_msg_panel.offset_top = -250
	_msg_panel.offset_bottom = -72
	_msg_panel.add_theme_stylebox_override("panel", _ui_bg())
	_msg_panel.visible = false
	layer.add_child(_msg_panel)
	var mv := VBoxContainer.new()
	_msg_panel.add_child(mv)
	# top bar: ⠿ move handle (centred)
	var mgrip := Label.new()
	mgrip.text = "⠿"
	mgrip.tooltip_text = tr("Drag to move")
	mgrip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mgrip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mgrip.mouse_filter = Control.MOUSE_FILTER_STOP
	mgrip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	mgrip.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	mgrip.gui_input.connect(_on_msg_move)
	mv.add_child(mgrip)
	_msg_scroll = ScrollContainer.new()
	_msg_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_msg_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mv.add_child(_msg_scroll)
	msglog = Label.new()
	msglog.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msglog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	msglog.custom_minimum_size = Vector2(270, 0)
	_readable(msglog)
	_msg_scroll.add_child(msglog)
	# bottom bar: ⤡ resize handle in the bottom-right corner
	var mbot := HBoxContainer.new()
	mbot.alignment = BoxContainer.ALIGNMENT_END
	mv.add_child(mbot)
	var mresize := Label.new()
	mresize.text = "⤡"
	mresize.tooltip_text = tr("Drag to resize")
	mresize.mouse_filter = Control.MOUSE_FILTER_STOP
	mresize.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	mresize.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	mresize.gui_input.connect(_on_msg_resize)
	mbot.add_child(mresize)

# give an on-map Label a dark outline so it reads over the terrain
# format money with space digit-grouping, e.g. -32966733 -> "-$32 966 733"
func _money(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = " " + out
	return ("-$" if n < 0 else "$") + out

func _readable(lbl: Label) -> void:
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	# drop shadow so on-map text stands out over any terrain
	lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)
	lbl.add_theme_constant_override("shadow_outline_size", 1)

const DOCK_ICON := 40        # icon button size
const DOCK_ROW := 46         # vertical step per dock button (icon + separation)
const DOCK_W := 56           # dock panel width

# Left build dock, mirroring the original lincity button panel: one tools button
# plus 7 build groups, each opening a flyout. [icon-building-id, label, [member ids]].
const BUILD_GROUPS := [
	["residence_ll", "Housing",
		["residence_ll", "residence_ml", "residence_hl", "residence_lh", "residence_mh", "residence_hh"]],
	["farm", "Food",
		["market", "water_well", "farm", "park"]],
	["school", "Services",
		["monument", "school", "university", "fire_station", "health", "cricket"]],
	["road", "Transport",
		["track", "road", "rail", "port", "rocket"]],
	["windmill", "Power",
		["power_line", "coal_power", "solar_power", "substation", "windmill", "wind_power"]],
	["ore_mine", "Raw & Waste",
		["commune", "coal_mine", "ore_mine", "tip", "recycle"]],
	["light_industry", "Industry",
		["pottery", "blacksmith", "mill", "light_industry", "heavy_industry"]],
]
# Tools flyout entries: [tool-mode, icon-spec, tooltip]. icon-spec "tool:x" uses a
# tool icon, "build:x" a building icon, "bp:path" a buttonpanel-relative image.
# Order/icons match the original's Pointer menu (Query, Bulldoze, Water, Evacuate),
# with our two extra tools (Plant trees, Terrain) appended.
const TOOL_ENTRIES := [
	["query", "tool:inspect", "Inspect / Query (I)"],
	["bulldoze", "tool:bulldoze", "Bulldoze"],
	["water", "bp:parks/water.png", "Water: lay water (bulldoze to dig out)"],
	["evacuate", "bp:base/broom.png", "Evacuate (clear residents/goods)"],
	["tree", "build:park", "Plant trees"],
	["terrain", "build:farm", "Terrain: toggle fertile (green) / dry (desert)"],
]

# --- left build dock: a clean vertical strip of category icons; clicking one
#     pops out a single horizontal row (a straight line) of that category. ---
func _build_icon_dock(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	_dock_panel = panel
	# top-left, auto-sized to just the buttons (not full height), and movable.
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 4
	panel.offset_top = 4
	panel.offset_right = 4
	panel.offset_bottom = 4
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_END
	panel.add_theme_stylebox_override("panel", _ui_bg())
	layer.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)

	# drag handle to move the whole dock
	var grip := Label.new()
	grip.text = "⠿"
	grip.tooltip_text = tr("Drag to move")
	grip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	grip.gui_input.connect(_on_dock_move)
	col.add_child(grip)

	# row 0: the tools button (flyout: pointer/bulldoze/trees/water/terrain/evacuate)
	_dock_button(col, UiIcons.tool_icon("inspect"), "Tools", func(): _show_tools(0))
	# rows 1..7: the seven build groups, each opening a flyout of its buildings
	var row := 1
	for g in BUILD_GROUPS:
		var members: Array = g[2]
		var label: String = g[1]
		var crow: int = row
		_dock_button(col, UiIcons.build_icon(g[0]), label,
			func(): _show_group(members, label, crow))
		row += 1

	# the flyout: a single horizontal row of building icons, to the right of the dock
	flyout = PanelContainer.new()
	flyout.visible = false
	flyout.add_theme_stylebox_override("panel", _ui_bg())
	layer.add_child(flyout)
	flyout_box = HBoxContainer.new()
	flyout.add_child(flyout_box)

func _dock_button(parent: Node, tex: Texture2D, tip: String, cb: Callable, locked: bool = false, help_topic: String = "") -> void:
	if tex != null:
		var b := TextureButton.new()
		b.custom_minimum_size = Vector2(DOCK_ICON, DOCK_ICON)
		b.tooltip_text = tr(tip) + ("\n" + tr("(right-click for help)") if help_topic != "" else "")
		b.texture_normal = tex
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.disabled = locked
		b.modulate = Color(0.45, 0.45, 0.5) if locked else Color.WHITE
		if not locked:
			b.pressed.connect(func(): audio.play_click(); cb.call())
		if help_topic != "":
			b.gui_input.connect(func(e: InputEvent):
				if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
					help_browser.open(help_topic))
		parent.add_child(b)
	else:
		var tb := Button.new()
		tb.text = tip.substr(0, 4)
		tb.tooltip_text = tr(tip)
		tb.custom_minimum_size = Vector2(DOCK_ICON, DOCK_ICON)
		tb.disabled = locked
		if not locked:
			tb.pressed.connect(func(): audio.play_click(); cb.call())
		parent.add_child(tb)

func _select_tool(id: String) -> void:
	current_tool = id
	query_mode = false
	bulldoze_mode = false
	evacuate_mode = false
	if flyout != null:
		flyout.visible = false
		flyout_cat = ""

## Populate the flyout with one build group's buildings (explicit id list).
func _show_group(ids: Array, key: String, dock_row: int) -> void:
	if flyout.visible and flyout_cat == key:
		flyout.visible = false
		flyout_cat = ""
		return
	flyout_cat = key
	for child in flyout_box.get_children():
		child.queue_free()
	for id in ids:
		var d := BuildingDefs.get_def(id)
		if d.is_empty() or not d.get("buildable", true):
			continue
		var bid: String = id
		var req: float = d.get("tech", 0.0)
		var locked := world.tech_level < req
		var tip := "%s\n%s, Tech %.1f%%%s" % [tr(d["name"]), _money(d["cost"]), req,
			("\n" + tr("[LOCKED — needs %.1f%% tech]") % req) if locked else ""]
		_dock_button(flyout_box, UiIcons.build_icon(bid), tip,
			func(): _select_tool(bid); bulldoze_mode = false, locked, HELP_TOPIC.get(bid, ""))
	_open_flyout(dock_row)

## Populate the flyout with the tool modes (pointer/bulldoze/trees/water/etc.).
func _show_tools(dock_row: int) -> void:
	if flyout.visible and flyout_cat == "__tools__":
		flyout.visible = false
		flyout_cat = ""
		return
	flyout_cat = "__tools__"
	for child in flyout_box.get_children():
		child.queue_free()
	for e in TOOL_ENTRIES:
		var mode: String = e[0]
		var spec: String = e[1]
		var tex: Texture2D
		if spec.begins_with("tool:"):
			tex = UiIcons.tool_icon(spec.substr(5))
		elif spec.begins_with("bp:"):
			tex = UiIcons._load(UiIcons.BP + spec.substr(3))
		else:
			tex = UiIcons.build_icon(spec.substr(6))
		_dock_button(flyout_box, tex, e[2], func(): _select_tool_mode(mode))
	_open_flyout(dock_row)

const DOCK_HEADER := 28   # grip + margin above the first dock button

func _open_flyout(dock_row: int) -> void:
	flyout.set_anchors_preset(Control.PRESET_TOP_LEFT)
	flyout.visible = true
	# Decide which side to pop out on: if the dock sits on the right half of the
	# screen, the icons would run off the edge — so pop them out to the LEFT of
	# the dock instead. Otherwise pop out to the right as usual.
	var vp_w := get_viewport_rect().size.x
	var fw := flyout.get_combined_minimum_size().x
	var dock_right := _dock_panel.offset_left + DOCK_W
	if dock_right + 6 + fw > vp_w or _dock_panel.offset_left > vp_w * 0.5:
		flyout.offset_left = maxf(0.0, _dock_panel.offset_left - 6 - fw)
	else:
		flyout.offset_left = dock_right + 6
	# position beside the dock at the clicked row — tracks the dock if it's moved
	flyout.offset_top = _dock_panel.offset_top + DOCK_HEADER + dock_row * DOCK_ROW

const EDGE_SNAP := 32.0   # release within this many px of an edge -> snap flush

## When a moved panel is dropped near a screen edge, snap it flush to that edge
## (the bottom snap clears the status bar) so the layout stays tidy.
func _snap_panel(panel: Control) -> void:
	if panel == null:
		return
	var vp := get_viewport_rect().size
	var pos := panel.global_position
	var sz := panel.size
	var tx := pos.x
	var ty := pos.y
	if pos.x <= EDGE_SNAP:
		tx = 4.0
	elif vp.x - (pos.x + sz.x) <= EDGE_SNAP:
		tx = vp.x - sz.x - 4.0
	if pos.y <= EDGE_SNAP:
		ty = 4.0
	elif vp.y - (pos.y + sz.y) <= EDGE_SNAP:
		ty = vp.y - sz.y - 34.0   # clear the 30px status bar
	var dx := tx - pos.x
	var dy := ty - pos.y
	if dx == 0.0 and dy == 0.0:
		return
	panel.offset_left += dx; panel.offset_right += dx
	panel.offset_top += dy; panel.offset_bottom += dy

## Start/stop moving the speed bar; motion is applied in _process.
func _on_speed_move(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_speed_moving = true
		_drag_last = get_global_mouse_position()

## Start/stop moving the build dock; motion is applied in _process (see above).
func _on_dock_move(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_dock_moving = true
		_drag_last = get_global_mouse_position()
		if flyout.visible:
			flyout.visible = false   # close so it doesn't sit at a stale spot

## Activate a special tool mode from the tools flyout.
func _select_tool_mode(mode: String) -> void:
	match mode:
		"query":
			_select_tool(""); bulldoze_mode = false; query_mode = true; evacuate_mode = false
		"bulldoze":
			_select_tool(""); bulldoze_mode = true; query_mode = false; evacuate_mode = false
		"evacuate":
			_select_tool(""); bulldoze_mode = false; query_mode = false; evacuate_mode = true
		_:
			_select_tool(mode)   # "tree" / "water" / "terrain"

# --- bottom-left speed panel (real icons) ---
func _build_speed_panel(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	_speed_panel = panel
	# auto-size from the bottom-left corner, lifted clear of the 30px status bar
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 4
	panel.offset_right = 4
	panel.offset_top = -34
	panel.offset_bottom = -34
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.add_theme_stylebox_override("panel", _ui_bg())
	layer.add_child(panel)
	var box := HBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)
	var defs := [["pause", 0], ["normal", 1], ["fast", 2], ["faster", 3]]
	for entry in defs:
		var nm: String = entry[0]
		var si: int = entry[1]
		var tex := UiIcons.speed_icon(nm)
		var b := TextureButton.new()
		b.texture_normal = tex
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(34, 34)
		b.tooltip_text = tr(SPEED_NAMES[si])
		b.pressed.connect(func(): speed_idx = si; audio.play_click())
		box.add_child(b)

	# drag handle (replaces the divider) — move the whole speed bar
	var sp_grip := Label.new()
	sp_grip.text = "⠿"
	sp_grip.tooltip_text = tr("Drag to move")
	sp_grip.custom_minimum_size = Vector2(20, 34)
	sp_grip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sp_grip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sp_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	sp_grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	sp_grip.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	sp_grip.gui_input.connect(_on_speed_move)
	box.add_child(sp_grip)

	# Menu button next to the speed controls (Help lives on the minimap toolbar).
	var menu_tex := UiIcons._load(UiIcons.BP + "menu/game_menu.png")
	var menu_b := TextureButton.new()
	if menu_tex != null:
		menu_b.texture_normal = menu_tex
		menu_b.ignore_texture_size = true
		menu_b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		menu_b.custom_minimum_size = Vector2(34, 34)
		menu_b.tooltip_text = tr("Menu") + " (Esc)"
		menu_b.pressed.connect(func(): audio.play_click(); _toggle_menu())
		box.add_child(menu_b)
	else:
		var menu_txt := Button.new()
		menu_txt.text = tr("Menu")
		menu_txt.tooltip_text = tr("Menu") + " (Esc)"
		menu_txt.pressed.connect(func(): audio.play_click(); _toggle_menu())
		box.add_child(menu_txt)

# --- right Map / Stats panel ---
func _build_stats_panel(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	_stats_panel = panel
	# lower-right corner, sitting just above the bottom status bar
	panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	panel.offset_left = -262
	panel.offset_right = -4
	# tall enough to fit control row + tabs + minimap + the overlay-button row,
	# and lifted clear of the 30px status bar so the buttons aren't covered.
	panel.offset_top = -376
	panel.offset_bottom = -40
	panel.add_theme_stylebox_override("panel", _ui_bg())
	layer.add_child(panel)

	# resize grip at the panel's top-left corner (drag to enlarge the panel/minimap)
	_stats_grip = Label.new()
	_stats_grip.text = "⠿"
	_stats_grip.tooltip_text = tr("Drag to resize")
	_stats_grip.mouse_filter = Control.MOUSE_FILTER_STOP
	_stats_grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	_stats_grip.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
	var grip_bg := StyleBoxFlat.new()
	grip_bg.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	grip_bg.set_content_margin_all(2)
	_stats_grip.add_theme_stylebox_override("normal", grip_bg)
	_stats_grip.gui_input.connect(_on_stats_resize)
	layer.add_child(_stats_grip)

	var vb := VBoxContainer.new()
	panel.add_child(vb)

	# top row: a wide drag bar (move) DEAD-CENTRED + Opt/? on the right. A left
	# spacer the same width as the two right buttons keeps the ⠿⠿ dots centred in
	# the panel even when it's resized.
	var top_row := HBoxContainer.new()
	vb.add_child(top_row)
	const MM_BTN_W := 34
	var left_pad := Control.new()
	left_pad.custom_minimum_size = Vector2(MM_BTN_W * 2, 0)
	top_row.add_child(left_pad)
	var move_bar := Label.new()
	move_bar.text = "⠿⠿"
	move_bar.tooltip_text = tr("Drag to move")
	move_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	move_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	move_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	move_bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
	move_bar.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	move_bar.gui_input.connect(_on_stats_move)
	top_row.add_child(move_bar)
	var mm_opts := Button.new()
	mm_opts.text = "Opt"
	mm_opts.tooltip_text = tr("Options")
	mm_opts.custom_minimum_size = Vector2(MM_BTN_W, 0)
	mm_opts.add_theme_font_size_override("font_size", 12)
	mm_opts.pressed.connect(func(): audio.play_click(); options_menu.open())
	top_row.add_child(mm_opts)
	var mm_help := Button.new()
	mm_help.text = "?"
	mm_help.tooltip_text = tr("Help") + " (F1)"
	mm_help.custom_minimum_size = Vector2(MM_BTN_W, 0)
	mm_help.add_theme_font_size_override("font_size", 12)
	mm_help.pressed.connect(func(): audio.play_click(); help_browser.toggle())
	top_row.add_child(mm_help)

	# control buttons — named, evenly split across the row (help lives on the bar)
	var ctl := HBoxContainer.new()
	ctl.add_theme_constant_override("separation", 3)
	vb.add_child(ctl)
	_panel_button(ctl, tr("Hide"), tr("Hide tall buildings") + " (H)",
		func(): hide_buildings = not hide_buildings)
	_panel_button(ctl, tr("Stats"), tr("Statistics"), func(): _show_stats_dialog())
	_panel_button(ctl, tr("Overlay"), tr("Cycle minimap overlays") + " (V)", _cycle_overlay)
	_panel_button(ctl, tr("Height"), tr("Terrain height"),
		func(): _set_overlay(OV_NONE if overlay == OV_HEIGHT else OV_HEIGHT))

	# equal-width tab buttons (we hide the TabContainer's variable-width native tabs)
	var tabrow := HBoxContainer.new()
	tabrow.add_theme_constant_override("separation", 2)
	vb.add_child(tabrow)

	var tabs := TabContainer.new()
	_tabs = tabs
	tabs.tabs_visible = false
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(tabs)

	var tab_group := ButtonGroup.new()
	for ti in range(4):
		var tname: String = ["Map", "Stats", "$", "Eco"][ti]
		var tbtn := Button.new()
		tbtn.text = tr(tname)
		tbtn.toggle_mode = true
		tbtn.button_group = tab_group
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.clip_text = true
		tbtn.add_theme_font_size_override("font_size", 13)
		var idx := ti
		tbtn.pressed.connect(func(): _tabs.current_tab = idx)
		if ti == 0:
			tbtn.button_pressed = true
		tabrow.add_child(tbtn)

	# Map tab = the minimap
	minimap = Minimap.new()
	minimap.name = "Map"
	minimap.world = world
	minimap.get_view = _view_rect
	minimap.jump_to.connect(func(t: Vector2i): camera.position = tile_center(t.x, t.y))
	tabs.add_child(minimap)

	# caption naming the active overlay, over the top of the minimap (white + shadow)
	_overlay_label = Label.new()
	_overlay_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_overlay_label.offset_top = 2
	_overlay_label.offset_bottom = 24
	_overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay_label.add_theme_font_size_override("font_size", 15)
	_overlay_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_readable(_overlay_label)
	_overlay_label.visible = false
	minimap.add_child(_overlay_label)

	# Stats tab = city-wide population / resource readouts (scrolls if tall)
	var stats := VBoxContainer.new()
	stats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var stats_scroll := ScrollContainer.new()
	stats_scroll.name = "Stats"
	stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stats_scroll.add_child(stats)
	tabs.add_child(stats_scroll)
	for key in STAT_KEYS:
		var row := HBoxContainer.new()
		var name_lbl := Label.new()
		name_lbl.text = tr(key)
		name_lbl.custom_minimum_size = Vector2(110, 0)
		name_lbl.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
		row.add_child(name_lbl)
		var val := Label.new()
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		val.add_theme_color_override("font_color", Color.WHITE)
		row.add_child(val)
		stat_rows[key] = val
		# slim fill-bar (proportional to this metric's running peak), like the original PBar
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.custom_minimum_size = Vector2(58, 10)
		var bbg := StyleBoxFlat.new()
		bbg.bg_color = Color(0.0, 0.0, 0.0, 0.5)
		bbg.set_corner_radius_all(2)
		var bfill := StyleBoxFlat.new()
		bfill.bg_color = Color(0.3, 0.7, 0.85)
		bfill.set_corner_radius_all(2)
		bar.add_theme_stylebox_override("background", bbg)
		bar.add_theme_stylebox_override("fill", bfill)
		row.add_child(bar)
		stat_bars[key] = bar
		stats.add_child(row)

	# $ tab = income & expenses (this year), like the original GlobalMPS finance page
	var finance := VBoxContainer.new()
	finance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fin_scroll := ScrollContainer.new()
	fin_scroll.name = "$"
	fin_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	fin_scroll.add_child(finance)
	tabs.add_child(fin_scroll)
	var fin_title := Label.new()
	fin_title.text = tr("Income & Expenses") + " (" + tr("year") + ")"
	fin_title.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	finance.add_child(fin_title)
	for fk in FINANCE_KEYS:
		var frow := HBoxContainer.new()
		var fname := Label.new()
		fname.text = tr(fk[1])
		fname.custom_minimum_size = Vector2(150, 0)
		fname.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
		frow.add_child(fname)
		var fval := Label.new()
		fval.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		fval.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fval.add_theme_color_override("font_color", Color.WHITE)
		frow.add_child(fval)
		finance_rows[fk[0]] = fval
		finance.add_child(frow)
	finance.add_child(HSeparator.new())
	# net balance this year + current treasury
	for sk in [["_balance", "Balance (year)"], ["_treasury", "Treasury"]]:
		var srow := HBoxContainer.new()
		var sname := Label.new()
		sname.text = tr(sk[1])
		sname.custom_minimum_size = Vector2(150, 0)
		sname.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
		srow.add_child(sname)
		var sval := Label.new()
		sval.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		sval.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_child(sval)
		finance_rows[sk[0]] = sval
		finance.add_child(srow)

	# Eco tab = economy graph + sustainability (scrolls if tall)
	eco_graph = EcoGraph.new()
	eco_graph.world = world
	eco_graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var eco_scroll := ScrollContainer.new()
	eco_scroll.name = "Eco"
	eco_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	eco_scroll.add_child(eco_graph)
	tabs.add_child(eco_scroll)

	# persistent overlay-toggle bar UNDER the tabs/minimap (darker strip)
	var ov_panel := PanelContainer.new()
	ov_panel.add_theme_stylebox_override("panel", _ui_bg_dark())
	vb.add_child(ov_panel)
	var ov_row := HBoxContainer.new()
	ov_row.alignment = BoxContainer.ALIGNMENT_CENTER
	ov_panel.add_child(ov_row)
	var ov_defs := [
		["resident", OV_NONE], ["pollution", OV_POLLUTION], ["electrics", OV_POWER],
		["fire", OV_FIRE], ["health", OV_HEALTH], ["food", OV_FOOD],
		["sport", OV_SPORT], ["coal", OV_COAL], ["road", OV_ORE], ["ub40", OV_NONE]]
	for od in ov_defs:
		var icon: String = od[0]
		var mode: int = od[1]
		var tex: Texture2D = UiIcons._load(UiIcons.MAPVIEW + "roundbuttons/round_" + icon + ".png")
		var b := TextureButton.new()
		b.texture_normal = tex
		b.ignore_texture_size = true
		b.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		b.custom_minimum_size = Vector2(24, 24)
		b.tooltip_text = tr(OVERLAY_NAMES[mode])
		b.pressed.connect(func(): audio.play_click(); _set_overlay(mode))
		ov_row.add_child(b)

# --- bottom status bar: date (left) · message · money (right), readable ---
func _build_status_bar(layer: CanvasLayer) -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	panel.offset_top = -30
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.05, 0.06, 0.09, 0.96)
	bar_bg.set_content_margin_all(5)
	panel.add_theme_stylebox_override("panel", bar_bg)
	layer.add_child(panel)
	var hb := HBoxContainer.new()
	panel.add_child(hb)
	status_bar = Label.new()
	status_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_bar.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	status_bar.add_theme_font_size_override("font_size", 15)
	hb.add_child(status_bar)
	money_label = Label.new()
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	money_label.add_theme_color_override("font_color", Color(0.7, 1.0, 0.7))
	money_label.add_theme_font_size_override("font_size", 15)
	hb.add_child(money_label)


func _ui_bg() -> StyleBox:
	# solid dark panel, matching the status bar (readable)
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0.07, 0.08, 0.11, 0.95)
	flat.set_content_margin_all(5)
	flat.set_corner_radius_all(3)
	return flat

func _ui_bg_dark() -> StyleBox:
	# even darker, for the overlay button strip under the minimap
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0.02, 0.03, 0.05, 0.98)
	flat.set_content_margin_all(4)
	return flat

# drag the top-left grip to resize the Map/Stats panel (anchored bottom-right)
func _on_stats_resize(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_stats_resizing = mb.pressed
			_stats_grip.accept_event()
	elif event is InputEventMouseMotion and _stats_resizing:
		var mm := event as InputEventMouseMotion
		_stats_panel.offset_left = clampf(_stats_panel.offset_left + mm.relative.x, -640.0, -200.0)
		_stats_panel.offset_top = clampf(_stats_panel.offset_top + mm.relative.y, -680.0, -200.0)
		_stats_grip.accept_event()

var _stats_moving := false
var _drag_last := Vector2.ZERO   # last global mouse pos while dragging a panel

## Start/stop moving the minimap panel; the actual motion is applied in _process
## from the global mouse delta, so it keeps working even if the cursor leaves the
## small drag handle.
func _on_stats_move(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_stats_moving = true
		_drag_last = get_global_mouse_position()

func _view_rect() -> Rect2:
	var p := camera.position
	var fx := p.x / float(HW)
	var fy := p.y / float(HH)
	var cx := (fx + fy) * 0.5
	var cy := (fy - fx) * 0.5
	var vw := get_viewport_rect().size.x / camera.zoom.x
	var vh := get_viewport_rect().size.y / camera.zoom.y
	var tw := vw / float(HW)
	var th := vh / float(HH)
	# clamp the outline to the map so it never extends past the minimap edges
	var x0 := maxf(cx - tw, 0.0)
	var y0 := maxf(cy - th, 0.0)
	var x1 := minf(cx + tw, float(World.WIDTH))
	var y1 := minf(cy + th, float(World.HEIGHT))
	return Rect2(x0, y0, maxf(x1 - x0, 0.0), maxf(y1 - y0, 0.0))

# ---------------------------------------------------------------- in-game menu

func _build_game_menu(layer: CanvasLayer) -> void:
	game_menu = PanelContainer.new()
	game_menu.visible = false
	game_menu.set_anchors_preset(Control.PRESET_CENTER)
	game_menu.anchor_left = 0.5; game_menu.anchor_top = 0.5
	game_menu.anchor_right = 0.5; game_menu.anchor_bottom = 0.5
	game_menu.offset_left = -130; game_menu.offset_top = -150
	game_menu.offset_right = 130; game_menu.offset_bottom = 150
	game_menu.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.13, 0.96)
	bg.set_border_width_all(1)
	bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(14)
	game_menu.add_theme_stylebox_override("panel", bg)
	layer.add_child(game_menu)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	game_menu.add_child(vb)

	var title := Label.new()
	title.text = tr("Menu")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	_menu_button(vb, "Resume", _toggle_menu)
	sound_btn = Button.new()
	sound_btn.text = tr("Sound") + "…"
	sound_btn.custom_minimum_size = Vector2(0, 32)
	UiIcons.style_menu_button(sound_btn)
	sound_btn.pressed.connect(_open_sound_panel)
	vb.add_child(sound_btn)
	_menu_button(vb, "Statistics", func(): _toggle_menu(); _show_stats_dialog())
	_menu_button(vb, "Options", func(): _toggle_menu(); options_menu.open())
	_menu_button(vb, "Fullscreen (F11)", _toggle_fullscreen)
	_menu_button(vb, "Quicksave (F5)", _save)
	_menu_button(vb, "Quickload (F9)", _load)
	_menu_button(vb, "Save / Load…", func(): _toggle_menu(); _open_saveload())
	_menu_button(vb, "Export .scn.gz…", func(): _toggle_menu(); _export_legacy_dialog())
	_menu_button(vb, "Help (F1)", func(): _toggle_menu(); help_browser.open("help"))
	_menu_button(vb, "Main Menu", _to_main_menu)
	_menu_button(vb, "Quit", func(): get_tree().quit())

# drag the info panel around (clicks on the × button are consumed by it first)
func _on_inspector_drag(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_insp_dragging = mb.pressed
			inspector_panel.accept_event()
	elif event is InputEventMouseMotion and _insp_dragging:
		var mm := event as InputEventMouseMotion
		inspector_panel.offset_left += mm.relative.x
		inspector_panel.offset_top += mm.relative.y
		inspector_panel.offset_right += mm.relative.x
		inspector_panel.offset_bottom += mm.relative.y
		inspector_panel.accept_event()

# Sound submenu: soundtrack on/off, music volume, SFX on/off, SFX volume.
func _open_sound_panel() -> void:
	if _sound_panel != null:
		_sound_panel.queue_free()
	_sound_panel = PanelContainer.new()
	_sound_panel.set_anchors_preset(Control.PRESET_CENTER)
	_sound_panel.anchor_left = 0.5; _sound_panel.anchor_top = 0.5
	_sound_panel.anchor_right = 0.5; _sound_panel.anchor_bottom = 0.5
	_sound_panel.offset_left = -180; _sound_panel.offset_top = -190
	_sound_panel.offset_right = 180; _sound_panel.offset_bottom = 190
	_sound_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.13, 0.97)
	bg.set_border_width_all(1); bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(14)
	_sound_panel.add_theme_stylebox_override("panel", bg)
	_ui_layer.add_child(_sound_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_sound_panel.add_child(v)
	var title := Label.new()
	title.text = tr("Sound")
	title.add_theme_font_size_override("font_size", 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	# the track dropdown is created up-front so the Soundtrack toggle can sync it
	var track := OptionButton.new()

	# soundtrack (music) on/off
	var music_on := CheckButton.new()
	music_on.button_pressed = Config.music_on
	music_on.toggled.connect(func(p: bool):
		Config.music_on = p
		Config.apply_audio(audio)
		if p: audio.start_music()
		else: audio.stop_music()
		track.select(audio.current_track_index() + 1 if p and audio.track_count() > 0 else 0)
		Config.save_cfg())
	_sound_row(v, "Soundtrack", music_on)
	# music volume
	var music_vol := _sound_slider(Config.music_volume)
	music_vol.value_changed.connect(func(val: float):
		Config.music_volume = val; Config.apply_audio(audio); Config.save_cfg())
	_sound_row(v, "Music volume", music_vol)
	# sound effects on/off
	var sfx_on := CheckButton.new()
	sfx_on.button_pressed = Config.sfx_on
	sfx_on.toggled.connect(func(p: bool):
		Config.sfx_on = p; Config.apply_audio(audio); Config.save_cfg())
	_sound_row(v, "Sound effects", sfx_on)
	# sfx volume
	var sfx_vol := _sound_slider(Config.sfx_volume)
	sfx_vol.value_changed.connect(func(val: float):
		Config.sfx_volume = val; Config.apply_audio(audio); Config.save_cfg())
	_sound_row(v, "Effects volume", sfx_vol)

	v.add_child(HSeparator.new())

	# auto-switch the soundtrack with tech level
	var by_tech := CheckButton.new()
	by_tech.button_pressed = Config.music_by_tech
	by_tech.toggled.connect(func(p: bool):
		Config.music_by_tech = p; Config.save_cfg())
	_sound_row(v, "Music follows tech", by_tech)

	# track picker — "No Music" first, then each song
	track.add_item(tr("No Music"))   # index 0
	var track_names: Array = audio.track_names() if audio.track_count() > 0 else AudioManager.bundled_track_names()
	for n in track_names:
		track.add_item(str(n))
	track.select(audio.current_track_index() + 1 if Config.music_on and audio.track_count() > 0 else 0)
	track.item_selected.connect(func(i: int):
		if i == 0:
			Config.music_on = false
			Config.apply_audio(audio)
			audio.stop_music()
			music_on.set_pressed_no_signal(false)
		else:
			Config.music_on = true
			Config.apply_audio(audio)
			audio.play_track(i - 1)
			music_on.set_pressed_no_signal(true)
			# a manual pick stops auto-switching, so the choice sticks
			Config.music_by_tech = false
			by_tech.set_pressed_no_signal(false)
		Config.save_cfg())
	_sound_row(v, "Track", track)

	v.add_child(HSeparator.new())
	var close := Button.new()
	close.text = tr("Close")
	UiIcons.style_primary_button(close)
	close.pressed.connect(_close_sound_panel)
	v.add_child(close)

func _close_sound_panel() -> void:
	if _sound_panel != null:
		_sound_panel.queue_free()
		_sound_panel = null

func _sound_row(parent: VBoxContainer, label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var lbl := Label.new()
	lbl.text = tr(label_text)
	lbl.custom_minimum_size = Vector2(150, 0)
	row.add_child(lbl)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	parent.add_child(row)

func _sound_slider(value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0; s.max_value = 1.0; s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(140, 0)
	return s

# per-commodity Export/Import toggles for the selected port
func _open_trade_panel() -> void:
	if selected == null:
		return
	if selected.is_market():
		_open_market_trade_panel()
		return
	if selected.id != "port":
		return
	var port := selected
	if _trade_panel != null:
		_trade_panel.queue_free()
	_trade_panel = PanelContainer.new()
	_trade_panel.set_anchors_preset(Control.PRESET_CENTER)
	_trade_panel.anchor_left = 0.5; _trade_panel.anchor_top = 0.5
	_trade_panel.anchor_right = 0.5; _trade_panel.anchor_bottom = 0.5
	_trade_panel.offset_left = -160; _trade_panel.offset_top = -150
	_trade_panel.offset_right = 160; _trade_panel.offset_bottom = 150
	_trade_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.12, 0.97)
	bg.set_border_width_all(1); bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(12)
	_trade_panel.add_theme_stylebox_override("panel", bg)
	_ui_layer.add_child(_trade_panel)
	var v := VBoxContainer.new()
	_trade_panel.add_child(v)
	var title := Label.new()
	title.text = tr("Port Trade — Export / Import")
	title.add_theme_font_size_override("font_size", 18)
	v.add_child(title)
	for cc in [C.FOOD, C.COAL, C.ORE, C.GOODS, C.STEEL]:
		var ccx: int = cc
		var row := HBoxContainer.new()
		var nm := Label.new()
		nm.text = C.name_of(ccx)
		nm.custom_minimum_size = Vector2(90, 0)
		row.add_child(nm)
		var exp := CheckButton.new()
		exp.text = tr("Export")
		exp.button_pressed = port.port_export.get(ccx, true)
		exp.toggled.connect(func(p: bool): port.port_export[ccx] = p)
		row.add_child(exp)
		var imp := CheckButton.new()
		imp.text = tr("Import")
		imp.button_pressed = port.port_import.get(ccx, true)
		imp.toggled.connect(func(p: bool): port.port_import[ccx] = p)
		row.add_child(imp)
		v.add_child(row)
	var close := Button.new()
	close.text = tr("Close")
	UiIcons.style_primary_button(close)
	close.pressed.connect(func(): _trade_panel.queue_free(); _trade_panel = null)
	v.add_child(close)

# per-commodity relay toggles for the selected market
func _open_market_trade_panel() -> void:
	var market := selected
	if _trade_panel != null:
		_trade_panel.queue_free()
	_trade_panel = PanelContainer.new()
	_trade_panel.set_anchors_preset(Control.PRESET_CENTER)
	_trade_panel.anchor_left = 0.5; _trade_panel.anchor_top = 0.5
	_trade_panel.anchor_right = 0.5; _trade_panel.anchor_bottom = 0.5
	_trade_panel.offset_left = -150; _trade_panel.offset_top = -180
	_trade_panel.offset_right = 150; _trade_panel.offset_bottom = 180
	_trade_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.12, 0.97)
	bg.set_border_width_all(1); bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(12)
	_trade_panel.add_theme_stylebox_override("panel", bg)
	_ui_layer.add_child(_trade_panel)
	var v := VBoxContainer.new()
	_trade_panel.add_child(v)
	var title := Label.new()
	title.text = tr("Market — commodities handled")
	title.add_theme_font_size_override("font_size", 18)
	v.add_child(title)
	# one toggle per commodity this market can stock (the keys of its storage)
	var storage: Dictionary = market.def.get("storage", {})
	for cc in storage:
		var ccx: int = cc
		var row := HBoxContainer.new()
		var nm := Label.new()
		nm.text = tr(C.name_of(ccx))
		nm.custom_minimum_size = Vector2(110, 0)
		row.add_child(nm)
		var tog := CheckButton.new()
		tog.text = tr("Trade")
		tog.button_pressed = market.market_trade.get(ccx, true)
		tog.toggled.connect(func(p: bool): market.market_trade[ccx] = p)
		row.add_child(tog)
		v.add_child(row)
	var close := Button.new()
	close.text = tr("Close")
	UiIcons.style_primary_button(close)
	close.pressed.connect(func(): _trade_panel.queue_free(); _trade_panel = null)
	v.add_child(close)

# 6 named save slots with metadata
func _open_saveload() -> void:
	if _saveload_panel != null:
		_saveload_panel.queue_free()
	_saveload_panel = PanelContainer.new()
	_saveload_panel.set_anchors_preset(Control.PRESET_CENTER)
	_saveload_panel.anchor_left = 0.5; _saveload_panel.anchor_top = 0.5
	_saveload_panel.anchor_right = 0.5; _saveload_panel.anchor_bottom = 0.5
	_saveload_panel.offset_left = -230; _saveload_panel.offset_top = -190
	_saveload_panel.offset_right = 230; _saveload_panel.offset_bottom = 190
	_saveload_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.12, 0.97)
	bg.set_border_width_all(1); bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(12)
	_saveload_panel.add_theme_stylebox_override("panel", bg)
	_ui_layer.add_child(_saveload_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_saveload_panel.add_child(v)
	var title := Label.new()
	title.text = tr("Save") + " / " + tr("Load")
	title.add_theme_font_size_override("font_size", 20)
	v.add_child(title)
	for n in range(1, 7):
		var slot := "slot%d" % n
		var info := SaveLoad.slot_info(slot)
		var row := HBoxContainer.new()
		var lbl := Label.new()
		if info.get("exists", false):
			lbl.text = "Slot %d — Year %d, $%d, pop %d" % [n, info["year"], info["money"], info["pop"]]
		else:
			lbl.text = "Slot %d — (empty)" % n
		lbl.custom_minimum_size = Vector2(300, 0)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var save_b := Button.new()
		save_b.text = tr("Save")
		save_b.pressed.connect(func():
			SaveLoad.save_game(world, slot)
			audio.play_click()
			_open_saveload())   # refresh
		row.add_child(save_b)
		var load_b := Button.new()
		load_b.text = tr("Load")
		load_b.disabled = not info.get("exists", false)
		load_b.pressed.connect(func(): _load_slot(slot))
		row.add_child(load_b)
		v.add_child(row)
	var close := Button.new()
	close.text = tr("Close")
	UiIcons.style_primary_button(close)
	close.pressed.connect(func(): _saveload_panel.queue_free(); _saveload_panel = null)
	v.add_child(close)

func _load_slot(slot: String) -> void:
	var w := SaveLoad.load_game(slot)
	if w == null:
		_on_message("Load failed.")
		return
	world = w
	sim = Simulation.new(world)
	sim.message.connect(_on_message)
	vehicles = Vehicles.new(world)
	selected = null
	_init_unlocked()
	_on_message("Loaded %s." % slot)
	if _saveload_panel != null:
		_saveload_panel.queue_free()
		_saveload_panel = null

func _export_legacy_dialog() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.current_file = "mycity.scn.gz"
	fd.filters = PackedStringArray(["*.scn.gz ; LinCity-NG map"])
	fd.size = Vector2i(700, 500)
	_ui_layer.add_child(fd)
	fd.file_selected.connect(func(path: String):
		if LegacySave.save_file(world, path):
			_on_message("Exported legacy map: %s" % path.get_file())
		else:
			_on_message("Export failed."))
	fd.popup_centered()

func _show_stats_dialog() -> void:
	# toggle: a second click on Stats closes the open window instead of stacking
	if _stats_window != null and is_instance_valid(_stats_window):
		_stats_window.queue_free()
		_stats_window = null
		return
	# wide centred window (the narrow info dialog can't show the grid)
	var win := PanelContainer.new()
	win.set_anchors_preset(Control.PRESET_CENTER)
	win.anchor_left = 0.5; win.anchor_top = 0.5
	win.anchor_right = 0.5; win.anchor_bottom = 0.5
	win.offset_left = -290; win.offset_top = -190
	win.offset_right = 290; win.offset_bottom = 190
	win.mouse_filter = Control.MOUSE_FILTER_STOP
	win.add_to_group("modal_dialog")   # Esc closes it via the overlay handler
	win.set_meta("cancel_cb", Callable())
	_stats_window = win
	_stats_rows = []
	win.tree_exited.connect(func(): _stats_window = null)   # clears on Esc/Close too
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.13, 0.97)
	bg.set_border_width_all(1); bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(14)
	win.add_theme_stylebox_override("panel", bg)
	_ui_layer.add_child(win)
	var v := VBoxContainer.new()
	win.add_child(v)
	# centred ⠿⠿ drag grip across the very top
	var grip := Label.new()
	grip.text = "⠿⠿"
	grip.tooltip_text = tr("Drag to move")
	grip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	grip.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			_statswin_moving = true
			_drag_last = get_global_mouse_position())
	v.add_child(grip)
	var title := Label.new()
	title.text = tr("City Statistics")
	title.add_theme_font_size_override("font_size", 20)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	_stats_summ = Label.new()
	_stats_summ.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	v.add_child(_stats_summ)
	v.add_child(HSeparator.new())
	# building counts, 3 columns (6 grid cells per row). Values update live.
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 10)
	v.add_child(grid)
	var counts := [
		["Residences", "residence"], ["Markets", "market"], ["Farms", "farm"],
		["Water wells", "water_well"], ["Windmills", "windmill"], ["Wind farms", "wind_power"],
		["Monuments", "monument"], ["Schools", "school"], ["Universities", "university"],
		["Fire stations", "fire_station"], ["Parks", "park"], ["Sports fields", "cricket"],
		["Health centres", "health"], ["Tips", "tip"], ["Shanties", "shanty"],
		["Coal powers", "coal_power"], ["Solar powers", "solar_power"], ["Substations", "substation"],
		["Power lines", "power_line"], ["Ports", "port"], ["Rockets", "rocket"],
		["Tracks", "track"], ["Roads", "road"], ["Rail", "rail"],
		["Potteries", "pottery"], ["Blacksmiths", "blacksmith"], ["Mills", "mill"],
		["Light inds", "light_industry"], ["Heavy inds", "heavy_industry"], ["Recyclers", "recycle"],
		["Coal mines", "coal_mine"], ["Ore mines", "ore_mine"], ["Forests", "commune"],
	]
	for entry in counts:
		var nm := Label.new()
		nm.text = tr(entry[0])
		nm.custom_minimum_size = Vector2(120, 0)
		nm.add_theme_color_override("font_color", Color(0.8, 0.85, 0.92))
		grid.add_child(nm)
		var val := Label.new()
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.custom_minimum_size = Vector2(40, 0)
		grid.add_child(val)
		_stats_rows.append([entry[1], val])
	v.add_child(HSeparator.new())
	var close := Button.new()
	close.text = tr("Close")
	UiIcons.style_primary_button(close)
	close.pressed.connect(func(): win.queue_free())
	v.add_child(close)
	_refresh_stats_window()   # populate values now (then live each frame)

# Recompute the City Statistics summary + building counts. Called every frame
# while the window is open so the figures update in real time.
func _refresh_stats_window() -> void:
	if _stats_window == null or not is_instance_valid(_stats_window):
		return
	var s: Dictionary = world.stats
	var cnt := {}
	for c in world.constructions:
		cnt[c.id] = int(cnt.get(c.id, 0)) + 1
	var pop: int = int(s.get("population", 0))
	var housed: int = int(s.get("housed", 0))
	var year: int = world.total_time / World.DAYS_PER_YEAR
	if _stats_summ != null:
		_stats_summ.text = "%s %d (%s %d)   %s %s   %s %.1f%%\n%s %d   %s %d   %s %d   %s %d   %s %d" % [
			tr("Population"), pop, tr("not housed"), pop - housed,
			tr("Money"), _money(world.total_money), tr("Tech"), world.tech_level,
			tr("Starving"), int(s.get("starving", 0)), tr("Unemployed"), int(s.get("unemployed", 0)),
			tr("Air Pollution"), int(s.get("pollution_total", 0)),
			tr("Evacuated"), int(s.get("evacuated", 0)), tr("Year"), year]
	for row in _stats_rows:
		var id: String = row[0]
		var lbl: Label = row[1]
		var n := 0
		if id == "residence":
			for tier in ["residence_ll", "residence_ml", "residence_hl",
					"residence_lh", "residence_mh", "residence_hh"]:
				n += int(cnt.get(tier, 0))
		else:
			n = int(cnt.get(id, 0))
		lbl.text = str(n)

func _menu_button(parent: Node, label: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = tr(label)
	b.custom_minimum_size = Vector2(0, 32)
	UiIcons.style_menu_button(b)
	b.pressed.connect(func(): audio.play_click(); cb.call())
	parent.add_child(b)

# Named control button (the minimap-panel control row); buttons split the row evenly.
func _panel_button(parent: Node, label: String, tip: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = label
	b.tooltip_text = tip
	b.clip_text = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 26)
	b.add_theme_font_size_override("font_size", 12)
	b.pressed.connect(func(): audio.play_click(); cb.call())
	parent.add_child(b)

func _on_viewport_resized() -> void:
	if flyout != null:
		flyout.visible = false
		flyout_cat = ""
	# Defer so the engine has finished re-laying-out anchored controls for the new
	# size before we re-pin panels to their remembered edges.
	call_deferred("_reanchor_all_panels")
	queue_redraw()

## Record which screen edges a panel is nearest to and how far, so we can keep it
## there across resolution / fullscreen changes.
func _remember_anchor(panel: Control) -> void:
	if panel == null:
		return
	var vp := get_viewport_rect().size
	var pos := panel.global_position
	var sz := panel.size
	var left_gap: float = pos.x
	var right_gap: float = vp.x - (pos.x + sz.x)
	var top_gap: float = pos.y
	var bottom_gap: float = vp.y - (pos.y + sz.y)
	_panel_anchor[panel] = {
		"h": "left" if left_gap <= right_gap else "right",
		"hgap": minf(left_gap, right_gap),
		"v": "top" if top_gap <= bottom_gap else "bottom",
		"vgap": minf(top_gap, bottom_gap),
	}

## Reposition a panel to honour its remembered edge gaps in the current viewport.
func _apply_anchor(panel: Control) -> void:
	if panel == null or not _panel_anchor.has(panel):
		return
	var a: Dictionary = _panel_anchor[panel]
	var vp := get_viewport_rect().size
	var sz := panel.size
	var target := panel.global_position
	target.x = a["hgap"] if a["h"] == "left" else vp.x - sz.x - a["hgap"]
	target.y = a["vgap"] if a["v"] == "top" else vp.y - sz.y - a["vgap"]
	var d := target - panel.global_position
	panel.offset_left += d.x; panel.offset_right += d.x
	panel.offset_top += d.y; panel.offset_bottom += d.y

func _reanchor_all_panels() -> void:
	for p in [_stats_panel, _dock_panel, _speed_panel, _msg_panel]:
		_apply_anchor(p)
	_clamp_panels_onscreen()

## Capture the initial edge affinity of every floating panel (deferred from
## _ready so layout has run and sizes are known).
func _init_panel_anchors() -> void:
	for p in [_stats_panel, _dock_panel, _speed_panel, _msg_panel]:
		_remember_anchor(p)

## Keep all the floating panels fully within the viewport (called at startup and
## on resize/resolution change) so nothing opens off-screen.
func _clamp_panels_onscreen() -> void:
	for p in [_stats_panel, _dock_panel, _speed_panel, _msg_panel]:
		_clamp_onscreen(p)

func _clamp_onscreen(panel: Control) -> void:
	if panel == null:
		return
	var vp := get_viewport_rect().size
	var pos := panel.global_position
	var sz := panel.size
	var dx := 0.0
	var dy := 0.0
	if pos.x + sz.x > vp.x - 4.0:
		dx = (vp.x - 4.0) - (pos.x + sz.x)
	if pos.x + dx < 4.0:
		dx = 4.0 - pos.x                     # if too wide, pin the left edge
	if pos.y + sz.y > vp.y - 4.0:
		dy = (vp.y - 4.0) - (pos.y + sz.y)
	if pos.y + dy < 4.0:
		dy = 4.0 - pos.y                     # if too tall, pin the top edge
	if dx == 0.0 and dy == 0.0:
		return
	panel.offset_left += dx; panel.offset_right += dx
	panel.offset_top += dy; panel.offset_bottom += dy

func _toggle_menu() -> void:
	if game_menu != null:
		game_menu.visible = not game_menu.visible

## True while any modal dialog or full-screen panel is open (blocks map input).
func _any_modal_open() -> bool:
	if not get_tree().get_nodes_in_group("modal_dialog").is_empty():
		return true
	if _sound_panel != null:
		return true
	if help_browser != null and help_browser.visible:
		return true
	if options_menu != null and options_menu.visible:
		return true
	if _saveload_panel != null:
		return true
	if game_menu != null and game_menu.visible:
		return true
	return false

## Close the topmost open dialog/menu (Esc). Dialogs run their cancel action
## (Yes/No -> No, info -> OK). Returns false if nothing was open.
func _close_topmost_overlay() -> bool:
	var dlgs := get_tree().get_nodes_in_group("modal_dialog")
	if not dlgs.is_empty():
		var top: Node = dlgs[dlgs.size() - 1]   # most recently shown is last
		var cb: Callable = top.get_meta("cancel_cb", Callable())
		top.queue_free()
		if cb.is_valid():
			cb.call()
		return true
	if _sound_panel != null:
		_close_sound_panel()
		return true
	if help_browser != null and help_browser.visible:
		help_browser.visible = false
		return true
	if options_menu != null and options_menu.visible:
		options_menu.visible = false
		return true
	if _saveload_panel != null:
		_saveload_panel.queue_free()
		_saveload_panel = null
		return true
	if game_menu != null and game_menu.visible:
		game_menu.visible = false
		return true
	return false

func _toggle_sound() -> void:
	sound_on = not sound_on
	audio.set_muted(not sound_on)
	if sound_btn != null:
		sound_btn.text = tr("Sound") + (": On" if sound_on else ": Off")

func _toggle_fullscreen() -> void:
	Config.set_fullscreen(not Config.is_fullscreen())

func _on_message(text: String) -> void:
	_messages.append(text)
	while _messages.size() > 50:
		_messages.pop_front()
	# the message box appears on the first message, then stays
	if _msg_panel != null:
		_msg_panel.visible = true
		msglog.text = "\n".join(_messages)
		call_deferred("_resize_msg_panel")
		call_deferred("_scroll_msg_bottom")
	if "Fire" in text:
		audio.play_fire()
	elif "VICTORY" in text:
		audio.play_rocket_launch()
	elif "Rocket ready" in text:
		_prompt_rocket_launch()

func _scroll_msg_bottom() -> void:
	if _msg_scroll != null:
		_msg_scroll.scroll_vertical = int(msglog.size.y) + 1000

const MSG_MIN_H := 40.0
const MSG_MAX_H := 230.0

# Size the message/info box to fit its text, growing UPWARD from its bottom edge,
# clamped between a min and max (beyond which it scrolls). Keeps a single short
# notice compact while letting a busy log grow, instead of a fixed-size box.
func _resize_msg_panel() -> void:
	if _msg_panel == null or not _msg_panel.visible or _msg_user_sized:
		return
	var content: float = msglog.get_minimum_size().y
	var h: float = clampf(content + 34.0, MSG_MIN_H, MSG_MAX_H)   # +grip row & margins
	_msg_panel.offset_top = _msg_panel.offset_bottom - h

## Start/stop moving the message box; motion is applied in _process.
func _on_msg_move(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_msg_moving = true
		_drag_last = get_global_mouse_position()

# Start resizing the message box from its ⤡ grip. Using it switches the box to
# manual sizing (auto-fit-to-content stops). Sizing is applied in _process.
func _on_msg_resize(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_msg_resizing = true
		_msg_user_sized = true
		_drag_last = get_global_mouse_position()

# coal-reserve overlay needs a one-time $1,000,000 survey
func _set_overlay(mode: int) -> void:
	if mode == OV_COAL and not world.coal_surveyed:
		Dialog.yes_no(_ui_layer, "Coal Survey",
			"A geological coal survey costs $1,000,000 (one time). Proceed?",
			func():
				world.total_money -= 1000000
				world.coal_surveyed = true
				overlay = OV_COAL)
		return
	overlay = mode

## Advance to the next minimap overlay, wrapping around continuously. Skips the
## coal overlay's survey gate so cycling never gets stuck on it.
func _cycle_overlay() -> void:
	var n := OVERLAY_NAMES.size()
	overlay = (overlay + 1) % n
	if overlay == OV_COAL and not world.coal_surveyed:
		overlay = (overlay + 1) % n

func _find_ready_rocket() -> Construction:
	for c in world.constructions:
		var con: Construction = c
		if sim.can_launch(con):
			return con
	return null

func _prompt_rocket_launch() -> void:
	var r := _find_ready_rocket()
	if r == null:
		return
	Dialog.choices(_ui_layer, "Rocket Ready",
		"A rocket at (%d,%d) is ready. Launch now?" % [r.origin.x, r.origin.y], [
			{"text": "Launch", "cb": func(): _launch(r)},
			{"text": "Later", "cb": func(): pass},
			{"text": "Go to", "cb": func(): camera.position = tile_center(r.origin.x, r.origin.y)},
		])

func _launch(r: Construction) -> void:
	if sim.can_launch(r):
		sim.launch_rocket(r)
		audio.play_rocket_launch()

func _update_hud() -> void:
	hover_tile = _mouse_tile()
	_refresh_stats_window()   # keep City Statistics live while it's open
	if minimap != null:
		minimap.world = world
		minimap.overlay = overlay
		minimap.queue_redraw()
	if _overlay_label != null:
		if overlay != OV_NONE:
			_overlay_label.text = tr(OVERLAY_NAMES[overlay])
			_overlay_label.visible = true
		else:
			_overlay_label.visible = false
	if _stats_grip != null and _stats_panel != null:
		_stats_grip.global_position = _stats_panel.global_position
	if eco_graph != null:
		eco_graph.world = world
		eco_graph.queue_redraw()

	var year := world.total_time / World.DAYS_PER_YEAR
	var month := (world.total_time % World.DAYS_PER_YEAR) / World.DAYS_PER_MONTH + 1
	var day := world.total_time % World.DAYS_PER_MONTH + 1
	var tool_label: String = "Bulldoze" if bulldoze_mode else \
		(BuildingDefs.get_def(current_tool).get("name", "Inspect") if current_tool != "" else "Inspect")
	var cost_str := ""
	if current_tool != "":
		cost_str = "  (%s)" % _money(BuildingDefs.build_cost(current_tool, world.tech_level))
	var go: String = world.stats.get("game_over", "")
	var tool_name: String = "Query" if query_mode else tool_label
	status_bar.text = "%d. %d. Year %d    ·    %s: %s%s    ·    %s   ·   %s   ·   %d fps" % [
		day, month, year, ("Tool" if not bulldoze_mode else "Mode"), tool_name, cost_str,
		SPEED_NAMES[speed_idx], tr(OVERLAY_NAMES[overlay]), int(_fps)]
	money_label.text = "%s%s" % [("*** %s ***   " % go.to_upper()) if go != "" else "", _money(world.total_money)]

	_update_stats()
	launch_btn.visible = selected != null and sim.can_launch(selected)

	if selected != null and selected in world.constructions:
		inspector.text = _inspector_text(selected)
		inspector_panel.visible = true
		_insp_trade_btn.visible = selected.id == "port" or selected.is_market()
	else:
		inspector.text = ""
		inspector_panel.visible = false
		_insp_trade_btn.visible = false
	msglog.text = "\n".join(_messages)

const _PAGE_NAMES := ["Inventory", "Production", "Ground"]

func _inspector_text(c: Construction) -> String:
	var t := "%s @ (%d,%d)   [%s]\n" % [tr(c.def["name"]), c.origin.x, c.origin.y,
		tr(_PAGE_NAMES[_insp_page])]
	if not c.complete:
		t += "Under construction: %.0f%%\n" % (c.build_progress * 100.0)
	match _insp_page:
		0:   # inventory
			if c.is_residence() or c.is_shanty():
				t += "Tenants: %d / %d   Desire: %.0f\n" % [c.population, c.max_pop(), c.desirability]
			else:
				t += "Active: %.0f%%\n" % (c.active_ratio * 100.0)
			for cc in range(C.COUNT):
				if c.cap(cc) > 0:
					t += "  %s: %d / %d\n" % [tr(C.name_of(cc)), int(c.inv[cc]), int(c.cap(cc))]
		1:   # production (per-tick recipe, scaled by activity)
			var cons: Dictionary = c.def.get("consumes", {})
			var prod: Dictionary = c.def.get("produces", {})
			t += "Activity: %.0f%%\n" % (c.active_ratio * 100.0)
			if not cons.is_empty():
				t += "Consumes / day:\n"
				for cc in cons:
					t += "  %s: %.0f\n" % [tr(C.name_of(cc)), float(cons[cc])]
			if not prod.is_empty():
				t += "Produces / day:\n"
				var omul := (1.0 + world.tech_level / 100.0) if c.id == "windmill" else 1.0
				for cc in prod:
					t += "  %s: %.0f\n" % [tr(C.name_of(cc)), float(prod[cc]) * omul]
			if cons.is_empty() and prod.is_empty():
				t += "(no production)\n"
			# windmills scale with tech: show the boosted output and tech level
			if c.id == "windmill":
				t += "%s: %.1f%%   (%s ×%.2f)\n" % [tr("Tech"), world.tech_level,
					tr("Output"), 1.0 + world.tech_level / 100.0]
		2:   # ground / terrain under the building's origin tile
			var i := world.idx(c.origin.x, c.origin.y)
			var terr := "river/lake" if world.is_river[i] != 0 else \
				("fertile (green)" if world.underground_water[i] != 0 else "dry")
			t += "Terrain: %s\n" % terr
			t += "Altitude: %.1f\n" % world.altitude[i]
			t += "Pollution: %d\n" % int(world.pollution[i])
			t += "Ore reserve: %d\n" % int(world.ore_reserve[i])
			t += "Coal reserve: %s\n" % (str(int(world.coal_reserve[i])) if world.coal_surveyed else "?")
	return t

const _STAT_COMMODITY := {
	"Food": C.FOOD, "Labor": C.LABOR, "Coal": C.COAL, "Goods": C.GOODS,
	"Ore": C.ORE, "Steel": C.STEEL, "Waste": C.WASTE,
	"Lo-Volt": C.LOVOLT, "Hi-Volt": C.HIVOLT, "Water": C.WATER,
}

func _update_stats() -> void:
	if stat_rows.is_empty():
		return
	var st: Dictionary = world.stats
	var totals: Dictionary = st.get("commodity_totals", {})
	_set_stat("Population", str(st.get("population", 0)), float(st.get("population", 0)))
	_set_stat("Tenants", str(st.get("housed", 0)), float(st.get("housed", 0)))
	_set_stat("Shanties", str(st.get("shanties", 0)), float(st.get("shanties", 0)))
	_set_stat("Tech Level", "%.1f%%" % world.tech_level, world.tech_level)
	_set_stat("Money", _money(world.total_money), float(world.total_money))
	_set_stat("Air Pollution", str(int(st.get("pollution_total", 0))), float(st.get("pollution_total", 0)))
	for key in _STAT_COMMODITY:
		var cc: int = _STAT_COMMODITY[key]
		_set_stat(key, str(int(totals.get(cc, 0.0))), float(totals.get(cc, 0.0)))
	# $ finance tab: income (green) and expenses (red), accumulated this year
	var income := 0
	var expense := 0
	for fk in FINANCE_KEYS:
		var amt: int = int(st.get(fk[0], 0))
		var is_exp: bool = fk[2]
		if is_exp: expense += amt
		else: income += amt
		if finance_rows.has(fk[0]):
			var lbl: Label = finance_rows[fk[0]]
			lbl.text = ("-" if is_exp else "+") + _money(amt)
			lbl.add_theme_color_override("font_color",
				Color(1.0, 0.55, 0.45) if is_exp else Color(0.5, 1.0, 0.5))
	if finance_rows.has("_balance"):
		var net := income - expense
		var bl: Label = finance_rows["_balance"]
		bl.text = ("+" if net >= 0 else "-") + _money(abs(net))
		bl.add_theme_color_override("font_color", Color(0.5, 1.0, 0.5) if net >= 0 else Color(1.0, 0.55, 0.45))
	if finance_rows.has("_treasury"):
		finance_rows["_treasury"].text = _money(world.total_money)
	# refresh the month-over-month baseline once per month
	if world.total_time % World.DAYS_PER_MONTH == 0:
		_stat_baseline = _stat_now.duplicate()

# trend arrow vs last month, with colour
func _set_stat(key: String, value: String, num: float) -> void:
	if not stat_rows.has(key):
		return
	_stat_now[key] = num
	var prev: float = _stat_baseline.get(key, num)
	var lbl: Label = stat_rows[key]
	var arrow := "·"
	var col := Color(0.85, 0.9, 0.95)
	if num > prev + 0.001:
		arrow = "▲"; col = Color(0.4, 1.0, 0.4)
	elif num < prev - 0.001:
		arrow = "▼"; col = Color(1.0, 0.5, 0.4)
	lbl.text = "%s %s" % [value, arrow]
	lbl.add_theme_color_override("font_color", col)
	# fill-bar: proportion of this metric's running peak (negative money -> empty)
	if stat_bars.has(key):
		var peak: float = maxf(_stat_max.get(key, 1.0), num)
		_stat_max[key] = peak
		(stat_bars[key] as ProgressBar).value = clampf(num / peak, 0.0, 1.0) if peak > 0.0 else 0.0

# ---------------------------------------------------------------- save / load

func _save() -> void:
	if SaveLoad.save_game(world, "quicksave"):
		_on_message("Quicksaved.")

func _load() -> void:
	if not SaveLoad.has_save("quicksave"):
		_on_message("No quicksave found.")
		return
	var w := SaveLoad.load_game("quicksave")
	if w == null:
		_on_message("Load failed.")
		return
	world = w
	sim = Simulation.new(world)
	sim.message.connect(_on_message)
	vehicles = Vehicles.new(world)
	selected = null
	_init_unlocked()
	_on_message("Quickloaded.")

# autosave to the "continue" slot when leaving to the main menu
func _to_main_menu() -> void:
	SaveLoad.save_game(world, "continue")
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
