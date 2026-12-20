class_name WindArea
extends Area2D
## Wind / Fan stream in FlyMe2TheMoon (SeqID 8, 24, 25)
## Applies proportional envelope force (-Strength * 32 * inside/6 rotated by angle)
## and renders scrolling wind-flow textures + drifting leaf sprites.

@export var seq_id: int = 8
@export var num_blocks: int = 1
@export var strength: float = 20.0
@export var fade_str: String = "00"

var field_size: Vector2 = Vector2(64.0, 64.0)
var flow_tex: Texture2D = null
var leaf_tex: Texture2D = null
var scroll_offset: float = 0.0
var leaves: Array = []
var wind_opacity: float = 0.8

func _ready() -> void:
	collision_layer = 8
	collision_mask = 1

	var h := 64.0
	if seq_id == 24:
		h = 128.0
	elif seq_id == 25:
		h = 256.0
	var blocks: int = maxi(1, num_blocks)
	field_size = Vector2(64.0 * float(blocks), h)

	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = field_size
	col.shape = rect
	add_child(col)

	var s_ratio: float = clamp(strength / 20.0, 0.25, 2.0)
	wind_opacity = clamp(0.236 + 0.764 * clamp(strength / 20.0, 0.5, 1.0), 0.25, 1.0)

	var base_folder := "res://assets/sprites/dynamic/DynamicObject_%03d" % seq_id
	flow_tex = _load_tex("%s/002.png" % base_folder)
	leaf_tex = _load_tex("%s/003.png" % base_folder)

	var leaf_count: int = max(1, (blocks / 2) * (1 if seq_id == 8 else (2 if seq_id == 24 else 3)))
	for i in range(leaf_count):
		leaves.append({
			"x": randf_range(-field_size.x * 0.45, field_size.x * 0.45),
			"y": randf_range(-field_size.y * 0.4, field_size.y * 0.4),
			"rot": randf_range(0.0, TAU),
			"speed": 220.0 * s_ratio * randf_range(0.85, 1.15),
			"scale": randf_range(0.7, 1.1),
		})

func _load_tex(res_path: String) -> Texture2D:
	var gp := ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(gp):
		var img := Image.load_from_file(gp)
		if img:
			return ImageTexture.create_from_image(img)
	return null

func _physics_process(delta: float) -> void:
	var s_ratio: float = clamp(strength / 20.0, 0.25, 2.0)
	scroll_offset = fmod(scroll_offset + delta * 180.0 * s_ratio, 384.0)

	for lf in leaves:
		lf["x"] -= float(lf["speed"]) * delta
		lf["y"] += sin(scroll_offset * 0.05 + float(lf["rot"])) * 24.0 * delta
		lf["rot"] += delta * 4.5
		if lf["x"] < -field_size.x * 0.5:
			lf["x"] = field_size.x * 0.5
			lf["y"] = randf_range(-field_size.y * 0.4, field_size.y * 0.4)

	queue_redraw()

	# Original wind_field.h: sample 6 points of role envelope (x in {-16/3, 16/3}, y in {0.75, -14.5, -29.75})
	var rad := rotation
	for body in get_overlapping_bodies():
		if body.is_in_group("player") and body is RigidBody2D:
			var inside := 0
			var bpos := body.global_position
			for sx in [-16.0 / 3.0, 16.0 / 3.0]:
				for sy in [0.75, -14.5, -29.75]:
					var local_p := (bpos + Vector2(sx, sy) - global_position).rotated(-rad)
					if abs(local_p.x) <= field_size.x * 0.5 and abs(local_p.y) <= field_size.y * 0.5:
						inside += 1
			if inside > 0:
				var force_local := Vector2(-strength * 32.0 * float(inside) / 6.0, 0.0)
				body.apply_central_force(force_local.rotated(rad))

func _draw() -> void:
	var hw := field_size.x * 0.5
	var hh := field_size.y * 0.5
	if flow_tex:
		var tw := float(flow_tex.get_width())
		var row_h: float = min(field_size.y, 128.0)
		var y := -hh
		while y < hh - 0.5:
			var x := -hw
			while x < hw - 0.5:
				var slice_w: float = min(64.0, hw - x)
				var sx := fposmod(scroll_offset + (x + hw), tw)
				if sx + slice_w > tw:
					sx = fmod(sx, max(1.0, tw - slice_w))
				var alpha := wind_opacity
				if fade_str.length() >= 1 and fade_str[0] == "1" and x > hw - 32.0:
					alpha *= clamp((hw - x) / 32.0, 0.1, 1.0)
				if fade_str.length() >= 2 and fade_str[1] == "1" and x < -hw + 32.0:
					alpha *= clamp((x + hw + 16.0) / 48.0, 0.1, 1.0)
				draw_texture_rect_region(
					flow_tex,
					Rect2(x, y, slice_w, row_h),
					Rect2(sx, 0.0, slice_w, float(flow_tex.get_height())),
					Color(1, 1, 1, alpha)
				)
				x += slice_w
			y += row_h
	else:
		draw_rect(Rect2(-hw, -hh, field_size.x, field_size.y), Color(0.7, 0.9, 1.0, 0.2))

	if leaf_tex:
		var lw := float(leaf_tex.get_width())
		var lh := float(leaf_tex.get_height())
		for lf in leaves:
			var lx: float = lf["x"]
			var ly: float = lf["y"]
			var alpha: float = wind_opacity * clamp(min(lx + hw, hw - lx) / 32.0, 0.0, 1.0)
			draw_set_transform(Vector2(lx, ly), float(lf["rot"]), Vector2.ONE * float(lf["scale"]))
			draw_texture(leaf_tex, Vector2(-lw * 0.5, -lh * 0.5), Color(1, 1, 1, alpha))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
