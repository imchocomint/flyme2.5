class_name MissileProjectile
extends Area2D
## Projectile fired by Thrower (SeqID 112) or Homing Launcher (SeqID 113)

var velocity: Vector2 = Vector2.ZERO
var lifetime: float = 12.0
var is_homing: bool = false
var homing_power: float = 1.0
var max_speed: float = 6.0
var hit_triggered: bool = false

func _ready() -> void:
	add_to_group("projectiles")
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if hit_triggered:
		return

	lifetime -= delta
	if lifetime <= 0.0:
		_explode_burst()
		return

	if is_homing:
		var tree := get_tree()
		if tree:
			var players := tree.get_nodes_in_group("player")
			if players.size() > 0 and is_instance_valid(players[0]):
				var p: Node2D = players[0]
				var toward := p.global_position - global_position
				var dist := toward.length()
				if dist > 0.001:
					var accel := (toward / dist) * (homing_power * 32.0 * 5.2)
					velocity += accel * delta
				velocity *= clampf(1.0 - delta * 0.1, 0.0, 1.0)
				if max_speed > 0.0 and velocity.length() > max_speed * 32.0:
					velocity = velocity.normalized() * (max_speed * 32.0)
				if velocity.length_squared() > 1.0:
					rotation = velocity.angle() + PI * 0.5
	else:
		# Gravity drops ordinary projectiles just like Box2D
		velocity.y += 320.0 * delta

	global_position += velocity * delta

func _on_body_entered(body: Node) -> void:
	if hit_triggered:
		return
	hit_triggered = true
	if body.is_in_group("player") and body.has_method("kill"):
		body.kill()
	_explode_burst()

func _explode_burst() -> void:
	if PlayerData.sound_enabled:
		var sfx_path := "res://assets/audio/34-1.wav"
		if ResourceLoader.exists(sfx_path):
			var p := AudioStreamPlayer2D.new()
			p.stream = load(sfx_path)
			p.global_position = global_position
			p.finished.connect(p.queue_free)
			if get_parent():
				get_parent().add_child(p)
				p.play()

	if not is_homing and get_parent():
		var burst := AnimatedSprite2D.new()
		burst.global_position = global_position
		burst.z_index = 120
		var sf := SpriteFrames.new()
		sf.add_animation("burst")
		sf.set_animation_speed("burst", 60.0)
		sf.set_animation_loop("burst", false)
		for i in range(1, 17):
			var gp := ProjectSettings.globalize_path("res://assets/sprites/dynamic/DynamicObject_112/S02/%03d.png" % i)
			if FileAccess.file_exists(gp):
				var img := Image.load_from_file(gp)
				if img:
					sf.add_frame("burst", ImageTexture.create_from_image(img))
		burst.sprite_frames = sf
		get_parent().add_child(burst)
		burst.play("burst")
		burst.animation_finished.connect(burst.queue_free)

	queue_free()
