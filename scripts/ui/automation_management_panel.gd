class_name AutomationManagementPanel
extends PanelContainer

signal close_requested
signal configure_job_requested(
	device_id: StringName,
	source_id: StringName,
	destination_id: StringName,
	filter_item_id: StringName,
	interval_seconds: float,
	priority: int
)
signal device_enabled_requested(device_id: StringName, enabled: bool)
signal clear_job_requested(device_id: StringName)
signal depot_store_requested(depot_id: StringName)
signal depot_withdraw_requested(depot_id: StringName)
signal panel_toggled(opened: bool)

var _scroll_container: ScrollContainer
var _layout: VBoxContainer
var _title_label: Label
var _device_prompt_label: Label
var _close_button: Button
var _task_actions: GridContainer
var _depot_actions: GridContainer
var _device_option: OptionButton
var _source_option: OptionButton
var _destination_option: OptionButton
var _filter_option: OptionButton
var _interval_spin: SpinBox
var _priority_spin: SpinBox
var _overview_label: Label
var _status_label: Label
var _configure_button: Button
var _toggle_button: Button
var _clear_button: Button
var _store_button: Button
var _withdraw_button: Button
var _current_font_size: int = 16
var _compact_layout: bool = false
var _devices: Array[Dictionary] = []
var _sources: Array[Dictionary] = []
var _destinations: Array[Dictionary] = []
var _depots: Array[Dictionary] = []
var _drafts: Dictionary = {}
var _selected_device_id: StringName = &""
var _suppress_selection_events: bool = false


static func create_panel(parent: Control, panel_style: StyleBox) -> AutomationManagementPanel:
	var panel := AutomationManagementPanel.new()
	panel.name = "AutomationPanel"
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -498.0
	panel.offset_top = 204.0
	panel.offset_right = -18.0
	panel.offset_bottom = -76.0
	panel.add_theme_stylebox_override("panel", panel_style)
	parent.add_child(panel)
	return panel


func _ready() -> void:
	_build_interface()
	get_viewport().size_changed.connect(_apply_responsive_style)
	_apply_responsive_style()


func get_effective_font_pixel_size() -> float:
	return float(_current_font_size) * _window_content_scale()


func _apply_responsive_style() -> void:
	if not is_instance_valid(_layout):
		return
	var window_size: Vector2i = DisplayServer.window_get_size()
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var physical_width: float = float(window_size.x) if window_size.x > 0 else viewport_size.x
	_compact_layout = physical_width < 720.0
	var content_scale: float = _window_content_scale()
	_current_font_size = maxi(14, roundi(16.0 / content_scale))
	_apply_font_size_overrides(_layout, content_scale)
	_layout.add_theme_constant_override("separation", 4 if _compact_layout else 7)
	_task_actions.columns = 1 if _compact_layout else 2
	_depot_actions.columns = 1 if _compact_layout else 2
	_task_actions.add_theme_constant_override("h_separation", 4)
	_task_actions.add_theme_constant_override("v_separation", 3 if _compact_layout else 4)
	_depot_actions.add_theme_constant_override("h_separation", 4)
	_depot_actions.add_theme_constant_override("v_separation", 3 if _compact_layout else 4)
	var touch_target_layout: bool = _is_touch_platform()
	var button_height: float = 52.0 if _compact_layout else (48.0 if touch_target_layout else 42.0)
	var field_height: float = 54.0 if _compact_layout else (48.0 if touch_target_layout else 40.0)
	_close_button.custom_minimum_size = (
		Vector2(92.0, 52.0)
		if _compact_layout
		else Vector2(76.0, 48.0 if touch_target_layout else 38.0)
	)
	_configure_button.custom_minimum_size = Vector2(0.0, button_height)
	for button in [_toggle_button, _clear_button, _store_button, _withdraw_button]:
		button.custom_minimum_size = Vector2(
			0.0, maxf(50.0, button_height) if _compact_layout else button_height
		)
	for control in [
		_device_option,
		_source_option,
		_destination_option,
		_filter_option,
		_interval_spin,
		_priority_spin,
	]:
		control.custom_minimum_size = Vector2(control.custom_minimum_size.x, field_height)
	_overview_label.visible = not _compact_layout or _devices.is_empty()
	if not _devices.is_empty():
		_refresh_selected_device()


func _apply_font_size_overrides(node: Node, content_scale: float) -> void:
	if node is Label:
		var base_size: float = 18.0 if node == _title_label else 16.0
		(node as Label).add_theme_font_size_override(
			"font_size", maxi(12, roundi(base_size / content_scale))
		)
	elif node is Button or node is SpinBox:
		(node as Control).add_theme_font_size_override(
			"font_size", maxi(12, roundi(14.0 / content_scale))
		)
	for child in node.get_children():
		_apply_font_size_overrides(child, content_scale)


func _window_content_scale() -> float:
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var window_size: Vector2i = DisplayServer.window_get_size()
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0 or window_size.x <= 0 or window_size.y <= 0:
		return 1.0
	var horizontal_scale: float = float(window_size.x) / viewport_size.x
	var vertical_scale: float = float(window_size.y) / viewport_size.y
	return clampf(minf(horizontal_scale, vertical_scale), 0.25, 1.0)


func _is_touch_platform() -> bool:
	return OS.get_name() in ["Android", "iOS"] or DisplayServer.is_touchscreen_available()


func update_state(state: Dictionary) -> void:
	_store_selected_draft()
	_devices = _dictionary_rows(state.get("devices", []))
	_sources = _dictionary_rows(state.get("sources", []))
	_destinations = _dictionary_rows(state.get("destinations", []))
	_depots = _dictionary_rows(state.get("depots", []))
	if is_instance_valid(_overview_label):
		var lines: PackedStringArray = PackedStringArray()
		for device in _devices:
			(
				lines
				. append(
					(
						"%s · %s · %s"
						% [
							str(device.get("display_name", "Device")),
							str(device.get("status", "Unknown")),
							"powered" if bool(device.get("powered", false)) else "no power",
						]
					)
				)
			)
		_overview_label.text = (
			"No automation devices are installed. Build a Resource Depot and a powered drone or Sprinkler."
			if lines.is_empty()
			else "\n".join(lines)
		)
	_refresh_device_options()


func select_device(device_id: StringName) -> void:
	_store_selected_draft()
	_selected_device_id = device_id
	_refresh_device_options()


func set_panel_open(opened: bool, device_id: StringName = &"") -> void:
	if device_id != &"":
		select_device(device_id)
	visible = opened
	panel_toggled.emit(opened)


func toggle_panel() -> void:
	set_panel_open(not visible)
	if visible:
		focus_initial_control()


func focus_initial_control() -> void:
	if visible and is_instance_valid(_close_button) and _close_button.visible:
		_close_button.grab_focus()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel"):
		return
	if event is InputEventKey and (event as InputEventKey).echo:
		return
	close_requested.emit()
	get_viewport().set_input_as_handled()


func get_selected_device_id() -> StringName:
	return _selected_device_id


func get_status_text() -> String:
	return _status_label.text if is_instance_valid(_status_label) else ""


func _store_selected_draft() -> void:
	if (
		_selected_device_id == &""
		or not is_instance_valid(_interval_spin)
		or not AutomationContract.is_drone_kind(
			StringName(str(_find_device(_selected_device_id).get("kind", "")))
		)
	):
		return
	_drafts[_selected_device_id] = {
		"source_id": _selected_option_id(_source_option),
		"destination_id": _selected_option_id(_destination_option),
		"filter_item_id": _selected_option_id(_filter_option),
		"interval_seconds": _interval_spin.value,
		"priority": int(_priority_spin.value),
	}


func _build_interface() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ACCESSIBILITY
	accessibility_name = "Automation and Fishing management"
	accessibility_description = (
		"Manage drone routes and schedules, fishing deliveries, "
		+ "automated watering, and depot transfers."
	)
	_scroll_container = ScrollContainer.new()
	_scroll_container.name = "AutomationScroll"
	_scroll_container.accessibility_name = "Automation management controls"
	_scroll_container.focus_mode = Control.FOCUS_ACCESSIBILITY
	_scroll_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll_container)

	_layout = VBoxContainer.new()
	_layout.name = "AutomationContent"
	_layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_layout.add_theme_constant_override("separation", 7)
	_scroll_container.add_child(_layout)

	var heading := HBoxContainer.new()
	_title_label = Label.new()
	_title_label.text = "Automation & Fishing"
	_title_label.accessibility_name = "Automation and Fishing"
	_title_label.focus_mode = Control.FOCUS_ACCESSIBILITY
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_color_override("font_color", Color(0.76, 0.94, 0.83, 1.0))
	heading.add_child(_title_label)
	_close_button = Button.new()
	_close_button.text = "Close"
	_close_button.accessibility_name = "Close automation and fishing panel"
	_close_button.accessibility_description = "Closes this management panel."
	_close_button.custom_minimum_size = Vector2(76.0, 38.0)
	_close_button.pressed.connect(func() -> void: close_requested.emit())
	heading.add_child(_close_button)
	_layout.add_child(heading)

	_overview_label = _make_label("Waiting for island automation state.")
	_overview_label.accessibility_name = "Installed automation devices"
	_overview_label.focus_mode = Control.FOCUS_ACCESSIBILITY
	_overview_label.custom_minimum_size = Vector2(0.0, 54.0)
	_layout.add_child(_overview_label)
	_device_prompt_label = _make_label("Select a device")
	_layout.add_child(_device_prompt_label)
	_device_option = _make_option()
	_device_option.accessibility_name = "Select an automation device"
	_device_option.accessibility_description = (
		"Choose an installed automation device " + "to inspect or configure."
	)
	_device_option.item_selected.connect(_on_device_selected)
	_layout.add_child(_device_option)
	_device_option.accessibility_labeled_by_nodes = [
		_device_option.get_path_to(_device_prompt_label)
	]
	_status_label = _make_label("Select a placed automation device.")
	_status_label.accessibility_name = "Selected device status"
	_status_label.accessibility_description = (
		"Reports the selected device, its power and task state, "
		+ "and its cargo or cistern contents."
	)
	_status_label.accessibility_live = AccessibilityServer.LIVE_POLITE
	_status_label.focus_mode = Control.FOCUS_ACCESSIBILITY
	_status_label.custom_minimum_size = Vector2(0.0, 62.0)
	_layout.add_child(_status_label)

	_source_option = _make_option()
	_source_option.item_selected.connect(_on_source_selected)
	_layout.add_child(_make_labeled_control("Source", _source_option))
	_destination_option = _make_option()
	_layout.add_child(_make_labeled_control("Resource Depot", _destination_option))
	_filter_option = _make_option()
	_layout.add_child(_make_labeled_control("Item filter", _filter_option))

	var schedule_row := HBoxContainer.new()
	_interval_spin = SpinBox.new()
	_interval_spin.min_value = AutomationContract.MIN_TASK_INTERVAL_SECONDS
	_interval_spin.max_value = AutomationContract.MAX_TASK_INTERVAL_SECONDS
	_interval_spin.step = 1.0
	_interval_spin.value = 10.0
	_interval_spin.suffix = " s"
	_interval_spin.accessibility_name = "Task interval in seconds"
	_interval_spin.focus_mode = Control.FOCUS_ALL
	_interval_spin.accessibility_description = (
		"Choose how many seconds pass between " + "drone task cycles."
	)
	_interval_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_priority_spin = SpinBox.new()
	_priority_spin.min_value = 0.0
	_priority_spin.max_value = AutomationContract.MAX_PRIORITY
	_priority_spin.step = 1.0
	_priority_spin.value = 0.0
	_priority_spin.prefix = "Priority "
	_priority_spin.accessibility_name = "Task priority"
	_priority_spin.focus_mode = Control.FOCUS_ALL
	_priority_spin.accessibility_description = (
		"Choose this drone's scheduling priority. " + "Lower numeric values run first."
	)
	_priority_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	schedule_row.add_child(_interval_spin)
	schedule_row.add_child(_priority_spin)
	_layout.add_child(schedule_row)

	_configure_button = Button.new()
	_configure_button.text = "Save route and schedule"
	_configure_button.accessibility_name = "Save route and schedule"
	_configure_button.accessibility_description = (
		"Applies the selected source, Resource Depot, item filter, " + "interval, and priority."
	)
	_configure_button.custom_minimum_size = Vector2(0.0, 42.0)
	_configure_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_configure_button.pressed.connect(_on_configure_pressed)
	_layout.add_child(_configure_button)

	_task_actions = _make_action_grid()
	_toggle_button = Button.new()
	_toggle_button.text = "Start"
	_toggle_button.accessibility_name = "Start task"
	_toggle_button.accessibility_description = "Starts or pauses the selected device task."
	_toggle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toggle_button.pressed.connect(_on_toggle_pressed)
	_task_actions.add_child(_toggle_button)
	_clear_button = Button.new()
	_clear_button.text = "Clear task"
	_clear_button.accessibility_name = "Clear task"
	_clear_button.accessibility_description = (
		"Removes the selected drone route when " + "its cargo is empty."
	)
	_clear_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear_button.pressed.connect(_on_clear_pressed)
	_task_actions.add_child(_clear_button)
	_layout.add_child(_task_actions)

	_depot_actions = _make_action_grid()
	_store_button = Button.new()
	_store_button.text = "Store pack items"
	_store_button.accessibility_name = "Store pack items"
	_store_button.accessibility_description = "Transfers eligible inventory items to this depot."
	_store_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_store_button.pressed.connect(_on_store_pressed)
	_depot_actions.add_child(_store_button)
	_withdraw_button = Button.new()
	_withdraw_button.text = "Take depot items"
	_withdraw_button.accessibility_name = "Take depot items"
	_withdraw_button.accessibility_description = (
		"Transfers available depot items " + "into the player pack."
	)
	_withdraw_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_withdraw_button.pressed.connect(_on_withdraw_pressed)
	_depot_actions.add_child(_withdraw_button)
	_layout.add_child(_depot_actions)
	visible = false


func _refresh_device_options() -> void:
	if not is_instance_valid(_device_option):
		return
	_suppress_selection_events = true
	_device_option.clear()
	for device in _devices:
		var structure_id: StringName = StringName(str(device.get("structure_id", "")))
		_device_option.add_item(
			(
				"%s · %s"
				% [str(device.get("display_name", "Device")), str(device.get("status", "Unknown"))]
			)
		)
		_device_option.set_item_metadata(_device_option.item_count - 1, structure_id)
	if _selected_device_id == &"" or _find_device(_selected_device_id).is_empty():
		_selected_device_id = (
			StringName(str(_devices[0].get("structure_id", ""))) if not _devices.is_empty() else &""
		)
	_select_option(_device_option, _selected_device_id)
	_suppress_selection_events = false
	_refresh_selected_device()


func _refresh_selected_device() -> void:
	var device: Dictionary = _find_device(_selected_device_id)
	_overview_label.visible = not _compact_layout or _devices.is_empty()
	if device.is_empty():
		_status_label.text = "No automation device is available on this island."
		_source_option.get_parent().visible = false
		_destination_option.get_parent().visible = false
		_filter_option.get_parent().visible = false
		_interval_spin.get_parent().visible = false
		_configure_button.visible = false
		_toggle_button.visible = false
		_clear_button.visible = false
		_store_button.visible = false
		_withdraw_button.visible = false
		return
	var kind: StringName = StringName(str(device.get("kind", "")))
	var configured: bool = bool(device.get("configured", false))
	var enabled: bool = bool(device.get("enabled", false))
	var powered: bool = bool(device.get("powered", false))
	var status: String = str(device.get("status", "Unknown"))
	var cargo_count: int = int(device.get("cargo_quantity", 0))
	var cargo_capacity: int = int(device.get("cargo_capacity", 0))
	_status_label.text = (
		(
			"%s\nPower: %s · Task: %s · Cargo: %d / %d"
			% [
				status,
				"available" if powered else "unavailable",
				"running" if enabled else "paused",
				cargo_count,
				cargo_capacity,
			]
		)
		if _compact_layout
		else (
			"%s · %s\nPower: %s · Task: %s\nCargo: %d / %d units"
			% [
				str(device.get("display_name", "Device")),
				status,
				"available" if powered else "unavailable",
				"running" if enabled else "paused",
				cargo_count,
				cargo_capacity,
			]
		)
	)
	var is_drone: bool = AutomationContract.is_drone_kind(kind)
	var is_sprinkler: bool = kind == AutomationContract.KIND_SPRINKLER
	var is_depot: bool = kind == AutomationContract.KIND_DEPOT
	_source_option.get_parent().visible = is_drone
	_destination_option.get_parent().visible = is_drone
	_filter_option.get_parent().visible = is_drone
	_interval_spin.get_parent().visible = is_drone
	_configure_button.visible = is_drone
	_toggle_button.visible = is_drone or is_sprinkler
	_clear_button.visible = is_drone and configured
	_store_button.visible = is_depot
	_withdraw_button.visible = is_depot
	if is_drone:
		_refresh_route_options(device)
		_configure_button.disabled = (
			_source_option.item_count == 0 or _destination_option.item_count == 0
		)
		_toggle_button.disabled = not configured
		_toggle_button.text = "Pause task" if enabled else "Start task"
		_toggle_button.accessibility_name = _toggle_button.text
		_clear_button.disabled = cargo_count > 0
	elif is_sprinkler:
		_status_label.text = (
			(
				"%s\nPower: %s · Cistern: %d units"
				% [
					status,
					"available" if powered else "unavailable",
					int(device.get("water_units", 0)),
				]
			)
			if _compact_layout
			else (
				"%s · %s\nPower: %s · Cistern: %d units"
				% [
					str(device.get("display_name", "Automated Sprinkler")),
					status,
					"available" if powered else "unavailable",
					int(device.get("water_units", 0)),
				]
			)
		)
		_toggle_button.disabled = false
		_toggle_button.text = "Pause watering" if enabled else "Start watering"
		_toggle_button.accessibility_name = _toggle_button.text
	else:
		var depot: Dictionary = _find_depot(_selected_device_id)
		var nearby: bool = bool(depot.get("nearby", false))
		var item_count: int = int(depot.get("item_count", 0))
		var slot_capacity: int = int(depot.get("slot_capacity", 0))
		_status_label.text = (
			(
				"%d items · %d slots\n%s"
				% [
					item_count,
					slot_capacity,
					"Within 4.5 m" if nearby else "Move within 4.5 m to transfer items.",
				]
			)
			if _compact_layout
			else (
				"%s · %d items stored across %d slots\n%s"
				% [
					str(depot.get("display_name", "Resource Depot")),
					item_count,
					slot_capacity,
					"Within 4.5 m" if nearby else "Move within 4.5 m to transfer items.",
				]
			)
		)
		_store_button.disabled = not nearby
		_withdraw_button.disabled = not nearby or item_count == 0


func _refresh_route_options(device: Dictionary) -> void:
	var kind: StringName = StringName(str(device.get("kind", "")))
	var matching_sources: Array[Dictionary] = []
	for source in _sources:
		if StringName(str(source.get("kind", ""))) == kind:
			matching_sources.append(source)
	var job_source_id: StringName = StringName(str(device.get("source_id", "")))
	var job_destination_id: StringName = StringName(str(device.get("destination_id", "")))
	var job_filter_id: StringName = StringName(str(device.get("filter_item_id", "")))
	var draft: Dictionary = _drafts.get(_selected_device_id, {})
	var selected_source_id: StringName = StringName(str(draft.get("source_id", job_source_id)))
	if not _contains_id(matching_sources, selected_source_id):
		selected_source_id = (
			StringName(str(matching_sources[0].get("source_id", "")))
			if not matching_sources.is_empty()
			else &""
		)
	_suppress_selection_events = true
	_source_option.clear()
	for source in matching_sources:
		_source_option.add_item(str(source.get("display_name", "Source")))
		_source_option.set_item_metadata(
			_source_option.item_count - 1, StringName(str(source.get("source_id", "")))
		)
	_select_option(_source_option, selected_source_id)
	_destination_option.clear()
	for destination in _destinations:
		_destination_option.add_item(str(destination.get("display_name", "Resource Depot")))
		_destination_option.set_item_metadata(
			_destination_option.item_count - 1, StringName(str(destination.get("structure_id", "")))
		)
	var selected_destination_id: StringName = StringName(
		str(draft.get("destination_id", job_destination_id))
	)
	if not _contains_id(_destinations, selected_destination_id):
		selected_destination_id = (
			StringName(str(_destinations[0].get("structure_id", "")))
			if not _destinations.is_empty()
			else &""
		)
	_select_option(_destination_option, selected_destination_id)
	_suppress_selection_events = false
	var selected_filter_id: StringName = StringName(str(draft.get("filter_item_id", job_filter_id)))
	_refresh_filter_options(matching_sources, selected_source_id, selected_filter_id)
	_interval_spin.value = float(
		draft.get("interval_seconds", device.get("interval_seconds", 10.0))
	)
	_priority_spin.value = int(draft.get("priority", device.get("priority", 0)))


func _refresh_filter_options(
	source_rows: Array[Dictionary], source_id: StringName, selected_filter_id: StringName
) -> void:
	var source: Dictionary = _find_source(source_rows, source_id)
	_suppress_selection_events = true
	_filter_option.clear()
	_filter_option.add_item("All source items")
	_filter_option.set_item_metadata(0, &"")
	var raw_item_ids: Variant = source.get("item_ids", [])
	if raw_item_ids is Array:
		var sorted_item_ids: Array[String] = []
		for item_id in raw_item_ids:
			sorted_item_ids.append(str(item_id))
		sorted_item_ids.sort()
		for item_id in sorted_item_ids:
			var item_name: String = item_id.get_slice(".", item_id.get_slice_count(".") - 1)
			item_name = item_name.replace("_", " ").capitalize()
			_filter_option.add_item(item_name)
			_filter_option.set_item_metadata(_filter_option.item_count - 1, StringName(item_id))
	_select_option(_filter_option, selected_filter_id)
	_suppress_selection_events = false


func _find_device(device_id: StringName) -> Dictionary:
	for device in _devices:
		if StringName(str(device.get("structure_id", ""))) == device_id:
			return device
	return {}


func _find_depot(depot_id: StringName) -> Dictionary:
	for depot in _depots:
		if StringName(str(depot.get("structure_id", ""))) == depot_id:
			return depot
	return {}


func _find_source(source_rows: Array[Dictionary], source_id: StringName) -> Dictionary:
	for source in source_rows:
		if StringName(str(source.get("source_id", ""))) == source_id:
			return source
	return {}


func _contains_id(rows: Array[Dictionary], identifier: StringName) -> bool:
	for row in rows:
		for key in ["source_id", "structure_id"]:
			if StringName(str(row.get(key, ""))) == identifier:
				return true
	return false


func _dictionary_rows(value: Variant) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not value is Array:
		return result
	for row in value:
		if row is Dictionary:
			result.append(row.duplicate(true))
	return result


func _selected_option_id(option: OptionButton) -> StringName:
	if not is_instance_valid(option) or option.selected < 0:
		return &""
	return StringName(str(option.get_item_metadata(option.selected)))


func _select_option(option: OptionButton, identifier: StringName) -> void:
	if not is_instance_valid(option):
		return
	for index in range(option.item_count):
		if StringName(str(option.get_item_metadata(index))) == identifier:
			option.select(index)
			return
	if option.item_count > 0:
		option.select(0)


func _make_option() -> OptionButton:
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(0.0, 40.0)
	option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return option


func _make_action_grid() -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	return grid


func _make_labeled_control(label_text: String, control: Control) -> VBoxContainer:
	var wrapper := VBoxContainer.new()
	wrapper.add_theme_constant_override("separation", 2)
	var label := _make_label(label_text)
	wrapper.add_child(label)
	wrapper.add_child(control)
	control.accessibility_name = label_text
	control.accessibility_description = (
		"Choose the %s for this device task." % label_text.to_lower()
	)
	control.accessibility_labeled_by_nodes = [control.get_path_to(label)]
	return wrapper


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.accessibility_name = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _on_device_selected(index: int) -> void:
	if _suppress_selection_events or index < 0:
		return
	_store_selected_draft()
	_selected_device_id = StringName(str(_device_option.get_item_metadata(index)))
	_refresh_selected_device()


func _on_source_selected(index: int) -> void:
	if _suppress_selection_events or index < 0:
		return
	var device: Dictionary = _find_device(_selected_device_id)
	var kind: StringName = StringName(str(device.get("kind", "")))
	var matching_sources: Array[Dictionary] = []
	for source in _sources:
		if StringName(str(source.get("kind", ""))) == kind:
			matching_sources.append(source)
	_refresh_filter_options(matching_sources, _selected_option_id(_source_option), &"")
	_store_selected_draft()


func _on_configure_pressed() -> void:
	if _selected_device_id == &"":
		return
	configure_job_requested.emit(
		_selected_device_id,
		_selected_option_id(_source_option),
		_selected_option_id(_destination_option),
		_selected_option_id(_filter_option),
		_interval_spin.value,
		int(_priority_spin.value)
	)


func _on_toggle_pressed() -> void:
	var device: Dictionary = _find_device(_selected_device_id)
	if device.is_empty():
		return
	device_enabled_requested.emit(_selected_device_id, not bool(device.get("enabled", false)))


func _on_clear_pressed() -> void:
	if _selected_device_id != &"":
		clear_job_requested.emit(_selected_device_id)


func _on_store_pressed() -> void:
	if _selected_device_id != &"":
		depot_store_requested.emit(_selected_device_id)


func _on_withdraw_pressed() -> void:
	if _selected_device_id != &"":
		depot_withdraw_requested.emit(_selected_device_id)
