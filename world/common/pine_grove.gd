extends Node
## 树根直接挂在区块的 Entities 下参与 Y-Sort。只有前景树需要逐帧检查遮挡。

var _crowns: Array[Sprite2D] = []
var _player: Player


func plant(entities: Node2D, pos: Vector2, background: bool = false) -> void:
	var root: Node2D
	if background:
		root = Node2D.new()
	else:
		var trunk := StaticBody2D.new()
		trunk.add_to_group("pass_obstacle")
		trunk.collision_layer = 1
		trunk.collision_mask = 0
		var cs := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 9.0
		cs.shape = circle
		cs.position = Vector2(0, -4)
		trunk.add_child(cs)
		root = trunk
	root.position = pos
	entities.add_child(root)

	var shadow := Sprite2D.new()
	shadow.texture = PixelArtFactory.get_pine_shadow_texture()
	shadow.position = Vector2(0, -1)
	shadow.z_index = -1
	root.add_child(shadow)

	var crown := Sprite2D.new()
	crown.texture = PixelArtFactory.get_pine_tree()
	crown.position = Vector2(0, -34)
	root.add_child(crown)
	if background:
		crown.modulate = Color(0.86, 0.92, 0.89)
	else:
		_crowns.append(crown)


func _process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Player
		if _player == null:
			return
	var weight := 1.0 - exp(-14.0 * delta)
	for crown in _crowns:
		var offset := (crown.get_parent() as Node2D).global_position - _player.global_position
		var behind := absf(offset.x) < 28.0 and offset.y >= 2.0 and offset.y <= 72.0
		crown.modulate.a = lerpf(crown.modulate.a, 0.42 if behind else 1.0, weight)
