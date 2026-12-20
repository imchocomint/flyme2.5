extends CanvasLayer

const PlayerData = preload("res://scripts/PlayerData.gd")

signal back_pressed
signal music_toggled(enabled: bool)
signal sound_toggled(enabled: bool)
signal credits_opened(is_open: bool)

@onready var bg_cg: TextureRect = $BackgroundCG
@onready var panel_tex: TextureRect = $CenterContainer/Panel
@onready var btn_music: TextureButton = $CenterContainer/Panel/VBox/BtnMusic
@onready var btn_sound: TextureButton = $CenterContainer/Panel/VBox/BtnSound
@onready var btn_credits: TextureButton = $CenterContainer/Panel/VBox/BtnCredits
@onready var btn_reset: TextureButton = $CenterContainer/Panel/VBox/BtnReset
@onready var btn_back: TextureButton = $CenterContainer/Panel/VBox/BtnBack

@onready var reset_confirm_layer: Control = $ResetConfirmLayer
@onready var confirm_panel_tex: TextureRect = $ResetConfirmLayer/Center/ConfirmPanel
@onready var btn_yes: TextureButton = $ResetConfirmLayer/Center/ConfirmPanel/VBox/HBox/BtnYes
@onready var btn_no: TextureButton = $ResetConfirmLayer/Center/ConfirmPanel/VBox/HBox/BtnNo

@onready var credits_overlay: Control = $CreditsOverlay
@onready var credits_bg: TextureRect = $CreditsOverlay/CreditsBg
@onready var credits_scroll: ScrollContainer = $CreditsOverlay/Scroll
@onready var credits_list: VBoxContainer = $CreditsOverlay/Scroll/List
@onready var credits_top: TextureRect = $CreditsOverlay/TopTrim
@onready var credits_bottom: TextureRect = $CreditsOverlay/BottomTrim
@onready var btn_credits_back: TextureButton = $CreditsOverlay/BtnCreditsBack

var tex_music_on_up: Texture2D
var tex_music_on_down: Texture2D
var tex_music_off_up: Texture2D
var tex_music_off_down: Texture2D
var tex_sound_on_up: Texture2D
var tex_sound_on_down: Texture2D
var tex_sound_off_up: Texture2D
var tex_sound_off_down: Texture2D

var credits_auto_scroll: bool = false
var credits_scroll_pos: float = 0.0

func _ready() -> void:
	var cg2_tex := PlayerData.get_texture("res://assets/sprites/ui/cg2-hd.png")
	if bg_cg and cg2_tex:
		bg_cg.texture = cg2_tex
	if panel_tex:
		panel_tex.texture = PlayerData.get_texture("res://assets/sprites/ui/panel_tall.png")
	if confirm_panel_tex:
		confirm_panel_tex.texture = PlayerData.get_texture("res://assets/sprites/ui/panel_standard.png")

	tex_music_on_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/music_on_up.png")
	tex_music_on_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/music_on_down.png")
	tex_music_off_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/music_off_up.png")
	tex_music_off_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/music_off_down.png")

	tex_sound_on_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/sound_on_up.png")
	tex_sound_on_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/sound_on_down.png")
	tex_sound_off_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/sound_off_up.png")
	tex_sound_off_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/sound_off_down.png")

	if btn_credits:
		btn_credits.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/credits_up.png")
		btn_credits.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/credits_down.png")
		btn_credits.pressed.connect(_on_open_credits)

	if btn_reset:
		btn_reset.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/reset_up.png")
		btn_reset.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/reset_down.png")
		btn_reset.pressed.connect(_on_open_reset_confirm)

	var tex_back_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/options_back_up.png")
	var tex_back_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/options_back_down.png")
	if not tex_back_up:
		tex_back_up = PlayerData.get_texture("res://assets/sprites/ui/buttons/back_up.png")
		tex_back_down = PlayerData.get_texture("res://assets/sprites/ui/buttons/back_down.png")
	if btn_back:
		btn_back.texture_normal = tex_back_up
		btn_back.texture_pressed = tex_back_down
		btn_back.pressed.connect(_on_back)

	if btn_yes:
		btn_yes.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/yes_up.png")
		btn_yes.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/yes_down.png")
		btn_yes.pressed.connect(_on_confirm_reset)
	if btn_no:
		btn_no.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/no_up.png")
		btn_no.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/no_down.png")
		btn_no.pressed.connect(_on_cancel_reset)

	if btn_music:
		btn_music.pressed.connect(_on_toggle_music)
	if btn_sound:
		btn_sound.pressed.connect(_on_toggle_sound)

	_setup_credits(cg2_tex, tex_back_up, tex_back_down)
	refresh_buttons()

func _setup_credits(cg2_tex: Texture2D, back_up: Texture2D, back_down: Texture2D) -> void:
	if credits_bg and cg2_tex:
		credits_bg.texture = cg2_tex
	if credits_top:
		credits_top.texture = PlayerData.get_texture("res://assets/sprites/ui/creditsTop-hd.png")
	if credits_bottom:
		credits_bottom.texture = PlayerData.get_texture("res://assets/sprites/ui/creditsBottom-hd.png")
	if btn_credits_back:
		btn_credits_back.texture_normal = back_up
		btn_credits_back.texture_pressed = back_down
		btn_credits_back.pressed.connect(_on_close_credits)

	if credits_list:
		var spacer_top := Control.new()
		spacer_top.custom_minimum_size = Vector2(1, 140)
		credits_list.add_child(spacer_top)
		for img_name in ["creditsText1-hd.png", "creditsText2-hd.png", "creditsText3-hd.png", "creditsText4-hd.png", "creditsText5-hd.png", "creditsText6-hd.png", "creditsSleep-hd.png"]:
			var tex := PlayerData.get_texture("res://assets/sprites/ui/%s" % img_name)
			if tex:
				var rect := TextureRect.new()
				rect.texture = tex
				rect.custom_minimum_size = Vector2(minf(560.0, float(tex.get_width())), float(tex.get_height()) * minf(1.0, 560.0 / maxf(1.0, float(tex.get_width()))))
				rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				credits_list.add_child(rect)
		var spacer_bot := Control.new()
		spacer_bot.custom_minimum_size = Vector2(1, 180)
		credits_list.add_child(spacer_bot)

func _process(delta: float) -> void:
	if visible and credits_overlay and credits_overlay.visible and credits_auto_scroll and credits_scroll:
		credits_scroll_pos += delta * 42.0
		credits_scroll.scroll_vertical = int(credits_scroll_pos)

func refresh_buttons() -> void:
	if btn_music:
		if PlayerData.music_enabled:
			btn_music.texture_normal = tex_music_on_up
			btn_music.texture_pressed = tex_music_on_down
		else:
			btn_music.texture_normal = tex_music_off_up
			btn_music.texture_pressed = tex_music_off_down

	if btn_sound:
		if PlayerData.sound_enabled:
			btn_sound.texture_normal = tex_sound_on_up
			btn_sound.texture_pressed = tex_sound_on_down
		else:
			btn_sound.texture_normal = tex_sound_off_up
			btn_sound.texture_pressed = tex_sound_off_down

func _on_toggle_music() -> void:
	_play_click_sfx()
	PlayerData.music_enabled = not PlayerData.music_enabled
	PlayerData.save_data()
	refresh_buttons()
	music_toggled.emit(PlayerData.music_enabled)

func _on_toggle_sound() -> void:
	_play_click_sfx()
	PlayerData.sound_enabled = not PlayerData.sound_enabled
	PlayerData.save_data()
	refresh_buttons()
	sound_toggled.emit(PlayerData.sound_enabled)

func _on_open_credits() -> void:
	_play_click_sfx()
	if credits_scroll:
		credits_scroll.scroll_vertical = 0
	credits_scroll_pos = 0.0
	credits_auto_scroll = true
	if credits_overlay:
		credits_overlay.visible = true
	credits_opened.emit(true)

func _on_close_credits() -> void:
	_play_click_sfx()
	credits_auto_scroll = false
	if credits_overlay:
		credits_overlay.visible = false
	credits_opened.emit(false)

func _on_open_reset_confirm() -> void:
	_play_click_sfx()
	if reset_confirm_layer:
		reset_confirm_layer.visible = true

func _on_confirm_reset() -> void:
	_play_click_sfx()
	PlayerData.reset_progress()
	if reset_confirm_layer:
		reset_confirm_layer.visible = false

func _on_cancel_reset() -> void:
	_play_click_sfx()
	if reset_confirm_layer:
		reset_confirm_layer.visible = false

func _on_back() -> void:
	_play_click_sfx()
	if credits_overlay and credits_overlay.visible:
		_on_close_credits()
		return
	if reset_confirm_layer and reset_confirm_layer.visible:
		reset_confirm_layer.visible = false
		return
	back_pressed.emit()

func _play_click_sfx() -> void:
	if PlayerData.sound_enabled:
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load("res://assets/audio/7-4.wav")
		sfx.volume_db = -2.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()
