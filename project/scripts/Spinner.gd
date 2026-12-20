class_name Spinner
extends Node2D
## Rotating Seesaw / Motorized Bar in FlyMe2TheMoon (SeqID 108, 109, 110, 117)
## Motorized (Speed != 0): rotates around pivot at -Speed deg/s (Cocos Y-up -> Godot Y-down).
## Passive seesaw (Speed == 0): uses RigidBody2D + PinJoint2D so Kiana tips the plank.

@export var speed: float = 45.0 # Cocos deg/sec (CCW)
@export var anchor_ratio: float = 0.5
@export var plank_width: float = 128.0
@export var pivot_offset_x: float = 0.0
@export var plank_mass: float = -1.0
@export var angular_damping: float = 1.6
@export var is_stable: bool = false

var body_node: PhysicsBody2D = null
var _anchor_body: StaticBody2D = null
var _pin_joint: PinJoint2D = null

func _ready() -> void:
	if _pin_joint and _anchor_body and body_node:
		_pin_joint.node_a = _anchor_body.get_path()
		_pin_joint.node_b = body_node.get_path()

func setup_seesaw(tex: Texture2D, pivot_tex: Texture2D, flip_x: bool) -> void:
	var h := 8.0
	var visual_offset := Vector2(-pivot_offset_x, 0.0)

	if absf(speed) > 0.01 or is_stable:
		var anim_body := AnimatableBody2D.new()
		anim_body.collision_layer = 2
		anim_body.collision_mask = 0
		anim_body.sync_to_physics = true
		body_node = anim_body
		add_child(anim_body)
	else:
		# Passive physics seesaw pinned at origin (wired to PinJoint2D in _ready once in scene tree)
		_anchor_body = StaticBody2D.new()
		_anchor_body.collision_layer = 0
		_anchor_body.collision_mask = 0
		add_child(_anchor_body)

		var rb := RigidBody2D.new()
		rb.collision_layer = 2
		rb.collision_mask = 1
		rb.gravity_scale = 0.0 if plank_mass < 0.0 else 0.15
		rb.angular_damp = angular_damping
		rb.mass = plank_mass if plank_mass > 0.0 else maxf(1.0, (0.5 * plank_width * h) / (32.0 * 32.0))
		rb.can_sleep = true
		body_node = rb
		add_child(rb)

		_pin_joint = PinJoint2D.new()
		_pin_joint.position = Vector2.ZERO
		add_child(_pin_joint)

	if tex:
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = true
		spr.flip_h = flip_x
		spr.position = visual_offset
		body_node.add_child(spr)

	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(plank_width, h)
	col.shape = rect
	col.position = visual_offset
	body_node.add_child(col)

	if pivot_tex:
		var piv := Sprite2D.new()
		piv.texture = pivot_tex
		piv.centered = true
		piv.z_index = 2
		add_child(piv)

func _physics_process(delta: float) -> void:
	if body_node is AnimatableBody2D and absf(speed) > 0.01:
		body_node.rotation -= deg_to_rad(speed) * delta
