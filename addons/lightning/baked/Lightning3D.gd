## Draws a lightning effect along a [Curve3D] using one RenderingServer instance.
## Plane mode draws individual segments; curved mode samples the baked curve.
@icon("res://addons/lightning/icon.svg")
@tool
extends Path3D

class_name Lightning3D

## Selects individual plane segments or a ribbon following the baked curve.
@export_enum("Plane", "Curved") var lightning_mode = "Plane": set = set_lightning_mode
## Requests a mesh refresh when changed; the generated mesh is not saved.
@export var bake : bool = false: set = set_bake
## Material used for plane segments.
@export var lightning_material : Material = load("res://addons/lightning/baked/Lightning3D.tres"):
	set(value):
		lightning_material = value
		creates_meshes()
## Material used for the curved ribbon.
@export var lightning_curved_material : Material = load("res://addons/lightning/baked/Lightning3D.tres"):
	set(value):
		lightning_curved_material = value
		creates_meshes()
## Width of the lightning geometry in local units.
@export var width : float = 0.5: set = set_width
## Number of samples used along the baked curve in curved mode.
@export var n_points : int = 20: set = set_n_points
## Maximum number of nonzero-length segments drawn in plane mode.
@export var max_segments : int = 100:
	set(value):
		max_segments = value
		creates_meshes()

## RenderingServer instance owned by this node and freed on tree exit.
var _mesh_instance : RID = RID()
## Mesh resource reused for both rendering modes and across tree re-entry.
var _cached_array_mesh : ArrayMesh
## Coalesces multiple property or curve changes into one deferred rebuild.
var _mesh_update_pending : bool = false


## Connects curve and visibility changes and schedules the initial mesh.
func _ready() -> void:
	if curve == null:
		curve = Curve3D.new()
	if not curve_changed.is_connected(_on_path_curve_changed):
		curve_changed.connect(_on_path_curve_changed)
	if not visibility_changed.is_connected(_on_Lightning3D_visibility_changed):
		visibility_changed.connect(_on_Lightning3D_visibility_changed)
	set_notify_transform(true)
	creates_meshes()


## Changes the rendering mode and schedules a mesh rebuild.
func set_lightning_mode(new_mode) -> void:
	lightning_mode = new_mode
	creates_meshes()


## Updates the bake property and schedules a mesh rebuild.
func set_bake(value) -> void:
	bake = value
	creates_meshes()


## Changes the lightning width and schedules a mesh rebuild.
func set_width(new_width) -> void:
	width = new_width
	creates_meshes()


## Changes the curved-mode sample count and schedules a mesh rebuild.
func set_n_points(new_n) -> void:
	n_points = new_n
	creates_meshes()


## Schedules a single deferred rebuild, even if called repeatedly in one frame.
func creates_meshes() -> void:
	if not is_inside_tree() or _mesh_update_pending:
		return
	_mesh_update_pending = true
	_rebuild_mesh.call_deferred()


## Replaces the mesh surface while reusing the mesh and RenderingServer instance.
func _rebuild_mesh() -> void:
	_mesh_update_pending = false
	if not is_inside_tree():
		return
	if not is_visible_in_tree() or curve == null:
		_hide_all()
		return
	if not _cached_array_mesh:
		_cached_array_mesh = ArrayMesh.new()
	if not _mesh_instance.is_valid():
		_mesh_instance = RenderingServer.instance_create()
		RenderingServer.instance_set_scenario(_mesh_instance, get_world_3d().scenario)
		RenderingServer.instance_set_base(_mesh_instance, _cached_array_mesh.get_rid())

	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	if lightning_mode == "Curved":
		_create_curved_mesh(vertices, uvs)
	else:
		_create_planes_mesh(vertices, uvs)

	_cached_array_mesh.clear_surfaces()
	if vertices.is_empty():
		_hide_all()
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_cached_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := lightning_curved_material if lightning_mode == "Curved" else lightning_material
	_cached_array_mesh.surface_set_material(0, material)
	RenderingServer.instance_set_transform(_mesh_instance, global_transform)
	RenderingServer.instance_set_visible(_mesh_instance, true)


## Appends a textured quad between two points using an offset at each endpoint.
## The supplied vertex and UV arrays are modified in place.
func _append_quad(vertices: PackedVector3Array, uvs: PackedVector2Array,
		start: Vector3, finish: Vector3, start_offset: Vector3, end_offset: Vector3) -> void:
	vertices.append_array(PackedVector3Array([
		start + start_offset, start - start_offset, finish + end_offset,
		finish + end_offset, start - start_offset, finish - end_offset
	]))
	uvs.append_array(PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(0, 1),
		Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)
	]))


## Appends one quad per nonzero-length path segment, up to [member max_segments].
func _create_planes_mesh(vertices: PackedVector3Array, uvs: PackedVector2Array) -> void:
	var count := 0
	for i in range(curve.get_point_count() - 1):
		if count >= maxi(max_segments, 0):
			break
		var start := curve.get_point_position(i)
		var finish := curve.get_point_position(i + 1)
		var direction := finish - start
		if direction.length_squared() < 0.000001:
			continue
		direction = direction.normalized()
		# Use a different reference for vertical segments to avoid a zero cross product.
		var reference := Vector3.UP if absf(direction.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
		var offset := direction.cross(reference).normalized() * (width * 0.5)
		_append_quad(vertices, uvs, start, finish, offset, offset)
		count += 1


## Appends ribbon quads sampled along the baked curve using its up vectors.
func _create_curved_mesh(vertices: PackedVector3Array, uvs: PackedVector2Array) -> void:
	var length := curve.get_baked_length()
	if length <= 0.0 or n_points < 2:
		return
	var start := curve.sample_baked(0.0)
	var start_offset := curve.sample_baked_up_vector(0.0).normalized() * (width * 0.5)
	for i in range(1, n_points):
		var distance := length * float(i) / float(n_points - 1)
		var finish := curve.sample_baked(distance)
		var end_offset := curve.sample_baked_up_vector(distance).normalized() * (width * 0.5)
		_append_quad(vertices, uvs, start, finish, start_offset, end_offset)
		start = finish
		start_offset = end_offset


## Hides the rendering instance without releasing its reusable resources.
func _hide_all() -> void:
	if _mesh_instance.is_valid():
		RenderingServer.instance_set_visible(_mesh_instance, false)


## Hides the generated lightning; a later rebuild can show it again.
func clean_meshes() -> void:
	_hide_all()


## Schedules a rebuild when the path or its curve changes.
func _on_path_curve_changed() -> void:
	creates_meshes()


## Hides the instance or schedules a rebuild when tree visibility changes.
func _on_Lightning3D_visibility_changed() -> void:
	if is_visible_in_tree():
		creates_meshes()
	else:
		_hide_all()


## Keeps the rendering instance aligned with this node's global transform.
func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _mesh_instance.is_valid() and is_inside_tree():
		RenderingServer.instance_set_transform(_mesh_instance, global_transform)


## Releases the RenderingServer instance when the node leaves the tree.
func _exit_tree() -> void:
	if _mesh_instance.is_valid():
		RenderingServer.free_rid(_mesh_instance)
		_mesh_instance = RID()


## Schedules the mesh to be restored when the node enters the tree.
func _enter_tree() -> void:
	creates_meshes()
