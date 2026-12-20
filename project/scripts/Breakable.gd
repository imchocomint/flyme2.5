class_name Breakable
extends StaticBody2D
## Destructible block/column in FlyMe2TheMoon (SeqID 24, 25)
## Shatters when impacted by Kiana at sufficient speed.

@export var strength: float = 10.0

var is_broken: bool = false

func _ready() -> void:
	collision_layer = 2
	collision_mask = 0

func hit_by_player(impact_speed: float) -> void:
	if is_broken:
		return
	if impact_speed >= 100.0:
		is_broken = true
		_shatter()

func _shatter() -> void:
	# Disable collision immediately
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)

	# Play break SFX
	var sfx_path = "res://assets/audio/46-2.wav"
	if ResourceLoader.exists(sfx_path):
		var p = AudioStreamPlayer2D.new()
		p.stream = load(sfx_path)
		p.volume_db = 0.0
		get_parent().add_child(p)
		p.global_position = global_position
		p.finished.connect(p.queue_free)
		p.play()

	# Shatter tween animation
	var tw = create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.25)
	tw.tween_property(self, "scale", Vector2(1.2, 1.2), 0.25)
	tw.chain().tween_callback(queue_free)
