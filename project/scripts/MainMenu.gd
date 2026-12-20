extends CanvasLayer

const PlayerData = preload("res://scripts/PlayerData.gd")

signal play_pressed
signal level_select_pressed
signal options_pressed

@onready var bg: TextureRect = $Background
@onready var title_logo: TextureRect = $TitleLogo
@onready var tap_prompt: TextureRect = $TapPrompt
@onready var tap_button: Button = $TapButton
@onready var menu_container: CenterContainer = $CenterContainer
@onready var btn_play: TextureButton = $CenterContainer/VBoxContainer/BtnPlay
@onready var btn_lvl_select: TextureButton = $CenterContainer/VBoxContainer/BtnLevelSelect
@onready var btn_options: TextureButton = $CenterContainer/VBoxContainer/BtnOptions

var showing_menu: bool = false
var pulse_time: float = 0.0

func _ready() -> void:
	if bg:
		bg.texture = PlayerData.get_texture("res://assets/sprites/ui/mainBg2-hd.png")
	if title_logo:
		title_logo.texture = PlayerData.get_texture("res://assets/sprites/ui/mainTitle2-hd.png")
	if tap_prompt:
		tap_prompt.texture = PlayerData.get_texture("res://assets/sprites/ui/mainMenu/tapBtn.png")
	if tap_button:
		tap_button.pressed.connect(_on_tap_to_start)

	if btn_play:
		btn_play.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/play_up.png")
		btn_play.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/play_down.png")
		btn_play.pressed.connect(_on_btn_play_pressed)

	if btn_lvl_select:
		btn_lvl_select.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/lvlselect_up.png")
		btn_lvl_select.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/lvlselect_down.png")
		btn_lvl_select.pressed.connect(_on_btn_lvl_select_pressed)

	if btn_options:
		btn_options.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/options_up.png")
		btn_options.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/options_down.png")
		btn_options.pressed.connect(_on_btn_options_pressed)

	_apply_phase(false)

func _process(delta: float) -> void:
	if visible and not showing_menu and tap_prompt:
		pulse_time += delta * 3.0
		tap_prompt.modulate.a = 0.45 + 0.55 * (0.5 + 0.5 * sin(pulse_time))

func _apply_phase(menu_open: bool) -> void:
	showing_menu = menu_open
	if title_logo:
		title_logo.visible = not menu_open
	if tap_prompt:
		tap_prompt.visible = not menu_open
	if tap_button:
		tap_button.visible = not menu_open
	if menu_container:
		menu_container.visible = menu_open

func _on_tap_to_start() -> void:
	_play_click_sfx()
	_apply_phase(true)

func _play_click_sfx() -> void:
	if PlayerData.sound_enabled:
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load("res://assets/audio/7-4.wav")
		sfx.volume_db = -2.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()

func _on_btn_play_pressed() -> void:
	_play_click_sfx()
	play_pressed.emit()

func _on_btn_lvl_select_pressed() -> void:
	_play_click_sfx()
	level_select_pressed.emit()

func _on_btn_options_pressed() -> void:
	_play_click_sfx()
	options_pressed.emit()
