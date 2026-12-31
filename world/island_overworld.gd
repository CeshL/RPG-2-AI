extends Node2D
## 《风鸣海屿》室外无缝大世界（乐高子场景拼接架构）
## 112 × 51 格陆地，北岸另留 128px 天海带。
## 推门进出室内建筑（红炉铁匠铺等）走 SceneTransition + 命名出生点路由

const TILE_SIZE: int = 32
const TOTAL_COLS: int = 112
const TOTAL_ROWS: int = 51
const CLIFF_TOP_Y: int = 128

const SPAWN_POINTS: Dictionary = {
	"default": Vector2(248, 304),
	"harbor_blacksmith_door": Vector2(2556, 336),
	"harbor_west_gate": Vector2(2164, 512),
	"sea_cave_entrance": Vector2(2272, 1568),
}

@onready var horizon_layer: Node2D = $HorizonBackdrop
@onready var player: Player = $WorldChunks/Player
@onready var camera: FollowCamera = $FollowCamera
@onready var effects_layer: Node2D = $EffectsLayer

var _clouds: Array[ColorRect] = []
var _wind_motes: Array[Dictionary] = []
var _world_modulate: CanvasModulate = null
var _sky_band_rects: Array[ColorRect] = []
var _sea_glints: Array[ColorRect] = []
var _temple_rects: Array[ColorRect] = []
var _star_dots: Array[ColorRect] = []
var _fireflies: Array[Dictionary] = []
var _tod_tween: Tween = null
var _night_phase: float = 0.0


func _enter_tree() -> void:
	# 旧海湾与新下街重合，按旧地名辨认这段精确落点。先于区块的护坡检测。
	if GameState.has_custom_spawn_pos and GameState.current_area_title == GameState.WIND_STELE_DEFAULTS["sea_breeze_cliff"].area_title:
		if Rect2(2112, 704, 1280, 480).has_point(GameState.custom_spawn_pos):
			GameState.custom_spawn_pos.y += 480


func _ready() -> void:
	_world_modulate = CanvasModulate.new()
	_world_modulate.name = "WorldDaylightModulate"
	add_child(_world_modulate)

	_build_island_horizon()
	_spawn_wind_motes()
	_spawn_fireflies()

	var spawn_id: String = GameState.next_spawn_id
	if GameState.has_custom_spawn_pos:
		player.global_position = GameState.consume_custom_spawn_pos()
	else:
		if not SPAWN_POINTS.has(spawn_id):
			spawn_id = "default"
		player.global_position = SPAWN_POINTS[spawn_id]
	GameState.next_spawn_id = "default"

	camera.set_target(player)
	camera.south_corner = Vector2.ZERO
	camera.south_bottom = 0
	camera.set_map_bounds(Rect2(0, 0, TOTAL_COLS * TILE_SIZE, CLIFF_TOP_Y + TOTAL_ROWS * TILE_SIZE))
	camera.snap_to_target()

	EventBus.floating_text_requested.connect(_on_floating_text_requested)
	EventBus.time_of_day_changed.connect(_on_time_of_day_changed)
	_apply_time_of_day(GameState.time_of_day, false)

	var p := player.global_position
	if p.y >= 704:
		if p.x < 960:
			WhisperingStonesChunk.announce()
		elif p.x < 2112:
			GoldenWindmillChunk.announce()
		elif p.y < 1184:
			HarborLowerChunk.announce()
		else:
			SeaBreezeCliffChunk.announce()
	elif p.x >= 2112:
		EventBus.area_changed.emit("月牙港镇 · 上街广场", "推门进红炉铁匠铺 | 东端码头风灵传送碑")
	elif player.global_position.x >= 960.0:
		EventBus.area_changed.emit("松林溪谷 · 石拱桥", "西返悬崖 | 东北古林祭坛 | 东抵月牙港镇")
	else:
		EventBus.area_changed.emit("风鸣悬崖 · 观景高坡", "无缝东行 → 松林溪谷 → 月牙港镇")

	if not GameState.pending_toast_message.is_empty():
		var msg := GameState.pending_toast_message
		GameState.pending_toast_message = ""
		EventBus.toast_requested.emit(msg)


func _process(delta: float) -> void:
	_night_phase += delta
	var total_w: float = float(TOTAL_COLS * TILE_SIZE)
	for cloud in _clouds:
		cloud.position.x += 7.5 * delta
		if cloud.position.x > total_w + 120.0:
			cloud.position.x = -140.0

	for item in _wind_motes:
		var node: ColorRect = item["node"]
		var spd: float = item["speed"]
		var phase: float = item["phase"] + delta * 2.1
		item["phase"] = phase
		node.position.x += spd * delta
		node.position.y += sin(phase) * 8.5 * delta
		if node.position.x > total_w + 20.0:
			node.position.x = item["start_x"]
			node.position.y = randf_range(item["start_y"] + 12.0, item["start_y"] + TOTAL_ROWS * TILE_SIZE - 24.0)

	var ff_target_alpha: float = 0.0
	if GameState.time_of_day == "night":
		ff_target_alpha = 0.92
	elif GameState.time_of_day == "dusk":
		ff_target_alpha = 0.48
	for ff in _fireflies:
		var fnode: ColorRect = ff["node"]
		var ph: float = float(ff["phase"]) + delta * float(ff["speed"])
		ff["phase"] = ph
		var base_pos: Vector2 = ff["origin"] as Vector2
		fnode.position = base_pos + Vector2(cos(ph) * 14.0, sin(ph * 1.4) * 9.0)
		var pulse: float = 0.55 + 0.45 * sin(ph * 2.6)
		fnode.color.a = ff_target_alpha * pulse

	if GameState.time_of_day == "night":
		for i in range(_star_dots.size()):
			var star := _star_dots[i]
			star.color.a = 0.45 + 0.45 * sin(_night_phase * 2.2 + float(i) * 0.9)


func _build_island_horizon() -> void:
	var total_w: float = float(TOTAL_COLS * TILE_SIZE)

	# 1. 贯通整座北岸的清透天空与海面色带
	var sky_bands := [
		[0.0, 42.0, Color("#6da8df")],
		[42.0, 32.0, Color("#8fc3eb")],
		[74.0, 26.0, Color("#c3e0f2")],
		[100.0, 62.0, Color("#4982b8")],
		[128.0, 36.0, Color("#3a6fa3")],
	]
	for band in sky_bands:
		var rect := ColorRect.new()
		rect.position = Vector2(0.0, band[0])
		rect.size = Vector2(total_w, band[1])
		rect.color = band[2]
		horizon_layer.add_child(rect)
		_sky_band_rects.append(rect)

	# 1.5 星夜天空闪烁星点（白昼透明，星夜显现）
	for s_idx in range(34):
		var star := ColorRect.new()
		star.position = Vector2(44.0 + float(s_idx) * 104.0 + float((s_idx * 37) % 48), 6.0 + float((s_idx * 23) % 58))
		star.size = Vector2(2, 2)
		star.color = Color(0.95, 0.98, 1.0, 0.0)
		horizon_layer.add_child(star)
		_star_dots.append(star)

	# 2. 海面阳光波光条（横贯全岛北岸至月牙港湾）
	for i in range(68):
		var glint := ColorRect.new()
		glint.position = Vector2(56.0 + i * 52.0, 106.0 + (i % 3) * 8.0)
		glint.size = Vector2(18.0 + (i % 4) * 6.0, 2.0)
		glint.color = Color(0.95, 0.97, 0.88, 0.45)
		horizon_layer.add_child(glint)
		_sea_glints.append(glint)

	# 3. 远方海岛与云端白色「星陨神殿」剪影
	for offset_x in [0.0, 1060.0, 2240.0]:
		var distant_island := Polygon2D.new()
		distant_island.color = Color("#7ea6cc")
		distant_island.polygon = PackedVector2Array([
			Vector2(620 + offset_x, 102), Vector2(680 + offset_x, 68), Vector2(745 + offset_x, 76),
			Vector2(820 + offset_x, 56), Vector2(910 + offset_x, 66), Vector2(960 + offset_x, 102),
		])
		horizon_layer.add_child(distant_island)

	var temple_parts := [
		[Vector2(760, 40), Vector2(88, 22), Color("#e6e8ec")],
		[Vector2(772, 24), Vector2(16, 20), Color("#f2f4f7")],
		[Vector2(798, 18), Vector2(22, 26), Color("#f7f8fa")],
		[Vector2(828, 28), Vector2(14, 16), Color("#e2e6ec")],
		[Vector2(736, 52), Vector2(26, 12), Color("#d7dde6")],
	]
	for part in temple_parts:
		var p := ColorRect.new()
		p.position = part[0]
		p.size = part[1]
		p.color = part[2]
		horizon_layer.add_child(p)
		_temple_rects.append(p)

	# 4. 横贯全岛的漂浮云朵
	var cloud_specs := [
		[Vector2(80, 32), Vector2(74, 16)],
		[Vector2(290, 22), Vector2(96, 18)],
		[Vector2(540, 38), Vector2(82, 14)],
		[Vector2(740, 56), Vector2(118, 14)],
		[Vector2(1120, 28), Vector2(92, 16)],
		[Vector2(1460, 44), Vector2(108, 15)],
		[Vector2(1820, 24), Vector2(86, 17)],
		[Vector2(2260, 34), Vector2(98, 16)],
		[Vector2(2680, 22), Vector2(114, 18)],
		[Vector2(3080, 40), Vector2(90, 15)],
		[Vector2(3420, 28), Vector2(104, 16)],
	]
	for spec in cloud_specs:
		var c := ColorRect.new()
		c.position = spec[0]
		c.size = spec[1]
		c.color = Color(0.98, 0.98, 0.96, 0.82)
		horizon_layer.add_child(c)
		_clouds.append(c)

	# 5. 北侧边缘：风鸣悬崖与松林溪谷用石灰岩悬崖，月牙港镇北岸平滑切为港口石砌海堤
	for col in range(TOTAL_COLS):
		if col >= 46 and col <= 48:
			var falls := ColorRect.new()
			falls.position = Vector2(col * TILE_SIZE, CLIFF_TOP_Y - 12)
			falls.size = Vector2(TILE_SIZE, 16)
			falls.color = Color("#74c7eb")
			horizon_layer.add_child(falls)
			continue
		if col >= 102:
			continue
		var edge := Sprite2D.new()
		edge.centered = false
		edge.position = Vector2(col * TILE_SIZE, CLIFF_TOP_Y - 12)
		edge.texture = PixelArtTown.get_harbor_seawall_tile() if col >= 66 else PixelArtFactory.get_cliff_edge_tile()
		edge.region_enabled = true
		edge.region_rect = Rect2(0, 0, TILE_SIZE, 12)
		horizon_layer.add_child(edge)


func _spawn_wind_motes() -> void:
	var palette := [Color(1.0, 0.98, 0.88, 0.72), Color(0.98, 0.88, 0.56, 0.62), Color(0.86, 0.98, 0.84, 0.52)]
	for i in range(132):
		var start_x := 0.0
		var start_y := float(CLIFF_TOP_Y)
		var mote := ColorRect.new()
		mote.size = Vector2(2, 2)
		mote.color = palette[i % palette.size()]
		mote.position = Vector2(
			randf_range(start_x, float(TOTAL_COLS * TILE_SIZE)),
			randf_range(start_y, start_y + TOTAL_ROWS * TILE_SIZE)
		)
		effects_layer.add_child(mote)
		_wind_motes.append({
			"node": mote,
			"start_x": start_x, "start_y": start_y,
			"speed": randf_range(14.0, 28.0),
			"phase": randf_range(0.0, TAU),
		})


func _spawn_fireflies() -> void:
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var ff_colors: Array[Color] = [Color("#a8ff8c"), Color("#ffe87d"), Color("#8ef6ff")]
	for i in range(64):
		var dot := ColorRect.new()
		dot.size = Vector2(3, 3)
		var base_c: Color = ff_colors[i % ff_colors.size()]
		dot.color = Color(base_c.r, base_c.g, base_c.b, 0.0)
		dot.material = add_mat
		var origin := Vector2(
			randf_range(140.0, 3160.0),
			randf_range(float(CLIFF_TOP_Y + 36), float(CLIFF_TOP_Y + TOTAL_ROWS * TILE_SIZE - 42))
		)
		effects_layer.add_child(dot)
		dot.position = origin
		_fireflies.append({
			"node": dot,
			"origin": origin,
			"phase": randf_range(0.0, TAU),
			"speed": randf_range(1.1, 2.1),
		})


func _on_time_of_day_changed(period_id: String, _period_label: String) -> void:
	_apply_time_of_day(period_id, true)


func _apply_time_of_day(period_id: String, animate: bool) -> void:
	var world_tint := Color.WHITE
	var sky_palette: Array[Color] = [Color("#6da8df"), Color("#8fc3eb"), Color("#c3e0f2"), Color("#4982b8"), Color("#3a6fa3")]
	var glint_col := Color(0.95, 0.97, 0.88, 0.45)
	var cloud_col := Color(0.98, 0.98, 0.96, 0.82)
	var temple_col := Color("#edf1f5")
	var star_alpha: float = 0.0

	match period_id:
		"dawn":
			world_tint = Color(0.92, 0.95, 1.03, 1.0)
			sky_palette = [Color("#4e7fb8"), Color("#7ca8d6"), Color("#ebc8b2"), Color("#467eb3"), Color("#376899")]
			glint_col = Color(1.0, 0.89, 0.78, 0.48)
			cloud_col = Color(1.0, 0.92, 0.88, 0.84)
			temple_col = Color("#f5eae4")
		"dusk":
			world_tint = Color(1.04, 0.83, 0.70, 1.0)
			sky_palette = [Color("#4a4172"), Color("#915373"), Color("#ee8d62"), Color("#5c5182"), Color("#45416e")]
			glint_col = Color(1.0, 0.78, 0.45, 0.62)
			cloud_col = Color(1.0, 0.78, 0.64, 0.82)
			temple_col = Color("#ffd9b8")
			star_alpha = 0.25
		"night":
			world_tint = Color(0.56, 0.67, 0.89, 1.0)
			sky_palette = [Color("#141e38"), Color("#1d2d52"), Color("#2b426e"), Color("#182b4d"), Color("#122240")]
			glint_col = Color(0.68, 0.88, 1.0, 0.35)
			cloud_col = Color(0.45, 0.56, 0.74, 0.50)
			# 呼应港镇老渔夫阿海伯伏笔：天黑时云端白石神殿透出神秘青光！
			temple_col = Color("#bff6ff")
			star_alpha = 0.85

	var dur: float = 1.0 if animate else 0.0
	if _tod_tween != null and _tod_tween.is_valid():
		_tod_tween.kill()

	if dur <= 0.0:
		if _world_modulate != null:
			_world_modulate.color = world_tint
		for i in range(mini(_sky_band_rects.size(), sky_palette.size())):
			_sky_band_rects[i].color = sky_palette[i]
		for g in _sea_glints:
			g.color = glint_col
		for c in _clouds:
			c.color = cloud_col
		for t in _temple_rects:
			t.color = temple_col
		for st in _star_dots:
			st.color.a = star_alpha
		return

	_tod_tween = create_tween().set_parallel(true)
	if _world_modulate != null:
		_tod_tween.tween_property(_world_modulate, "color", world_tint, dur)
	for i in range(mini(_sky_band_rects.size(), sky_palette.size())):
		_tod_tween.tween_property(_sky_band_rects[i], "color", sky_palette[i], dur)
	for g in _sea_glints:
		_tod_tween.tween_property(g, "color", glint_col, dur)
	for c in _clouds:
		_tod_tween.tween_property(c, "color", cloud_col, dur)
	for t in _temple_rects:
		_tod_tween.tween_property(t, "color", temple_col, dur)
	for st in _star_dots:
		_tod_tween.tween_property(st, "color:a", star_alpha, dur)


func _on_floating_text_requested(world_pos: Vector2, text: String, color: Color, is_crit: bool) -> void:
	FloatingText.spawn(effects_layer, world_pos, text, color, is_crit)
