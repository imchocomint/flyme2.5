extends SceneTree

const PlayerData = preload("res://scripts/PlayerData.gd")

func _init() -> void:
	print("==================================================")
	print("  Testing All 60 Levels in FlyMe2TheMoon (Godot)  ")
	print("==================================================")

	var main_scene = load("res://scenes/Main.tscn")
	if not main_scene:
		printerr("FAILED to load Main.tscn")
		quit(1)
		return

	var main = main_scene.instantiate()
	root.add_child(main)
	for f in range(5):
		await process_frame

	var loader = main.level_loader
	if not loader:
		printerr("FAILED: level_loader not found in Main")
		quit(1)
		return

	var total_levels = 60
	var success_count = 0
	var total_dynamic_objs = 0

	for lvl_id in range(1, total_levels + 1):
		print("Testing level %d..." % lvl_id)
		loader.load_level(lvl_id)
		for f in range(2):
			await process_frame

		# Verify player spawned
		if not loader.player_instance or not is_instance_valid(loader.player_instance):
			printerr("FAIL: Player not spawned in Level %d" % lvl_id)
			quit(1)
			return

		# Verify moon exists
		var has_moon = false
		for child in loader.layer_dynamic.get_children():
			if child.name == "Moon":
				has_moon = true
				break
		if not has_moon:
			printerr("FAIL: Moon goal not found in Level %d" % lvl_id)
			quit(1)
			return

		var dyn_count = loader.layer_dynamic.get_child_count()
		var item_count = loader.layer_items.get_child_count()
		var static_count = loader.layer_static.get_child_count()
		total_dynamic_objs += dyn_count

		if lvl_id % 5 == 0 or lvl_id in [31, 36, 45, 46, 60]:
			print("  [+] Level %02d loaded: Suite=%d, Statics=%d, Dynamics=%d, Items=%d" % [
				lvl_id, loader.suite_id, static_count, dyn_count, item_count
			])

		success_count += 1

	print("\n--- Testing Dialogue Sequences for Levels 31-60 ---")
	var story_levels = [31, 36, 39, 42, 43, 44, 45, 48, 52, 55, 60]
	for slvl in story_levels:
		main.start_level(slvl)
		for f in range(3):
			await process_frame

		# If intro dialogue is playing, skip it
		if main.dialogue_box and main.dialogue_box.visible:
			main.dialogue_box._on_skip_pressed()
			for f in range(2):
				await process_frame

		# Reach moon to trigger on_win dialogue
		main._on_role_reached_moon()
		for f in range(3):
			await process_frame
		if main.dialogue_box and main.dialogue_box.visible:
			main.dialogue_box._on_skip_pressed()
			for f in range(2):
				await process_frame

		if not main.victory_screen or not main.victory_screen.visible:
			printerr("FAIL: VictoryScreen not shown for story level %d" % slvl)
			quit(1)
			return
		print("  [+] Story level %02d dialogue & victory passed" % slvl)

	print("\n==================================================")
	print(">>> ALL 60 LEVELS LOADED & VERIFIED SUCCESSFULLY! <<<")
	print("    Total levels: %d / %d" % [success_count, total_levels])
	print("    Total dynamic entities tested: %d" % total_dynamic_objs)
	print("==================================================")
	quit(0)
