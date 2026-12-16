class_name FarmPlot
extends Interactable

const FARM_PLOT_STATE_VERSION: int = 1
const STAGE_EMPTY: StringName = &"empty"
const STAGE_SEED: StringName = &"seed"
const STAGE_GROWING: StringName = &"growing"
const STAGE_MATURE: StringName = &"mature"
const STAGE_HARVESTED: StringName = &"harvested"

@export var plot_id: StringName = &""
@export var soil_id: StringName = &""
@export var crop_id: StringName = &""

var growth_progress: float = 0.0
var moisture: float = 0.0
var health: float = 100.0
var harvest_ordinal: int = 1
var was_harvested: bool = false

var _island: IslandScene
var _farm_runtime: IslandFarmRuntime
var _catalog: FarmingCatalog
var _plot_visual: Node3D
var _crop_visual: Node3D
var _interaction_area: Area3D


func configure(
	stable_plot_id: StringName,
	soil_type_id: StringName,
	island: IslandScene,
	catalog: FarmingCatalog,
	local_position: Vector3
) -> bool:
	var farm_runtime: IslandFarmRuntime = island.get_farm_runtime() if island != null else null
	if (
		str(stable_plot_id).strip_edges().is_empty()
		or island == null
		or farm_runtime == null
		or catalog == null
		or catalog.get_soil(soil_type_id) == null
		or not farm_runtime.is_farm_plot_surface_valid(local_position)
	):
		return false
	plot_id = stable_plot_id
	soil_id = soil_type_id
	_island = island
	_farm_runtime = farm_runtime
	_catalog = catalog
	position = local_position
	return true


func _ready() -> void:
	add_to_group("farm_plots")
	if (
		str(plot_id).is_empty()
		or str(soil_id).is_empty()
		or not is_instance_valid(_island)
		or not is_instance_valid(_farm_runtime)
		or not is_instance_valid(_catalog)
	):
		push_error("FarmPlot requires a stable ID, soil definition, island, and catalog.")
		return
	_build_plot_visual()
	_refresh_crop_visual()


func is_interaction_available(actor: Node) -> bool:
	return (
		is_instance_valid(actor)
		and actor.get_node_or_null("Inventory") is InventorySystem
		and is_instance_valid(_island)
	)


func get_interaction_prompt(_actor: Node) -> String:
	if is_harvestable():
		var crop: CropDefinition = get_crop_definition()
		return "Harvest %s" % crop.display_name if crop != null else "Harvest crop"
	var crop: CropDefinition = get_crop_definition()
	if crop == null:
		return "Inspect prepared soil"
	return "%s · %d%% grown" % [crop.display_name, roundi(growth_progress * 100.0)]


func perform_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return {"ok": false, "error": "This farm plot is unavailable."}
	if is_harvestable():
		return harvest_crop()
	var crop: CropDefinition = get_crop_definition()
	var message: String
	if crop == null:
		message = "Prepared soil · select a crop in the Farm panel."
	else:
		message = (
			"%s · %s · %d%% grown · %d%% moisture"
			% [
				crop.display_name,
				get_stage_name().capitalize(),
				roundi(growth_progress * 100.0),
				roundi(moisture * 100.0),
			]
		)
	return {"ok": true, "plot_id": str(plot_id), "feedback": message}


func get_crop_definition() -> CropDefinition:
	return _catalog.get_crop(crop_id) if is_instance_valid(_catalog) else null


func get_soil_definition() -> SoilDefinition:
	return _catalog.get_soil(soil_id) if is_instance_valid(_catalog) else null


func get_stage_name() -> StringName:
	if crop_id == &"":
		return STAGE_HARVESTED if was_harvested else STAGE_EMPTY
	if growth_progress <= 0.03:
		return STAGE_SEED
	if growth_progress < 1.0:
		return STAGE_GROWING
	return STAGE_MATURE


func is_harvestable() -> bool:
	return crop_id != &"" and growth_progress >= 1.0


func can_plant(crop: CropDefinition, conditions: Dictionary) -> Dictionary:
	if crop == null or not crop.is_valid() or _catalog.get_crop(crop.crop_id) == null:
		return _failure("Crop definition is unknown or invalid.")
	if crop_id != &"":
		return _failure("Remove the existing crop before planting another.")
	if not _conditions_support_crop(crop, conditions):
		return _failure("This crop is not compatible with the selected soil or local conditions.")
	return {"ok": true}


func plant_crop(crop: CropDefinition, conditions: Dictionary) -> Dictionary:
	var check: Dictionary = can_plant(crop, conditions)
	if not bool(check.get("ok", false)):
		return check
	crop_id = crop.crop_id
	growth_progress = 0.0
	health = 100.0
	was_harvested = false
	_refresh_crop_visual()
	_island.mark_runtime_state_changed()
	return {"ok": true, "plot_id": str(plot_id), "crop_id": str(crop_id)}


func can_water() -> bool:
	return _catalog.get_soil(soil_id) != null and moisture < 0.98


func apply_water(mark_state_changed: bool = true) -> Dictionary:
	if not can_water():
		return _failure("This plot is already well watered or unavailable.")
	moisture = 1.0
	if mark_state_changed:
		_island.mark_runtime_state_changed()
	return {"ok": true, "moisture": moisture}


func remove_crop() -> Dictionary:
	if crop_id == &"":
		return _failure("There is no planted crop to remove.")
	var removed_crop_id: StringName = crop_id
	crop_id = &""
	growth_progress = 0.0
	health = 100.0
	was_harvested = false
	_refresh_crop_visual()
	_island.mark_runtime_state_changed()
	return {"ok": true, "crop_id": removed_crop_id}


func harvest_crop() -> Dictionary:
	if not is_harvestable():
		return _failure("The crop is not mature yet.")
	var crop: CropDefinition = get_crop_definition()
	if crop == null:
		return _failure("The crop definition is unavailable.")
	var pickup_id: StringName = StringName("%s.harvest.%06d" % [str(plot_id), harvest_ordinal])
	var pickup_position: Vector3 = global_position + Vector3(0.0, 0.95, 0.0)
	var pickup_result: Dictionary = _island.spawn_resource_pickup(
		pickup_id, crop.harvest_item_id, crop.harvest_quantity, pickup_position
	)
	if not bool(pickup_result.get("ok", false)):
		return _failure(str(pickup_result.get("error", "Harvest output could not be preserved.")))
	var harvested_crop_id: StringName = crop_id
	harvest_ordinal += 1
	crop_id = &""
	growth_progress = 0.0
	health = 100.0
	was_harvested = true
	_refresh_crop_visual()
	_island.mark_runtime_state_changed()
	return {
		"ok": true,
		"plot_id": str(plot_id),
		"crop_id": str(harvested_crop_id),
		"pickup_id": str(pickup_id),
		"item_id": str(crop.harvest_item_id),
		"quantity": crop.harvest_quantity,
		"feedback":
		(
			"%s harvested. Collect the produce nearby; it remains in the world if your pack is full."
			% crop.display_name
		),
	}


func advance_time(seconds: float, conditions: Dictionary) -> bool:
	if not is_finite(seconds) or seconds <= 0.0:
		return false
	var soil: SoilDefinition = get_soil_definition()
	if soil == null:
		return false
	var previous_stage: StringName = get_stage_name()
	var previous_moisture: float = moisture
	var previous_health: float = health
	var previous_growth: float = growth_progress
	moisture = maxf(0.0, moisture - seconds * 0.006 / soil.water_retention_multiplier)
	var crop: CropDefinition = get_crop_definition()
	if crop != null and not is_harvestable():
		var compatible: bool = _conditions_support_crop(crop, conditions)
		if compatible and moisture >= crop.minimum_moisture:
			health = minf(100.0, health + seconds * 0.22)
			if health >= crop.minimum_health_for_growth:
				growth_progress = minf(
					1.0, growth_progress + seconds * soil.fertility_multiplier / crop.growth_seconds
				)
		else:
			health = maxf(0.0, health - seconds * 0.012)
	var changed: bool = (
		absf(moisture - previous_moisture) > 0.0001
		or absf(health - previous_health) > 0.0001
		or absf(growth_progress - previous_growth) > 0.0001
	)
	if get_stage_name() != previous_stage:
		_refresh_crop_visual()
	return changed


func get_growth_conditions() -> Dictionary:
	return _farm_runtime.get_crop_conditions(position) if is_instance_valid(_island) else {}


func serialize_state() -> Dictionary:
	return {
		"schema_version": FARM_PLOT_STATE_VERSION,
		"plot_id": str(plot_id),
		"soil_id": str(soil_id),
		"position": [position.x, position.y, position.z],
		"crop_id": str(crop_id),
		"growth_progress": growth_progress,
		"moisture": moisture,
		"health": health,
		"harvest_ordinal": harvest_ordinal,
		"was_harvested": was_harvested,
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary or state.size() != 10:
		return false
	var raw_position: Variant = state.get("position", null)
	var raw_growth: Variant = state.get("growth_progress", null)
	var raw_moisture: Variant = state.get("moisture", null)
	var raw_health: Variant = state.get("health", null)
	var raw_ordinal: Variant = state.get("harvest_ordinal", null)
	var raw_harvested: Variant = state.get("was_harvested", null)
	if (
		not _is_integer_number(state.get("schema_version", null))
		or int(state["schema_version"]) != FARM_PLOT_STATE_VERSION
		or typeof(state.get("plot_id", null)) != TYPE_STRING
		or StringName(state["plot_id"]) != plot_id
		or typeof(state.get("soil_id", null)) != TYPE_STRING
		or StringName(state["soil_id"]) != soil_id
		or typeof(state.get("crop_id", null)) != TYPE_STRING
		or (
			StringName(state["crop_id"]) != &""
			and _catalog.get_crop(StringName(state["crop_id"])) == null
		)
		or not raw_position is Array
		or raw_position.size() != 3
		or not _is_number(raw_position[0])
		or not _is_number(raw_position[1])
		or not _is_number(raw_position[2])
		or not _is_number(raw_growth)
		or not _is_number(raw_moisture)
		or not _is_number(raw_health)
		or not _is_integer_number(raw_ordinal)
		or not (raw_harvested is bool)
	):
		return false
	var candidate_position := Vector3(
		float(raw_position[0]), float(raw_position[1]), float(raw_position[2])
	)
	var restored_crop_id: StringName = StringName(state["crop_id"])
	if restored_crop_id != &"":
		var restored_crop: CropDefinition = _catalog.get_crop(restored_crop_id)
		if restored_crop == null or not restored_crop.soil_ids.has(str(soil_id)):
			return false
	return (
		_farm_runtime.is_farm_plot_surface_valid(candidate_position)
		and candidate_position.distance_to(position) <= 0.001
		and float(raw_growth) >= 0.0
		and float(raw_growth) <= 1.0
		and float(raw_moisture) >= 0.0
		and float(raw_moisture) <= 1.0
		and float(raw_health) >= 0.0
		and float(raw_health) <= 100.0
		and int(raw_ordinal) >= 1
		and int(raw_ordinal) <= 9000000000000000
		and (StringName(state["crop_id"]) != &"" or float(raw_growth) == 0.0)
		and (not bool(raw_harvested) or StringName(state["crop_id"]) == &"")
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	crop_id = StringName(state["crop_id"])
	growth_progress = float(state["growth_progress"])
	moisture = float(state["moisture"])
	health = float(state["health"])
	harvest_ordinal = int(state["harvest_ordinal"])
	was_harvested = bool(state["was_harvested"])
	_refresh_crop_visual()
	return true


func _conditions_support_crop(crop: CropDefinition, conditions: Dictionary) -> bool:
	if crop == null:
		return false
	var soil: SoilDefinition = get_soil_definition()
	if soil == null or not crop.soil_ids.has(str(soil.soil_id)):
		return false
	var environment_id: Variant = conditions.get("environment_id", "")
	var sunlight: Variant = conditions.get("sunlight", null)
	var temperature: Variant = conditions.get("temperature_c", null)
	if typeof(environment_id) != TYPE_STRING and typeof(environment_id) != TYPE_STRING_NAME:
		return false
	if typeof(sunlight) != TYPE_FLOAT and typeof(sunlight) != TYPE_INT:
		return false
	if typeof(temperature) != TYPE_FLOAT and typeof(temperature) != TYPE_INT:
		return false
	return (
		crop.environment_ids.has(str(environment_id))
		and is_finite(float(sunlight))
		and float(sunlight) >= crop.minimum_sunlight
		and float(sunlight) <= crop.maximum_sunlight
		and is_finite(float(temperature))
		and float(temperature) >= crop.minimum_temperature_c
		and float(temperature) <= crop.maximum_temperature_c
	)


func _build_plot_visual() -> void:
	_plot_visual = Node3D.new()
	_plot_visual.name = "SoilAndCropVisual"
	add_child(_plot_visual)
	var soil_material := StandardMaterial3D.new()
	soil_material.albedo_color = (
		Color(0.32, 0.22, 0.14, 1.0)
		if str(soil_id) == "solarworld.soil.canopy_loam"
		else Color(0.43, 0.29, 0.18, 1.0)
	)
	soil_material.roughness = 1.0
	var soil_mesh := BoxMesh.new()
	soil_mesh.size = Vector3(1.8, 0.12, 1.8)
	_add_mesh("PreparedSoil", soil_mesh, soil_material, Vector3(0.0, 0.065, 0.0))
	var furrow_material := StandardMaterial3D.new()
	furrow_material.albedo_color = Color(0.22, 0.15, 0.10, 1.0)
	furrow_material.roughness = 1.0
	var furrow_mesh := BoxMesh.new()
	furrow_mesh.size = Vector3(1.5, 0.03, 0.055)
	for row_index in range(3):
		var z: float = -0.48 + float(row_index) * 0.48
		_add_mesh("SoilFurrow%d" % row_index, furrow_mesh, furrow_material, Vector3(0.0, 0.14, z))
	_crop_visual = Node3D.new()
	_crop_visual.name = "CropVisual"
	_plot_visual.add_child(_crop_visual)
	_interaction_area = Area3D.new()
	_interaction_area.name = "FarmPlotInteractionArea"
	_interaction_area.collision_layer = 1
	_interaction_area.collision_mask = 0
	_interaction_area.monitoring = false
	_interaction_area.monitorable = true
	_interaction_area.position.y = 0.55
	add_child(_interaction_area)
	var interaction_shape := CollisionShape3D.new()
	interaction_shape.name = "FarmPlotInteractionShape"
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.92
	cylinder.height = 1.15
	interaction_shape.shape = cylinder
	_interaction_area.add_child(interaction_shape)


func _refresh_crop_visual() -> void:
	if not is_instance_valid(_crop_visual):
		return
	for child in _crop_visual.get_children():
		child.queue_free()
	var crop: CropDefinition = get_crop_definition()
	if crop == null:
		return
	var stage: StringName = get_stage_name()
	if stage == STAGE_SEED:
		var seed_mesh := SphereMesh.new()
		seed_mesh.radius = 0.11
		seed_mesh.height = 0.12
		seed_mesh.radial_segments = 6
		var seed_material := _make_material(Color(0.74, 0.59, 0.33, 1.0))
		_add_crop_mesh(
			"GerminatingSeed", seed_mesh, seed_material, Vector3(0.0, 0.28, 0.0), Vector3.ONE
		)
		return
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.025
	stem_mesh.bottom_radius = 0.035
	stem_mesh.height = 0.76 if stage == STAGE_GROWING else 1.02
	stem_mesh.radial_segments = 5
	var leaf_material := _make_material(Color(0.27, 0.55, 0.31, 1.0))
	var fruit_color := (
		Color(0.89, 0.72, 0.30, 1.0)
		if crop.crop_id == &"solarworld.crop.sunbean"
		else Color(0.64, 0.47, 0.69, 1.0)
	)
	for plant_index in range(3):
		var x: float = float(plant_index - 1) * 0.34
		_add_crop_mesh(
			"CropStem%d" % plant_index, stem_mesh, leaf_material, Vector3(x, 0.51, 0.0), Vector3.ONE
		)
		var leaf_mesh := SphereMesh.new()
		leaf_mesh.radius = 0.20
		leaf_mesh.height = 0.14
		leaf_mesh.radial_segments = 6
		_add_crop_mesh(
			"CropLeaf%d" % plant_index,
			leaf_mesh,
			leaf_material,
			Vector3(x + 0.14, 0.58, 0.12),
			Vector3(0.75, 0.55, 1.0)
		)
		if stage == STAGE_MATURE:
			var fruit_mesh := SphereMesh.new()
			fruit_mesh.radius = 0.15
			fruit_mesh.height = 0.18
			fruit_mesh.radial_segments = 7
			_add_crop_mesh(
				"MatureProduce%d" % plant_index,
				fruit_mesh,
				_make_material(fruit_color),
				Vector3(x - 0.08, 0.86, -0.12),
				Vector3.ONE
			)


func _add_crop_mesh(
	node_name: String, mesh: Mesh, material: Material, local_position: Vector3, scale: Vector3
) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	instance.scale = scale
	_crop_visual.add_child(instance)


func _add_mesh(node_name: String, mesh: Mesh, material: Material, local_position: Vector3) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	_plot_visual.add_child(instance)


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.96
	return material


func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}


func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or (typeof(value) == TYPE_FLOAT and is_finite(float(value)))


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
