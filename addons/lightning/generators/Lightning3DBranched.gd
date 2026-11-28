## Generates a trunk and branches from cached lightning variations.
extends Node3D
class_name Lightning3DBranched

## Selects whether variation changes are timed on process or physics frames.
enum UPDATE_MODE {
	ON_TIMEOUT,
	ON_PROCESS,
	ON_PHYSICS
}

## Earliest branch start as a fraction of the eligible trunk point indices.
@export var bias : float = 0.5
## If true, branches end near [member end]; otherwise they spread outward.
@export var branches_to_end: bool = true
## Trunk start in the generator's local coordinates.
@export var origin: Vector3 = Vector3(0, 0, 0)
## Trunk end in the generator's local coordinates.
@export var end: Vector3 = Vector3(0, 10, 0)
## Number of subdivisions in each generated trunk and branch.
@export var lighnting_subdivisions : int = 10
## Number of branches generated in addition to the trunk.
@export var max_branches : int = 5
## Maximum random offset along each axis for interior trunk points.
@export var max_deviation : float = 1.0
## Maximum random offset along each axis for interior branch points and, when
## [member branches_to_end] is true, for branch endpoints near [member end].
@export var max_branch_deviation : float = 1.0
## Selects the update loop and interval used to cycle cached variations.
@export var update_mode: UPDATE_MODE = UPDATE_MODE.ON_TIMEOUT
## Seconds between variations in [constant UPDATE_MODE.ON_TIMEOUT] mode.
@export var update_timeout : float = 0.1
## Seconds between variations in process or physics update mode.
@export var maximum_update_delta : float = 1.0
## Number of complete trunk-and-branch variations to generate and cycle through.
@export_range(1, 128, 1) var cached_variations : int = 16

## Current variation, keyed by "main" for the trunk and integers for branches.
var lightning_curves : Dictionary = {}
## Child [Lightning3D] nodes displaying the current trunk and branches.
var lightning_nodes : Array = []
## Elapsed time since the last scheduled variation update.
var cumulative_delta : float = 0.0
## Generated variation dictionaries reused until generation parameters change.
var _branch_cache : Array = []
## Generation parameters used to detect when the cache must be rebuilt.
var _cache_parameters : Array = []
## Index of the next cached variation to display.
var _cache_index : int = 0


## Initializes the generation settings when creating a generator in code.
func _init(init_lightning_subdivisions = 10,
		init_max_deviation = 1.0,
		init_max_branches = 5,
		init_max_branch_deviation = 1.0,
		init_bias = 0.7,
		init_update_mode = UPDATE_MODE.ON_PROCESS):
	lighnting_subdivisions = init_lightning_subdivisions
	max_deviation = init_max_deviation
	max_branches = init_max_branches
	max_branch_deviation = init_max_branch_deviation
	bias = init_bias
	update_mode = init_update_mode


## Generates and displays the initial variation.
func _ready() -> void:
	_update()


## Advances timeout and process-mode updates on process frames.
func _process(delta: float) -> void:
	if update_mode == UPDATE_MODE.ON_TIMEOUT:
		_advance(delta, update_timeout)
	elif update_mode == UPDATE_MODE.ON_PROCESS:
		_advance(delta, maximum_update_delta)


## Advances physics-mode updates on physics frames.
func _physics_process(delta: float) -> void:
	if update_mode == UPDATE_MODE.ON_PHYSICS:
		_advance(delta, maximum_update_delta)


## Accumulates elapsed time and selects another variation after the interval.
func _advance(delta: float, interval: float) -> void:
	cumulative_delta += delta
	if cumulative_delta >= maxf(interval, 0.001):
		cumulative_delta = 0.0
		_update()


## Adjusts the child path count to match the trunk and configured branches.
func _sync_lightning_nodes() -> void:
	var desired := maxi(max_branches, 0) + 1
	while lightning_nodes.size() < desired:
		var lightning := Lightning3D.new()
		lightning_nodes.append(lightning)
		add_child(lightning)
	while lightning_nodes.size() > desired:
		var lightning: Lightning3D = lightning_nodes.pop_back()
		lightning.queue_free()


## Assigns the current variation's points to the child path curves.
func _update_lightning() -> void:
	if not is_inside_tree():
		return
	_sync_lightning_nodes()
	var index := 0
	for points in lightning_curves.values():
		var new_curve := Curve3D.new()
		for point in points:
			new_curve.add_point(point)
		lightning_nodes[index].curve = new_curve
		index += 1


## Builds points between local endpoints with random offsets on interior points.
func _create_lightning_points(local_origin: Vector3, local_end: Vector3, local_deviation: float) -> Array:
	var points := [local_origin]
	var subdivisions := maxi(lighnting_subdivisions, 1)
	var deviation := maxf(local_deviation, 0.0)
	for i in range(1, subdivisions):
		var point := local_origin.lerp(local_end, float(i) / float(subdivisions))
		point += Vector3(
			randf_range(-deviation, deviation),
			randf_range(-deviation, deviation),
			randf_range(-deviation, deviation))
		points.append(point)
	points.append(local_end)
	return points


## Adds branch point arrays to [param curves], attached to points on [param main_path].
func _create_branches(main_path: Array, curves: Dictionary) -> void:
	var branch_deviation := maxf(max_branch_deviation, 0.0)
	var main_distance := origin.distance_to(end)
	for i in range(maxi(max_branches, 0)):
		var last_index := main_path.size() - 2
		var first_index := clampi(int(clampf(bias, 0.0, 1.0) * last_index), 0, last_index)
		var start_index := randi_range(first_index, last_index)
		var endpoint: Vector3
		if branches_to_end:
			endpoint = end + Vector3(
				randf_range(-branch_deviation, branch_deviation),
				randf_range(-branch_deviation, branch_deviation),
				randf_range(-branch_deviation, branch_deviation))
		else:
			var direction := Vector3(randf_range(-0.5, 0.5), randf_range(-0.5, 0.5), randf_range(-0.5, 0.5))
			endpoint = main_path[start_index] + direction * main_distance * randf_range(0.55, 0.95)
		var branch_path := _create_lightning_points(main_path[start_index], endpoint, branch_deviation)
		# Keep branch paths ordered from their endpoint back to the trunk.
		branch_path.reverse()
		curves[i] = branch_path


## Rebuilds the cache if generation settings changed, then displays its next entry.
func _update() -> void:
	var parameters := [origin, end, lighnting_subdivisions, max_branches, max_deviation,
		max_branch_deviation, bias, branches_to_end, cached_variations]
	if parameters != _cache_parameters or _branch_cache.is_empty():
		_cache_parameters = parameters
		_branch_cache.clear()
		for i in range(clampi(cached_variations, 1, 128)):
			var main_path := _create_lightning_points(origin, end, max_deviation)
			var curves := {"main": main_path}
			_create_branches(main_path, curves)
			_branch_cache.append(curves)
		_cache_index = 0
	lightning_curves = _branch_cache[_cache_index]
	_cache_index = (_cache_index + 1) % _branch_cache.size()
	_update_lightning()


## Sets the local trunk origin and immediately refreshes the variations.
func set_origin(value: Vector3) -> void:
	if origin != value:
		origin = value
		_update()


## Sets the local trunk endpoint and immediately refreshes the variations.
func set_end(value: Vector3) -> void:
	if end != value:
		end = value
		_update()


## Converts a world-space position to the local trunk origin and refreshes it.
func set_origin_from_global(global_origin: Vector3) -> void:
	set_origin(to_local(global_origin))


## Converts a world-space position to the local trunk endpoint and refreshes it.
func set_end_from_global(global_end: Vector3) -> void:
	set_end(to_local(global_end))
