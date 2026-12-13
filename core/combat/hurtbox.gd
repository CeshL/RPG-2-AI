class_name Hurtbox
extends Area2D
## 通用受击判定区：支持无敌帧开关，将合法攻击转交给所属 CombatActor

signal hit_received(damage: DamageData)
signal dodged(damage: DamageData)

@export var actor_path: NodePath
var invincible: bool = false
var is_dodge_evading: bool = false
var _actor: CombatActor = null


func _ready() -> void:
	monitoring = false
	monitorable = true
	if not actor_path.is_empty():
		_actor = get_node_or_null(actor_path) as CombatActor
	elif get_parent() is CombatActor:
		_actor = get_parent() as CombatActor


func set_actor(actor: CombatActor) -> void:
	_actor = actor


func can_hostile_hit(damage: DamageData) -> bool:
	if _actor == null or damage == null or _actor.is_dead:
		return false
	return _actor.is_hostile_to(damage.source_faction)


func notify_dodged(damage: DamageData) -> void:
	emit_signal("dodged", damage)


func receive_hit(damage: DamageData) -> bool:
	if invincible or _actor == null:
		return false
	if not _actor.is_hostile_to(damage.source_faction):
		return false
	var accepted: bool = _actor.apply_damage(damage)
	if accepted:
		emit_signal("hit_received", damage)
	return accepted
