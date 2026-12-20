extends CanvasLayer

const PlayerData = preload("res://scripts/PlayerData.gd")

signal pause_pressed

@onready var label_level: Label = $TopBar/HBox/LevelContainer/LabelLevel
@onready var star_icons: Array[TextureRect] = [
	$TopBar/HBox/StarsContainer/Star1,
	$TopBar/HBox/StarsContainer/Star2,
	$TopBar/HBox/StarsContainer/Star3
]
@onready var crystal_icon: TextureRect = $TopBar/HBox/CrystalsContainer/Icon
@onready var label_crystals: Label = $TopBar/HBox/CrystalsContainer/LabelCrystals
@onready var time_icon: TextureRect = $TopBar/HBox/TimeContainer/TimeIcon
@onready var label_time: Label = $TopBar/HBox/TimeContainer/LabelTime
@onready var btn_pause: TextureButton = $TopBar/HBox/BtnPause

var tex_star_up: Texture2D
var tex_star_down: Texture2D

func _ready() -> void:
	tex_star_up = PlayerData.get_texture("res://assets/sprites/ui/inLevelStarDown.png")   # Gold filled
	tex_star_down = PlayerData.get_texture("res://assets/sprites/ui/inLevelStarUp.png")   # Blue empty

	if crystal_icon:
		crystal_icon.texture = PlayerData.get_texture("res://assets/sprites/ui/uiCrystalLarge.png")
	if time_icon:
		time_icon.texture = PlayerData.get_texture("res://assets/sprites/ui/timeIcon.png")

	if btn_pause:
		var p_up := PlayerData.get_texture("res://assets/sprites/ui/buttons/pause_up.png")
		var p_dn := PlayerData.get_texture("res://assets/sprites/ui/buttons/pause_down.png")
		btn_pause.texture_normal = p_up if p_up else PlayerData.get_texture("res://assets/sprites/ui/pauseBtnUp.png")
		btn_pause.texture_pressed = p_dn if p_dn else PlayerData.get_texture("res://assets/sprites/ui/pauseBtnDown.png")
		btn_pause.pressed.connect(_on_pause_pressed)

	set_stars(0)
	set_elapsed(0.0)

func _play_click_sfx() -> void:
	if PlayerData.sound_enabled:
		var sfx = AudioStreamPlayer.new()
		sfx.stream = load("res://assets/audio/7-4.wav")
		sfx.volume_db = -2.0
		add_child(sfx)
		sfx.finished.connect(sfx.queue_free)
		sfx.play()

func _on_pause_pressed() -> void:
	_play_click_sfx()
	pause_pressed.emit()

func set_level(lvl: int) -> void:
	if label_level:
		label_level.text = "Level %02d" % lvl

func set_stars(count: int) -> void:
	for i in range(star_icons.size()):
		if star_icons[i]:
			star_icons[i].texture = tex_star_up if i < count else tex_star_down

func set_crystals(count: int) -> void:
	if label_crystals:
		label_crystals.text = "%d" % count

func set_elapsed(secs: float) -> void:
	if label_time:
		label_time.text = "%.1fs" % maxf(0.0, secs)
