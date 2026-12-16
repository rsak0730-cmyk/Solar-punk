class_name RaincatchCistern
extends IrrigationSource

const RAINCATCHER_STATE_VERSION: int = 1
const MAX_DRAW_PER_INTERACTION: int = 4

@export_range(1, 40, 1) var capacity: int = 12
@export_range(1.0, 600.0, 1.0) var seconds_per_water_unit: float = 24.0

var water_units: int = 8
var regeneration_elapsed: float = 0.0

var _island: IslandScene
var _visual_root: Node3D
var _interaction_area: Area3D


func configure(island: IslandScene, stable_source_id: StringName) -> bool:
	if island == null or str(stable_source_id).strip_edges().is_empty():
		return false
	_island = island
	source_id = stable_source_id
	water_item_id = IrrigationToolContract.WATER_ITEM_ID
	return true


func _ready() -> void:
	if str(source_id).is_empty() or not is_instance_valid(_island):
		push_error("RaincatchCistern requires a stable source ID and owning island.")
		return
	add_to_group("irrigation_sources")
	water_units = clampi(water_units, 0, capacity)
	_build_cistern_visual()


func is_interaction_available(actor: Node) -> bool:
	if not is_instance_valid(actor) or not is_instance_valid(_island) or not actor is Node3D:
		return false
	var inventory: InventorySystem = actor.get_node_or_null("Inventory") as InventorySystem
	return (
		inventory != null
		and inventory.get_definition(water_item_id) != null
		and (actor as Node3D).global_position.distance_to(global_position) <= 4.5
	)


func get_interaction_prompt(_actor: Node) -> String:
	if water_units > 0:
		return "Collect rainwater · %d/%d" % [water_units, capacity]
	return "Raincatch Cistern · refilling"


func perform_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return _failure("Move closer to the Raincatch Cistern with a compatible inventory.")
	var inventory: InventorySystem = actor.get_node_or_null("Inventory") as InventorySystem
	return draw_water(inventory, MAX_DRAW_PER_INTERACTION)


func get_available_water_units() -> int:
	return water_units


func reset_to_defaults() -> void:
	water_units = mini(8, capacity)
	regeneration_elapsed = 0.0


func consume_automated_water(mark_state_changed: bool = true) -> Dictionary:
	if water_units < 1:
		return {
			"ok": false,
			"status": "no_water",
			"error": "The cistern has no water for automated irrigation."
		}
	water_units -= 1
	if mark_state_changed and is_instance_valid(_island):
		_island.mark_runtime_state_changed()
	return {"ok": true, "remaining": water_units}


func draw_water(inventory: InventorySystem, requested_units: int = 1) -> Dictionary:
	if inventory == null or not is_instance_valid(inventory):
		return _failure("A valid inventory is required to collect water.")
	if requested_units < 1 or requested_units > MAX_DRAW_PER_INTERACTION:
		return _failure("Water collection amount is outside the allowed range.")
	if water_units < 1:
		return _failure("The cistern is refilling; no rainwater is available yet.")
	var requested: int = mini(requested_units, water_units)
	var outcome: Dictionary = inventory.add_item(water_item_id, requested)
	var added: int = int(outcome.get("added", 0))
	if added <= 0:
		return {
			"ok": false,
			"error": "Inventory has no room for water.",
			"feedback": "No rainwater was drawn; make room in your pack first.",
		}
	water_units -= added
	_island.mark_runtime_state_changed()
	var feedback: String = "Collected %d rainwater flask%s." % [added, "" if added == 1 else "s"]
	if added < requested:
		feedback += " The remaining water stays in the cistern."
	return {"ok": true, "added": added, "remaining": water_units, "feedback": feedback}


func advance_time(seconds: float) -> bool:
	if not is_finite(seconds) or seconds <= 0.0 or water_units >= capacity:
		return false
	var previous_units: int = water_units
	regeneration_elapsed += seconds
	while regeneration_elapsed >= seconds_per_water_unit and water_units < capacity:
		regeneration_elapsed -= seconds_per_water_unit
		water_units += 1
	if water_units >= capacity:
		regeneration_elapsed = 0.0
	return water_units != previous_units


func serialize_state() -> Dictionary:
	return {
		"schema_version": RAINCATCHER_STATE_VERSION,
		"source_id": str(source_id),
		"water_units": water_units,
		"regeneration_elapsed": regeneration_elapsed,
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary or state.size() != 4:
		return false
	var raw_units: Variant = state.get("water_units", null)
	var raw_elapsed: Variant = state.get("regeneration_elapsed", null)
	return (
		_is_integer_number(state.get("schema_version", null))
		and int(state["schema_version"]) == RAINCATCHER_STATE_VERSION
		and typeof(state.get("source_id", null)) == TYPE_STRING
		and StringName(state["source_id"]) == source_id
		and _is_integer_number(raw_units)
		and int(raw_units) >= 0
		and int(raw_units) <= capacity
		and _is_number(raw_elapsed)
		and float(raw_elapsed) >= 0.0
		and float(raw_elapsed) < seconds_per_water_unit
		and (int(raw_units) < capacity or float(raw_elapsed) == 0.0)
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	water_units = int(state["water_units"])
	regeneration_elapsed = float(state["regeneration_elapsed"])
	return true


func _build_cistern_visual() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "RaincatchVisual"
	add_child(_visual_root)
	var timber_material := _make_material(Color(0.42, 0.30, 0.20, 1.0))
	var stone_material := _make_material(Color(0.37, 0.46, 0.42, 1.0))
	var basin := CylinderMesh.new()
	basin.top_radius = 0.62
	basin.bottom_radius = 0.52
	basin.height = 0.84
	basin.radial_segments = 10
	_add_visual("RainwaterBasin", basin, stone_material, Vector3(0.0, 0.43, 0.0))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.48
	rim.outer_radius = 0.58
	rim.rings = 6
	rim.ring_segments = 12
	_add_visual("BasinRim", rim, timber_material, Vector3(0.0, 0.86, 0.0))
	var roof := BoxMesh.new()
	roof.size = Vector3(1.65, 0.10, 1.12)
	_add_visual("RaincatchLid", roof, timber_material, Vector3(0.0, 1.33, 0.0))
	for support_index in range(4):
		var support := BoxMesh.new()
		support.size = Vector3(0.09, 0.55, 0.09)
		var x: float = -0.70 if support_index % 2 == 0 else 0.70
		var z: float = -0.42 if support_index < 2 else 0.42
		_add_visual("CatchPost%d" % support_index, support, timber_material, Vector3(x, 1.03, z))
	_interaction_area = Area3D.new()
	_interaction_area.name = "RaincatchInteractionArea"
	_interaction_area.collision_layer = 1
	_interaction_area.collision_mask = 0
	_interaction_area.monitoring = false
	_interaction_area.monitorable = true
	_interaction_area.position.y = 0.78
	add_child(_interaction_area)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.05
	shape.shape = sphere
	_interaction_area.add_child(shape)


func _add_visual(
	node_name: String, mesh: Mesh, material: Material, local_position: Vector3
) -> void:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = local_position
	_visual_root.add_child(instance)


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.95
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
	return is_finite(number) and floorf(number) == number
