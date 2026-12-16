class_name AutomationPanelDraftTest
extends RefCounted


func run(root_node: Node, scene_tree: SceneTree, check: Callable) -> void:
	var hud := FoundationHUD.new()
	root_node.add_child(hud)
	await scene_tree.process_frame
	var panel: AutomationManagementPanel = hud.get_automation_panel()
	var first_device_id: StringName = &"test.drone.first"
	var second_device_id: StringName = &"test.drone.second"
	var first_device: Dictionary = {
		"structure_id": str(first_device_id),
		"display_name": "Transport Drone A",
		"kind": str(AutomationContract.KIND_TRANSPORT),
		"status": "Unconfigured",
		"powered": true,
		"configured": false,
		"enabled": false,
		"source_id": "",
		"destination_id": "",
		"filter_item_id": "",
		"interval_seconds": 10.0,
		"priority": 0,
		"cargo_quantity": 0,
		"cargo_capacity": 6,
	}
	var second_device: Dictionary = first_device.duplicate(true)
	second_device["structure_id"] = str(second_device_id)
	second_device["display_name"] = "Transport Drone B"
	var state: Dictionary = {
		"devices": [first_device, second_device],
		"sources":
		[
			{
				"source_id": "source.a",
				"display_name": "Source A",
				"kind": str(AutomationContract.KIND_TRANSPORT),
				"item_ids": ["solarworld.material.plant_fiber"],
			},
		],
		"destinations":
		[
			{"structure_id": "depot.a", "display_name": "Depot A"},
			{"structure_id": "depot.b", "display_name": "Depot B"},
		],
		"depots": [],
	}
	panel.update_state(state)
	panel.select_device(first_device_id)
	_check_accessibility_contract(panel, hud, check)
	panel._destination_option.select(1)
	panel._filter_option.select(1)
	panel._interval_spin.value = 37.0
	panel._priority_spin.value = 4
	panel.select_device(second_device_id)
	panel._destination_option.select(0)
	panel._filter_option.select(0)
	panel._interval_spin.value = 12.0
	panel._priority_spin.value = 1
	panel.select_device(first_device_id)
	panel.update_state(state)
	check.call(
		(
			panel.get_selected_device_id() == first_device_id
			and panel._selected_option_id(panel._destination_option) == &"depot.b"
			and (
				panel._selected_option_id(panel._filter_option)
				== &"solarworld.material.plant_fiber"
			)
			and is_equal_approx(panel._interval_spin.value, 37.0)
			and int(panel._priority_spin.value) == 4
		),
		"state refresh preserves the first device's unsaved route and schedule draft"
	)
	panel.select_device(second_device_id)
	check.call(
		(
			panel._selected_option_id(panel._destination_option) == &"depot.a"
			and panel._selected_option_id(panel._filter_option) == &""
			and is_equal_approx(panel._interval_spin.value, 12.0)
			and int(panel._priority_spin.value) == 1
		),
		"route drafts remain isolated per device when selection changes"
	)
	panel.set_panel_open(true)
	check.call(hud.is_automation_panel_open(), "automation panel can be opened")
	check.call(
		hud._automation_button.accessibility_name.contains("Close"),
		"HUD launcher announces its close action while the panel is open"
	)
	check.call(
		scene_tree.root.get_viewport().gui_get_focus_owner() == panel._close_button,
		"opening the automation panel moves keyboard focus into its close control"
	)
	var escape_event := InputEventKey.new()
	escape_event.keycode = KEY_ESCAPE
	escape_event.physical_keycode = KEY_ESCAPE
	escape_event.pressed = true
	Input.parse_input_event(escape_event)
	await scene_tree.process_frame
	check.call(not hud.is_automation_panel_open(), "Escape closes the automation panel")
	escape_event.pressed = false
	Input.parse_input_event(escape_event)
	check.call(
		hud._automation_button.accessibility_name == "Automation and Fishing management",
		"HUD launcher announces its open action after the panel closes"
	)
	check.call(
		scene_tree.root.get_viewport().gui_get_focus_owner() == hud._automation_button,
		"closing the automation panel restores focus to its HUD launcher"
	)
	hud.show_farm_panel(true)
	check.call(hud._farm_panel.visible, "the farm panel is visible before switching HUD panels")
	hud._automation_button.pressed.emit()
	check.call(
		(
			hud.is_automation_panel_open()
			and not hud._farm_panel.visible
			and hud._farm_button.text == "Farm"
		),
		"opening automation closes the other right-side panel without leaving a stale HUD label"
	)
	check.call(
		scene_tree.root.get_viewport().gui_get_focus_owner() == panel._close_button,
		"keyboard or touch launcher activation focuses the panel's first control"
	)
	panel._close_button.pressed.emit()
	check.call(not hud.is_automation_panel_open(), "the named close button closes the panel")
	panel.toggle_panel()
	hud._farm_panel.show()
	panel._close_button.pressed.emit()
	check.call(
		scene_tree.root.get_viewport().gui_get_focus_owner() != hud._automation_button,
		"closing automation does not steal focus from another open HUD panel"
	)
	hud._farm_panel.hide()
	hud.queue_free()
	await scene_tree.process_frame


func _check_accessibility_contract(
	panel: AutomationManagementPanel, hud: FoundationHUD, check: Callable
) -> void:
	check.call(
		(
			panel.accessibility_name == "Automation and Fishing management"
			and not panel.accessibility_description.strip_edges().is_empty()
			and panel.focus_mode == Control.FOCUS_ACCESSIBILITY
		),
		"automation panel exposes a descriptive screen-reader landmark"
	)
	var controls: Array[Control] = [
		panel._close_button,
		panel._device_option,
		panel._source_option,
		panel._destination_option,
		panel._filter_option,
		panel._interval_spin,
		panel._priority_spin,
		panel._configure_button,
		panel._toggle_button,
		panel._clear_button,
		panel._store_button,
		panel._withdraw_button,
	]
	for control in controls:
		check.call(
			(
				not control.accessibility_name.strip_edges().is_empty()
				and not control.accessibility_description.strip_edges().is_empty()
				and control.focus_mode != Control.FOCUS_NONE
			),
			"%s has accessible name/description and keyboard focus" % control.name
		)
	for option in [panel._source_option, panel._destination_option, panel._filter_option]:
		check.call(
			_is_associated_with_label(option),
			"%s is programmatically associated with its visible label" % option.accessibility_name
		)
	check.call(
		_is_associated_with_label(panel._device_option),
		"device selector is programmatically associated with its visible label"
	)
	check.call(
		(
			panel._status_label.accessibility_live == AccessibilityServer.LIVE_POLITE
			and panel._status_label.focus_mode == Control.FOCUS_ACCESSIBILITY
			and panel._status_label.text.contains("Power:")
			and panel._status_label.text.contains("Task:")
		),
		"status is spoken as text, announces updates politely, and does not rely on color"
	)
	check.call(
		(
			hud._automation_button.accessibility_name.contains("Automation")
			and hud._automation_button.custom_minimum_size.y >= 48.0
		),
		"HUD launcher has an explicit accessible name and 48-unit minimum touch height"
	)
	var panel_style := panel.get_theme_stylebox("panel") as StyleBoxFlat
	var worst_case_background := Color(
		panel_style.bg_color.r * panel_style.bg_color.a + 1.0 - panel_style.bg_color.a,
		panel_style.bg_color.g * panel_style.bg_color.a + 1.0 - panel_style.bg_color.a,
		panel_style.bg_color.b * panel_style.bg_color.a + 1.0 - panel_style.bg_color.a,
		1.0
	)
	var title_foreground: Color = panel._title_label.get_theme_color("font_color")
	check.call(
		_contrast_ratio(title_foreground, worst_case_background) >= 4.5,
		"Automation title meets 4.5:1 contrast against the worst-case translucent panel backdrop"
	)


func _is_associated_with_label(control: Control) -> bool:
	if control.accessibility_labeled_by_nodes.size() != 1:
		return false
	return control.get_node_or_null(control.accessibility_labeled_by_nodes[0]) is Label


func _contrast_ratio(first: Color, second: Color) -> float:
	var first_luminance: float = _relative_luminance(first)
	var second_luminance: float = _relative_luminance(second)
	return (
		(maxf(first_luminance, second_luminance) + 0.05)
		/ (minf(first_luminance, second_luminance) + 0.05)
	)


func _relative_luminance(color: Color) -> float:
	var channels: Array[float] = [color.r, color.g, color.b]
	var linear_channels: Array[float] = []
	for channel in channels:
		linear_channels.append(
			channel / 12.92 if channel <= 0.04045 else pow((channel + 0.055) / 1.055, 2.4)
		)
	return 0.2126 * linear_channels[0] + 0.7152 * linear_channels[1] + 0.0722 * linear_channels[2]
