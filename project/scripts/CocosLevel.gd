class_name CocosLevel
extends Node2D

const Carrier = preload("res://scripts/Carrier.gd")
const SpikeHazard = preload("res://scripts/SpikeHazard.gd")
const Spinner = preload("res://scripts/Spinner.gd")
const Breakable = preload("res://scripts/Breakable.gd")
const Portal = preload("res://scripts/Portal.gd")
const WindArea = preload("res://scripts/WindArea.gd")
const Launcher = preload("res://scripts/Launcher.gd")
const AreaTrigger = preload("res://scripts/AreaTrigger.gd")
const TimeBomb = preload("res://scripts/TimeBomb.gd")
const LaserHazard = preload("res://scripts/LaserHazard.gd")

signal level_loaded(level_id: int)
signal role_reached_moon
signal role_died
signal item_collected(item_type: int, position: Vector2)

@export var current_level_id: int = 1
@export var player_scene: PackedScene

var map_width: float = 960.0
var map_height: float = 1440.0
var suite_id: int = 1
var born_point: Vector2 = Vector2.ZERO

var edge_data: Dictionary = {}
var player_instance: Node2D = null
var texture_cache: Dictionary = {}

# Dynamic object registry for trigger targeting and carrier attachment
var dynamic_objects_by_id: Dictionary = {}
var parallax_groups: Dictionary = {}
var is_level_frozen: bool = false

# Layer containers with explicit z-index separation
var layer_sky: Node2D
var layer_background: Node2D
var layer_farground: Node2D
var layer_static: StaticBody2D
var layer_areas: Node2D
var layer_texture: Node2D
var layer_dynamic: Node2D
var layer_items: Node2D
var layer_foreground: Node2D

# ── Bootstrap ────────────────────────────────────────────────────────

func _ready() -> void:
	load_edge_data()
	setup_layer_containers()
	if current_level_id > 0:
		load_level(current_level_id)

func load_edge_data() -> void:
	var file = FileAccess.open("res://data/edge_data.json", FileAccess.READ)
	if file:
		var parsed = JSON.parse_string(file.get_as_text())
		if parsed is Dictionary:
			edge_data = parsed
		file.close()

func setup_layer_containers() -> void:
	for c in get_children():
		c.queue_free()

	layer_sky        = _make_layer("SkyGradient",    -400)
	layer_background = _make_layer("Background",     -300)
	layer_farground  = _make_layer("Farground",      -200)

	layer_static = StaticBody2D.new()
	layer_static.name = "StaticCollision"
	layer_static.collision_layer = 2
	layer_static.collision_mask = 1
	layer_static.z_index = -100
	add_child(layer_static)

	layer_areas      = _make_layer("Areas",            50)
	layer_texture    = _make_layer("Texture",           0)
	layer_dynamic    = _make_layer("DynamicObjects",   100)
	layer_items      = _make_layer("Items",            200)
	layer_foreground = _make_layer("Foreground",       300)

func _make_layer(n: String, z: int) -> Node2D:
	var nd = Node2D.new()
	nd.name = n
	nd.z_index = z
	add_child(nd)
	return nd

# ── Level load ───────────────────────────────────────────────────────

func clear_level() -> void:
	unfreeze_level()
	texture_cache.clear()
	dynamic_objects_by_id.clear()
	parallax_groups.clear()
	for container in [layer_sky, layer_background, layer_farground, layer_static,
			layer_areas, layer_texture, layer_dynamic, layer_items, layer_foreground]:
		if container:
			for child in container.get_children():
				container.remove_child(child)
				child.queue_free()
	if player_instance and is_instance_valid(player_instance):
		remove_child(player_instance)
		player_instance.queue_free()
		player_instance = null

func _set_subtree_frozen(root_node: Node, frozen: bool) -> void:
	if not is_instance_valid(root_node):
		return
	root_node.set_physics_process(not frozen)
	root_node.set_process(not frozen)
	root_node.set_process_input(not frozen)
	root_node.set_process_unhandled_input(not frozen)
	if frozen:
		if root_node is RigidBody2D:
			root_node.linear_velocity = Vector2.ZERO
			root_node.angular_velocity = 0.0
			root_node.gravity_scale = 0.0
			root_node.set_deferred("freeze", true)
		elif root_node is AnimatedSprite2D:
			root_node.pause()
		elif root_node is TimeBomb:
			root_node.is_frozen = true
	else:
		if root_node is RigidBody2D:
			root_node.set_deferred("freeze", false)
		elif root_node is TimeBomb:
			root_node.is_frozen = false
	for child in root_node.get_children():
		_set_subtree_frozen(child, frozen)

func freeze_level() -> void:
	is_level_frozen = true
	if player_instance and is_instance_valid(player_instance):
		if player_instance.has_method("freeze_completely"):
			player_instance.freeze_completely()
		elif player_instance.has_method("set_input_enabled"):
			player_instance.set_input_enabled(false)

	for obj in dynamic_objects_by_id.values():
		_set_subtree_frozen(obj, true)

	for container in [layer_dynamic, layer_areas, layer_items]:
		if container:
			_set_subtree_frozen(container, true)

	var tree := get_tree()
	if tree:
		for proj in tree.get_nodes_in_group("projectiles"):
			_set_subtree_frozen(proj, true)

func unfreeze_level() -> void:
	is_level_frozen = false
	if player_instance and is_instance_valid(player_instance):
		if player_instance is RigidBody2D:
			player_instance.set_deferred("freeze", false)
			player_instance.gravity_scale = 1.0
		player_instance.set_physics_process(true)
		player_instance.set_process_unhandled_input(true)

	for obj in dynamic_objects_by_id.values():
		_set_subtree_frozen(obj, false)

	for container in [layer_dynamic, layer_areas, layer_items]:
		if container:
			_set_subtree_frozen(container, false)

func load_level(level_id: int) -> bool:
	if not layer_sky:
		load_edge_data()
		setup_layer_containers()
	clear_level()
	current_level_id = level_id

	var path = "res://data/levels/Level_%03d.xml" % level_id
	if not FileAccess.file_exists(path):
		push_error("Level XML not found: %s" % path)
		return false

	var parser = XMLParser.new()
	if parser.open(path) != OK:
		push_error("Failed to parse level XML: %s" % path)
		return false

	var cur_layer_name := ""
	var cur_layer_type := -1
	var cur_layer_w := 960.0
	var cur_layer_h := 1440.0
	suite_id = 1

	var layer_objs: Dictionary = {}
	var cur_obj: Dictionary = {}
	var cur_trigger: Dictionary = {}

	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT:
			continue
		var tag = parser.get_node_name()

		if tag == "Map":
			if parser.has_attribute("Width"):
				map_width = parser.get_named_attribute_value("Width").to_float()
			if parser.has_attribute("Height"):
				map_height = parser.get_named_attribute_value("Height").to_float()
		elif tag == "Suite":
			if parser.has_attribute("ID"):
				suite_id = parser.get_named_attribute_value("ID").to_int()
		elif tag == "BornPoint":
			var bx = parser.get_named_attribute_value("X").to_float()
			var by = parser.get_named_attribute_value("Y").to_float()
			born_point = Vector2(bx, map_height - by)
		elif tag == "Layer":
			cur_layer_name = parser.get_named_attribute_value_safe("Name")
			cur_layer_type = parser.get_named_attribute_value_safe("Type").to_int()
			cur_layer_w = parser.get_named_attribute_value_safe("Width").to_float()
			cur_layer_h = parser.get_named_attribute_value_safe("Height").to_float()
			if cur_layer_w == 0: cur_layer_w = map_width
			if cur_layer_h == 0: cur_layer_h = map_height
			cur_obj = {}
			cur_trigger = {}
		elif tag == "Obj":
			cur_trigger = {}
			var obj_info = {
				"id": parser.get_named_attribute_value_safe("ID").to_int() if parser.has_attribute("ID") else -1,
				"x": parser.get_named_attribute_value_safe("X").to_float(),
				"y": parser.get_named_attribute_value_safe("Y").to_float(),
				"w": parser.get_named_attribute_value_safe("Width").to_float() if parser.has_attribute("Width") else 0.0,
				"h": parser.get_named_attribute_value_safe("Height").to_float() if parser.has_attribute("Height") else 0.0,
				"seq": parser.get_named_attribute_value_safe("SeqID").to_int() if parser.has_attribute("SeqID") else 0,
				"rot": parser.get_named_attribute_value_safe("Rotation").to_float() if parser.has_attribute("Rotation") else 0.0,
				"flip_x": parser.get_named_attribute_value_safe("IsXFlipped").to_lower() == "true",
				"flip_y": parser.get_named_attribute_value_safe("IsYFlipped").to_lower() == "true",
				"depth": parser.get_named_attribute_value_safe("Depth").to_int() if parser.has_attribute("Depth") else 0,
				"lname": cur_layer_name,
				"ltype": cur_layer_type,
				"lw": cur_layer_w,
				"lh": cur_layer_h,
				"info": {},
				"triggers": []
			}
			cur_obj = obj_info
			if not layer_objs.has(cur_layer_type):
				layer_objs[cur_layer_type] = []
			layer_objs[cur_layer_type].append(obj_info)
		elif tag == "Info":
			if not cur_obj.is_empty():
				for i in range(parser.get_attribute_count()):
					cur_obj["info"][parser.get_attribute_name(i)] = parser.get_attribute_value(i)
		elif tag == "Trigger":
			if not cur_obj.is_empty():
				cur_trigger = { "actions": [] }
				for i in range(parser.get_attribute_count()):
					cur_trigger[parser.get_attribute_name(i)] = parser.get_attribute_value(i)
				cur_obj["triggers"].append(cur_trigger)
		elif tag == "Action":
			if not cur_trigger.is_empty():
				var act = {}
				for i in range(parser.get_attribute_count()):
					act[parser.get_attribute_name(i)] = parser.get_attribute_value(i)
				cur_trigger["actions"].append(act)

	# 1. Spawn sky gradient behind the level
	_create_sky_gradient()

	# 2. Sort each layer's objects by Depth, then spawn in order
	for ltype in layer_objs:
		var objs: Array = layer_objs[ltype]
		objs.sort_custom(func(a, b): return a["depth"] < b["depth"])
		for o in objs:
			_spawn_object(o)

	# 3. Attach carriables to their designated carriers
	for o in layer_objs.get(4, []):
		if o["info"].has("CarrierID"):
			var cid = o["info"]["CarrierID"].to_int()
			var oid = o["id"]
			if dynamic_objects_by_id.has(cid) and dynamic_objects_by_id.has(oid):
				var carrier = dynamic_objects_by_id[cid]
				var attach_target: Node2D = carrier
				if carrier is Spinner and carrier.body_node:
					attach_target = carrier.body_node
				var child_obj = dynamic_objects_by_id[oid]
				var local_pos = child_obj.global_position - attach_target.global_position
				child_obj.reparent(attach_target)
				child_obj.position = local_pos

	# 4. Spawn player at BornPoint
	spawn_player()
	_update_parallax()
	level_loaded.emit(level_id)
	return true

func _process(_delta: float) -> void:
	if not is_level_frozen:
		_update_parallax()

func _calc_parallax_offset(cam_coord: float, viewport_extent: float, layer_extent: float, world_extent: float) -> float:
	var travel := maxf(0.0, layer_extent - viewport_extent)
	var range_val := maxf(0.0, world_extent - viewport_extent)
	var scroll := clampf(cam_coord / range_val, 0.0, 1.0) * travel if range_val > 0.0 else 0.0
	return cam_coord + maxf(0.0, (viewport_extent - layer_extent) * 0.5) - scroll

func _update_parallax() -> void:
	if parallax_groups.is_empty():
		return
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp else Vector2(640.0, 960.0)
	var zoom := Vector2(1.6, 1.6)
	var cam_center := Vector2(vp_size.x * 0.5, map_height - vp_size.y * 0.5)
	if player_instance and is_instance_valid(player_instance) and player_instance.has_node("Camera2D"):
		var cam: Camera2D = player_instance.get_node("Camera2D")
		zoom = cam.zoom
		cam_center = cam.get_screen_center_position() if vp else cam.global_position
	var view_w := vp_size.x / maxf(0.1, zoom.x)
	var view_h := vp_size.y / maxf(0.1, zoom.y)
	var view_tl := Vector2(
		clampf(cam_center.x - view_w * 0.5, 0.0, maxf(0.0, map_width - view_w)),
		clampf(cam_center.y - view_h * 0.5, 0.0, maxf(0.0, map_height - view_h))
	)
	for g in parallax_groups.values():
		var nd: Node2D = g["node"]
		if is_instance_valid(nd):
			var lw: float = g["lw"]
			var lh: float = g["lh"]
			nd.position = Vector2(
				_calc_parallax_offset(view_tl.x, view_w, lw, map_width),
				_calc_parallax_offset(view_tl.y, view_h, lh, map_height)
			)

func _create_sky_gradient() -> void:
	var top_color: Color
	var bottom_color: Color

	match suite_id:
		1: # Pink-violet twilight
			top_color = Color8(139, 64, 113)
			bottom_color = Color8(225, 116, 177)
		2: # Golden amber sunset
			top_color = Color8(224, 151, 48)
			bottom_color = Color8(225, 196, 115)
		3: # Teal-blue sky
			top_color = Color8(6, 126, 142)
			bottom_color = Color8(75, 153, 213)
		_: # Deep blue night
			top_color = Color8(32, 99, 175)
			bottom_color = Color8(58, 130, 191)

	var poly = Polygon2D.new()
	poly.name = "Sky"
	poly.polygon = PackedVector2Array([
		Vector2(0, 0),
		Vector2(map_width, 0),
		Vector2(map_width, map_height),
		Vector2(0, map_height)
	])
	poly.vertex_colors = PackedColorArray([
		top_color,
		top_color,
		bottom_color,
		bottom_color
	])
	layer_sky.add_child(poly)

# ── Object spawning ──────────────────────────────────────────────────

func _spawn_object(o: Dictionary) -> void:
	var ltype: int   = o["ltype"]
	var lw: float    = o["lw"]
	var lh: float    = o["lh"]
	var ox: float    = o["x"]
	var oy: float    = o["y"]
	var seq: int     = o["seq"]
	var rot: float   = o["rot"]
	var flip_x: bool = o["flip_x"]
	var flip_y: bool = o["flip_y"]

	var gx = ox
	var gy = map_height - oy

	match ltype:
		0, 1: # Background / Farground (parallax layers placed at native lw x lh)
			var prefix = "Background" if ltype == 0 else "Farground"
			var path = "res://assets/sprites/suite_%d/%s_%03d.png" % [suite_id, prefix, seq]
			var key := "%d:%s" % [ltype, o["lname"]]
			if not parallax_groups.has(key):
				var pnode := Node2D.new()
				pnode.name = "Parallax_%s" % o["lname"]
				(layer_background if ltype == 0 else layer_farground).add_child(pnode)
				parallax_groups[key] = {"node": pnode, "lw": lw, "lh": lh}
			var spr = _make_sprite(path, Vector2(ox, lh - oy), rot, flip_x, flip_y)
			if spr:
				parallax_groups[key]["node"].add_child(spr)

		2: # StaticObject — collision geometry
			var edge_key = str(seq)
			if edge_data.has(edge_key):
				var pts: Array = edge_data[edge_key]
				var packed = PackedVector2Array()
				for pt in pts:
					var px: float = pt[0]
					var py: float = pt[1]
					if flip_x:
						px = -px
					if flip_y:
						py = -py
					packed.append(Vector2(px, -py))
				var poly = CollisionPolygon2D.new()
				poly.build_mode = CollisionPolygon2D.BUILD_SEGMENTS
				poly.polygon = packed
				poly.position = Vector2(gx, gy)
				poly.rotation_degrees = rot
				layer_static.add_child(poly)

		3, 6: # Texture / Foreground
			var prefix = "Texture" if ltype == 3 else "Foreground"
			var path = "res://assets/sprites/suite_%d/%s_%03d.png" % [suite_id, prefix, seq]
			var spr = _make_sprite(path, Vector2(gx, gy), rot, flip_x, flip_y)
			if spr:
				(layer_texture if ltype == 3 else layer_foreground).add_child(spr)

		4: # DynamicObject
			match seq:
				101:
					_spawn_moon(o)
				111:
					_spawn_spike(o)
				105, 106, 107:
					_spawn_carrier(o)
				108, 109, 110, 117:
					_spawn_spinner(o)
				8, 24, 25:
					_spawn_wind(o)
				115:
					_spawn_portal(o)
				114:
					_spawn_laser(o)
				112, 113:
					_spawn_launcher(o)
				116:
					_spawn_bomb(o)
				_:
					_spawn_dynamic_generic(o)

		5: # Item
			_spawn_item(seq, ox, oy)

		8: # Area Trigger
			_spawn_area_trigger(o)

# ── Dynamic Object Implementations ───────────────────────────────────

func _spawn_moon(o: Dictionary) -> void:
	var path = "res://assets/sprites/dynamic/DynamicObject_101.png"
	var tex = get_texture(path)
	var w = float(tex.get_width()) if tex else 172.0
	var h = float(tex.get_height()) if tex else 172.0
	var center = _cocos_to_godot_center(o["x"], o["y"], w, h, o["rot"])

	var area = Area2D.new()
	area.name = "Moon"
	area.position = center
	area.collision_layer = 4
	area.collision_mask = 1

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	area.add_child(spr)

	var glow_tex = get_texture("res://assets/sprites/dynamic/DynamicObject_101/002.png")
	if glow_tex:
		var glow = Sprite2D.new()
		glow.texture = glow_tex
		glow.centered = true
		glow.modulate.a = 0.0
		area.add_child(glow)
		area.set_meta("glow_sprite", glow)

	var col = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = 48.0 # Original 1.5m * 32 px/m
	col.shape = circle
	area.add_child(col)

	area.body_entered.connect(func(body):
		if body.is_in_group("player"):
			if body.has_method("set_input_enabled"):
				body.set_input_enabled(false)
			if body.has_method("play_role_effect"):
				body.play_role_effect("moon")
			freeze_level.call_deferred()
			role_reached_moon.emit()
	)
	layer_dynamic.add_child(area)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = area

func _spawn_spike(o: Dictionary) -> void:
	var path = "res://assets/sprites/dynamic/DynamicObject_111.png"
	var tex = get_texture(path)
	var center = _cocos_to_godot_center(o["x"], o["y"], 32.0, 32.0, o["rot"])

	var hazard = SpikeHazard.new()
	hazard.name = "Spike_%d" % o["id"]
	hazard.position = center
	hazard.rotation_degrees = o["rot"]

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	hazard.add_child(spr)

	var col = CollisionShape2D.new()
	var rect = RectangleShape2D.new()
	rect.size = Vector2(26.0, 26.0)
	col.shape = rect
	hazard.add_child(col)

	layer_dynamic.add_child(hazard)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = hazard

func _spawn_carrier(o: Dictionary) -> void:
	var seq = o["seq"]
	var info: Dictionary = o["info"]
	var is_locked := float(info.get("Lock", "0")) != 0.0
	var path = "res://assets/sprites/dynamic/DynamicObject_%03d/004.png" % seq if is_locked else "res://assets/sprites/dynamic/DynamicObject_%03d.png" % seq
	var tex = get_texture(path)
	if not tex:
		tex = get_texture("res://assets/sprites/dynamic/DynamicObject_%03d.png" % seq)
	var w = float((seq - 104) * 32)
	var h = 32.0

	var center = _cocos_to_godot_center(o["x"], o["y"], w, h, o["rot"])

	var info_x = float(info.get("X", "0"))
	var info_y = float(info.get("Y", "0"))
	var cycle = float(info.get("Cycle", "4"))
	var rate = float(info.get("Rate", "2"))
	var lag = float(info.get("Lag", "0"))
	var pause_half = float(info.get("PauseHalf", "0"))
	var pause_end = float(info.get("PauseEnd", "0"))
	var spikes = info.get("Spikes", "0000")

	var carrier = Carrier.new()
	carrier.name = "Carrier_%d" % o["id"]
	carrier.carrier_id = o["id"]
	carrier.seq_id = seq
	carrier.start_pos = center
	carrier.end_pos = center + Vector2(info_x, -info_y)
	carrier.cycle_time = cycle
	carrier.ease_rate = rate
	carrier.lag = lag
	carrier.pause_half = pause_half
	carrier.pause_end = pause_end
	carrier.is_locked = is_locked
	carrier.spikes_mask = spikes
	carrier.rotation_degrees = o["rot"]

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	carrier.add_child(spr)

	var col = CollisionShape2D.new()
	var rect = RectangleShape2D.new()
	rect.size = Vector2(w, h)
	col.shape = rect
	carrier.add_child(col)

	carrier.setup_spikes(w, h)
	layer_dynamic.add_child(carrier)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = carrier

func _spawn_spinner(o: Dictionary) -> void:
	var seq = o["seq"]
	var plank_w := 128.0
	match seq:
		108: plank_w = 64.0
		109: plank_w = 128.0
		110: plank_w = 256.0
		117: plank_w = 512.0

	var info: Dictionary = o["info"]
	var speed: float = float(info.get("Speed", "0"))
	var anchor: float = float(info.get("Anchor", "0.5"))
	var plank_mass: float = float(info.get("Mass", "-1"))
	var angular_damping: float = float(info.get("AngularDamping", "1.6"))
	var is_stable: bool = float(info.get("Stable", info.get("stable", "0"))) != 0.0

	var anchor_norm: float = float(anchor) - 0.5
	var margin: float = 16.0 / plank_w
	var use_end_tex: bool = (anchor_norm < -0.5 + margin) or (anchor_norm > 0.5 - margin)
	var path = "res://assets/sprites/dynamic/DynamicObject_%03d/%s" % [seq, "002.png" if use_end_tex else "001.png"]
	var tex = get_texture(path)
	if not tex:
		tex = get_texture("res://assets/sprites/dynamic/DynamicObject_%03d.png" % seq)
	var pivot_tex = get_texture("res://assets/sprites/dynamic/DynamicObject_%03d/S01/001.png" % seq)

	var visual_w = float(tex.get_width()) if tex else plank_w
	var visual_h = float(tex.get_height()) if tex else 12.0
	var center = _cocos_to_godot_center(o["x"], o["y"], visual_w, visual_h, o["rot"])
	var pivot_off = clampf(anchor_norm * plank_w, -plank_w * 0.5 + 4.0, plank_w * 0.5 - 4.0)
	var rad = deg_to_rad(o["rot"])
	var pivot_world = center + Vector2(pivot_off, 0.0).rotated(rad)

	var spinner = Spinner.new()
	spinner.name = "Spinner_%d" % o["id"]
	spinner.speed = speed
	spinner.anchor_ratio = anchor
	spinner.plank_width = plank_w
	spinner.pivot_offset_x = pivot_off
	spinner.plank_mass = plank_mass
	spinner.angular_damping = angular_damping
	spinner.is_stable = is_stable
	spinner.position = pivot_world
	spinner.rotation_degrees = o["rot"]
	spinner.setup_seesaw(tex, pivot_tex, anchor_norm > 0.5 - margin)

	layer_dynamic.add_child(spinner)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = spinner

func _spawn_portal(o: Dictionary) -> void:
	var path = "res://assets/sprites/dynamic/DynamicObject_115.png"
	var tex = get_texture(path)
	var center = _cocos_to_godot_center(o["x"], o["y"], 64.0, 64.0, o["rot"])
	var info: Dictionary = o["info"]
	var target_id = int(info.get("TargetPortalID", "-1"))

	var portal = Portal.new()
	portal.name = "Portal_%d" % o["id"]
	portal.portal_id = o["id"]
	portal.target_portal_id = target_id
	portal.position = center
	portal.rotation_degrees = o["rot"]

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	portal.add_child(spr)

	var col = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = 26.0
	col.shape = circle
	portal.add_child(col)

	layer_dynamic.add_child(portal)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = portal

func _spawn_wind(o: Dictionary) -> void:
	var seq: int = o["seq"]
	var info: Dictionary = o["info"]
	var blocks := maxi(1, int(info.get("NumBlocks", "1")))
	var h := 64.0 if seq == 8 else (128.0 if seq == 24 else 256.0)
	var w := 64.0 * float(blocks)

	# First 64xH cell center, then extend left by (blocks - 1) * 64 along local X (flight_objects.cpp:157-161)
	var base_center := _cocos_to_godot_center(o["x"], o["y"], 64.0, h, o["rot"])
	var rad := deg_to_rad(o["rot"])
	var anchor := base_center + Vector2(-32.0, h * 0.5)
	var origin := anchor + Vector2(64.0 - w * 0.5, -h * 0.5).rotated(rad)

	var wind := WindArea.new()
	wind.name = "Wind_%d" % o["id"]
	wind.seq_id = seq
	wind.num_blocks = blocks
	wind.strength = float(info.get("Strength", "20"))
	wind.fade_str = info.get("Fade", "00")
	wind.position = origin
	wind.rotation_degrees = o["rot"]

	layer_dynamic.add_child(wind)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = wind

func _spawn_launcher(o: Dictionary) -> void:
	var seq: int = o["seq"]
	var path := "res://assets/sprites/dynamic/DynamicObject_%03d.png" % seq
	var tex = get_texture(path)
	var w := float(tex.get_width()) if tex else (44.0 if seq == 112 else 36.0)
	var h := float(tex.get_height()) if tex else (64.0 if seq == 112 else 41.0)
	var center = _cocos_to_godot_center(o["x"], o["y"], w, h, o["rot"])
	var info: Dictionary = o["info"]

	var launcher = Launcher.new()
	launcher.name = "Launcher_%d" % o["id"]
	launcher.seq_id = seq
	launcher.has_fixed_angle = info.has("FixedAngle")
	launcher.fixed_angle = float(info.get("FixedAngle", "90"))
	launcher.fire_interval = float(info.get("Interval", "3"))
	launcher.lag_time = float(info.get("Lag", "0"))
	launcher.seq_str = info.get("Seq", "")
	launcher.power = float(info.get("Power", "1.0" if seq == 113 else "1.5"))
	launcher.max_speed = float(info.get("MaxSpeed", "-1" if seq == 113 else "6"))
	launcher.active_range = float(info.get("ActiveRange", "1000" if seq == 113 else "800"))
	launcher.position = center
	launcher.rotation_degrees = o["rot"]

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	launcher.add_child(spr)

	if seq == 113:
		for leaf_i in [2, 3]:
			var ltex = get_texture("res://assets/sprites/dynamic/DynamicObject_113/%03d.png" % leaf_i)
			if ltex:
				var lspr = Sprite2D.new()
				lspr.texture = ltex
				lspr.position = Vector2(-10 if leaf_i == 2 else 10, -4)
				lspr.z_index = -1
				launcher.add_child(lspr)

	layer_dynamic.add_child(launcher)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = launcher

func _spawn_dynamic_generic(o: Dictionary) -> void:
	var seq = o["seq"]
	var path = "res://assets/sprites/dynamic/DynamicObject_%03d.png" % seq
	var tex = get_texture(path)
	if not tex:
		return
	var w = float(tex.get_width())
	var h = float(tex.get_height())
	var center = _cocos_to_godot_center(o["x"], o["y"], w, h, o["rot"])

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	spr.position = center
	spr.rotation_degrees = o["rot"]
	spr.flip_h = o["flip_x"]
	spr.flip_v = o["flip_y"]
	layer_dynamic.add_child(spr)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = spr

func _spawn_bomb(o: Dictionary) -> void:
	var path = "res://assets/sprites/dynamic/DynamicObject_116.png"
	var tex = get_texture(path)
	var w = 31.0
	var h = 27.0
	var center = _cocos_to_godot_center(o["x"], o["y"], w, h, o["rot"])
	var info: Dictionary = o["info"]

	var bomb = TimeBomb.new()
	bomb.name = "Bomb_%d" % o["id"]
	bomb.position = center
	bomb.rotation_degrees = o["rot"]
	bomb.alarm_time = float(info.get("Alarm", "1.0"))

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = true
	bomb.add_child(spr)
	bomb.sprite = spr

	bomb.player_killed.connect(func(): role_died.emit())

	layer_dynamic.add_child(bomb)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = bomb

func _spawn_laser(o: Dictionary) -> void:
	var tex = get_texture("res://assets/sprites/dynamic/DynamicObject_114.png")
	var w := float(tex.get_width()) if tex else 42.0
	var h := float(tex.get_height()) if tex else 54.0
	var center = _cocos_to_godot_center(o["x"], o["y"], w, h, o["rot"])
	var info: Dictionary = o["info"]

	var laser = LaserHazard.new()
	laser.name = "Laser_%d" % o["id"]
	laser.position = center
	laser.rotation_degrees = o["rot"]
	laser.active_range = float(info.get("ActiveRange", "1000"))
	laser.has_fixed_angle = info.has("FixedAngle")
	laser.fixed_angle = float(info.get("FixedAngle", "90"))
	laser.has_cycle = info.has("Cycle")
	laser.cycle_time = float(info.get("Cycle", "4"))
	laser.lag_time = float(info.get("Lag", "0"))
	laser.pause_half = float(info.get("PauseHalf", "0"))
	laser.pause_end = float(info.get("PauseEnd", "0"))
	laser.ease_rate = float(info.get("Rate", "1"))
	laser.min_angle = float(info.get("MinAngle", "0"))
	laser.max_angle = float(info.get("MaxAngle", "180"))

	layer_dynamic.add_child(laser)
	if o["id"] >= 0:
		dynamic_objects_by_id[o["id"]] = laser

func _spawn_area_trigger(o: Dictionary) -> void:
	var w = o["w"] if o["w"] > 0 else 64.0
	var h = o["h"] if o["h"] > 0 else 64.0
	var center = _cocos_to_godot_center(o["x"], o["y"], w, h, o["rot"])

	var trigger = AreaTrigger.new()
	trigger.name = "Trigger_%d" % o["id"]
	trigger.position = center
	trigger.rotation_degrees = o["rot"]

	var col = CollisionShape2D.new()
	var rect = RectangleShape2D.new()
	rect.size = Vector2(w, h)
	col.shape = rect
	trigger.add_child(col)

	for tr in o["triggers"]:
		trigger.trigger_type = tr.get("Type", "Once")
		trigger.actions = tr.get("actions", [])

	trigger.action_triggered.connect(dispatch_action)
	layer_areas.add_child(trigger)

func dispatch_action(target_str: String, action_name: String, delay: float) -> void:
	if is_level_frozen:
		return
	if delay > 0.0:
		get_tree().create_timer(delay).timeout.connect(func():
			if not is_level_frozen:
				_execute_action_direct(target_str, action_name)
		)
	else:
		_execute_action_direct(target_str, action_name)

func _execute_action_direct(target_str: String, action_name: String) -> void:
	# Format: "layer_type:obj_id" (e.g. "4:6")
	var parts = target_str.split(":")
	if parts.size() >= 2:
		var target_id = parts[1].to_int()
		if dynamic_objects_by_id.has(target_id):
			var obj = dynamic_objects_by_id[target_id]
			if is_instance_valid(obj) and obj.has_method("execute_action"):
				obj.execute_action(action_name)

func _cocos_to_godot_center(ox: float, oy: float, w: float, h: float, rot: float) -> Vector2:
	var hw = w * 0.5
	var hh = h * 0.5
	var rad = deg_to_rad(rot)
	var cos_r = cos(rad)
	var sin_r = sin(rad)
	var cx = ox + hw * cos_r - hh * sin_r
	var cy = oy + hw * sin_r + hh * cos_r
	return Vector2(cx, map_height - cy)

func _spawn_item(seq_id: int, ox: float, oy: float) -> void:
	var path = "res://assets/sprites/dynamic/Item_%03d.png" % seq_id
	var tex = get_texture(path)
	var w = float(tex.get_width()) if tex else 32.0
	var h = float(tex.get_height()) if tex else 32.0

	var center_x = ox + w * 0.5
	var center_y = oy + h * 0.5
	var gx = center_x
	var gy = map_height - center_y

	var area = Area2D.new()
	area.name = "Item_%d" % seq_id
	area.position = Vector2(gx, gy)
	area.collision_layer = 4
	area.collision_mask = 1

	var spr = Sprite2D.new()
	if tex:
		spr.texture = tex
	spr.centered = true
	area.add_child(spr)

	var col = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = 18.0 if seq_id == 3 else 12.0
	col.shape = circle
	area.add_child(col)

	area.body_entered.connect(func(body):
		if not is_level_frozen and body.is_in_group("player"):
			col.set_deferred("disabled", true)
			item_collected.emit(seq_id, Vector2(gx, gy))
			if seq_id == 3:
				area.queue_free()
			else:
				var tw = area.create_tween()
				tw.tween_property(area, "scale", Vector2(1.2, 1.2), 0.15)
				tw.parallel().tween_property(area, "modulate:a", 0.0, 0.25)
				tw.tween_callback(area.queue_free)
	)
	layer_items.add_child(area)

func spawn_player() -> void:
	if not player_scene:
		player_scene = load("res://scenes/Kiana.tscn")
	if player_scene:
		player_instance = player_scene.instantiate()

		# role_spawn: born + (25, -16), resting cleanly on floor directly below if present
		var spawn_pos = born_point + Vector2(25.0, -16.0)
		var floor_y = _find_floor_y(spawn_pos.x, born_point.y)
		if floor_y > 0.0 and floor_y - born_point.y <= 140.0:
			spawn_pos.y = floor_y - 17.92

		player_instance.position = spawn_pos
		player_instance.z_index = 150
		player_instance.died.connect(func(): role_died.emit())
		add_child(player_instance)
		if player_instance.has_method("set_camera_bounds"):
			player_instance.set_camera_bounds(map_width, map_height)

func _find_floor_y(bx: float, default_y: float) -> float:
	var best_floor_y := -1.0
	for child in layer_static.get_children():
		if child is CollisionPolygon2D:
			var poly = child.polygon
			var count = poly.size()
			for i in range(count):
				var p1 = child.transform * poly[i]
				var p2 = child.transform * poly[(i + 1) % count]
				if (p1.x <= bx and bx <= p2.x) or (p2.x <= bx and bx <= p1.x):
					if abs(p2.x - p1.x) > 0.001:
						var t = (bx - p1.x) / (p2.x - p1.x)
						var seg_y = p1.y + t * (p2.y - p1.y)
						# Check if surface is below default_y (with 20px tolerance for near surfaces)
						if seg_y >= default_y - 20.0:
							if best_floor_y < 0.0 or seg_y < best_floor_y:
								best_floor_y = seg_y
	return best_floor_y

func get_texture(res_path: String) -> Texture2D:
	if texture_cache.has(res_path):
		return texture_cache[res_path]
	var gp = ProjectSettings.globalize_path(res_path)
	if not FileAccess.file_exists(gp):
		return null
	var img = Image.load_from_file(gp)
	if img:
		var tex = ImageTexture.create_from_image(img)
		texture_cache[res_path] = tex
		return tex
	return null

func _make_sprite(path: String, pos: Vector2, rot: float, flip_x: bool, flip_y: bool) -> Node2D:
	var tex = get_texture(path)
	if not tex:
		return null

	var pivot = Node2D.new()
	pivot.position = pos
	pivot.rotation_degrees = rot

	var w = float(tex.get_width())
	var h = float(tex.get_height())

	var spr = Sprite2D.new()
	spr.texture = tex
	spr.centered = false
	spr.position = Vector2(-w if flip_x else 0.0, 0.0 if flip_y else -h)
	spr.flip_h = flip_x
	spr.flip_v = flip_y
	pivot.add_child(spr)
	return pivot
