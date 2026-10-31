@icon("res://addons/lightning/icon.svg")
@tool
extends Path3D

class_name Lightning3D

@export_enum("Plane", "Curved") var lightning_mode = "Plane": set = set_lightning_mode
@export var bake : bool = false: set = set_bake
@export var lightning_material : Material = load("res://addons/lightning/baked/Lightning3D.tres")
@export var lightning_curved_material : Material = load("res://addons/lightning/baked/Lightning3D.tres")
@export var width : float = 0.5: set = set_width
@export var n_points : int = 20: set = set_n_points

var _instance : RID = RID()
var _shared_plane_mesh : PlaneMesh
var _cached_array_mesh : ArrayMesh

func _ready():
	if curve == null:
		curve = Curve3D.new()
	if not curve_changed.is_connected(_on_path_curve_changed):
		curve_changed.connect(_on_path_curve_changed)
		
	_setup_rendering_instance()
	creates_meshes()

func set_lightning_mode(new_mode):
	lightning_mode = new_mode
	creates_meshes()

func set_bake(_bake):
	creates_meshes()
	
func set_width(new_width):
	width = new_width
	creates_meshes()

func set_n_points(new_n):
	n_points = new_n
	creates_meshes()

func _setup_rendering_instance():
	if _instance.is_valid():
		return
		
	_shared_plane_mesh = PlaneMesh.new()
	_cached_array_mesh = ArrayMesh.new()
	
	var world = get_world_3d()
	if not world:
		return
		
	_instance = RenderingServer.instance_create()
	RenderingServer.instance_set_scenario(_instance, world.scenario)
	RenderingServer.instance_set_visible(_instance, false)

func creates_meshes():
	if not is_inside_tree() or not is_visible_in_tree() or curve == null:
		_hide_instance()
		return
		
	_setup_rendering_instance()
	if not _instance.is_valid():
		return

	match lightning_mode:
		"Plane":
			_create_planes_mesh()
		"Curved":
			_create_curved_mesh()
			
	notify_property_list_changed()

func _create_planes_mesh():
	# For simplicity/performance in plane mode, fallback to a single segment or your preferred plane handling
	if curve.get_point_count() < 2:
		_hide_instance()
		return
		
	var origin = curve.get_point_position(0)
	var extremity = curve.get_point_position(1)
	var direction = extremity - origin
	var distance = direction.length()
	
	_shared_plane_mesh.size = Vector2(width, distance)
	
	if lightning_material:
		RenderingServer.mesh_surface_set_material(_shared_plane_mesh.get_rid(), 0, lightning_material.get_rid())
		
	RenderingServer.instance_set_base(_instance, _shared_plane_mesh.get_rid())
	
	var position3D = origin + direction.normalized() * (distance / 2.0)
	var xform = Transform3D(Basis(), position3D + self.global_transform.origin)
	if distance > 0.001:
		xform = xform.looking_at(extremity + self.global_transform.origin, Vector3.UP)
		
	RenderingServer.instance_set_transform(_instance, xform)
	RenderingServer.instance_set_visible(_instance, true)

func _create_curved_mesh():
	var curve_length : float = curve.get_baked_length()
	if curve_length <= 0.0 or n_points < 2:
		_hide_instance()
		return

	var points = []
	for i in range(n_points):
		var distance_along_curve = curve_length / float(n_points - 1) * float(i)
		var point : Vector3 = curve.sample_baked(distance_along_curve)
		var point_up : Vector3 = curve.sample_baked_up_vector(distance_along_curve)
		
		point_up = point_up.normalized() * (width / 2.0)
		points.append([point, point_up])

	var verts = PackedVector3Array()
	var uvs = PackedVector2Array()

	for i in range(points.size() - 1):
		var point_info = points[i]
		var point_next_info = points[i + 1]
		
		var point : Vector3 = point_info[0]
		var point_up : Vector3 = point_info[1]
		var point_next : Vector3 = point_next_info[0]
		var point_next_up : Vector3 = point_next_info[1]
		
		var p1 = point + point_up
		var p2 = point - point_up
		var p3 = point_next + point_next_up
		var p4 = point_next - point_next_up
		
		verts.append_array(PackedVector3Array([p1, p2, p3]))
		verts.append_array(PackedVector3Array([p3, p2, p4]))

	for i in range(verts.size()):
		uvs.append(Vector2(float(i) / float(verts.size()), float(i) / float(verts.size())))

	var arr = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs

	# Clear old surfaces safely and add new one to the cached ArrayMesh
	_cached_array_mesh.clear_surfaces()
	if verts.size() > 0:
		_cached_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		
		if lightning_curved_material:
			_cached_array_mesh.surface_set_material(0, lightning_curved_material)

	RenderingServer.instance_set_base(_instance, _cached_array_mesh.get_rid())
	RenderingServer.instance_set_transform(_instance, Transform3D(Basis(), self.global_transform.origin))
	RenderingServer.instance_set_visible(_instance, true)

func _hide_instance():
	if _instance.is_valid():
		RenderingServer.instance_set_visible(_instance, false)

func clean_meshes():
	_hide_instance()

func _on_path_curve_changed():
	creates_meshes()

func _on_Lightning3D_visibility_changed():
	if visible:
		creates_meshes()
	else:
		clean_meshes()

func _exit_tree() -> void:
	if _instance.is_valid():
		RenderingServer.free_rid(_instance)
		_instance = RID()

func _enter_tree() -> void:
	creates_meshes()