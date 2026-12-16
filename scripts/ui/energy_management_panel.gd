class_name EnergyManagementPanel
extends PanelContainer

signal close_requested
signal visualization_toggled(enabled: bool)

var _summary_label: Label
var _devices_label: Label
var _visualization_button: Button


func _ready() -> void:
	_build_interface()


func update_state(state: Dictionary) -> void:
	if not is_instance_valid(_summary_label) or not is_instance_valid(_devices_label):
		return
	if state.is_empty():
		_summary_label.text = "Energy services are unavailable."
		_devices_label.text = "No island power status was received."
		return
	var hour: float = float(state.get("time_of_day_hours", 0.0))
	var hour_number: int = posmod(floori(hour), 24)
	var minute_number: int = clampi(roundi((hour - floorf(hour)) * 60.0), 0, 59)
	var weather_name: String = str(state.get("weather", "Unknown"))
	var generation_kw: float = float(state.get("generation_kw", 0.0))
	var consumption_kw: float = float(state.get("consumption_kw", 0.0))
	var requested_kw: float = float(state.get("requested_consumption_kw", 0.0))
	var stored_kwh: float = float(state.get("stored_energy_kwh", 0.0))
	var capacity_kwh: float = float(state.get("battery_capacity_kwh", 0.0))
	var sunlight_percent: int = roundi(float(state.get("sunlight_factor", 0.0)) * 100.0)
	var device_rows: Variant = state.get("devices", [])
	var status_lines: PackedStringArray = PackedStringArray()
	if device_rows is Array:
		for device in device_rows:
			if not device is Dictionary:
				continue
			_append_device_status(status_lines, device)
	_summary_label.text = (
		(
			"Generation %.2f kW · Consumption %.2f / %.2f kW\n"
			+ "Stored %.2f / %.2f kWh\nNetwork: %s (%d)\n"
			+ "%02d:%02d · %s · Sunlight %d%% · Wind %.1f m/s"
		)
		% [
			generation_kw,
			consumption_kw,
			requested_kw,
			stored_kwh,
			capacity_kwh,
			str(state.get("network_status", "Unknown")),
			int(state.get("network_count", 0)),
			hour_number,
			minute_number,
			weather_name,
			sunlight_percent,
			float(state.get("wind_speed_mps", 0.0)),
		]
	)
	_devices_label.text = (
		"No energy structures are installed."
		if status_lines.is_empty()
		else "\n".join(status_lines)
	)


func get_summary_text() -> String:
	return _summary_label.text if is_instance_valid(_summary_label) else ""


func get_devices_text() -> String:
	return _devices_label.text if is_instance_valid(_devices_label) else ""


func _build_interface() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 8)
	scroll.add_child(layout)
	var heading := HBoxContainer.new()
	var title := Label.new()
	title.text = "Renewable Energy"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.76, 0.94, 0.83, 1.0))
	title.add_theme_font_size_override("font_size", 18)
	heading.add_child(title)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(76.0, 38.0)
	close_button.pressed.connect(func() -> void: close_requested.emit())
	heading.add_child(close_button)
	layout.add_child(heading)
	layout.add_child(_make_label("Island power summary"))
	_summary_label = _make_label("Waiting for the island energy network.")
	_summary_label.custom_minimum_size = Vector2(0.0, 122.0)
	_summary_label.add_theme_color_override("font_color", Color(0.91, 0.95, 0.91, 1.0))
	layout.add_child(_summary_label)
	layout.add_child(_make_label("Generators, storage and machines"))
	_devices_label = _make_label("No energy structures are installed.")
	_devices_label.custom_minimum_size = Vector2(0.0, 156.0)
	_devices_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.56, 1.0))
	layout.add_child(_devices_label)
	_visualization_button = Button.new()
	_visualization_button.text = "Show wireless network links"
	_visualization_button.toggle_mode = true
	_visualization_button.custom_minimum_size = Vector2(0.0, 42.0)
	_visualization_button.toggled.connect(_on_visualization_toggled)
	layout.add_child(_visualization_button)
	visible = false


func _append_device_status(status_lines: PackedStringArray, device: Dictionary) -> void:
	var display_name: String = str(device.get("display_name", "Energy device"))
	var role: StringName = StringName(str(device.get("role", "")))
	var status: String = str(device.get("status", "Unknown"))
	if role in [EnergyContract.ROLE_SOLAR, EnergyContract.ROLE_WIND]:
		status_lines.append(
			"%s · %s · %.2f kW" % [display_name, status, float(device.get("output_kw", 0.0))]
		)
	elif role == EnergyContract.ROLE_BATTERY:
		(
			status_lines
			. append(
				(
					"%s · %s · %.2f / %.2f kWh"
					% [
						display_name,
						status,
						float(device.get("stored_kwh", 0.0)),
						float(device.get("capacity_kwh", 0.0)),
					]
				)
			)
		)
	elif role == EnergyContract.ROLE_CONSUMER:
		var availability: String = (
			"POWER AVAILABLE" if bool(device.get("powered", false)) else "NO POWER"
		)
		status_lines.append(
			"%s · %s · %.2f kW" % [display_name, availability, float(device.get("power_kw", 0.0))]
		)
	else:
		status_lines.append("%s · %s" % [display_name, status])


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _on_visualization_toggled(enabled: bool) -> void:
	_visualization_button.text = (
		"Hide wireless network links" if enabled else "Show wireless network links"
	)
	visualization_toggled.emit(enabled)
