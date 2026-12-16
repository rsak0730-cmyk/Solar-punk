class_name PlacedStructure
extends Interactable

@export var definition: BuildingDefinition
@export var structure_id: StringName = &""
@export_range(0, 3, 1) var rotation_steps: int = 0
@export var placement_mode: StringName = &"free"

var is_preview: bool = false
var _preview_valid: bool = true
var _collision_body: StaticBody3D
var _rotor_visual: Node3D
var _wind_speed_mps: float = 0.0
var _energy_powered: bool = false
var _energy_status: String = "Standby"
var _energy_output_kw: float = 0.0
var _battery_charge_fraction: float = 0.0
var _energy_indicator: MeshInstance3D
var _battery_charge_bars: Array[MeshInstance3D] = []
var _automation_drone_visual: Node3D
var _automation_rotors: Array[Node3D] = []
var _automation_active: bool = false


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


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if is_instance_valid(_rotor_visual):
		var rotation_rate: float = clampf(_wind_speed_mps * 0.13, 0.0, 2.4)
		_rotor_visual.rotate(Vector3.FORWARD, rotation_rate * delta)
	if _automation_active:
		for rotor in _automation_rotors:
			if is_instance_valid(rotor):
				rotor.rotate(Vector3.UP, 8.0 * delta)


func is_interaction_available(_actor: Node) -> bool:
	if is_preview or definition == null:
		return false
	return (
		not str(definition.workstation_id).is_empty()
		or AutomationContract.get_device_kind(definition) != &""
	)


func get_interaction_prompt(_actor: Node) -> String:
	if not is_interaction_available(null):
		return ""
	var device_kind: StringName = AutomationContract.get_device_kind(definition)
	if device_kind != &"":
		if definition.energy_role == EnergyContract.ROLE_CONSUMER and not _energy_powered:
			return "Manage %s · Needs power" % definition.display_name
		return "Manage %s" % definition.display_name
	if definition.energy_role == EnergyContract.ROLE_CONSUMER and not _energy_powered:
		return "%s · Needs power" % definition.display_name
	return "Use %s" % definition.display_name


func is_energy_powered() -> bool:
	return _energy_powered


func get_energy_status() -> String:
	return _energy_status


func set_energy_state(state: Dictionary) -> void:
	_energy_powered = bool(state.get("powered", false))
	_energy_status = str(state.get("status", "Standby"))
	_energy_output_kw = maxf(0.0, float(state.get("output_kw", 0.0)))
	_wind_speed_mps = maxf(0.0, float(state.get("wind_speed_mps", 0.0)))
	_battery_charge_fraction = clampf(float(state.get("charge_fraction", 0.0)), 0.0, 1.0)
	_update_energy_visuals()


func set_automation_state(state: Dictionary) -> void:
	_automation_active = bool(state.get("active", false)) and _energy_powered
	if (
		not _automation_active
		and not bool(state.get("in_flight", false))
		and is_instance_valid(_automation_drone_visual)
	):
		_automation_drone_visual.position = Vector3(0.0, 1.35, 0.0)


func set_automation_flight_position(world_position: Vector3, active: bool) -> void:
	if not is_instance_valid(_automation_drone_visual):
		return
	_automation_drone_visual.global_position = world_position
	_automation_active = active and _energy_powered


func perform_interaction(_actor: Node) -> Dictionary:
	if not is_interaction_available(_actor):
		return {"ok": false, "error": "This structure has no usable interaction."}
	var device_kind: StringName = AutomationContract.get_device_kind(definition)
	if device_kind != &"":
		return {
			"ok": true,
			"structure_id": structure_id,
			"device_kind": device_kind,
			"feedback":
			(
				"%s selected. Use the Automation panel to inspect or configure it."
				% definition.display_name
			),
		}
	if definition.energy_role == EnergyContract.ROLE_CONSUMER and not _energy_powered:
		return {
			"ok": false, "error": "This machine cannot operate without sufficient network power."
		}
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
		&"solar_panel":
			_build_solar_panel()
		&"wind_turbine":
			_build_wind_turbine()
		&"battery":
			_build_battery()
		&"wireless_relay":
			_build_wireless_relay()
		&"smart_workbench":
			_build_smart_workbench()
		&"resource_depot":
			_build_resource_depot()
		&"transport_drone":
			_build_automation_drone(false)
		&"fishing_drone":
			_build_automation_drone(true)
		&"automated_sprinkler":
			_build_automated_sprinkler()
	_refresh_preview_materials()


func _build_resource_depot() -> void:
	var width: float = definition.footprint.x
	var depth: float = definition.footprint.y
	_add_box(
		"DepotCrate",
		Vector3(width - 0.16, 0.82, depth - 0.16),
		Vector3(0.0, 0.52, 0.0),
		Color(0.45, 0.32, 0.20, 1.0)
	)
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			_add_box(
				"DepotCorner%s%s" % [str(x_sign), str(z_sign)],
				Vector3(0.11, 0.95, 0.11),
				Vector3(x_sign * (width * 0.5 - 0.12), 0.52, z_sign * (depth * 0.5 - 0.12)),
				Color(0.29, 0.22, 0.16, 1.0)
			)
	for shelf_index in range(3):
		var shelf_y: float = 0.34 + float(shelf_index) * 0.20
		_add_box(
			"DepotFrontSlat%02d" % shelf_index,
			Vector3(width - 0.24, 0.075, 0.07),
			Vector3(0.0, shelf_y, -depth * 0.5 + 0.07),
			Color(0.64, 0.49, 0.30, 1.0)
		)
	_add_box(
		"DepotLid",
		Vector3(width, 0.14, depth),
		Vector3(0.0, 1.02, 0.0),
		Color(0.36, 0.27, 0.18, 1.0)
	)
	_add_sphere(
		"DepotReadyIndicator", 0.09, Vector3(0.0, 1.15, -depth * 0.42), Color(0.26, 0.79, 0.68, 1.0)
	)
	_add_collision_box(Vector3(width - 0.08, 0.96, depth - 0.08), Vector3(0.0, 0.52, 0.0))


func _build_automation_drone(is_fishing_drone: bool) -> void:
	_automation_drone_visual = Node3D.new()
	_automation_drone_visual.name = (
		"FishingDroneVisual" if is_fishing_drone else "TransportDroneVisual"
	)
	_automation_drone_visual.position = Vector3(0.0, 1.35, 0.0)
	add_child(_automation_drone_visual)
	var body_color: Color = (
		Color(0.20, 0.62, 0.70, 1.0) if is_fishing_drone else Color(0.55, 0.68, 0.43, 1.0)
	)
	_add_sphere("DroneHull", 0.36, Vector3(0.0, 0.0, 0.0), body_color, _automation_drone_visual)
	_add_box(
		"DroneSensor",
		Vector3(0.19, 0.09, 0.15),
		Vector3(0.0, -0.02, -0.30),
		Color(0.94, 0.78, 0.39, 1.0),
		_automation_drone_visual
	)
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			var rotor_position := Vector3(x_sign * 0.48, 0.08, z_sign * 0.42)
			var arm := _add_box(
				"DroneArm%s%s" % [str(x_sign), str(z_sign)],
				Vector3(0.62, 0.07, 0.08),
				Vector3(x_sign * 0.25, 0.02, z_sign * 0.20),
				Color(0.36, 0.43, 0.39, 1.0),
				_automation_drone_visual
			)
			arm.rotation.y = 0.35 * x_sign * z_sign
			var rotor := Node3D.new()
			rotor.name = "DroneRotor%s%s" % [str(x_sign), str(z_sign)]
			rotor.position = rotor_position
			_automation_drone_visual.add_child(rotor)
			_add_box(
				"PropellerBlade",
				Vector3(0.62, 0.035, 0.08),
				Vector3.ZERO,
				Color(0.82, 0.88, 0.75, 1.0),
				rotor
			)
			_automation_rotors.append(rotor)
	_energy_indicator = _add_energy_indicator(Vector3(0.0, 0.95, 0.0), self)
	_add_collision_box(Vector3(0.7, 0.35, 0.7), Vector3(0.0, 0.20, 0.0))


func _build_automated_sprinkler() -> void:
	var width: float = definition.footprint.x
	_add_cylinder(
		"SprinklerBase", 0.18, width * 0.42, Vector3(0.0, 0.10, 0.0), Color(0.40, 0.34, 0.24, 1.0)
	)
	_add_cylinder(
		"SprinklerStem", 0.92, 0.09, Vector3(0.0, 0.62, 0.0), Color(0.48, 0.63, 0.56, 1.0)
	)
	_add_cylinder(
		"SprinklerHead", 0.13, 0.25, Vector3(0.0, 1.12, 0.0), Color(0.30, 0.64, 0.68, 1.0)
	)
	for arm_index in range(4):
		var angle: float = TAU * float(arm_index) / 4.0
		var arm := _add_box(
			"SprayArm%02d" % arm_index,
			Vector3(0.74, 0.055, 0.075),
			Vector3(cos(angle) * 0.36, 1.11, sin(angle) * 0.36),
			Color(0.26, 0.52, 0.57, 1.0)
		)
		arm.rotation.y = -angle
	_energy_indicator = _add_energy_indicator(Vector3(0.0, 1.30, 0.0), self)
	_add_collision_box(Vector3(0.42, 1.24, 0.42), Vector3(0.0, 0.62, 0.0))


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


func _build_solar_panel() -> void:
	var width: float = definition.footprint.x
	var depth: float = definition.footprint.y
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			_add_box(
				"SolarArrayLeg%s%s" % [str(x_sign), str(z_sign)],
				Vector3(0.11, 0.76, 0.11),
				Vector3(x_sign * (width * 0.38), 0.39, z_sign * (depth * 0.36)),
				Color(0.55, 0.61, 0.60, 1.0)
			)
	var array_root := Node3D.new()
	array_root.name = "TiltedSolarArray"
	array_root.position = Vector3(0.0, 0.80, 0.0)
	array_root.rotation.x = -0.22
	add_child(array_root)
	_add_box(
		"SolarArrayFrame",
		Vector3(width - 0.28, 0.10, depth - 0.28),
		Vector3.ZERO,
		Color(0.63, 0.69, 0.67, 1.0),
		array_root
	)
	var cell_columns: int = 3
	var cell_rows: int = 2
	var cell_width: float = (width - 0.46) / float(cell_columns)
	var cell_depth: float = (depth - 0.46) / float(cell_rows)
	for column in range(cell_columns):
		for row in range(cell_rows):
			var cell_x: float = -width * 0.5 + 0.23 + cell_width * (float(column) + 0.5)
			var cell_z: float = -depth * 0.5 + 0.23 + cell_depth * (float(row) + 0.5)
			_add_box(
				"PhotovoltaicCell%02d%02d" % [column, row],
				Vector3(cell_width - 0.035, 0.045, cell_depth - 0.035),
				Vector3(cell_x, 0.075, cell_z),
				(
					Color(0.10, 0.31, 0.47, 1.0)
					if (column + row) % 2 == 0
					else Color(0.13, 0.40, 0.56, 1.0)
				),
				array_root
			)
	_energy_indicator = _add_energy_indicator(Vector3(width * 0.40, 0.72, -depth * 0.34), self)
	_add_collision_box(Vector3(width - 0.12, 0.20, depth - 0.12), Vector3(0.0, 0.89, 0.0))
	for x_sign in [-1.0, 1.0]:
		for z_sign in [-1.0, 1.0]:
			_add_collision_box(
				Vector3(0.11, 0.76, 0.11),
				Vector3(x_sign * (width * 0.38), 0.39, z_sign * (depth * 0.36))
			)


func _build_wind_turbine() -> void:
	var mast_height: float = definition.collision_height - 0.55
	_add_cylinder(
		"WindTurbineMast",
		mast_height,
		0.13,
		Vector3(0.0, mast_height * 0.5, 0.0),
		Color(0.63, 0.68, 0.64, 1.0)
	)
	_rotor_visual = Node3D.new()
	_rotor_visual.name = "WindRotor"
	_rotor_visual.position = Vector3(0.0, mast_height, 0.0)
	add_child(_rotor_visual)
	_add_sphere("RotorHub", 0.22, Vector3.ZERO, Color(0.92, 0.77, 0.40, 1.0), _rotor_visual)
	for blade_index in range(3):
		var blade := _add_box(
			"RotorBlade%02d" % blade_index,
			Vector3(0.17, 1.28, 0.10),
			Vector3(0.0, 0.76, 0.0),
			Color(0.84, 0.90, 0.84, 1.0),
			_rotor_visual
		)
		blade.rotation.z = TAU * float(blade_index) / 3.0
	_energy_indicator = _add_energy_indicator(Vector3(0.0, mast_height + 0.04, 0.19), _rotor_visual)
	_add_collision_box(Vector3(0.34, mast_height, 0.34), Vector3(0.0, mast_height * 0.5, 0.0))


func _build_battery() -> void:
	var width: float = definition.footprint.x
	var depth: float = definition.footprint.y
	_add_box(
		"BatteryBase",
		Vector3(width - 0.12, 0.16, depth - 0.12),
		Vector3(0.0, 0.08, 0.0),
		Color(0.34, 0.39, 0.38, 1.0)
	)
	_add_box(
		"BatteryHousing",
		Vector3(width * 0.72, 1.20, depth * 0.72),
		Vector3(0.0, 0.76, 0.0),
		Color(0.19, 0.27, 0.31, 1.0)
	)
	_add_box(
		"BatteryFace",
		Vector3(width * 0.48, 0.84, 0.07),
		Vector3(0.0, 0.78, depth * 0.38),
		Color(0.11, 0.17, 0.21, 1.0)
	)
	_battery_charge_bars.clear()
	for bar_index in range(4):
		_battery_charge_bars.append(
			_add_box(
				"BatteryCharge%02d" % bar_index,
				Vector3(width * 0.36, 0.11, 0.09),
				Vector3(0.0, 0.47 + float(bar_index) * 0.20, depth * 0.43),
				Color(0.16, 0.76, 0.46, 1.0)
			)
		)
	_energy_indicator = _add_energy_indicator(Vector3(width * 0.28, 1.42, -depth * 0.23), self)
	_add_collision_box(Vector3(width * 0.75, 1.25, depth * 0.75), Vector3(0.0, 0.72, 0.0))


func _build_wireless_relay() -> void:
	var pole_height: float = definition.collision_height
	_add_cylinder(
		"RelayMast",
		pole_height,
		0.09,
		Vector3(0.0, pole_height * 0.5, 0.0),
		Color(0.43, 0.36, 0.26, 1.0)
	)
	for ring_index in range(2):
		var ring_instance := MeshInstance3D.new()
		ring_instance.name = "RelaySignalRing%02d" % ring_index
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.34 + float(ring_index) * 0.20
		ring_mesh.outer_radius = ring_mesh.inner_radius + 0.07
		ring_mesh.radial_segments = 6
		ring_mesh.rings = 12
		ring_instance.mesh = ring_mesh
		ring_instance.position = Vector3(0.0, pole_height - 0.45 + float(ring_index) * 0.22, 0.0)
		ring_instance.material_override = _make_material(Color(0.20, 0.72, 0.78, 1.0))
		add_child(ring_instance)
	_energy_indicator = _add_energy_indicator(Vector3(0.0, pole_height - 0.06, 0.0), self)
	_add_collision_box(Vector3(0.22, pole_height, 0.22), Vector3(0.0, pole_height * 0.5, 0.0))


func _build_smart_workbench() -> void:
	_build_workbench()
	var top_y: float = 1.12
	_energy_indicator = _add_energy_indicator(Vector3(0.0, top_y, -0.42), self)
	_add_box(
		"WorkbenchPowerCell",
		Vector3(0.28, 0.18, 0.24),
		Vector3(-0.48, top_y + 0.06, 0.0),
		Color(0.13, 0.54, 0.56, 1.0)
	)


func _add_energy_indicator(position: Vector3, parent: Node3D) -> MeshInstance3D:
	return _add_sphere(
		"EnergyStatusIndicator", 0.11, position, Color(0.91, 0.36, 0.22, 1.0), parent
	)


func _update_energy_visuals() -> void:
	if is_instance_valid(_energy_indicator):
		var indicator_color: Color = (
			Color(0.18, 0.90, 0.52, 1.0)
			if _energy_powered or _energy_output_kw > 0.001
			else Color(0.94, 0.47, 0.23, 1.0)
		)
		var indicator_material: StandardMaterial3D = _make_material(indicator_color)
		indicator_material.emission_enabled = true
		indicator_material.emission = indicator_color
		indicator_material.emission_energy_multiplier = 1.4
		_energy_indicator.material_override = indicator_material
	for index in range(_battery_charge_bars.size()):
		var charged: bool = (
			float(index + 1) / float(_battery_charge_bars.size()) <= _battery_charge_fraction
		)
		var bar_color: Color = (
			Color(0.16, 0.82, 0.48, 1.0) if charged else Color(0.20, 0.28, 0.30, 1.0)
		)
		var bar_material: StandardMaterial3D = _make_material(bar_color)
		if charged:
			bar_material.emission_enabled = true
			bar_material.emission = bar_color
			bar_material.emission_energy_multiplier = 0.8
		(_battery_charge_bars[index] as MeshInstance3D).material_override = bar_material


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


func _add_box(
	node_name: String, box_size: Vector3, box_position: Vector3, color: Color, parent: Node3D = null
) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	mesh_instance.position = box_position
	mesh_instance.material_override = _make_material(color)
	var target_parent: Node3D = parent if is_instance_valid(parent) else self
	target_parent.add_child(mesh_instance)
	return mesh_instance


func _add_cylinder(
	node_name: String,
	cylinder_height: float,
	radius: float,
	cylinder_position: Vector3,
	color: Color
) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var cylinder_mesh := CylinderMesh.new()
	cylinder_mesh.top_radius = radius * 0.86
	cylinder_mesh.bottom_radius = radius
	cylinder_mesh.height = cylinder_height
	cylinder_mesh.radial_segments = 8
	mesh_instance.mesh = cylinder_mesh
	mesh_instance.position = cylinder_position
	mesh_instance.material_override = _make_material(color)
	add_child(mesh_instance)
	return mesh_instance


func _add_sphere(
	node_name: String, radius: float, sphere_position: Vector3, color: Color, parent: Node3D = null
) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = node_name
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = radius
	sphere_mesh.height = radius * 2.0
	sphere_mesh.radial_segments = 8
	sphere_mesh.rings = 4
	mesh_instance.mesh = sphere_mesh
	mesh_instance.position = sphere_position
	mesh_instance.material_override = _make_material(color)
	var target_parent: Node3D = parent if is_instance_valid(parent) else self
	target_parent.add_child(mesh_instance)
	return mesh_instance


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
