class_name TidalMap
extends Node2D
## 海岸与洞窟共用的静态地形、实体与呼吸光。所有布局均用区块局部坐标。

@onready var ground: Node2D = $Ground
@onready var entities: Node2D = $Entities

var _lights: Array[Sprite2D] = []
var _phase := 0.0


func _process(delta: float) -> void:
	_phase += delta
	for i in _lights.size():
		_lights[i].modulate.a = 0.76 + 0.21 * sin(_phase * 2.3 + i * 1.7)


func picture(parent: Node, tex: Texture2D, pos: Vector2) -> Sprite2D:
	var spr := Sprite2D.new()
	spr.texture = tex
	spr.position = pos
	parent.add_child(spr)
	return spr


# 两端台阶都按实际宽度逐级铺砌，避免拉伸整幅山道贴图。
static func coastal_steps(cave: bool) -> Texture2D:
	var key := "sea_cave_steps" if cave else "harbor_south_steps"
	return PixelArtFactory._get_cached(key, func() -> Texture2D:
		var custom := PixelArtFactory.load_first_or_fallback(["res://assets/tiles/%s.png" % key])
		if custom != null:
			return custom
		var width := 96 if cave else 160
		var count := 8 if cave else 6
		var img := PixelArtFactory._make_img(width, count * 8)
		var stone := Color("#53748c") if cave else Color("#c9b799")
		var seam := Color("#122a46") if cave else Color("#67594b")
		var edge := Color("#90c3cb") if cave else Color("#f0dcaf")
		var rng := RandomNumberGenerator.new()
		rng.seed = width
		for step in count:
			var y := step * 8
			var margin := 4 + step if cave else 4
			img.fill_rect(Rect2i(margin, y, width - 2 * margin, 8), seam)
			var x := margin
			while x < width - margin:
				var w := mini(width - margin - x, rng.randi_range(24, 42))
				if width - margin - x - w < 12:
					w = width - margin - x
				var top := stone.darkened(rng.randf_range(0, 0.16))
				img.fill_rect(Rect2i(x + 1, y, w - 1, 5), top)
				img.fill_rect(Rect2i(x + 1, y + 4, w - 2, 1), edge)
				img.fill_rect(Rect2i(x + 1, y + 5, w - 1, 2), top.darkened(0.32))
				img.fill_rect(Rect2i(x + rng.randi_range(1, w - 6), y + 2, 4, 1), top.darkened(0.14))
				x += w
			for side in [margin - 4, width - margin - 3]:
				img.fill_rect(Rect2i(side, y, 7, 8), seam)
				img.fill_rect(Rect2i(side + 1, y, 5, 6), stone)
				img.fill_rect(Rect2i(side + 1, y, 5, 1), edge)
		return ImageTexture.create_from_image(img)
	)


func block(rect: Rect2, water := false) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	if water:
		body.add_to_group("water_barrier")
	body.position = rect.get_center()
	_rectangle(body, rect.size)
	add_child(body)
	return body


func _rectangle(parent: Node, size: Vector2) -> CollisionShape2D:
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = size
	cs.shape = rect
	parent.add_child(cs)
	return cs


func interaction(pos: Vector2, prompt: String, handler: Callable) -> Interactable:
	var area := Interactable.new()
	area.position = pos
	area.prompt_text = prompt
	_rectangle(area, Vector2(36, 30))
	area.interacted.connect(handler)
	entities.add_child(area)
	return area


func door(pos: Vector2, prompt: String, path: String, spawn := "default") -> void:
	var portal := preload("res://entities/props/door_portal.tscn").instantiate() as DoorPortal
	portal.position = pos
	portal.door_prompt = prompt
	portal.target_scene_path = path
	portal.target_spawn_id = spawn
	entities.add_child(portal)


func hermit(pos: Vector2) -> void:
	var crab := preload("res://entities/enemies/woodland_enemy.tscn").instantiate() as WoodlandEnemy
	crab.enemy_data = preload("res://data/enemies/tidal_hermit_crab.tres")
	crab.position = pos
	entities.add_child(crab)


func glow(pos: Vector2, radius: float, tint := Color("#39ecff")) -> Sprite2D:
	var texture := PixelArtFactory._get_cached("tidal_glow", func() -> Texture2D:
		var img := PixelArtFactory._make_img(64, 64)
		for y in 64:
			for x in 64:
				var d := Vector2(x - 32, y - 32).length() / 32.0
				img.set_pixel(x, y, Color(1, 1, 1, pow(maxf(0, 1 - d), 2)))
		return ImageTexture.create_from_image(img)
	)
	var halo := picture(self, texture, pos)
	halo.scale = Vector2.ONE * radius / 32.0
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	halo.material = mat
	halo.modulate = tint
	halo.z_index = 2
	_lights.append(halo)
	return halo


# 分层石拱，闭合时中央有潮汐菱纹。洞门与石闸使用独立热插拔槽位。
func arch_texture(kind: String) -> Texture2D:
	return PixelArtFactory._get_cached(kind, func() -> Texture2D:
		var custom := PixelArtFactory.load_first_or_fallback(["res://assets/sprites/props/%s.png" % kind])
		if custom != null:
			return custom
		var img := PixelArtFactory._make_img(112, 80)
		var cave := kind == "tidal_cave_mouth"
		var opened := kind == "tidal_gate_open"
		for x in 112:
			var dx := absf(x - 55.5)
			var top := int(5 + dx * dx * 0.011)
			var rim := 12 if dx < 43 else 80
			for y in range(top, 80):
				var col := Color("#657690") if cave else Color("#354472")
				if y < top + 4 or y % 16 == 0:
					col = Color("#b5c4cb") if cave else Color("#6088ab")
				if y > top + rim:
					if opened:
						continue
					col = Color("#0c1939") if cave else Color("#213865")
					if cave:
						# 内壁随洞深收窄，洞底潮光落在石阶上。
						var ledge := dx + maxf(0.0, 64 - y) * 0.53
						if ledge > 31 + (y % 12) * 0.3:
							col = Color("#1e385e")
						if y > 68 and dx < 38:
							col = Color("#214667") if y % 4 != 0 else Color("#497d96")
						if dx < 29 and y == 66 + x % 3:
							col = Color("#46d3fa")
					if not cave and (x % 14 == 0 or y > 73):
						col = Color("#142044")
					if not cave and absf(dx + absf(y - 48) * 0.7 - 14) < 2:
						col = Color("#65fff7")
				img.set_pixel(x, y, col)
		PixelArtFactory._outline_image(img, Color("#10243d"))
		return ImageTexture.create_from_image(img)
	)
