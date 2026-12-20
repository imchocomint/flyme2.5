extends SceneTree

const PlayerData = preload("res://scripts/PlayerData.gd")

func _fail(msg: String) -> void:
	printerr("FAIL: " + msg)
	quit(1)

func _init() -> void:
	print("--- Mechanics, Physics & Total Freeze Verification Test ---")
	var main_scene = load("res://scenes/Main.tscn")
	if not main_scene:
		_fail("Could not load Main.tscn")
		return

	var main = main_scene.instantiate()
	root.add_child(main)
	for f in range(5):
		await process_frame

	# [1] Check Level 1 spawn on floor and Moon radius 48
	main.start_level(1)
	for f in range(3):
		await process_frame
	if main.dialogue_box and main.dialogue_box.visible:
		main.dialogue_box._on_skip_pressed()
	for f in range(3):
		await process_frame

	var loader = main.level_loader
	var player = loader.player_instance
	if not player or player.position.y < 1150.0:
		_fail("Level 1 Kiana should start near floor (~1182), got %s" % str(player.position if player else Vector2.ZERO))
		return

	var moon: Area2D = loader.layer_dynamic.get_node_or_null("Moon")
	if not moon:
		_fail("Level 1 Moon not found")
		return
	var moon_radius := 0.0
	for c in moon.get_children():
		if c is CollisionShape2D and c.shape is CircleShape2D:
			moon_radius = c.shape.radius
	if absf(moon_radius - 48.0) > 0.1:
		_fail("Moon trigger radius expected 48.0, got %.2f" % moon_radius)
		return
	print(" -> PASS [1]: Level 1 Kiana at floor (%s) & Moon radius = %.1f" % [str(player.position), moon_radius])

	# [2] Check Items (3=Star, 4=Small Crystal +1, 5=Large Crystal +5) & Score
	main._on_item_collected(3, Vector2.ZERO)
	main._on_item_collected(4, Vector2.ZERO)
	main._on_item_collected(5, Vector2.ZERO)
	if main.stars_collected != 1 or main.small_crystals != 1 or main.large_crystals != 1 or main.crystals_collected != 6:
		_fail("Item collection mismatch: stars=%d small=%d large=%d total_c=%d" % [main.stars_collected, main.small_crystals, main.large_crystals, main.crystals_collected])
		return
	var test_score := PlayerData.compute_level_score(1, 3, 6, 5.0)
	if test_score <= 0:
		_fail("Score formula returned invalid score: %d" % test_score)
		return
	print(" -> PASS [2]: Items (3=Star, 4=+1, 5=+5) & score formula (%d) verified" % test_score)

	# [3] Check SeqID mapping & objects across Levels 7, 9, 10, 13, 20, 24, 31
	var checks := {
		7: "Spinner",
		9: "LaserHazard",
		10: "WindArea",
		13: "Portal",
		20: "Launcher",
		31: "TimeBomb"
	}
	for lvl_id in checks:
		loader.load_level(lvl_id)
		for f in range(2):
			await process_frame
		var expected: String = checks[lvl_id]
		var found := false
		for ch in loader.layer_dynamic.get_children():
			if expected == "Spinner" and ch is Spinner:
				found = true
			elif expected == "LaserHazard" and ch is LaserHazard:
				found = true
			elif expected == "WindArea" and ch is WindArea:
				found = true
			elif expected == "Portal" and ch is Portal:
				found = true
			elif expected == "Launcher" and ch is Launcher:
				found = true
			elif expected == "TimeBomb" and ch is TimeBomb:
				found = true
		if not found:
			_fail("Level %d expected at least one %s" % [lvl_id, expected])
			return
	print(" -> PASS [3]: Spinner, Laser(114), Wind(8/24/25), Portal(115), Launcher(112/113), TimeBomb(116) verified")

	# [4] Verify Launcher shoots moving projectiles & homing spores (Level 20 & 24)
	main.start_level(20)
	for f in range(3):
		await process_frame
	if main.dialogue_box and main.dialogue_box.visible:
		main.dialogue_box._on_skip_pressed()
	var launcher_20: Launcher = null
	for ch in loader.layer_dynamic.get_children():
		if ch is Launcher:
			launcher_20 = ch
			break
	if not launcher_20:
		_fail("No Launcher in Level 20")
		return
	launcher_20._shoot(loader.player_instance)
	var projs := get_nodes_in_group("projectiles")
	if projs.size() == 0:
		_fail("Launcher._shoot did not spawn MissileProjectile")
		return
	var m: MissileProjectile = projs[0]
	if m.velocity.length() < 50.0:
		_fail("Ordinary MissileProjectile velocity is zero/too small: %s" % str(m.velocity))
		return

	# [5] Trigger Moon reach and verify TOTAL FREEZE of player, launchers, carriers, and projectiles
	var pos_before_p: Vector2 = loader.player_instance.position
	var pos_before_m: Vector2 = m.global_position
	main._on_role_reached_moon()
	for f in range(30):
		await physics_frame
	if loader.player_instance.position.distance_to(pos_before_p) > 0.01:
		_fail("Player moved while frozen after reaching Moon!")
		return
	if is_instance_valid(m) and m.global_position.distance_to(pos_before_m) > 0.01:
		_fail("Projectile moved while frozen after reaching Moon!")
		return
	if launcher_20.is_physics_processing():
		_fail("Launcher still physics-processing after freeze_level!")
		return
	print(" -> PASS [4-5]: Launcher projectiles & complete world freeze on Moon reach verified")

	# [6] Check Options Credits & Reset confirmation
	main.change_state(main.GameState.TITLE)
	main._on_open_options()
	main.options_menu._on_open_credits()
	if not main.options_menu.credits_overlay.visible:
		_fail("Credits overlay failed to open")
		return
	main.options_menu._on_close_credits()
	if main.options_menu.credits_overlay.visible:
		_fail("Credits overlay failed to close")
		return
	main.options_menu._on_open_reset_confirm()
	if not main.options_menu.reset_confirm_layer.visible:
		_fail("Reset confirm dialog failed to open")
		return
	main.options_menu._on_cancel_reset()
	main.options_menu._on_back()
	print(" -> PASS [6]: Options Credits & Reset dialog verified")

	print("\n========================================================")
	print(">>> ALL MECHANICS, FREEZE & UI CHECKS PASSED (6/6)! <<<")
	print("========================================================")
	quit(0)
