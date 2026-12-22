extends GutTest
## Shields on the far arm, kits that bring their own bones, and the weight on a flail's chain.

const STEP: float = 1.0 / 60.0
const KNIGHT: String = "res://characters/oathkeeper.tres"
const FLAIL: String = "res://characters/bell_warden.tres"
const KITS: String = "res://addons/character_designer/presets/kits/"


func _create(path: String) -> ProceduralCharacter2D:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = (load(path) as CharacterDefinition).duplicate()
	add_child_autofree(character)
	_advance(character, 40)
	return character


func _advance(character: ProceduralCharacter2D, frames: int, speed: float = 0.0) -> void:
	for frame: int in frames:
		var velocity: Vector2 = Vector2(speed, 0.0)
		if character.is_action_moving_body():
			velocity = character.plan_action_velocity(STEP)
		character.position += velocity * STEP
		character.motion.set_state(velocity, true, Vector2.UP)
		character.animate(STEP)


func test_shield_guard_replaces_the_guard_of_the_weapon() -> void:
	var definition: CharacterDefinition = load(KNIGHT).duplicate()
	var guards: Array = definition.get_actions().filter(
		func(clip: ActionClip) -> bool: return clip.kind == ActionClip.Kind.DEFENSE
	)
	assert_eq(guards.map(func(clip: ActionClip) -> StringName: return clip.id), [&"shield_guard"])
	definition.shield = null
	assert_not_null(definition.find_action(&"sword_guard"))
	assert_null(definition.find_action(&"shield_bash"))


func test_shield_stays_in_front_and_upright() -> void:
	var character: ProceduralCharacter2D = _create(KNIGHT)
	for speed: float in [0.0, 60.0, 215.0]:
		_advance(character, 60, speed)
		var shield: Node2D = character.get_bone(&"shield")
		assert_gt(shield.global_position.x - character.position.x, 5.0, "in front at %s" % speed)
		assert_lt(absf(rad_to_deg(shield.global_rotation)), 25.0, "upright at %s" % speed)


func test_shield_bash_reaches_forward() -> void:
	var character: ProceduralCharacter2D = _create(KNIGHT)
	var before: float = character.get_bone(&"shield").global_position.x
	character.play_action_by_id(&"shield_bash")
	_advance(character, 17)
	assert_gt(character.get_bone(&"shield").global_position.x, before + 15.0)


func test_shield_goes_on_the_back_when_both_hands_are_needed() -> void:
	var character: ProceduralCharacter2D = _create(KNIGHT)
	character.play_action_by_id(&"ladder_up")
	_advance(character, 40)
	var shield: Vector2 = character.get_bone(&"shield").global_position
	assert_lt(shield.x, character.get_bone(&"spine").global_position.x)


func test_kit_brings_its_bones_once() -> void:
	var definition: CharacterDefinition = (
		(load("res://characters/huntress.tres") as CharacterDefinition)
		. duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	)
	var count: int = definition.rig.bones.size()
	for time: int in 2:
		for path: String in ["weapon/hero_flail", "shield/hero_round_shield"]:
			for change: Array in (load(KITS + path + ".tres") as PartKit).list_changes(definition):
				change[0].set(change[1], change[2])
		assert_eq(definition.rig.bones.size(), count + 6)
	assert_eq(definition.rig.validate().size(), 0)
	assert_not_null(definition.shield)
	assert_eq(definition.weapon.display_name, "Flail")
	var saved: PartKit = PartKit.from_character(definition, PartKit.SHIELD_GROUP, "Mine")
	assert_eq(saved.bones.size(), 1)
	assert_eq(saved.shield, definition.shield)


func test_chain_hangs_from_the_haft_and_keeps_its_length() -> void:
	var character: ProceduralCharacter2D = _create(FLAIL)
	_advance(character, 200)
	var top: Vector2 = character.get_bone(&"weapon_chain_1").global_position
	var ball: Vector2 = character.get_bone(&"weapon_weight").global_position
	assert_almost_eq(ball.x, top.x, 3.0, "hangs straight down")
	assert_gt(ball.y, top.y)
	character.play_action_by_id(&"flail_whirl")
	for frame: int in 80:
		_advance(character, 1)
		var above: Node2D = character.get_bone(&"weapon_chain_1")
		for index: int in [2, 3, 4]:
			var link: Node2D = character.get_bone(StringName("weapon_chain_%d" % index))
			var gap: float = above.global_position.distance_to(link.global_position)
			assert_between(gap, 4.0, 5.6, "link %d in frame %d" % [index, frame])
			above = link


func test_weight_keeps_its_speed_when_the_hand_stops() -> void:
	var chain: WeightedChain = WeightedChain.new()
	chain.reset(Vector2.ZERO, [5.0, 5.0, 5.0])
	var nowhere: Callable = func(_spot: Vector2) -> float: return INF
	for frame: int in 20:
		chain.step(STEP, Vector2(frame * 4.0, 0.0), Vector2(0.0, 900.0), 0.02, 0.0, nowhere)
	var root: Vector2 = Vector2(76.0, 0.0)
	var furthest: float = -INF
	for frame: int in 15:
		chain.step(STEP, root, Vector2(0.0, 900.0), 0.02, 0.0, nowhere)
		furthest = maxf(furthest, chain.points[-1].x)
	assert_gt(furthest, root.x + 5.0, "swings on past the hand")
	assert_almost_eq(chain.points[-1].distance_to(root), 15.0, 1.5)


func test_weapon_does_not_unwind_after_a_spin() -> void:
	var character: ProceduralCharacter2D = _create("res://characters/storm_dancer.tres")
	character.play_action_by_id(&"twin_cross")
	_advance(character, 49)
	var last: float = character.get_bone(&"held_item").global_rotation
	while character.get_action() != null:
		_advance(character, 1)
		var now: float = character.get_bone(&"held_item").global_rotation
		assert_lt(absf(rad_to_deg(angle_difference(last, now))), 20.0)
		last = now
