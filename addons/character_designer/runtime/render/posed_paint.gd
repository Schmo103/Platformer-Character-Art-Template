@tool
class_name PosedPaint
extends Node2D
## Draws painted triangles whose points the graphics card moves. The triangles are sent to it
## once, and each frame only the few numbers that move them, which is far quicker than sending
## every point again. That counts most in a browser.
##
## Everything painted on one part is one of these, below the renderer of that part.


## Painted triangles as the graphics card keeps them. Characters that look the same share it.
class Model:
	extends RefCounted
	var meshes: Array[ArrayMesh] = []
	## The texture of each mesh, or null for plain color.
	var textures: Array[Texture2D] = []


const FOUR_NUMBERS: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT

var _model: Model
var _shader_material: ShaderMaterial = ShaderMaterial.new()


## Returns the triangles of [param paint] to be drawn, with its points at [param places] before
## the shader moves them. [param first] and [param second] are four numbers for each point that
## the shader finds in CUSTOM0 and CUSTOM1. The second may be left out.
static func create_model(
	paint: PaintMesh,
	places: PackedVector2Array,
	first: PackedFloat32Array,
	second: PackedFloat32Array = []
) -> Model:
	var model: Model = Model.new()
	var format: int = FOUR_NUMBERS << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if not second.is_empty():
		format |= FOUR_NUMBERS << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	for batch: PaintMesh.Batch in paint.get_batches():
		var from: int = batch.first_point
		var to: int = from + batch.point_count
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = places.slice(from, to)
		arrays[Mesh.ARRAY_COLOR] = paint.tints.slice(from, to)
		# Without a texture, this is what an ArtStyle's grit sticks to.
		var spots: PackedVector2Array = paint.uvs if batch.texture != null else paint.points
		arrays[Mesh.ARRAY_TEX_UV] = spots.slice(from, to)
		arrays[Mesh.ARRAY_CUSTOM0] = first.slice(from * 4, to * 4)
		if not second.is_empty():
			arrays[Mesh.ARRAY_CUSTOM1] = second.slice(from * 4, to * 4)
		arrays[Mesh.ARRAY_INDEX] = batch.local_triangles
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, format)
		model.meshes.append(mesh)
		model.textures.append(batch.texture)
	return model


## [param shader] moves the points. It has to be one for an [ArtStyle] if the character has one.
func _init(shader: Shader = null) -> void:
	_shader_material.shader = shader
	material = _shader_material


## Draws [param model] from now on.
func show_model(model: Model) -> void:
	if model != _model:
		_model = model
		queue_redraw()


## Sets a value of the shader. [param setting] is its name there.
func set_value(setting: StringName, value: Variant) -> void:
	_shader_material.set_shader_parameter(setting, value)


## Tells what part of the parent the points are in now. Godot would go by where they were
## painted.
func set_reach(reach: Rect2) -> void:
	RenderingServer.canvas_item_set_custom_rect(get_canvas_item(), true, reach)


func _draw() -> void:
	if _model == null:
		return
	for index: int in _model.meshes.size():
		var texture: Texture2D = _model.textures[index]
		RenderingServer.canvas_item_add_mesh(
			get_canvas_item(),
			_model.meshes[index].get_rid(),
			Transform2D.IDENTITY,
			Color.WHITE,
			texture.get_rid() if texture != null else RID()
		)
