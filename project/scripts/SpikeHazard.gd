class_name SpikeHazard
extends Area2D
## Spike hazard in FlyMe2TheMoon (SeqID 111 or spiked carrier side)
## Instantly kills Kiana when touched.

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and body.has_method("kill"):
		body.kill()
