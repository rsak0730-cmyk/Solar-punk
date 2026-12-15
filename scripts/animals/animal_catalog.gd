class_name AnimalCatalog
extends RefCounted

var _definitions: Dictionary = {}


func load_default_definitions() -> bool:
	var definition: AnimalDefinition = (
		load("res://data/animals/mossback_forager.tres") as AnimalDefinition
	)
	if definition == null:
		return false
	return load_definitions([definition])


func load_definitions(definitions: Array) -> bool:
	var candidate: Dictionary = {}
	for raw_definition in definitions:
		if not raw_definition is AnimalDefinition:
			return false
		var definition: AnimalDefinition = raw_definition as AnimalDefinition
		if not definition.is_valid() or candidate.has(definition.species_id):
			return false
		candidate[definition.species_id] = definition
	if candidate.is_empty():
		return false
	_definitions = candidate
	return true


func get_definition(species_id: StringName) -> AnimalDefinition:
	return _definitions.get(species_id) as AnimalDefinition


func get_definitions() -> Array[AnimalDefinition]:
	var ids: Array[String] = []
	for species_id in _definitions.keys():
		ids.append(str(species_id))
	ids.sort()
	var result: Array[AnimalDefinition] = []
	for species_id in ids:
		result.append(_definitions[StringName(species_id)] as AnimalDefinition)
	return result
