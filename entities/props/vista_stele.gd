class_name VistaStele
extends StaticBody2D
## 风灵传送碑（原观景石碑升级 · 方向 A）：首次按 E 点亮风灵共鸣，点亮后可与岛上其他已点亮石碑双向快速传送

@export var vista_id: String = "windsong_cliff"
@export var stele_title: String = "风鸣悬崖 · 观景高坡"
@export var area_title: String = "风鸣悬崖 · 观景高坡"
@export var area_subtitle: String = "无缝东行 → 松林溪谷"
@export var stele_scene_path: String = "res://world/island_overworld.tscn"
@export var arrival_offset: Vector2 = Vector2(0, 26)

@onready var shadow: Sprite2D = $Shadow
@onready var sprite: Sprite2D = $Sprite
@onready var interactable: Interactable = $Interactable

var _pulse_time: float = 0.0
var _lit: bool = false
var _rune_halo: Sprite2D = null


func _ready() -> void:
	shadow.texture = PixelArtFactory.get_building_shadow_texture(30, 8)
	_build_rune_halo()
	_lit = GameState.is_wind_stele_lit(vista_id)
	sprite.texture = PixelArtFactory.get_vista_stele(_lit)

	GameState.register_wind_stele(
		vista_id,
		stele_title,
		global_position + arrival_offset,
		area_title,
		area_subtitle,
		stele_scene_path
	)

	interactable.interacted.connect(_on_interacted)
	EventBus.waypoint_unlocked.connect(_on_waypoint_unlocked)
	_refresh_visual_and_prompt()


func _process(delta: float) -> void:
	_pulse_time += delta
	if _lit:
		var glow := 1.0 + sin(_pulse_time * 3.0) * 0.08
		sprite.modulate = Color(glow * 0.96, glow * 1.04, glow * 1.12, 1.0)
		if _rune_halo != null:
			var base_a: float = 0.78 if GameState.is_dusk_or_night() else 0.36
			_rune_halo.visible = true
			_rune_halo.modulate.a = base_a + sin(_pulse_time * 3.2) * 0.12
	elif _rune_halo != null:
		_rune_halo.visible = false


func _on_interacted(_interactor: Node) -> void:
	if not _lit:
		var newly_lit: bool = GameState.light_wind_stele(vista_id, stele_title)
		_lit = true
		sprite.texture = PixelArtFactory.get_vista_stele(true)
		_refresh_visual_and_prompt()
		_spawn_wind_burst()
		EventBus.camera_shake_requested.emit(1.6, 0.14, Vector2.UP)
		EventBus.floating_text_requested.emit(global_position + Vector2(0, -56), "✦ 风灵共鸣点亮!", Color("#7ef5ff"), true)
		if newly_lit:
			var total_lit: int = GameState.get_lit_wind_stele_count()
			if total_lit >= 2:
				EventBus.toast_requested.emit("已点亮风灵传送碑【%s】！（已连通 %d 座，再按 E 即可双向快速传送）" % [stele_title, total_lit])
			else:
				EventBus.toast_requested.emit("已点亮风灵传送碑【%s】！点亮其他区域石碑后即可双向快速传送" % stele_title)
		return

	GameState.open_wind_stele_dialogue(vista_id)


func _on_waypoint_unlocked(_stele_id: String, _title: String) -> void:
	_refresh_visual_and_prompt()


func _refresh_visual_and_prompt() -> void:
	if not _lit:
		interactable.prompt_text = "点亮风灵传送碑 · %s" % stele_title
		return
	if GameState.get_lit_wind_stele_count() >= 2:
		interactable.prompt_text = "风灵传送碑 · 快速传送"
	else:
		interactable.prompt_text = "风灵传送碑 · 共鸣已点亮"


func _build_rune_halo() -> void:
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var size := 44
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(22.0, 22.0)
	for y in range(size):
		for x in range(size):
			var d: float = (Vector2(x + 0.5, y + 0.5) - center).length() / 22.0
			if d < 1.0:
				var falloff: float = pow(1.0 - d, 2.0) * 0.65
				img.set_pixel(x, y, Color(0.42, 0.94, 1.0, falloff))
	_rune_halo = Sprite2D.new()
	_rune_halo.texture = ImageTexture.create_from_image(img)
	_rune_halo.material = add_mat
	_rune_halo.position = Vector2(0, -30)
	_rune_halo.z_index = 2
	_rune_halo.visible = false
	add_child(_rune_halo)


func _spawn_wind_burst() -> void:
	for i in range(10):
		var mote := ColorRect.new()
		mote.size = Vector2(3, 3)
		mote.color = Color("#8ef6ff") if (i % 2 == 0) else Color("#e6ffff")
		mote.z_index = 6
		add_child(mote)
		var ang: float = TAU * float(i) / 10.0 + randf_range(-0.2, 0.2)
		var start_pos := Vector2(cos(ang) * 8.0, -28.0 + sin(ang) * 6.0)
		mote.position = start_pos
		var end_pos := start_pos + Vector2(cos(ang) * randf_range(16.0, 28.0), randf_range(-34.0, -16.0))
		var tw := mote.create_tween().set_parallel(true)
		tw.tween_property(mote, "position", end_pos, 0.52).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(mote, "modulate:a", 0.0, 0.52)
		tw.chain().tween_callback(mote.queue_free)
