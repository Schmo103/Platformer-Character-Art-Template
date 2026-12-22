extends GutTest
## Another player's character, on this computer, moves like the one it stands for when it is
## told only what its body does and which clips it starts. Also covers characters out of sight.

const STEP: float = 1.0 / 60.0
const HERO: CharacterDefinition = preload("res://characters/wanderer.tres")
## Frames between two messages, for 20 messages a second.
const MESSAGE_EVERY: int = 3
const FLOOR: float = 0.0


## What one player tells the others.
class Message:
	extends RefCounted
	var position: Vector2
	var velocity: Vector2
	var on_floor: bool = true
	var aim: float = 0.0


func _create() -> ProceduralCharacter2D:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = HERO
	character.ground_probe_override = _look_down
	add_child_autofree(character)
	return character


func _look_down(from: Vector2, to: Vector2, _mask: int) -> Dictionary:
	if from.y > FLOOR or to.y < FLOOR:
		return {}
	return {"position": Vector2(from.x, FLOOR), "normal": Vector2.UP}


## Returns what the player does in a frame: stand, run, jump, stop, turn and hit.
func _play(frame: int, last: Message) -> Message:
	var now: Message = Message.new()
	now.velocity = last.velocity
	if frame < 30:
		now.velocity = Vector2.ZERO
	elif frame < 160:
		now.velocity.x = 215.0
	elif frame < 220:
		now.velocity.x = 0.0
	else:
		now.velocity.x = -80.0
		now.aim = 1.0
	if frame == 80:
		now.velocity.y = -420.0
	elif not last.on_floor:
		now.velocity.y += 1200.0 * STEP
	now.position = last.position + now.velocity * STEP
	now.on_floor = now.position.y >= FLOOR
	if now.on_floor:
		now.position.y = FLOOR
		now.velocity.y = 0.0
	return now


func _show(character: ProceduralCharacter2D, message: Message) -> void:
	character.position = message.position
	character.aim = message.aim
	character.motion.set_state(message.velocity, message.on_floor, Vector2.UP)
	character.animate(STEP)


## Returns how far the bones of two characters are apart, each seen from its own feet.
func _apart(one: ProceduralCharacter2D, other: ProceduralCharacter2D) -> float:
	var furthest: float = 0.0
	for bone: StringName in one.get_bone_names():
		var here: Vector2 = one.get_bone(bone).global_position - one.global_position
		var there: Vector2 = other.get_bone(bone).global_position - other.global_position
		furthest = maxf(furthest, here.distance_to(there))
	return furthest


func _clothes(character: ProceduralCharacter2D) -> Array[Node]:
	return character.find_children("*", "", true, false).filter(
		func(node: Node) -> bool: return node is ClothPartRenderer
	)


func test_same_messages_make_the_same_moves() -> void:
	var player: ProceduralCharacter2D = _create()
	var remote: ProceduralCharacter2D = _create()
	var now: Message = Message.new()
	var worst: float = 0.0
	for frame: int in 300:
		now = _play(frame, now)
		if frame == 190:
			player.play_action_by_id(&"sword_cut", 1.0)
			remote.play_action_by_id(&"sword_cut", 1.0)
		_show(player, now)
		_show(remote, now)
		worst = maxf(worst, _apart(player, remote))
	assert_lt(worst, 0.01)


func test_a_few_messages_a_second_are_enough() -> void:
	var player: ProceduralCharacter2D = _create()
	var remote: ProceduralCharacter2D = _create()
	var now: Message = Message.new()
	var heard: Message = now
	var sum: float = 0.0
	for frame: int in 300:
		now = _play(frame, now)
		if frame == 190:
			player.play_action_by_id(&"sword_cut", 1.0)
		if frame % MESSAGE_EVERY == 0:
			heard = now
		if frame == 192:
			remote.play_action_by_id(&"sword_cut", 1.0)
		_show(player, now)
		_show(remote, heard)
		sum += _apart(player, remote)
	# Characters are 95 pixels tall. A step or a blow that starts a moment later is all there is.
	assert_lt(sum / 300.0, 5.0, "average of the furthest bone in pixels")
	assert_eq(remote.get_facing(), player.get_facing())
	now.velocity = Vector2.ZERO
	for frame: int in 90:
		_show(player, now)
		_show(remote, now)
	assert_lt(_apart(player, remote), 1.0, "together again once they stand")


func test_a_hidden_character_only_moves_its_bones() -> void:
	var player: ProceduralCharacter2D = _create()
	var hidden: ProceduralCharacter2D = _create()
	hidden.hide()
	assert_true(hidden.is_unseen())
	var cloth: ClothPartRenderer = _clothes(hidden)[-1]
	var before: PackedVector2Array = cloth.get_points().duplicate()
	var now: Message = Message.new()
	for frame: int in 120:
		now = _play(frame, now)
		_show(player, now)
		_show(hidden, now)
	assert_lt(_apart(player, hidden), 0.01, "bones still move")
	assert_eq(cloth.get_points(), before, "cloth rests")
	hidden.show()
	assert_false(hidden.is_unseen())
	_show(hidden, now)
	assert_ne(cloth.get_points(), before, "cloth moves again")


func test_cloth_is_not_dragged_to_where_a_character_comes_back() -> void:
	var character: ProceduralCharacter2D = _create()
	var now: Message = Message.new()
	_show(character, now)
	character.hide()
	now.position.x = 250.0
	now.velocity.x = -100.0
	for frame: int in 60:
		_show(character, now)
	character.show()
	_show(character, now)
	var least: float = INF
	var most: float = -INF
	for cloth: ClothPartRenderer in _clothes(character):
		for point: Vector2 in cloth.get_points():
			least = minf(least, point.x)
			most = maxf(most, point.x)
	assert_gt(least, -60.0)
	assert_lt(most, 60.0)
