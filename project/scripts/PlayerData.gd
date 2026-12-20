class_name PlayerData
extends RefCounted

const SAVE_PATH = "user://savedata.json"

static var music_enabled: bool = true
static var sound_enabled: bool = true
static var max_unlocked_level: int = 1
static var level_stars: Dictionary = {}
static var level_crystals: Dictionary = {}
static var level_scores: Dictionary = {}
static var _svrs_cache: Dictionary = {}
static var _texture_cache: Dictionary = {}

static func _load_svrs() -> Dictionary:
	if not _svrs_cache.is_empty():
		return _svrs_cache
	var gp = ProjectSettings.globalize_path("res://data/levelScore.json")
	if FileAccess.file_exists(gp):
		var f = FileAccess.open(gp, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary and parsed.has("svrs"):
				_svrs_cache = parsed["svrs"]
	return _svrs_cache

static func compute_level_score(lvl_id: int, stars: int, crystal_value: int, seconds: float) -> int:
	var svrs := _load_svrs()
	var ref_key := str(clampi(lvl_id, 1, 30))
	var reference := float(svrs.get(ref_key, 10.0))
	if reference <= 0.0001:
		reference = 10.0
	var s := clampi(stars, 0, 3)
	var ratio: float = float(s + 1) * reference / maxf(seconds, 0.1) if seconds > 0.0 else 2.0
	ratio = maxf(ratio, 0.0)
	if ratio > 1.0:
		ratio = 2.0 - 1.0 / ratio
	return int((200.0 * ratio + 100.0 * float(s) + 3.0 * float(max(0, crystal_value))) * 100.0)

static func get_texture(path: String) -> Texture2D:
	if _texture_cache.has(path):
		return _texture_cache[path]

	# Direct image file loader fallback (works without .import)
	var gp = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(gp):
		var img = Image.load_from_file(gp)
		if img:
			var tex = ImageTexture.create_from_image(img)
			_texture_cache[path] = tex
			return tex

	# Standard loader fallback if available
	if ResourceLoader.exists(path):
		var res = ResourceLoader.load(path)
		if res is Texture2D:
			_texture_cache[path] = res
			return res

	return null

static func load_data() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		# Unlock all 60 levels so players can access all stages
		max_unlocked_level = 60
		save_data()
		return

	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return
	var text = file.get_as_text()
	var json = JSON.new()
	if json.parse(text) == OK and json.data is Dictionary:
		var d = json.data
		music_enabled = d.get("music_enabled", true)
		sound_enabled = d.get("sound_enabled", true)
		max_unlocked_level = max(60, int(d.get("max_unlocked_level", 60)))
		level_stars = d.get("level_stars", {})
		level_crystals = d.get("level_crystals", {})
		level_scores = d.get("level_scores", {})

static func save_data() -> void:
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not file:
		return
	var d = {
		"music_enabled": music_enabled,
		"sound_enabled": sound_enabled,
		"max_unlocked_level": max_unlocked_level,
		"level_stars": level_stars,
		"level_crystals": level_crystals,
		"level_scores": level_scores
	}
	file.store_string(JSON.stringify(d, "\t"))

static func is_level_unlocked(lvl_id: int) -> bool:
	return lvl_id <= max_unlocked_level

static func record_level_clear(lvl_id: int, stars: int, crystals: int, score: int = 0) -> bool:
	var key := str(lvl_id)
	var prev_stars = int(level_stars.get(key, 0))
	if stars > prev_stars:
		level_stars[key] = stars

	var prev_c = int(level_crystals.get(key, 0))
	if crystals > prev_c:
		level_crystals[key] = crystals

	var prev_score: int = int(level_scores.get(key, 0))
	var is_new_record: bool = score > prev_score
	if is_new_record:
		level_scores[key] = score

	if lvl_id >= max_unlocked_level and max_unlocked_level < 60:
		max_unlocked_level = lvl_id + 1

	save_data()
	return is_new_record

static func reset_progress() -> void:
	level_stars.clear()
	level_crystals.clear()
	level_scores.clear()
	max_unlocked_level = 60
	save_data()
