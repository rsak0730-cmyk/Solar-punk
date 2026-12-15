class_name PlacedStructure
extends Interactable

@export var definition: BuildingDefinition
@export var structure_id: StringName = &""
@export_range(0, 3, 1) var rotation_steps: int = 0
@export var placement_mode: StringName = &"free"

var is_preview: bool = false
var _preview_valid: bool = true
var _collision_body: StaticBody3D


func configure(
	building_definition: BuildingDefinition,
	stable_structure_id: StringName,
	quarter_turns: int = 0,
	mode: StringName = &"free",
	preview: bool = false
) -> bool:
	if (
		building_definition == null
		or not building_definition.is_valid()
		or str(stable_structure_id).strip_edges().is_empty()
		or quarter_turns < 0
		or quarter_turns > 3
		or mode not in [&"free", &"grid"]
	):
		return false
	definition = building_definition
	structure_id = stable_structure_id
	rotation_steps = quarter_turns
	placement_mode = mode
	is_preview = preview
	return true


func _ready() -> void:
	if definition == null or not definition.is_valid() or str(structure_id).is_empty():
		push_error("PlacedStructure requires a valid definition and stable instance ID.")
		return
	if not is_preview:
		add_to_group("placed_structures")
	_build_visuals()
	if not is_preview:
		_build_collision()


func is_interaction_available(_actor: Node) -> bool:
	return not is_preview and definition != null and not str(definition.workstation_id).is_empty()


func get_interaction_prompt(_actor: Node) -> String:
	if not is_interaction_available(null):
		return ""
	return "Use %s" % definition.display_name


func perform_interaction(_actor: Node) -> Dictionary:
	if not is_interaction_available(_actor):
		return {"ok": false, "error": "This structure has no usable workstation."}
	return {
		"ok": true,
		"station_id": definition.workstation_id,
		"structure_id": structure_id,
		"feedback": "%s ready." % definition.display_name,
	}


func serialize_state() -> Dictionary:
	return {
		"structure_id": str(structure_id),
		"building_id": str(definition.building_id) if definition != null else "",
		"position": [position.x, position.y, position.z],
		"rotation_steps": rotation_steps,
		"placement_mode": str(placement_mode),
	}


func set_preview_valid(is_valid: bool) -> void:
	if _preview_valid == is_valid:
		return
	_preview_valid = is_valid
	if is_preview:
		_refresh_preview_materials()


func _build_visuals() -> void:
	match definition.visual_kind:
		&"platform":
			_build_platform()
		&"screen":
			_build_screen()
		&"canopy":
			_build_canopy()
		&"workbench":
			_build_workbench()
	_refresh_preview_materials()


func _build_platform() -> void:
	var width: float = definition.footprint.x
	var depth: float = definition.footprint.y
	var plank_count: int = 5
	var plank_depth: float = (depth - 0.12) / float(plank_count)
	for index in range(plank_count):
		var z: float = -depth * 0.5 + 0.06 + plank_depth * (float(index) + 0.5)
		_add_box(
			"DeckPlank%02d" % index,
			Vector3(width - 0.12, 0.14, plank_depth - 0.025),
			Vector3(0.0, 0.20, z),
			Color(0.52 + 0.025 * float(index % 2), 0.35, 0.21, 1.0)
		)
	for z_sign in [-1.0, 1.0]:
		_add_box(
			"UndersideBeam%s" % str(z_sign),
			Vector3(width - 0.20, 0.16, 0.18),
			Vector3(0.0, 0.07, z_sign * (depth * 0.5 - 0.18)),
			Color(0.34, 0.25, 0.18, 1.0)
		)
	_add_collision_box(Vector3(width - 0.08, 0.16, depth - 0.08), Vector3(0.0, 0.20, 0.0))


func _build_screen() -> void:
	var width: float = definition.footprint.x
	var height: float = definition.collision_height
	for x_sign in [-1.0, 1.0]:
		_add_box(
			"ScreenPost%s" % str(x_sign),
			Vector3(0.14, height, 0.16),
			Vector3(x_sign * (width * 0.5 - 0.10), height * 0.5, 0.0),
			Color(0.40, 0.27, 0.18, 1.0)
		)
	_add_box(
		"ScreenTopRail",
		Vector3(width - 0.18, 0.13, 0.16),
		Vector3(0.0, height - 0.10, 0.0),
		Color(0.47, 0.31, 0.20, 1.0)
	)
	_add_box(
		"ScreenBottomRail",
		Vector3(width - 0.18, 0.12, 0.16),
		Vector3(0.0, 0.13, 0.0),
		Color(0.47, 0.31, 0.20, 1.0)
	)
	var reed_count: int = 13
	var spacing: float = (width - 0.42) / float(reed_count - 1)
	for index in range(reed_count):
		var x: float = -width * 0.5 + 0.21 + spacing * float(index)
		_add_box(
			"WovenReed%02d" % index,
			Vector3(0.065, height - 0.38, 0.055),
			Vector3(x, height * 0.5, 0.0),
			Color(0.63, 0.55 + 0.025 * float(index % 3), 0.31, 1.0)
		)
	_add_collision_box(Vector3(width - 0.14, height - 0.12, 0.17), Vector3(0.0, height * 0.5, 0.0))


func _build_canopy() -> void:
	var width: float = definition.footprint.x
	var depth: float = definition.footprint.y
	var height: float = definition.collision_height
	var post_height: float = height - 0.24
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			_add_box(
				"CanopyPost%s%s" % [str(x_sign), str(z_sign)],
				Vector3(0.14, post_height, 0.14),
				Vector3(
					x_sign * (width * 0.5 - 0.15), post_height * 0.5, z_sign * (depth * 0.5 - 0.15)
				),
				Color(0.43, 0.29, 0.19, 1.0)
			)
	_add_box(
		"CanopyFrameX",
		Vector3(width, 0.14, 0.14),
		Vector3(0.0, post_height - 0.04, 0.0),
		Color(0.39, 0.27, 0.18, 1.0)
	)
	_add_box(
		"CanopyFrameZ",
		Vector3(0.14, 0.14, depth),
		Vector3(0.0, post_height - 0.04, 0.0),
		Color(0.39, 0.27, 0.18, 1.0)
	)
	var slat_count: int = 7
	var slat_depth: float = (depth - 0.18) / float(slat_count)
	for index in range(slat_count):
		var z: float = -depth * 0.5 + 0.09 + slat_depth * (float(index) + 0.5)
		_add_box(
			"WovenRoofSlat%02d" % index,
			Vector3(width - 0.16, 0.12, slat_depth - 0.025),
			Vector3(0.0, height - 0.08, z),
			Color(0.69, 0.57 + 0.02 * float(index % 2), 0.32, 1.0)
		)
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			_add_collision_box(
				Vector3(0.14, post_height, 0.14),
				Vector3(
					x_sign * (width * 0.5 - 0.15), post_height * 0.5, z_sign * (depth * 0.5 - 0.15)
				)
			)
	_add_collision_box(Vector3(width - 0.10, 0.14, depth - 0.10), Vector3(0.0, height - 0.08, 0.0))


func _build_workbench() -> void:
	var width: float = minf(1.48, definition.footprint.x - 0.2)
	var depth: float = minf(0.88, definition.footprint.y - 0.2)
	var top_y: float = 0.92
	_add_box(
		"WorkbenchTop",
		Vector3(width, 0.16, depth),
		Vector3(0.0, top_y, 0.0),
		Color(0.52, 0.34, 0.21, 1.0)
	)
	var leg_x: float = width * 0.39
	var leg_z: float = depth * 0.34
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			var leg_position := Vector3(x_sign * leg_x, top_y * 0.5, z_sign * leg_z)
			_add_box(
				"WorkbenchLeg%s%s" % [str(x_sign), str(z_sign)],
				Vector3(0.12, top_y, 0.12),
				leg_position,
				Color(0.38, 0.25, 0.16, 1.0)
			)
	_add_box(
		"WorkbenchToolRail",
		Vector3(width * 0.78, 0.10, 0.10),
		Vector3(0.0, 0.58, -depth * 0.26),
		Color(0.40, 0.27, 0.18, 1.0)
	)
	_add_collision_box(Vector3(width, 0.16, depth), Vector3(0.0, top_y, 0.0))
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			_add_collision_box(
				Vector3(0.12, top_y, 0.12), Vector3(x_sign * leg_x, top_y * 0.5, z_sign * leg_z)
			)


func _add_box(node_name: String, box_size: Vector3, box_position: Vector3, color: Color) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	mesh_instance.position = box_position
	mesh_instance.material_override = _make_material(color)
	add_child(mesh_instance)


func _build_collision() -> void:
	if is_instance_valid(_collision_body):
		return
	_collision_body = StaticBody3D.new()
	_collision_body.name = "StructureCollision"
	_collision_body.collision_layer = 4
	_collision_body.collision_mask = 0
	add_child(_collision_body)


func _add_collision_box(box_size: Vector3, box_position: Vector3) -> void:
	if is_preview:
		return
	if not is_instance_valid(_collision_body):
		_build_collision()
	var shape_node := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = box_size
	shape_node.shape = box_shape
	shape_node.position = box_position
	_collision_body.add_child(shape_node)


func _make_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	if is_preview:
		material.albedo_color = (
			Color(0.23, 0.88, 0.49, 0.34) if _preview_valid else Color(0.96, 0.28, 0.20, 0.38)
		)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _refresh_preview_materials() -> void:
	if not is_preview:
		return
	for node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance: MeshInstance3D = node as MeshInstance3D
		mesh_instance.material_override = _make_material(Color.WHITE)
