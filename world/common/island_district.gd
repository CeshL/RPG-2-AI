extends Node2D
## 南岛区块共用地面、脚底锚点和海岸。所有坐标均为局部像素。
const Art := preload("res://world/common/island_art.gd")
const Terrace := preload("res://world/common/harbor_terrace.gd")

@onready var ground: Node2D = $GroundLayer
@onready var bridge: Node2D = $BridgeLayer
@onready var walls: StaticBody2D = $Boundaries
@onready var water: StaticBody2D = $WaterBarriers
@onready var entities: Node2D = $Entities
var art := Art.new()
var phase := 0.0
var lamps: Array[Sprite2D] = []
var foam: Array[Sprite2D] = []
var origins: Array[Vector2] = []


func region(size: Vector2, announce_area: Callable) -> void:
	var area := Area2D.new()
	area.collision_layer = 0
	area.collision_mask = 2
	add_child(area)
	shape(area, Rect2(Vector2.ZERO, size).grow(-10))
	area.body_entered.connect(_entered.bind(announce_area))
	EventBus.time_of_day_changed.connect(_lighting)
	_lighting(GameState.time_of_day, "")


func _entered(body: Node2D, announce_area: Callable) -> void:
	if body is Player:
		announce_area.call()


func _lighting(period: String, _label: String) -> void:
	for lamp in lamps:
		lamp.visible = period in ["night", "dusk"]
		lamp.modulate.a = 0.82 if period == "night" else 0.45


func _process(delta: float) -> void:
	phase += delta
	for i in foam.size():
		var wave := phase * 1.8 + i * 0.67
		var dir := Vector2.LEFT if foam[i].rotation != 0 else Vector2.DOWN
		foam[i].position = origins[i] + dir * roundf(4.0 * sin(wave))
		foam[i].modulate.a = 0.57 + 0.39 * cos(wave)


func shape(parent: CollisionObject2D, rect: Rect2) -> void:
	var cs := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	cs.shape = box
	cs.position = rect.get_center()
	parent.add_child(cs)


func sprite(parent: Node, tex: Texture2D, pos: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = tex
	s.position = pos
	parent.add_child(s)
	return s


func prop(tex: Texture2D, feet: Vector2, footprint: Vector2, inset := 0) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = feet
	entities.add_child(body)
	var shade := sprite(body, PixelArtFactory.get_building_shadow_texture(int(footprint.x), 10), Vector2.ZERO)
	shade.z_index = -1
	sprite(body, tex, Vector2(0, inset - tex.get_height() * 0.5))
	shape(body, Rect2(Vector2(-footprint.x * 0.5, -footprint.y), footprint))
	return body


func glow(pos: Vector2, size := 1.0) -> void:
	var tex := PixelArtFactory._get_cached("district_light", func() -> Texture2D:
		var image := PixelArtFactory._make_img(80, 80)
		for y in 80:
			for x in 80:
				var t := maxf(0, 1 - Vector2(x - 40, y - 40).length() / 40)
				image.set_pixel(x, y, Color(1, 0.73, 0.32, t * t))
		return ImageTexture.create_from_image(image)
	)
	var halo := sprite(entities, tex, pos)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	halo.material = mat
	halo.scale = Vector2.ONE * size
	halo.z_index = 4
	lamps.append(halo)


func cottage(pos: Vector2, variant: int, tint: Color) -> void:
	var house := prop(PixelArtTown.get_cottage_building(variant), pos, Vector2(94, 38), 6)
	house.modulate = tint
	glow(pos + Vector2(15, -27))


func breaker(pos: Vector2, west := false) -> void:
	var tex := Art.texture("shore_foam", func() -> Texture2D:
		var image := PixelArtFactory._make_img(36, 16)
		for x in 36:
			var y := roundi(4 + sin(x * 0.22) * 2 + x % 3)
			image.fill_rect(Rect2i(x, y, 1, 4), Color("#9bf2dc"))
			image.fill_rect(Rect2i(x, y, 1, 2), Color("#faffec"))
			image.set_pixel(x, y + 5 + x % 2, Color("#aafff5"))
		return ImageTexture.create_from_image(image)
	)
	var crest := sprite(bridge, tex, pos)
	if west:
		crest.rotation = PI / 2
	foam.append(crest)
	origins.append(pos)


# 每 16 像素取一次岸线，崖顶、阻挡与拍岸白沫共用落差。
func coast(width: int, west: bool) -> void:
	var length := 1056 if west else width
	var depth := width if west else 1056
	var edges := PackedInt32Array()
	for start in range(0, length, 16):
		var world_x := global_position.x + start
		var edge := roundi(940 + sin(world_x * 0.015) * 17 + sin(world_x * 0.037) * 6)
		if west:
			edge = roundi(110 + 31 * sin(start * 0.014) + 9 * cos(start * 0.047))
		elif width == 1152:
			# 西通山道延伸到 y=984，沿最后 10 列完整保留路肩。
			edge = maxi(edge, 1000 - maxi(0, 832 - start) / 2)
		edges.append(edge)
		if west:
			shape(water, Rect2(0, start, edge, 16))
		else:
			shape(water, Rect2(start, edge, 16, depth - edge))
		if start % 32 == 0 and (not west or start in range(96, 928)) and (west or width > 960 or start >= 128):
			breaker(Vector2(edge - 23, start + 16) if west else Vector2(start + 16, edge + 27))
	var key := "low_coast_%d_%s" % [width, west]
	var coast_tex := Art.texture(key, _coast_image.bind(edges, west))
	var at := Vector2(88, 528) if west else Vector2(width * 0.5, 968)
	sprite(ground, coast_tex, at)


func _coast_image(edges: PackedInt32Array, west: bool) -> Texture2D:
	var length := edges.size() * 16
	var img := PixelArtFactory._make_img(176 if west else length, length if west else 176)
	var rng := RandomNumberGenerator.new()
	rng.seed = length
	for i in length:
		var edge := edges[i >> 4]
		var shore := 176 - edge if west else edge - 880
		var transition := edge != edges[maxi(0, (i >> 4) - 1)] and i % 16 == 0
		for j in range(shore - 3, 176):
			var d := j - shore
			var c := Color("#27608d")
			if d < 0:
				c = Color("#b4ca74") if i % 5 != 0 else Color("#688764")
			elif d < 19:
				c = Color("#959287").lerp(Color("#344462"), d * 0.042)
				if (i + int(d / 7.0) * 8) % 21 == 0 or d % 7 == 6 or transition:
					c = c.darkened(0.26)
			elif d < 64:
				c = Color("#49bfbe").lerp(c, (d - 19) / 45.0)
			if d > 21 and (i + 13 * j) % 91 < 10 and j % 5 == 0:
				c = c.lightened(0.26)
			if rng.randf() < 0.04:
				c = c.lightened(0.08)
			img.set_pixelv(Vector2i(175 - j, i) if west else Vector2i(i, j), c)
	return ImageTexture.create_from_image(img)
