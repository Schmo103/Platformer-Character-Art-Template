extends GutTest
## Tests for [ArtStyle], [PartLayers] and the designer's style list.

const STYLE_FOLDER: String = "res://addons/character_designer/presets/styles"
const StylePanel: GDScript = preload("res://addons/character_designer/editor/panels/style_panel.gd")


func _style() -> ArtStyle:
	return load(STYLE_FOLDER.path_join("heavy_ink.tres"))


func _stack(style: ArtStyle, z_indexes: Array[int], flush: Array[bool]) -> Array[Node2D]:
	var layers: PartLayers = PartLayers.new(style)
	autofree(layers.node)
	var items: Array[Node2D] = []
	for index: int in z_indexes.size():
		var item: Node2D = Node2D.new()
		items.append(item)
		layers.add(item, z_indexes[index], flush[index])
	layers.finish(Rect2())
	return items


func test_every_saved_style_is_complete() -> void:
	var styles: Array[ArtStyle] = StylePanel.find_styles()
	assert_gte(styles.size(), 5)
	for style: ArtStyle in styles:
		assert_not_null(style.finish, style.display_name)
		assert_false(style.finish.shader.get_shader_uniform_list().is_empty(), style.display_name)


func test_items_are_stacked_by_z_index_then_by_order() -> void:
	var items: Array[Node2D] = _stack(null, [3, -1, 3, 0], [false, false, false, false])
	var places: Array = items.map(func(item: Node2D) -> int: return item.get_index())
	assert_eq(places, [2, 0, 3, 1])


func test_flush_items_share_the_depth_below_them() -> void:
	var items: Array[Node2D] = _stack(_style(), [0, 1, 2], [false, true, false])
	var depths: Array = items.map(
		func(item: Node2D) -> float:
			return (item.material as ShaderMaterial).get_shader_parameter(&"depth")
	)
	assert_eq(depths, [1.0, 1.0, 2.0])


func test_depths_never_pass_what_the_shader_can_store() -> void:
	var z_indexes: Array[int] = []
	var flush: Array[bool] = []
	for index: int in 100:
		z_indexes.append(index)
		flush.append(false)
	var items: Array[Node2D] = _stack(_style(), z_indexes, flush)
	assert_eq((items[0].material as ShaderMaterial).get_shader_parameter(&"depth"), 1.0)
	assert_eq(
		(items[99].material as ShaderMaterial).get_shader_parameter(&"depth"),
		float(PartLayers.MAX_DEPTH)
	)


func test_small_details_are_left_out() -> void:
	var style: ArtStyle = ArtStyle.new()
	style.smallest_detail = 1.0
	var detail: PartDetail = PartDetail.new()
	detail.points = [Vector2.ZERO, Vector2(10, 0)]
	detail.line_width = 0.5
	assert_false(style.shows_detail(detail))
	detail.line_width = 1.5
	assert_true(style.shows_detail(detail))


func test_parts_follow_their_bones() -> void:
	var character: ProceduralCharacter2D = ProceduralCharacter2D.new()
	character.auto_animate = false
	character.definition = load("res://characters/wanderer.tres")
	add_child_autofree(character)
	var hand: Transform2D = character.get_bone(&"forearm_front").global_transform
	var layers: Node = character.get_rig_root().get_node("Layers")
	var followers: Array[Node] = layers.get_children().filter(
		func(node: Node) -> bool:
			return node is ShapePartRenderer and node.global_transform.is_equal_approx(hand)
	)
	assert_gt(followers.size(), 0)
	character.motion.velocity = Vector2(200, 0)
	for frame: int in 20:
		character.animate(1.0 / 60.0)
	hand = character.get_bone(&"forearm_front").global_transform
	assert_true((followers[0] as Node2D).global_transform.is_equal_approx(hand))
