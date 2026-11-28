## Generates branched lightning between this marker and random ray collisions.
@tool
extends Marker3D
class_name LighningGeneratorBolt

## Node paths to physics bodies excluded from the generated raycasts.
@export var exceptions = []
## Length of each generated ray.
@export var max_ray_length: float = 10.0
## Reserved minimum ray count; the current generator always uses [member max_ray_count].
@export var min_ray_count: int = 1
## Number of rays and corresponding branched lightning paths to create.
@export var max_ray_count: int = 10
## Reserved ray-length variance; the current generator uses [member max_ray_length].
@export var ray_length_variance: float = 0.5
## Number of subdivisions passed to each branched lightning generator.
@export var lighnting_subdivisions: int = 10
## Distance the marker must move before ray directions and collisions are updated.
@export var bolt_position_max_delta: float = 0.5

## RayCast3D children used to find bolt endpoints.
var raycasts : Array = []
## Most recently recorded world-space collision point for each ray.
var collision_positions : Array = []
## Branched lightning children corresponding to [member raycasts].
var lightning_paths : Array = []

## World-space marker position when the rays were last updated.
@onready var previous_translation : Vector3 = global_transform.origin
## World-space displacement from [member previous_translation].
var translation_delta : Vector3 = Vector3()

## Creates raycasts and applies the configured physics-body exceptions.
func _ray_setup() -> void:
	for i in max_ray_count:
		var new_ray = RayCast3D.new()
		raycasts.append(new_ray)
		collision_positions.append(Vector3.ZERO)
		new_ray.enabled = true
		for object_path in exceptions:
			var object = get_node(object_path)
			if object is PhysicsBody3D:
				new_ray.add_exception(object)
		add_child(new_ray)

## Adds a physics body to the exceptions of all existing raycasts.
func _ray_add_exception(object : PhysicsBody3D) -> void:
	for ray in raycasts:
		if is_instance_valid(object):
			ray.add_exception(object)

## Chooses random ray directions and immediately updates their collisions.
func _cast_rays() -> void:
	for ray in raycasts:
		ray.target_position = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0))
		ray.target_position = ray.target_position.normalized()
		ray.target_position *= max_ray_length
		ray.force_raycast_update()
		

## Records the most recent collision point for each ray.
func _update_collisions() -> void:
	for i in raycasts.size():
		collision_positions[i] = raycasts[i].get_collision_point()

## Creates a branched lightning path for each raycast.
func _setup_lightning() -> void:
	for i in raycasts.size():
		var new_lightning = Lightning3DBranched.new(lighnting_subdivisions, 1.6, 3, 0.4, 0.6)
		lightning_paths.append(new_lightning)
		new_lightning.visible = false
		add_child(new_lightning)

## Shows paths for colliding rays and updates their world-space endpoints.
func _update_lightning() -> void:
	for i in raycasts.size():
		if raycasts[i].is_colliding():
			lightning_paths[i].visible = true
			lightning_paths[i].set_end_from_global(collision_positions[i])
		else:
			lightning_paths[i].visible = false
		

## Creates the rays and paths and records the initial collisions.
func _ready() -> void:
	randomize()
	_ray_setup()
	_cast_rays()
	_setup_lightning()
	_update_collisions()

## Recasts rays after the marker moves beyond the configured distance.
func _physics_process(_delta):
	translation_delta = global_transform.origin - previous_translation
	if translation_delta.length() > bolt_position_max_delta:
		_cast_rays()
		_update_collisions()
		previous_translation = global_transform.origin

## Refreshes path visibility and positions on each process frame.
func _process(_delta):
	_update_lightning()







