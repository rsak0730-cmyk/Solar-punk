class_name IslandDefinition
extends Resource

@export var island_id: StringName = &""
@export var display_name: String = ""
@export var content_type: StringName = &"handcrafted"
@export var seed: int = 1
@export var generator_version: int = 1
@export var half_extents: Vector2 = Vector2(20.0, 15.0)
@export var environment_id: StringName = &"solarworld.environment.sunlit_meadow"
@export_range(0.0, 1.0, 0.01) var ambient_sunlight: float = 0.86
@export_range(-20.0, 50.0, 0.5) var ambient_temperature_c: float = 21.0
@export_range(48, 192, 8) var angular_segments: int = 96
@export_range(16, 48, 2) var radial_rings: int = 28
@export_range(0, 2400, 1) var grass_instance_count: int = 680
@export_range(0, 400, 1) var flower_instance_count: int = 96
@export var spawn_position: Vector2 = Vector2(0.0, 8.0)
@export var wayfinder_position: Vector2 = Vector2(-2.4, -1.2)
@export var tree_sites: PackedVector2Array = PackedVector2Array()
@export var rock_sites: PackedVector2Array = PackedVector2Array()
@export var harvestable_tree_site_indices: PackedInt32Array = PackedInt32Array()
@export var harvestable_rock_site_indices: PackedInt32Array = PackedInt32Array()
@export var plant_fiber_sites: PackedVector2Array = PackedVector2Array()
@export var animal_sites: PackedVector2Array = PackedVector2Array()


func is_valid() -> bool:
	return (
		not str(island_id).strip_edges().is_empty()
		and not display_name.strip_edges().is_empty()
		and half_extents.x >= 8.0
		and half_extents.y >= 8.0
		and is_finite(half_extents.x)
		and is_finite(half_extents.y)
		and _is_environment_id_valid()
		and is_finite(ambient_sunlight)
		and ambient_sunlight >= 0.0
		and ambient_sunlight <= 1.0
		and is_finite(ambient_temperature_c)
		and ambient_temperature_c >= -20.0
		and ambient_temperature_c <= 50.0
		and _animal_sites_are_valid()
		and angular_segments >= 48
		and radial_rings >= 16
		and generator_version >= 1
		and content_type in [&"handcrafted", &"procedural"]
		and _site_indices_are_valid(harvestable_tree_site_indices, tree_sites.size())
		and _site_indices_are_valid(harvestable_rock_site_indices, rock_sites.size())
		and _plant_fiber_sites_are_valid()
	)


func _site_indices_are_valid(indices: PackedInt32Array, site_count: int) -> bool:
	var seen: Dictionary = {}
	for index in indices:
		if index < 0 or index >= site_count or seen.has(index):
			return false
		seen[index] = true
	return true


func _plant_fiber_sites_are_valid() -> bool:
	for site in plant_fiber_sites:
		if not is_finite(site.x) or not is_finite(site.y):
			return false
	return true


func _animal_sites_are_valid() -> bool:
	if animal_sites.size() > 16:
		return false
	var seen: Dictionary = {}
	for site in animal_sites:
		if not is_finite(site.x) or not is_finite(site.y):
			return false
		var normalized: Vector2 = Vector2(site.x / half_extents.x, site.y / half_extents.y)
		if normalized.length() > 0.84:
			return false
		var key: String = "%.3f,%.3f" % [site.x, site.y]
		if seen.has(key):
			return false
		seen[key] = true
	return true


func _is_environment_id_valid() -> bool:
	var value: String = str(environment_id)
	if not value.begins_with("solarworld.environment.") or value.length() > 100:
		return false
	var suffix: String = value.trim_prefix("solarworld.environment.")
	if suffix.is_empty():
		return false
	for character in suffix:
		if not ("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.".contains(
			character
		)):
			return false
	return true
