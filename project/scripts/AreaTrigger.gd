class_name AreaTrigger
extends Area2D
## Area trigger in FlyMe2TheMoon (Layer Type 8)
## When Kiana enters, executes actions on target objects with delays.

signal action_triggered(target: String, action: String, delay: float)

@export var trigger_id: int = -1
@export var trigger_type: String = "Once"
var actions: Array = []
var is_triggered: bool = false

func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	if trigger_type == "Once" and is_triggered:
		return
	is_triggered = true

	for act in actions:
		var target = act.get("Target", "")
		var action_name = act.get("Action", "Start")
		var delay = float(act.get("Delay", "0"))
		action_triggered.emit(target, action_name, delay)
