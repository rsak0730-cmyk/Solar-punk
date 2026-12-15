class_name FarmingCatalog
extends RefCounted

var _soils: Dictionary = {}
var _crops: Dictionary = {}


func load_default_definitions() -> bool:
	var soils: Array[Resource] = []
	for path in [
		"res://data/farming/soils/meadow_loam.tres",
		"res://data/farming/soils/canopy_loam.tres",
	]:
		var soil: SoilDefinition = load(path) as SoilDefinition
		if soil == null:
			return false
		soils.append(soil)
	var crops: Array[Resource] = []
	for path in [
		"res://data/farming/crops/sunbean.tres",
		"res://data/farming/crops/cloudroot.tres",
	]:
		var crop: CropDefinition = load(path) as CropDefinition
		if crop == null:
			return false
		crops.append(crop)
	return load_definitions(soils, crops)


func load_definitions(soils: Array, crops: Array) -> bool:
	var candidate_soils: Dictionary = {}
	for raw_soil in soils:
		if not raw_soil is SoilDefinition:
			return false
		var soil: SoilDefinition = raw_soil as SoilDefinition
		if not soil.is_valid() or candidate_soils.has(soil.soil_id):
			return false
		candidate_soils[soil.soil_id] = soil
	var candidate_crops: Dictionary = {}
	for raw_crop in crops:
		if not raw_crop is CropDefinition:
			return false
		var crop: CropDefinition = raw_crop as CropDefinition
		if not crop.is_valid() or candidate_crops.has(crop.crop_id):
			return false
		for soil_id in crop.soil_ids:
			if not candidate_soils.has(StringName(soil_id)):
				return false
		candidate_crops[crop.crop_id] = crop
	if candidate_soils.is_empty() or candidate_crops.is_empty():
		return false
	_soils = candidate_soils
	_crops = candidate_crops
	return true


func get_soil(soil_id: StringName) -> SoilDefinition:
	return _soils.get(soil_id) as SoilDefinition


func get_crop(crop_id: StringName) -> CropDefinition:
	return _crops.get(crop_id) as CropDefinition


func get_soils() -> Array[SoilDefinition]:
	var ids: Array[String] = []
	for soil_id in _soils.keys():
		ids.append(str(soil_id))
	ids.sort()
	var result: Array[SoilDefinition] = []
	for soil_id in ids:
		result.append(_soils[StringName(soil_id)] as SoilDefinition)
	return result


func get_crops() -> Array[CropDefinition]:
	var ids: Array[String] = []
	for crop_id in _crops.keys():
		ids.append(str(crop_id))
	ids.sort()
	var result: Array[CropDefinition] = []
	for crop_id in ids:
		result.append(_crops[StringName(crop_id)] as CropDefinition)
	return result
