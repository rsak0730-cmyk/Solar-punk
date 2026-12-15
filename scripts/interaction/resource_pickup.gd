class_name ResourcePickup
extends Interactable

@export var pickup_id: StringName = &""
@export var item_id: StringName = &""
@export_range(1, 9999, 1) var quantity: int = 1

var _visual_root: Node3D
var _pickable_area: Area3D
var _pickup_mesh: MeshInstance3D
var _float_time: float = 0.0


func configure(
	stable_pickup_id: StringName, item_definition_id: StringName, item_quantity: int
) -> bool:
	if (
		str(stable_pickup_id).strip_edges().is_empty()
		or str(item_definition_id).strip_edges().is_empty()
		or item_quantity < 1
	):
		return false
	pickup_id = stable_pickup_id
	item_id = item_definition_id
	quantity = item_quantity
	return true


func _ready() -> void:
	add_to_group("resource_pickups")
	if str(pickup_id).is_empty() or str(item_id).is_empty() or quantity < 1:
		push_error("ResourcePickup requires a stable ID, item ID, and positive quantity.")
		return
	_build_pickup_visual()


func _process(delta: float) -> void:
	if not is_instance_valid(_visual_root):
		return
	_float_time = fmod(_float_time + delta, TAU)
	_visual_root.position.y = 0.18 + sin(_float_time * 1.7) * 0.075
	_visual_root.rotation.y = _float_time * 0.7


func is_interaction_available(actor: Node) -> bool:
	if quantity < 1 or str(item_id).is_empty() or not is_instance_valid(actor):
		return false
	var inventory: InventorySystem = _get_inventory(actor)
	return (
		inventory != null
		and inventory.get_definition(item_id) != null
		and _find_island_scene() != null
	)


func get_interaction_prompt(actor: Node) -> String:
	var inventory: InventorySystem = _get_inventory(actor)
	var definition: ItemDefinition = (
		inventory.get_definition(item_id) if inventory != null else null
	)
	var item_name: String = definition.display_name if definition != null else str(item_id)
	return "Collect %s x%d" % [item_name, quantity] if quantity > 0 else ""


func perform_interaction(actor: Node) -> Dictionary:
	if not is_interaction_available(actor):
		return {"ok": false, "error": "This pickup is unavailable."}
	var inventory: InventorySystem = _get_inventory(actor)
	var island: IslandScene = _find_island_scene()
	if inventory == null or island == null:
		return {"ok": false, "error": "Pickup ownership could not be resolved."}
	var definition: ItemDefinition = inventory.get_definition(item_id)
	var original_quantity: int = quantity
	var add_result: Dictionary = inventory.add_item(item_id, original_quantity)
	var added: int = int(add_result.get("added", 0))
	if added <= 0:
		return {
			"ok": false,
			"error": "The inventory has no room for this item.",
			"feedback": "Backpack full. The pickup remains here.",
		}
	quantity -= added
	if quantity <= 0:
		island.remove_resource_pickup(self)
	else:
		_update_pickup_display()
	island.mark_runtime_state_changed()
	var feedback: String = "Collected %d %s." % [added, definition.display_name]
	if quantity > 0:
		feedback += " %d remain in the pickup." % quantity
	return {
		"ok": true,
		"pickup_id": str(pickup_id),
		"item_id": str(item_id),
		"requested": original_quantity,
		"added": added,
		"remaining": quantity,
		"feedback": feedback,
	}


func serialize_state() -> Dictionary:
	var local_position: Vector3 = position
	return {
		"pickup_id": str(pickup_id),
		"item_id": str(item_id),
		"quantity": quantity,
		"position": [local_position.x, local_position.y, local_position.z],
	}


func _build_pickup_visual() -> void:
	_pickable_area = Area3D.new()
	_pickable_area.name = "PickupInteractionArea"
	_pickable_area.collision_layer = 1
	_pickable_area.collision_mask = 0
	_pickable_area.monitoring = true
	_pickable_area.monitorable = true
	add_child(_pickable_area)
	var collision := CollisionShape3D.new()
	collision.name = "PickupShape"
	var sphere := SphereShape3D.new()
	sphere.radius = 0.8
	collision.shape = sphere
	collision.position.y = 0.82
	_pickable_area.add_child(collision)
	_visual_root = Node3D.new()
	_visual_root.name = "FloatingItemVisual"
	add_child(_visual_root)
	var color := Color(0.34, 0.66, 0.39, 1.0)
	var mesh: Mesh
	if str(item_id) == "solarworld.material.wood":
		var wood_mesh := BoxMesh.new()
		wood_mesh.size = Vector3(0.34, 0.24, 0.28)
		mesh = wood_mesh
		color = Color(0.58, 0.38, 0.23, 1.0)
	elif str(item_id) == "solarworld.material.stone":
		var stone_mesh := SphereMesh.new()
		stone_mesh.radius = 0.22
		stone_mesh.height = 0.32
		stone_mesh.radial_segments = 7
		stone_mesh.rings = 4
		mesh = stone_mesh
		color = Color(0.57, 0.61, 0.54, 1.0)
	else:
		var fiber_mesh := CapsuleMesh.new()
		fiber_mesh.radius = 0.13
		fiber_mesh.height = 0.46
		fiber_mesh.radial_segments = 7
		fiber_mesh.rings = 3
		mesh = fiber_mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.72
	material.metallic = 0.04
	_pickup_mesh = MeshInstance3D.new()
	_pickup_mesh.name = "ResourceToken"
	_pickup_mesh.mesh = mesh
	_pickup_mesh.material_override = material
	_pickup_mesh.rotation_degrees = Vector3(12.0, 24.0, -8.0)
	_visual_root.add_child(_pickup_mesh)
	var glint := SphereMesh.new()
	glint.radius = 0.055
	glint.height = 0.11
	glint.radial_segments = 6
	glint.rings = 3
	var glint_material := StandardMaterial3D.new()
	glint_material.albedo_color = Color(0.91, 0.85, 0.55, 1.0)
	glint_material.roughness = 0.55
	var glint_instance := MeshInstance3D.new()
	glint_instance.name = "SunlitGlint"
	glint_instance.mesh = glint
	glint_instance.material_override = glint_material
	glint_instance.position = Vector3(0.12, 0.19, -0.08)
	_visual_root.add_child(glint_instance)
	_update_pickup_display()


func _update_pickup_display() -> void:
	if is_instance_valid(_pickup_mesh):
		_pickup_mesh.scale = Vector3.ONE * clampf(0.78 + float(quantity) * 0.025, 0.8, 1.25)


func _get_inventory(actor: Node) -> InventorySystem:
	return actor.get_node_or_null("Inventory") as InventorySystem


func _find_island_scene() -> IslandScene:
	var ancestor: Node = get_parent()
	while ancestor != null:
		if ancestor is IslandScene:
			return ancestor as IslandScene
		ancestor = ancestor.get_parent()
	return null
