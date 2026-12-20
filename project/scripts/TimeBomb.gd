class_name TimeBomb
extends Area2D
## Time Bomb / Mine Hazard in FlyMe2TheMoon (SeqID 116)
## Arms within 64px, counts down Alarm seconds (default 1.0), and checks 40px blast on detonation.

signal exploded(bomb_pos: Vector2)
signal player_killed

@export var alarm_time: float = 1.0
@export var trigger_radius: float = 64.0
@export var blast_radius: float = 40.0

var is_armed: bool = false
var is_exploded: bool = false
var is_frozen: bool = false
var time_left: float = 0.0
var idle_time: float = 0.0
var sprite: Sprite2D = null
var petals_root: Node2D = null
var armed_anim: AnimatedSprite2D = null
var pulse_timer: float = 0.0
var sfx_alarm: AudioStreamPlayer = null

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1

	var col := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = trigger_radius
	col.shape = circle
	add_child(col)

	_build_sleeping_visuals()
	body_entered.connect(_on_body_entered)

func _load_tex(res_path: String) -> Texture2D:
	var gp := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(gp):
		var img := Image.load_from_file(gp)
		if img:
			return ImageTexture.create_from_image(img)
	return null

func _build_sleeping_visuals() -> void:
	var leaf_tex := _load_tex("res://assets/sprites/dynamic/DynamicObject_116/S02/001.png")
	var center_tex := _load_tex("res://assets/sprites/dynamic/DynamicObject_116/S01/001.png")
	if leaf_tex:
		petals_root = Node2D.new()
		add_child(petals_root)
		for i in range(6):
			var sp := Sprite2D.new()
			sp.texture = leaf_tex
			var ang := float(i) * (TAU / 6.0)
			sp.position = Vector2(cos(ang), sin(ang)) * 10.0
			sp.rotation = ang
			petals_root.add_child(sp)
	if center_tex:
		var c := Sprite2D.new()
		c.texture = center_tex
		add_child(c)
		if sprite:
			sprite.visible = false
	elif sprite:
		sprite.visible = true

func _on_body_entered(body: Node2D) -> void:
	if not is_armed and not is_exploded and not is_frozen and body.is_in_group("player"):
		arm_bomb()

func arm_bomb() -> void:
	is_armed = true
	time_left = alarm_time
	if petals_root:
		petals_root.visible = false
	_play_alarm_sfx()

	var sf := SpriteFrames.new()
	sf.add_animation("armed")
	sf.set_animation_speed("armed", 8.0)
	sf.set_animation_loop("armed", true)
	for i in range(1, 3):
		var t := _load_tex("res://assets/sprites/dynamic/DynamicObject_116/S03/%03d.png" % i)
		if t:
			sf.add_frame("armed", t)
	if sf.get_frame_count("armed") > 0:
		armed_anim = AnimatedSprite2D.new()
		armed_anim.sprite_frames = sf
		add_child(armed_anim)
		armed_anim.play("armed")

func _physics_process(delta: float) -> void:
	if is_exploded or is_frozen:
		return

	if not is_armed:
		idle_time += delta
		if petals_root:
			petals_root.rotation = idle_time * 0.8
		return

	time_left -= delta
	pulse_timer += delta * 14.0
	if armed_anim:
		var flash := (sin(pulse_timer) + 1.0) * 0.5
		armed_anim.scale = Vector2.ONE * (1.0 + flash * 0.25)
	elif sprite:
		var flash := (sin(pulse_timer) + 1.0) * 0.5
		sprite.modulate = Color(1.0, 1.0 - flash * 0.8, 1.0 - flash * 0.8, 1.0)
		sprite.scale = Vector2.ONE * (1.0 + flash * 0.25)

	if time_left <= 0.0:
		explode()

func explode() -> void:
	if is_exploded or is_frozen:
		return
	is_exploded = true
	is_armed = false

	if sfx_alarm and is_instance_valid(sfx_alarm):
		sfx_alarm.stop()
	if armed_anim and is_instance_valid(armed_anim):
		armed_anim.visible = false

	_play_explode_sfx()
	exploded.emit(global_position)

	var tree := get_tree()
	if tree:
		for p in tree.get_nodes_in_group("player"):
			if is_instance_valid(p) and p is Node2D:
				if global_position.distance_to(p.global_position) <= blast_radius:
					if p.has_method("kill"):
						p.kill()
					player_killed.emit()

	_create_explosion_fx()
	if sprite:
		sprite.visible = false
	for ch in get_children():
		if ch is Sprite2D or ch is Node2D and ch == petals_root:
			ch.visible = false

	if tree:
		tree.create_timer(0.5).timeout.connect(func():
			if is_instance_valid(self) and not is_frozen:
				queue_free()
		)

func _create_explosion_fx() -> void:
	var blast_tex := _load_tex("res://assets/sprites/dynamic/DynamicObject_116/S04/001.png")
	if not blast_tex and sprite:
		blast_tex = sprite.texture
	if not blast_tex or not get_parent():
		return

	var spr := Sprite2D.new()
	spr.top_level = true
	spr.global_position = global_position
	spr.texture = blast_tex
	spr.z_index = 140
	spr.scale = Vector2(0.35, 0.35)
	get_parent().add_child(spr)

	var tw := spr.create_tween().set_parallel(true)
	tw.tween_property(spr, "scale", Vector2(1.4, 1.4), 0.25)
	tw.tween_property(spr, "modulate:a", 0.0, 0.45)
	tw.chain().tween_callback(spr.queue_free)

func _play_alarm_sfx() -> void:
	if not PlayerData.sound_enabled:
		return
	var stream = load("res://assets/audio/51-3.wav")
	if stream:
		sfx_alarm = AudioStreamPlayer.new()
		sfx_alarm.stream = stream
		sfx_alarm.volume_db = -3.0
		add_child(sfx_alarm)
		sfx_alarm.play()

func _play_explode_sfx() -> void:
	if not PlayerData.sound_enabled:
		return
	var p_path := "res://assets/audio/19-2.wav"
	if not ResourceLoader.exists(p_path):
		p_path = "res://assets/audio/51-1.wav"
	var stream = load(p_path)
	if stream and get_parent():
		var sfx := AudioStreamPlayer.new()
		sfx.stream = stream
		sfx.volume_db = 0.0
		get_parent().add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()
