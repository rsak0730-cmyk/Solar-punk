class_name IslandFeatureServices
extends Node

var fishing_runtime: IslandFishingRuntime
var automation_runtime: IslandAutomationRuntime


func configure(
	island: IslandScene, building_catalog: BuildingCatalog, energy_runtime: IslandEnergyRuntime
) -> bool:
	if island == null or building_catalog == null or energy_runtime == null:
		return false
	var fishing_spots_root: Node3D = island.get_node_or_null("FishingSpots") as Node3D
	if fishing_spots_root == null:
		return false
	fishing_runtime = IslandFishingRuntime.new()
	fishing_runtime.name = "FishingRuntime"
	add_child(fishing_runtime)
	if not fishing_runtime.configure(island, fishing_spots_root):
		return false
	automation_runtime = IslandAutomationRuntime.new()
	automation_runtime.name = "AutomationRuntime"
	add_child(automation_runtime)
	return automation_runtime.configure(island, building_catalog, energy_runtime, fishing_runtime)


func get_automation_runtime() -> IslandAutomationRuntime:
	return automation_runtime if is_instance_valid(automation_runtime) else null


func simulate(delta: float) -> void:
	if is_instance_valid(fishing_runtime):
		fishing_runtime.simulate(delta)
	if is_instance_valid(automation_runtime):
		automation_runtime.simulate(delta)


func refresh_structures() -> void:
	if is_instance_valid(automation_runtime):
		automation_runtime.refresh_structures()


func reset_runtime_state() -> void:
	if is_instance_valid(fishing_runtime):
		fishing_runtime.reset_runtime_state()
	if is_instance_valid(automation_runtime):
		automation_runtime.reset_runtime_state()


func serialize_state() -> Dictionary:
	var state: Dictionary = {}
	if is_instance_valid(fishing_runtime):
		state["fishing"] = fishing_runtime.serialize_state()
	if is_instance_valid(automation_runtime):
		state["automation"] = automation_runtime.serialize_state()
	return state


func can_restore_state(state: Variant, structure_states: Variant) -> bool:
	return (
		is_instance_valid(fishing_runtime)
		and fishing_runtime.can_restore_state(
			state.get("fishing", {}) if state is Dictionary else null
		)
		and is_instance_valid(automation_runtime)
		and automation_runtime.can_restore_state(
			state.get("automation", {}) if state is Dictionary else null, structure_states
		)
	)


func restore_state(state: Dictionary) -> bool:
	if not is_instance_valid(fishing_runtime) or not is_instance_valid(automation_runtime):
		return false
	if not fishing_runtime.restore_state(state.get("fishing", {})):
		return false
	automation_runtime.refresh_structures()
	return automation_runtime.restore_state(state.get("automation", {}))
