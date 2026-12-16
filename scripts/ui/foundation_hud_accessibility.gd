class_name FoundationHudAccessibility
extends RefCounted


static func configure_automation_launcher(button: Button) -> void:
	button.text = "Auto"
	button.custom_minimum_size = Vector2(68.0, 48.0)
	button.accessibility_name = "Automation and Fishing management"
	button.tooltip_text = "Automation, fishing and depot management"
	button.accessibility_description = (
		"Opens automation routes, drone tasks, " + "fishing deliveries, and depot transfers."
	)


static func update_automation_launcher(
	button: Button, panel: AutomationManagementPanel, opened: bool, other_panels: Array
) -> void:
	button.text = "Auto ×" if opened else "Auto"
	button.tooltip_text = (
		"Close automation and fishing management"
		if opened
		else "Automation, fishing and depot management"
	)
	button.accessibility_name = (
		"Close Automation and Fishing management" if opened else "Automation and Fishing management"
	)
	button.accessibility_description = (
		"Closes the Automation and Fishing management panel."
		if opened
		else "Opens automation routes, drone tasks, fishing deliveries, and depot transfers."
	)
	if opened:
		panel.focus_initial_control()
		return
	for other_panel: Control in other_panels:
		if other_panel.visible:
			return
	button.grab_focus()
