class_name FoundationHudLayout
extends RefCounted


static func apply_layout(root: CanvasLayer, controls: Dictionary) -> void:
	var foundation_panel: Control = controls.get("foundation") as Control
	var footer_panel: Control = controls.get("footer") as Control
	if not is_instance_valid(foundation_panel) or not is_instance_valid(footer_panel):
		return
	var viewport_size: Vector2 = root.get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var safe: Vector4 = HudSafeArea.get_margins(viewport_size)
	var window_size: Vector2i = DisplayServer.window_get_size()
	var physical_width: float = float(window_size.x) if window_size.x > 0 else viewport_size.x
	var compact: bool = physical_width < 720.0
	var available_width: float = maxf(240.0, viewport_size.x - safe.x - safe.z - 32.0)
	var header_width: float = minf(720.0, available_width)
	var automation_width: float = minf(480.0, available_width)
	if compact:
		automation_width = minf(600.0, available_width * 0.5)
		header_width = minf(header_width, available_width - automation_width - 16.0)
	foundation_panel.offset_left = safe.x + 16.0
	foundation_panel.offset_top = safe.y + 16.0
	foundation_panel.offset_right = foundation_panel.offset_left + header_width
	foundation_panel.offset_bottom = safe.y + (238.0 if compact else 190.0)
	footer_panel.visible = not compact
	footer_panel.offset_left = safe.x + 16.0
	footer_panel.offset_right = footer_panel.offset_left + minf(750.0, available_width)
	footer_panel.offset_bottom = -safe.w - 18.0
	footer_panel.offset_top = footer_panel.offset_bottom - 42.0
	var panel_width: float = minf(374.0, available_width)
	var panel_top: float = safe.y + (250.0 if compact else 204.0)
	var panel_bottom: float = -safe.w - 76.0
	if viewport_size.y - safe.y - safe.w < 520.0:
		panel_top = safe.y + maxf(190.0, viewport_size.y * 0.34)
		panel_bottom = -safe.w - 54.0
	for panel_key in ["build", "craft"]:
		var panel: Control = controls.get(panel_key) as Control
		if not is_instance_valid(panel):
			continue
		panel.offset_left = -panel_width - safe.z - 16.0
		panel.offset_top = panel_top
		panel.offset_right = -safe.z - 16.0
		panel.offset_bottom = panel_bottom
		panel.custom_minimum_size = Vector2(0.0, panel.custom_minimum_size.y)
	_layout_management_panel(
		controls.get("farm") as Control, available_width, safe, panel_top, panel_bottom
	)
	_layout_management_panel(
		controls.get("energy") as Control, available_width, safe, panel_top, panel_bottom
	)
	var automation_panel: Control = controls.get("automation") as Control
	var automation_top: float = panel_top
	var automation_bottom: float = panel_bottom
	if compact:
		automation_top = safe.y + 16.0
		automation_bottom = -safe.w - 16.0
	_layout_management_panel(
		automation_panel, available_width, safe, automation_top, automation_bottom, automation_width
	)
	var farm_action_grid: GridContainer = controls.get("farm_action_grid") as GridContainer
	if is_instance_valid(farm_action_grid):
		farm_action_grid.columns = 1 if compact else 2
	var prompt_panel: Control = controls.get("prompt") as Control
	var prompt_width: float = minf(540.0, available_width)
	var feedback_label: Control = controls.get("feedback") as Control
	var feedback_width: float = minf(640.0, available_width)
	var prompt_center_x: float = viewport_size.x * 0.5
	var feedback_center_x: float = prompt_center_x
	if is_instance_valid(automation_panel) and automation_panel.visible:
		var available_left: float = safe.x + 16.0
		var automation_left: float = viewport_size.x - automation_width - safe.z - 16.0
		var available_right: float = maxf(available_left, automation_left - 16.0)
		var clear_width: float = maxf(0.0, available_right - available_left)
		prompt_width = minf(prompt_width, clear_width)
		feedback_width = minf(feedback_width, clear_width)
		prompt_center_x = (available_left + available_right) * 0.5
		feedback_center_x = prompt_center_x
	prompt_panel.offset_left = prompt_center_x - viewport_size.x * 0.5 - prompt_width * 0.5
	prompt_panel.offset_right = prompt_center_x - viewport_size.x * 0.5 + prompt_width * 0.5
	prompt_panel.offset_bottom = -safe.w - 108.0
	prompt_panel.offset_top = prompt_panel.offset_bottom - 46.0
	prompt_panel.custom_minimum_size = Vector2(prompt_width, 46.0)
	feedback_label.offset_left = feedback_center_x - viewport_size.x * 0.5 - feedback_width * 0.5
	feedback_label.offset_right = feedback_center_x - viewport_size.x * 0.5 + feedback_width * 0.5
	feedback_label.offset_bottom = -safe.w - 166.0
	feedback_label.offset_top = feedback_label.offset_bottom - 36.0


static func _layout_management_panel(
	panel: Control,
	available_width: float,
	safe: Vector4,
	panel_top: float,
	panel_bottom: float,
	width_limit: float = 480.0
) -> void:
	if not is_instance_valid(panel):
		return
	var panel_width: float = minf(width_limit, available_width)
	panel.offset_left = -panel_width - safe.z - 16.0
	panel.offset_top = panel_top
	panel.offset_right = -safe.z - 16.0
	panel.offset_bottom = panel_bottom
	panel.custom_minimum_size = Vector2(panel_width, panel.custom_minimum_size.y)
