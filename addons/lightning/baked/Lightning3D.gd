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
@export var max_segments : int = 100 # Maximum pool size for plane mode segments

# Plane mode pool variables
var _plane_instances : Array = []
var _shared_plane_mesh : PlaneMesh

# Curved mode variables
var _curved_instance : RID = RID()
var _cached_array_mesh : ArrayMesh

func _ready():
	if curve == null:
		curve = Curve3D.new()
	if not curve_changed.is_connected(_on_path_curve_changed):
		curve_changed.connect(_on_path_curve_changed)
		
	_setup_pools()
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

func _setup_pools():
	var world = get_world_3d()
	if not world:
		return
	var scenario = world.scenario

	# Setup Shared Plane Mesh & Pool
	if not _shared_plane_mesh:
		_shared_plane_mesh = PlaneMesh.new()
		if lightning_material:
			_shared_plane_mesh.material = lightning_material

	if _plane_instances.is_empty():
		for i in range(max_segments):
			var instance = RenderingServer.instance_create()
			RenderingServer.instance_set_scenario(instance, scenario)
			RenderingServer.instance_set_base(instance, _shared_plane_mesh.get_rid())
			RenderingServer.instance_set_visible(instance, false)
			_plane_instances.append(instance)

	# Setup Curved Mesh Instance
	if not _curved_instance.is_valid():
		_cached_array_mesh = ArrayMesh.new()
		_curved_instance = RenderingServer.instance_create()
		RenderingServer.instance_set_scenario(_curved_instance, scenario)
		RenderingServer.instance_set_visible(_curved_instance, false)

func creates_meshes():
	if not is_inside_tree() or not is_visible_in_tree() or curve == null:
		_hide_all()
		return
		
	_setup_pools()

	match lightning_mode:
		"Plane":
			_hide_curved_instance()
			_create_planes_mesh()
		"Curved":
			_hide_plane_instances()
			_create_curved_mesh()
			
	notify_property_list_changed()

func _create_planes_mesh():
	var point_count = curve.get_point_count()
	if point_count < 2:
		_hide_plane_instances()
		return

	_shared_plane_mesh.size.x = width
	if lightning_material:
		RenderingServer.mesh_surface_set_material(_shared_plane_mesh.get_rid(), 0, lightning_material.get_rid())

	var active_index = 0
	for index_point in range(point_count - 1):
		if active_index >= _plane_instances.size():
			break
			
		var origin : Vector3 = curve.get_point_position(index_point)
		var extremity : Vector3 = curve.get_point_position(index_point + 1)
		
		var direction : Vector3 = extremity - origin
		var distance = direction.length()
		var norm_direction : Vector3 = direction.normalized()
		
		# Skip zero-length segments
		if distance < 0.001:
			continue
		_shared_plane_mesh.size.y = distance
			
		var instance = _plane_instances[active_index]
		
		var position3D : Vector3 = origin + norm_direction * (distance / 2.0)
		var xform = Transform3D(Basis(), position3D + self.global_transform.origin)
		xform = xform.looking_at(extremity + self.global_transform.origin, Vector3.UP)
		
		RenderingServer.instance_set_transform(instance, xform)
		RenderingServer.instance_set_visible(instance, true)
		active_index += 1

	# Hide remaining unused pool instances
	for i in range(active_index, _plane_instances.size()):
		RenderingServer.instance_set_visible(_plane_instances[i], false)

func _create_curved_mesh():
	var curve_length : float = curve.get_baked_length()
	if curve_length <= 0.0 or n_points < 2:
		_hide_curved_instance()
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
		
		var p1 = point_info[0] + point_info[1]
		var p2 = point_info[0] - point_info[1]
		var p3 = point_next_info[0] + point_next_info[1]
		var p4 = point_next_info[0] - point_next_info[1]
		
		verts.append_array(PackedVector3Array([p1, p2, p3]))
		verts.append_array(PackedVector3Array([p3, p2, p4]))

	for i in range(verts.size()):
		uvs.append(Vector2(float(i) / float(verts.size()), float(i) / float(verts.size())))

	var arr = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs

	_cached_array_mesh.clear_surfaces()
	if verts.size() > 0:
		_cached_array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if lightning_curved_material:
			_cached_array_mesh.surface_set_material(0, lightning_curved_material)

	RenderingServer.instance_set_base(_curved_instance, _cached_array_mesh.get_rid())
	RenderingServer.instance_set_transform(_curved_instance, Transform3D(Basis(), self.global_transform.origin))
	RenderingServer.instance_set_visible(_curved_instance, true)

func _hide_plane_instances():
	for instance in _plane_instances:
		if instance.is_valid():
			RenderingServer.instance_set_visible(instance, false)

func _hide_curved_instance():
	if _curved_instance.is_valid():
		RenderingServer.instance_set_visible(_curved_instance, false)

func _hide_all():
	_hide_plane_instances()
	_hide_curved_instance()

func clean_meshes():
	_hide_all()

func _on_path_curve_changed():
	creates_meshes()

func _on_Lightning3D_visibility_changed():
	if visible:
		creates_meshes()
	else:
		clean_meshes()

func _exit_tree() -> void:
	for instance in _plane_instances:
		if instance.is_valid():
			RenderingServer.free_rid(instance)
	_plane_instances.clear()

	if _curved_instance.is_valid():
		RenderingServer.free_rid(_curved_instance)
		_curved_instance = RID()

func _enter_tree() -> void:
	creates_meshes()