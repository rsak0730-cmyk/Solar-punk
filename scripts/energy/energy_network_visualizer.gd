class_name EnergyNetworkVisualizer
extends Node3D

var _line_instance: MeshInstance3D
var _line_material: StandardMaterial3D
var _enabled: bool = false
var _connections: Array[Dictionary] = []
var _structures_by_id: Dictionary = {}


func _ready() -> void:
	_line_material = StandardMaterial3D.new()
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.albedo_color = Color(0.25, 0.94, 0.82, 0.92)
	_line_material.vertex_color_use_as_albedo = true
	_line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line_material.no_depth_test = true
	_line_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_line_instance = MeshInstance3D.new()
	_line_instance.name = "WirelessPowerLinks"
	_line_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_line_instance.visible = false
	add_child(_line_instance)
	_rebuild_mesh()


func set_visualization_enabled(enabled: bool) -> void:
	_enabled = enabled
	if is_instance_valid(_line_instance):
		_line_instance.visible = _enabled and not _connections.is_empty()


func update_connections(connections: Array[Dictionary], structures_by_id: Dictionary) -> void:
	_connections = connections.duplicate(true)
	_structures_by_id = structures_by_id.duplicate()
	_rebuild_mesh()


func _rebuild_mesh() -> void:
	if not is_instance_valid(_line_instance):
		return
	var mesh := ImmediateMesh.new()
	var valid_count: int = 0
	for connection in _connections:
		var first: PlacedStructure = (
			_structures_by_id.get(StringName(str(connection.get("from_id", "")))) as PlacedStructure
		)
		var second: PlacedStructure = (
			_structures_by_id.get(StringName(str(connection.get("to_id", "")))) as PlacedStructure
		)
		if is_instance_valid(first) and is_instance_valid(second):
			valid_count += 1
	if valid_count > 0:
		mesh.surface_begin(Mesh.PRIMITIVE_LINES, _line_material)
		for connection in _connections:
			var first: PlacedStructure = (
				_structures_by_id.get(StringName(str(connection.get("from_id", ""))))
				as PlacedStructure
			)
			var second: PlacedStructure = (
				_structures_by_id.get(StringName(str(connection.get("to_id", ""))))
				as PlacedStructure
			)
			if not is_instance_valid(first) or not is_instance_valid(second):
				continue
			var powered: bool = bool(connection.get("powered", false))
			mesh.surface_set_color(
				Color(0.28, 0.95, 0.69, 0.96) if powered else Color(0.98, 0.69, 0.31, 0.82)
			)
			mesh.surface_add_vertex(first.position + Vector3.UP * 1.7)
			mesh.surface_add_vertex(second.position + Vector3.UP * 1.7)
		mesh.surface_end()
	_line_instance.mesh = mesh
	_line_instance.visible = _enabled and valid_count > 0
