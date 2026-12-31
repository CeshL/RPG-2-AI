class_name EnemyData
extends Resource
## 林地敌怪数据驱动配置（.tres）

@export var enemy_id: String = "moss_slime"
@export var display_name: String = "苔藓史莱姆"
@export_enum("slime", "goblin", "crab") var enemy_type: String = "slime"
@export var max_hp: float = 45.0
@export var move_speed: float = 56.0
@export var chase_range: float = 155.0
@export var attack_range: float = 34.0
@export var attack_damage: float = 12.0
@export var attack_windup: float = 0.48
@export var attack_cooldown: float = 1.1
@export var knockback_resistance: float = 0.0
@export var drop_item: ItemData
@export var drop_chance: float = 0.75
