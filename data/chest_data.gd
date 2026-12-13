class_name ChestData
extends Resource
## 宝箱奖励配置卡片（只读静态配置；是否已打开统一由 GameState.world_flags 按唯一 chest_id 记录）

@export var is_rare_chest: bool = false
@export var reward_item: ItemData
@export var reward_count: int = 1
