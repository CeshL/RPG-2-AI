extends Node
## 在独立进程运行 godot --headless --path . --fixed-fps 60 res://tests/phase2_regression.tscn
## 使用真实场景、物理和 Autoload，不读写玩家存档。

const SIZES := [Vector2i(640, 360), Vector2i(740, 360), Vector2i(800, 360), Vector2i(640, 420)]
const OVERWORLD := preload("res://world/island_overworld.tscn")
const SMITH := preload("res://world/interiors/blacksmith_interior.tscn")
const CAVE := preload("res://world/dungeons/sea_cave_dungeon.tscn")

var viewport := SubViewport.new()
var failures := 0
var ghosts := 0
var samples := 0


func _ready() -> void:
	viewport.size = SIZES[0]
	add_child(viewport)
	_run.call_deferred()


func _check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		if failures <= 8:
			push_error(description)


func _run() -> void:
	await _roll(false)
	await _roll(true)
	for size: Vector2i in SIZES:
		viewport.size = size
		await _smith()
	var cave := CAVE.instantiate()
	viewport.add_child(cave)
	_sweep(cave, false)
	cave.free()
	# 旧档在新增西墙内，首个物理帧应回到港镇一侧的安全点。
	GameState.set_custom_spawn(Vector2(2612, 685))
	var island := OVERWORLD.instantiate()
	viewport.add_child(island)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(island.player.position.y < 680, "old save inside harbor wall")
	_terrace(island.player, 704, 1152)
	_terrace(island.player, 1184, 1024)
	_ring(island.player)
	await _names(island.player)
	_sweep(island, true)
	island.free()
	GameState.current_area_title = GameState.WIND_STELE_DEFAULTS["sea_breeze_cliff"].area_title
	GameState.set_custom_spawn(Vector2(2544, 930))
	var old_coast := OVERWORLD.instantiate()
	viewport.add_child(old_coast)
	_check(old_coast.player.global_position == Vector2(2544, 1410), "old cape save inside lower harbor")
	old_coast.free()
	await _travel()
	print("camera samples=", samples, " failures=", failures)
	get_tree().quit(1 if failures else 0)


func _roll(walking: bool) -> void:
	var player := preload("res://entities/player/player.tscn").instantiate() as Player
	var stage := Node2D.new()
	viewport.add_child(stage)
	stage.add_child(player)
	ghosts = 0
	stage.child_entered_tree.connect(_sample_ghost.bind(player))
	if walking:
		Input.action_press("move_right")
	for i in 6:
		await get_tree().physics_frame
	var pose := "walk" if walking else "idle"
	_check(player.sprite.texture == PixelArtFactory.get_player_frame(player.facing_cardinal, pose, player._anim_frame), "start " + pose)
	Input.action_press("dodge_sprint")
	# physics_frame 在物理更新前发出，按键缓冲可能在下一次更新才被消费。
	for i in 3:
		await get_tree().physics_frame
		if player.state == Player.ActionState.DODGE:
			break
	Input.action_release("dodge_sprint")
	_check(player.state == Player.ActionState.DODGE, "roll did not start")
	_check(ghosts == 1, "missing frame-one ghost from " + pose)
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("move_right")
	_check(ghosts >= 5 and player.state != Player.ActionState.DODGE, "incomplete roll")
	print(pose, " -> roll ghosts=", ghosts)
	stage.free()


func _sample_ghost(child: Node, player: Player) -> void:
	if child is Sprite2D and child.z_index == player.z_index - 1:
		ghosts += 1
		var expected := PixelArtFactory.get_player_frame(player.facing_cardinal, "roll", player._anim_frame)
		_check(child.texture == expected, "unexpected ghost texture #%d" % ghosts)


func _view(camera: FollowCamera) -> Rect2:
	camera.force_update_scroll()
	var inverse := viewport.canvas_transform.affine_inverse()
	var rect := Rect2(inverse * Vector2.ZERO, Vector2.ZERO)
	rect.end = inverse * Vector2(viewport.size)
	samples += 1
	return rect


func _smith() -> void:
	GameState.world_flags.erase("quest_blacksmith_ore")
	var room := SMITH.instantiate() as BlacksmithInterior
	viewport.add_child(room)
	await get_tree().process_frame
	GameState.add_item_by_id("blue_crystal_ore", 3)
	room._complete_ore_quest()
	_check(GameState.get_quest_stage("blacksmith_ore") == "completed" and room.camera._shake_timer > 0, "quest shake missing")
	var center := Vector2(320, 180)
	var last := center
	var peak := 0.0
	for i in 30:
		await get_tree().process_frame
		var view := _view(room.camera)
		_check(view.size.is_equal_approx(Vector2(viewport.size)), "wrong viewport")
		_check(view.get_center().is_equal_approx(center), "off-center forge: %s" % view)
		peak = maxf(peak, view.get_center().distance_to(last))
		last = view.get_center()
	_check(peak <= 1.0, "forge oscillation")
	print("forge ", viewport.size, " 30 frames, peak delta=", peak, " center=", last)
	room.get_node("TestHud")._dialogue_overlay._close_dialogue()
	room.free()


func _terrace(player: Player, seam: int, shore: int) -> void:
	for x in [744, 784, 816, 848, 888]:
		var start := Vector2(2112 + x, seam - 55)
		var descent := Vector2(0, 113)
		_check(not player.test_move(Transform2D(0, start), descent), "blocked going south %d" % x)
		_check(not player.test_move(Transform2D(0, start + descent), -descent), "blocked going north %d" % x)
	for x in [150, 490, 735, 897, 936, shore - 10]:
		for side in [-1, 1]:
			var start := Vector2(2112 + x, seam + 4 + side * 40)
			var hit := KinematicCollision2D.new()
			var blocked := player.test_move(Transform2D(0, start), Vector2(0, -side * 40), hit)
			_check(blocked and absf(hit.get_position().y - (seam + side * 24)) < 1, "wall mismatch %s" % start)


func _pass(player: Player, a: Vector2, b: Vector2) -> void:
	var hit := KinematicCollision2D.new()
	if player.test_move(Transform2D(0, a), b - a, hit):
		_check(false, "blocked %s -> %s at %s by %s" % [a, b, hit.get_position(), hit.get_collider()])


func _ring(player: Player) -> void:
	# 实际半径 6.5，原点比脚心低 4。沿各通道横截面双向扫过两边与中心。
	for d in range(-56, 57, 8):
		for gate: Array in [
			[Vector2(864 + d, 354), Vector2(0, 68)],
			# 折角下沿的接缝，东侧 x=992 起重新进林，直行路线见下方 route。
			[Vector2(968, 452 + d), Vector2(16, 0)],
			[Vector2(2112, 532 + d), Vector2(52, 0)],
			[Vector2(1632 + d, 704), Vector2(0, 96)],
			[Vector2(2112, 996 + d), Vector2(88, 0)],
			[Vector2(2112, 1628 + d), Vector2(168, 0)],
			[Vector2(960, 1316 + d), Vector2(88, 0)],
			[Vector2(1520, 1316 + d), Vector2(80, 0)],
			[Vector2(1520, 996 + d), Vector2(80, 0)],
		]:
			_pass(player, gate[0] - gate[1], gate[0] + gate[1])
			_pass(player, gate[0] + gate[1], gate[0] - gate[1])
	var route := PackedVector2Array([
		Vector2(248, 304), Vector2(248, 280), Vector2(872, 280), Vector2(872, 406),
		Vector2(1260, 406), Vector2(1260, 545), Vector2(1600, 545), Vector2(1600, 1312),
		Vector2(754, 1312), Vector2(1600, 1312), Vector2(1600, 992), Vector2(2928, 992),
		Vector2(2928, 536), Vector2(2928, 1312), Vector2(2740, 1312),
		Vector2(2740, 1510), Vector2(2458, 1510), Vector2(2360, 1624), Vector2(1750, 1624)
	])
	for i in range(1, route.size()):
		_pass(player, route[i - 1], route[i])
	for p in [Vector2(256, 704), Vector2(60, 1200), Vector2(1300, 1710), Vector2(1520, 850),
			Vector2(498, 1169), Vector2(3450, 1100), Vector2(3480, 1430)]:
		var hit := KinematicCollision2D.new()
		var blocked := player.test_move(Transform2D(0, p), Vector2.DOWN, hit, 0.08, true)
		_check(blocked and (p.y == 704 or hit.get_collider().is_in_group("water_barrier")), "boundary %s" % p)


func _names(player: Player) -> void:
	for entry in [[Vector2(248, 304), "风鸣悬崖"], [Vector2(1260, 406), "松林溪谷"],
			[Vector2(1600, 992), "金穗风车台地"], [Vector2(764, 1312), "听涛古石林"],
			[Vector2(2440, 992), "下街渔人巷"], [Vector2(2928, 545), "上街广场"],
			[Vector2(2272, 1568), "海风崖道"]]:
		player.teleport_to(entry[0])
		for i in 3:
			await get_tree().physics_frame
		_check(GameState.current_area_title.contains(entry[1]), "missing region " + entry[1])


func _arrival(pos: Vector2) -> void:
	var player: Player = get_tree().current_scene.player
	_check(player.global_position.is_equal_approx(pos), "arrival %s expected %s" % [player.global_position, pos])
	for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		_pass(player, pos, pos + dir * 5)


func _settle() -> void:
	for frame in 100:
		await get_tree().process_frame
		if not GameState.is_transitioning:
			return
	_check(false, "transition timeout")


func _travel() -> void:
	# 保持测试节点常驻根下，让正式切场和同图传送都经过 SceneTransition。
	var tree := get_tree()
	var island := OVERWORLD.instantiate()
	tree.root.add_child(island)
	tree.current_scene = island
	await tree.physics_frame
	for id in GameState.WIND_STELE_ORDER:
		GameState.light_wind_stele(id)
		_check(GameState.get_wind_stele_info(id).spawn_pos == GameState.WIND_STELE_DEFAULTS[id].spawn_pos, "stele " + id)
	for i in [1, 2, 0, 2, 1, 0]:
		var id := GameState.WIND_STELE_ORDER[i]
		GameState.fast_travel_to_stele(id)
		await _settle()
		_arrival(GameState.WIND_STELE_DEFAULTS[id].spawn_pos)
	for step in [[SMITH, Vector2(320, 298)], [OVERWORLD, Vector2(2556, 336)],
			[CAVE, Vector2(448, 555)], [OVERWORLD, Vector2(2272, 1568)]]:
		var scene := tree.current_scene
		var portal: DoorPortal
		for node in scene.find_children("*", "Node2D", true, false):
			if node is DoorPortal and node.target_scene_path == step[0].resource_path:
				portal = node
				break
		if portal == null:
			_check(false, "missing portal " + step[0].resource_path)
			break
		scene.player.teleport_to(portal.global_position)
		portal.interactable.interacted.emit(scene.player)
		await _settle()
		_check(tree.current_scene.scene_file_path == step[0].resource_path, "portal destination")
		_arrival(step[1])
		GameState.set_time_of_day("night" if GameState.time_of_day == "noon" else "noon")
	var last := tree.current_scene
	tree.current_scene = self
	last.free()
	await tree.process_frame
	print("island ring, 7 region names, 6 fast travels, 4 portal crossings checked")


func _sweep(scene: Node, outdoor: bool) -> void:
	var camera: FollowCamera = scene.camera
	var player: Player = scene.player
	for size: Vector2i in SIZES:
		viewport.size = size
		var positions := [Vector2(32, 32), Vector2(862, 606), Vector2(448, 318)]
		if outdoor:
			positions = [Vector2.ZERO, Vector2(3584, 0), Vector2(0, 1760), Vector2(3584, 1760),
				Vector2(64, 1220), Vector2(1940, 1690), Vector2(2272, 1568), Vector2(3416, 410)]
		for pos: Vector2 in positions:
			player.teleport_to(pos)
			camera.snap_to_target()
			EventBus.camera_shake_requested.emit(4.2, 0.28, Vector2(-1, 1))
			var prior := _view(camera).get_center()
			for frame in 30:
				camera._process(1.0 / 60)
				var view := _view(camera)
				_check(view.get_center().distance_to(prior) < 16, "camera jump %s" % view)
				prior = view.get_center()
				if outdoor:
					_check_overworld(view)
				else:
					_check(Rect2(0, 0, 896, 640).encloses(view), "cave overflow %s" % view)
		if outdoor:
			for center in [Vector2(960, 406), Vector2(2112, 532), Vector2(1632, 704),
					Vector2(2928, 704), Vector2(960, 1312), Vector2(2112, 992),
					Vector2(2928, 1184), Vector2(2112, 1624), Vector2(256, 704)]:
				var axis := Vector2.DOWN if center.y in [704, 1184] else Vector2.RIGHT
				player.teleport_to(center - axis * 96)
				camera.snap_to_target()
				for d in range(-96, 96, 2) + range(96, -97, -2):
					player.position = center + axis * d
					var last := camera.global_position
					camera._process(1.0 / 60)
					_check(camera.global_position.distance_to(last) < 5, "seam jump %s" % center)
					_check_overworld(_view(camera))


func _check_overworld(view: Rect2) -> void:
	_check(Rect2(0, 0, 3584, 1760).encloses(view), "overworld void %s" % view)
