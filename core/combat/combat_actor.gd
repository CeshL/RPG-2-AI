class_name CombatActor
extends CharacterBody2D
## 统一战斗角色底座（预留 PLAYER / ALLY / ENEMY 阵营，1.1 接 AI 伙伴无需改动底层）

enum Faction {
	PLAYER,
	ALLY,
	ENEMY,
	NEUTRAL,
}

signal damaged(damage: DamageData)
signal hp_changed(current_hp: float, max_hp: float)
signal died()

@export var faction: Faction = Faction.NEUTRAL
@export var max_hp: float = 100.0

var current_hp: float = 100.0
var is_dead: bool = false


func _ready() -> void:
	current_hp = max_hp


func is_hostile_to(other_faction: int) -> bool:
	if faction == Faction.NEUTRAL or other_faction == Faction.NEUTRAL:
		return true
	var self_friendly: bool = faction == Faction.PLAYER or faction == Faction.ALLY
	var other_friendly: bool = other_faction == Faction.PLAYER or other_faction == Faction.ALLY
	return self_friendly != other_friendly


func apply_damage(damage: DamageData) -> bool:
	if is_dead:
		return false
	current_hp = maxf(0.0, current_hp - damage.amount)
	emit_signal("damaged", damage)
	emit_signal("hp_changed", current_hp, max_hp)
	if current_hp <= 0.0:
		is_dead = true
		emit_signal("died")
	return true


func heal(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return
	current_hp = minf(max_hp, current_hp + amount)
	emit_signal("hp_changed", current_hp, max_hp)
