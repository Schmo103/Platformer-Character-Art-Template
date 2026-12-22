extends GutTest
## Kits that bring their own bones and motion, and the mixer that puts characters together.

const KitLibrary: GDScript = preload("res://addons/character_designer/editor/tools/kit_library.gd")
const CharacterMixer: GDScript = preload(
	"res://addons/character_designer/editor/tools/character_mixer.gd"
)
const ProportionTool: GDScript = preload(
	"res://addons/character_designer/editor/tools/proportion_tool.gd"
)
const HERO: String = "res://addons/character_designer/presets/hero/hero.tres"
const KITS: String = "res://addons/character_designer/presets/kits/"
const FRAME: float = 1.0 / 60.0

var _hero: CharacterDefinition


func before_each() -> void:
	_hero = load(HERO).duplicate_deep(Resource.DEEP_DUPLICATE_INTERNAL)


func test_a_tail_brings_its_bones_and_motion_and_takes_them_along() -> void:
	var bones: int = _hero.rig.bones.size()
	_put_on("tail/hero_wolf")
	assert_eq(_hero.rig.bones.size(), bones + 5)
	assert_eq(_hero.own_layers.size(), 2)
	_put_on("tail/hero_drake")
	assert_eq(_hero.rig.bones.size(), bones + 6, "one tail takes the place of the other")
	assert_eq(_hero.rig.validate().size(), 0)
	_put_on("tail/hero_none")
	assert_eq(_hero.rig.bones.size(), bones)
	assert_eq(_hero.own_layers.size(), 0)


func test_a_saved_kit_keeps_the_bones() -> void:
	_put_on("wings/hero_bat")
	var kit: PartKit = PartKit.from_character(_hero, &"wings", "Mine")
	assert_eq(kit.bones.size(), 6)
	assert_eq(kit.layers.size(), 2)
	assert_eq(kit.find_missing_bones(load(HERO).rig).size(), 0, "it brings every bone it needs")


func test_wings_open_in_the_air_and_fold_on_the_ground() -> void:
	_put_on("wings/hero_raven")
	var character: ProceduralCharacter2D = _show(_hero)
	_run(character, Vector2.ZERO, true, 90)
	var folded: float = _reach(character, &"wing_near_3")
	_run(character, Vector2(0.0, -200.0), false, 60)
	assert_gt(_reach(character, &"wing_near_3"), folded + 15.0)
	_run(character, Vector2.ZERO, true, 120)
	assert_almost_eq(_reach(character, &"wing_near_3"), folded, 3.0)


func test_floating_things_fall_behind_but_never_far() -> void:
	_put_on("companion/hero_wisps")
	var character: ProceduralCharacter2D = _show(_hero)
	_run(character, Vector2.ZERO, true, 60)
	var rest: float = character.get_bone(&"float_1").position.x
	for step: int in 90:
		character.position.x += 300.0 * FRAME
		_run(character, Vector2(300.0, 0.0), true, 1)
	var moved: float = character.get_bone(&"float_1").position.x - rest
	assert_lt(moved, -8.0)
	assert_gt(moved, -32.0)


func test_floating_things_do_not_turn_over_with_a_roll() -> void:
	_put_on("companion/hero_wisps")
	var character: ProceduralCharacter2D = _show(_hero)
	_run(character, Vector2.ZERO, true, 60)
	var wisp: Node2D = character.get_bone(&"float_1")
	var rest: Vector2 = wisp.global_position
	character.play_action_by_id(&"roll")
	var farthest: float = 0.0
	var most_turned: float = 0.0
	for step: int in 50:
		_run(character, Vector2.ZERO, true, 1)
		farthest = maxf(farthest, wisp.global_position.distance_to(rest))
		most_turned = maxf(most_turned, absf(wisp.global_rotation))
	assert_lt(farthest, 12.0)
	assert_lt(most_turned, 0.3)


func test_a_tail_lies_on_the_ground_when_its_owner_is_knocked_down() -> void:
	_put_on("tail/hero_drake")
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = _hero
	character.ground_probe_override = func(from: Vector2, to: Vector2, _mask: int) -> Dictionary:
		if from.y > 0.0 or to.y < 0.0:
			return {}
		return {"position": Vector2(from.x, 0.0), "normal": Vector2.UP}
	add_child_autofree(character)
	_run(character, Vector2.ZERO, true, 30)
	character.play_action_by_id(&"knockdown")
	var lowest: float = -INF
	for frame: int in 60:
		_run(character, Vector2.ZERO, true, 1)
		if frame > 45:
			for number: int in range(2, 7):
				var bone: Node2D = character.get_bone(StringName("tail_%d" % number))
				lowest = maxf(lowest, bone.global_position.y)
	assert_lt(lowest, 1.5)


func test_wider_shoulders_move_the_arms_but_not_the_waist() -> void:
	var arm: BoneDefinition = _hero.rig.find_bone(&"upper_arm_front")
	var thigh: BoneDefinition = _hero.rig.find_bone(&"thigh_front")
	var arm_x: float = arm.rest_position.x
	var thigh_x: float = thigh.rest_position.x
	var factors: Dictionary[StringName, float] = {ProportionTool.SHOULDERS: 1.2}
	ProportionTool.apply(_hero, ProportionTool.capture(_hero), factors)
	assert_almost_eq(arm.rest_position.x, arm_x * 1.2, 0.001)
	assert_eq(thigh.rest_position.x, thigh_x)


func test_bigger_hands_leave_the_forearm_alone() -> void:
	_put_on("arms/hero_beast")
	var hand: ShapePart = _find_part("Hand front")
	var forearm: ShapePart = _find_part("Forearm fur front")
	var hand_points: PackedVector2Array = hand.points
	var forearm_points: PackedVector2Array = forearm.points
	var factors: Dictionary[StringName, float] = {ProportionTool.HANDS: 1.5}
	ProportionTool.apply(_hero, ProportionTool.capture(_hero), factors)
	assert_almost_eq(_width(hand.points), _width(hand_points) * 1.5, 0.01)
	assert_almost_eq(_width(forearm.points), _width(forearm_points), 0.01)


func test_every_mixed_character_is_whole() -> void:
	var kits: Dictionary[StringName, Array] = KitLibrary.find_kits(&"hero")
	var none: Array[StringName] = []
	for number: int in 40:
		CharacterMixer.mix(_hero, kits, none, true, true, _dice(number))
		assert_eq(_hero.rig.validate().size(), 0)
		var worn: Array[StringName] = []
		for part: BodyPart in _hero.parts:
			assert_not_null(_hero.rig.find_bone(part.bone_name), String(part.bone_name))
			for slot: StringName in (part as FilledPart).get_slots():
				assert_true(_hero.palette.colors.has(slot), String(slot))
			worn.append(part.group)
		for group: StringName in [&"head", &"torso", &"arms", &"legs"]:
			assert_true(worn.has(group), "%d has a %s" % [number, group])
		var leg: Vector2 = _hero.rig.find_bone(&"thigh_front").tip
		assert_between(leg.y, 24.5 * 0.85, 24.5 * 1.15, "mixing again does not add up")


func test_kits_that_clash_are_not_mixed() -> void:
	var kits: Dictionary[StringName, Array] = KitLibrary.find_kits(&"hero")
	for number: int in 60:
		var clashing: Array[StringName] = []
		var worn: Array[StringName] = []
		for kit: PartKit in CharacterMixer.pick_kits(kits, [] as Array[StringName], _dice(number)):
			if not kit.parts.is_empty():
				worn.append(kit.group)
				clashing.append_array(kit.clashes)
		for group: StringName in clashing:
			assert_false(worn.has(group), String(group))


func test_locked_groups_and_the_body_stay() -> void:
	_put_on("head/hero_wolf")
	var head: Array[BodyPart] = _parts_of(&"head")
	var arm: Vector2 = _hero.rig.find_bone(&"upper_arm_front").rest_position
	var locked: Array[StringName] = [&"head"]
	var kits: Dictionary[StringName, Array] = KitLibrary.find_kits(&"hero")
	CharacterMixer.mix(_hero, kits, locked, true, true, _dice(3))
	assert_eq(_parts_of(&"head"), head)
	assert_eq(_hero.rig.find_bone(&"upper_arm_front").rest_position, arm)


func _put_on(kit: String) -> void:
	(load(KITS + kit + ".tres") as PartKit).put_on(_hero)


func _dice(number: int) -> RandomNumberGenerator:
	var dice: RandomNumberGenerator = RandomNumberGenerator.new()
	dice.seed = number
	return dice


func _show(definition: CharacterDefinition) -> ProceduralCharacter2D:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = definition
	add_child_autofree(character)
	return character


func _run(character: ProceduralCharacter2D, velocity: Vector2, on_floor: bool, frames: int) -> void:
	for frame: int in frames:
		character.motion.set_state(velocity, on_floor, Vector2.UP)
		character.animate(FRAME)


## Returns how far [param bone] is from the middle of the character.
func _reach(character: ProceduralCharacter2D, bone: StringName) -> float:
	return absf(character.get_bone(bone).global_position.x - character.global_position.x)


func _parts_of(group: StringName) -> Array[BodyPart]:
	return _hero.parts.filter(func(part: BodyPart) -> bool: return part.group == group)


func _find_part(part_name: String) -> ShapePart:
	for part: BodyPart in _hero.parts:
		if part.resource_name == part_name:
			return part as ShapePart
	return null


func _width(points: PackedVector2Array) -> float:
	var bounds: Rect2 = Rect2(points[0], Vector2.ZERO)
	for point: Vector2 in points:
		bounds = bounds.expand(point)
	return bounds.size.x
