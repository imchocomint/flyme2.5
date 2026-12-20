extends CanvasLayer

const PlayerData = preload("res://scripts/PlayerData.gd")

signal level_selected(lvl_id: int)
signal back_pressed

var current_stage: int = 1
var selected_level: int = 1
const TOTAL_STAGES: int = 4
const LEVELS_PER_STAGE: int = 15

@onready var bg: TextureRect = $Background
@onready var lines_layer: Control = $LinesLayer
@onready var grid_container: Control = $ConstellationMap
@onready var tex_stage_header: TextureRect = $StageTexture
@onready var label_selected_info: Label = $LevelInfoPanel/LabelSelectedInfo
@onready var info_panel_bg: TextureRect = $LevelInfoPanel
@onready var label_total_stars: Label = $LabelTotalStars
@onready var btn_prev_stage: TextureButton = $BtnPrevStage
@onready var btn_next_stage: TextureButton = $BtnNextStage
@onready var btn_start: TextureButton = $BtnStart
@onready var btn_back: TextureButton = $BtnBack

var select_data: Dictionary = {}
var stage_textures: Array[Texture2D] = []
var tex_level_up: Texture2D
var tex_level_down: Texture2D
var tex_level_lock: Texture2D
var tex_ring: Texture2D
var tex_line: Texture2D
var tex_turn_up: Texture2D
var tex_turn_down: Texture2D
var tex_start_up: Texture2D
var tex_start_down: Texture2D
var tex_back_up: Texture2D
var tex_back_down: Texture2D
var mode_points: Dictionary = {}
var mode_stars_up: Dictionary = {}
var mode_stars_grey: Dictionary = {}

func _ready() -> void:
	load_resources()

	if bg:
		bg.texture = PlayerData.get_texture("res://assets/sprites/ui/cg3.png")
		if not bg.texture:
			bg.texture = PlayerData.get_texture("res://assets/sprites/ui/mainBg2-hd.png")
	if info_panel_bg:
		info_panel_bg.texture = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/levelPanel.png")

	if btn_prev_stage:
		btn_prev_stage.texture_normal = tex_turn_up
		btn_prev_stage.texture_pressed = tex_turn_down
		btn_prev_stage.pressed.connect(_on_prev_stage)

	if btn_next_stage:
		btn_next_stage.texture_normal = tex_turn_up
		btn_next_stage.texture_pressed = tex_turn_down
		btn_next_stage.pressed.connect(_on_next_stage)

	if btn_start:
		btn_start.texture_normal = tex_start_up
		btn_start.texture_pressed = tex_start_down
		btn_start.pressed.connect(_on_start_pressed)

	if btn_back:
		btn_back.texture_normal = tex_back_up
		btn_back.texture_pressed = tex_back_down
		btn_back.pressed.connect(_on_back_pressed)

	refresh_ui()

func load_resources() -> void:
	var gp = ProjectSettings.globalize_path("res://data/LevelSelectData.json")
	if FileAccess.file_exists(gp):
		var f = FileAccess.open(gp, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				select_data = parsed

	stage_textures.clear()
	for i in range(1, TOTAL_STAGES + 1):
		stage_textures.append(PlayerData.get_texture("res://assets/sprites/ui/lvlSel/stage%d.png" % i))
	tex_level_up = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/levelBtnUp.png")
	tex_level_down = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/levelBtnDown.png")
	tex_level_lock = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/levelBtnLock.png")
	tex_ring = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/levelBtnRing.png")
	tex_line = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/starLine.png")
	tex_turn_up = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/turnBtnUp.png")
	tex_turn_down = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/turnBtnDown.png")
	tex_start_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/start_up.png")
	tex_start_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/start_down.png")
	tex_back_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/back_up.png")
	tex_back_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/back_down.png")

	var mode_map := {1: "P", 2: "Y", 3: "O", 4: "G"}
	for m in mode_map:
		var code: String = mode_map[m]
		mode_points[m] = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/point%s.png" % code)
		mode_stars_up[m] = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/starUp%s.png" % code)
		mode_stars_grey[m] = PlayerData.get_texture("res://assets/sprites/ui/lvlSel/starGrey%s.png" % code)

func refresh_ui() -> void:
	if tex_stage_header and current_stage - 1 < stage_textures.size():
		tex_stage_header.texture = stage_textures[current_stage - 1]

	if btn_prev_stage:
		btn_prev_stage.visible = (current_stage > 1)
	if btn_next_stage:
		btn_next_stage.visible = (current_stage < TOTAL_STAGES)

	var total_stars: int = 0
	for k in PlayerData.level_stars:
		total_stars += int(PlayerData.level_stars[k])
	if label_total_stars:
		label_total_stars.text = "★ %d / 180" % total_stars

	var start_lvl := (current_stage - 1) * LEVELS_PER_STAGE + 1
	var end_lvl := current_stage * LEVELS_PER_STAGE
	if selected_level < start_lvl or selected_level > end_lvl:
		selected_level = start_lvl

	_update_selected_info()

	if lines_layer:
		for ch in lines_layer.get_children():
			ch.queue_free()
		var levels_dict: Dictionary = select_data.get("levels", {})
		var conns: Array = select_data.get("connections", {}).get(str(current_stage), [])
		for edge in conns:
			if edge is Array and edge.size() >= 2:
				var a_key := str(int(edge[0]))
				var b_key := str(int(edge[1]))
				if levels_dict.has(a_key) and levels_dict.has(b_key):
					var p1 := Vector2(float(levels_dict[a_key][0]) * 0.5, float(levels_dict[a_key][1]) * 0.5)
					var p2 := Vector2(float(levels_dict[b_key][0]) * 0.5, float(levels_dict[b_key][1]) * 0.5)
					_add_constellation_line(p1, p2)

	if not grid_container:
		return
	for child in grid_container.get_children():
		child.queue_free()

	for lvl in range(start_lvl, end_lvl + 1):
		var node := _create_constellation_node(lvl)
		grid_container.add_child(node)

func _add_constellation_line(p1: Vector2, p2: Vector2) -> void:
	var diff := p2 - p1
	var dist := diff.length()
	if dist < 1.0:
		return
	var line := TextureRect.new()
	line.texture = tex_line
	line.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	line.stretch_mode = TextureRect.STRETCH_SCALE
	line.size = Vector2(dist, 5.0)
	line.pivot_offset = Vector2(0.0, 2.5)
	line.position = p1 - Vector2(0.0, 2.5)
	line.rotation = diff.angle()
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines_layer.add_child(line)

func _create_constellation_node(lvl: int) -> Control:
	var levels_dict: Dictionary = select_data.get("levels", {})
	var pos := Vector2(100.0 + float((lvl - 1) % 5) * 110.0, 120.0 + float(((lvl - 1) % 15) / 5) * 140.0)
	var mode := 4
	if levels_dict.has(str(lvl)):
		var arr: Array = levels_dict[str(lvl)]
		pos = Vector2(float(arr[0]) * 0.5, float(arr[1]) * 0.5)
		if arr.size() >= 3:
			mode = int(arr[2])

	var is_unlocked := PlayerData.is_level_unlocked(lvl)
	var stars := int(PlayerData.level_stars.get(str(lvl), 0))

	var root := Control.new()
	root.position = pos
	root.size = Vector2(1, 1)

	if lvl == selected_level and tex_ring:
		var ring := TextureRect.new()
		ring.texture = tex_ring
		ring.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ring.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ring.size = Vector2(72, 72)
		ring.position = Vector2(-36, -36)
		ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(ring)

	var dot := TextureRect.new()
	dot.texture = mode_points.get(mode, mode_points.get(4))
	dot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dot.size = Vector2(20, 20)
	dot.position = Vector2(-10, -10)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(dot)

	var btn := TextureButton.new()
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_SCALE
	btn.size = Vector2(92, 50)
	btn.position = Vector2(-46, -62)

	if is_unlocked:
		btn.texture_normal = tex_level_up
		btn.texture_pressed = tex_level_down
		var stars_row := HBoxContainer.new()
		stars_row.alignment = BoxContainer.ALIGNMENT_CENTER
		stars_row.add_theme_constant_override("separation", 2)
		stars_row.position = Vector2(8, 7)
		stars_row.size = Vector2(76, 26)
		stars_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for s in range(3):
			var st := TextureRect.new()
			st.custom_minimum_size = Vector2(22, 22)
			st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			st.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			st.texture = mode_stars_up.get(mode) if s < stars else mode_stars_grey.get(mode)
			stars_row.add_child(st)
		btn.add_child(stars_row)

		var num_lbl := Label.new()
		num_lbl.text = "%d" % lvl
		num_lbl.position = Vector2(0, 32)
		num_lbl.size = Vector2(92, 16)
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.add_theme_font_size_override("font_size", 11)
		num_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(num_lbl)

		btn.pressed.connect(func():
			_play_click_sfx()
			if selected_level == lvl:
				level_selected.emit(lvl)
			else:
				selected_level = lvl
				refresh_ui()
		)
	else:
		btn.texture_normal = tex_level_lock
		btn.size = Vector2(44, 56)
		btn.position = Vector2(-22, -62)

	root.add_child(btn)
	return root

func _update_selected_info() -> void:
	if not label_selected_info:
		return
	var best_score := int(PlayerData.level_scores.get(str(selected_level), 0))
	label_selected_info.text = "Level %d    Highscore: %d" % [selected_level, best_score]

func _on_start_pressed() -> void:
	if PlayerData.is_level_unlocked(selected_level):
		_play_click_sfx()
		level_selected.emit(selected_level)

func _on_prev_stage() -> void:
	if current_stage > 1:
		_play_click_sfx()
		current_stage -= 1
		refresh_ui()

func _on_next_stage() -> void:
	if current_stage < TOTAL_STAGES:
		_play_click_sfx()
		current_stage += 1
		refresh_ui()

func _on_back_pressed() -> void:
	_play_click_sfx()
	back_pressed.emit()

func _play_click_sfx() -> void:
	if PlayerData.sound_enabled:
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load("res://assets/audio/7-4.wav")
		sfx.volume_db = -2.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()
