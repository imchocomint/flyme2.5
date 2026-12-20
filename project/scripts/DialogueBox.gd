class_name DialogueBox
extends CanvasLayer
## DialogueBox for FlyMe2TheMoon
## Displays character portraits, localized dialogue with colored text, typewriter effect, and audio chime.

signal dialogue_finished(skipped: bool)

@onready var root_control: Control = $RootControl
@onready var panel_card: PanelContainer = $RootControl/BottomMargin/PanelCard
@onready var portrait_rect: TextureRect = $RootControl/BottomMargin/PanelCard/HBox/PortraitMargin/Portrait
@onready var label_name: Label = $RootControl/BottomMargin/PanelCard/HBox/VBox/LabelName
@onready var rich_text: RichTextLabel = $RootControl/BottomMargin/PanelCard/HBox/VBox/RichText
@onready var prompt_icon: Label = $RootControl/BottomMargin/PanelCard/HBox/VBox/PromptHBox/PromptIcon
@onready var btn_skip: Button = $RootControl/BottomMargin/PanelCard/BtnSkip
@onready var sfx_player: AudioStreamPlayer = $SfxPlayer

var strings_db: Dictionary = {}
var is_active: bool = false
var is_typing: bool = false
var text_tween: Tween = null
var can_advance: bool = false
var is_skipped: bool = false

var current_min_time: float = 0.0
var time_active: float = 0.0
var dialog_seq_id: int = 0

func _ready() -> void:
	layer = 90
	visible = false
	_ensure_nodes()
	if btn_skip:
		btn_skip.pressed.connect(_on_skip_pressed)

func _ensure_nodes() -> void:
	if not root_control:
		root_control = get_node_or_null("RootControl")
	if not panel_card and root_control:
		panel_card = root_control.get_node_or_null("BottomMargin/PanelCard")
	if not portrait_rect and panel_card:
		portrait_rect = panel_card.get_node_or_null("HBox/PortraitMargin/Portrait")
	if not label_name and panel_card:
		label_name = panel_card.get_node_or_null("HBox/VBox/LabelName")
	if not rich_text and panel_card:
		rich_text = panel_card.get_node_or_null("HBox/VBox/RichText")
	if not prompt_icon and panel_card:
		prompt_icon = panel_card.get_node_or_null("HBox/VBox/PromptHBox/PromptIcon")
	if not btn_skip and panel_card:
		btn_skip = panel_card.get_node_or_null("BtnSkip")
	if not sfx_player:
		sfx_player = get_node_or_null("SfxPlayer")

	if strings_db.is_empty():
		load_strings()

func load_strings() -> void:
	var path = "res://data/strings.json"
	if FileAccess.file_exists(path):
		var f = FileAccess.open(path, FileAccess.READ)
		if f:
			var txt = f.get_as_text()
			var parsed = JSON.parse_string(txt)
			if parsed is Dictionary:
				strings_db = parsed

func get_localized_string(key: String) -> String:
	if key == "~~~~~~":
		return "......"
	if strings_db.has(key):
		return strings_db[key]
	return key

func format_bbcode(text: String) -> String:
	# Convert Cocos2d color codes #cRRGGBB to BBCode [color=#RRGGBB] and #n to [/color]
	var res = text
	var regex = RegEx.new()
	regex.compile("#c([0-9a-fA-F]{6})")
	res = regex.sub(res, "[color=#$1]", true)
	res = res.replace("#n", "[/color]")
	return res

func show_dialogue(text_key: String, face_name: String, min_time: float = 0.0, fixed_time: float = 0.0) -> void:
	_ensure_nodes()
	if is_skipped:
		dialogue_finished.emit(true)
		return

	dialog_seq_id += 1
	var my_seq := dialog_seq_id
	visible = true
	is_active = true
	is_typing = true
	can_advance = false
	current_min_time = min_time
	time_active = 0.0

	# 1. Set Portrait
	var face_path = "res://assets/sprites/portraits/%s.png" % face_name
	var gp_face = ProjectSettings.globalize_path(face_path)
	if FileAccess.file_exists(gp_face):
		var img = Image.load_from_file(gp_face)
		if img:
			portrait_rect.texture = ImageTexture.create_from_image(img)
	elif FileAccess.file_exists(gp_face.replace(".png", "-hd.png")):
		var img = Image.load_from_file(gp_face.replace(".png", "-hd.png"))
		if img:
			portrait_rect.texture = ImageTexture.create_from_image(img)

	# 2. Set Name & Text
	label_name.text = "Kiana Kaslana"
	var raw_str = get_localized_string(text_key)
	var bb_text = format_bbcode(raw_str)
	rich_text.text = bb_text
	rich_text.visible_ratio = 0.0

	if prompt_icon:
		prompt_icon.visible = false

	# 3. Typewriter Animation
	if text_tween and text_tween.is_valid():
		text_tween.kill()

	var char_count = raw_str.length()
	var duration = clamp(float(char_count) * 0.025, 0.4, 2.5)

	text_tween = create_tween()
	text_tween.tween_property(rich_text, "visible_ratio", 1.0, duration)
	text_tween.finished.connect(_on_typing_finished)

	# If fixed_time is set, auto-advance after fixed_time
	if fixed_time > 0.0:
		get_tree().create_timer(fixed_time).timeout.connect(func():
			if dialog_seq_id == my_seq and is_active and not is_skipped:
				_advance()
		)

func _process(delta: float) -> void:
	if is_active:
		time_active += delta
		if time_active >= current_min_time:
			can_advance = true

func _on_typing_finished() -> void:
	is_typing = false
	rich_text.visible_ratio = 1.0
	if prompt_icon:
		prompt_icon.visible = true

func _unhandled_input(event: InputEvent) -> void:
	if not is_active or is_skipped or (get_tree() and get_tree().paused):
		return

	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_on_tap()
	elif event is InputEventScreenTouch and event.pressed:
		get_viewport().set_input_as_handled()
		_on_tap()
	elif event is InputEventKey and event.pressed and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER):
		get_viewport().set_input_as_handled()
		_on_tap()

func _on_tap() -> void:
	if is_typing:
		# Instantly finish typing
		if text_tween and text_tween.is_valid():
			text_tween.kill()
		_on_typing_finished()
	elif can_advance:
		_advance()

func _advance() -> void:
	is_active = false
	visible = false
	dialogue_finished.emit(false)

func _on_skip_pressed() -> void:
	is_skipped = true
	is_active = false
	visible = false
	if text_tween and text_tween.is_valid():
		text_tween.kill()
	dialogue_finished.emit(true)

func reset_skip() -> void:
	is_skipped = false
