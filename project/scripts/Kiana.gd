class_name Kiana
extends RigidBody2D
## Kiana player controller
##
## Controls:
##   Drag DOWN from anywhere on screen -> rocket thrusts UP
##   Drag LEFT / RIGHT -> steers LEFT / RIGHT in that direction
##   No drag / release -> falls naturally from gravity

signal died

# Physics constants loaded from roleConfig.json (scaled by Box2D 32 px/m)
const PTM: float = 32.0
var max_f: float = 28.0
var max_p: float = 51.0
var max_thrust: float = 28.0 * PTM   # 896 px/s^2
var steer_force: float = 24.0 * PTM  # 768 px/s^2
var max_x_speed: float = 160.0       # roleConfig maxXSpeed (5.0 * 32)
var extra_x_damping: float = 1.0
var extra_non_fly_x_damping: float = 1.0
var extra_fly_damping: float = 0.0
var stable_fly_rate: float = 1.6

# Maximum drag distance in pixels for 100% thrust (matches pushDistance1 in roleConfig)
const MAX_DRAG_Y: float = 55.0
const MAX_DRAG_X: float = 48.0
const DEADZONE: float = 4.0

const MAX_FALL_SPEED: float = 380.0
const MAX_CLIMB_SPEED: float = -420.0

@onready var anim_sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var camera: Camera2D = $Camera2D

var is_dragging: bool = false
var drag_start: Vector2 = Vector2.ZERO
var drag_current: Vector2 = Vector2.ZERO
var is_dead: bool = false
var input_enabled: bool = true
var is_on_ground: bool = true
var is_frozen_completely: bool = false
var effect_sprite: AnimatedSprite2D = null

func set_input_enabled(enabled: bool) -> void:
	input_enabled = enabled
	if not enabled:
		is_dragging = false
		if drag_canvas:
			drag_canvas.queue_redraw()
		linear_velocity = Vector2.ZERO
		angular_velocity = 0.0
		gravity_scale = 0.0
		set_deferred("freeze", true)
	elif not is_frozen_completely and not is_dead:
		set_deferred("freeze", false)
		gravity_scale = 1.0

func freeze_completely() -> void:
	is_frozen_completely = true
	input_enabled = false
	is_dragging = false
	if drag_canvas:
		drag_canvas.queue_redraw()
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	gravity_scale = 0.0
	set_deferred("freeze", true)
	set_physics_process(false)
	set_process_unhandled_input(false)
	if anim_sprite:
		anim_sprite.pause()
	if camera_tween and camera_tween.is_valid():
		camera_tween.kill()

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	var on_ground = false
	for i in range(state.get_contact_count()):
		var normal = state.get_contact_local_normal(i)
		if normal.y < -0.6:
			on_ground = true
			break
	is_on_ground = on_ground

# Visual drag indicator nodes (CanvasLayer ensures screen-space 1:1 cursor alignment)
var drag_layer: CanvasLayer = null
var drag_canvas: Control = null

# In-game audio timers and sound players
var last_impact_time: float = 0.0
var sfx_impact_stream: AudioStream = null
var sfx_bounce_stream: AudioStream = null

var camera_tween: Tween = null

func _load_role_config() -> void:
	var gp = ProjectSettings.globalize_path("res://data/roleConfig.json")
	if not FileAccess.file_exists(gp):
		return
	var f = FileAccess.open(gp, FileAccess.READ)
	if not f:
		return
	# roleConfig.json has a trailing comma in source, clean before parse
	var txt = f.get_as_text().replace(",\r\n}", "\n}").replace(",\n}", "\n}")
	var parsed = JSON.parse_string(txt)
	if parsed is Dictionary:
		max_f = float(parsed.get("maxF", max_f))
		max_p = float(parsed.get("maxP", max_p))
		max_thrust = max_f * PTM
		steer_force = max_f * PTM
		max_x_speed = float(parsed.get("maxXSpeed", 5.0)) * PTM
		extra_x_damping = float(parsed.get("extraXDamping", 1.0))
		extra_non_fly_x_damping = float(parsed.get("extraNonFlyXDamping", 1.0))
		extra_fly_damping = float(parsed.get("extraFlyDamping", 0.0))
		stable_fly_rate = float(parsed.get("stableFlyRate", 1.6))

func _ready() -> void:
	add_to_group("player")
	_load_role_config()
	mass = 1.0
	linear_damp = 0.1
	angular_damp = 5.0
	lock_rotation = true
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)

	if camera:
		camera.position_smoothing_enabled = true
		camera.position_smoothing_speed = 7.0
		camera.zoom = Vector2(1.6, 1.6) # authentic iPhone framing

	setup_animations()
	setup_effect_sprite()
	setup_drag_indicator()
	load_audio()

func setup_drag_indicator() -> void:
	drag_layer = CanvasLayer.new()
	drag_layer.layer = 100
	add_child(drag_layer)

	drag_canvas = Control.new()
	drag_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	drag_canvas.draw.connect(_on_drag_draw)
	drag_layer.add_child(drag_canvas)

func setup_animations() -> void:
	if not anim_sprite:
		return
	var frames = SpriteFrames.new()
	_add_anim(frames, "stand", "res://assets/sprites/character/charStand", 1, 5.0)
	_add_anim(frames, "idle",  "res://assets/sprites/character/charIdle",  8, 8.0)
	_add_anim(frames, "free",  "res://assets/sprites/character/charFree",  8, 10.0)
	_add_anim(frames, "up",    "res://assets/sprites/character/charUp",    8, 12.0)
	_add_anim(frames, "down",  "res://assets/sprites/character/charDown",  8, 8.0)
	_add_anim(frames, "left",  "res://assets/sprites/character/charLeft",  8, 10.0)
	_add_anim(frames, "right", "res://assets/sprites/character/charRight", 8, 10.0)
	_add_anim(frames, "death", "res://assets/sprites/character/charDeath", 2, 4.0)
	_add_anim(frames, "look",  "res://assets/sprites/character/charLookLeftRight", 35, 12.0)
	frames.set_animation_loop("look", false)
	frames.set_animation_loop("death", false)
	anim_sprite.sprite_frames = frames
	anim_sprite.play("stand")

func setup_effect_sprite() -> void:
	effect_sprite = AnimatedSprite2D.new()
	effect_sprite.name = "RoleEffectSprite"
	effect_sprite.position = Vector2(0, -13)
	effect_sprite.z_index = 5
	effect_sprite.visible = false
	var ef = SpriteFrames.new()
	_add_anim(ef, "ball", "res://assets/sprites/character/charEffects/ball", 1, 12.0)
	_add_anim(ef, "disappear", "res://assets/sprites/character/charEffects/ballDisapear", 4, 15.0)
	_add_anim(ef, "explode", "res://assets/sprites/character/charEffects/ballExplode", 6, 15.0)
	ef.set_animation_loop("disappear", false)
	ef.set_animation_loop("explode", false)
	effect_sprite.sprite_frames = ef
	add_child(effect_sprite)
	play_role_effect("enter")

func play_role_effect(kind: String) -> void:
	if not effect_sprite or not effect_sprite.sprite_frames:
		return
	if kind == "enter":
		effect_sprite.visible = true
		effect_sprite.scale = Vector2(0.85, 0.85)
		effect_sprite.play("disappear")
		var tw = create_tween()
		tw.tween_interval(0.28)
		tw.tween_callback(func():
			if is_instance_valid(effect_sprite):
				effect_sprite.visible = false
		)
	elif kind == "explode":
		effect_sprite.visible = true
		effect_sprite.scale = Vector2(1.0, 1.0)
		effect_sprite.play("explode")
	elif kind == "moon":
		effect_sprite.visible = true
		effect_sprite.scale = Vector2(0.9, 0.9)
		effect_sprite.play("ball")

func load_audio() -> void:
	if ResourceLoader.exists("res://assets/audio/42-1.wav"):
		sfx_impact_stream = load("res://assets/audio/42-1.wav")
	if ResourceLoader.exists("res://assets/audio/46-1.wav"):
		sfx_bounce_stream = load("res://assets/audio/46-1.wav")

func _on_body_entered(body: Node) -> void:
	if body.has_method("hit_by_player"):
		body.hit_by_player(linear_velocity.length())

	var now = Time.get_ticks_msec()
	if now - last_impact_time < 180:
		return
	var spd = linear_velocity.length()
	if spd < 50.0:
		return
	last_impact_time = now

	if not PlayerData.sound_enabled:
		return

	if abs(linear_velocity.y) > abs(linear_velocity.x) and sfx_impact_stream:
		var p = AudioStreamPlayer2D.new()
		p.stream = sfx_impact_stream
		p.volume_db = -4.0
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
	elif sfx_bounce_stream:
		var p = AudioStreamPlayer2D.new()
		p.stream = sfx_bounce_stream
		p.volume_db = -4.0
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()

func play_look_around() -> void:
	if anim_sprite and anim_sprite.sprite_frames.has_animation("look"):
		anim_sprite.play("look")
		await anim_sprite.animation_finished
		if anim_sprite:
			anim_sprite.play("stand" if is_on_ground else "idle")

func pan_camera_to(global_pos: Vector2, duration: float = 1.0) -> void:
	if not camera:
		return
	if camera_tween and camera_tween.is_valid():
		camera_tween.kill()
	camera.top_level = true
	camera_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	camera_tween.tween_property(camera, "global_position", global_pos, duration)

func reset_camera_to_player(duration: float = 0.8) -> void:
	if not camera:
		return
	if camera_tween and camera_tween.is_valid():
		camera_tween.kill()
	camera_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	camera_tween.tween_property(camera, "global_position", global_position, duration)
	camera_tween.finished.connect(func():
		camera.top_level = false
		camera.position = Vector2.ZERO
	)

func _add_anim(sf: SpriteFrames, anim: String, base: String, count: int, fps: float) -> void:
	sf.add_animation(anim)
	sf.set_animation_speed(anim, fps)
	sf.set_animation_loop(anim, true)
	for i in range(1, count + 1):
		var gp = ProjectSettings.globalize_path("%s/%03d.png" % [base, i])
		if FileAccess.file_exists(gp):
			var img = Image.load_from_file(gp)
			if img:
				sf.add_frame(anim, ImageTexture.create_from_image(img))

func _unhandled_input(event: InputEvent) -> void:
	if is_dead or not input_enabled:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_dragging = true
			drag_start = event.position
			drag_current = event.position
		else:
			is_dragging = false
		if drag_canvas:
			drag_canvas.queue_redraw()

	elif event is InputEventMouseMotion and is_dragging:
		drag_current = event.position
		if drag_canvas:
			drag_canvas.queue_redraw()

	elif event is InputEventScreenTouch:
		if event.pressed:
			is_dragging = true
			drag_start = event.position
			drag_current = event.position
		else:
			is_dragging = false
		if drag_canvas:
			drag_canvas.queue_redraw()

	elif event is InputEventScreenDrag and is_dragging:
		drag_current = event.position
		if drag_canvas:
			drag_canvas.queue_redraw()

func _physics_process(delta: float) -> void:
	if is_dead or not input_enabled or is_frozen_completely:
		return

	var thrust := Vector2.ZERO
	var has_horizontal_input := false

	# 1. Drag / hold controls (anywhere on screen):
	#    Holding still thrusts up; dragging down increases climb power; dragging left/right steers opposite to drag.
	if is_dragging:
		var delta_drag = drag_current - drag_start
		var base_climb_thrust: float = stable_fly_rate * 320.0

		if delta_drag.y > DEADZONE:
			var y_ratio = clamp((delta_drag.y - DEADZONE) / MAX_DRAG_Y, 0.0, 1.0)
			thrust.y = -lerp(base_climb_thrust, max_thrust, y_ratio)
		elif delta_drag.y < -DEADZONE:
			var up_ratio = clamp((-delta_drag.y - DEADZONE) / MAX_DRAG_Y, 0.0, 1.0)
			thrust.y = -lerp(base_climb_thrust, 0.0, up_ratio)
		else:
			thrust.y = -base_climb_thrust

		if abs(delta_drag.x) > DEADZONE:
			var x_mag = (abs(delta_drag.x) - DEADZONE) / MAX_DRAG_X
			var x_ratio = clamp(x_mag, 0.0, 1.0) * (-sign(delta_drag.x))
			var target_vx = x_ratio * max_x_speed
			thrust.x = (target_vx - linear_velocity.x) * 10.0
			has_horizontal_input = true

	# 2. Keyboard fallback for PC
	if Input.is_action_pressed("ui_up") or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_SPACE):
		thrust.y = -max_thrust
	if Input.is_action_pressed("ui_left") or Input.is_key_pressed(KEY_A):
		thrust.x -= steer_force
		has_horizontal_input = true
	if Input.is_action_pressed("ui_right") or Input.is_key_pressed(KEY_D):
		thrust.x += steer_force
		has_horizontal_input = true

	var pushing := thrust.length_squared() > 0.0
	if pushing:
		# Apply roleConfig power ceiling (maxP * 32^2) when aligned with velocity
		var max_power = max_p * PTM * PTM
		var power = thrust.dot(linear_velocity)
		if power > max_power and power > 0.001:
			thrust *= max_power / power
		apply_central_force(thrust)

	# roleConfig damp_velocity horizontal damping & clamp
	var v = linear_velocity
	v.x *= clamp(1.0 - delta * extra_x_damping, 0.0, 1.0)
	if not has_horizontal_input:
		v.x *= clamp(1.0 - delta * extra_non_fly_x_damping, 0.0, 1.0)
		v.x = move_toward(v.x, 0.0, 140.0 * delta)
	elif extra_fly_damping > 0.0:
		v *= clamp(1.0 - delta * extra_fly_damping, 0.0, 1.0)
	v.x = clamp(v.x, -max_x_speed, max_x_speed)
	v.y = clamp(v.y, MAX_CLIMB_SPEED, MAX_FALL_SPEED)
	linear_velocity = v

	_update_animation(thrust)

func _update_animation(thrust: Vector2) -> void:
	if not anim_sprite or is_dead:
		return

	if anim_sprite.animation == "look" and anim_sprite.is_playing():
		return

	var v = linear_velocity
	if thrust.y < -80.0:
		if thrust.x < -80.0 or v.x < -40.0:
			_set_anim("left")
		elif thrust.x > 80.0 or v.x > 40.0:
			_set_anim("right")
		else:
			_set_anim("up")
	elif not is_on_ground:
		if v.y > 60.0:
			_set_anim("down")
		elif anim_sprite.sprite_frames.has_animation("free"):
			_set_anim("free")
		else:
			_set_anim("idle")
	elif is_on_ground and v.length() < 15.0:
		_set_anim("stand")
	else:
		_set_anim("idle")

func _set_anim(anim: String) -> void:
	if anim_sprite.animation != anim:
		anim_sprite.play(anim)

func _on_drag_draw() -> void:
	if not is_dragging or not drag_canvas:
		return

	var delta_drag = drag_current - drag_start
	var col_outer = Color(0.15, 0.65, 1.0, 0.3)
	var col_ring = Color(0.2, 0.8, 1.0, 0.75)
	var col_line = Color(0.3, 0.9, 1.0, 0.8)
	var col_dot = Color(1.0, 1.0, 1.0, 0.9)

	# Starting touch circle (with border ring)
	drag_canvas.draw_circle(drag_start, 28.0, col_outer)
	drag_canvas.draw_arc(drag_start, 28.0, 0, TAU, 32, col_ring, 2.0)

	# Drag line from touch origin to current cursor
	drag_canvas.draw_line(drag_start, drag_current, col_line, 3.0)

	# Active drag handle
	drag_canvas.draw_circle(drag_current, 9.0, col_ring)
	drag_canvas.draw_circle(drag_current, 5.0, col_dot)

func set_camera_bounds(map_w: float, map_h: float) -> void:
	if camera:
		camera.limit_left = 0
		camera.limit_top = 0
		camera.limit_right = int(map_w)
		camera.limit_bottom = int(map_h)

func kill() -> void:
	if is_dead or is_frozen_completely:
		return
	is_dead = true
	input_enabled = false
	is_dragging = false
	if drag_canvas:
		drag_canvas.queue_redraw()
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	gravity_scale = 0.0
	set_deferred("freeze", true)
	if anim_sprite:
		anim_sprite.play("death")
	play_role_effect("explode")
	if PlayerData.sound_enabled and ResourceLoader.exists("res://assets/audio/12-1.wav"):
		var p = AudioStreamPlayer.new()
		p.stream = load("res://assets/audio/12-1.wav")
		p.volume_db = -3.0
		add_child(p)
		p.finished.connect(p.queue_free)
		p.play()
	died.emit()
