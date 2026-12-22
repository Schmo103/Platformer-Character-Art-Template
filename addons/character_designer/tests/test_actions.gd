extends GutTest
## Plays action clips on the real characters and checks that hands, feet and body behave.

const STEP: float = 1.0 / 60.0
const KNIGHT: String = "res://characters/grave_knight.tres"
const HUNTRESS: String = "res://characters/huntress.tres"
const WANDERER: String = "res://characters/wanderer.tres"
## Longest a clip may take once its loop is let go, in seconds.
const LONGEST: float = 8.0


func _create(path: String) -> ProceduralCharacter2D:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = (load(path) as CharacterDefinition).duplicate()
	add_child_autofree(character)
	_advance(character, 30)
	return character


## Moves [param character] on by [param frames], going where its clip takes it.
func _advance(character: ProceduralCharacter2D, frames: int, speed: float = 0.0) -> void:
	for frame: int in frames:
		var velocity: Vector2 = Vector2(speed, 0.0)
		var flying: bool = false
		if character.is_action_moving_body():
			velocity = character.plan_action_velocity(STEP)
			flying = character.is_action_airborne()
		character.position += velocity * STEP
		character.motion.set_state(velocity, not flying, Vector2.UP)
		character.animate(STEP)


func _all_characters() -> Array[String]:
	var paths: Array[String] = []
	for file: String in DirAccess.get_files_at("res://characters"):
		if file.get_extension() == "tres":
			paths.append("res://characters/" + file)
	return paths


func test_every_character_has_attacks_and_a_guard_for_its_weapon() -> void:
	for path: String in _all_characters():
		var definition: CharacterDefinition = load(path)
		assert_not_null(definition.weapon, path)
		var kinds: Array = definition.weapon.actions.map(
			func(clip: ActionClip) -> ActionClip.Kind: return clip.kind
		)
		assert_gt(kinds.count(ActionClip.Kind.ATTACK), 1, "attacks of " + path)
		assert_true(kinds.has(ActionClip.Kind.DEFENSE), "guard of " + path)


func test_clip_ids_are_unique_and_filled_in() -> void:
	for path: String in _all_characters():
		var seen: Array[StringName] = []
		for clip: ActionClip in (load(path) as CharacterDefinition).get_actions():
			assert_false(clip.id.is_empty() or clip.display_name.is_empty(), clip.resource_path)
			assert_false(seen.has(clip.id), "%s twice in %s" % [clip.id, path])
			seen.append(clip.id)


func test_every_clip_ends_with_the_body_upright() -> void:
	var character: ProceduralCharacter2D = _create(KNIGHT)
	for clip: ActionClip in character.definition.get_actions():
		character.play_action(clip)
		var frames: int = 0
		while character.get_action() != null and frames < LONGEST / STEP:
			if frames == 60:
				character.release_action()
			_advance(character, 1)
			frames += 1
		assert_null(character.get_action(), "%s ends" % clip.id)
		_advance(character, 10)
		var head: Vector2 = character.get_bone(&"head").global_position - character.position
		assert_lt(head.y, -60.0, "%s ends standing" % clip.id)


func test_a_clip_that_is_turned_off_cannot_be_played() -> void:
	var character: ProceduralCharacter2D = _create(WANDERER)
	assert_true(character.play_action_by_id(&"roll"))
	character.stop_action()
	character.definition.disabled_actions = [&"roll"]
	assert_false(character.play_action_by_id(&"roll"))
	assert_true(
		character.definition.get_actions(false).any(
			func(clip: ActionClip) -> bool: return clip.id == &"roll"
		),
		"it is still listed for the designer"
	)


func test_a_guard_is_held_until_released() -> void:
	var character: ProceduralCharacter2D = _create(WANDERER)
	character.play_action_by_id(&"sword_guard")
	_advance(character, 200)
	assert_not_null(character.get_action())
	character.release_action()
	_advance(character, 70)
	assert_null(character.get_action())


func test_both_hands_stay_on_a_two_handed_weapon() -> void:
	for path: String in [KNIGHT, HUNTRESS]:
		var character: ProceduralCharacter2D = _create(path)
		character.play_action(character.definition.weapon.actions[0])
		var furthest: float = 0.0
		for frame: int in 60:
			_advance(character, 1)
			var item: Node2D = character.get_bone(&"held_item")
			var forearm: Node2D = character.get_bone(&"forearm_back")
			var tip: Vector2 = character.definition.rig.find_bone(&"forearm_back").tip
			var hand: Vector2 = item.to_local(forearm.to_global(tip * ArmSolver.PALM))
			furthest = maxf(furthest, absf(hand.x))
		assert_lt(furthest, 4.0, "the far hand stays on the weapon of " + path)


func test_a_planted_foot_does_not_slide_during_a_lunge() -> void:
	var character: ProceduralCharacter2D = _create(WANDERER)
	var foot: Node2D = character.get_bone(&"foot_front")
	var tip: Vector2 = character.definition.rig.find_bone(&"foot_front").tip
	var start: float = foot.to_global(tip).x
	character.play_action_by_id(&"sword_thrust")
	var slip: float = 0.0
	for frame: int in 40:
		_advance(character, 1)
		slip = maxf(slip, absf(foot.to_global(tip).x - start))
	assert_lt(slip, 4.0, "the toes of the rear foot stay where they are")


func test_a_roll_moves_forward_on_the_ground_and_keeps_facing() -> void:
	var character: ProceduralCharacter2D = _create(WANDERER)
	character.play_action_by_id(&"roll")
	var lowest: float = -INF
	while character.get_action() != null:
		_advance(character, 1)
		for bone: StringName in [&"head", &"spine", &"hips"]:
			lowest = maxf(lowest, character.get_bone(bone).global_position.y)
	assert_gt(character.position.x, 60.0)
	assert_lt(lowest, 0.0, "the body stays above the ground")

	character.play_action_by_id(&"backstep")
	_advance(character, 40)
	assert_eq(character.get_facing(), 1, "stepping back is not turning around")


func test_legs_keep_running_during_an_attack() -> void:
	var character: ProceduralCharacter2D = _create(WANDERER)
	_advance(character, 60, 215.0)
	character.play_action_by_id(&"sword_cut")
	var highest: float = 0.0
	for frame: int in 36:
		_advance(character, 1, 215.0)
		highest = minf(highest, character.get_bone(&"foot_back").global_position.y)
	assert_lt(highest, -14.0, "the far foot still swings through")


func test_a_curve_passes_through_its_keys_without_overshooting() -> void:
	var clip: ActionClip = ActionClip.new()
	for spot: Vector2 in [Vector2(0.0, 0.0), Vector2(0.2, 10.0), Vector2(0.3, 80.0)]:
		var key: ActionKey = ActionKey.new()
		key.time = spot.x
		key.torso = spot.y
		clip.keys.append(key)
	var curve: ActionCurve = ActionCurve.new(clip)
	assert_almost_eq(curve.sample_channel(ActionFrame.TORSO, 0.2), 10.0, 0.01)
	var previous: float = 0.0
	for step: int in 31:
		var value: float = curve.sample_channel(ActionFrame.TORSO, step * 0.01)
		assert_between(value, previous - 0.001, 80.001)
		previous = value


func test_a_raised_arm_comes_out_from_under_a_mantle() -> void:
	var character: ProceduralCharacter2D = _create(WANDERER)
	assert_false(_sleeve_is_over_mantle(character), "covered while the arm hangs down")
	character.play_action_by_id(&"sword_cut")
	_advance(character, 14)
	assert_true(_sleeve_is_over_mantle(character), "in front while the arm is up")
	_advance(character, 60)
	assert_false(_sleeve_is_over_mantle(character), "covered again")


func _sleeve_is_over_mantle(character: ProceduralCharacter2D) -> bool:
	var parts: Array[BodyPart] = character.definition.parts
	var order: Dictionary[String, int] = {}
	for layer: PartLayers.Layer in character._layers._layers:
		for part: BodyPart in parts:
			if part.resource_name in ["Mantle", "Sleeve front"]:
				if layer.z_index == part.z_index and layer.bone_name == part.bone_name:
					order[part.resource_name] = layer.item.get_index()
	return order["Sleeve front"] > order["Mantle"]


func test_switching_to_a_character_without_a_weapon_is_safe() -> void:
	var character: ProceduralCharacter2D = _create(KNIGHT)
	character.definition = load("res://addons/character_designer/presets/critter/critter.tres")
	# The game can move on a frame before the deferred rebuild has run.
	character.animate(STEP)
	assert_null(character.get_bone(&"held_item"))
	character.definition = load(HUNTRESS)
	character.animate(STEP)
	assert_not_null(character.get_bone(&"held_item"))
