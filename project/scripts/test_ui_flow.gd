extends SceneTree

const PlayerData = preload("res://scripts/PlayerData.gd")

func _init() -> void:
	print("--- Starting UI & State Machine Verification Test ---")
	var main_scene = load("res://scenes/Main.tscn")
	if not main_scene:
		printerr("FAILED to load Main.tscn")
		quit(1)
		return

	var main = main_scene.instantiate()
	root.add_child(main)
	for f in range(5):
		await process_frame

	print("[1] Verifying Initial State: TITLE")
	if main.current_state != main.GameState.TITLE:
		printerr("FAIL: Initial state is not TITLE")
		quit(1)
		return
	if not main.main_menu.visible:
		printerr("FAIL: MainMenu is not visible")
		quit(1)
		return
	if main.level_select.visible or main.hud.visible or main.pause_menu.visible or main.victory_screen.visible:
		printerr("FAIL: In-game UI visible during TITLE")
		quit(1)
		return
	print(" -> PASS: Initial TITLE state verified")

	print("[2] Testing Transition: MainMenu -> LevelSelect")
	main._on_main_menu_level_select()
	for f in range(3):
		await process_frame
	if main.current_state != main.GameState.LEVEL_SELECT or not main.level_select.visible:
		printerr("FAIL: Failed to transition to LevelSelect")
		quit(1)
		return
	var grid_count = main.level_select.grid_container.get_child_count()
	if grid_count != 15:
		printerr("FAIL: Expected 15 level cells in LevelSelect, got %d" % grid_count)
		quit(1)
		return
	print(" -> PASS: LevelSelect screen loaded with 15 buttons")

	print("[3] Testing Stage Navigation: Stage 1 -> Stage 2 -> Stage 1")
	main.level_select._on_next_stage()
	if main.level_select.current_stage != 2:
		printerr("FAIL: Next stage failed")
		quit(1)
		return
	main.level_select._on_prev_stage()
	if main.level_select.current_stage != 1:
		printerr("FAIL: Prev stage failed")
		quit(1)
		return
	print(" -> PASS: Stage navigation functioning")

	print("[4] Testing Transition: LevelSelect -> Start Level 1")
	main.level_select.level_selected.emit(1)
	for f in range(5):
		await process_frame
	if main.dialogue_box and main.dialogue_box.visible:
		main.dialogue_box._on_skip_pressed()
	for f in range(5):
		await process_frame
	if main.current_state != main.GameState.PLAYING or not main.hud.visible:
		printerr("FAIL: Failed to transition to PLAYING")
		quit(1)
		return
	if main.current_level != 1:
		printerr("FAIL: Current level is not 1")
		quit(1)
		return
	print(" -> PASS: Level 1 loaded into PLAYING state with HUD")

	print("[5] Testing Pause and Resume")
	main._on_open_pause_menu()
	if not main.get_tree().paused or not main.pause_menu.visible:
		printerr("FAIL: Game not paused or PauseMenu not shown")
		quit(1)
		return
	main._on_resume_game()
	if main.get_tree().paused or main.pause_menu.visible:
		printerr("FAIL: Game not resumed or PauseMenu still visible")
		quit(1)
		return
	print(" -> PASS: Pause and Resume working properly")

	print("[6] Testing Moon Reach (Level Finish & Freeze)")
	main._on_role_reached_moon()
	for f in range(5):
		await process_frame
	if not main.is_victory:
		printerr("FAIL: is_victory is not true")
		quit(1)
		return
	if main.level_loader.player_instance and not main.level_loader.player_instance.freeze:
		printerr("FAIL: Player should be frozen upon winning")
		quit(1)
		return

	# Wait through on_win delays and skip dialogues until VictoryScreen appears (up to 4 seconds)
	for step in range(240):
		if main.dialogue_box and main.dialogue_box.visible:
			main.dialogue_box._on_skip_pressed()
		if main.victory_screen and main.victory_screen.visible:
			break
		await physics_frame

	if main.level_loader.player_instance:
		if not main.level_loader.player_instance.freeze or main.level_loader.player_instance.input_enabled:
			printerr("FAIL: Player was unfrozen during/after on_win sequence")
			quit(1)
			return

	if not main.victory_screen.visible:
		printerr("FAIL: VictoryScreen is not visible")
		quit(1)
		return
	print(" -> PASS: Level finished, player frozen, victory screen displayed")

	print("[7] Testing Options Menu")
	main._on_open_options()
	if not main.options_menu.visible:
		printerr("FAIL: OptionsMenu not visible")
		quit(1)
		return
	var initial_music = PlayerData.music_enabled
	main.options_menu._on_toggle_music()
	if PlayerData.music_enabled == initial_music:
		printerr("FAIL: Music toggle did not change setting")
		quit(1)
		return
	main.options_menu._on_toggle_music() # revert
	main.options_menu._on_back()
	if main.options_menu.visible:
		printerr("FAIL: OptionsMenu did not dismiss on back")
		quit(1)
		return
	print(" -> PASS: OptionsMenu toggles and dismisses cleanly")

	print("\n========================================================")
	print(">>> ALL UI, MENU & LEVEL FREEZE TESTS PASSED (7/7)! <<<")
	print("========================================================")
	quit(0)
