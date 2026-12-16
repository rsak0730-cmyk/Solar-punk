class_name FishingCatalog
extends RefCounted

var _definitions: Dictionary = {}


func load_default_definitions() -> bool:
	return load_definition_paths(
		PackedStringArray(
			[
				"res://data/fishing/sunwell_pool.tres",
				"res://data/fishing/windward_pool.tres",
			]
		)
	)


func load_definition_paths(paths: PackedStringArray) -> bool:
	var definitions: Array[Resource] = []
	for path in paths:
		var definition: FishingLocationDefinition = load(path) as FishingLocationDefinition
		if definition == null:
			return false
		definitions.append(definition)
	return load_definitions(definitions)


func load_definitions(definitions: Array) -> bool:
	var candidate: Dictionary = {}
	for raw_definition in definitions:
		if not raw_definition is FishingLocationDefinition:
			return false
		var definition: FishingLocationDefinition = raw_definition as FishingLocationDefinition
		if not definition.is_valid() or candidate.has(definition.location_id):
			return false
		candidate[definition.location_id] = definition
	if candidate.is_empty():
		return false
	_definitions = candidate
	return true


func get_definition(location_id: StringName) -> FishingLocationDefinition:
	return _definitions.get(location_id) as FishingLocationDefinition


func get_definitions() -> Array[FishingLocationDefinition]:
	var ids: Array[String] = []
	for location_id in _definitions.keys():
		ids.append(str(location_id))
	ids.sort()
	var result: Array[FishingLocationDefinition] = []
	for location_id in ids:
		result.append(_definitions[StringName(location_id)] as FishingLocationDefinition)
	return result
