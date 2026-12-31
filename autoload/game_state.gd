extends Node
## 全局状态管理器：世界永久旗标、防泄漏弹窗锁、背包/四槽装备纯数据汇总、任务进度与跨图出生点

const ITEM_PATHS: Array[String] = [
	"res://data/items/ah_hai_pocketwatch.tres",
	"res://data/items/tidal_glow_crystal.tres",
	"res://data/items/abyssal_pearl_ring.tres",
	"res://data/items/tidal_surge_blade.tres",
	"res://data/items/pine_herb.tres",
	"res://data/items/blue_crystal_ore.tres",
	"res://data/items/healing_potion.tres",
	"res://data/items/sea_breeze_blade.tres",
	"res://data/items/ancient_tree_charm.tres",
	"res://data/items/treant_heart_ring.tres",
	"res://data/items/gale_cleaver_blade.tres",
	"res://data/items/tide_triple_bow.tres",
	"res://data/items/zephyr_stride_cloak.tres",
]

const RECIPE_PATHS: Array[String] = [
	"res://data/recipes/recipe_gale_cleaver.tres",
	"res://data/recipes/recipe_tide_triple_bow.tres",
	"res://data/recipes/recipe_zephyr_cloak.tres",
	"res://data/recipes/recipe_tidal_surge_blade.tres",
]

const SLOT_LABELS: Dictionary = {
	"weapon": "主武器",
	"ranged": "副手弓",
	"cloak": "斗篷",
	"accessory": "饰品",
}

const TIME_PERIODS: Array[String] = ["dawn", "noon", "dusk", "night"]
const TIME_LABELS: Dictionary = {
	"dawn": "🌅 清晨微露",
	"noon": "☀️ 午后暖阳",
	"dusk": "🌇 橘红晚霞",
	"night": "🌙 湛蓝星夜",
}
const SAVE_SLOT_COUNT: int = 3
const AUTO_DAY_CYCLE_SEC: float = 120.0
const WIND_STELE_ORDER: Array[String] = ["windsong_cliff", "crescent_harbor", "sea_breeze_cliff"]
const WIND_STELE_DEFAULTS: Dictionary = {
	"sea_breeze_cliff": {
		"id": "sea_breeze_cliff",
		"title": "海风崖道 · 望海岬",
		"scene_path": "res://world/island_overworld.tscn",
		"spawn_pos": Vector2(2544, 1410),
		"area_title": "海风崖道 · 浅海古船",
		"area_subtitle": "西崖退潮海蚀洞 | 东滩搁浅古船 | 望海岬传送碑",
	},
	"windsong_cliff": {
		"id": "windsong_cliff",
		"title": "风鸣悬崖 · 观景高坡",
		"scene_path": "res://world/island_overworld.tscn",
		"spawn_pos": Vector2(416, 216),
		"area_title": "风鸣悬崖 · 观景高坡",
		"area_subtitle": "无缝东行 → 松林溪谷",
	},
	"crescent_harbor": {
		"id": "crescent_harbor",
		"title": "月牙港镇 · 东码头",
		"scene_path": "res://world/island_overworld.tscn",
		"spawn_pos": Vector2(3416, 410),
		"area_title": "月牙港镇 · 上街广场",
		"area_subtitle": "推门进红炉铁匠铺 | 东端码头风灵传送碑",
	},
}

var is_modal_open: bool = false
var is_transitioning: bool = false
var world_flags: Dictionary = {}
var discovered_vistas: Array[String] = []
var inventory: Dictionary = {}
var unlocked_equipment: Array[String] = []
var equipped_slots: Dictionary = {
	"weapon": "",
	"ranged": "",
	"cloak": "",
	"accessory": "",
}
var next_spawn_id: String = "default"
var player_hp_cache: float = -1.0
var time_of_day: String = "noon"
var current_area_title: String = "风鸣悬崖 · 观景高坡"
var has_custom_spawn_pos: bool = false
var custom_spawn_pos: Vector2 = Vector2.ZERO
var pending_toast_message: String = ""

var _item_catalog: Dictionary = {}
var _forge_recipes: Array[ForgeRecipeData] = []
var _wind_steles: Dictionary = {}
var _active_modals: Array[String] = []
var _last_modal_close_msec: int = -1000
var _day_cycle_timer: float = 0.0


func _ready() -> void:
	_load_static_catalogs()
	if not inventory.has("healing_potion"):
		inventory["healing_potion"] = 3

	EventBus.item_showcase_opened.connect(_on_item_showcase_opened)
	EventBus.item_showcase_closed.connect(func() -> void: _close_modal("item_showcase"))
	EventBus.dialogue_requested.connect(func(_payload: Dictionary) -> void: _open_modal("dialogue"))
	EventBus.dialogue_closed.connect(func() -> void: _close_modal("dialogue"))
	EventBus.forge_opened.connect(func(_recipes: Array) -> void: _open_modal("forge"))
	EventBus.forge_closed.connect(func() -> void: _close_modal("forge"))
	EventBus.inventory_panel_opened.connect(func() -> void: _open_modal("inventory"))
	EventBus.inventory_panel_closed.connect(func() -> void: _close_modal("inventory"))
	EventBus.pause_panel_opened.connect(func() -> void: _open_modal("pause"))
	EventBus.pause_panel_closed.connect(func() -> void: _close_modal("pause"))
	EventBus.area_changed.connect(func(title: String, _sub: String) -> void: current_area_title = title)


func _process(delta: float) -> void:
	if is_input_locked():
		return
	var cur_scene := get_tree().current_scene
	if cur_scene == null or not cur_scene.scene_file_path.ends_with("island_overworld.tscn"):
		return
	_day_cycle_timer += delta
	if _day_cycle_timer >= AUTO_DAY_CYCLE_SEC:
		_day_cycle_timer = 0.0
		var idx: int = TIME_PERIODS.find(time_of_day)
		var next_id: String = TIME_PERIODS[(idx + 1) % TIME_PERIODS.size()]
		set_time_of_day(next_id, false)
		EventBus.toast_requested.emit("天色渐移，海岛步入【%s】" % get_time_label(next_id))


func _load_static_catalogs() -> void:
	_item_catalog.clear()
	for path in ITEM_PATHS:
		if ResourceLoader.exists(path):
			var res := ResourceLoader.load(path)
			if res is ItemData:
				var item := res as ItemData
				_item_catalog[item.item_id] = item

	_forge_recipes.clear()
	for path in RECIPE_PATHS:
		if ResourceLoader.exists(path):
			var res := ResourceLoader.load(path)
			if res is ForgeRecipeData:
				_forge_recipes.append(res as ForgeRecipeData)
	_forge_recipes.sort_custom(func(a: ForgeRecipeData, b: ForgeRecipeData) -> bool:
		return a.sort_order < b.sort_order
	)


func is_input_locked() -> bool:
	return is_modal_open or is_transitioning


func is_modal_active(modal_id: String) -> bool:
	return modal_id in _active_modals


func was_modal_closed_recently(window_ms: int = 150) -> bool:
	return (Time.get_ticks_msec() - _last_modal_close_msec) < window_ms


func get_time_label(period_id: String = "") -> String:
	var key: String = time_of_day if period_id.is_empty() else period_id
	return str(TIME_LABELS.get(key, "☀️ 午后暖阳"))


func is_dusk_or_night() -> bool:
	return time_of_day == "dusk" or time_of_day == "night"


func set_time_of_day(period_id: String, silent: bool = false) -> void:
	if period_id not in TIME_PERIODS:
		return
	time_of_day = period_id
	_day_cycle_timer = 0.0
	if not silent:
		EventBus.time_of_day_changed.emit(time_of_day, get_time_label(time_of_day))


func set_custom_spawn(world_pos: Vector2) -> void:
	has_custom_spawn_pos = true
	custom_spawn_pos = world_pos


func consume_custom_spawn_pos() -> Vector2:
	has_custom_spawn_pos = false
	return custom_spawn_pos


func open_bench_rest_dialogue(bench_title: String = "观海长椅") -> void:
	var choices: Array = []
	for pid in TIME_PERIODS:
		if pid == time_of_day:
			continue
		var target_id: String = pid
		choices.append({
			"label": "%s · 小憩至此时段（回满血耐 + 刷新野外小怪与草丛）" % get_time_label(target_id),
			"action": func() -> void: rest_at_bench(target_id),
		})
	EventBus.dialogue_requested.emit({
		"speaker": "%s · 海风小憩" % bench_title,
		"portrait_id": "fisherman",
		"lines": [
			"当前【%s】· 按 Esc 直接起身，或选一时段小憩（回满血耐并刷新小怪草丛，宝箱与已净化树精永久保留）：" % get_time_label()
		],
		"choices": choices,
	})


func rest_at_bench(period_id: String) -> void:
	var spawn_pos := Vector2(248, 304)
	var full_hp: float = 100.0
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Player:
		var p := players[0] as Player
		spawn_pos = p.global_position
		full_hp = p.max_hp
	set_time_of_day(period_id, true)
	set_custom_spawn(spawn_pos)
	pending_toast_message = "小憩至【%s】：生命耐力已回满，林间草木与普通小怪已刷新" % get_time_label(period_id)
	SceneTransition.change_scene("res://world/island_overworld.tscn", "custom_pos", full_hp)


func get_save_path(slot_idx: int) -> String:
	return "user://save_slot_%d.json" % clampi(slot_idx, 1, SAVE_SLOT_COUNT)


func has_save_slot(slot_idx: int) -> bool:
	return FileAccess.file_exists(get_save_path(slot_idx))


func get_save_slot_summary(slot_idx: int) -> Dictionary:
	var path := get_save_path(slot_idx)
	if not FileAccess.file_exists(path):
		return {"exists": false}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"exists": false}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return {"exists": false}
	var data := parsed as Dictionary
	var flags_v: Variant = data.get("world_flags", {})
	var flags_dict: Dictionary = flags_v as Dictionary if flags_v is Dictionary else {}
	var unlocked_v: Variant = data.get("unlocked_equipment", [])
	var equip_cnt: int = (unlocked_v as Array).size() if unlocked_v is Array else 0
	var tod: String = str(data.get("time_of_day", "noon"))
	return {
		"exists": true,
		"saved_at": str(data.get("saved_at", "--")),
		"area_name": str(data.get("area_name", "风鸣海屿")),
		"time_of_day": tod,
		"time_label": get_time_label(tod),
		"player_hp": int(ceil(float(data.get("player_hp", 100.0)))),
		"player_max_hp": int(round(float(data.get("player_max_hp", 100.0)))),
		"equip_count": equip_cnt,
		"boss_purified": bool(flags_dict.get("boss_ancient_treant_defeated", false)),
	}


func save_game_to_slot(slot_idx: int) -> bool:
	var scene_path := "res://world/island_overworld.tscn"
	var cur_scene := get_tree().current_scene
	if cur_scene != null and not cur_scene.scene_file_path.is_empty():
		scene_path = cur_scene.scene_file_path

	var px: float = 248.0
	var py: float = 304.0
	var cur_hp: float = player_hp_cache if player_hp_cache > 0.0 else 100.0
	var max_hp_val: float = 100.0
	var players := get_tree().get_nodes_in_group("player")
	if not players.is_empty() and players[0] is Player:
		var p := players[0] as Player
		px = p.global_position.x
		py = p.global_position.y
		cur_hp = p.current_hp
		max_hp_val = p.max_hp

	var payload := {
		"version": 1,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"scene_path": scene_path,
		"area_name": current_area_title,
		"player_x": px,
		"player_y": py,
		"player_hp": cur_hp,
		"player_max_hp": max_hp_val,
		"time_of_day": time_of_day,
		"inventory": inventory.duplicate(true),
		"unlocked_equipment": unlocked_equipment.duplicate(),
		"equipped_slots": equipped_slots.duplicate(true),
		"discovered_vistas": discovered_vistas.duplicate(),
		"world_flags": world_flags.duplicate(true),
	}

	var file := FileAccess.open(get_save_path(slot_idx), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	file.close()
	return true


func load_game_from_slot(slot_idx: int) -> bool:
	var path := get_save_path(slot_idx)
	if not FileAccess.file_exists(path):
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not (parsed is Dictionary):
		return false
	var data := parsed as Dictionary

	# 严格类型安全反序列化：绝不将无类型 JSON Array 直接赋给 Array[String]
	inventory.clear()
	var raw_inv: Variant = data.get("inventory", {})
	if raw_inv is Dictionary:
		for k in (raw_inv as Dictionary).keys():
			var cnt: int = int(round(float((raw_inv as Dictionary)[k])))
			if cnt > 0:
				inventory[str(k)] = cnt

	unlocked_equipment.clear()
	var raw_unlocked: Variant = data.get("unlocked_equipment", [])
	if raw_unlocked is Array:
		for item_v in raw_unlocked as Array:
			var item_s := str(item_v)
			if not item_s.is_empty() and item_s not in unlocked_equipment:
				unlocked_equipment.append(item_s)

	var raw_eq: Variant = data.get("equipped_slots", {})
	var eq_dict: Dictionary = raw_eq as Dictionary if raw_eq is Dictionary else {}
	for slot_k in ["weapon", "ranged", "cloak", "accessory"]:
		equipped_slots[slot_k] = str(eq_dict.get(slot_k, ""))

	discovered_vistas.clear()
	var raw_vistas: Variant = data.get("discovered_vistas", [])
	if raw_vistas is Array:
		for vista_v in raw_vistas as Array:
			var vs := str(vista_v)
			if not vs.is_empty() and vs not in discovered_vistas:
				discovered_vistas.append(vs)

	world_flags.clear()
	var raw_flags: Variant = data.get("world_flags", {})
	if raw_flags is Dictionary:
		for fk in (raw_flags as Dictionary).keys():
			world_flags[str(fk)] = (raw_flags as Dictionary)[fk]

	# 兼容旧存档：同步 discovered_vistas 与 world_flags["vista_*"] 双向一致
	for vs_id in discovered_vistas:
		world_flags["vista_" + vs_id] = true
	for fk_sync in world_flags.keys():
		var fks := str(fk_sync)
		if fks.begins_with("vista_") and bool(world_flags[fk_sync]):
			var sid := fks.substr(6)
			if not sid.is_empty() and sid not in discovered_vistas:
				discovered_vistas.append(sid)

	var tod: String = str(data.get("time_of_day", "noon"))
	if tod not in TIME_PERIODS:
		tod = "noon"
	set_time_of_day(tod, true)
	current_area_title = str(data.get("area_name", "风鸣海屿"))

	EventBus.inventory_changed.emit(inventory)
	EventBus.equipment_changed.emit(equipped_slots.duplicate())
	EventBus.time_of_day_changed.emit(time_of_day, get_time_label(time_of_day))

	var saved_hp: float = clampf(float(data.get("player_hp", 100.0)), 1.0, 100.0)
	var px: float = float(data.get("player_x", 248.0))
	var py: float = float(data.get("player_y", 304.0))
	set_custom_spawn(Vector2(px, py))

	var target_scene: String = str(data.get("scene_path", "res://world/island_overworld.tscn"))
	if target_scene.is_empty() or not ResourceLoader.exists(target_scene):
		target_scene = "res://world/island_overworld.tscn"

	pending_toast_message = "已读取 槽位 %d 存档（%s · %s）" % [slot_idx, current_area_title, get_time_label(time_of_day)]
	SceneTransition.change_scene(target_scene, "custom_pos", saved_hp)
	return true


func start_new_game() -> void:
	world_flags.clear()
	discovered_vistas.clear()
	_wind_steles.clear()
	unlocked_equipment.clear()
	inventory.clear()
	inventory["healing_potion"] = 3
	for slot_k in ["weapon", "ranged", "cloak", "accessory"]:
		equipped_slots[slot_k] = ""
	has_custom_spawn_pos = false
	set_time_of_day("noon", true)
	current_area_title = "风鸣悬崖 · 观景高坡"
	EventBus.inventory_changed.emit(inventory)
	EventBus.equipment_changed.emit(equipped_slots.duplicate())
	EventBus.time_of_day_changed.emit(time_of_day, get_time_label(time_of_day))
	pending_toast_message = "已开启全新《风鸣海屿》旅程！"
	SceneTransition.change_scene("res://world/island_overworld.tscn", "default", 100.0)


func set_flag(flag_name: String, value: Variant = true) -> void:
	world_flags[flag_name] = value


func has_flag(flag_name: String) -> bool:
	return bool(world_flags.get(flag_name, false))


func get_quest_stage(quest_id: String) -> String:
	return str(world_flags.get("quest_" + quest_id, "not_started"))


func set_quest_stage(quest_id: String, stage: String) -> void:
	var key := "quest_" + quest_id
	if str(world_flags.get(key, "")) == stage:
		return
	world_flags[key] = stage
	EventBus.quest_updated.emit(quest_id, stage)


func get_active_quest_hint() -> Dictionary:
	var watch := get_item_count("ah_hai_pocketwatch") > 0
	if watch or get_quest_stage("fisherman_watch") == "in_progress":
		return {
			"visible": true, "title": "★ 支线 · 停摆的怀表", "ready": watch,
			"detail": "把旧怀表交还月牙港东码头的阿海伯" if watch else "从港镇南下，搜索浅海湾古船的船头",
		}
	var bs_stage := get_quest_stage("blacksmith_ore")
	if bs_stage == "in_progress":
		var ore_cnt: int = get_item_count("blue_crystal_ore")
		if ore_cnt >= 3:
			return {
				"visible": true,
				"title": "★ 支线 · 重燃红炉",
				"detail": "蓝晶矿已齐 (%d/3)，回红炉铁匠铺交矿！" % ore_cnt,
				"ready": true,
			}
		return {
			"visible": true,
			"title": "★ 支线 · 重燃红炉",
			"detail": "采集松林蓝晶矿 (%d/3)（溪谷与镇口矿簇可挥剑开采）" % ore_cnt,
			"ready": false,
		}
	elif bs_stage == "completed":
		var forged_cnt: int = 0
		for recipe in _forge_recipes:
			if recipe.result_item != null and has_equipment(recipe.result_item.item_id):
				forged_cnt += 1
		if has_flag("boss_ancient_treant_defeated"):
			return {
				"visible": true,
				"title": "🏆 古林试炼达成 · 树精已净化",
				"detail": "已获【古树之心指环】！调查古林祭坛图腾可随时重温 Boss 战",
				"ready": true,
			}
		if forged_cnt < _forge_recipes.size():
			return {
				"visible": true,
				"title": "⚒ 神装 (%d/%d) · 古林试炼" % [forged_cnt, _forge_recipes.size()],
				"detail": "可继续打造神装，或赴溪谷东北【古林祭坛】战树精 Boss",
				"ready": true,
			}
		return {
			"visible": true,
			"title": "⚔ 古林试炼 · 讨伐苍苔树精",
			"detail": "装备齐备！赴松林溪谷东北【古林祭坛】试刀（F 喝药）",
			"ready": true,
		}
	return {"visible": false, "title": "", "detail": "", "ready": false}


func register_wind_stele(
	stele_id: String,
	stele_title: String,
	spawn_pos: Vector2,
	area_title: String,
	area_subtitle: String,
	scene_path: String = "res://world/island_overworld.tscn"
) -> void:
	if stele_id.is_empty():
		return
	_wind_steles[stele_id] = {
		"id": stele_id,
		"title": stele_title,
		"scene_path": scene_path,
		"spawn_pos": spawn_pos,
		"area_title": area_title,
		"area_subtitle": area_subtitle,
	}


func get_wind_stele_info(stele_id: String) -> Dictionary:
	if _wind_steles.has(stele_id):
		return (_wind_steles[stele_id] as Dictionary).duplicate()
	if WIND_STELE_DEFAULTS.has(stele_id):
		return (WIND_STELE_DEFAULTS[stele_id] as Dictionary).duplicate()
	return {}


func is_wind_stele_lit(stele_id: String) -> bool:
	return has_flag("vista_" + stele_id) or (stele_id in discovered_vistas)


func light_wind_stele(stele_id: String, stele_title: String = "") -> bool:
	if stele_id.is_empty() or is_wind_stele_lit(stele_id):
		return false
	if stele_id not in discovered_vistas:
		discovered_vistas.append(stele_id)
	set_flag("vista_" + stele_id, true)
	var title: String = stele_title
	if title.is_empty():
		var info := get_wind_stele_info(stele_id)
		title = str(info.get("title", stele_id))
	EventBus.waypoint_unlocked.emit(stele_id, title)
	return true


func get_lit_wind_steles() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var seen: Dictionary = {}
	for sid in WIND_STELE_ORDER:
		if is_wind_stele_lit(sid):
			var info := get_wind_stele_info(sid)
			if not info.is_empty():
				result.append(info)
				seen[sid] = true
	for dyn_id in _wind_steles.keys():
		var sid := str(dyn_id)
		if not seen.has(sid) and is_wind_stele_lit(sid):
			result.append(get_wind_stele_info(sid))
			seen[sid] = true
	return result


func get_lit_wind_stele_count() -> int:
	return get_lit_wind_steles().size()


func open_wind_stele_dialogue(current_stele_id: String) -> void:
	var cur_info := get_wind_stele_info(current_stele_id)
	var cur_title: String = str(cur_info.get("title", "风灵传送碑"))
	var lit_list := get_lit_wind_steles()
	var choices: Array = []
	for entry in lit_list:
		var target_id: String = str(entry.get("id", ""))
		if target_id.is_empty() or target_id == current_stele_id:
			continue
		var target_title: String = str(entry.get("title", target_id))
		choices.append({
			"label": "✦ 传送至：%s" % target_title,
			"action": func() -> void: fast_travel_to_stele(target_id),
		})
	choices.append({
		"label": "留在原地",
		"action": Callable(),
	})

	var prompt_line: String = ""
	if choices.size() > 1:
		prompt_line = "风灵共鸣已连通（已点亮 %d 座石碑）。选择目的地借风灵之力瞬间前往，或按 Esc 离开：" % lit_list.size()
	else:
		prompt_line = "当前仅点亮【%s】1 座风灵传送碑。前往月牙港镇东码头等区域点亮另一座石碑后，即可借风灵之力双向快速传送。" % cur_title

	EventBus.dialogue_requested.emit({
		"speaker": "✦ 风灵传送碑 · %s" % cur_title,
		"portrait_id": "none",
		"instant_text": true,
		"lines": [prompt_line],
		"choices": choices,
	})


func fast_travel_to_stele(target_stele_id: String) -> void:
	if not is_wind_stele_lit(target_stele_id):
		EventBus.toast_requested.emit("该风灵传送碑尚未点亮")
		return
	var info := get_wind_stele_info(target_stele_id)
	if info.is_empty():
		return

	var target_scene: String = str(info.get("scene_path", "res://world/island_overworld.tscn"))
	var target_pos: Vector2 = info.get("spawn_pos", Vector2(416, 216)) as Vector2
	var target_title: String = str(info.get("title", target_stele_id))
	var area_title: String = str(info.get("area_title", target_title))
	var area_subtitle: String = str(info.get("area_subtitle", ""))

	var cur_scene := get_tree().current_scene
	if cur_scene != null and cur_scene.scene_file_path == target_scene:
		SceneTransition.fade_and_execute(func() -> void:
			var players := get_tree().get_nodes_in_group("player")
			if not players.is_empty() and players[0] is Player:
				var p := players[0] as Player
				p.teleport_to(target_pos)
			var cam := get_viewport().get_camera_2d()
			if cam is FollowCamera:
				(cam as FollowCamera).snap_to_target()
			elif cam != null:
				cam.global_position = target_pos
				cam.reset_smoothing()
			if current_area_title != area_title:
				EventBus.area_changed.emit(area_title, area_subtitle)
			EventBus.floating_text_requested.emit(target_pos + Vector2(0, -44), "✦ 风灵抵达", Color("#8ef6ff"), false)
			EventBus.toast_requested.emit("借风灵之力抵达【%s】" % target_title)
		)
	else:
		var preserve_hp: float = player_hp_cache
		var players := get_tree().get_nodes_in_group("player")
		if not players.is_empty() and players[0] is Player:
			preserve_hp = (players[0] as Player).current_hp
		set_custom_spawn(target_pos)
		pending_toast_message = "借风灵之力抵达【%s】" % target_title
		SceneTransition.change_scene(target_scene, "custom_pos", preserve_hp)


func mark_vista_discovered(vista_id: String) -> bool:
	return light_wind_stele(vista_id)


func get_item_data(item_id: String) -> ItemData:
	return _item_catalog.get(item_id, null) as ItemData


func get_forge_recipes() -> Array[ForgeRecipeData]:
	return _forge_recipes


func add_item_by_id(item_id: String, count: int = 1, auto_equip_if_empty: bool = true) -> void:
	var item := get_item_data(item_id)
	if item != null:
		add_item(item, count, auto_equip_if_empty)


func add_item(item: ItemData, count: int = 1, auto_equip_if_empty: bool = true) -> void:
	if item == null or item.item_id.is_empty() or count <= 0:
		return
	_item_catalog[item.item_id] = item
	var current: int = int(inventory.get(item.item_id, 0))
	inventory[item.item_id] = current + count

	var is_equip: bool = item.equip_slot != "none"
	if is_equip and item.item_id not in unlocked_equipment:
		unlocked_equipment.append(item.item_id)
		if auto_equip_if_empty and str(equipped_slots.get(item.equip_slot, "")).is_empty():
			equip_item(item.item_id)

	EventBus.inventory_changed.emit(inventory)


func consume_item(item_id: String, count: int) -> bool:
	if count <= 0:
		return true
	var current: int = get_item_count(item_id)
	if current < count:
		return false
	var left: int = current - count
	if left <= 0:
		inventory.erase(item_id)
	else:
		inventory[item_id] = left
	EventBus.inventory_changed.emit(inventory)
	return true


func get_item_count(item_id: String) -> int:
	return int(inventory.get(item_id, 0))


func has_equipment(item_id: String) -> bool:
	return item_id in unlocked_equipment


func is_item_equipped(item_id: String) -> bool:
	for slot_name in equipped_slots.keys():
		if str(equipped_slots[slot_name]) == item_id:
			return true
	return false


func equip_item(item_id: String) -> bool:
	if not has_equipment(item_id):
		return false
	var item := get_item_data(item_id)
	if item == null or item.equip_slot == "none":
		return false
	equipped_slots[item.equip_slot] = item_id
	EventBus.equipment_changed.emit(equipped_slots.duplicate())
	return true


func unequip_slot(slot_name: String) -> void:
	if not equipped_slots.has(slot_name):
		return
	if str(equipped_slots[slot_name]).is_empty():
		return
	equipped_slots[slot_name] = ""
	EventBus.equipment_changed.emit(equipped_slots.duplicate())


func get_equipped_item(slot_name: String) -> ItemData:
	var id := str(equipped_slots.get(slot_name, ""))
	if id.is_empty():
		return null
	return get_item_data(id)


func can_craft_recipe(recipe: ForgeRecipeData) -> bool:
	if recipe == null or recipe.result_item == null:
		return false
	if recipe.result_item.equip_slot != "none" and has_equipment(recipe.result_item.item_id):
		return false
	if not recipe.cost_item_1_id.is_empty() and get_item_count(recipe.cost_item_1_id) < recipe.cost_item_1_count:
		return false
	if not recipe.cost_item_2_id.is_empty() and get_item_count(recipe.cost_item_2_id) < recipe.cost_item_2_count:
		return false
	return true


func craft_recipe(recipe: ForgeRecipeData) -> bool:
	if not can_craft_recipe(recipe):
		return false
	if not recipe.cost_item_1_id.is_empty() and recipe.cost_item_1_count > 0:
		consume_item(recipe.cost_item_1_id, recipe.cost_item_1_count)
	if not recipe.cost_item_2_id.is_empty() and recipe.cost_item_2_count > 0:
		consume_item(recipe.cost_item_2_id, recipe.cost_item_2_count)
	add_item(recipe.result_item, 1, false)
	if recipe.result_item.equip_slot != "none":
		equip_item(recipe.result_item.item_id)
	return true


## 纯数据驱动词条汇总器：遍历 4 个已穿戴装备槽，零 if 硬编码汇总全部手感与数值修饰
func get_combat_modifiers() -> Dictionary:
	var mods := {
		"melee_damage_bonus": 0.0,
		"charged_damage_bonus": 0.0,
		"charged_wind_wave": false,
		"ranged_damage_bonus": 0.0,
		"ranged_multishot_count": 1,
		"ranged_spread_degrees": 12.0,
		"dodge_speed_bonus": 0.0,
		"dodge_duration_bonus": 0.0,
		"stamina_cost_multiplier": 1.0,
		"perfect_dodge_window_bonus": 0.0,
		"hp_regen_per_sec": 0.0,
	}
	for slot_name in equipped_slots.keys():
		var item := get_equipped_item(slot_name)
		if item == null:
			continue
		mods["melee_damage_bonus"] += item.melee_damage_bonus
		mods["charged_damage_bonus"] += item.charged_damage_bonus
		if item.charged_wind_wave:
			mods["charged_wind_wave"] = true
		mods["ranged_damage_bonus"] += item.ranged_damage_bonus
		if item.ranged_multishot_count > int(mods["ranged_multishot_count"]):
			mods["ranged_multishot_count"] = item.ranged_multishot_count
			mods["ranged_spread_degrees"] = item.ranged_spread_degrees
		mods["dodge_speed_bonus"] += item.dodge_speed_bonus
		mods["dodge_duration_bonus"] += item.dodge_duration_bonus
		mods["stamina_cost_multiplier"] *= item.stamina_cost_multiplier
		mods["perfect_dodge_window_bonus"] += item.perfect_dodge_window_bonus
		mods["hp_regen_per_sec"] += item.hp_regen_per_sec
	return mods


func get_total_material_count() -> int:
	var total: int = 0
	for key in inventory.keys():
		total += int(inventory[key])
	return total


func _on_item_showcase_opened(_item: ItemData, _count: int) -> void:
	_open_modal("item_showcase")


func _open_modal(modal_id: String) -> void:
	if modal_id not in _active_modals:
		_active_modals.append(modal_id)
	is_modal_open = not _active_modals.is_empty()


func _close_modal(modal_id: String) -> void:
	_active_modals.erase(modal_id)
	is_modal_open = not _active_modals.is_empty()
	_last_modal_close_msec = Time.get_ticks_msec()
