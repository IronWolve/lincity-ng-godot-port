class_name OptionsMenu
extends PanelContainer
## In-game options screen. Reads and writes the static Config settings, applies
## changes live (audio, window) and persists them via Config.save_cfg().
##
## Like HelpBrowser, this Control builds its own UI lazily in _ensure_built()
## so open()/toggle() are safe even before _ready runs. Drop it under a
## CanvasLayer, set `audio` to the AudioManager, and call open()/toggle().

# AudioManager reference, set by the caller before open(). Untyped so this file
# has no hard dependency on the audio class. All uses are null-guarded.
var audio = null

var _built := false
var _drag := false

func _on_drag(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = e.pressed
	elif e is InputEventMouseMotion and _drag:
		var mm := e as InputEventMouseMotion
		offset_left += mm.relative.x; offset_right += mm.relative.x
		offset_top += mm.relative.y; offset_bottom += mm.relative.y

# Widgets we need to refresh from Config when opened.
var _sfx_on_btn: CheckButton
var _sfx_vol_slider: HSlider
var _music_on_btn: CheckButton
var _music_vol_slider: HSlider
var _track_dd: OptionButton
var _fullscreen_btn: CheckButton
var _car_anim_btn: CheckButton
var _catastrophes_btn: CheckButton
var _rclick_btn: CheckButton
var _world_size_dd: OptionButton
var _language_btn: OptionButton

const WORLD_SIZES := [48, 64, 80, 96]
var _res_btn: OptionButton

func _ready() -> void:
	_ensure_built()

## Builds the UI lazily so open()/toggle() are safe even before _ready runs.
func _ensure_built() -> void:
	if _built:
		return
	_built = true

	# Centred, fixed-size, semi-opaque panel that swallows clicks.
	custom_minimum_size = Vector2(420, 500)
	set_anchors_preset(Control.PRESET_CENTER)
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -210
	offset_top = -250
	offset_right = 210
	offset_bottom = 250
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true   # keep everything inside the panel rect

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.07, 0.09, 0.12, 1.0)   # fully opaque so the map can't bleed through
	bg.set_border_width_all(1)
	bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(10)
	add_theme_stylebox_override("panel", bg)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	# --- title bar ---
	var bar := HBoxContainer.new()
	vbox.add_child(bar)

	var title := Label.new()
	title.text = tr("Options") + "  (⠿ drag)"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.gui_input.connect(_on_drag)
	bar.add_child(title)

	# --- sound on/off ---
	_sfx_on_btn = CheckButton.new()
	_sfx_on_btn.button_pressed = Config.sfx_on
	_sfx_on_btn.toggled.connect(_on_sfx_on_toggled)
	_add_row(vbox, "Sound", _sfx_on_btn)

	# --- sfx volume ---
	_sfx_vol_slider = _make_slider(Config.sfx_volume)
	_sfx_vol_slider.value_changed.connect(_on_sfx_volume_changed)
	_add_row(vbox, "SFX volume", _sfx_vol_slider)

	# --- music on/off ---
	_music_on_btn = CheckButton.new()
	_music_on_btn.button_pressed = Config.music_on
	_music_on_btn.toggled.connect(_on_music_on_toggled)
	_add_row(vbox, "Music", _music_on_btn)

	# --- music volume ---
	_music_vol_slider = _make_slider(Config.music_volume)
	_music_vol_slider.value_changed.connect(_on_music_volume_changed)
	_add_row(vbox, "Music volume", _music_vol_slider)

	# --- music track:  < [dropdown] >  ---
	var track_box := HBoxContainer.new()
	track_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.pressed.connect(_on_track_prev)
	track_box.add_child(prev_btn)
	_track_dd = OptionButton.new()
	_track_dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_track_dd.fit_to_longest_item = false   # don't blow the panel wide on long names
	_track_dd.clip_text = true
	_track_dd.item_selected.connect(_on_track_selected)
	track_box.add_child(_track_dd)
	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.pressed.connect(_on_track_next)
	track_box.add_child(next_btn)
	_add_row(vbox, "Music track", track_box)

	# --- fullscreen ---
	_fullscreen_btn = CheckButton.new()
	_fullscreen_btn.set_pressed_no_signal(Config.fullscreen)
	_fullscreen_btn.toggled.connect(_on_fullscreen_toggled)
	_add_row(vbox, "Fullscreen", _fullscreen_btn)

	# --- resolution (windowed) ---
	_res_btn = OptionButton.new()
	_res_btn.fit_to_longest_item = false
	_res_btn.clip_text = true
	for i in range(Config.RESOLUTIONS.size()):
		var r: Array = Config.RESOLUTIONS[i]
		_res_btn.add_item("%d × %d" % [r[0], r[1]], i)
		if r[0] == Config.res_w and r[1] == Config.res_h:
			_res_btn.select(i)
	_res_btn.item_selected.connect(_on_resolution_selected)
	_add_row(vbox, "Resolution (windowed)", _res_btn)

	# --- car animations ---
	_car_anim_btn = CheckButton.new()
	_car_anim_btn.button_pressed = Config.car_anim
	_car_anim_btn.toggled.connect(_on_car_anim_toggled)
	_add_row(vbox, "Car animations", _car_anim_btn)

	# --- catastrophes (fire can spread) ---
	_catastrophes_btn = CheckButton.new()
	_catastrophes_btn.button_pressed = Config.catastrophes
	_catastrophes_btn.toggled.connect(_on_catastrophes_toggled)
	_add_row(vbox, "Catastrophes (fire spreads)", _catastrophes_btn)

	# --- right-click = query ---
	_rclick_btn = CheckButton.new()
	_rclick_btn.button_pressed = Config.right_click_query
	_rclick_btn.toggled.connect(_on_rclick_toggled)
	_add_row(vbox, "Right-click = Query", _rclick_btn)

	# --- world size (new games):  < [dropdown] >  ---
	var ws_box := HBoxContainer.new()
	ws_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ws_prev := Button.new()
	ws_prev.text = "<"
	ws_prev.pressed.connect(_on_world_size_prev)
	ws_box.add_child(ws_prev)
	_world_size_dd = OptionButton.new()
	_world_size_dd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_world_size_dd.fit_to_longest_item = false
	_world_size_dd.clip_text = true
	for i in range(WORLD_SIZES.size()):
		_world_size_dd.add_item("%d × %d" % [WORLD_SIZES[i], WORLD_SIZES[i]], i)
	_world_size_dd.item_selected.connect(_on_world_size_selected)
	ws_box.add_child(_world_size_dd)
	var ws_next := Button.new()
	ws_next.text = ">"
	ws_next.pressed.connect(_on_world_size_next)
	ws_box.add_child(ws_next)
	_add_row(vbox, "World size (new games)", ws_box)

	# --- language ---
	_language_btn = OptionButton.new()
	_language_btn.fit_to_longest_item = false
	_language_btn.clip_text = true
	for i in range(Config.LANGUAGES.size()):
		var entry: Array = Config.LANGUAGES[i]
		_language_btn.add_item(entry[1], i)
		if entry[0] == Config.language:
			_language_btn.select(i)
	_language_btn.item_selected.connect(_on_language_selected)
	_add_row(vbox, "Language", _language_btn)

	# --- Close (bottom, full width, the default action) ---
	vbox.add_child(HSeparator.new())
	var close_btn := Button.new()
	close_btn.text = tr("Close")
	close_btn.custom_minimum_size = Vector2(0, 36)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiIcons.style_primary_button(close_btn)
	close_btn.pressed.connect(_on_close)
	vbox.add_child(close_btn)

	visible = false

## Closeable from the keyboard: Esc (ui_cancel) closes the options screen, whether
## opened from the in-game menu or the main menu.
func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		_on_close()
		get_viewport().set_input_as_handled()

# -------------------------------------------------------------- UI helpers

# Adds a [Label + control] row to the given container.
func _add_row(parent: VBoxContainer, label_text: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = tr(label_text)
	label.custom_minimum_size = Vector2(160, 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.custom_minimum_size = Vector2(200, 0)
	row.add_child(control)
	parent.add_child(row)

func _make_slider(value: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = value
	return s

# -------------------------------------------------------------- public API

## Show the options screen, refreshing all widgets from the current Config.
func open() -> void:
	_ensure_built()
	_refresh()
	visible = true

## Show the screen if hidden, hide it if shown.
func toggle() -> void:
	_ensure_built()
	if visible:
		visible = false
	else:
		open()

# Pull current Config values into every widget.
func _refresh() -> void:
	_sfx_on_btn.button_pressed = Config.sfx_on
	_sfx_vol_slider.value = Config.sfx_volume
	_music_on_btn.button_pressed = Config.music_on
	_music_vol_slider.value = Config.music_volume
	_fullscreen_btn.set_pressed_no_signal(Config.fullscreen)
	_car_anim_btn.button_pressed = Config.car_anim
	_catastrophes_btn.button_pressed = Config.catastrophes
	_rclick_btn.button_pressed = Config.right_click_query
	for i in range(WORLD_SIZES.size()):
		if WORLD_SIZES[i] == Config.world_size:
			_world_size_dd.select(i)
			break
	for i in range(Config.LANGUAGES.size()):
		if Config.LANGUAGES[i][0] == Config.language:
			_language_btn.select(i)
			break
	_refresh_track_dd()

# Repopulate the track dropdown ("No Music" first, then each song) and select
# the current state.
func _refresh_track_dd() -> void:
	_track_dd.clear()
	_track_dd.disabled = false
	_track_dd.add_item(tr("No Music"))   # index 0
	# live playlist if we have an audio instance, else the bundled manifest list
	var names: Array = audio.track_names() if (audio != null and audio.track_count() > 0) \
		else AudioManager.bundled_track_names()
	for n in names:
		_track_dd.add_item(str(n))
	if Config.music_on and audio != null and audio.track_count() > 0:
		_track_dd.select(audio.current_track_index() + 1)
	else:
		_track_dd.select(0)

# -------------------------------------------------------------- handlers

func _on_close() -> void:
	visible = false

func _on_sfx_on_toggled(pressed: bool) -> void:
	Config.sfx_on = pressed
	Config.apply_audio(audio)
	Config.save_cfg()

func _on_sfx_volume_changed(value: float) -> void:
	Config.sfx_volume = value
	Config.apply_audio(audio)
	Config.save_cfg()

func _on_music_on_toggled(pressed: bool) -> void:
	Config.music_on = pressed
	Config.apply_audio(audio)
	if audio != null:
		if pressed:
			audio.start_music()
		else:
			audio.stop_music()
	# keep the track dropdown in sync (0 = No Music)
	if _track_dd != null and audio != null:
		_track_dd.select(audio.current_track_index() + 1 if pressed and audio.track_count() > 0 else 0)
	Config.save_cfg()

func _on_music_volume_changed(value: float) -> void:
	Config.music_volume = value
	Config.apply_audio(audio)
	Config.save_cfg()

func _on_track_prev() -> void:
	if audio == null or audio.track_count() == 0:
		return
	Config.music_on = true
	Config.music_by_tech = false   # manual choice -> stop auto-switching by tech
	Config.apply_audio(audio)
	audio.prev_track()
	_music_on_btn.set_pressed_no_signal(true)
	_track_dd.select(audio.current_track_index() + 1)
	Config.save_cfg()

func _on_track_next() -> void:
	if audio == null or audio.track_count() == 0:
		return
	Config.music_on = true
	Config.music_by_tech = false
	Config.apply_audio(audio)
	audio.next_track()
	_music_on_btn.set_pressed_no_signal(true)
	_track_dd.select(audio.current_track_index() + 1)
	Config.save_cfg()

# index 0 = "No Music" (stop); 1.. = play that track.
func _on_track_selected(index: int) -> void:
	if index == 0:
		Config.music_on = false
		Config.apply_audio(audio)
		if audio != null:
			audio.stop_music()
	else:
		Config.music_on = true
		Config.music_by_tech = false   # so the chosen track sticks & the playlist cycles
		Config.apply_audio(audio)
		if audio != null:
			audio.play_track(index - 1)
	_music_on_btn.set_pressed_no_signal(Config.music_on)
	Config.save_cfg()

func _on_fullscreen_toggled(pressed: bool) -> void:
	Config.set_fullscreen(pressed)

func _on_car_anim_toggled(pressed: bool) -> void:
	Config.car_anim = pressed
	Config.save_cfg()

func _on_catastrophes_toggled(pressed: bool) -> void:
	Config.catastrophes = pressed
	Config.save_cfg()

func _on_rclick_toggled(pressed: bool) -> void:
	Config.right_click_query = pressed
	Config.save_cfg()

func _on_world_size_prev() -> void:
	Config.world_size = clampi(Config.world_size - 16, 48, 96)
	_sync_world_size_dd()
	Config.save_cfg()

func _on_world_size_next() -> void:
	Config.world_size = clampi(Config.world_size + 16, 48, 96)
	_sync_world_size_dd()
	Config.save_cfg()

func _on_world_size_selected(index: int) -> void:
	Config.world_size = WORLD_SIZES[index]
	Config.save_cfg()

func _sync_world_size_dd() -> void:
	for i in range(WORLD_SIZES.size()):
		if WORLD_SIZES[i] == Config.world_size:
			_world_size_dd.select(i)
			return

func _on_language_selected(index: int) -> void:
	var entry: Array = Config.LANGUAGES[index]
	Config.language = entry[0]
	Config.apply_locale()
	Config.save_cfg()

func _on_resolution_selected(index: int) -> void:
	var r: Array = Config.RESOLUTIONS[index]
	Config.set_resolution(r[0], r[1])
