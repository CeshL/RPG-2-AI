class_name DoorPortal
extends Node2D
## 推门切图传送点（Layer 8 Interactable 局部信号驱动，走 SceneTransition 淡入淡出进出室内建筑）

@export var target_scene_path: String = ""
@export var target_spawn_id: String = "default"
@export var door_prompt: String = "推门进入"
@export var show_mat: bool = false

@onready var mat_sprite: Sprite2D = $MatSprite
@onready var interactable: Interactable = $Interactable

var _used: bool = false


func _ready() -> void:
	mat_sprite.visible = show_mat
	if show_mat:
		mat_sprite.texture = PixelArtTown.get_door_mat_texture()
	interactable.prompt_text = door_prompt
	interactable.interacted.connect(_on_interacted)


func _on_interacted(interactor: Node) -> void:
	if _used or GameState.is_input_locked():
		return
	if target_scene_path.is_empty():
		return
	_used = true
	var hp: float = -1.0
	if interactor is Player:
		hp = (interactor as Player).current_hp
	SceneTransition.change_scene(target_scene_path, target_spawn_id, hp)
