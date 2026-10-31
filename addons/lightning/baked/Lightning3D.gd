@tool
extends Path3D

class_name Lightning3DSimple

@export_enum("Plane", "Curved") var lightning_mode = "Plane"
@export var bake : bool = false: set = set_bake
@export var lightning_material : Material = preload("res://addons/lightning/baked/Lightning3D.tres")
@export var width : float = 0.5: set = set_width

@export var max_segments : int = 100 # Maximum pool size to prevent infinite growth

var _mesh_instances : Array = [] # Stores RenderingServer instance RIDs
var _shared_plane_mesh : PlaneMesh
signal mesh_created()

func _ready():
	if curve == null:
		curve = Curve3D.new()
	curve_changed.connect(_on_path_curve_changed)
	
	_setup_mesh_pool()
	await mesh_created
	creates_meshes()

func _setup_mesh_pool():
	_shared_plane_mesh = PlaneMesh.new()
	if lightning_material:
		_shared_plane_mesh.material = lightning_material
		
	var world = get_world_3d()
	if not world:
		return
	var scenario = world.scenario

	# Pre-allocate instances pool
	for i in range(max_segments):
		var instance = RenderingServer.instance_create()
		RenderingServer.instance_set_scenario(instance, scenario)
		RenderingServer.instance_set_base(instance, _shared_plane_mesh.get_rid())
		# Start hidden and disabled until needed
		RenderingServer.instance_set_visible(instance, false)
		_mesh_instances.append(instance)
	mesh_created.emit()

func set_bake(_bake):
	creates_meshes()
	
func set_width(new_width):
	width = new_width
	creates_meshes()

func creates_meshes():
	if not is_inside_tree() or not is_visible_in_tree() or curve == null:
		_hide_all_instances()
		return
	
	_shared_plane_mesh.size.x = width
	
	var point_count = curve.get_point_count()
	var active_index = 0
	
	for index_point in range(point_count - 1):
		if active_index >= _mesh_instances.size():
			break # Exceeded pool size, consider increasing max_segments if needed
			
		var origin : Vector3 = curve.get_point_position(index_point)
		var extremity : Vector3 = curve.get_point_position(index_point + 1)
	
		match lightning_mode:
			"Plane":
				_update_plane_mesh_instance(_mesh_instances[active_index], origin, extremity)
				active_index += 1
			"Curved":
				pass
				
	# Hide any remaining unused instances from the pool
	for i in range(active_index, _mesh_instances.size()):
		RenderingServer.instance_set_visible(_mesh_instances[i], false)
		
	notify_property_list_changed()

func _update_plane_mesh_instance(instance: RID, origin : Vector3, extremity: Vector3):
	var direction : Vector3 = extremity - origin
	var norm_direction : Vector3 = direction.normalized()
	var distance = direction.length()
	
	_shared_plane_mesh.size.y = distance

	# Calculate transform
	var position3D : Vector3 = origin + norm_direction * (distance / 2.0)
	var xform = Transform3D(Basis(), position3D + self.global_transform.origin)
	if distance > 0.001:
		xform = xform.looking_at(extremity + self.global_transform.origin, Vector3.UP)
	
	RenderingServer.instance_set_transform(instance, xform)
	RenderingServer.instance_set_visible(instance, true)

func _hide_all_instances():
	for instance in _mesh_instances:
		RenderingServer.instance_set_visible(instance, false)

func clean_meshes():
	_hide_all_instances()

func _exit_tree():
	# Clean up RenderingServer RIDs when node is destroyed
	for instance in _mesh_instances:
		if instance.is_valid():
			RenderingServer.free_rid(instance)
	_mesh_instances.clear()
	if _shared_plane_mesh:
		_shared_plane_mesh = null

func _on_path_curve_changed():
	creates_meshes()

func _on_Lightning3D_visibility_changed():
	if visible:
		creates_meshes() #depending on context
	else:
		clean_meshes()

func _on_Lightning3D_tree_exiting():
	clean_meshes()

#func _on_Lightning3D_tree_entered():
#	creates_meshes()
