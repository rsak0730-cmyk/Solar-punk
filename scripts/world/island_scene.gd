class_name IslandScene
extends Node3D

signal player_returned_to_spawn(island_id: StringName)
signal runtime_state_changed

const RUNTIME_STATE_VERSION: int = 1
const WAYFINDER_SCENE: PackedScene = preload("res://scenes/islands/home_wayfinder.tscn")
const SUNFERN_DEFINITION: ResourceNodeDefinition = preload(
	"res://data/resources/plant_fiber_patch.tres"
)
const CANOPY_TREE_DEFINITION: ResourceNodeDefinition = preload(
	"res://data/resources/canopy_tree.tres"
)
const RIVERSTONE_DEFINITION: ResourceNodeDefinition = preload(
	"res://data/resources/riverstone_boulder.tres"
)
const CLIFF_LEVELS: Array[Vector2] = [
	Vector2(1.0, 0.0),
	Vector2(1.025, -1.3),
	Vector2(0.96, -3.0),
	Vector2(0.78, -5.8),
	Vector2(0.48, -8.4),
	Vector2(0.12, -10.8),
]
const CLIFF_PALETTE: Array[Color] = [
	Color(0.35, 0.48, 0.34, 1.0),
	Color(0.40, 0.37, 0.27, 1.0),
	Color(0.34, 0.34, 0.32, 1.0),
	Color(0.27, 0.31, 0.33, 1.0),
	Color(0.20, 0.28, 0.32, 1.0),
	Color(0.13, 0.22, 0.28, 1.0),
]

@export var definition: IslandDefinition

var _height_noise: FastNoiseLite
var _detail_noise: FastNoiseLite
var _built: bool = false
var _resource_nodes: Dictionary = {}
var _resource_pickups: Dictionary = {}
var _placed_structures: Dictionary = {}
var _next_structure_ordinal: int = 1
var _building_catalog: BuildingCatalog = BuildingCatalog.new()
var _placement_validator: BuildingPlacementValidator = BuildingPlacementValidator.new()
var _terrain_collision_body: StaticBody3D
var _farm_runtime: IslandFarmRuntime
var _energy_runtime: IslandEnergyRuntime
var _feature_services: IslandFeatureServices

@onready var spawn_point: Marker3D = $SpawnPoint
@onready var _terrain_visuals: Node3D = $TerrainVisuals
@onready var _scenery_root: Node3D = $Scenery
@onready var _landmark_root: Node3D = $Landmarks
@onready var _resource_nodes_root: Node3D = $ResourceNodes
@onready var _resource_pickups_root: Node3D = $ResourcePickups
@onready var _placed_structures_root: Node3D = $PlacedStructures
@onready var _farm_plots_root: Node3D = $FarmPlots
@onready var _animals_root: Node3D = $Animals
@onready var _farm_utilities_root: Node3D = $FarmUtilities
@onready var _farm_storage_root: Node3D = $FarmStorage
@onready var _energy_visualization_root: Node3D = $EnergyVisualization


func _ready() -> void:
	if definition == null or not definition.is_valid():
		push_error("IslandScene requires a valid IslandDefinition resource.")
		return
	if not _building_catalog.load_default_definitions():
		push_error("IslandScene could not load its validated building definitions.")
		return
	_create_noise_sources()
	_build_terrain()
	if not _placement_validator.configure(self, _building_catalog, _terrain_collision_body):
		push_error("IslandScene could not initialize construction placement validation.")
		return
	_configure_spawn_point()
	_build_wayfinder()
	_build_scenery()
	_build_resource_nodes()
	if not _setup_farm_runtime():
		push_error("IslandScene could not initialize farming and animal runtime services.")
		return
	if not _setup_energy_runtime():
		push_error("IslandScene could not initialize energy, fishing, and automation services.")
		return
	_build_fall_recovery()
	_built = true


func _process(delta: float) -> void:
	if not _built:
		return
	var manager: WorldManager = _get_world_manager()
	if manager == null or manager.get_active_island() != self:
		return
	if is_instance_valid(_farm_runtime):
		_farm_runtime.simulate(delta)
	if is_instance_valid(_energy_runtime):
		_energy_runtime.simulate(delta)
	if is_instance_valid(_feature_services):
		_feature_services.simulate(delta)


func _setup_farm_runtime() -> bool:
	_farm_runtime = IslandFarmRuntime.new()
	_farm_runtime.name = "FarmRuntime"
	add_child(_farm_runtime)
	return _farm_runtime.configure(
		self,
		_terrain_collision_body,
		_farm_plots_root,
		_animals_root,
		_farm_utilities_root,
		_farm_storage_root,
		_building_catalog,
		_placement_validator
	)


func get_farm_runtime() -> IslandFarmRuntime:
	return _farm_runtime if is_instance_valid(_farm_runtime) else null


func _setup_energy_runtime() -> bool:
	var visualizer := EnergyNetworkVisualizer.new()
	visualizer.name = "EnergyNetworkVisualizer"
	_energy_visualization_root.add_child(visualizer)
	_energy_runtime = IslandEnergyRuntime.new()
	_energy_runtime.name = "EnergyRuntime"
	add_child(_energy_runtime)
	if not _energy_runtime.configure(self, _building_catalog, visualizer):
		return false
	_feature_services = IslandFeatureServices.new()
	add_child(_feature_services)
	return _feature_services.configure(self, _building_catalog, _energy_runtime)


func get_energy_runtime() -> IslandEnergyRuntime:
	return _energy_runtime if is_instance_valid(_energy_runtime) else null


func get_fishing_runtime() -> IslandFishingRuntime:
	return _feature_services.fishing_runtime if is_instance_valid(_feature_services) else null


func get_automation_runtime() -> IslandAutomationRuntime:
	return (
		_feature_services.get_automation_runtime() if is_instance_valid(_feature_services) else null
	)


func get_surface_height(x: float, z: float) -> float:
	if definition == null or _height_noise == null or _detail_noise == null:
		return 0.0
	var extents: Vector2 = definition.half_extents
	var radial_distance: float = Vector2(x / extents.x, z / extents.y).length()
	var western_ridge: float = (
		2.35 * exp(-((x + 7.0) * (x + 7.0) / 34.0 + (z + 3.4) * (z + 3.4) / 24.0))
	)
	var eastern_knoll: float = (
		1.42 * exp(-((x - 7.3) * (x - 7.3) / 44.0 + (z - 3.7) * (z - 3.7) / 25.0))
	)
	var north_shelf: float = (
		0.82 * exp(-((x - 0.4) * (x - 0.4) / 27.0 + (z + 10.2) * (z + 10.2) / 18.0))
	)
	var terrace_dip: float = (
		-0.20 * exp(-((x + 0.8) * (x + 0.8) / 20.0 + (z - 1.3) * (z - 1.3) / 17.0))
	)
	var broad_variation: float = _height_noise.get_noise_2d(x, z) * 0.26
	var fine_variation: float = _detail_noise.get_noise_2d(x, z) * 0.075
	var hand_sculpted_height: float = (
		0.84
		+ western_ridge
		+ eastern_knoll
		+ north_shelf
		+ terrace_dip
		+ broad_variation
		+ fine_variation
	)
	var blend: float = clampf((radial_distance - 0.60) / 0.40, 0.0, 1.0)
	return lerpf(hand_sculpted_height, 0.14, blend * blend * (3.0 - 2.0 * blend))


func contains_world_position(world_position: Vector3, radial_limit: float = 1.06) -> bool:
	if definition == null:
		return false
	var local_position: Vector3 = to_local(world_position)
	var normalized_position: Vector2 = Vector2(
		local_position.x / definition.half_extents.x, local_position.z / definition.half_extents.y
	)
	return (
		normalized_position.length() <= radial_limit
		and local_position.y >= -14.0
		and local_position.y <= 18.0
	)


func get_world_spawn_transform() -> Transform3D:
	return spawn_point.global_transform if is_instance_valid(spawn_point) else global_transform


func return_body_to_spawn(body: Node3D) -> void:
	if not is_instance_valid(body) or not is_instance_valid(spawn_point):
		return
	body.global_transform = spawn_point.global_transform
	if body is CharacterBody3D:
		(body as CharacterBody3D).velocity = Vector3.ZERO
	player_returned_to_spawn.emit(definition.island_id)


func _create_noise_sources() -> void:
	_height_noise = FastNoiseLite.new()
	_height_noise.seed = definition.seed
	_height_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_height_noise.frequency = 0.10
	_height_noise.fractal_octaves = 3
	_height_noise.fractal_lacunarity = 2.0
	_height_noise.fractal_gain = 0.48
	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = definition.seed + 7919
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail_noise.frequency = 0.31
	_detail_noise.fractal_octaves = 2
	_detail_noise.fractal_lacunarity = 2.1
	_detail_noise.fractal_gain = 0.42


func _build_terrain() -> void:
	var top_mesh: ArrayMesh = _build_top_mesh()
	var cliff_mesh: ArrayMesh = _build_cliff_mesh()
	var top_instance := MeshInstance3D.new()
	top_instance.name = "HandSculptedMeadow"
	top_instance.mesh = top_mesh
	top_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_terrain_visuals.add_child(top_instance)
	var cliff_instance := MeshInstance3D.new()
	cliff_instance.name = "StratifiedFloatingCliffs"
	cliff_instance.mesh = cliff_mesh
	cliff_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_terrain_visuals.add_child(cliff_instance)
	_terrain_collision_body = StaticBody3D.new()
	_terrain_collision_body.name = "TerrainCollision"
	_terrain_collision_body.collision_layer = 1
	_terrain_collision_body.collision_mask = 0
	add_child(_terrain_collision_body)
	var terrain_shape := ConcavePolygonShape3D.new()
	var collision_faces: PackedVector3Array = top_mesh.get_faces()
	collision_faces.append_array(cliff_mesh.get_faces())
	terrain_shape.set_faces(collision_faces)
	var terrain_collider := CollisionShape3D.new()
	terrain_collider.name = "SurfaceAndCliffShape"
	terrain_collider.shape = terrain_shape
	_terrain_collision_body.add_child(terrain_collider)


func _build_top_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var segments: int = definition.angular_segments
	var rings: int = definition.radial_rings
	vertices.append(Vector3(0.0, get_surface_height(0.0, 0.0), 0.0))
	colors.append(_meadow_color(0.0, 0.0))
	for ring_index in range(1, rings + 1):
		var radial_fraction: float = float(ring_index) / float(rings)
		for segment_index in range(segments):
			var angle: float = TAU * float(segment_index) / float(segments)
			var boundary_scale: float = _boundary_scale(angle)
			var x: float = cos(angle) * definition.half_extents.x * radial_fraction * boundary_scale
			var z: float = sin(angle) * definition.half_extents.y * radial_fraction * boundary_scale
			vertices.append(Vector3(x, get_surface_height(x, z), z))
			colors.append(_meadow_color(x, z))
	for segment_index in range(segments):
		var next_segment: int = (segment_index + 1) % segments
		indices.append_array(PackedInt32Array([0, 1 + segment_index, 1 + next_segment]))
	for ring_index in range(1, rings):
		var inner_start: int = 1 + (ring_index - 1) * segments
		var outer_start: int = 1 + ring_index * segments
		for segment_index in range(segments):
			var next_segment: int = (segment_index + 1) % segments
			var inner_current: int = inner_start + segment_index
			var inner_next: int = inner_start + next_segment
			var outer_current: int = outer_start + segment_index
			var outer_next: int = outer_start + next_segment
			indices.append_array(
				PackedInt32Array(
					[
						inner_current,
						outer_current,
						inner_next,
						inner_next,
						outer_current,
						outer_next
					]
				)
			)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 1.0
	return _create_colored_mesh(vertices, indices, colors, material)


func _build_cliff_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var segments: int = definition.angular_segments
	for level_index in range(CLIFF_LEVELS.size()):
		var level: Vector2 = CLIFF_LEVELS[level_index]
		for segment_index in range(segments):
			var angle: float = TAU * float(segment_index) / float(segments)
			var boundary_scale: float = _boundary_scale(angle)
			var x: float = cos(angle) * definition.half_extents.x * boundary_scale * level.x
			var z: float = sin(angle) * definition.half_extents.y * boundary_scale * level.x
			var y: float = get_surface_height(x, z) + level.y
			vertices.append(Vector3(x, y, z))
			colors.append(CLIFF_PALETTE[level_index])
	for level_index in range(CLIFF_LEVELS.size() - 1):
		var upper_start: int = level_index * segments
		var lower_start: int = (level_index + 1) * segments
		for segment_index in range(segments):
			var next_segment: int = (segment_index + 1) % segments
			var upper_current: int = upper_start + segment_index
			var upper_next: int = upper_start + next_segment
			var lower_current: int = lower_start + segment_index
			var lower_next: int = lower_start + next_segment
			indices.append_array(
				PackedInt32Array(
					[
						upper_current,
						lower_current,
						upper_next,
						upper_next,
						lower_current,
						lower_next
					]
				)
			)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.96
	return _create_colored_mesh(vertices, indices, colors, material)


func _create_colored_mesh(
	vertices: PackedVector3Array,
	indices: PackedInt32Array,
	colors: PackedColorArray,
	material: Material
) -> ArrayMesh:
	var accumulated_normals: Array[Vector3] = []
	accumulated_normals.resize(vertices.size())
	for vertex_index in range(vertices.size()):
		accumulated_normals[vertex_index] = Vector3.ZERO
	for index in range(0, indices.size(), 3):
		var index_a: int = indices[index]
		var index_b: int = indices[index + 1]
		var index_c: int = indices[index + 2]
		var face_normal: Vector3 = (vertices[index_b] - vertices[index_a]).cross(
			vertices[index_c] - vertices[index_a]
		)
		if face_normal.length_squared() <= 0.000001:
			continue
		accumulated_normals[index_a] += face_normal
		accumulated_normals[index_b] += face_normal
		accumulated_normals[index_c] += face_normal
	var normals := PackedVector3Array()
	for normal in accumulated_normals:
		normals.append(normal.normalized() if normal.length_squared() > 0.000001 else Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


func _configure_spawn_point() -> void:
	var x: float = definition.spawn_position.x
	var z: float = definition.spawn_position.y
	spawn_point.position = Vector3(x, get_surface_height(x, z) + 0.12, z)
	spawn_point.name = "PlayerSpawn"


func _build_wayfinder() -> void:
	var wayfinder: Node3D = WAYFINDER_SCENE.instantiate() as Node3D
	if wayfinder == null:
		push_error("The original home-island wayfinder scene could not be instantiated.")
		return
	var x: float = definition.wayfinder_position.x
	var z: float = definition.wayfinder_position.y
	wayfinder.position = Vector3(x, get_surface_height(x, z) + 0.04, z)
	_landmark_root.add_child(wayfinder)


func _build_scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = definition.seed + 104729
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.12
	trunk_mesh.bottom_radius = 0.22
	trunk_mesh.height = 2.0
	trunk_mesh.radial_segments = 7
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.34, 0.23, 0.15, 1.0)
	trunk_material.roughness = 1.0
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 1.0
	canopy_mesh.height = 2.0
	canopy_mesh.radial_segments = 9
	canopy_mesh.rings = 5
	var canopy_material := StandardMaterial3D.new()
	canopy_material.albedo_color = Color(0.23, 0.49, 0.33, 1.0)
	canopy_material.roughness = 1.0
	var canopy_light_material := StandardMaterial3D.new()
	canopy_light_material.albedo_color = Color(0.34, 0.59, 0.37, 1.0)
	canopy_light_material.roughness = 1.0
	var canopy_dark_material := StandardMaterial3D.new()
	canopy_dark_material.albedo_color = Color(0.16, 0.39, 0.30, 1.0)
	canopy_dark_material.roughness = 1.0
	var trunks: Array[Transform3D] = []
	var canopies_main: Array[Transform3D] = []
	var canopies_left: Array[Transform3D] = []
	var canopies_right: Array[Transform3D] = []
	var scenery_collisions := StaticBody3D.new()
	scenery_collisions.name = "TreeAndRockCollision"
	scenery_collisions.collision_layer = 1
	scenery_collisions.collision_mask = 0
	_scenery_root.add_child(scenery_collisions)
	for site_index in range(definition.tree_sites.size()):
		var site: Vector2 = definition.tree_sites[site_index]
		if not _is_inside_surface(site, 0.93):
			continue
		if definition.harvestable_tree_site_indices.has(site_index):
			continue
		var height: float = get_surface_height(site.x, site.y)
		var scale: float = rng.randf_range(0.82, 1.18)
		var yaw: float = rng.randf_range(0.0, TAU)
		var rotation := Basis(Vector3.UP, yaw)
		var tree_origin := Vector3(site.x, height, site.y)
		trunks.append(
			Transform3D(
				rotation.scaled(Vector3(0.86 * scale, 1.52 * scale, 0.86 * scale)),
				tree_origin + Vector3.UP * 1.52 * scale
			)
		)
		canopies_main.append(
			Transform3D(
				rotation.scaled(Vector3(1.05 * scale, 0.79 * scale, 0.96 * scale)),
				tree_origin + rotation * Vector3(0.0, 3.25 * scale, 0.0)
			)
		)
		canopies_left.append(
			Transform3D(
				rotation.scaled(Vector3(0.72 * scale, 0.61 * scale, 0.70 * scale)),
				tree_origin + rotation * Vector3(-0.60 * scale, 2.95 * scale, 0.10 * scale)
			)
		)
		canopies_right.append(
			Transform3D(
				rotation.scaled(Vector3(0.75 * scale, 0.63 * scale, 0.72 * scale)),
				tree_origin + rotation * Vector3(0.56 * scale, 2.88 * scale, -0.12 * scale)
			)
		)
		var trunk_collision := CollisionShape3D.new()
		trunk_collision.name = "TreeTrunkCollision"
		var trunk_shape := CapsuleShape3D.new()
		trunk_shape.radius = 0.20 * scale
		trunk_shape.height = 3.05 * scale
		trunk_collision.shape = trunk_shape
		trunk_collision.position = tree_origin + Vector3.UP * 1.52 * scale
		scenery_collisions.add_child(trunk_collision)
	_add_multimesh_batch("TreeTrunks", trunk_mesh, trunks, trunk_material, 72.0, true)
	_add_multimesh_batch("TreeCanopies", canopy_mesh, canopies_main, canopy_material, 72.0, true)
	_add_multimesh_batch(
		"TreeCanopyLight", canopy_mesh, canopies_left, canopy_light_material, 72.0, true
	)
	_add_multimesh_batch(
		"TreeCanopyShade", canopy_mesh, canopies_right, canopy_dark_material, 72.0, true
	)
	_build_rocks(rng, scenery_collisions)
	IslandGroundCover.build(self, rng)


func _build_rocks(rng: RandomNumberGenerator, collision_body: StaticBody3D) -> void:
	var rock_mesh := SphereMesh.new()
	rock_mesh.radius = 1.0
	rock_mesh.height = 1.55
	rock_mesh.radial_segments = 7
	rock_mesh.rings = 4
	var rock_material := StandardMaterial3D.new()
	rock_material.albedo_color = Color(0.38, 0.40, 0.37, 1.0)
	rock_material.roughness = 1.0
	var transforms: Array[Transform3D] = []
	for site_index in range(definition.rock_sites.size()):
		var site: Vector2 = definition.rock_sites[site_index]
		if not _is_inside_surface(site, 0.96):
			continue
		if definition.harvestable_rock_site_indices.has(site_index):
			continue
		var height: float = get_surface_height(site.x, site.y)
		var scale: float = rng.randf_range(0.62, 1.22)
		var yaw: float = rng.randf_range(0.0, TAU)
		var x_scale: float = rng.randf_range(0.85, 1.25) * scale
		var z_scale: float = rng.randf_range(0.82, 1.18) * scale
		var y_scale: float = rng.randf_range(0.54, 0.86) * scale
		transforms.append(
			Transform3D(
				Basis(Vector3.UP, yaw).scaled(Vector3(x_scale, y_scale, z_scale)),
				Vector3(site.x, height + 0.40 * y_scale, site.y)
			)
		)
		var rock_collision := CollisionShape3D.new()
		rock_collision.name = "RockCollision"
		var rock_shape := BoxShape3D.new()
		rock_shape.size = Vector3(1.35 * x_scale, 0.82 * y_scale, 1.25 * z_scale)
		rock_collision.shape = rock_shape
		rock_collision.position = Vector3(site.x, height + 0.30 * y_scale, site.y)
		rock_collision.rotation.y = yaw
		collision_body.add_child(rock_collision)
	_add_multimesh_batch("IslandBoulders", rock_mesh, transforms, rock_material, 90.0, true)


func _build_resource_nodes() -> void:
	for site_index in definition.harvestable_tree_site_indices:
		_add_resource_node(
			CANOPY_TREE_DEFINITION,
			StringName("%s.resource.tree.%02d" % [definition.island_id, site_index]),
			definition.tree_sites[site_index]
		)
	for site_index in definition.harvestable_rock_site_indices:
		_add_resource_node(
			RIVERSTONE_DEFINITION,
			StringName("%s.resource.stone.%02d" % [definition.island_id, site_index]),
			definition.rock_sites[site_index]
		)
	for site_index in range(definition.plant_fiber_sites.size()):
		_add_resource_node(
			SUNFERN_DEFINITION,
			StringName("%s.resource.fern.%02d" % [definition.island_id, site_index]),
			definition.plant_fiber_sites[site_index]
		)


func _add_resource_node(
	resource_definition: ResourceNodeDefinition, resource_instance_id: StringName, site: Vector2
) -> void:
	if not _is_inside_surface(site, 0.96):
		push_warning(
			"Ignoring a resource site outside the island surface: %s" % resource_instance_id
		)
		return
	var resource_node := HarvestableResourceNode.new()
	if not resource_node.configure(resource_definition, resource_instance_id):
		push_error("Could not configure resource node: %s" % resource_instance_id)
		return
	resource_node.position = Vector3(site.x, get_surface_height(site.x, site.y), site.y)
	_resource_nodes_root.add_child(resource_node)
	_resource_nodes[resource_instance_id] = resource_node


func get_resource_nodes() -> Array[HarvestableResourceNode]:
	var ids: Array[String] = []
	for resource_id in _resource_nodes.keys():
		ids.append(str(resource_id))
	ids.sort()
	var result: Array[HarvestableResourceNode] = []
	for resource_id in ids:
		var node: HarvestableResourceNode = _resource_nodes[StringName(resource_id)]
		if is_instance_valid(node):
			result.append(node)
	return result


func get_resource_pickups() -> Array[ResourcePickup]:
	var ids: Array[String] = []
	for pickup_id in _resource_pickups.keys():
		ids.append(str(pickup_id))
	ids.sort()
	var result: Array[ResourcePickup] = []
	for pickup_id in ids:
		var pickup: ResourcePickup = _resource_pickups[StringName(pickup_id)]
		if is_instance_valid(pickup):
			result.append(pickup)
	return result


func spawn_resource_pickup(
	pickup_id: StringName, item_id: StringName, quantity: int, world_position: Vector3
) -> Dictionary:
	if str(pickup_id).strip_edges().is_empty() or str(item_id).strip_edges().is_empty():
		return {"ok": false, "error": "Pickup and item IDs must not be empty."}
	if quantity < 1 or _resource_pickups.has(pickup_id):
		return {"ok": false, "error": "Pickup quantity or stable ID is invalid or duplicated."}
	if not contains_world_position(world_position, 1.08):
		return {"ok": false, "error": "Pickup position is outside its owning island."}
	var inventory: InventorySystem = _get_player_inventory()
	var item_definition: ItemDefinition = (
		inventory.get_definition(item_id) if inventory != null else null
	)
	if item_definition == null or quantity > item_definition.max_stack_size:
		return {"ok": false, "error": "Pickup item is not registered or exceeds its stack limit."}
	var pickup := ResourcePickup.new()
	if not pickup.configure(pickup_id, item_id, quantity):
		return {"ok": false, "error": "Pickup could not be initialized."}
	pickup.position = to_local(world_position)
	_resource_pickups_root.add_child(pickup)
	_resource_pickups[pickup_id] = pickup
	return {"ok": true, "pickup_id": pickup_id}


func remove_resource_pickup(pickup: ResourcePickup) -> bool:
	if not is_instance_valid(pickup) or not _resource_pickups.has(pickup.pickup_id):
		return false
	if _resource_pickups[pickup.pickup_id] != pickup:
		return false
	_resource_pickups.erase(pickup.pickup_id)
	pickup.queue_free()
	return true


func get_placed_structures() -> Array[PlacedStructure]:
	var ids: Array[String] = []
	for structure_id in _placed_structures.keys():
		ids.append(str(structure_id))
	ids.sort()
	var result: Array[PlacedStructure] = []
	for structure_id in ids:
		var structure: PlacedStructure = _placed_structures[StringName(structure_id)]
		if is_instance_valid(structure):
			result.append(structure)
	return result


func get_placed_structure(structure_id: StringName) -> PlacedStructure:
	return _placed_structures.get(structure_id) as PlacedStructure


func can_place_structure(
	building: BuildingDefinition,
	local_position: Vector3,
	rotation_steps: int,
	ignore_structure_id: StringName = &"",
	ignore_existing_structures: bool = false
) -> Dictionary:
	return _placement_validator.can_place_structure(
		building,
		local_position,
		rotation_steps,
		get_placed_structures(),
		ignore_structure_id,
		ignore_existing_structures
	)


func allocate_structure_id() -> StringName:
	while _next_structure_ordinal < 9000000000000000:
		var candidate: StringName = StringName(
			"%s.structure.%06d" % [str(definition.island_id), _next_structure_ordinal]
		)
		_next_structure_ordinal += 1
		if not _placed_structures.has(candidate):
			return candidate
	return &""


func place_structure(
	building_id: StringName,
	structure_id: StringName,
	local_position: Vector3,
	rotation_steps: int,
	placement_mode: StringName
) -> Dictionary:
	var building: BuildingDefinition = _building_catalog.get_definition(building_id)
	if building == null or not _placement_validator.is_structure_id_valid(str(structure_id)):
		return {"ok": false, "error": "Building or stable structure ID is invalid."}
	if _placed_structures.has(structure_id):
		return {"ok": false, "error": "Stable structure ID is duplicated."}
	if placement_mode not in [&"free", &"grid"]:
		return {"ok": false, "error": "Placement mode is invalid."}
	var validation: Dictionary = can_place_structure(building, local_position, rotation_steps)
	if not bool(validation.get("ok", false)):
		return validation
	var structure := PlacedStructure.new()
	if not structure.configure(building, structure_id, rotation_steps, placement_mode):
		return {"ok": false, "error": "Structure could not be initialized."}
	structure.position = local_position
	structure.rotation.y = float(rotation_steps) * PI * 0.5
	_placed_structures_root.add_child(structure)
	_placed_structures[structure_id] = structure
	_next_structure_ordinal = maxi(
		_next_structure_ordinal,
		int(str(structure_id).trim_prefix("%s.structure." % str(definition.island_id))) + 1
	)
	if is_instance_valid(_energy_runtime):
		_energy_runtime.refresh_network_state()
	if is_instance_valid(_feature_services):
		_feature_services.refresh_structures()
	runtime_state_changed.emit()
	return {"ok": true, "structure_id": structure_id, "structure": structure}


func remove_placed_structure(structure_id: StringName) -> Dictionary:
	var structure: PlacedStructure = _placed_structures.get(structure_id) as PlacedStructure
	if not is_instance_valid(structure):
		return {"ok": false, "error": "Placed structure was not found."}
	var automation_runtime: IslandAutomationRuntime = get_automation_runtime()
	if is_instance_valid(automation_runtime):
		var automation_check: Dictionary = automation_runtime.can_remove_structure(structure_id)
		if not bool(automation_check.get("ok", false)):
			return automation_check
	var serialized_state: Dictionary = structure.serialize_state()
	_placed_structures.erase(structure_id)
	structure.queue_free()
	if is_instance_valid(_energy_runtime):
		_energy_runtime.refresh_network_state()
	if is_instance_valid(_feature_services):
		_feature_services.refresh_structures()
	runtime_state_changed.emit()
	return {"ok": true, "state": serialized_state}


func mark_runtime_state_changed() -> void:
	runtime_state_changed.emit()


func reset_runtime_state() -> void:
	for resource_node in get_resource_nodes():
		resource_node.reset_to_initial_state()
	for pickup in get_resource_pickups():
		remove_resource_pickup(pickup)
	_clear_placed_structures()
	_next_structure_ordinal = 1
	if is_instance_valid(_farm_runtime):
		_farm_runtime.reset_runtime_state(true)
	if is_instance_valid(_energy_runtime):
		_energy_runtime.reset_runtime_state()
	if is_instance_valid(_feature_services):
		_feature_services.reset_runtime_state()


func serialize_runtime_state() -> Dictionary:
	var resource_states: Array[Dictionary] = []
	for resource_node in get_resource_nodes():
		resource_states.append(resource_node.serialize_state())
	var pickup_states: Array[Dictionary] = []
	for pickup in get_resource_pickups():
		pickup_states.append(pickup.serialize_state())
	var structure_states: Array[Dictionary] = []
	for structure in get_placed_structures():
		structure_states.append(structure.serialize_state())
	var state: Dictionary = {
		"schema_version": RUNTIME_STATE_VERSION,
		"island_id": str(definition.island_id),
		"resources": resource_states,
		"pickups": pickup_states,
		"structures": structure_states,
		"next_structure_ordinal": _next_structure_ordinal,
	}
	if is_instance_valid(_farm_runtime):
		state.merge(_farm_runtime.serialize_state(), true)
	if is_instance_valid(_energy_runtime):
		state["energy"] = _energy_runtime.serialize_state()
	if is_instance_valid(_feature_services):
		state.merge(_feature_services.serialize_state(), true)
	return state


func can_restore_runtime_state(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	var raw_schema: Variant = state.get("schema_version", null)
	var raw_island_id: Variant = state.get("island_id", null)
	var raw_resources: Variant = state.get("resources", null)
	var raw_pickups: Variant = state.get("pickups", null)
	if (
		not RuntimeValueValidator.is_integer(raw_schema)
		or int(raw_schema) != RUNTIME_STATE_VERSION
		or typeof(raw_island_id) != TYPE_STRING
		or StringName(raw_island_id) != definition.island_id
		or not raw_resources is Array
		or raw_resources.size() != _resource_nodes.size()
		or not raw_pickups is Array
	):
		return false
	var seen_resources: Dictionary = {}
	for resource_state in raw_resources:
		if not resource_state is Dictionary:
			return false
		var raw_node_id: Variant = resource_state.get("node_id", null)
		if typeof(raw_node_id) != TYPE_STRING:
			return false
		var node_id: StringName = StringName(raw_node_id)
		if not _resource_nodes.has(node_id) or seen_resources.has(node_id):
			return false
		var resource_node: HarvestableResourceNode = _resource_nodes[node_id]
		if not resource_node.can_restore_state(resource_state):
			return false
		seen_resources[node_id] = true
	if seen_resources.size() != _resource_nodes.size():
		return false
	var seen_pickups: Dictionary = {}
	var inventory: InventorySystem = _get_player_inventory()
	if not raw_pickups.is_empty() and inventory == null:
		return false
	for pickup_state in raw_pickups:
		if not pickup_state is Dictionary:
			return false
		var raw_pickup_id: Variant = pickup_state.get("pickup_id", null)
		var raw_item_id: Variant = pickup_state.get("item_id", null)
		var raw_quantity: Variant = pickup_state.get("quantity", null)
		var raw_position: Variant = pickup_state.get("position", null)
		if (
			typeof(raw_pickup_id) != TYPE_STRING
			or str(raw_pickup_id).strip_edges().is_empty()
			or seen_pickups.has(raw_pickup_id)
			or typeof(raw_item_id) != TYPE_STRING
			or not RuntimeValueValidator.is_integer(raw_quantity)
			or int(raw_quantity) < 1
			or not raw_position is Array
			or raw_position.size() != 3
		):
			return false
		var item_definition: ItemDefinition = inventory.get_definition(StringName(raw_item_id))
		if item_definition == null or int(raw_quantity) > item_definition.max_stack_size:
			return false
		if (
			not RuntimeValueValidator.is_number(raw_position[0])
			or not RuntimeValueValidator.is_number(raw_position[1])
			or not RuntimeValueValidator.is_number(raw_position[2])
		):
			return false
		var local_position := Vector3(
			float(raw_position[0]), float(raw_position[1]), float(raw_position[2])
		)
		if not contains_world_position(to_global(local_position), 1.08):
			return false
		seen_pickups[raw_pickup_id] = true

	var raw_structures: Variant = state.get("structures", [])
	var raw_next_structure_ordinal: Variant = state.get("next_structure_ordinal", 1)
	if (
		not raw_structures is Array
		or not RuntimeValueValidator.is_integer(raw_next_structure_ordinal)
		or int(raw_next_structure_ordinal) < 1
		or int(raw_next_structure_ordinal) > 9000000000000000
		or not _placement_validator.validate_structure_states(
			raw_structures, int(raw_next_structure_ordinal)
		)
		or not is_instance_valid(_energy_runtime)
		or not _energy_runtime.can_restore_state(state, raw_structures)
		or not is_instance_valid(_feature_services)
		or not _feature_services.can_restore_state(state, raw_structures)
	):
		return false

	return is_instance_valid(_farm_runtime) and _farm_runtime.can_restore_state(state)


func restore_runtime_state(state: Dictionary) -> bool:
	if not can_restore_runtime_state(state):
		return false
	for resource_state in state["resources"]:
		var node_id: StringName = StringName(resource_state["node_id"])
		var resource_node: HarvestableResourceNode = _resource_nodes[node_id]
		if not resource_node.restore_state(resource_state):
			return false
	for pickup in get_resource_pickups():
		_resource_pickups.erase(pickup.pickup_id)
		pickup.queue_free()
	for pickup_state in state["pickups"]:
		var pickup := ResourcePickup.new()
		var pickup_id: StringName = StringName(pickup_state["pickup_id"])
		var item_id: StringName = StringName(pickup_state["item_id"])
		var quantity: int = int(pickup_state["quantity"])
		var position_data: Array = pickup_state["position"]
		var local_position := Vector3(
			float(position_data[0]), float(position_data[1]), float(position_data[2])
		)
		if not pickup.configure(pickup_id, item_id, quantity):
			return false
		pickup.position = local_position
		_resource_pickups_root.add_child(pickup)
		_resource_pickups[pickup_id] = pickup
	_clear_placed_structures()
	if is_instance_valid(_feature_services):
		_feature_services.reset_runtime_state()
	_next_structure_ordinal = int(state.get("next_structure_ordinal", 1))
	for structure_state in state.get("structures", []):
		_spawn_structure_from_state(structure_state)
	if not is_instance_valid(_farm_runtime) or not _farm_runtime.restore_state(state):
		return false
	if not is_instance_valid(_energy_runtime) or not _energy_runtime.restore_state(state):
		return false
	return is_instance_valid(_feature_services) and _feature_services.restore_state(state)


func _clear_placed_structures() -> void:
	for structure in _placed_structures.values():
		if is_instance_valid(structure):
			(structure as PlacedStructure).queue_free()
	_placed_structures.clear()


func _spawn_structure_from_state(state: Dictionary) -> void:
	var building_id: StringName = StringName(state["building_id"])
	var structure_id: StringName = StringName(state["structure_id"])
	var building: BuildingDefinition = _building_catalog.get_definition(building_id)
	var position_data: Array = state["position"]
	var local_position := Vector3(
		float(position_data[0]), float(position_data[1]), float(position_data[2])
	)
	var structure := PlacedStructure.new()
	structure.configure(
		building, structure_id, int(state["rotation_steps"]), StringName(state["placement_mode"])
	)
	structure.position = local_position
	structure.rotation.y = float(structure.rotation_steps) * PI * 0.5
	_placed_structures_root.add_child(structure)
	_placed_structures[structure_id] = structure


func _get_player_inventory() -> InventorySystem:
	var player: Node = get_tree().get_first_node_in_group("player_character")
	return player.get_node_or_null("Inventory") as InventorySystem if player != null else null


func _get_world_manager() -> WorldManager:
	var ancestor: Node = get_parent()
	while ancestor != null and not ancestor is WorldManager:
		ancestor = ancestor.get_parent()
	return ancestor as WorldManager


func _add_multimesh_batch(
	node_name: String,
	mesh: Mesh,
	transforms: Array[Transform3D],
	material: Material,
	visible_distance: float,
	cast_shadows: bool
) -> void:
	if transforms.is_empty():
		return
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		multimesh.set_instance_transform(index, transforms[index])
	var batch := MultiMeshInstance3D.new()
	batch.name = node_name
	batch.multimesh = multimesh
	batch.material_override = material
	batch.visibility_range_end = visible_distance
	batch.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	if node_name.contains("Tree") or node_name.contains("Meadow"):
		batch.add_to_group("quality_foliage")
	_scenery_root.add_child(batch)


func _build_fall_recovery() -> void:
	var recovery_area := Area3D.new()
	recovery_area.name = "FallRecoveryBoundary"
	recovery_area.collision_layer = 0
	recovery_area.collision_mask = 2
	recovery_area.monitoring = true
	recovery_area.monitorable = false
	recovery_area.position = Vector3(0.0, -22.0, 0.0)
	var recovery_shape := CollisionShape3D.new()
	recovery_shape.name = "RecoveryVolume"
	var box := BoxShape3D.new()
	box.size = Vector3(definition.half_extents.x * 4.0, 4.0, definition.half_extents.y * 4.0)
	recovery_shape.shape = box
	recovery_area.add_child(recovery_shape)
	recovery_area.body_entered.connect(_on_fall_recovery_body_entered)
	add_child(recovery_area)


func _on_fall_recovery_body_entered(body: Node3D) -> void:
	if body.is_in_group("player_character"):
		return_body_to_spawn(body)


func _meadow_color(x: float, z: float) -> Color:
	var shade: float = _detail_noise.get_noise_2d(x * 1.4, z * 1.4) * 0.045
	var ridge_light: float = clampf((get_surface_height(x, z) - 0.6) * 0.025, 0.0, 0.055)
	return Color(0.23 + shade, 0.43 + shade + ridge_light, 0.28 + shade, 1.0)


func _boundary_scale(angle: float) -> float:
	var sample_x: float = cos(angle) * 7.0 + float(definition.seed % 97)
	var sample_z: float = sin(angle) * 7.0 - float(definition.seed % 53)
	return 1.0 + _height_noise.get_noise_2d(sample_x, sample_z) * 0.055


func _is_inside_surface(point: Vector2, radial_limit: float) -> bool:
	var extents: Vector2 = definition.half_extents
	return Vector2(point.x / extents.x, point.y / extents.y).length() < radial_limit


func _is_reserved_for_landmark(point: Vector2) -> bool:
	if point.distance_to(definition.spawn_position) < 3.8:
		return true
	if point.distance_to(definition.wayfinder_position) < 4.3:
		return true
	for site in definition.tree_sites:
		if point.distance_to(site) < 1.9:
			return true
	for site in definition.rock_sites:
		if point.distance_to(site) < 1.35:
			return true
	return false
