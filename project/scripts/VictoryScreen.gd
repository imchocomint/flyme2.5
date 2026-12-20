extends CanvasLayer

const PlayerData = preload("res://scripts/PlayerData.gd")

signal next_level_pressed
signal retry_pressed
signal level_select_pressed

@onready var panel_tex: TextureRect = $CenterContainer/Panel
@onready var label_level_name: Label = $CenterContainer/Panel/VBox/LabelLevelName
@onready var star_icons: Array[TextureRect] = [
	$CenterContainer/Panel/VBox/StarsBox/Star1,
	$CenterContainer/Panel/VBox/StarsBox/Star2,
	$CenterContainer/Panel/VBox/StarsBox/Star3
]
@onready var icon_large: TextureRect = $CenterContainer/Panel/VBox/CrystalsBox/IconLarge
@onready var label_large: Label = $CenterContainer/Panel/VBox/CrystalsBox/LabelLarge
@onready var icon_small: TextureRect = $CenterContainer/Panel/VBox/CrystalsBox/IconSmall
@onready var label_small: Label = $CenterContainer/Panel/VBox/CrystalsBox/LabelSmall
@onready var icon_time: TextureRect = $CenterContainer/Panel/VBox/CrystalsBox/TimeIcon
@onready var label_time: Label = $CenterContainer/Panel/VBox/CrystalsBox/LabelTime
@onready var label_crystals: Label = $CenterContainer/Panel/VBox/LabelCrystals
@onready var high_score_banner: TextureRect = $CenterContainer/Panel/VBox/HighScoreBanner
@onready var btn_next: TextureButton = $CenterContainer/Panel/VBox/BtnNext
@onready var btn_retry: TextureButton = $CenterContainer/Panel/VBox/BtnRetry
@onready var btn_lvl_select: TextureButton = $CenterContainer/Panel/VBox/BtnLevelSelect

var tex_star_up: Texture2D
var tex_star_down: Texture2D

func _ready() -> void:
	tex_star_up = PlayerData.get_texture("res://assets/sprites/ui/starDown.png")   # Gold filled
	tex_star_down = PlayerData.get_texture("res://assets/sprites/ui/starUp.png")   # Blue empty

	if panel_tex:
		panel_tex.texture = PlayerData.get_texture("res://assets/sprites/ui/panel_tall.png")
	if icon_large:
		icon_large.texture = PlayerData.get_texture("res://assets/sprites/ui/uiCrystalLarge.png")
	if icon_small:
		icon_small.texture = PlayerData.get_texture("res://assets/sprites/ui/uiCrystalSmall.png")
	if icon_time:
		icon_time.texture = PlayerData.get_texture("res://assets/sprites/ui/timeIcon.png")
	if high_score_banner:
		high_score_banner.texture = PlayerData.get_texture("res://assets/sprites/ui/inGame/highScoreIconUp.png")

	if btn_next:
		btn_next.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/btn1Up.png")
		btn_next.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/btn1Down.png")
		btn_next.pressed.connect(_on_next)

	if btn_retry:
		btn_retry.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/buttons/restart_up.png")
		btn_retry.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/buttons/restart_down.png")
		btn_retry.pressed.connect(_on_retry)

	if btn_lvl_select:
		btn_lvl_select.texture_normal = PlayerData.get_texture("res://assets/sprites/ui/btn1Up.png")
		btn_lvl_select.texture_pressed = PlayerData.get_texture("res://assets/sprites/ui/btn1Down.png")
		btn_lvl_select.pressed.connect(_on_level_select)

func display_result(lvl_id: int, stars: int, crystals: int) -> void:
	display_full_result(lvl_id, stars, 0, crystals, 0.0, crystals * 300, false)

func display_full_result(lvl_id: int, stars: int, large_c: int, small_c: int, elapsed: float, score: int, is_new_record: bool) -> void:
	if label_level_name:
		label_level_name.text = "LEVEL %02d CLEAR!" % lvl_id

	for i in range(star_icons.size()):
		if star_icons[i]:
			star_icons[i].texture = tex_star_up if i < stars else tex_star_down

	if label_large:
		label_large.text = "× %d" % large_c
	if label_small:
		label_small.text = "× %d" % small_c
	if label_time:
		label_time.text = "%.1f Secs" % maxf(0.0, elapsed)
	if label_crystals:
		label_crystals.text = "Your Score: %d" % score
	if high_score_banner:
		high_score_banner.visible = is_new_record

	if btn_next:
		btn_next.visible = (lvl_id < 60)

	_play_win_fanfare()

func _play_win_fanfare() -> void:
	if PlayerData.sound_enabled:
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load("res://assets/audio/54-1.wav")
		sfx.volume_db = -1.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()

func _play_click_sfx() -> void:
	if PlayerData.sound_enabled:
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load("res://assets/audio/7-4.wav")
		sfx.volume_db = -2.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()

func _on_next() -> void:
	_play_click_sfx()
	next_level_pressed.emit()

func _on_retry() -> void:
	_play_click_sfx()
	retry_pressed.emit()

func _on_level_select() -> void:
	_play_click_sfx()
	level_select_pressed.emit()
