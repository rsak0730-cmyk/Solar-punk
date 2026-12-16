class_name BuildingCatalog
extends RefCounted

var _definitions: Dictionary = {}


func load_default_definitions() -> bool:
	return load_definition_paths(
		PackedStringArray(
			[
				"res://data/buildings/timber_platform.tres",
				"res://data/buildings/reed_screen.tres",
				"res://data/buildings/woven_canopy.tres",
				"res://data/buildings/field_workbench.tres",
				"res://data/buildings/solar_panel.tres",
				"res://data/buildings/wind_turbine.tres",
				"res://data/buildings/battery.tres",
				"res://data/buildings/wireless_relay.tres",
				"res://data/buildings/smart_workbench.tres",
				"res://data/buildings/resource_depot.tres",
				"res://data/buildings/transport_drone.tres",
				"res://data/buildings/fishing_drone.tres",
				"res://data/buildings/automated_sprinkler.tres",
			]
		)
	)


func load_definition_paths(paths: PackedStringArray) -> bool:
	var resources: Array[Resource] = []
	for path in paths:
		var definition: BuildingDefinition = load(path) as BuildingDefinition
		if definition == null:
			return false
		resources.append(definition)
	return load_definitions(resources)


func load_definitions(definitions: Array) -> bool:
	var candidate: Dictionary = {}
	for raw_definition in definitions:
		if not raw_definition is BuildingDefinition:
			return false
		var definition: BuildingDefinition = raw_definition as BuildingDefinition
		if not definition.is_valid() or candidate.has(definition.building_id):
			return false
		candidate[definition.building_id] = definition
	if candidate.is_empty():
		return false
	_definitions = candidate
	return true


func register_definition(definition: BuildingDefinition) -> bool:
	if definition == null or not definition.is_valid() or _definitions.has(definition.building_id):
		return false
	_definitions[definition.building_id] = definition
	return true


func get_definition(building_id: StringName) -> BuildingDefinition:
	return _definitions.get(building_id) as BuildingDefinition


func get_definitions() -> Array[BuildingDefinition]:
	var ids: Array[String] = []
	for building_id in _definitions.keys():
		ids.append(str(building_id))
	ids.sort()
	var result: Array[BuildingDefinition] = []
	for building_id in ids:
		result.append(_definitions[StringName(building_id)] as BuildingDefinition)
	return result


func size() -> int:
	return _definitions.size()
