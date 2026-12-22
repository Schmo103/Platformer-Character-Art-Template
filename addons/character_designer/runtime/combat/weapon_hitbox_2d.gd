class_name WeaponHitbox2D
extends Node2D
## Tells your game what the blows of a [ProceduralCharacter2D] hit.
##
## Put it under the character or beside it and connect [signal hit]. It follows whatever the
## clip hits with by itself: the weapon, both ends of a twinblade, the weight of a flail, the
## shield, a fist or a foot. It looks through everything the weapon passed since the last
## frame, so that fast swings do not skip anything, and reports each target once per blow.
##
## Damage, knockback and health are up to your game. Turn on Debug > Visible Collision Shapes
## to see where it looks.

## Emitted once per blow for each body or area it touches. [param target] is a body or area,
## [param clip] the blow and [param point] where it landed, in world space.
signal hit(target: Node2D, clip: ActionClip, point: Vector2)

## Most targets found in one frame along one piece of the way.
const MOST_TARGETS: int = 16
## The weapon turns no further than this in one piece of its way.
const LARGEST_TURN: float = deg_to_rad(15.0)
const DEBUG_COLOR: Color = Color(1.0, 0.25, 0.2, 0.45)

## The character whose blows count. Left empty, the parent or one of the nodes beside this one
## is used.
@export var character: ProceduralCharacter2D

## Turn off to let blows pass through everything.
@export var enabled: bool = true

## Physics layers with something to hit.
@export_flags_2d_physics var collision_mask: int = 1

## Hit [Area2D]s, such as the hurtbox of an enemy.
@export var hits_areas: bool = true

## Hit bodies, such as a [CharacterBody2D].
@export var hits_bodies: bool = true

## Hit walls and floors as well: [StaticBody2D]s and [TileMapLayer]s. Needs
## [member hits_bodies].
@export var hits_scenery: bool = false

## How thick the weapon is, in pixels of the character. A little more than it looks feels fair.
@export_range(1.0, 100.0, 0.5, "suffix:px") var thickness: float = 14.0

## How long the blow is held still when it hits, which makes it feel heavy.
@export_range(0.0, 0.5, 0.01, "suffix:s") var hit_pause: float = 0.05

## Instance ids, because a target may be gone before the blow is over.
var _already_hit: Array[int] = []
var _last_lines: Array[PackedVector2Array] = []
var _last_time: float = 0.0
## The areas looked through in this frame, kept to draw them.
var _shown: Array[PackedVector2Array] = []


func _init() -> void:
	top_level = true
	z_index = 100
	# Looks at the pose of this frame, after the character has moved.
	process_physics_priority = 10


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_transform = Transform2D.IDENTITY
	if character == null:
		character = ProceduralCharacter2D.find_near(self)
	if character == null:
		push_warning("%s: no ProceduralCharacter2D found. Set Character." % name)
		return
	character.action_started.connect(_on_action_started)


func _physics_process(_delta: float) -> void:
	var clip: ActionClip = character.get_action() if character != null else null
	var had_shown: bool = not _shown.is_empty()
	_shown.clear()
	if clip != null and clip.strikes():
		var time: float = character.get_action_time()
		var lines: Array[PackedVector2Array] = character.get_striking_lines()
		if enabled and clip.is_striking(_last_time, time):
			_sweep(clip, lines)
		_last_lines = lines
		_last_time = time
	if get_tree().debug_collisions_hint and (had_shown or not _shown.is_empty()):
		queue_redraw()


func _draw() -> void:
	for area: PackedVector2Array in _shown:
		draw_colored_polygon(area, DEBUG_COLOR)


func _on_action_started(_clip: ActionClip) -> void:
	_already_hit.clear()
	_last_lines.clear()
	_last_time = 0.0


## Looks through everything between where the weapon was in the last frame and where it is.
func _sweep(clip: ActionClip, lines: Array[PackedVector2Array]) -> void:
	var found: Dictionary[Node2D, Vector2] = {}
	for index: int in lines.size():
		var to: PackedVector2Array = lines[index]
		var from: PackedVector2Array = _last_lines[index] if index < _last_lines.size() else to
		var turn: float = absf((from[1] - from[0]).angle_to(to[1] - to[0]))
		var pieces: int = maxi(ceili(turn / LARGEST_TURN), 1)
		for piece: int in pieces:
			_look_through(
				_between(from, to, float(piece) / pieces),
				_between(from, to, float(piece + 1) / pieces),
				found
			)
	for target: Node2D in found:
		_already_hit.append(target.get_instance_id())
		if hit_pause > 0.0:
			character.pause_action(hit_pause)
		hit.emit(target, clip, found[target])


## Returns the weapon at [param share] of its way. It turns, so its tip goes along an arc.
func _between(from: PackedVector2Array, to: PackedVector2Array, share: float) -> PackedVector2Array:
	var grip: Vector2 = from[0].lerp(to[0], share)
	var old_blade: Vector2 = from[1] - from[0]
	var blade: Vector2 = to[1] - to[0]
	var angle: float = lerp_angle(old_blade.angle(), blade.angle(), share)
	var length: float = lerpf(old_blade.length(), blade.length(), share)
	return PackedVector2Array([grip, grip + Vector2.from_angle(angle) * length])


## Adds what is touched between two places of the weapon to [param found], and where.
func _look_through(
	from: PackedVector2Array, to: PackedVector2Array, found: Dictionary[Node2D, Vector2]
) -> void:
	var shape: ConvexPolygonShape2D = ConvexPolygonShape2D.new()
	shape.points = Geometry2D.convex_hull(_outline(from) + _outline(to))
	_shown.append(shape.points)
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = collision_mask
	query.collide_with_areas = hits_areas
	query.collide_with_bodies = hits_bodies
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for result: Dictionary in space.intersect_shape(query, MOST_TARGETS):
		var target: Node2D = result["collider"] as Node2D
		if target != null and not found.has(target) and _can_hit(target):
			found[target] = Geometry2D.get_closest_point_to_segment(
				target.global_position, to[0], to[1]
			)


## Returns the corners of a weapon as thick as [member thickness].
func _outline(line: PackedVector2Array) -> PackedVector2Array:
	var half: float = thickness * 0.5 * absf(character.global_scale.x)
	var along: Vector2 = line[0].direction_to(line[1]) * half
	if along == Vector2.ZERO:
		along = Vector2(half, 0.0)
	var across: Vector2 = along.orthogonal()
	return PackedVector2Array(
		[
			line[0] - along + across,
			line[0] - along - across,
			line[1] + along + across,
			line[1] + along - across,
		]
	)


## Returns whether [param target] is new in this blow and not part of the attacker.
func _can_hit(target: Node2D) -> bool:
	if _already_hit.has(target.get_instance_id()):
		return false
	if not hits_scenery and (target is StaticBody2D or target is TileMapLayer):
		return false
	var attacker: Node = character.body if character.body != null else character
	return target != attacker and not attacker.is_ancestor_of(target)
