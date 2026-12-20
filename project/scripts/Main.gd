extends Node2D

const PlayerData = preload("res://scripts/PlayerData.gd")

enum GameState { TITLE, LEVEL_SELECT, PLAYING, OPTIONS }

@onready var level_loader: Node2D = $CocosLevel
@onready var main_menu: CanvasLayer = $MainMenu
@onready var level_select: CanvasLayer = $LevelSelect
@onready var hud: CanvasLayer = $InGameHUD
@onready var pause_menu: CanvasLayer = $PauseMenu
@onready var victory_screen: CanvasLayer = $VictoryScreen
@onready var options_menu: CanvasLayer = $OptionsMenu
@onready var dialogue_box: CanvasLayer = $DialogueBox
@onready var audio_music: AudioStreamPlayer = $AudioStreamPlayer

var current_state: GameState = GameState.TITLE
var current_level: int = 1
var stars_collected: int = 0
var crystals_collected: int = 0
var large_crystals: int = 0
var small_crystals: int = 0
var level_elapsed: float = 0.0
var level_select_data: Dictionary = {}
var current_bgm_path: String = ""

var is_running_script: bool = false
var is_script_skipped: bool = false
var is_victory: bool = false
var is_level_dead: bool = false
var script_run_id: int = 0
var current_script_data: Dictionary = {}

func _ready() -> void:
	PlayerData.load_data()

	if not check_assets_installed():
		show_missing_assets_ui()
		return

	load_level_select_data()
	_connect_signals()

	# Start on Title Screen
	change_state(GameState.TITLE)

func _connect_signals() -> void:
	if level_loader:
		level_loader.level_loaded.connect(_on_level_loaded)
		level_loader.role_reached_moon.connect(_on_role_reached_moon)
		level_loader.item_collected.connect(_on_item_collected)
		level_loader.role_died.connect(_on_role_died)

	if main_menu:
		main_menu.play_pressed.connect(_on_main_menu_play)
		main_menu.level_select_pressed.connect(_on_main_menu_level_select)
		main_menu.options_pressed.connect(_on_open_options)

	if level_select:
		level_select.level_selected.connect(_on_level_picked)
		level_select.back_pressed.connect(func(): change_state(GameState.TITLE))

	if hud:
		hud.pause_pressed.connect(_on_open_pause_menu)

	if pause_menu:
		pause_menu.resume_pressed.connect(_on_resume_game)
		pause_menu.restart_pressed.connect(_on_restart_level)
		pause_menu.level_select_pressed.connect(func():
			pause_menu.visible = false
			get_tree().paused = false
			change_state(GameState.LEVEL_SELECT)
		)
		pause_menu.main_menu_pressed.connect(func():
			pause_menu.visible = false
			get_tree().paused = false
			change_state(GameState.TITLE)
		)

	if victory_screen:
		victory_screen.next_level_pressed.connect(_on_victory_next_level)
		victory_screen.retry_pressed.connect(_on_restart_level)
		victory_screen.level_select_pressed.connect(func():
			victory_screen.visible = false
			change_state(GameState.LEVEL_SELECT)
		)

	if options_menu:
		options_menu.back_pressed.connect(func():
			options_menu.visible = false
		)
		options_menu.music_toggled.connect(func(enabled: bool):
			if not enabled:
				if audio_music:
					audio_music.stop()
			else:
				if current_state == GameState.TITLE or current_state == GameState.LEVEL_SELECT:
					play_menu_bgm()
				elif current_state == GameState.PLAYING:
					play_bgm_for_level(current_level)
		)
		if options_menu.has_signal("credits_opened"):
			options_menu.credits_opened.connect(func(is_open: bool):
				if is_open:
					play_bgm("res://assets/audio/MoonTrip.wav")
				else:
					play_menu_bgm()
			)

func _process(delta: float) -> void:
	if current_state == GameState.PLAYING and not is_victory and not is_level_dead:
		if not get_tree().paused and (not dialogue_box or not dialogue_box.is_active):
			level_elapsed += delta
			if hud and hud.has_method("set_elapsed"):
				hud.set_elapsed(level_elapsed)

func play_menu_bgm() -> void:
	if FileAccess.file_exists(ProjectSettings.globalize_path("res://assets/audio/SkyTunnel.wav")):
		play_bgm("res://assets/audio/SkyTunnel.wav")
	else:
		play_bgm("res://assets/audio/MoonTrip.wav")

func change_state(new_state: GameState) -> void:
	current_state = new_state
	script_run_id += 1
	is_running_script = false
	is_script_skipped = true

	match current_state:
		GameState.TITLE:
			if main_menu:
				main_menu.visible = true
			if level_select:
				level_select.visible = false
			if hud:
				hud.visible = false
			if pause_menu:
				pause_menu.visible = false
			if victory_screen:
				victory_screen.visible = false
			if options_menu:
				options_menu.visible = false
			if dialogue_box:
				dialogue_box.visible = false
			if level_loader:
				level_loader.clear_level()
			play_menu_bgm()

		GameState.LEVEL_SELECT:
			if main_menu:
				main_menu.visible = false
			if level_select:
				level_select.visible = true
				level_select.refresh_ui()
			if hud:
				hud.visible = false
			if pause_menu:
				pause_menu.visible = false
			if victory_screen:
				victory_screen.visible = false
			if options_menu:
				options_menu.visible = false
			if dialogue_box:
				dialogue_box.visible = false
			if level_loader:
				level_loader.clear_level()
			play_menu_bgm()

		GameState.PLAYING:
			if main_menu:
				main_menu.visible = false
			if level_select:
				level_select.visible = false
			if hud:
				hud.visible = true
			if pause_menu:
				pause_menu.visible = false
			if victory_screen:
				victory_screen.visible = false
			if options_menu:
				options_menu.visible = false
			get_tree().paused = false

func _unhandled_input(event: InputEvent) -> void:
	if current_state == GameState.PLAYING and not is_victory:
		if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or event.keycode == KEY_P)):
			get_viewport().set_input_as_handled()
			_on_open_pause_menu()

func _on_main_menu_play() -> void:
	# Resume playing from the player's highest unlocked level
	var target_lvl = PlayerData.max_unlocked_level
	if target_lvl > 60:
		target_lvl = 60
	start_level(target_lvl)

func _on_main_menu_level_select() -> void:
	change_state(GameState.LEVEL_SELECT)

func _on_open_options() -> void:
	if options_menu:
		options_menu.visible = true
		options_menu.refresh_buttons()

func _on_level_picked(lvl: int) -> void:
	start_level(lvl)

func start_level(lvl: int) -> void:
	current_level = lvl
	change_state(GameState.PLAYING)
	if level_loader:
		level_loader.load_level(current_level)

func _on_open_pause_menu() -> void:
	if is_victory or (pause_menu and pause_menu.visible):
		return
	get_tree().paused = true
	if pause_menu:
		pause_menu.visible = true

func _on_resume_game() -> void:
	if pause_menu:
		pause_menu.visible = false
	get_tree().paused = false

func _on_restart_level() -> void:
	if pause_menu:
		pause_menu.visible = false
	if victory_screen:
		victory_screen.visible = false
	get_tree().paused = false
	if level_loader:
		level_loader.load_level(current_level)

func _on_victory_next_level() -> void:
	if victory_screen:
		victory_screen.visible = false
	if current_level < 60:
		current_level += 1
		if level_loader:
			level_loader.load_level(current_level)
	else:
		change_state(GameState.LEVEL_SELECT)

func check_assets_installed() -> bool:
	return FileAccess.file_exists("res://data/levels/Level_001.xml") and FileAccess.file_exists("res://data/edge_data.json")

func load_level_select_data() -> void:
	var path = "res://data/LevelSelectData.json"
	var gp = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(gp):
		var f = FileAccess.open(gp, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary and parsed.has("levels"):
				level_select_data = parsed["levels"]

func play_bgm(track_path: String) -> void:
	if not audio_music:
		return
	if not PlayerData.music_enabled:
		audio_music.stop()
		return
	if current_bgm_path == track_path and audio_music.playing:
		return

	current_bgm_path = track_path
	var gp = ProjectSettings.globalize_path(track_path)
	if FileAccess.file_exists(gp):
		var stream = load(track_path)
		if stream:
			if stream is AudioStreamWAV:
				stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
			audio_music.stream = stream
			audio_music.volume_db = -6.0
			audio_music.play()

func play_bgm_for_level(lvl_id: int) -> void:
	# Original -[Game nameMusic] (level_music.h): levels 1..3 use SymphonyofRush;
	# remaining levels follow suite_id (1=LifeforSpeed, 2=Hectic, 3=SpiralofAdventure, 4=SymphonyofRush)
	var track_name := "SymphonyofRush"
	if lvl_id >= 4:
		var suite: int = int(level_loader.suite_id) if level_loader else 3
		match suite:
			1:
				track_name = "LifeforSpeed"
			2:
				track_name = "Hectic"
			3:
				track_name = "SpiralofAdventure"
			_:
				track_name = "SymphonyofRush"

	play_bgm("res://assets/audio/%s.wav" % track_name)

func show_missing_assets_ui() -> void:
	var panel = PanelContainer.new()
	panel.name = "MissingDataPanel"
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)

	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.add_child(center)

	var card = PanelContainer.new()
	card.custom_minimum_size = Vector2(440, 260)
	center.add_child(card)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 16)
	card.add_child(vbox)

	var title = Label.new()
	title.text = "Original Game Data Missing"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	var desc = Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.text = "FlyMe2TheMoon proprietary assets are not bundled due to copyright.\n\nTo play:\n1. Drop 'Fly2theMoon.ipa' (or extracted app files) into 'game_data/'.\n2. Run 'setup_game_data.bat'.\n3. Click 'Retry' below."
	vbox.add_child(desc)

	var hbox = HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 20)
	vbox.add_child(hbox)

	var btn_retry = Button.new()
	btn_retry.text = " Retry / Reload "
	btn_retry.pressed.connect(func():
		if check_assets_installed():
			get_tree().reload_current_scene()
		else:
			desc.text = "[!] Game data is still not found.\nPlease run setup_game_data.bat first!"
	)
	hbox.add_child(btn_retry)

	add_child(panel)

func _on_level_loaded(lvl_id: int) -> void:
	current_level = lvl_id
	is_victory = false
	is_level_dead = false
	stars_collected = 0
	crystals_collected = 0
	large_crystals = 0
	small_crystals = 0
	level_elapsed = 0.0
	update_hud()
	if hud and hud.has_method("set_elapsed"):
		hud.set_elapsed(0.0)

	if victory_screen:
		victory_screen.visible = false
	if pause_menu:
		pause_menu.visible = false

	# Play background music corresponding to level type
	play_bgm_for_level(lvl_id)

	# Load and run opening cutscene / dialogue script
	load_and_run_script(lvl_id)

func load_and_run_script(lvl_id: int) -> void:
	current_script_data = {}
	is_script_skipped = false

	var script_path = "res://data/levels/Level_%03d_script.json" % lvl_id
	var gp = ProjectSettings.globalize_path(script_path)
	if FileAccess.file_exists(gp):
		var f = FileAccess.open(gp, FileAccess.READ)
		if f:
			var parsed = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				current_script_data = parsed
				if current_script_data.has("intro") and current_script_data["intro"].size() > 0:
					run_script_sequence(current_script_data["intro"])

func run_script_sequence(events: Array) -> void:
	script_run_id += 1
	var my_run := script_run_id
	is_running_script = true
	is_script_skipped = false
	if dialogue_box:
		dialogue_box.reset_skip()

	for ev in events:
		if my_run != script_run_id or not is_running_script or is_script_skipped:
			break

		var type = ev.get("type", "")
		match type:
			"input":
				var enabled = ev.get("enabled", true)
				if enabled and is_victory:
					continue
				if level_loader and level_loader.player_instance:
					level_loader.player_instance.set_input_enabled(enabled)

			"dialog":
				var key = ev.get("key", "")
				var face = ev.get("face", "facePutong")
				var min_t = ev.get("min_time", 0.0)
				var fix_t = ev.get("fixed_time", 0.0)
				if dialogue_box:
					dialogue_box.show_dialogue(key, face, min_t, fix_t)
					var skipped = await dialogue_box.dialogue_finished
					if my_run != script_run_id:
						return
					if skipped:
						is_script_skipped = true
						break

			"delay":
				var sec = ev.get("seconds", 1.0)
				await get_tree().create_timer(sec).timeout
				if my_run != script_run_id:
					return

			"sound":
				var sfx_id = str(ev.get("id", ""))
				if current_level == 31 and sfx_id == "53":
					sfx_id = "55-2"
				play_sfx("res://assets/audio/%s.wav" % sfx_id)

			"camera_pos":
				var tx = ev.get("x", 0.0)
				var ty = ev.get("y", 0.0)
				if level_loader and level_loader.player_instance and not is_victory:
					var gy = level_loader.map_height - ty
					level_loader.player_instance.pan_camera_to(Vector2(tx, gy), 1.2)

			"camera_role":
				if level_loader and level_loader.player_instance and not is_victory:
					level_loader.player_instance.reset_camera_to_player(0.8)

			"role_look":
				if level_loader and level_loader.player_instance and not is_victory:
					level_loader.player_instance.play_look_around()

	if my_run != script_run_id:
		return

	# Clean up after script sequence
	if is_script_skipped or (dialogue_box and not dialogue_box.is_active):
		if dialogue_box:
			dialogue_box.visible = false
		if level_loader and level_loader.player_instance and not is_victory:
			level_loader.player_instance.reset_camera_to_player(0.2)
			level_loader.player_instance.set_input_enabled(true)
	is_running_script = false

func _on_item_collected(item_type: int, _pos: Vector2) -> void:
	if item_type == 3: # Star
		stars_collected += 1
		var p33 := "res://assets/audio/33-6.wav"
		play_sfx(p33 if ResourceLoader.exists(p33) else "res://assets/audio/45-1.wav")
	elif item_type == 5: # Large crystal (+5)
		large_crystals += 1
		crystals_collected += 5
		play_sfx("res://assets/audio/44-1.wav")
	elif item_type == 4: # Small crystal (+1)
		small_crystals += 1
		crystals_collected += 1
		play_sfx("res://assets/audio/44-1.wav")
	update_hud()

func _on_role_reached_moon() -> void:
	if is_victory:
		return
	is_victory = true

	# Stop any pending intro/previous sequence
	script_run_id += 1
	is_running_script = false
	if dialogue_box:
		dialogue_box.is_active = false
		dialogue_box.visible = false

	# 1. Immediately freeze everything in place and disable player input
	if level_loader:
		level_loader.freeze_level()
	play_sfx("res://assets/audio/70-2.wav")

	# 2. Run on_win dialogue/cutscene if present
	if current_script_data.has("on_win") and current_script_data["on_win"].size() > 0:
		await run_script_sequence(current_script_data["on_win"])
		# Re-ensure level stays completely frozen after cutscene
		if level_loader:
			level_loader.freeze_level()

	# 3. Record actual stars earned (0..3) and authentic ScoreUtils score
	var stars_earned := clampi(stars_collected, 0, 3)
	var score := PlayerData.compute_level_score(current_level, stars_earned, crystals_collected, level_elapsed)
	var is_new_record := PlayerData.record_level_clear(current_level, stars_earned, crystals_collected, score)

	# 4. Display Victory Screen
	if victory_screen:
		if victory_screen.has_method("display_full_result"):
			victory_screen.display_full_result(current_level, stars_earned, large_crystals, small_crystals, level_elapsed, score, is_new_record)
		else:
			victory_screen.display_result(current_level, stars_earned, crystals_collected)
		victory_screen.visible = true

func _on_role_died() -> void:
	if is_victory or is_level_dead:
		return
	is_level_dead = true
	play_sfx("res://assets/audio/51-2.wav")
	if current_script_data.has("on_die") and current_script_data["on_die"].size() > 0:
		await run_script_sequence(current_script_data["on_die"])

	var my_lvl := current_level
	get_tree().create_timer(1.2).timeout.connect(func():
		if level_loader and not is_victory and is_level_dead and current_state == GameState.PLAYING and current_level == my_lvl:
			level_loader.load_level(current_level)
	)

func update_hud() -> void:
	if hud:
		hud.set_level(current_level)
		hud.set_stars(stars_collected)
		hud.set_crystals(crystals_collected)

func play_sfx(path: String) -> void:
	if not PlayerData.sound_enabled:
		return
	if ResourceLoader.exists(path):
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load(path)
		sfx.volume_db = -2.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()
