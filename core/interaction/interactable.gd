class_name Interactable
extends Area2D
## 通用交互组件：挂在石碑、NPC、宝箱、长椅、房门上即可被 E 键统一触发

signal interacted(interactor: Node)

@export var prompt_text: String = "交互"
@export var prompt_offset: Vector2 = Vector2(0, -34)
@export var enabled: bool = true


func _ready() -> void:
	collision_layer = 128 # layer 8: interactable
	collision_mask = 0
	monitoring = false
	monitorable = true


func get_prompt_world_position() -> Vector2:
	return global_position + prompt_offset


func trigger_interact(interactor: Node) -> void:
	if not enabled:
		return
	emit_signal("interacted", interactor)
