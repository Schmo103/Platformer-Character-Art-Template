extends GutTest
## Plays the hero through runs, turns and jumps and checks that nothing jumps or comes loose.

const STEP: float = 1.0 / 60.0
const GRAVITY: float = 1500.0
const CHARACTER: String = "res://characters/sellsword.tres"

var _character: ProceduralCharacter2D
var _velocity: Vector2 = Vector2.ZERO
var _in_air: bool = false


func before_each() -> void:
	_velocity = Vector2.ZERO
	_in_air = false
	_character = ProceduralCharacter2D.new()
	_character.auto_animate = false
	_character.definition = load(CHARACTER)
	add_child_autofree(_character)


## Moves one frame of a run right, a turn, a run left and a stop, with three jumps.
func _advance(frame: int) -> void:
	var wanted: float = 0.0
	if frame >= 20 and frame < 220:
		wanted = 215.0 if frame < 120 else -215.0
	_velocity.x = move_toward(_velocity.x, wanted, 2400.0 * STEP)
	if frame in [70, 160, 260]:
		_velocity.y = -500.0
		_in_air = true
	if _in_air:
		_velocity.y += GRAVITY * STEP
		if _character.position.y + _velocity.y * STEP >= 0.0:
			_in_air = false
			_character.position.y = 0.0
	if not _in_air:
		_velocity.y = 0.0
	_character.position += _velocity * STEP
	_character.motion.set_state(_velocity, not _in_air, Vector2.UP)
	_character.animate(STEP)


## Returns the bone's angle in rig space: its own turn plus that of every bone above it.
## This is the pose itself, without the perspective of a turn.
func _angle_on_body(bone: StringName) -> float:
	var bones: Array[BoneDefinition] = _character.definition.rig.bones_parent_first()
	return RigKinematics.global_transforms(bones, _character.get_pose())[bone].get_rotation()


func test_arms_and_weapon_never_jump_between_frames() -> void:
	var bones: Array[StringName] = [
		&"spine", &"upper_arm_front", &"upper_arm_back", &"forearm_front", &"held_item"
	]
	var previous: Dictionary[StringName, float] = {}
	var worst: float = 0.0
	for frame: int in 320:
		var facing: int = _character.get_facing()
		_advance(frame)
		# The lean is mirrored on the frame the character flips, so it stays the same in the world.
		var flipped: bool = _character.get_facing() != facing
		for bone: StringName in bones:
			var angle: float = _angle_on_body(bone)
			if frame > 0 and not flipped:
				worst = maxf(worst, absf(angle_difference(previous[bone], angle)))
			previous[bone] = angle
	assert_lt(rad_to_deg(worst), 22.0, "largest turn of one bone in one frame, in degrees")


func test_hands_stay_below_the_head_in_a_jump() -> void:
	var highest: float = INF
	for frame: int in 320:
		_advance(frame)
		var neck: Vector2 = _character.get_bone(&"head").global_position
		for arm: StringName in [&"forearm_front", &"forearm_back"]:
			var hand: Vector2 = _character.get_bone(arm).global_transform * Vector2(0.0, 13.0)
			highest = minf(highest, hand.y - neck.y)
	assert_gt(highest, 0.0, "no hand rises above the neck")


func test_a_weapon_points_up_in_a_steady_run() -> void:
	var lowest: float = INF
	for frame: int in 70:
		_advance(frame)
		if frame > 50:
			# The item's bone points down at 0 and straight ahead at -90 degrees.
			lowest = minf(lowest, -rad_to_deg(_angle_on_body(&"held_item")))
	assert_gt(lowest, 115.0, "degrees from straight down; 90 would point straight out")


func test_the_head_stays_nearly_level_in_a_jump() -> void:
	var farthest_back: float = 0.0
	for frame: int in 110:
		_advance(frame)
		farthest_back = minf(farthest_back, _angle_on_body(&"head"))
	assert_gt(rad_to_deg(farthest_back), -8.0, "degrees the head tilts back")


func test_a_character_turns_around_at_once() -> void:
	var before: Dictionary[StringName, Vector2] = {}
	var farthest: float = 0.0
	var narrowest: float = 1.0
	var flips: int = 0
	for frame: int in 145:
		var facing: int = _character.get_facing()
		_advance(frame)
		var flipped: bool = _character.get_facing() != facing
		flips += int(flipped)
		narrowest = minf(narrowest, _character.get_bone(&"spine").global_scale.abs().x)
		for bone: StringName in [&"head", &"forearm_front", &"forearm_back", &"held_item"]:
			var place: Vector2 = _character.get_bone(bone).global_position - _character.position
			place.x *= _character.get_facing()
			if flipped:
				farthest = maxf(farthest, place.distance_to(before[bone]))
			before[bone] = place
	assert_eq(flips, 1)
	assert_gt(narrowest, 0.95, "the body keeps its width")
	assert_lt(farthest, 6.0, "the pose carries on, only mirrored")


func test_a_slow_turn_swings_the_shoulders_across_the_body() -> void:
	_character.definition = _character.definition.duplicate()
	_character.definition.motion_set = _character.definition.motion_set.duplicate()
	_character.definition.motion_set.turn_time = 0.2
	var flips: int = 0
	var facing: int = 1
	var last: float = 0.0
	var widest_step: float = 0.0
	var narrowest: float = 1.0
	for frame: int in 145:
		_advance(frame)
		if _character.get_facing() != facing:
			facing = _character.get_facing()
			flips += 1
		var shoulder: Vector2 = _character.get_bone(&"upper_arm_front").global_position
		var across: float = shoulder.x - _character.get_bone(&"spine").global_position.x
		if frame > 115:
			widest_step = maxf(widest_step, absf(across - last))
			narrowest = minf(narrowest, _character.get_bone(&"spine").global_scale.abs().x)
		last = across
	assert_eq(flips, 1)
	assert_gt(last, 3.0, "the shoulder ends on the other side of the body")
	assert_lt(widest_step, 7.0, "it swings across instead of jumping")
	assert_gt(narrowest, 0.7, "the body is never squashed flat")


func test_a_planted_foot_moves_with_the_ground() -> void:
	# A foot on the ground must stay on its spot in the world, at a walk and at a run.
	for speed: float in [100.0, 220.0]:
		var spots: Array[float] = []
		var worst: float = 0.0
		for frame: int in 150:
			_velocity.x = speed
			_character.position += _velocity * STEP
			_character.motion.set_state(_velocity, true, Vector2.UP)
			_character.animate(STEP)
			var foot: Node2D = _character.get_bone(&"foot_front")
			var toes: Vector2 = foot.global_transform * Vector2(10.0, 0.0)
			var heel: Vector2 = foot.global_position
			var flat: bool = heel.y > -2.6 and absf(toes.y - heel.y) < 0.05
			if frame < 60 or not flat:
				spots.clear()
				continue
			spots.append(heel.x)
			worst = maxf(worst, absf(heel.x - spots[0]))
		assert_lt(worst, 0.8, "pixels a flat foot slides at speed %d" % int(speed))


func test_a_run_has_push_off_flight_and_folded_knees() -> void:
	var folded: float = 0.0
	var behind: float = 0.0
	var airborne: int = 0
	for frame: int in 160:
		_velocity.x = 220.0
		_character.position += _velocity * STEP
		_character.motion.set_state(_velocity, true, Vector2.UP)
		_character.animate(STEP)
		if frame < 60:
			continue
		folded = maxf(folded, _angle_on_body(&"shin_front") - _angle_on_body(&"thigh_front"))
		behind = maxf(behind, _angle_on_body(&"thigh_front"))
		var lowest: float = -INF
		for foot: StringName in [&"foot_front", &"foot_back"]:
			var bone: Node2D = _character.get_bone(foot)
			lowest = maxf(lowest, bone.global_position.y)
			lowest = maxf(lowest, (bone.global_transform * Vector2(10.0, 0.0)).y)
		if lowest < -4.0:
			airborne += 1
	assert_gt(rad_to_deg(folded), 85.0, "knee bend as the leg swings through, in degrees")
	assert_gt(rad_to_deg(behind), 15.0, "how far the thigh pushes back, in degrees")
	assert_gt(airborne, 8, "frames with both feet off the ground")


func test_springy_hair_stays_within_its_swing() -> void:
	var layer: SpringBonesLayer = SpringBonesLayer.new()
	var longest: float = 0.0
	for lag: float in [1.0, 10.0, 1000.0]:
		longest = maxf(longest, layer._within_swing(Vector2(lag, 0.0), 8.0).length())
	assert_lte(longest, 8.0 * sin(layer.max_swing) + 0.001)
