extends RefCounted
## 风鸣悬崖东侧折角。石阶、平台与两翼碰撞都在悬崖本地坐标内。
const VALLEY_GRASS := Color(0.76, 0.89, 0.96)


static func build(ground: Node2D, walls: StaticBody2D, valley: bool) -> void:
	# 旧档保存精确坐标。等大世界应用落点后，在主角首个物理帧前检查。
	var bounds := Rect2(0, 0, 1152 if valley else 960, 576)
	if GameState.has_custom_spawn_pos and bounds.has_point(walls.to_local(GameState.custom_spawn_pos)):
		walls.get_tree().physics_frame.connect(_check_spawn.bind(walls, bounds), Object.CONNECT_ONE_SHOT)
	if valley:
		return

	_stamp(ground, PixelArtFactory.get_cliff_approach(), Vector2(672, 128))
	_stamp(ground, PixelArtFactory.get_cliff_ridge(188), Vector2(924, 0))
	_stamp(ground, PixelArtFactory.get_cliff_ridge(320), Vector2(772, 256))
	_stamp(ground, PixelArtFactory.get_cliff_drop_wall_tile(), Vector2(776, 180))
	# 原六级石阶保留两侧护阶石，在中间补 48px 原生踏面，净宽四格。
	var steps := PixelArtFactory.get_cliff_stair_tile()
	for slice: Vector3i in [Vector3i(0, 56, 784), Vector3i(32, 48, 840), Vector3i(56, 56, 888)]:
		var part := AtlasTexture.new()
		part.atlas = steps
		part.region = Rect2(slice.x, 0, slice.y, 168)
		_stamp(ground, part, Vector2(slice.z, 136))

	# 北脊、正面两肩、南脊首尾咬合，通道 x=800..928。
	for rect: Rect2 in [
		Rect2(928, 0, 28, 188),
		Rect2(776, 188, 24, 68), Rect2(928, 188, 28, 68),
		Rect2(776, 256, 24, 320),
	]:
		var shape := RectangleShape2D.new()
		shape.size = rect.size
		var collision := CollisionShape2D.new()
		collision.position = rect.get_center()
		collision.shape = shape
		walls.add_child(collision)


static func _stamp(ground: Node2D, texture: Texture2D, pos: Vector2) -> void:
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.position = pos
	sprite.centered = false
	# 北脊的软影可跨区界，压在两侧草砖之上。
	sprite.z_index = 1
	ground.add_child(sprite)


static func _check_spawn(walls: StaticBody2D, bounds: Rect2) -> void:
	if not is_instance_valid(walls):
		return
	var player := walls.get_tree().get_first_node_in_group("player") as Player
	if player == null:
		return
	var feet := player.shape_find_owner(0)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = player.shape_owner_get_shape(feet, 0)
	query.transform = player.global_transform * player.shape_owner_get_transform(feet)
	query.collision_mask = 1
	var space := walls.get_world_2d().direct_space_state
	for hit in space.intersect_shape(query):
		if hit.collider != walls and not hit.collider.is_in_group("pass_obstacle"):
			continue
		# 仅在新增地形占住旧落点时，逐圈找可站立位置。原存档不回写。
		var origin := query.transform
		query.collision_mask = player.collision_mask
		query.margin = 6.0
		for radius in range(8, 257, 8):
			for i in range(16):
				var offset := (Vector2.from_angle(i * TAU / 16.0) * radius).round()
				if not bounds.has_point(walls.to_local(player.global_position + offset)):
					continue
				query.transform = origin.translated(offset)
				if space.intersect_shape(query, 1).is_empty():
					player.global_position += offset
					return
		return
