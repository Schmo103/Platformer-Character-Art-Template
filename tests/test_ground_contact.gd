extends GutTest
## Plays clips in the real test level, moved by real physics, and checks that the body, the
## weapon and the poses go by the floor and by gravity.

const DEMO: String = "res://demo/demo.tscn"
const KING: String = "res://characters/exiled_king.tres"
const WANDERER: String = "res://characters/wanderer.tres"
const FLOOR_Y: float = 640.0
## Deepest a drawn point may be below the floor, in pixels at the size of the demo.
const DEEPEST: float = 9.0

var _level: Node2D
var _player: PlatformerController2D
var _character: ProceduralCharacter2D


func _enter(path: String, place: Vector2 = Vector2(450.0, FLOOR_Y)) -> void:
	_level = (load(DEMO) as PackedScene).instantiate()
	_level.set("start_character", load(path))
	add_child_autofree(_level)
	_player = _level.get_node("Player")
	_character = _level.get_node("Player/Character")
	await wait_physics_frames(2)
	_player.position = place
	await wait_physics_frames(20)


## Returns the lowest drawn point of the parts on [param bones], in the world.
func _lowest(bones: Array[StringName]) -> float:
	var lowest: float = -INF
	for part: BodyPart in _character.definition.parts:
		if part is ShapePart and not part is BendPart and bones.has(part.bone_name):
			var place: Transform2D = _character.get_bone(part.bone_name).global_transform
			place *= Transform2D(part.rotation, part.offset)
			for point: Vector2 in place * (part as ShapePart).points:
				lowest = maxf(lowest, point.y)
	return lowest


func test_feet_stand_on_the_floor_and_not_in_it() -> void:
	await _enter(WANDERER)
	var foot: BoneDefinition = _character.definition.rig.find_bone(&"foot_front")
	var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		_character.definition.rig.bones_parent_first(), null
	)
	var height: float = _character.get_bone(foot.name).global_position.y - FLOOR_Y
	assert_almost_eq(height, rest[foot.name].origin.y * _character.scale.y, 0.5)


func test_a_collapsed_body_lies_on_the_floor() -> void:
	for path: String in [KING, WANDERER]:
		await _enter(path)
		_character.play_action_by_id(&"collapse")
		await wait_physics_frames(120)
		var trunk: float = _lowest([&"hips", &"spine", &"head"])
		# A coat or mantle can be between the trunk and the floor.
		assert_between(trunk, FLOOR_Y - 14.0, FLOOR_Y + DEEPEST, "the trunk of " + path)
		assert_gt(_character.get_bone(&"hips").global_position.y, FLOOR_Y - 45.0, path)
		_level.free()


func test_nothing_goes_through_the_floor() -> void:
	await _enter(WANDERER)
	var solid: Array[StringName] = [&"hips", &"spine", &"head", &"forearm_front", &"held_item"]
	for id: StringName in [&"roll", &"slide", &"knockdown", &"kneel"]:
		_character.play_action_by_id(id)
		var deepest: float = -INF
		for frame: int in 90:
			await wait_physics_frames(1)
			deepest = maxf(deepest, _lowest(solid) - FLOOR_Y)
		_character.stop_action()
		await wait_physics_frames(15)
		assert_lt(deepest, DEEPEST, id)


func test_a_jumping_clip_lands_when_the_floor_is_reached() -> void:
	# The top of the hill ends at x 1000, 100 pixels above the floor.
	for start: Vector2 in [Vector2(400.0, FLOOR_Y), Vector2(1100.0, 540.0)]:
		await _enter(WANDERER, start)
		_character.play_action_by_id(&"leap")
		var clip: ActionClip = _character.get_action()
		var has_flown: bool = false
		for frame: int in 120:
			await wait_physics_frames(1)
			if not _player.is_on_floor():
				has_flown = true
			elif has_flown:
				break
		assert_true(has_flown, "it leaves the ground")
		assert_almost_eq(_character.get_action_time(), clip.lands_at, 0.08)
		_level.free()


func test_a_jumping_clip_falls_with_gravity() -> void:
	await _enter(WANDERER, Vector2(400.0, FLOOR_Y))
	_character.play_action_by_id(&"leap")
	while not _character.is_action_jumping():
		await wait_physics_frames(1)
	await wait_physics_frames(3)
	var before: float = _player.velocity.y
	var frame: int = Engine.get_physics_frames()
	await wait_physics_frames(4)
	var time: float = (Engine.get_physics_frames() - frame) / 60.0
	var gravity: float = (_player.velocity.y - before) / time
	assert_almost_eq(gravity, _player.movement.base_gravity(), 5.0)


func test_a_throw_lets_go_of_a_two_handed_weapon() -> void:
	await _enter(KING)
	assert_gt(_character.get_pose().held.far_hand, 0.9, "both hands hold the hammer")
	_character.play_action_by_id(&"throw")
	await wait_physics_frames(16)
	assert_lt(_character.get_pose().held.far_hand, 0.1)


func test_the_far_forearm_is_under_the_weapon_and_the_hand_on_it() -> void:
	await _enter(KING)
	var order: Dictionary[StringName, int] = {}
	for layer: PartLayers.Layer in _character._layers._layers:
		order[layer.bone_name] = layer.item.get_index()
	assert_lt(order[&"forearm_back"], order[&"held_item"])
	assert_gt(order[&"forearm_back/hand"], order[&"held_item"])
	assert_gt(order[&"upper_arm_back"], order[&"hips"], "the arm crosses the body as a whole")


func test_shoulders_stay_on_the_chest() -> void:
	await _enter(KING)
	_character.play_action_by_id(&"throw")
	var rig: RigDefinition = _character.definition.rig
	for frame: int in 40:
		await wait_physics_frames(1)
		for arm: StringName in [&"upper_arm_front", &"upper_arm_back"]:
			var side: float = signf(rig.find_bone(arm).rest_position.x)
			assert_lt(_character.get_pose().get_offset(arm).x * side, 5.0, arm)


func test_legs_go_along_a_slope() -> void:
	# At the left edge of the level the ground falls to the right.
	await _enter(WANDERER, Vector2(20.0, 525.0))
	for id: StringName in [&"slide", &"dash", &"roll"]:
		_player.position = Vector2(20.0, 525.0)
		await wait_physics_frames(20)
		_character.play_action_by_id(id)
		var highest: float = 0.0
		while _character.get_action() != null:
			await wait_physics_frames(1)
			var is_upright: bool = absf(_character.get_pose().spin) < 0.1
			if is_upright and _player.position.x < 230.0:
				# The nearer foot stays with the ground, however far down the hill it is.
				highest = maxf(highest, _nearest_foot_height())
		assert_lt(highest, 26.0, id)


## Returns how far the ankle of the foot nearest to the ground is above it, in the world.
func _nearest_foot_height() -> float:
	var nearest: float = INF
	for foot: StringName in [&"foot_front", &"foot_back"]:
		var ankle: Vector2 = _character.get_bone(foot).global_position
		var ground: float = _character._ground.profile.world_height_at(ankle)
		nearest = minf(nearest, ground - ankle.y)
	return nearest


func test_a_slide_leans_with_the_slope() -> void:
	await _enter(WANDERER, Vector2(20.0, 525.0))
	_character.play_action_by_id(&"slide")
	await wait_physics_frames(20)
	assert_gt(_character.get_pose().ground_tilt, 0.3, "downhill")
	_player.position = Vector2(500.0, FLOOR_Y)
	await wait_physics_frames(60)
	_character.play_action_by_id(&"slide")
	await wait_physics_frames(20)
	assert_almost_eq(_character.get_pose().ground_tilt, 0.0, 0.02, "on level ground")
