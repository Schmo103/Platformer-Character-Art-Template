extends GutTest
## Swings at targets with a controller that is not the addon's own, as another game would.

const SWORDSMAN: String = "res://characters/oathkeeper.tres"
const UNARMED: String = "res://addons/character_designer/presets/humanoid/humanoid.tres"

var _body: CharacterBody2D
var _character: ProceduralCharacter2D
var _hitbox: WeaponHitbox2D
var _hits: Array[Node2D] = []


func before_each() -> void:
	_hits.clear()
	_make_solid(StaticBody2D.new(), Vector2(0.0, 50.0), Vector2(4000.0, 100.0))
	_body = CharacterBody2D.new()
	_character = ProceduralCharacter2D.new()
	_body.add_child(_character)
	_hitbox = WeaponHitbox2D.new()
	_body.add_child(_hitbox)
	_hitbox.hit.connect(
		func(target: Node2D, _clip: ActionClip, _point: Vector2) -> void: _hits.append(target)
	)
	_make_solid(_body, Vector2(0.0, 0.0), Vector2(40.0, 90.0), Vector2(0.0, -45.0))


func _make_solid(
	object: CollisionObject2D, place: Vector2, size: Vector2, middle: Vector2 = Vector2.ZERO
) -> void:
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.shape = RectangleShape2D.new()
	(shape.shape as RectangleShape2D).size = size
	shape.position = middle
	object.add_child(shape)
	object.position = place
	add_child_autofree(object)


func _make_target(place: Vector2, object: CollisionObject2D = Area2D.new()) -> Node2D:
	_make_solid(object, place, Vector2(30.0, 80.0))
	return object


## Plays the clip called [param id] of [param path] to its end.
func _strike(path: String, id: StringName) -> void:
	_character.definition = load(path)
	await wait_physics_frames(10)
	assert_true(_character.play_action_by_id(id), "%s has %s" % [path, id])
	while _character.get_action() != null:
		await wait_physics_frames(1)


func test_a_cut_hits_each_target_in_front_once() -> void:
	var area: Node2D = _make_target(Vector2(60.0, -45.0))
	var enemy: Node2D = _make_target(Vector2(65.0, -45.0), CharacterBody2D.new())
	_make_target(Vector2(-90.0, -45.0))
	_make_target(Vector2(300.0, -45.0))
	await _strike(SWORDSMAN, &"sword_cut")
	assert_eq(_hits.size(), 2)
	assert_has(_hits, area)
	assert_has(_hits, enemy)
	await _strike(SWORDSMAN, &"sword_cut")
	assert_eq(_hits.size(), 4, "The next blow hits again.")


func test_own_hurtbox_and_scenery_are_left_alone() -> void:
	var hurtbox: Area2D = Area2D.new()
	var shape: CollisionShape2D = CollisionShape2D.new()
	shape.shape = CircleShape2D.new()
	(shape.shape as CircleShape2D).radius = 200.0
	hurtbox.add_child(shape)
	_body.add_child(hurtbox)
	var wall: Node2D = _make_target(Vector2(60.0, -45.0), StaticBody2D.new())
	await _strike(SWORDSMAN, &"sword_cut")
	assert_eq(_hits.size(), 0)
	_hitbox.hits_scenery = true
	await _strike(SWORDSMAN, &"sword_cut")
	assert_has(_hits, wall)


func test_fists_feet_and_shields_hit() -> void:
	var target: Node2D = _make_target(Vector2(40.0, -50.0))
	for id: StringName in [&"jab", &"cross", &"uppercut", &"kick"]:
		_hits.clear()
		await _strike(UNARMED, id)
		assert_eq(_hits, [target] as Array[Node2D], id)
	_hits.clear()
	await _strike(SWORDSMAN, &"shield_bash")
	assert_eq(_hits, [target] as Array[Node2D], "shield_bash")


func test_every_attack_can_hit() -> void:
	for file: String in DirAccess.get_files_at("res://characters"):
		if file.get_extension() != "tres":
			continue
		var definition: CharacterDefinition = load("res://characters/" + file)
		for clip: ActionClip in definition.get_weapon_actions() + definition.get_shield_actions():
			if clip.kind == ActionClip.Kind.ATTACK:
				assert_true(clip.strikes(), "%s: %s" % [file, clip.id])


func test_combat_controls_work_with_any_body() -> void:
	_character.definition = load(SWORDSMAN)
	var controls: CombatControls = CombatControls.new()
	_body.add_child(controls)
	await wait_physics_frames(10)
	var target: Node2D = _make_target(Vector2(60.0, -45.0))
	Input.action_press(&"attack")
	var event: InputEventAction = InputEventAction.new()
	event.action = &"attack"
	event.pressed = true
	Input.parse_input_event(event)
	await wait_physics_frames(40)
	event = InputEventAction.new()
	event.action = &"attack"
	Input.parse_input_event(event)
	Input.action_release(&"attack")
	assert_has(_hits, target)
