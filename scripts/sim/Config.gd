class_name Config
extends RefCounted
## Persistent user settings, stored as JSON under user://config.json.
##
## All settings live in static vars with sensible defaults, so the rest of the
## game can read Config.<name> without holding an instance. load_cfg() reads the
## file on disk (keeping defaults for anything missing or malformed), and
## save_cfg() writes the current values back. apply_audio()/apply_window() push
## the relevant settings into the live systems.

const CONFIG_PATH := "user://config.json"

# --- settings (with defaults) ---
static var sfx_on := true
static var music_on := true
static var sfx_volume := 1.0          # linear 0..1
static var music_volume := 0.6        # linear 0..1
static var fullscreen := false
static var world_size := 64           # int, 48..96 step 16
static var car_anim := true
static var catastrophes := false      # fire can spread between buildings
static var right_click_query := false
static var music_by_tech := false   # default: cycle the whole playlist; opt-in to tech-era switching
static var language := "en"
static var res_w := 1280
static var res_h := 720

const RESOLUTIONS := [[1280, 720], [1366, 768], [1600, 900], [1920, 1080]]

# selectable languages: [code, display name]. English is the default/fallback.
# Codes match the bundled help folders under res://assets/help/<code>/.
const LANGUAGES := [
	["en", "English"], ["ca", "Català"], ["cs", "Čeština"], ["da", "Dansk"],
	["de", "Deutsch"], ["el", "Ελληνικά"], ["es", "Español"], ["fr", "Français"],
	["gd", "Gàidhlig"], ["gl", "Galego"], ["hu", "Magyar"], ["ja", "日本語"],
	["nl", "Nederlands"], ["pl", "Polski"], ["pt_BR", "Português (BR)"],
	["ru", "Русский"], ["sv", "Svenska"], ["tr", "Türkçe"], ["zh_CN", "中文"],
]

# -------------------------------------------------------------- load / save

## Read user://config.json and populate the static vars. A missing or malformed
## file simply leaves the defaults in place.
static func load_cfg() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed

	if data.has("sfx_on"):
		sfx_on = bool(data["sfx_on"])
	if data.has("music_on"):
		music_on = bool(data["music_on"])
	if data.has("sfx_volume"):
		sfx_volume = float(data["sfx_volume"])
	if data.has("music_volume"):
		music_volume = float(data["music_volume"])
	if data.has("fullscreen"):
		fullscreen = bool(data["fullscreen"])
	if data.has("world_size"):
		world_size = int(data["world_size"])
	if data.has("car_anim"):
		car_anim = bool(data["car_anim"])
	if data.has("catastrophes"):
		catastrophes = bool(data["catastrophes"])
	if data.has("right_click_query"):
		right_click_query = bool(data["right_click_query"])
	if data.has("music_by_tech"):
		music_by_tech = bool(data["music_by_tech"])
	if data.has("language"):
		language = str(data["language"])
	if data.has("res_w"):
		res_w = int(data["res_w"])
	if data.has("res_h"):
		res_h = int(data["res_h"])

## Write all settings to user://config.json.
static func save_cfg() -> void:
	var data := {
		"sfx_on": sfx_on,
		"music_on": music_on,
		"sfx_volume": sfx_volume,
		"music_volume": music_volume,
		"fullscreen": fullscreen,
		"world_size": world_size,
		"car_anim": car_anim,
		"catastrophes": catastrophes,
		"right_click_query": right_click_query,
		"music_by_tech": music_by_tech,
		"language": language,
		"res_w": res_w,
		"res_h": res_h,
	}
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()

# -------------------------------------------------------------- apply

## Push the current sfx/music settings into the AudioManager. An "off" toggle is
## expressed as a near-silent -80 dB so toggling back restores the slider value.
static func apply_audio(audio) -> void:
	if audio == null:
		return
	audio.set_sfx_volume(_linear_to_db(sfx_volume) if sfx_on else -80.0)
	audio.set_music_volume(_linear_to_db(music_volume) if music_on else -80.0)

static var _window_applied := false

## The game ALWAYS starts windowed — never fullscreen — regardless of any saved
## preference. Fullscreen is a session-only toggle (F11 / Alt+Enter / Options).
## We apply the saved windowed resolution once at first launch.
static func apply_window() -> void:
	if _window_applied:
		return
	_window_applied = true
	fullscreen = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(res_w, res_h))
	_center_window(res_w, res_h)

## Centre the window on a SINGLE monitor. The naive `(screen_size - win) / 2`
## ignores each monitor's offset in the virtual desktop, so with two monitors it
## centres on the combined desktop and the window lands straddling the seam. We
## centre within the window's current screen, using that screen's own origin.
static func _center_window(w: int, h: int) -> void:
	var scr := DisplayServer.window_get_current_screen()
	var origin := DisplayServer.screen_get_position(scr)
	var ssize := DisplayServer.screen_get_size(scr)
	DisplayServer.window_set_position(origin + (ssize - Vector2i(w, h)) / 2)

## Explicit fullscreen change (F11 / Options) — sets the mode and remembers it.
static func set_fullscreen(on: bool) -> void:
	fullscreen = on
	_window_applied = true
	DisplayServer.window_set_mode(
		DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)
	save_cfg()

## Apply the chosen language (affects the help system; sets the engine locale too).
static func apply_locale() -> void:
	TranslationServer.set_locale(language)

## Set the windowed resolution and apply it now. Choosing a resolution leaves
## fullscreen (a resolution only makes sense windowed) and resizes + recentres.
static func set_resolution(w: int, h: int) -> void:
	res_w = w
	res_h = h
	fullscreen = false
	if is_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(w, h))
	_center_window(w, h)
	save_cfg()

## Is the window currently in a fullscreen mode?
static func is_fullscreen() -> bool:
	var m := DisplayServer.window_get_mode()
	return m == DisplayServer.WINDOW_MODE_FULLSCREEN \
		or m == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN

# -------------------------------------------------------------- helpers

static func _linear_to_db(v: float) -> float:
	return linear_to_db(clampf(v, 0.0001, 1.0))
