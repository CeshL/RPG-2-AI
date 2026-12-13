class_name ItemData
extends Resource
## 统一物品/素材/装备静态数据卡片（只读配置，运行期绝不改写）
## 装备词条全部走纯数据字段声明，由 GameState.get_combat_modifiers() 统一汇总注入主角，零硬编码 if

@export var item_id: String = ""
@export var display_name: String = ""
@export_enum("material", "consumable", "weapon", "ranged", "cloak", "accessory", "key_item") var category: String = "material"
@export var is_rare: bool = false
@export var icon_id: String = "pine_herb"
@export var heal_amount: float = 0.0
@export_multiline var description: String = ""
@export var perk_text: String = ""

@export_group("装备槽位与词条修饰（纯数据注入）")
@export_enum("none", "weapon", "ranged", "cloak", "accessory") var equip_slot: String = "none"
@export var melee_damage_bonus: float = 0.0
@export var charged_damage_bonus: float = 0.0
@export var charged_wind_wave: bool = false
@export var ranged_damage_bonus: float = 0.0
@export var ranged_multishot_count: int = 1
@export var ranged_spread_degrees: float = 12.0
@export var dodge_speed_bonus: float = 0.0
@export var dodge_duration_bonus: float = 0.0
@export var stamina_cost_multiplier: float = 1.0
@export var perfect_dodge_window_bonus: float = 0.0
@export var hp_regen_per_sec: float = 0.0
