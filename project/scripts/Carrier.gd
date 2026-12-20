class_name Carrier
extends AnimatableBody2D
## Moving platform (Carrier) in FlyMe2TheMoon (SeqID 105, 106, 107)
## Implements MotionProfile power easing with PauseHalf, PauseEnd, Lag, Lock, and ENWS spikes.

const SpikeHazard = preload("res://scripts/SpikeHazard.gd")

@export var carrier_id: int = -1
@export var seq_id: int = 105
@export var start_pos: Vector2 = Vector2.ZERO
@export var end_pos: Vector2 = Vector2.ZERO
@export var cycle_time: float = 4.0
@export var ease_rate: float = 2.0
@export var lag: float = 0.0
@export var pause_half: float = 0.0
@export var pause_end: float = 0.0
@export var is_locked: bool = false
@export var spikes_mask: String = "0000"

var is_active: bool = true
var time_accum: float = 0.0

func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	sync_to_physics = true

	if is_locked or lag >= 90000.0:
		is_active = false
		time_accum = 0.0
	else:
		is_active = true
		time_accum = 0.0

	global_position = start_pos

func setup_spikes(w: float, h: float) -> void:
	if spikes_mask.length() < 4:
		return

	var s01_tex: Texture2D = null
	var gp := ProjectSettings.globalize_path("res://assets/sprites/dynamic/DynamicObject_%03d/S01/001.png" % seq_id)
	if FileAccess.file_exists(gp):
		var img := Image.load_from_file(gp)
		if img:
			s01_tex = ImageTexture.create_from_image(img)

	# DynamicBox string order is East (0), North (1), West (2), South (3)
	if spikes_mask[0] == "1": # East (+X)
		_add_spike_edge(Vector2(w * 0.5 + 2.0, 0.0), Vector2(8.0, h), 90.0, s01_tex, Vector2.ZERO)
	if spikes_mask[1] == "1": # North (-Y)
		_add_spike_edge(Vector2(0.0, -h * 0.5 - 2.0), Vector2(w, 8.0), 0.0, s01_tex, Vector2.ZERO)
	if spikes_mask[2] == "1": # West (-X)
		_add_spike_edge(Vector2(-w * 0.5 - 2.0, 0.0), Vector2(8.0, h), 270.0, s01_tex, Vector2.ZERO)
	if spikes_mask[3] == "1": # South (+Y)
		_add_spike_edge(Vector2(0.0, h * 0.5 + 2.0), Vector2(w, 8.0), 180.0, s01_tex, Vector2.ZERO)

	if s01_tex:
		var blocks := maxi(1, int(round(w / 32.0)))
		if spikes_mask[0] == "1":
			_add_spike_sprite(s01_tex, Vector2(w * 0.5 + 2.0, 0.0), 90.0)
		if spikes_mask[2] == "1":
			_add_spike_sprite(s01_tex, Vector2(-w * 0.5 - 2.0, 0.0), 270.0)
		for side in [1, 3]:
			if spikes_mask[side] == "1":
				var sy := -18.0 if side == 1 else 18.0
				var rot := 0.0 if side == 1 else 180.0
				for b in range(blocks):
					var sx := (float(blocks - 1) * 16.0) - float(b) * 32.0
					_add_spike_sprite(s01_tex, Vector2(sx, sy), rot)

func _add_spike_sprite(tex: Texture2D, pos: Vector2, rot_deg: float) -> void:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.position = pos
	spr.rotation_degrees = rot_deg
	spr.z_index = -1
	add_child(spr)

func _add_spike_edge(pos: Vector2, size: Vector2, _rot: float, _tex: Texture2D, _off: Vector2) -> void:
	var hazard := SpikeHazard.new()
	hazard.position = pos
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	col.shape = rect
	hazard.add_child(col)
	add_child(hazard)

func _motion_fraction(t_total: float) -> float:
	if t_total < lag:
		return 0.0
	var cyc := maxf(0.01, cycle_time)
	var ph := maxf(0.0, pause_half)
	var pe := maxf(0.0, pause_end)
	var period := cyc + ph + pe
	var t := fmod(t_total - lag, period)
	var half := cyc * 0.5
	var val := 0.0
	if t < half:
		val = t / half
	elif t < half + ph:
		return 1.0
	elif t < cyc + ph:
		val = 1.0 - (t - half - ph) / half
	else:
		return 0.0
	var r := maxf(0.1, ease_rate)
	if absf(r - 1.0) < 0.001:
		return val
	return 0.5 * pow(val * 2.0, r) if val < 0.5 else 1.0 - 0.5 * pow((1.0 - val) * 2.0, r)

func _physics_process(delta: float) -> void:
	if not is_active or cycle_time <= 0.001:
		return

	time_accum += delta
	var frac := _motion_fraction(time_accum)
	global_position = start_pos.lerp(end_pos, frac)

func execute_action(action_name: String) -> void:
	if action_name == "Start":
		is_locked = false
		lag = 0.0
		is_active = true
	elif action_name == "Stop":
		is_active = false
