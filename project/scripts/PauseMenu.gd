extends CanvasLayer

const PlayerData = preload("res://scripts/PlayerData.gd")

signal resume_pressed
signal restart_pressed
signal level_select_pressed
signal main_menu_pressed

@onready var panel_tex: TextureRect = $CenterContainer/Panel
@onready var btn_resume: TextureButton = $CenterContainer/Panel/VBox/BtnResume
@onready var btn_restart: TextureButton = $CenterContainer/Panel/VBox/BtnRestart
@onready var btn_lvl_select: TextureButton = $CenterContainer/Panel/VBox/BtnLevelSelect
@onready var btn_main_menu: TextureButton = $CenterContainer/Panel/VBox/BtnMainMenu

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	if panel_tex:
		panel_tex.texture = PlayerData.get_texture("res://assets/sprites/ui/panel_tall.png")

	if btn_resume:
		btn_resume.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/resume_up.png")
		btn_resume.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/resume_down.png")
		btn_resume.pressed.connect(_on_resume)

	if btn_restart:
		btn_restart.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/restart_up.png")
		btn_restart.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/restart_down.png")
		btn_restart.pressed.connect(_on_restart)

	if btn_lvl_select:
		btn_lvl_select.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/btn1Up.png")
		btn_lvl_select.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/btn1Down.png")
		btn_lvl_select.pressed.connect(_on_level_select)

	if btn_main_menu:
		btn_main_menu.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/quit_up.png")
		btn_main_menu.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/quit_down.png")
		btn_main_menu.pressed.connect(_on_main_menu)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and (event.keycode == KEY_ESCAPE or event.keycode == KEY_P)):
		get_viewport().set_input_as_handled()
		_on_resume()

func _play_click_sfx() -> void:
	if PlayerData.sound_enabled:
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load("res://assets/audio/7-4.wav")
		sfx.volume_db = -2.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()

func _on_resume() -> void:
	_play_click_sfx()
	resume_pressed.emit()

func _on_restart() -> void:
	_play_click_sfx()
	restart_pressed.emit()

func _on_level_select() -> void:
	_play_click_sfx()
	level_select_pressed.emit()

func _on_main_menu() -> void:
	_play_click_sfx()
	main_menu_pressed.emit()
