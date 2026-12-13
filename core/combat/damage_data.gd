class_name DamageData
extends RefCounted
## 统一伤害数据包，方便扩展元素属性、破盾与随行伙伴阵营判定

var amount: float = 10.0
var knockback_dir: Vector2 = Vector2.ZERO
var knockback_force: float = 90.0
var is_crit: bool = false
var hitstop_duration: float = 0.04
var shake_intensity: float = 2.0
var source_faction: int = 0
var attacker: Node = null


static func create(
	p_amount: float,
	p_knockback_dir: Vector2 = Vector2.ZERO,
	p_knockback_force: float = 90.0,
	p_is_crit: bool = false,
	p_hitstop: float = 0.04,
	p_shake: float = 2.0,
	p_faction: int = 0,
	p_attacker: Node = null
) -> DamageData:
	var data := DamageData.new()
	data.amount = p_amount
	data.knockback_dir = p_knockback_dir.normalized() if p_knockback_dir.length_squared() > 0.0001 else Vector2.ZERO
	data.knockback_force = p_knockback_force
	data.is_crit = p_is_crit
	data.hitstop_duration = p_hitstop
	data.shake_intensity = p_shake
	data.source_faction = p_faction
	data.attacker = p_attacker
	return data
