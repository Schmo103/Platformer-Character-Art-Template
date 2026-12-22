@tool
class_name ProceduralCharacter2D
extends Node2D
## Plays a [CharacterDefinition] in a scene.
##
## Builds one [Node2D] per bone, draws every part on its bone and animates the bones with
## the definition's [MotionSet]. The built nodes are internal: they are not saved into your
## scene and are rebuilt whenever the definition changes.
##
## Make it a child of a [CharacterBody2D] and it follows that body automatically. Without
## a body, set the fields of [member motion] yourself each frame.

## Emitted after the bones and parts have been rebuilt.
signal rebuilt
## Emitted when a clip starts, by [method play_action] or because it follows another.
signal action_started(clip: ActionClip)
## Emitted when the strike of a clip begins, the moment to look for something to hit.
signal action_struck(clip: ActionClip)
## Emitted when a clip has ended or another took over.
signal action_finished(clip: ActionClip)

## Depth of the far arm while it reaches across the body: over the clothes of the chest, under
## the near arm, the head and whatever lies on the shoulders.
const FAR_ARM_DEPTH: int = 7
## Depth of the far hand while it holds the weapon: just above the weapon.
const FAR_HAND_DEPTH: int = 24
## Depth of a near arm that is raised past the head: over the head, under the weapon.
const RAISED_ARM_DEPTH: int = 23
## Where the hand starts on a forearm, as a share of its length.
const HAND_START: float = 0.8
## The near arm goes over the head when raised further than this, and back below the other.
const OVERHEAD_ANGLE: float = deg_to_rad(105.0)
const BESIDE_HEAD_ANGLE: float = deg_to_rad(90.0)

## Depth of a weapon that is put away on the back.
const BACK_DEPTH: int = -8
## Depth of a shield the character takes cover behind: over the head and the near arm.
const COVER_DEPTH: int = 27
## A covered arm comes out from under its cloth when raised further than this, and goes back
## under it below the other. Two angles, so that it does not flicker between them.
const LIMB_OUT_ANGLE: float = deg_to_rad(50.0)
const LIMB_UNDER_ANGLE: float = deg_to_rad(38.0)
## Frames after appearing somewhere before the character may count as unseen.
const SIGHT_DELAY: int = 10
## Room around the feet, in leg lengths, that has to be out of view before the character counts
## as unseen. It is far more than the character fills, so that cloth has time to settle.
const SEEN_ROOM: Rect2 = Rect2(-6.0, -7.0, 12.0, 11.0)

## The character to show.
@export var definition: CharacterDefinition:
	set(value):
		if definition != null and definition.changed.is_connected(_queue_rebuild):
			definition.changed.disconnect(_queue_rebuild)
		definition = value
		if definition != null:
			definition.changed.connect(_queue_rebuild)
		_queue_rebuild()

## Draws the character in this style instead of its own.
@export var style_override: ArtStyle:
	set(value):
		if style_override != null and style_override.changed.is_connected(_queue_rebuild):
			style_override.changed.disconnect(_queue_rebuild)
		style_override = value
		if style_override != null:
			style_override.changed.connect(_queue_rebuild)
		_queue_rebuild()

## Body to follow. Left empty, the parent is used if it is a [CharacterBody2D].
@export var body: CharacterBody2D

## Animate in the editor too, so changes can be judged while editing.
@export var animate_in_editor: bool = true

## Animate on every physics frame. Turn off to drive the animation yourself with [method animate].
@export var auto_animate: bool = true

## While nobody can see the character, only move its bones and leave out its cloth and drawing.
## Clips, hits and movement stay the same, and its cloth hangs again before it comes into view.
## Turn it off to take single pictures of a character with a [SubViewport].
@export var rest_unseen: bool = true

## Draw a streak behind the weapon when it strikes.
@export var show_swing_trail: bool = true

## Replaces the physics raycast used to find the ground under the feet. Same form as
## [member MotionContext.ground_probe]. The designer uses it for its playground.
var ground_probe_override: Callable

## Draws only this part, or every part for null. The designer uses it to paint on parts that
## are behind others.
var only_part: BodyPart:
	set(value):
		if value != only_part:
			only_part = value
			_queue_rebuild()

## Side to face whichever way the body moves: above 0 for right, below 0 for left. 0 faces the
## way it moves.
var aim: float:
	get:
		return _context.aim
	set(value):
		_context.aim = signf(value)

## What the character is doing. Filled from [member body] every physics frame when there is one.
var motion: MotionInput:
	get:
		return _context.input

var _rig_root: Node2D
var _bones: Dictionary[StringName, Node2D] = {}
## Parts that follow several bones or move on their own, updated after each pose.
var _posed_parts: Array[PosedPartRenderer] = []
var _layers: PartLayers
## Limbs covered by cloth that lets them out, and how deep that cloth is drawn.
var _covered_limbs: Dictionary[StringName, int] = {}
## Every layer that moves the character, see [method CharacterDefinition.get_layers].
var _own_and_shared_layers: Array[MotionLayer] = []
var _layer_states: Dictionary[MotionLayer, RefCounted] = {}
var _context: MotionContext = MotionContext.new()
var _pose: Pose = Pose.new()
var _turn_view: TurnView = TurnView.new()
var _rebuild_queued: bool = false
## Tells whether the character is in view, in any viewport. Null in the editor and wherever
## nothing is ever drawn.
var _sight: VisibleOnScreenNotifier2D
var _was_unseen: bool = false
## Frames for which the character counts as seen whatever [member _sight] says. That only knows
## of a new place once something was drawn there.
var _sight_delay: int = 0
var _trail: SwingTrail
## The streak of the other end of a weapon that cuts with both.
var _back_trail: SwingTrail
## The layer that plays clips, if the character has one. It knows which bones are which.
var _action_layer: ActionLayer
var _shield_layer: ShieldLayer
## The bones that are put away with the weapon: its own and those of its chain.
var _item_bones: Array[StringName] = []
## Keeps the body out of the ground, or null for a character without an [ActionLayer].
var _ground: BodyGround
## Does the same for tails and wings.
var _appendages: AppendageGround


## Returns the character that belongs to [param node]: its parent, or one beside it. Returns
## null if there is none.
static func find_near(node: Node) -> ProceduralCharacter2D:
	var parent: Node = node.get_parent()
	if parent == null or parent is ProceduralCharacter2D:
		return parent as ProceduralCharacter2D
	for child: Node in parent.get_children():
		if child is ProceduralCharacter2D:
			return child as ProceduralCharacter2D
	return null


func _init() -> void:
	_context.action.started.connect(action_started.emit)
	_context.action.struck.connect(action_struck.emit)
	_context.action.finished.connect(action_finished.emit)


func _ready() -> void:
	if body == null and get_parent() is CharacterBody2D:
		body = get_parent() as CharacterBody2D
	if not Engine.is_editor_hint() and DisplayServer.get_name() != "headless":
		_sight = VisibleOnScreenNotifier2D.new()
		add_child(_sight, false, Node.INTERNAL_MODE_BACK)
	_rebuild()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_ENTER_TREE:
		_sight_delay = SIGHT_DELAY


func _process(_delta: float) -> void:
	if _layers != null:
		_layers.fit_to_view()


func _physics_process(delta: float) -> void:
	if not auto_animate or (Engine.is_editor_hint() and not animate_in_editor):
		return
	if body != null and not Engine.is_editor_hint():
		_context.input.read_body(body)
	animate(delta)


## Runs every motion layer for [param delta] seconds and moves the bones.
## Called automatically each physics frame.
func animate(delta: float) -> void:
	if _rebuild_queued:
		# The definition was swapped or edited since the bones were built.
		_rebuild()
	if _rig_root == null or definition.motion_set == null:
		return
	var rig_scale: float = absf(global_scale.x)
	_context.ground_probe = _pick_ground_probe()
	_context.update(definition.motion_set, delta, rig_scale, _rig_root.global_transform)
	_rig_root.scale = Vector2(_context.facing, 1.0)
	_context.rig_to_world = _rig_root.global_transform
	_context.weapon = definition.get_weapon_style()
	_context.shield = definition.shield
	_context.action.advance(
		delta,
		_context.clip_step(),
		_context.leg_length,
		_context.input.on_floor,
		_context.move_amount
	)

	_pose.reset()
	for layer: MotionLayer in _own_and_shared_layers:
		if layer != null and layer.enabled:
			layer.apply(_pose, _context, _get_layer_state(layer))
	_pose.apply_turns(_context.bones_parent_first)
	if _ground != null:
		_ground.apply(_pose, _context)
		_appendages.apply(_pose, _context)
	for layer: MotionLayer in _own_and_shared_layers:
		if layer != null and layer.enabled:
			layer.finish(_pose, _context, _get_layer_state(layer))
	_stack_arms()
	_move_bones()
	_sight_delay = maxi(_sight_delay - 1, 0)
	if is_unseen():
		_was_unseen = true
		_draw_trail(delta)
		return
	_layers.follow_bones(_bones.values())
	for part: PosedPartRenderer in _posed_parts:
		if _was_unseen:
			part.settle(_bones, _context)
		part.update_pose(_bones, _context)
	_was_unseen = false
	if _context.is_turning():
		_show_turn()
	_draw_trail(delta)


## Returns whether nobody can see the character: it is hidden, or out of view with room to
## spare. Its cloth and drawing are left out then, unless [member rest_unseen] is off.
func is_unseen() -> bool:
	if not rest_unseen or Engine.is_editor_hint():
		return false
	if not is_visible_in_tree():
		return true
	return _sight != null and _sight_delay == 0 and not _sight.is_on_screen()


## Plays [param clip] once, over whatever the character is doing. If the clip repeats, it
## goes on until [method release_action]. A [param direction] above 0 plays it toward the
## right and below 0 toward the left; 0 is the side the character faces.
func play_action(clip: ActionClip, direction: float = 0.0) -> void:
	_context.choose_clip_side(direction)
	_context.action.play(clip)


## Plays the character's clip called [param id]. Returns false if it does not have that clip,
## or it is turned off for this character. See [method play_action] for [param direction].
func play_action_by_id(id: StringName, direction: float = 0.0) -> bool:
	var clip: ActionClip = definition.find_action(id) if definition != null else null
	if clip == null:
		return false
	play_action(clip, direction)
	return true


## Ends a repeating clip. A guard or crouch is let go of at once; climbing goes on to its last
## poses. See [member ActionClip.finishes_when_released]. With [param plays_out], every clip
## does.
func release_action(plays_out: bool = false) -> void:
	_context.action.release(plays_out)


## Breaks off the clip that is playing.
func stop_action() -> void:
	_context.action.stop()


## Returns the lines that the clip hits with, from the grip to the tip in world space: the
## blade, the shield, the forearm or the shin. Only a weapon with two ends has two. Empty when
## no clip is playing. [WeaponHitbox2D] looks along them for something to hit.
func get_striking_lines() -> Array[PackedVector2Array]:
	if _action_layer == null or get_action() == null:
		return []
	return StrikeLines.find(get_action(), _action_layer, _shield_layer, self)


## Holds the clip still for a moment. A few hundredths of a second when a blow lands makes
## it feel heavy.
func pause_action(seconds: float) -> void:
	_context.action.pause(seconds)


## Returns the clip that is playing, or null.
func get_action() -> ActionClip:
	return _context.action.clip


## Returns true when no clip is playing, or it has come far enough for the next one.
func can_act() -> bool:
	return _context.action.can_follow()


## Returns how many seconds into the clip the character is.
func get_action_time() -> float:
	return _context.action.time


## Returns true while a clip, such as a roll, moves the character. Move the body with
## [method plan_action_velocity] then.
func is_action_moving_body() -> bool:
	return _context.action.is_moving_character()


## Returns true while a clip has the character off the ground, climbing or jumping.
func is_action_airborne() -> bool:
	return _context.action.is_airborne()


## Returns true between the take-off and the landing pose of a clip that jumps.
func is_action_jumping() -> bool:
	return _context.action.is_jumping()


## Returns how many seconds the jump of the clip lasts over level ground.
func get_action_flight_time() -> float:
	return _context.action.get_flight_time()


## Tells how many seconds a jump still has to go until it lands, 0 once it has. The poses of
## the clip are timed to it. [PlatformerController2D] does this for you.
func guide_action_flight(seconds: float) -> void:
	_context.action.guide_flight(seconds)


## Returns true while a clip needs both feet for itself, so that the character should not
## walk or jump meanwhile.
func is_action_using_legs() -> bool:
	return _context.action.is_using_legs()


## Returns the speed, in world pixels per second, at which the clip moves the body during the
## next [param delta] seconds. [PlatformerController2D] does this for you.
func plan_action_velocity(delta: float) -> Vector2:
	_context.action.plan(delta, _context.leg_length)
	var speed: Vector2 = _context.action.velocity * absf(global_scale.x)
	return Vector2(speed.x * _context.clip_side, speed.y)


## Call this after putting the character somewhere else at once, so that hair and other
## chains start fresh there instead of being dragged along.
func settle_chains() -> void:
	_sight_delay = SIGHT_DELAY
	for layer: MotionLayer in _layer_states.keys():
		if layer is ChainPhysicsLayer or layer is WeaponChainLayer or layer is HoverLayer:
			_layer_states.erase(layer)


## Returns the node for the bone called [param bone_name], or null.
func get_bone(bone_name: StringName) -> Node2D:
	return _bones.get(bone_name)


## Returns the names of all built bones, parents first.
func get_bone_names() -> Array[StringName]:
	return _bones.keys()


## Turns the character to the right if [param direction] is above 0, to the left if below.
## Walking or running the other way wins over it.
func face(direction: float) -> void:
	_context.turn_target = signf(direction)


## Returns whether the character has wings to hold its fall back with.
func has_wings() -> bool:
	return _own_and_shared_layers.any(
		func(layer: MotionLayer) -> bool: return layer is WingLayer and layer.enabled
	)


## Returns 1 when facing right and -1 when facing left.
func get_facing() -> int:
	return _context.facing


## Puts every bone back in its rest pose, facing right. The designer uses it while editing.
func show_rest_pose() -> void:
	if _rig_root == null:
		return
	_pose.reset()
	_rig_root.scale = Vector2.ONE
	_apply_pose()
	_rig_root.scale = Vector2.ONE
	for part: PosedPartRenderer in _posed_parts:
		part.show_rest(_bones)


## Returns the node that holds the bones. Its transform maps rig space to the scene.
func get_rig_root() -> Node2D:
	return _rig_root


## Returns the length of a leg in character pixels. Clips measure distances in hundredths
## of it.
func get_leg_length() -> float:
	return _context.leg_length


## Returns the current pose: the changes applied on top of the rest pose this frame.
func get_pose() -> Pose:
	return _pose


func _pick_ground_probe() -> Callable:
	if ground_probe_override.is_valid():
		return ground_probe_override
	if Engine.is_editor_hint():
		return Callable()
	return _physics_ground_probe


func _physics_ground_probe(from: Vector2, to: Vector2, mask: int) -> Dictionary:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from, to, mask)
	if body != null:
		query.exclude = [body.get_rid()]
	return get_world_2d().direct_space_state.intersect_ray(query)


## Puts the arms and the weapon in front of or behind the body, by where they are now.
func _stack_arms() -> void:
	if _action_layer == null:
		return
	var far_fore: StringName = _action_layer.far_forearm
	var far_upper: StringName = definition.rig.find_bone(far_fore).parent_name
	var holds: bool = _pose.held != null and _pose.held.far_hand > 0.5
	_lower_shield()
	for bone_name: StringName in [far_upper, far_fore]:
		if _pose.far_arm_in_front:
			_layers.raise(bone_name, FAR_ARM_DEPTH)
		else:
			_layers.lower(bone_name)
	if holds:
		_layers.raise(_hand_of(far_fore), FAR_HAND_DEPTH)
	elif _pose.far_arm_in_front:
		_layers.raise(_hand_of(far_fore), FAR_ARM_DEPTH)
	else:
		_layers.lower(_hand_of(far_fore))
	for bone_name: StringName in _item_bones:
		if _pose.held != null and _pose.held.stowed > 0.5:
			_layers.raise(bone_name, BACK_DEPTH)
		else:
			_layers.lower(bone_name)
	_stack_near_arm()
	_raise_shield()


## Returns the depth of the shield right now: on the back, in front of everything, just above
## the arm that carries it, or at its own depth.
func _shield_depth() -> int:
	var shield: Pose.ShieldPose = _pose.shield
	if shield == null:
		return PartLayers.NOT_RAISED
	if shield.stowed > 0.5:
		return BACK_DEPTH
	if shield.covers_body:
		return COVER_DEPTH
	return FAR_ARM_DEPTH if _pose.far_arm_in_front else PartLayers.NOT_RAISED


## Takes the shield out of the way when its depth is about to change or its arm is raised to
## the same depth: what is raised last is on top.
func _lower_shield() -> void:
	if _shield_layer == null:
		return
	var bone_name: StringName = _shield_layer.shield_bone
	var arm_moves: bool = (
		_pose.far_arm_in_front != (_layers.get_raised(_shield_layer.forearm) == FAR_ARM_DEPTH)
	)
	if arm_moves or _layers.get_raised(bone_name) != _shield_depth():
		_layers.lower(bone_name)


func _raise_shield() -> void:
	if _shield_layer != null and _shield_depth() != PartLayers.NOT_RAISED:
		_layers.raise(_shield_layer.shield_bone, _shield_depth())


## Draws the near arm in front of the cloth that covers it while it hangs down, once it is
## raised, and in front of the head when it is up there.
func _stack_near_arm() -> void:
	var limb: StringName = definition.rig.find_bone(_action_layer.near_forearm).parent_name
	var bone: BoneDefinition = definition.rig.find_bone(limb)
	var angle: float = bone.rest_rotation + _pose.get_rotation(limb)
	var raised: float = absf(wrapf(angle, -PI, PI))
	var depth: int = _layers.get_raised(limb)
	if raised > OVERHEAD_ANGLE or (raised > BESIDE_HEAD_ANGLE and depth == RAISED_ARM_DEPTH):
		_layers.raise(limb, RAISED_ARM_DEPTH)
	elif (
		_covered_limbs.has(limb)
		and (
			raised > LIMB_OUT_ANGLE
			or (raised > LIMB_UNDER_ANGLE and depth != PartLayers.NOT_RAISED)
		)
	):
		_layers.raise(limb, _covered_limbs[limb])
	else:
		_layers.lower(limb)


## Returns the name under which the hand of [param forearm] is stacked, apart from the rest
## of the arm.
func _hand_of(forearm: StringName) -> StringName:
	return StringName(forearm + "/hand")


## Returns whether [param part] is the hand on the end of the far forearm.
func _is_far_hand(part: BodyPart) -> bool:
	if _action_layer == null or part.bone_name != _action_layer.far_forearm:
		return false
	var shape: ShapePart = part as ShapePart
	if shape == null or shape is BendPart:
		return false
	var tip: Vector2 = definition.rig.find_bone(part.bone_name).tip
	var middle: Vector2 = Transform2D(part.rotation, part.offset) * TurnView.center_of(shape.points)
	return middle.dot(tip) / tip.length_squared() > HAND_START


func _draw_trail(delta: float) -> void:
	if _trail == null:
		return
	var clip: ActionClip = _context.action.clip
	var time: float = _context.action.time
	var on: bool = show_swing_trail and clip != null and clip.leaves_streak()
	on = on and clip.is_striking(time, time)
	var lines: Array[PackedVector2Array] = []
	if on:
		lines = get_striking_lines()
	var trails: Array[SwingTrail] = [_trail, _back_trail]
	for index: int in trails.size():
		if trails[index] == null:
			continue
		if index < lines.size():
			trails[index].follow(lines[index][0], lines[index][1], true, delta)
		else:
			trails[index].follow(Vector2.ZERO, Vector2.ZERO, false, delta)


func _get_layer_state(layer: MotionLayer) -> RefCounted:
	if not _layer_states.has(layer):
		_layer_states[layer] = layer.create_state()
	return _layer_states[layer]


func _apply_pose() -> void:
	_move_bones()
	_layers.follow_bones(_bones.values())


func _move_bones() -> void:
	_rig_root.scale = Vector2(_context.facing, 1.0) * _pose.body_scale
	var rotations: Dictionary[StringName, float] = _pose.rotations
	var offsets: Dictionary[StringName, Vector2] = _pose.offsets
	var scales: Dictionary[StringName, Vector2] = _pose.scales
	for bone: BoneDefinition in _context.bones_parent_first:
		var bone_name: StringName = bone.name
		_bones[bone_name].transform = Transform2D(
			bone.rest_rotation + rotations.get(bone_name, 0.0),
			scales.get(bone_name, Vector2.ONE),
			0.0,
			bone.rest_position + offsets.get(bone_name, Vector2.ZERO)
		)


## Draws the finished pose partway through a turn. Only the drawing changes: cloth and other
## physics have already moved with the pose as it was.
func _show_turn() -> void:
	_turn_view.look(
		_context.bones_parent_first,
		_pose,
		_context.body_turn,
		_context.head_turn,
		definition.motion_set.turn_leaders
	)
	for part: PosedPartRenderer in _posed_parts:
		part.before_turn(_bones)
	_turn_view.apply_to(_bones, _context.bones_parent_first, _pose)
	_layers.follow_bones(_bones.values(), _turn_view)
	for part: PosedPartRenderer in _posed_parts:
		part.show_turn(_bones, _turn_view)


func _queue_rebuild() -> void:
	if _rebuild_queued or not is_inside_tree():
		return
	_rebuild_queued = true
	_rebuild_if_queued.call_deferred()


func _rebuild_if_queued() -> void:
	if _rebuild_queued:
		_rebuild()


func _rebuild() -> void:
	_rebuild_queued = false
	_clear()
	if definition == null or definition.rig == null:
		return
	var problems: PackedStringArray = definition.rig.validate()
	if not problems.is_empty():
		for problem: String in problems:
			push_warning("%s: %s" % [name, problem])
		return
	_rig_root = Node2D.new()
	_rig_root.name = "Rig"
	# The character as a whole glides between physics frames, but its parts have to move
	# together: sleeves and cloth are redrawn once per physics frame, so a hand that was
	# interpolated by itself would trail behind its arm.
	_rig_root.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_rig_root, false, Node.INTERNAL_MODE_BACK)
	_context.rig = definition.rig
	_own_and_shared_layers = definition.get_layers()
	_context.bones_parent_first = definition.rig.bones_parent_first()
	_context.leg_length = _measure_leg()
	if _sight != null:
		var leg: float = _context.leg_length
		_sight.rect = Rect2(SEEN_ROOM.position * leg, SEEN_ROOM.size * leg)
	_find_ground_layers()
	_build_bones()
	_build_parts(definition)
	_build_trail()
	_layers.follow_bones(_bones.values())
	for part: PosedPartRenderer in _posed_parts:
		part.show_rest(_bones)
	rebuilt.emit()


func _clear() -> void:
	_bones.clear()
	_posed_parts.clear()
	_layer_states.clear()
	if is_instance_valid(_rig_root):
		remove_child(_rig_root)
		_rig_root.queue_free()
	_rig_root = null
	_layers = null
	if is_instance_valid(_trail):
		_trail.queue_free()
	_trail = null
	if is_instance_valid(_back_trail):
		_back_trail.queue_free()
	_back_trail = null
	_action_layer = null
	_shield_layer = null
	_item_bones.clear()
	_ground = null
	_appendages = null
	_context.ground = null
	_context.action.stop()


## Returns the length of a leg, from the hip joint to the ankle.
func _measure_leg() -> float:
	for layer: MotionLayer in definition.motion_set.layers if definition.motion_set else []:
		if layer is LegIKLayer:
			for foot: StringName in (layer as LegIKLayer).feet:
				var ankle: BoneDefinition = definition.rig.find_bone(foot)
				var knee: BoneDefinition = (
					definition.rig.find_bone(ankle.parent_name) if ankle != null else null
				)
				if knee != null:
					return knee.rest_position.length() + ankle.rest_position.length()
	return 48.0


## Finds the layer that plays clips and measures the body for lying on the ground.
func _find_ground_layers() -> void:
	if definition.motion_set == null:
		return
	var legs: LegIKLayer = null
	for layer: MotionLayer in definition.motion_set.layers:
		if layer is ActionLayer:
			_action_layer = layer as ActionLayer
			_item_bones.append(_action_layer.item_bone)
		elif layer is ShieldLayer:
			_shield_layer = layer as ShieldLayer
		elif layer is WeaponChainLayer and (layer as WeaponChainLayer).fits(definition.rig):
			_item_bones.append_array((layer as WeaponChainLayer).chain)
		elif layer is LegIKLayer:
			legs = layer as LegIKLayer
	if _action_layer == null:
		return
	for forearm: StringName in [_action_layer.near_forearm, _action_layer.far_forearm]:
		var bone: BoneDefinition = definition.rig.find_bone(forearm)
		if bone == null or bone.is_root():
			_action_layer = null
			return
	if legs != null and legs.use_ground_rays:
		_ground = BodyGround.new()
		_ground.setup(definition, _action_layer, legs.ground_mask)
		_context.ground = _ground.profile
		_appendages = AppendageGround.new()
		_appendages.setup(definition)


func _build_trail() -> void:
	if definition.motion_set == null:
		return
	for layer: MotionLayer in definition.motion_set.layers:
		if layer is ActionLayer:
			var item: StringName = (layer as ActionLayer).item_bone
			if _bones.has(item) and definition.weapon != null:
				_trail = _create_trail(item)
				if definition.weapon.double_ended:
					_back_trail = _create_trail(item)


func _create_trail(item: StringName) -> SwingTrail:
	var trail: SwingTrail = SwingTrail.new()
	trail.bone = item
	add_child(trail, false, Node.INTERNAL_MODE_BACK)
	return trail


func _build_bones() -> void:
	for bone: BoneDefinition in _context.bones_parent_first:
		var node: Node2D = Node2D.new()
		node.name = bone.name
		node.position = bone.rest_position
		node.rotation = bone.rest_rotation
		var parent: Node2D = _rig_root if bone.is_root() else _bones[bone.parent_name]
		parent.add_child(node)
		_bones[bone.name] = node


func _build_parts(built: CharacterDefinition) -> void:
	var rest: Dictionary[StringName, Transform2D] = RigKinematics.global_transforms(
		_context.bones_parent_first, null
	)
	var style: ArtStyle = style_override if style_override != null else built.style
	_layers = PartLayers.new(style)
	_covered_limbs.clear()
	for part: BodyPart in built.parts:
		if part == null or (only_part != null and part != only_part):
			continue
		var bone: Node2D = get_bone(part.bone_name)
		if bone == null:
			push_warning("%s: part is attached to unknown bone '%s'." % [name, part.bone_name])
			continue
		var posed: PosedPartRenderer = _create_posed_renderer(part, built, rest, style)
		if posed != null:
			_layers.add(posed, part.z_index, part.flush, null, part.bone_name)
			if posed is ClothPartRenderer and posed.get_front() != null:
				_layers.add(posed.get_front(), (part as ClothPart).front_z_index)
			if part is ClothPart:
				for limb: StringName in (part as ClothPart).lets_out:
					if _bones.has(limb):
						_covered_limbs[limb] = part.z_index
			_posed_parts.append(posed)
			continue
		var renderer: Node2D = _create_renderer(part, built.palette, style)
		if renderer != null:
			var stack: StringName = part.bone_name
			if _is_far_hand(part):
				stack = _hand_of(stack)
			_layers.add(renderer, part.z_index, part.flush, bone, stack)
	_layers.finish()
	_rig_root.add_child(_layers.node)


## Returns a renderer for parts that are drawn in rig space, or null for other parts.
func _create_posed_renderer(
	part: BodyPart,
	built: CharacterDefinition,
	rest: Dictionary[StringName, Transform2D],
	style: ArtStyle
) -> PosedPartRenderer:
	if part is BendPart:
		var bend_renderer: BendPartRenderer = BendPartRenderer.new()
		bend_renderer.setup(part as BendPart, built, rest, style)
		return bend_renderer
	if part is ClothPart:
		var cloth_renderer: ClothPartRenderer = ClothPartRenderer.new()
		cloth_renderer.setup(part as ClothPart, built, rest, style)
		return cloth_renderer
	return null


func _create_renderer(part: BodyPart, palette: Palette, style: ArtStyle) -> Node2D:
	if part is ShapePart:
		var shape_renderer: ShapePartRenderer = ShapePartRenderer.new()
		shape_renderer.setup(part as ShapePart, palette, style)
		return shape_renderer
	if part is SpritePart:
		var sprite_renderer: SpritePartRenderer = SpritePartRenderer.new()
		sprite_renderer.setup(part as SpritePart)
		return sprite_renderer
	push_warning("%s: no renderer for part type %s." % [name, part.get_class()])
	return null
