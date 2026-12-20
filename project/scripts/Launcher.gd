class_name Launcher
extends Node2D
## Thrower (SeqID 112) & Homing Spore Launcher (SeqID 113) in FlyMe2TheMoon
## Supports Seq firing schedule, Interval/Lag, ActiveRange, FixedAngle or auto-aim.

const MissileScript = preload("res://scripts/MissileProjectile.gd")

@export var seq_id: int = 112
@export var has_fixed_angle: bool = false
@export var fixed_angle: float = 90.0
@export var fire_interval: float = 3.0
@export var lag_time: float = 0.0
@export var seq_str: String = ""
@export var power: float = 1.5
@export var max_speed: float = 6.0
@export var active_range: float = 800.0
@export var is_active: bool = true

var _shots: Array[float] = []
var _period: float = 3.0
var _time: float = 0.0
var _index: int = 0
var _cycle: int = 0
var _aim_rad: float = PI * 0.5
var head_spr: Sprite2D = null
var tex_ordinary: Texture2D = null
var tex_homing: Texture2D = null

func _ready() -> void:
	_aim_rad = deg_to_rad(fixed_angle)
	if seq_id == 113 and seq_str.is_empty():
		seq_str = "1,2"
		lag_time = 0.0

	if not seq_str.is_empty():
		var parts := seq_str.split(",", false)
		for p in parts:
			_shots.append(p.to_float())
		if _shots.size() >= 2:
			_period = maxf(0.05, _shots[_shots.size() - 1])
			_shots.remove_at(_shots.size() - 1)
		else:
			_shots = [0.0]
			_period = maxf(0.1, fire_interval)
	else:
		_period = maxf(0.1, fire_interval)
		_shots = [0.0]

	if seq_id == 112:
		var head_gp := ProjectSettings.globalize_path("res://assets/sprites/dynamic/DynamicObject_112/S01/001.png")
		if FileAccess.file_exists(head_gp):
			var img := Image.load_from_file(head_gp)
			if img:
				head_spr = Sprite2D.new()
				head_spr.texture = ImageTexture.create_from_image(img)
				head_spr.position = Vector2(0, -5)
				head_spr.z_index = 1
				add_child(head_spr)

	tex_ordinary = _load_tex("res://assets/sprites/dynamic/DynamicObject_112/S02/008.png")
	tex_homing = _load_tex("res://assets/sprites/dynamic/DynamicObject_113/S01/001.png")

func _load_tex(res_path: String) -> Texture2D:
	var gp := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(gp):
		var img := Image.load_from_file(gp)
		if img:
			return ImageTexture.create_from_image(img)
	return null

func _next_fire_time() -> float:
	return lag_time + float(_cycle) * _period + _shots[_index]

func _physics_process(delta: float) -> void:
	if not is_active:
		return

	var player: Node2D = null
	var tree := get_tree()
	if tree:
		var players := tree.get_nodes_in_group("player")
		if players.size() > 0 and is_instance_valid(players[0]):
			player = players[0]

	if seq_id == 112 and not has_fixed_angle and player:
		var to_role := player.global_position - global_position
		var local := atan2(-to_role.y, to_role.x) + global_rotation + PI * 0.5
		local -= floor(local / TAU) * TAU
		local = clampf(local - PI * 0.5, 0.0, PI)
		_aim_rad += (local - _aim_rad) * clampf(delta * 5.0, 0.0, 1.0)

	if head_spr:
		head_spr.rotation = PI * 0.5 - _aim_rad

	var before := _time
	_time += delta
	var due := 0
	while _next_fire_time() < _time:
		if _next_fire_time() >= before:
			due += 1
		_index += 1
		if _index >= _shots.size():
			_index = 0
			_cycle += 1

	if due > 0 and player:
		var dist := global_position.distance_to(player.global_position)
		if active_range < 0.0 or dist <= active_range:
			for i in range(due):
				_shoot(player)

func _shoot(player: Node2D) -> void:
	var is_homing := (seq_id == 113)
	var shoot_dir := Vector2.UP
	if has_fixed_angle:
		var world_rad := global_rotation - deg_to_rad(fixed_angle)
		shoot_dir = Vector2(cos(world_rad), sin(world_rad)).normalized()
	elif is_instance_valid(player):
		var d := player.global_position - global_position
		shoot_dir = d.normalized() if d.length() > 0.01 else Vector2.UP

	var missile := Area2D.new()
	missile.set_script(MissileScript)
	missile.collision_layer = 8
	missile.collision_mask = 3 # Player (1) and Terrain (2)
	missile.is_homing = is_homing
	missile.homing_power = power
	missile.max_speed = max_speed

	if is_homing:
		missile.global_position = to_global(Vector2(0, -18))
		missile.rotation = global_rotation
		missile.velocity = Vector2.ZERO
		missile.lifetime = 32.0
	else:
		missile.global_position = global_position + shoot_dir * 30.0
		missile.rotation = shoot_dir.angle()
		missile.velocity = shoot_dir * (power * 160.0)
		missile.lifetime = 12.0

	var spr := Sprite2D.new()
	var tex := tex_homing if is_homing else tex_ordinary
	if tex:
		spr.texture = tex
		spr.scale = Vector2(0.5, 0.5) if is_homing else Vector2(0.7, 0.7)
	missile.add_child(spr)

	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 6.0 if is_homing else 7.0
	col.shape = circle
	missile.add_child(col)

	if get_parent():
		get_parent().add_child(missile)

	if PlayerData.sound_enabled:
		var sfx_path := "res://assets/audio/%s.wav" % ("17-4" if is_homing else "16-1")
		if ResourceLoader.exists(sfx_path):
			var p := AudioStreamPlayer2D.new()
			p.stream = load(sfx_path)
			p.global_position = global_position
			p.volume_db = -4.0
			p.finished.connect(p.queue_free)
			if get_parent():
				get_parent().add_child(p)
				p.play()

func execute_action(action_name: String) -> void:
	if action_name == "Start":
		is_active = true
	elif action_name == "Stop":
		is_active = false
