class_name Portal
extends Area2D
## Teleportation portal in FlyMe2TheMoon (SeqID 115)
## Entrance portals have TargetPortalID >= 0 (S01 frames); exits have TargetPortalID < 0 (S02 frames).

@export var portal_id: int = -1
@export var target_portal_id: int = -1

var portal_locked_out: bool = false
var spin_spr_a: Sprite2D = null
var spin_spr_b: Sprite2D = null
var visual_time: float = 0.0

func _ready() -> void:
	add_to_group("portals")
	collision_layer = 4
	collision_mask = 1
	body_entered.connect(_on_body_entered)

	var sub := "S01" if target_portal_id >= 0 else "S02"
	var tex_a := _load_tex("res://assets/sprites/dynamic/DynamicObject_115/%s/001.png" % sub)
	var tex_b := _load_tex("res://assets/sprites/dynamic/DynamicObject_115/%s/002.png" % sub)
	if tex_a:
		spin_spr_a = Sprite2D.new()
		spin_spr_a.texture = tex_a
		spin_spr_a.scale = Vector2(2.2, 2.2)
		add_child(spin_spr_a)
	if tex_b:
		spin_spr_b = Sprite2D.new()
		spin_spr_b.texture = tex_b
		spin_spr_b.scale = Vector2(1.8, 1.8)
		add_child(spin_spr_b)

func _load_tex(res_path: String) -> Texture2D:
	var gp := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(gp):
		var img := Image.load_from_file(gp)
		if img:
			return ImageTexture.create_from_image(img)
	return null

func _process(delta: float) -> void:
	visual_time += delta
	if spin_spr_a:
		spin_spr_a.rotation = visual_time * 3.0
	if spin_spr_b:
		spin_spr_b.rotation = -visual_time * 4.5

	if portal_locked_out:
		var tree := get_tree()
		if tree:
			var players := tree.get_nodes_in_group("player")
			if players.size() > 0 and is_instance_valid(players[0]):
				if global_position.distance_to(players[0].global_position) > 60.0:
					portal_locked_out = false

func _on_body_entered(body: Node2D) -> void:
	if portal_locked_out or target_portal_id < 0 or not body.is_in_group("player"):
		return

	var dest: Portal = null
	for node in get_tree().get_nodes_in_group("portals"):
		if node is Portal and node != self and node.portal_id == target_portal_id:
			dest = node
			break

	if dest:
		dest.portal_locked_out = true
		var saved_vel := Vector2.ZERO
		if body is RigidBody2D:
			saved_vel = body.linear_velocity
		body.set_deferred("global_position", dest.global_position)
		if body is RigidBody2D:
			body.set_deferred("linear_velocity", saved_vel)

		if PlayerData.sound_enabled:
			var sfx_path := "res://assets/audio/20-1.wav"
			if not ResourceLoader.exists(sfx_path):
				sfx_path = "res://assets/audio/55-1.wav"
			if ResourceLoader.exists(sfx_path):
				var p := AudioStreamPlayer2D.new()
				p.stream = load(sfx_path)
				p.volume_db = 0.0
				get_parent().add_child(p)
				p.global_position = global_position
				p.finished.connect(p.queue_free)
				p.play()
