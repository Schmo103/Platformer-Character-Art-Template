extends GutTest
## Legs that move like legs in every clip, and long clothes that stay over them.

const STEP: float = 1.0 / 60.0
## Fastest a joint turns: a real knee snaps out at up to about this in a kick.
const FASTEST_JOINT: float = deg_to_rad(48.0)
## Most a point of a garment changes its movement from one frame to the next, in pixels.
const ROUGHEST_CLOTH: float = 9.0
const LEG_BONES: Array[StringName] = [
	&"thigh_front", &"shin_front", &"foot_front", &"thigh_back", &"shin_back", &"foot_back"
]


func _create(path: String) -> ProceduralCharacter2D:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = load(path)
	character.ground_probe_override = _probe
	add_child_autofree(character)
	for frame: int in 30:
		_advance(character, Vector2.ZERO, true)
	return character


func _probe(from: Vector2, to: Vector2, _mask: int) -> Dictionary:
	if from.y > 0.0 or to.y < 0.0:
		return {}
	return {&"position": Vector2(from.x, 0.0), &"normal": Vector2.UP}


func _advance(character: ProceduralCharacter2D, velocity: Vector2, on_floor: bool) -> void:
	character.position += velocity * STEP
	character.motion.set_state(velocity, on_floor, Vector2.UP)
	character.animate(STEP)


## Plays [param clip] and calls [param check] after every frame.
func _play(character: ProceduralCharacter2D, clip: ActionClip, check: Callable) -> void:
	character.position = Vector2.ZERO
	character.play_action(clip)
	for frame: int in 400:
		if character.get_action() == null:
			break
		if clip.loops and frame == 100:
			character.release_action()
		var velocity: Vector2 = Vector2.ZERO
		if character.is_action_moving_body():
			velocity = character.plan_action_velocity(STEP)
		_advance(character, velocity, not clip.flies)
		check.call()


func _garments(character: ProceduralCharacter2D) -> Array[Node]:
	return character.get_rig_root().find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool:
			return node is ClothPartRenderer and (node as ClothPartRenderer).goes_over_legs()
	)


func test_no_clip_makes_a_leg_flip() -> void:
	var character: ProceduralCharacter2D = _create("res://characters/huntress.tres")
	for clip: ActionClip in character.definition.get_actions():
		if clip.handholds:
			# Climbing needs a ladder, wall or box to be there.
			continue
		var last: Dictionary[StringName, float] = {}
		var fastest: Array[float] = [0.0]
		var knees: Array[float] = [0.0]
		_play(
			character,
			clip,
			func() -> void:
				for bone_name: StringName in LEG_BONES:
					var angle: float = character.get_bone(bone_name).rotation
					var turned: float = angle_difference(last.get(bone_name, angle), angle)
					fastest[0] = maxf(fastest[0], absf(turned))
					last[bone_name] = angle
					if bone_name.begins_with("shin"):
						knees[0] = minf(knees[0], wrapf(angle, -PI, PI))
		)
		assert_lt(fastest[0], FASTEST_JOINT, "%s has a leg that snaps around" % clip.id)
		assert_gt(knees[0], deg_to_rad(-12.0), "%s bends a knee backwards" % clip.id)


func test_the_kick_chambers_reaches_and_folds_again() -> void:
	var character: ProceduralCharacter2D = _create("res://characters/huntress.tres")
	var bends: PackedFloat32Array = []
	var heights: PackedFloat32Array = []
	_play(
		character,
		character.definition.find_action(&"kick"),
		func() -> void:
			bends.append(character.get_bone(&"shin_front").rotation)
			var foot: Vector2 = character.get_bone(&"foot_front").global_position
			heights.append(foot.y - character.get_bone(&"thigh_front").global_position.y)
	)
	var straight: int = 0
	for frame: int in range(12, 36):
		straight = frame if straight == 0 or bends[frame] < bends[straight] else straight
	assert_lt(bends[straight], deg_to_rad(20.0), "the leg goes straight")
	assert_lt(heights[straight], 8.0, "at the height of the hips")
	var folded: float = 0.0
	for frame: int in straight:
		folded = maxf(folded, bends[frame])
	assert_gt(folded, deg_to_rad(85.0), "the knee folds before it")
	assert_gt(bends[straight + 9], deg_to_rad(60.0), "and again after it")


func test_long_clothes_stay_calm_over_the_legs() -> void:
	for path: String in ["res://characters/hollow_reaper.tres", "res://characters/wanderer.tres"]:
		var character: ProceduralCharacter2D = _create(path)
		var garments: Array[Node] = _garments(character)
		assert_gt(garments.size(), 0)
		for id: StringName in [&"kick", &"slide", &"dash", &"crouch", &"backstep"]:
			var roughest: Array[float] = [0.0]
			var before: Dictionary[Node, PackedVector2Array] = {}
			var moves: Dictionary[Node, PackedVector2Array] = {}
			_play(
				character,
				character.definition.find_action(id),
				func() -> void:
					for garment: ClothPartRenderer in garments:
						var points: PackedVector2Array = garment.get_points()
						var moved: PackedVector2Array = points.duplicate()
						for index: int in points.size():
							moved[index] -= before.get(garment, points)[index]
							var change: Vector2 = moved[index] - moves.get(garment, moved)[index]
							roughest[0] = maxf(roughest[0], change.length())
						before[garment] = points.duplicate()
						moves[garment] = moved
			)
			assert_lt(roughest[0], ROUGHEST_CLOTH, "%s in %s" % [id, path])


func test_a_robe_covers_the_thighs() -> void:
	var character: ProceduralCharacter2D = _create("res://characters/hollow_reaper.tres")
	var robe: ClothPartRenderer = _garments(character)[1]
	var last: int = robe.get_points().size() / robe.get_columns() - 1
	var bare: Array[int] = [0]
	var knees: Array[StringName] = [&"shin_front", &"shin_back"]
	var check: Callable = func() -> void:
		var points: PackedVector2Array = robe.get_points()
		var columns: int = robe.get_columns()
		var outline: PackedVector2Array = []
		for row: int in last + 1:
			outline.append(points[row * columns])
		for row: int in range(last, -1, -1):
			outline.append(points[row * columns + columns - 1])
		for bone_name: StringName in knees:
			var knee: Vector2 = robe.bone_transform(character.get_bone(bone_name)).origin
			bare[0] += 0 if Geometry2D.is_point_in_polygon(knee, outline) else 1
	for frame: int in 60:
		_advance(character, Vector2.ZERO, true)
		check.call()
	for frame: int in 120:
		_advance(character, Vector2(215, 0), true)
		check.call()
	assert_eq(bare[0], 0, "standing and running")
	# The leg it stands on may show when the other one lifts the hem.
	knees.erase(&"shin_back")
	_play(character, character.definition.find_action(&"kick"), check)
	assert_eq(bare[0], 0, "and kicking")


func test_a_folded_knee_keeps_its_thickness() -> void:
	var rest: Array[Transform2D] = [Transform2D.IDENTITY, Transform2D(0.0, Vector2(0.0, 40.0))]
	var tied: BendPartRenderer.TiedPoints = BendPartRenderer.TiedPoints.new(rest)
	var half: float = 8.0
	for side: float in [-half, half]:
		tied.add(Vector2(side, 40.0), PackedFloat32Array([0.5, 0.5]))
	for bend: float in [0.0, 60.0, 120.0, 145.0]:
		var bones: Array[Transform2D] = [
			Transform2D.IDENTITY, Transform2D(deg_to_rad(bend), Vector2(0.0, 40.0))
		]
		var points: PackedVector2Array = tied.placed(bones)
		assert_almost_eq(points[0].distance_to(points[1]), half * 2.0, 0.5, "bent %d°" % bend)
