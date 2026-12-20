class_name LaserHazard
extends Node2D
## Laser Turret Hazard in FlyMe2TheMoon (SeqID 114)
## Emits a lethal raycast beam using FixedAngle, oscillating Cycle/MinAngle/MaxAngle,
## or aiming toward Kiana within ActiveRange.

@export var active_range: float = 1000.0
@export var has_fixed_angle: bool = false
@export var fixed_angle: float = 90.0
@export var has_cycle: bool = false
@export var cycle_time: float = 4.0
@export var lag_time: float = 0.0
@export var pause_half: float = 0.0
@export var pause_end: float = 0.0
@export var ease_rate: float = 1.0
@export var min_angle: float = 0.0
@export var max_angle: float = 180.0

var time_accum: float = 0.0
var local_angle_rad: float = PI * 0.5
var beam_active: bool = false
var beam_end_local: Vector2 = Vector2.ZERO
var beam_muzzle_local: Vector2 = Vector2(0, -18)
var hit_surface: bool = false

var base_spr: Sprite2D = null
var head_spr: Sprite2D = null
var tex_beam_cap: Texture2D = null
var tex_beam_shaft: Texture2D = null
var impact_frames: Array[Texture2D] = []
var lightning_frames: Array[Texture2D] = []
var impact_timer: float = 0.0
var lightning_timer: float = 0.0
var lightning_idx: int = 0

func _ready() -> void:
	local_angle_rad = deg_to_rad(fixed_angle)

	var base_tex := _load_tex("res://assets/sprites/dynamic/DynamicObject_114.png")
	if base_tex:
		base_spr = Sprite2D.new()
		base_spr.texture = base_tex
		base_spr.centered = true
		base_spr.z_index = 2
		add_child(base_spr)

	var head_tex := _load_tex("res://assets/sprites/dynamic/DynamicObject_114/S01/001.png")
	if head_tex:
		head_spr = Sprite2D.new()
		head_spr.texture = head_tex
		head_spr.position = Vector2(0, -10)
		head_spr.z_index = 1
		add_child(head_spr)

	tex_beam_cap = _load_tex("res://assets/sprites/dynamic/DynamicObject_114/S02/002.png")
	tex_beam_shaft = _load_tex("res://assets/sprites/dynamic/DynamicObject_114/S02/001.png")
	for i in range(1, 5):
		var lt := _load_tex("res://assets/sprites/dynamic/DynamicObject_114/S03/%03d.png" % i)
		if lt:
			lightning_frames.append(lt)
	for i in range(1, 21):
		var imp := _load_tex("res://assets/sprites/dynamic/DynamicObject_114/S04/%03d.png" % i)
		if imp:
			impact_frames.append(imp)

func _load_tex(res_path: String) -> Texture2D:
	var gp := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(gp):
		var img := Image.load_from_file(gp)
		if img:
			return ImageTexture.create_from_image(img)
	return null

func _motion_fraction(t_total: float) -> float:
	if t_total < lag_time:
		return 0.0
	var cyc := maxf(0.01, cycle_time)
	var ph := maxf(0.0, pause_half)
	var pe := maxf(0.0, pause_end)
	var period := cyc + ph + pe
	var t := fmod(t_total - lag_time, period)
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
	time_accum += delta
	impact_timer = fmod(impact_timer + delta, 20.0 / 60.0)
	lightning_timer += delta
	if lightning_timer >= 1.0 / 12.0 and lightning_frames.size() > 0:
		lightning_timer -= 1.0 / 12.0
		lightning_idx = (lightning_idx + 1) % lightning_frames.size()

	var player: Node2D = null
	var tree := get_tree()
	if tree:
		var players := tree.get_nodes_in_group("player")
		if players.size() > 0 and is_instance_valid(players[0]):
			player = players[0]

	var body_angle := global_rotation
	if has_fixed_angle:
		local_angle_rad = deg_to_rad(fixed_angle)
	elif has_cycle:
		if time_accum >= lag_time:
			var frac := _motion_fraction(time_accum)
			local_angle_rad = deg_to_rad(min_angle + (max_angle - min_angle) * frac)
	elif player:
		var to_role := player.global_position - global_position
		var target := atan2(-to_role.y, to_role.x) + body_angle + PI * 0.5
		target -= floor(target / TAU) * TAU
		target = clampf(target - PI * 0.5, 0.0, PI)
		local_angle_rad += (target - local_angle_rad) * clampf(delta * 5.0, 0.0, 1.0)

	if head_spr:
		head_spr.rotation = PI * 0.5 - local_angle_rad

	var dist_to_player := INF
	if player:
		dist_to_player = global_position.distance_to(player.global_position)

	if active_range >= 0.0 and dist_to_player > active_range:
		beam_active = false
		hit_surface = false
		queue_redraw()
		return

	# Compute beam direction in world coords: local angle is Cocos Y-up relative to body
	var world_beam_angle := body_angle - local_angle_rad
	var dir := Vector2(cos(world_beam_angle), sin(world_beam_angle)).normalized()
	beam_muzzle_local = Vector2(cos(-local_angle_rad), sin(-local_angle_rad)) * 18.0
	var start_world := to_global(beam_muzzle_local)
	var max_dist := 3200.0
	var end_world := start_world + dir * max_dist
	hit_surface = false
	beam_active = true

	var space := get_world_2d().direct_space_state
	if space:
		var query := PhysicsRayQueryParameters2D.create(start_world, end_world, 1 | 2)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			end_world = hit["position"]
			hit_surface = true
			var collider: Object = hit.get("collider", null)
			if collider and collider is Node and collider.is_in_group("player") and collider.has_method("kill"):
				collider.kill()

	beam_end_local = to_local(end_world)
	queue_redraw()

func _draw() -> void:
	if not beam_active:
		return
	var span := beam_end_local - beam_muzzle_local
	var length := span.length()
	if length <= 1.0:
		return
	var beam_rot := span.angle() + PI * 0.5

	if tex_beam_shaft:
		draw_set_transform(beam_muzzle_local, beam_rot, Vector2.ONE)
		var cap_len := minf(9.0, length)
		if tex_beam_cap:
			var cw := float(tex_beam_cap.get_width()) * 0.5
			draw_texture_rect(tex_beam_cap, Rect2(-cw * 0.5, -cap_len, cw, cap_len), false)
		if length > 9.0:
			var sw := float(tex_beam_shaft.get_width()) * 0.5
			draw_texture_rect(tex_beam_shaft, Rect2(-sw * 0.5, -length, sw, length - 9.0), false)
			if lightning_frames.size() > 0:
				var lt := lightning_frames[lightning_idx]
				var lw := float(lt.get_width()) * 0.5
				var lh := float(lt.get_height()) * 0.5 * minf((length - 9.0) / 53.0, 1.0)
				draw_texture_rect(lt, Rect2(-lw * 0.5, -9.0 - lh, lw, lh), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_line(beam_muzzle_local, beam_end_local, Color(1.0, 0.25, 0.35, 0.9), 4.0)

	if hit_surface and impact_frames.size() > 0:
		var idx := int(impact_timer * 60.0) % impact_frames.size()
		var imp := impact_frames[idx]
		draw_texture_rect(imp, Rect2(beam_end_local - Vector2(16, 16), Vector2(32, 32)), false)
