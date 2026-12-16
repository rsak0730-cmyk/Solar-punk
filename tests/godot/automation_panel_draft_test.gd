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
	panel.set_panel_open(false)
	check.call(not hud.is_automation_panel_open(), "automation panel can be closed")
	hud.queue_free()
	await scene_tree.process_frame
