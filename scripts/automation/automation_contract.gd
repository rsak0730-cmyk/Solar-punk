class_name AutomationContract
extends RefCounted

const AUTOMATION_SCHEMA_VERSION: int = 1
const TRANSPORT_DRONE_BUILDING_ID: StringName = &"solarworld.building.transport_drone"
const FISHING_DRONE_BUILDING_ID: StringName = &"solarworld.building.fishing_drone"
const RESOURCE_DEPOT_BUILDING_ID: StringName = &"solarworld.building.resource_depot"
const SPRINKLER_BUILDING_ID: StringName = &"solarworld.building.automated_sprinkler"

const KIND_TRANSPORT: StringName = &"transport"
const KIND_FISHING: StringName = &"fishing"
const KIND_SPRINKLER: StringName = &"sprinkler"
const KIND_DEPOT: StringName = &"depot"

const PHASE_WAITING: StringName = &"waiting"
const PHASE_TO_SOURCE: StringName = &"to_source"
const PHASE_TO_DESTINATION: StringName = &"to_destination"

const MAX_DRONE_CARGO_UNITS: int = 6
const MAX_AUTOMATION_RANGE_M: float = 64.0
const MIN_TASK_INTERVAL_SECONDS: float = 1.0
const MAX_TASK_INTERVAL_SECONDS: float = 300.0
const MAX_PRIORITY: int = 9
const DEFAULT_OWNER_ID: StringName = &"player.local.1"


static func get_device_kind(building: Resource) -> StringName:
	if building == null:
		return &""
	var building_id: StringName = StringName(str(building.get("building_id")))
	match building_id:
		TRANSPORT_DRONE_BUILDING_ID:
			return KIND_TRANSPORT
		FISHING_DRONE_BUILDING_ID:
			return KIND_FISHING
		SPRINKLER_BUILDING_ID:
			return KIND_SPRINKLER
		RESOURCE_DEPOT_BUILDING_ID:
			return KIND_DEPOT
	return &""


static func is_drone_kind(kind: StringName) -> bool:
	return kind in [KIND_TRANSPORT, KIND_FISHING]
