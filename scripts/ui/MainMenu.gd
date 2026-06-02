extends Control
## The title screen: background art, a New Game setup screen (generator / size /
## village / trees), quick scenario presets, Continue, Load, Options, Help,
## Credits and Quit. Choices set Scenarios.pending and switch to the game scene.

const GEN_IDS := ["delta", "desert", "temperate", "swamp"]
const GEN_NAMES := ["River Delta", "Semi-Desert", "Temperate", "Swamp / Wetland"]
const SIZES := [48, 64, 80, 96]

var _ng_panel: PanelContainer
var _ng_gen: OptionButton
var _ng_size: OptionButton
var _ng_trees: CheckButton
var _ng_village: CheckButton
var _legacy_panel: PanelContainer
var _load_panel: PanelContainer
var _modal: ColorRect    # full-screen click blocker shown behind the popup panels

const LEGACY_MAPS := [
	["Beach", "Beach"], ["good_times", "Good Times"], ["bad_times", "Bad Times"],
	["extreme_arid", "Extreme Arid"], ["extreme_wetland", "Extreme Wetland"],
	["Rocket_98", "Rocket 98"],
]

func _ready() -> void:
	Config.load_cfg()
	Config.apply_locale()
	Config.apply_window()
	set_anchors_preset(Control.PRESET_FULL_RECT)

	# background artwork (falls back to a dark fill if missing)
	var bgp := "res://assets/gui/mainmenu/menu_back.png"
	if ResourceLoader.exists(bgp):
		var bg := TextureRect.new()
		bg.texture = ResourceLoader.load(bgp)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(bg)
	else:
		var fill := ColorRect.new()
		fill.color = Color(0.07, 0.09, 0.12)
		fill.set_anchors_preset(Control.PRESET_FULL_RECT)
		fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(fill)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# a dark translucent backdrop behind the menu so it's readable over the art
	var backing := PanelContainer.new()
	var back_bg := StyleBoxFlat.new()
	back_bg.bg_color = Color(0.04, 0.05, 0.08, 0.66)
	back_bg.set_corner_radius_all(8)
	back_bg.set_content_margin_all(18)
	backing.add_theme_stylebox_override("panel", back_bg)
	center.add_child(backing)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	vbox.custom_minimum_size = Vector2(360, 0)
	backing.add_child(vbox)

	var title := Label.new()
	title.text = "LinCity-NG Godot"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(title)
	vbox.add_child(_spacer(16))

	# --- New Game (opens the setup screen) ---
	_menu_button(vbox, "New Game", func(): _open_panel(_ng_panel))

	# --- Continue (autosave) ---
	if SaveLoad.has_save("continue"):
		_menu_button(vbox, "Continue", func():
			Scenarios.pending = "__continue__"
			get_tree().change_scene_to_file("res://scenes/main.tscn"))

	# --- quick scenario presets ---
	vbox.add_child(_spacer(4))
	var sclabel := Label.new()
	sclabel.text = "— " + tr("Scenarios") + " —"
	sclabel.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sclabel.add_theme_font_size_override("font_size", 18)
	sclabel.add_theme_color_override("font_color", Color(0.95, 0.85, 0.5))
	sclabel.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	sclabel.add_theme_constant_override("shadow_offset_x", 1)
	sclabel.add_theme_constant_override("shadow_offset_y", 1)
	vbox.add_child(sclabel)
	for i in range(Scenarios.LIST.size()):
		var sc: Dictionary = Scenarios.LIST[i]
		var sid: String = sc["id"]
		var b := Button.new()
		b.text = tr(sc["name"])
		b.tooltip_text = "%s\n\nObjective: %s" % [sc["desc"], sc["objective"]]
		b.custom_minimum_size = Vector2(0, 34)
		UiIcons.style_menu_button(b)
		b.pressed.connect(func():
			Scenarios.pending = sid
			get_tree().change_scene_to_file("res://scenes/main.tscn"))
		vbox.add_child(b)

	vbox.add_child(_spacer(8))

	# --- Load Game (slot picker) / Legacy / Options / Help / Credits / Quit ---
	_menu_button(vbox, "Load Game…", func(): _open_panel(_load_panel))
	_menu_button(vbox, "Legacy Maps…", func(): _open_panel(_legacy_panel))

	var opts := OptionsMenu.new()
	opts.visible = false
	add_child(opts)
	_menu_button(vbox, "Options", func(): opts.open(); opts.move_to_front())

	var hb := HelpBrowser.new()
	hb.visible = false
	add_child(hb)
	_menu_button(vbox, "Help", func(): hb.open("help"); hb.move_to_front())

	_menu_button(vbox, "Credits", func(): hb.open("credits"); hb.move_to_front())
	_menu_button(vbox, "Quit", func(): get_tree().quit())

	# Full-screen modal blocker: catches clicks outside a popup panel so the menu
	# buttons behind it (Help/Quit/etc.) can't be triggered while it's open. Added
	# AFTER the menu but BEFORE the panels, so it sits above the menu and below the
	# panels. Clicking the dimmed area closes the panel.
	_modal = ColorRect.new()
	_modal.color = Color(0, 0, 0, 0.45)
	_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal.visible = false
	_modal.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_close_panels())
	add_child(_modal)

	_build_newgame_panel()
	_build_legacy_panel()
	_build_load_panel()

## Show a popup panel with the modal blocker behind it.
func _open_panel(panel: Control) -> void:
	_modal.visible = true
	_modal.move_to_front()
	panel.move_to_front()   # keep the panel above the blocker
	panel.visible = true

## Hide all popup panels and the modal blocker.
func _close_panels() -> void:
	_modal.visible = false
	if _ng_panel != null:
		_ng_panel.visible = false
	if _legacy_panel != null:
		_legacy_panel.visible = false
	if _load_panel != null:
		_load_panel.visible = false

func _build_legacy_panel() -> void:
	_legacy_panel = PanelContainer.new()
	_legacy_panel.visible = false
	_legacy_panel.set_anchors_preset(Control.PRESET_CENTER)
	_legacy_panel.anchor_left = 0.5; _legacy_panel.anchor_top = 0.5
	_legacy_panel.anchor_right = 0.5; _legacy_panel.anchor_bottom = 0.5
	_legacy_panel.offset_left = -190; _legacy_panel.offset_top = -200
	_legacy_panel.offset_right = 190; _legacy_panel.offset_bottom = 200
	_legacy_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.12, 0.97)
	bg.set_border_width_all(1); bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(14)
	_legacy_panel.add_theme_stylebox_override("panel", bg)
	add_child(_legacy_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_legacy_panel.add_child(v)
	var t := Label.new()
	t.text = tr("Legacy Maps")
	t.add_theme_font_size_override("font_size", 20)
	v.add_child(t)
	for entry in LEGACY_MAPS:
		var fileid: String = entry[0]
		_menu_button(v, entry[1], func(): _load_legacy("res://assets/scenarios/%s.scn.gz" % fileid))
	_menu_button(v, "Load from file…", _open_legacy_file_dialog)
	var lback := Button.new()
	lback.text = tr("Back")
	lback.custom_minimum_size = Vector2(0, 36)
	UiIcons.style_primary_button(lback)
	lback.pressed.connect(func(): _close_panels())
	v.add_child(lback)

func _load_legacy(path: String) -> void:
	Scenarios.pending = "__legacy__"
	Scenarios.pending_legacy_path = path
	get_tree().change_scene_to_file("res://scenes/main.tscn")

# --- Load Game: pick one of the 6 named save slots (plus quicksave) ---
func _build_load_panel() -> void:
	_load_panel = PanelContainer.new()
	_load_panel.visible = false
	_load_panel.set_anchors_preset(Control.PRESET_CENTER)
	_load_panel.anchor_left = 0.5; _load_panel.anchor_top = 0.5
	_load_panel.anchor_right = 0.5; _load_panel.anchor_bottom = 0.5
	_load_panel.offset_left = -230; _load_panel.offset_top = -210
	_load_panel.offset_right = 230; _load_panel.offset_bottom = 210
	_load_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.12, 0.97)
	bg.set_border_width_all(1); bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(14)
	_load_panel.add_theme_stylebox_override("panel", bg)
	add_child(_load_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_load_panel.add_child(v)
	var t := Label.new()
	t.text = tr("Load Game")
	t.add_theme_font_size_override("font_size", 20)
	v.add_child(t)

	# rows: the 6 named slots, then the quicksave
	var entries := []
	for n in range(1, 7):
		entries.append(["slot%d" % n, "Slot %d" % n])
	entries.append(["quicksave", tr("Quicksave")])
	for e in entries:
		var slot: String = e[0]
		var label: String = e[1]
		var info := SaveLoad.slot_info(slot)
		var row := HBoxContainer.new()
		var lbl := Label.new()
		if info.get("exists", false):
			lbl.text = "%s — Year %d, $%d, pop %d" % [label, info["year"], info["money"], info["pop"]]
		else:
			lbl.text = "%s — (empty)" % label
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var lb := Button.new()
		lb.text = tr("Load")
		lb.disabled = not info.get("exists", false)
		if not lb.disabled:
			UiIcons.style_primary_button(lb)
		lb.pressed.connect(func(): _load_slot(slot))
		row.add_child(lb)
		v.add_child(row)

	var back := Button.new()
	back.text = tr("Back")
	back.custom_minimum_size = Vector2(0, 36)
	UiIcons.style_primary_button(back)
	back.pressed.connect(func(): _close_panels())
	v.add_child(back)

func _load_slot(slot: String) -> void:
	Scenarios.pending = "__loadslot__"
	Scenarios.pending_slot = slot
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _open_legacy_file_dialog() -> void:
	var fd := FileDialog.new()
	fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	fd.access = FileDialog.ACCESS_FILESYSTEM
	fd.filters = PackedStringArray([
		"*.scn.gz, *.sav, *.scn ; LinCity-NG maps & saves", "*.* ; All files"])
	fd.size = Vector2i(700, 500)
	add_child(fd)
	fd.file_selected.connect(func(path: String): _load_legacy(path))
	fd.popup_centered()

func _spacer(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	return s

## Give a dialog button a clearly raised, bordered look so it reads as a button
## even over a dark translucent panel. `accent` = the primary (Start) styling.
func _style_action_button(b: Button, accent: bool) -> void:
	var base := Color(0.20, 0.42, 0.30) if accent else Color(0.18, 0.21, 0.27)
	var border := Color(0.45, 0.85, 0.55) if accent else Color(0.5, 0.6, 0.72)
	for state in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		var c := base
		if state == "hover":
			c = base.lightened(0.12)
		elif state == "pressed":
			c = base.darkened(0.15)
		sb.bg_color = c
		sb.set_corner_radius_all(5)
		sb.set_border_width_all(2)
		sb.border_color = border
		sb.set_content_margin_all(8)
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_font_size_override("font_size", 18)

func _menu_button(parent: Node, label: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = tr(label)
	b.custom_minimum_size = Vector2(0, 36)
	UiIcons.style_menu_button(b)
	b.pressed.connect(cb)
	parent.add_child(b)

# --- New Game setup screen ---
func _build_newgame_panel() -> void:
	_ng_panel = PanelContainer.new()
	_ng_panel.visible = false
	_ng_panel.set_anchors_preset(Control.PRESET_CENTER)
	_ng_panel.anchor_left = 0.5; _ng_panel.anchor_top = 0.5
	_ng_panel.anchor_right = 0.5; _ng_panel.anchor_bottom = 0.5
	_ng_panel.offset_left = -200; _ng_panel.offset_top = -180
	_ng_panel.offset_right = 200; _ng_panel.offset_bottom = 180
	_ng_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.12, 0.97)
	bg.set_border_width_all(1)
	bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(14)
	_ng_panel.add_theme_stylebox_override("panel", bg)
	add_child(_ng_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_ng_panel.add_child(v)

	var t := Label.new()
	t.text = tr("New Game")
	t.add_theme_font_size_override("font_size", 24)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)

	_ng_gen = OptionButton.new()
	for i in range(GEN_NAMES.size()):
		_ng_gen.add_item(GEN_NAMES[i], i)
	_ng_row(v, "Terrain", _ng_gen)

	_ng_size = OptionButton.new()
	for i in range(SIZES.size()):
		_ng_size.add_item("%d × %d" % [SIZES[i], SIZES[i]], i)
		if SIZES[i] == Config.world_size:
			_ng_size.select(i)
	_ng_row(v, "Map size", _ng_size)

	_ng_trees = CheckButton.new()
	_ng_trees.button_pressed = true
	_ng_row(v, "Trees", _ng_trees)

	_ng_village = CheckButton.new()
	_ng_village.button_pressed = true
	_ng_row(v, "Start with a village", _ng_village)

	v.add_child(_spacer(8))
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	v.add_child(btns)
	var start := Button.new()
	start.text = tr("Start")
	start.custom_minimum_size = Vector2(0, 40)
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_action_button(start, true)
	start.pressed.connect(_on_start_new_game)
	btns.add_child(start)
	var back := Button.new()
	back.text = tr("Back")
	back.custom_minimum_size = Vector2(120, 40)
	_style_action_button(back, false)
	back.pressed.connect(func(): _close_panels())
	btns.add_child(back)

func _ng_row(parent: VBoxContainer, label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = tr(label_text)
	l.custom_minimum_size = Vector2(150, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size = Vector2(180, 0)
	row.add_child(control)
	parent.add_child(row)

func _on_start_new_game() -> void:
	Scenarios.pending = "__newgame__"
	Scenarios.pending_generator = GEN_IDS[_ng_gen.get_selected_id()]
	Scenarios.pending_trees = _ng_trees.button_pressed
	Scenarios.pending_village = _ng_village.button_pressed
	Config.world_size = SIZES[_ng_size.get_selected_id()]
	Config.save_cfg()
	get_tree().change_scene_to_file("res://scenes/main.tscn")
