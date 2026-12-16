class_name HarvestableResourceNode
extends Interactable

const RESOURCE_NODE_STATE_VERSION: int = 1

@export var definition: ResourceNodeDefinition
@export var stable_id: StringName = &""

var remaining_uses: int = -1
var _initial_uses: int = 0
var _visual_root: Node3D
var _collision_shape: CollisionShape3D
var _tree_trunk: MeshInstance3D
var _tree_canopy: MeshInstance3D


func configure(
	resource_definition: ResourceNodeDefinition,
	resource_instance_id: StringName,
	uses_remaining: int = -1
) -> bool:
	if resource_definition == null or not resource_definition.is_valid():
		return false
	if str(resource_instance_id).strip_edges().is_empty():
		return false
	definition = resource_definition
	stable_id = resource_instance_id
	remaining_uses = (resource_definition.harvest_uses if uses_remaining < 0 else uses_remaining)
	return _is_valid_use_count(remaining_uses)


func _ready() -> void:
	add_to_group("resource_nodes")
	if definition == null or not definition.is_valid() or str(stable_id).is_empty():
		push_error("HarvestableResourceNode requires a valid definition and stable instance ID.")
		return
	_initial_uses = definition.harvest_uses
	if remaining_uses < 0:
		remaining_uses = _initial_uses
	if not _is_valid_use_count(remaining_uses):
		push_error("HarvestableResourceNode has an invalid remaining-use count: %s" % stable_id)
		return
	_build_visual_and_collision()
	_apply_depletion_visual()


func is_interaction_available(actor: Node) -> bool:
	if definition == null or remaining_uses <= 0 or not is_instance_valid(actor):
		return false
	var inventory: InventorySystem = _get_inventory(actor)
	return (
		inventory != null
		and inventory.get_definition(definition.item_id) != null
		and _find_island_scene() != null
	)


func get_interaction_prompt(_actor: Node) -> String:
	if definition == null or remaining_uses <= 0:
		return ""
	return "Harvest %s" % definition.display_name


func perform_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return {"ok": false, "error": "This resource is depleted or unavailable."}
	var island: IslandScene = _find_island_scene()
	if island == null:
		return {"ok": false, "error": "This resource is not attached to a persistent island."}
	var harvest_number: int = _initial_uses - remaining_uses + 1
	var pickup_id: StringName = StringName("%s.drop.%02d" % [stable_id, harvest_number])
	var outward_direction: Vector3 = actor.global_position - global_position
	outward_direction.y = 0.0
	if outward_direction.length_squared() <= 0.001:
		outward_direction = Vector3.FORWARD
	var pickup_position: Vector3 = (
		global_position + outward_direction.normalized() * 0.9 + Vector3.UP * 1.0
	)
	var pickup_result: Dictionary = island.spawn_resource_pickup(
		pickup_id, definition.item_id, definition.quantity_per_harvest, pickup_position
	)
	if not bool(pickup_result.get("ok", false)):
		return {
			"ok": false,
			"error": str(pickup_result.get("error", "The resource could not be harvested.")),
		}
	remaining_uses -= 1
	_apply_depletion_visual()
	island.mark_runtime_state_changed()
	var feedback: String = (
		"Harvested %d %s. Collect it nearby."
		% [definition.quantity_per_harvest, definition.display_name]
	)
	return {
		"ok": true,
		"resource_id": str(definition.resource_id),
		"pickup_id": str(pickup_id),
		"item_id": str(definition.item_id),
		"quantity": definition.quantity_per_harvest,
		"remaining_uses": remaining_uses,
		"feedback": feedback,
	}


func extract_to_inventory(
	inventory: InventorySystem,
	item_filter_id: StringName = &"",
	maximum_quantity: int = 999,
	mark_state_changed: bool = true
) -> Dictionary:
	if (
		inventory == null
		or not is_instance_valid(inventory)
		or definition == null
		or remaining_uses <= 0
		or maximum_quantity < 1
	):
		return {"ok": false, "status": "source_empty", "error": "No extractable resource remains."}
	if item_filter_id != &"" and item_filter_id != definition.item_id:
		return {
			"ok": false,
			"status": "filter_mismatch",
			"error": "The source does not match this item filter."
		}
	var quantity: int = definition.quantity_per_harvest
	if quantity > maximum_quantity:
		return {
			"ok": false,
			"status": "cargo_full",
			"error": "One resource yield exceeds the remaining cargo capacity."
		}
	var source_check: Dictionary = inventory.transact(
		[], [{"item_id": definition.item_id, "quantity": quantity}], true
	)
	if not bool(source_check.get("ok", false)):
		return {
			"ok": false,
			"status": "cargo_full",
			"error": "Drone cargo cannot hold this resource yield."
		}
	var island: IslandScene = _find_island_scene()
	if island == null:
		return {
			"ok": false,
			"status": "source_unavailable",
			"error": "The resource is not attached to a persistent island."
		}
	remaining_uses -= 1
	_apply_depletion_visual()
	var committed: Dictionary = inventory.transact(
		[], [{"item_id": definition.item_id, "quantity": quantity}]
	)
	if not bool(committed.get("ok", false)):
		remaining_uses += 1
		_apply_depletion_visual()
		return {
			"ok": false,
			"status": "cargo_full",
			"error": "Drone cargo changed before extraction committed."
		}
	if mark_state_changed:
		island.mark_runtime_state_changed()
	return {
		"ok": true,
		"node_id": str(stable_id),
		"item_id": str(definition.item_id),
		"quantity": quantity,
		"remaining_uses": remaining_uses,
	}


func reset_to_initial_state() -> void:
	if definition == null:
		return
	remaining_uses = _initial_uses if _initial_uses > 0 else definition.harvest_uses
	_apply_depletion_visual()


func serialize_state() -> Dictionary:
	return {
		"schema_version": RESOURCE_NODE_STATE_VERSION,
		"node_id": str(stable_id),
		"remaining_uses": remaining_uses,
	}


func can_restore_state(state: Variant) -> bool:
	if not state is Dictionary:
		return false
	var raw_schema: Variant = state.get("schema_version", null)
	var raw_node_id: Variant = state.get("node_id", null)
	var raw_remaining: Variant = state.get("remaining_uses", null)
	return (
		_is_integer_number(raw_schema)
		and int(raw_schema) == RESOURCE_NODE_STATE_VERSION
		and typeof(raw_node_id) == TYPE_STRING
		and StringName(raw_node_id) == stable_id
		and _is_integer_number(raw_remaining)
		and _is_valid_use_count(int(raw_remaining))
	)


func restore_state(state: Dictionary) -> bool:
	if not can_restore_state(state):
		return false
	remaining_uses = int(state["remaining_uses"])
	_apply_depletion_visual()
	return true


func _build_visual_and_collision() -> void:
	_visual_root = Node3D.new()
	_visual_root.name = "ResourceVisual"
	add_child(_visual_root)
	var body := StaticBody3D.new()
	body.name = "InteractionCollision"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	_collision_shape = CollisionShape3D.new()
	_collision_shape.name = "InteractionShape"
	body.add_child(_collision_shape)
	match definition.visual_style:
		"fern":
			_build_fern_visual()
			var fern_shape := CapsuleShape3D.new()
			fern_shape.radius = 0.42
			fern_shape.height = 1.22
			_collision_shape.shape = fern_shape
			_collision_shape.position.y = 0.60
		"tree":
			_build_tree_visual()
			var tree_shape := CapsuleShape3D.new()
			tree_shape.radius = 0.36
			tree_shape.height = 4.2
			_collision_shape.shape = tree_shape
			_collision_shape.position.y = 2.05
		"stone":
			_build_stone_visual()
			var stone_shape := BoxShape3D.new()
			stone_shape.size = Vector3(1.3, 0.92, 1.2)
			_collision_shape.shape = stone_shape
			_collision_shape.position.y = 0.45


func _build_fern_visual() -> void:
	var leaf_material := _make_material(Color(0.24, 0.55, 0.34, 1.0), 0.96)
	var light_leaf_material := _make_material(Color(0.43, 0.69, 0.39, 1.0), 0.96)
	var stem_material := _make_material(Color(0.30, 0.39, 0.23, 1.0), 1.0)
	var leaf_mesh := CapsuleMesh.new()
	leaf_mesh.radius = 0.105
	leaf_mesh.height = 0.74
	leaf_mesh.radial_segments = 7
	leaf_mesh.rings = 3
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.035
	stem_mesh.bottom_radius = 0.045
	stem_mesh.height = 0.72
	stem_mesh.radial_segments = 6
	for leaf_index in range(5):
		var angle: float = TAU * float(leaf_index) / 5.0
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		_add_mesh(
			_visual_root,
			"FernLeaf%d" % leaf_index,
			leaf_mesh,
			light_leaf_material if leaf_index % 2 == 0 else leaf_material,
			Vector3(outward.x * 0.20, 0.48 + 0.035 * float(leaf_index % 2), outward.z * 0.20),
			Vector3(0.68, 1.0, 0.68),
			Vector3(-0.42, angle, outward.x * 0.18)
		)
		_add_mesh(
			_visual_root,
			"FernStem%d" % leaf_index,
			stem_mesh,
			stem_material,
			Vector3(outward.x * 0.08, 0.36, outward.z * 0.08),
			Vector3.ONE,
			Vector3(-0.18, angle, 0.0)
		)
	var center_mesh := SphereMesh.new()
	center_mesh.radius = 0.20
	center_mesh.height = 0.30
	center_mesh.radial_segments = 8
	center_mesh.rings = 4
	_add_mesh(
		_visual_root,
		"FernHeart",
		center_mesh,
		leaf_material,
		Vector3(0.0, 0.31, 0.0),
		Vector3(1.0, 0.8, 1.0)
	)


func _build_tree_visual() -> void:
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.13
	trunk_mesh.bottom_radius = 0.21
	trunk_mesh.height = 2.15
	trunk_mesh.radial_segments = 8
	_tree_trunk = _add_mesh(
		_visual_root,
		"TreeTrunk",
		trunk_mesh,
		_make_material(Color(0.40, 0.28, 0.18, 1.0), 1.0),
		Vector3(0.0, 1.06, 0.0)
	)
	var canopy_mesh := SphereMesh.new()
	canopy_mesh.radius = 1.0
	canopy_mesh.height = 1.9
	canopy_mesh.radial_segments = 10
	canopy_mesh.rings = 5
	_tree_canopy = _add_mesh(
		_visual_root,
		"TreeCanopy",
		canopy_mesh,
		_make_material(Color(0.27, 0.53, 0.35, 1.0), 0.98),
		Vector3(0.0, 2.47, 0.0),
		Vector3(0.79, 0.88, 0.76)
	)
	_add_mesh(
		_visual_root,
		"CanopyLight",
		canopy_mesh,
		_make_material(Color(0.39, 0.63, 0.37, 1.0), 1.0),
		Vector3(-0.43, 2.32, -0.11),
		Vector3(0.45, 0.48, 0.46)
	)
	_add_mesh(
		_visual_root,
		"CanopyShade",
		canopy_mesh,
		_make_material(Color(0.19, 0.43, 0.31, 1.0), 1.0),
		Vector3(0.45, 2.28, 0.08),
		Vector3(0.47, 0.50, 0.43)
	)


func _build_stone_visual() -> void:
	var stone_mesh := SphereMesh.new()
	stone_mesh.radius = 1.0
	stone_mesh.height = 1.4
	stone_mesh.radial_segments = 8
	stone_mesh.rings = 5
	var main_stone := _add_mesh(
		_visual_root,
		"Boulder",
		stone_mesh,
		_make_material(Color(0.43, 0.48, 0.43, 1.0), 0.98),
		Vector3(0.0, 0.42, 0.0),
		Vector3(0.65, 0.48, 0.58),
		Vector3(0.08, 0.24, -0.06)
	)
	_add_mesh(
		_visual_root,
		"BoulderFacet",
		stone_mesh,
		_make_material(Color(0.54, 0.56, 0.47, 1.0), 1.0),
		Vector3(-0.22, 0.52, -0.07),
		Vector3(0.36, 0.32, 0.34),
		Vector3(-0.18, -0.42, 0.17)
	)
	main_stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _apply_depletion_visual() -> void:
	if not is_instance_valid(_visual_root) or not is_instance_valid(_collision_shape):
		return
	var depleted: bool = remaining_uses <= 0
	_collision_shape.disabled = depleted
	match definition.visual_style:
		"fern":
			_visual_root.visible = not depleted
		"tree":
			if is_instance_valid(_tree_canopy):
				_tree_canopy.visible = not depleted
			for child in _visual_root.get_children():
				if child is MeshInstance3D and str(child.name).begins_with("Canopy"):
					child.visible = not depleted
			if is_instance_valid(_tree_trunk):
				_tree_trunk.scale = Vector3.ONE if not depleted else Vector3(1.0, 0.40, 1.0)
				_tree_trunk.position.y = 1.06 if not depleted else 0.43
		"stone":
			_visual_root.visible = not depleted


func _get_inventory(actor: Node) -> InventorySystem:
	return actor.get_node_or_null("Inventory") as InventorySystem


func _find_island_scene() -> IslandScene:
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is IslandScene:
			return ancestor as IslandScene
		ancestor = ancestor.get_parent()
	return null


func _is_valid_use_count(value: int) -> bool:
	return definition != null and value >= 0 and value <= definition.harvest_uses


func _is_integer_number(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number


func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _add_mesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	material: Material,
	position: Vector3,
	scale: Vector3 = Vector3.ONE,
	rotation: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.scale = scale
	instance.rotation = rotation
	parent.add_child(instance)
	return instance
