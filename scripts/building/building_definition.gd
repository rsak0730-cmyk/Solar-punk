class_name BuildingDefinition
extends Resource

const VALID_ID_CHARACTERS: String = (
	"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ" + "0123456789_."
)

@export var building_id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var visual_kind: StringName = &""
@export var footprint: Vector2 = Vector2(2.4, 2.4)
@export_range(0.2, 6.0, 0.05) var collision_height: float = 2.0
@export_range(0.1, 2.0, 0.05) var maximum_surface_variation: float = 0.45
@export_range(0.25, 2.0, 0.25) var snap_size: float = 0.5
@export var workstation_id: StringName = &""
@export var energy_role: StringName = EnergyContract.ROLE_NONE
@export_range(0.0, 64.0, 0.5) var task_range_m: float = 0.0
@export_range(0.0, 20.0, 0.05) var rated_output_kw: float = 0.0
@export_range(0.0, 1.0, 0.01) var generator_efficiency: float = 0.0
@export_range(0.0, 100.0, 0.1) var storage_capacity_kwh: float = 0.0
@export_range(0.0, 32.0, 0.1) var connection_range_m: float = 0.0
@export_range(0.0, 20.0, 0.05) var consumer_power_kw: float = 0.0
@export_range(0.5, 1.0, 0.01) var charge_efficiency: float = 1.0
@export_range(0.5, 1.0, 0.01) var discharge_efficiency: float = 1.0
@export_range(0.0, 20.0, 0.05) var maximum_charge_kw: float = 0.0
@export_range(0.0, 20.0, 0.05) var maximum_discharge_kw: float = 0.0
@export var costs: Array[Dictionary] = []


func is_valid() -> bool:
	return (
		_is_domain_id(building_id, "solarworld.building.")
		and not display_name.strip_edges().is_empty()
		and (
			visual_kind
			in [
				&"platform",
				&"screen",
				&"canopy",
				&"workbench",
				&"solar_panel",
				&"wind_turbine",
				&"battery",
				&"wireless_relay",
				&"smart_workbench",
				&"resource_depot",
				&"transport_drone",
				&"fishing_drone",
				&"automated_sprinkler",
			]
		)
		and is_finite(footprint.x)
		and is_finite(footprint.y)
		and footprint.x >= 0.6
		and footprint.y >= 0.6
		and footprint.x <= 8.0
		and footprint.y <= 8.0
		and is_finite(collision_height)
		and collision_height >= 0.2
		and collision_height <= 8.0
		and is_finite(maximum_surface_variation)
		and maximum_surface_variation >= 0.0
		and maximum_surface_variation <= 2.0
		and is_finite(snap_size)
		and snap_size >= 0.25
		and snap_size <= 2.0
		and _workstation_id_is_valid()
		and _energy_spec_is_valid()
		and _automation_spec_is_valid()
		and _costs_are_valid()
	)


func _workstation_id_is_valid() -> bool:
	return str(workstation_id).is_empty() or _is_domain_id(workstation_id, "solarworld.station.")


func _energy_spec_is_valid() -> bool:
	if (
		not is_finite(rated_output_kw)
		or rated_output_kw < 0.0
		or not is_finite(generator_efficiency)
		or generator_efficiency < 0.0
		or generator_efficiency > 1.0
		or not is_finite(storage_capacity_kwh)
		or storage_capacity_kwh < 0.0
		or not is_finite(connection_range_m)
		or connection_range_m < 0.0
		or not is_finite(consumer_power_kw)
		or consumer_power_kw < 0.0
		or not is_finite(charge_efficiency)
		or charge_efficiency < 0.5
		or charge_efficiency > 1.0
		or not is_finite(discharge_efficiency)
		or discharge_efficiency < 0.5
		or discharge_efficiency > 1.0
		or not is_finite(maximum_charge_kw)
		or maximum_charge_kw < 0.0
		or not is_finite(maximum_discharge_kw)
		or maximum_discharge_kw < 0.0
	):
		return false
	match energy_role:
		EnergyContract.ROLE_NONE:
			return (
				rated_output_kw == 0.0
				and storage_capacity_kwh == 0.0
				and connection_range_m == 0.0
				and consumer_power_kw == 0.0
				and maximum_charge_kw == 0.0
				and maximum_discharge_kw == 0.0
			)
		EnergyContract.ROLE_SOLAR, EnergyContract.ROLE_WIND:
			return (
				rated_output_kw > 0.0
				and generator_efficiency > 0.0
				and connection_range_m >= 1.0
				and storage_capacity_kwh == 0.0
				and consumer_power_kw == 0.0
			)
		EnergyContract.ROLE_BATTERY:
			return (
				storage_capacity_kwh > 0.0
				and connection_range_m >= 1.0
				and maximum_charge_kw > 0.0
				and maximum_discharge_kw > 0.0
				and rated_output_kw == 0.0
				and consumer_power_kw == 0.0
			)
		EnergyContract.ROLE_RELAY:
			return (
				connection_range_m >= 1.0
				and rated_output_kw == 0.0
				and storage_capacity_kwh == 0.0
				and consumer_power_kw == 0.0
			)
		EnergyContract.ROLE_CONSUMER:
			return (
				consumer_power_kw > 0.0
				and connection_range_m >= 1.0
				and rated_output_kw == 0.0
				and storage_capacity_kwh == 0.0
				and maximum_charge_kw == 0.0
				and maximum_discharge_kw == 0.0
			)
	return false


func _automation_spec_is_valid() -> bool:
	if not is_finite(task_range_m) or task_range_m < 0.0 or task_range_m > 64.0:
		return false
	match visual_kind:
		&"transport_drone", &"fishing_drone":
			return task_range_m >= 4.0 and energy_role == EnergyContract.ROLE_CONSUMER
		&"automated_sprinkler":
			return task_range_m >= 1.0 and energy_role == EnergyContract.ROLE_CONSUMER
		&"resource_depot":
			return task_range_m == 0.0 and energy_role == EnergyContract.ROLE_NONE
	return task_range_m == 0.0


func _costs_are_valid() -> bool:
	if costs.is_empty() or costs.size() > 8:
		return false
	var seen: Dictionary = {}
	for cost in costs:
		if cost.size() != 2 or not cost.has("item_id") or not cost.has("quantity"):
			return false
		var raw_item_id: Variant = cost.get("item_id")
		var raw_quantity: Variant = cost.get("quantity")
		if (
			not _is_text_id(raw_item_id)
			or not _is_domain_id(StringName(str(raw_item_id)), "solarworld.material.")
			or not _is_integer(raw_quantity)
			or int(raw_quantity) < 1
			or int(raw_quantity) > 999
		):
			return false
		var item_id: StringName = StringName(str(raw_item_id))
		if seen.has(item_id):
			return false
		seen[item_id] = true
	return true


func _is_domain_id(value: StringName, prefix: String) -> bool:
	var text: String = str(value)
	if not text.begins_with(prefix) or text.length() > 100:
		return false
	var suffix: String = text.trim_prefix(prefix)
	if suffix.is_empty():
		return false
	for character in suffix:
		if not VALID_ID_CHARACTERS.contains(character):
			return false
	return true


func _is_text_id(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING or typeof(value) == TYPE_STRING_NAME


func _is_integer(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) != TYPE_FLOAT:
		return false
	var number: float = float(value)
	return is_finite(number) and absf(number) <= 9007199254740991.0 and floorf(number) == number
