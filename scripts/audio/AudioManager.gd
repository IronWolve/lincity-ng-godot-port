class_name AudioManager
extends Node
## Central audio service: a small pool of AudioStreamPlayers for overlapping
## sound effects, one dedicated player for a shuffled, looping music playlist,
## plus semantic helpers that map game events / building ids to the real .wav
## assets shipped under res://assets/sounds/.

const SFX_DIR := "res://assets/sounds/"
const MUSIC_DIR := "res://assets/music/"
const SFX_POOL_SIZE := 8

# Pooled players for short, overlapping effects.
var _sfx_players: Array[AudioStreamPlayer] = []
# One player for background music.
var _music_player: AudioStreamPlayer

# Cache of already-loaded streams, keyed by file name (e.g. "Click.wav").
var _cache: Dictionary = {}

# Shuffled music playlist (array of resource paths) and the current rotation.
var _music_tracks: Array[String] = []
var _music_idx := 0
var _music_active := false

# Maps a BuildingDefs id to the BASE NAME of its ambient sound SET. Each set has
# several numbered variants on disk (e.g. Farm1/Farm2/Farm3, each a different
# animal mix); clicking a building plays a RANDOM variant — matching the original
# game, where repeated clicks rotate through the different clips. The actual
# variant list is discovered by probing the files (see _variants_for), so gaps
# like CoalMine1/CoalMine3 (no 2) are handled automatically.
const BUILDING_SOUND_SETS := {
	"pottery": "Pottery",
	"blacksmith": "Blacksmith",
	"mill": "Mill",
	"commune": "Commune",
	"coal_mine": "CoalMine",
	"ore_mine": "OreMine",
	"windmill": "WindMill",
	"wind_power": "WindMill",
	"light_industry": "IndustryLight",
	"heavy_industry": "IndustryHigh",
	"farm": "Farm",
	"health": "Health",
	"fire_station": "FireStation",
	"cricket": "SportsCroud",
	"monument": "Monument",
	"school": "School",
	"university": "University",
	"port": "Harbor",
	"rocket": "Rocket",
	"recycle": "Recycle",
	"shanty": "Shanty",
	"tip": "Tip",
	"residence_ll": "ResidentialLow",
	"residence_lh": "ResidentialLow",
	"residence_ml": "ResidentialMed",
	"residence_mh": "ResidentialMed",
	"residence_hl": "ResidentialHigh",
	"residence_hh": "ResidentialHigh",
}

# Level-keyed sound sets: the variant played reflects how full the building is.
# Order is low → high; play_building_sound() picks one by the passed fill ratio.
const BUILDING_SOUND_LEVELS := {
	"market": ["MarketEmpty1.wav", "MarketLow1.wav", "MarketMed1.wav", "MarketFull1.wav"],
	"coal_power": ["PowerCoalEmpty.wav", "PowerCoalLow.wav", "PowerCoalMed.wav", "PowerCoalFull.wav"],
}

# Cache of discovered numbered variants, keyed by base name (e.g. "Farm").
var _variant_cache: Dictionary = {}

func _ready() -> void:
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_sfx_players.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = "Master"
	add_child(_music_player)
	_music_player.finished.connect(_on_music_finished)

	_scan_music()

# ---------------------------------------------------------------- sfx

## Load (and cache) res://assets/sounds/<file_name> and play it on a free
## pooled player. Missing files are ignored silently.
func play_sfx(file_name: String) -> void:
	if file_name == "":
		return
	var stream := _get_stream(file_name)
	if stream == null:
		return
	var player := _free_sfx_player()
	player.stream = stream
	player.play()

func _get_stream(file_name: String) -> AudioStream:
	if _cache.has(file_name):
		var cached: AudioStream = _cache[file_name]
		return cached
	var path := SFX_DIR + file_name
	if not ResourceLoader.exists(path):
		return null
	var res := ResourceLoader.load(path)
	if res == null or not (res is AudioStream):
		return null
	var stream: AudioStream = res
	_cache[file_name] = stream
	return stream

# Returns a player that is not currently playing, falling back to the first
# one (overwriting it) if every player in the pool is busy.
func _free_sfx_player() -> AudioStreamPlayer:
	for p in _sfx_players:
		if not p.playing:
			return p
	return _sfx_players[0]

# ---------------------------------------------------------------- semantic sfx

func play_click() -> void:
	play_sfx("Click.wav")

func play_build() -> void:
	_play_random_variant("Build")

func play_bulldoze() -> void:
	_play_random_variant("Raze")

func play_error() -> void:
	play_sfx("WindowClose.wav")

func play_fire() -> void:
	_play_random_variant("Fire")

## Play a random numbered variant of a sound set (e.g. "Raze" -> Raze1/2/3),
## falling back to the un-numbered file. Keeps repeated actions from sounding
## identical, like the original game.
func _play_random_variant(base: String) -> void:
	var variants := _variants_for(base)
	if variants.is_empty():
		return
	play_sfx(variants[randi() % variants.size()])

## Public wrapper: play a random clip from a sound family by base name. Used by
## the contextual ambient system (TraficHigh, DirtTrack, IndustryLight, WindMill,
## TruckEngine, …). Handles numbered variants, gaps, and un-numbered single files.
func play_random_in_family(base: String) -> void:
	_play_random_variant(base)

func play_rocket_launch() -> void:
	play_sfx("RocketTakeoff1.wav")

func play_rocket_explosion() -> void:
	play_sfx("RocketExplosion1.wav")

## Play an ambient sound for a BuildingDefs id, if one is mapped. For ordinary
## buildings this picks a RANDOM variant from the set (so repeated clicks rotate
## through the different clips, like the original). For level-keyed buildings
## (market, coal power) the variant reflects `fill` (0..1) — empty/low/med/full.
## Unknown ids are ignored. `fill` < 0 means "unknown" → random/middle pick.
func play_building_sound(building_id: String, fill: float = -1.0) -> void:
	if BUILDING_SOUND_LEVELS.has(building_id):
		var levels: Array = BUILDING_SOUND_LEVELS[building_id]
		var idx: int
		if fill < 0.0:
			idx = randi() % levels.size()
		else:
			idx = clampi(int(clampf(fill, 0.0, 0.999) * levels.size()), 0, levels.size() - 1)
		play_sfx(levels[idx])
		return
	if not BUILDING_SOUND_SETS.has(building_id):
		return
	var variants := _variants_for(BUILDING_SOUND_SETS[building_id])
	if variants.is_empty():
		return
	play_sfx(variants[randi() % variants.size()])

## Discover (and cache) the numbered variants of a sound set, e.g. "Farm" ->
## ["Farm1.wav","Farm2.wav","Farm3.wav"]. Probing ResourceLoader.exists works in
## an exported build (where DirAccess can't list imported resources) and skips
## gaps such as CoalMine1/CoalMine3.
func _variants_for(base: String) -> Array:
	if _variant_cache.has(base):
		return _variant_cache[base]
	var out: Array = []
	for i in range(1, 9):
		var fn := "%s%d.wav" % [base, i]
		if ResourceLoader.exists(SFX_DIR + fn):
			out.append(fn)
	# Fall back to an un-numbered file (e.g. "Seagulls.wav") if no numbered ones.
	if out.is_empty() and ResourceLoader.exists(SFX_DIR + base + ".wav"):
		out.append(base + ".wav")
	_variant_cache[base] = out
	return out

# ---------------------------------------------------------------- music

func _scan_music() -> void:
	_music_tracks.clear()
	var found := {}   # path -> true (dedup)
	# 1) manifest (tracks.json) — this is how the bundled songs are found in an
	#    EXPORTED build, where DirAccess can't list imported .ogg resources.
	var mf := FileAccess.open(MUSIC_DIR + "tracks.json", FileAccess.READ)
	if mf != null:
		var data: Variant = JSON.parse_string(mf.get_as_text())
		mf.close()
		if data is Array:
			for f in data:
				var p: String = MUSIC_DIR + str(f)
				if ResourceLoader.exists(p):
					found[p] = true
	# 2) DirAccess scan — picks up files in the editor and any drop-in .ogg.
	var dir := DirAccess.open(MUSIC_DIR)
	if dir != null:
		for f in dir.get_files():
			if f.to_lower().ends_with(".ogg"):
				found[MUSIC_DIR + f] = true
	for p in found:
		_music_tracks.append(p)
	_music_tracks.sort()
	# A cheap shuffle: start the rotation at an arbitrary offset so successive
	# runs don't always begin with the same track.
	if _music_tracks.size() > 1:
		_music_idx = Time.get_ticks_msec() % _music_tracks.size()

## Begin (or restart) the looping music playlist.
func start_music() -> void:
	if _music_tracks.is_empty():
		return
	_music_active = true
	_play_current_track()

## Stop music playback. The playlist position is retained.
func stop_music() -> void:
	_music_active = false
	_music_player.stop()

func _play_current_track() -> void:
	if _music_tracks.is_empty():
		return
	var path := _music_tracks[_music_idx]
	if not ResourceLoader.exists(path):
		return
	var res := ResourceLoader.load(path)
	if res == null or not (res is AudioStream):
		return
	var stream: AudioStream = res
	_music_player.stream = stream
	_music_player.play()

func _on_music_finished() -> void:
	if not _music_active or _music_tracks.is_empty():
		return
	# Rotate to the next track, looping back to the start of the playlist.
	_music_idx = (_music_idx + 1) % _music_tracks.size()
	_play_current_track()

## --- track navigation (used by the Options screen) ---
func next_track() -> void:
	if _music_tracks.is_empty():
		return
	_music_idx = (_music_idx + 1) % _music_tracks.size()
	_music_active = true
	_play_current_track()

func prev_track() -> void:
	if _music_tracks.is_empty():
		return
	_music_idx = (_music_idx - 1 + _music_tracks.size()) % _music_tracks.size()
	_music_active = true
	_play_current_track()

func current_track_name() -> String:
	if _music_tracks.is_empty():
		return "(no music)"
	var path: String = _music_tracks[_music_idx]
	return path.get_file().get_basename()

## Track names from the bundled manifest, WITHOUT needing a live AudioManager
## (used by the main-menu Options, which has no audio instance).
static func bundled_track_names() -> Array:
	var out := []
	var mf := FileAccess.open(MUSIC_DIR + "tracks.json", FileAccess.READ)
	if mf != null:
		var data: Variant = JSON.parse_string(mf.get_as_text())
		mf.close()
		if data is Array:
			for f in data:
				out.append(str(f).get_basename())
	return out

## Display names of every track in the playlist (for a track picker).
func track_names() -> Array:
	var out := []
	for path in _music_tracks:
		out.append((path as String).get_file().get_basename())
	return out

func current_track_index() -> int:
	return _music_idx

func track_count() -> int:
	return _music_tracks.size()

## Jump to and play a specific track by playlist index.
func play_track(index: int) -> void:
	if index < 0 or index >= _music_tracks.size():
		return
	_music_idx = index
	_music_active = true
	_play_current_track()

## Pick a track appropriate to the tech level (early/mid/late), if music_by_tech.
func set_track_for_tech(tech_percent: float) -> void:
	if _music_tracks.is_empty():
		return
	var n := _music_tracks.size()
	var want: int = clampi(int(tech_percent / 100.0 * n), 0, n - 1)
	if want != _music_idx:
		_music_idx = want
		if _music_active:
			_play_current_track()

# ---------------------------------------------------------------- volume

func set_sfx_volume(db: float) -> void:
	for p in _sfx_players:
		p.volume_db = db

func set_music_volume(db: float) -> void:
	_music_player.volume_db = db

## Mute or unmute all audio (sfx + music) via the Master bus.
func set_muted(muted: bool) -> void:
	AudioServer.set_bus_mute(0, muted)
