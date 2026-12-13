class_name VistaStele
extends StaticBody2D
## 悬崖罗盘观景石碑：按 E 触发「眺望远方」全景远眺弹窗并点亮地标

@export var vista_id: String = "windsong_cliff"
@export var vista_title: String = "风鸣悬崖 · 远眺月牙湾与星陨神殿"
@export var vista_subtitle: String = "风鸣海屿 · 第 1 座罗盘石碑"
@export_multiline var vista_description: String = "暖风掠过悬崖野花，蜿蜒古道穿过松林溪谷直抵月牙港镇。极目远眺，云海之巅的白色星陨神殿正泛起微弱共鸣……"
@export var vista_image_path: String = "res://docs/concept/concept_cliff_vista.jpg"
@export var stele_prompt: String = "眺望远方 · 观景石碑"

@onready var shadow: Sprite2D = $Shadow
@onready var sprite: Sprite2D = $Sprite
@onready var interactable: Interactable = $Interactable

var _pulse_time: float = 0.0
var _discovered: bool = false


func _ready() -> void:
	shadow.texture = PixelArtFactory.get_shadow_texture(32, 10)
	_discovered = GameState.has_flag("vista_" + vista_id)
	sprite.texture = PixelArtFactory.get_vista_stele(_discovered)
	interactable.prompt_text = stele_prompt
	interactable.interacted.connect(_on_interacted)


func _process(delta: float) -> void:
	_pulse_time += delta
	if _discovered:
		var glow := 1.0 + sin(_pulse_time * 3.0) * 0.08
		sprite.modulate = Color(glow, glow * 1.03, glow * 1.08, 1.0)


func _on_interacted(_interactor: Node) -> void:
	var first_time: bool = GameState.mark_vista_discovered(vista_id)
	_discovered = true
	sprite.texture = PixelArtFactory.get_vista_stele(true)
	if first_time:
		EventBus.toast_requested.emit("已点亮新地标：%s！" % vista_title)
	EventBus.vista_opened.emit(vista_id, vista_title, vista_subtitle, vista_description, vista_image_path)
