class_name FoundationHUD
extends CanvasLayer

signal manual_save_requested
signal build_requested
signal craft_requested
signal craft_station_requested(station_id: StringName)
signal building_selected(building_id: StringName)
signal placement_mode_selected(mode: StringName)
signal rotate_requested
signal placement_confirm_requested
signal dismantle_mode_toggled(enabled: bool)
signal dismantle_confirm_requested
signal build_cancel_requested
signal recipe_selected(recipe_id: StringName)
signal craft_confirm_requested
signal craft_cancel_requested
signal farm_panel_toggled(opened: bool)
signal farm_crop_selected(crop_id: StringName)
signal farm_soil_selected(soil_id: StringName)
signal farm_prepare_requested
signal farm_plant_requested
signal farm_water_requested
signal farm_remove_crop_requested
signal farm_remove_plot_requested
signal farm_starter_pack_requested
signal farm_store_requested
signal farm_withdraw_requested
signal animal_invite_requested(species_id: StringName)

var _player: PlayerController
var _quality_manager: Node
var _title_label: Label
var _quality_option: OptionButton
var _world_display_name: String = "Home Island"
var _camera_button: Button
var _status_label: Label
var _inventory_label: Label
var _performance_label: Label
var _prompt_panel: PanelContainer
var _prompt_label: Label
var _feedback_label: Label
var _notice_text: String = ""
var _notice_expires_msec: int = 0
var _feedback_expires_msec: int = 0
var _refresh_elapsed: float = 0.0
var _build_button: Button
var _craft_button: Button
var _farm_button: Button
var _farm_panel: PanelContainer
var _farm_action_grid: GridContainer
var _farm_status_label: Label
var _farm_crop_option: OptionButton
var _farm_soil_option: OptionButton
var _farm_buttons: Dictionary = {}
var _available_crops: Array[CropDefinition] = []
var _available_soils: Array[SoilDefinition] = []
var _foundation_panel: PanelContainer
var _footer_panel: PanelContainer
var _build_panel: PanelContainer
var _craft_panel: PanelContainer
var _building_list: VBoxContainer
var _recipe_list: VBoxContainer
var _build_status_label: Label
var _craft_status_label: Label
var _placement_mode_option: OptionButton
var _place_button: Button
var _dismantle_button: Button
var _dismantle_confirm_button: Button
var _craft_confirm_button: Button
var _available_buildings: Array[BuildingDefinition] = []
var _available_recipes: Array[RecipeDefinition] = []
var _selected_building_id: StringName = &""
var _selected_recipe_id: StringName = &""
var _craft_station_id: StringName = &"hand"


func _ready() -> void:
	_player = get_parent().get_node_or_null("Player") as PlayerController
	_build_interface()
	get_viewport().size_changed.connect(_layout_responsive_ui)
	_layout_responsive_ui()
	_quality_manager = get_node_or_null("/root/GraphicsQualityManager")
	if is_instance_valid(_quality_manager) and _quality_manager.has_signal("quality_changed"):
		_quality_manager.connect("quality_changed", Callable(self, "_on_quality_changed"))
	if is_instance_valid(_player):
		_player.camera_manager.camera_mode_changed.connect(_on_camera_mode_changed)
		_player.camera_manager.interaction_target_changed.connect(_on_interaction_target_changed)
		_player.interaction_feedback.connect(show_feedback)
		_player.interaction_attempted.connect(_on_interaction_attempted)
		_player.inventory.inventory_changed.connect(_on_inventory_changed)
	_sync_quality_option()
	_refresh_camera_button()
	_refresh_inventory()
	_update_status()


func _process(delta: float) -> void:
	if is_instance_valid(_feedback_label) and _feedback_expires_msec > 0:
		if Time.get_ticks_msec() >= _feedback_expires_msec:
			_feedback_label.visible = false
			_feedback_expires_msec = 0
	_refresh_elapsed += delta
	if _refresh_elapsed < 0.35:
		return
	_refresh_elapsed = 0.0
	_update_status()


func show_notice(message: String) -> void:
	_notice_text = message
	_notice_expires_msec = Time.get_ticks_msec() + 4500
	_update_status()


func show_feedback(message: String) -> void:
	if not is_instance_valid(_feedback_label) or message.strip_edges().is_empty():
		return
	_feedback_label.text = message
	_feedback_label.visible = true
	_feedback_expires_msec = Time.get_ticks_msec() + 2400


func set_interaction_prompt(prompt: String) -> void:
	if not is_instance_valid(_prompt_panel) or not is_instance_valid(_prompt_label):
		return
	var normalized_prompt: String = prompt.strip_edges()
	_prompt_panel.visible = not normalized_prompt.is_empty()
	_prompt_label.text = (
		"E / USE  ·  %s" % normalized_prompt if not normalized_prompt.is_empty() else ""
	)


func set_world_name(display_name: String, _island_id: StringName = &"") -> void:
	_world_display_name = display_name
	if is_instance_valid(_title_label):
		_title_label.text = "SOLARWORLD  /  %s" % _world_display_name.to_upper()


func _build_interface() -> void:
	var root := Control.new()
	root.name = "HudRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var panel := PanelContainer.new()
	_foundation_panel = panel
	panel.name = "FoundationPanel"
	panel.anchor_left = 0.0
	panel.anchor_top = 0.0
	panel.anchor_right = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = 18.0
	panel.offset_top = 18.0
	panel.offset_right = 650.0
	panel.offset_bottom = 190.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	root.add_child(panel)
	var layout := VBoxContainer.new()
	layout.name = "HUDLayout"
	layout.add_theme_constant_override("separation", 7)
	panel.add_child(layout)
	_title_label = Label.new()
	_title_label.text = "SOLARWORLD  /  %s" % _world_display_name.to_upper()
	_title_label.add_theme_color_override("font_color", Color(0.76, 0.94, 0.83, 1.0))
	_title_label.add_theme_font_size_override("font_size", 18)
	layout.add_child(_title_label)
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", 8)
	controls.add_theme_constant_override("v_separation", 6)
	layout.add_child(controls)
	_camera_button = Button.new()
	_camera_button.custom_minimum_size = Vector2(140.0, 38.0)
	_camera_button.pressed.connect(_toggle_camera)
	controls.add_child(_camera_button)
	_quality_option = OptionButton.new()
	_quality_option.custom_minimum_size = Vector2(125.0, 38.0)
	var mode_index: int = 0
	for mode_name in ["adaptive", "high", "medium", "low"]:
		_quality_option.add_item(mode_name.capitalize())
		_quality_option.set_item_metadata(mode_index, mode_name)
		mode_index += 1
	_quality_option.item_selected.connect(_on_quality_selected)
	controls.add_child(_quality_option)
	var save_button := Button.new()
	save_button.text = "Save"
	save_button.custom_minimum_size = Vector2(64.0, 38.0)
	save_button.pressed.connect(_on_save_pressed)
	controls.add_child(save_button)
	_build_button = Button.new()
	_build_button.text = "Build"
	_build_button.custom_minimum_size = Vector2(66.0, 38.0)
	_build_button.pressed.connect(func() -> void: build_requested.emit())
	controls.add_child(_build_button)
	_craft_button = Button.new()
	_craft_button.text = "Craft"
	_craft_button.custom_minimum_size = Vector2(66.0, 38.0)
	_craft_button.pressed.connect(func() -> void: craft_requested.emit())
	controls.add_child(_craft_button)
	_farm_button = Button.new()
	_farm_button.text = "Farm"
	_farm_button.custom_minimum_size = Vector2(66.0, 38.0)
	_farm_button.pressed.connect(toggle_farm_panel)
	controls.add_child(_farm_button)
	_status_label = Label.new()
	_status_label.text = "Starting..."
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_color_override("font_color", Color(0.9, 0.95, 0.9, 1.0))
	layout.add_child(_status_label)
	_inventory_label = Label.new()
	_inventory_label.name = "InventorySummary"
	_inventory_label.text = "Pack: loading"
	_inventory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inventory_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.56, 1.0))
	layout.add_child(_inventory_label)
	var footer := PanelContainer.new()
	_footer_panel = footer
	footer.anchor_left = 0.0
	footer.anchor_top = 1.0
	footer.anchor_right = 0.0
	footer.anchor_bottom = 1.0
	footer.offset_left = 18.0
	footer.offset_top = -58.0
	footer.offset_right = 750.0
	footer.offset_bottom = -18.0
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_stylebox_override("panel", _make_panel_style())
	root.add_child(footer)
	_performance_label = Label.new()
	_performance_label.text = (
		"WASD / joystick move · Shift sprint · Space jump · E / USE · "
		+ "B build · F farm · drag look · C camera · F5 save"
	)
	_performance_label.add_theme_color_override("font_color", Color(0.88, 0.94, 0.9, 1.0))
	_performance_label.add_theme_font_size_override("font_size", 13)
	footer.add_child(_performance_label)
	_prompt_panel = PanelContainer.new()
	_prompt_panel.name = "InteractionPrompt"
	_prompt_panel.anchor_left = 0.5
	_prompt_panel.anchor_top = 1.0
	_prompt_panel.anchor_right = 0.5
	_prompt_panel.anchor_bottom = 1.0
	_prompt_panel.offset_left = -270.0
	_prompt_panel.offset_top = -154.0
	_prompt_panel.offset_right = 270.0
	_prompt_panel.offset_bottom = -108.0
	_prompt_panel.custom_minimum_size = Vector2(540.0, 46.0)
	_prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt_panel.add_theme_stylebox_override("panel", _make_panel_style())
	_prompt_panel.visible = false
	root.add_child(_prompt_panel)
	_prompt_label = Label.new()
	_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_prompt_label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.78, 1.0))
	_prompt_label.add_theme_font_size_override("font_size", 17)
	_prompt_panel.add_child(_prompt_label)
	_feedback_label = Label.new()
	_feedback_label.name = "InteractionFeedback"
	_feedback_label.anchor_left = 0.5
	_feedback_label.anchor_top = 1.0
	_feedback_label.anchor_right = 0.5
	_feedback_label.anchor_bottom = 1.0
	_feedback_label.offset_left = -320.0
	_feedback_label.offset_top = -206.0
	_feedback_label.offset_right = 320.0
	_feedback_label.offset_bottom = -170.0
	_feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_feedback_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_feedback_label.add_theme_color_override("font_color", Color(0.98, 0.87, 0.60, 1.0))
	_feedback_label.add_theme_font_size_override("font_size", 15)
	_feedback_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feedback_label.visible = false
	root.add_child(_feedback_label)
	_build_gameplay_panels(root)


func _build_gameplay_panels(root: Control) -> void:
	var build_layout: VBoxContainer = _create_gameplay_panel(root, "BuildPanel", "Modular Build")
	_build_panel = build_layout.get_parent() as PanelContainer
	var mode_row := HBoxContainer.new()
	mode_row.add_child(_make_small_label("Placement"))
	_placement_mode_option = OptionButton.new()
	_placement_mode_option.add_item("Free")
	_placement_mode_option.set_item_metadata(0, "free")
	_placement_mode_option.add_item("Grid snap")
	_placement_mode_option.set_item_metadata(1, "grid")
	_placement_mode_option.item_selected.connect(_on_placement_mode_option_selected)
	mode_row.add_child(_placement_mode_option)
	build_layout.add_child(mode_row)
	var build_scroll := ScrollContainer.new()
	build_scroll.custom_minimum_size = Vector2(0.0, 138.0)
	build_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_building_list = VBoxContainer.new()
	_building_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_scroll.add_child(_building_list)
	build_layout.add_child(build_scroll)
	_build_status_label = Label.new()
	_build_status_label.text = "Choose a piece to preview."
	_build_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_status_label.custom_minimum_size = Vector2(0.0, 54.0)
	build_layout.add_child(_build_status_label)
	var build_actions := HBoxContainer.new()
	var rotate_button := Button.new()
	rotate_button.text = "Rotate 90°"
	rotate_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rotate_button.pressed.connect(func() -> void: rotate_requested.emit())
	build_actions.add_child(rotate_button)
	_place_button = Button.new()
	_place_button.text = "Place"
	_place_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_button.disabled = true
	_place_button.pressed.connect(func() -> void: placement_confirm_requested.emit())
	build_actions.add_child(_place_button)
	build_layout.add_child(build_actions)
	var dismantle_actions := HBoxContainer.new()
	_dismantle_button = Button.new()
	_dismantle_button.text = "Dismantle mode"
	_dismantle_button.toggle_mode = true
	_dismantle_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dismantle_button.toggled.connect(_on_dismantle_mode_toggled)
	dismantle_actions.add_child(_dismantle_button)
	_dismantle_confirm_button = Button.new()
	_dismantle_confirm_button.text = "Refund"
	_dismantle_confirm_button.disabled = true
	_dismantle_confirm_button.pressed.connect(func() -> void: dismantle_confirm_requested.emit())
	dismantle_actions.add_child(_dismantle_confirm_button)
	build_layout.add_child(dismantle_actions)
	var build_footer := HBoxContainer.new()
	var cancel_build_button := Button.new()
	cancel_build_button.text = "Close build mode"
	cancel_build_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_build_button.pressed.connect(func() -> void: build_cancel_requested.emit())
	build_footer.add_child(cancel_build_button)
	build_layout.add_child(build_footer)
	_build_panel.visible = false

	var craft_layout: VBoxContainer = _create_gameplay_panel(root, "CraftPanel", "Handcrafting")
	_craft_panel = craft_layout.get_parent() as PanelContainer
	_craft_status_label = Label.new()
	_craft_status_label.text = "Select a recipe. Ingredients move only after confirmation."
	_craft_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_craft_status_label.custom_minimum_size = Vector2(0.0, 50.0)
	craft_layout.add_child(_craft_status_label)
	var recipe_scroll := ScrollContainer.new()
	recipe_scroll.custom_minimum_size = Vector2(0.0, 210.0)
	recipe_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_recipe_list = VBoxContainer.new()
	_recipe_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recipe_scroll.add_child(_recipe_list)
	craft_layout.add_child(recipe_scroll)
	var craft_actions := HBoxContainer.new()
	_craft_confirm_button = Button.new()
	_craft_confirm_button.text = "Confirm craft"
	_craft_confirm_button.disabled = true
	_craft_confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_craft_confirm_button.pressed.connect(func() -> void: craft_confirm_requested.emit())
	craft_actions.add_child(_craft_confirm_button)
	var cancel_craft_button := Button.new()
	cancel_craft_button.text = "Cancel"
	cancel_craft_button.pressed.connect(_on_craft_cancel_pressed)
	craft_actions.add_child(cancel_craft_button)
	craft_layout.add_child(craft_actions)
	_craft_panel.visible = false
	_build_farm_panel(root)


func _build_farm_panel(root: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "FarmPanel"
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -374.0
	panel.offset_top = 204.0
	panel.offset_right = -18.0
	panel.offset_bottom = -76.0
	panel.custom_minimum_size = Vector2(0.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	root.add_child(panel)
	_farm_panel = panel
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var layout := VBoxContainer.new()
	layout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	layout.add_theme_constant_override("separation", 7)
	scroll.add_child(layout)
	var heading := HBoxContainer.new()
	var title := Label.new()
	title.text = "Living Farm"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", Color(0.76, 0.94, 0.83, 1.0))
	title.add_theme_font_size_override("font_size", 18)
	heading.add_child(title)
	var close_button := Button.new()
	close_button.text = "Close"
	close_button.custom_minimum_size = Vector2(76.0, 38.0)
	close_button.pressed.connect(toggle_farm_panel)
	heading.add_child(close_button)
	layout.add_child(heading)
	var crop_label := _make_small_label("Seed selection")
	layout.add_child(crop_label)
	_farm_crop_option = OptionButton.new()
	_farm_crop_option.custom_minimum_size = Vector2(0.0, 42.0)
	_farm_crop_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_farm_crop_option.item_selected.connect(_on_farm_crop_option_selected)
	layout.add_child(_farm_crop_option)
	var soil_label := _make_small_label("Prepared soil")
	layout.add_child(soil_label)
	_farm_soil_option = OptionButton.new()
	_farm_soil_option.custom_minimum_size = Vector2(0.0, 42.0)
	_farm_soil_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_farm_soil_option.item_selected.connect(_on_farm_soil_option_selected)
	layout.add_child(_farm_soil_option)
	var action_grid := GridContainer.new()
	_farm_action_grid = action_grid
	action_grid.columns = 2
	action_grid.add_theme_constant_override("h_separation", 7)
	action_grid.add_theme_constant_override("v_separation", 7)
	layout.add_child(action_grid)
	_add_farm_action(action_grid, "prepare", "Prepare soil · 1 Fiber", farm_prepare_requested.emit)
	_add_farm_action(action_grid, "plant", "Plant selected seed", farm_plant_requested.emit)
	_add_farm_action(action_grid, "water", "Water target plot", farm_water_requested.emit)
	_add_farm_action(
		action_grid, "remove_crop", "Remove crop · no yield", farm_remove_crop_requested.emit
	)
	_add_farm_action(
		action_grid, "remove_plot", "Clear empty plot", farm_remove_plot_requested.emit
	)
	_add_farm_action(action_grid, "starter", "Claim starter kit", farm_starter_pack_requested.emit)
	_add_farm_action(action_grid, "store", "Store farm supplies", farm_store_requested.emit)
	_add_farm_action(action_grid, "withdraw", "Take from basket", farm_withdraw_requested.emit)
	_add_farm_action(
		action_grid,
		"invite",
		"Invite Mossback · 2 Fiber + Meal",
		func() -> void: animal_invite_requested.emit(&"solarworld.animal.mossback_forager")
	)
	_farm_status_label = Label.new()
	_farm_status_label.text = "Aim at clear ground to prepare soil, or target a plot to tend it."
	_farm_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_farm_status_label.custom_minimum_size = Vector2(0.0, 86.0)
	layout.add_child(_farm_status_label)
	panel.visible = false


func _add_farm_action(
	parent: GridContainer, action_key: String, label: String, action: Callable
) -> void:
	var button := Button.new()
	button.name = "FarmAction_%s" % action_key
	button.text = label
	button.custom_minimum_size = Vector2(0.0, 46.0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 13)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	_farm_buttons[action_key] = button


func _create_gameplay_panel(root: Control, panel_name: String, title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -374.0
	panel.offset_top = 204.0
	panel.offset_right = -18.0
	panel.offset_bottom = -76.0
	panel.custom_minimum_size = Vector2(356.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_theme_stylebox_override("panel", _make_panel_style())
	root.add_child(panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	panel.add_child(layout)
	var title_label := Label.new()
	title_label.text = title
	title_label.add_theme_color_override("font_color", Color(0.76, 0.94, 0.83, 1.0))
	title_label.add_theme_font_size_override("font_size", 18)
	layout.add_child(title_label)
	return layout


func _make_small_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.09, 0.12, 0.82)
	style.border_color = Color(0.46, 0.74, 0.62, 0.66)
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.content_margin_left = 12.0
	style.content_margin_top = 10.0
	style.content_margin_right = 12.0
	style.content_margin_bottom = 10.0
	return style


func _layout_responsive_ui() -> void:
	if not is_instance_valid(_foundation_panel) or not is_instance_valid(_footer_panel):
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var safe: Vector4 = HudSafeArea.get_margins(viewport_size)
	var compact: bool = viewport_size.x < 720.0
	var available_width: float = maxf(240.0, viewport_size.x - safe.x - safe.z - 32.0)
	var header_width: float = minf(632.0, available_width)
	_foundation_panel.offset_left = safe.x + 16.0
	_foundation_panel.offset_top = safe.y + 16.0
	_foundation_panel.offset_right = _foundation_panel.offset_left + header_width
	_foundation_panel.offset_bottom = safe.y + (238.0 if compact else 190.0)
	_footer_panel.visible = not compact
	_footer_panel.offset_left = safe.x + 16.0
	_footer_panel.offset_right = _footer_panel.offset_left + minf(750.0, available_width)
	_footer_panel.offset_bottom = -safe.w - 18.0
	_footer_panel.offset_top = _footer_panel.offset_bottom - 42.0
	var panel_width: float = minf(374.0, available_width)
	var panel_top: float = safe.y + (250.0 if compact else 204.0)
	var panel_bottom: float = -safe.w - 76.0
	if viewport_size.y - safe.y - safe.w < 520.0:
		panel_top = safe.y + maxf(190.0, viewport_size.y * 0.34)
		panel_bottom = -safe.w - 54.0
	for panel in [_build_panel, _craft_panel]:
		if not is_instance_valid(panel):
			continue
		panel.offset_left = -panel_width - safe.z - 16.0
		panel.offset_top = panel_top
		panel.offset_right = -safe.z - 16.0
		panel.offset_bottom = panel_bottom
		panel.custom_minimum_size = Vector2(0.0, panel.custom_minimum_size.y)
	if is_instance_valid(_farm_panel):
		var farm_panel_width: float = minf(480.0, available_width)
		_farm_panel.offset_left = -farm_panel_width - safe.z - 16.0
		_farm_panel.offset_top = panel_top
		_farm_panel.offset_right = -safe.z - 16.0
		_farm_panel.offset_bottom = panel_bottom
		_farm_panel.custom_minimum_size = Vector2(
			farm_panel_width, _farm_panel.custom_minimum_size.y
		)
	if is_instance_valid(_farm_action_grid):
		_farm_action_grid.columns = 1 if compact else 2
	var prompt_width: float = minf(540.0, available_width)
	_prompt_panel.offset_left = -prompt_width * 0.5
	_prompt_panel.offset_right = prompt_width * 0.5
	_prompt_panel.offset_bottom = -safe.w - 108.0
	_prompt_panel.offset_top = _prompt_panel.offset_bottom - 46.0
	_prompt_panel.custom_minimum_size = Vector2(prompt_width, 46.0)
	var feedback_width: float = minf(640.0, available_width)
	_feedback_label.offset_left = -feedback_width * 0.5
	_feedback_label.offset_right = feedback_width * 0.5
	_feedback_label.offset_bottom = -safe.w - 166.0
	_feedback_label.offset_top = _feedback_label.offset_bottom - 36.0


func set_available_buildings(buildings: Array[BuildingDefinition]) -> void:
	_available_buildings = buildings.duplicate()
	_rebuild_building_buttons()


func set_farming_options(
	crops: Array[CropDefinition],
	soils: Array[SoilDefinition],
	selected_crop_id: StringName,
	selected_soil_id: StringName
) -> void:
	_available_crops = crops.duplicate()
	_available_soils = soils.duplicate()
	_farm_crop_option.clear()
	for crop in _available_crops:
		var index: int = _farm_crop_option.item_count
		_farm_crop_option.add_item(crop.display_name)
		_farm_crop_option.set_item_metadata(index, str(crop.crop_id))
	_farm_soil_option.clear()
	for soil in _available_soils:
		var index: int = _farm_soil_option.item_count
		_farm_soil_option.add_item(soil.display_name)
		_farm_soil_option.set_item_metadata(index, str(soil.soil_id))
	_select_option_metadata(_farm_crop_option, selected_crop_id)
	_select_option_metadata(_farm_soil_option, selected_soil_id)


func update_farming_state(state: Dictionary) -> void:
	if not is_instance_valid(_farm_status_label):
		return
	_select_option_metadata(_farm_crop_option, StringName(str(state.get("selected_crop_id", ""))))
	_select_option_metadata(_farm_soil_option, StringName(str(state.get("selected_soil_id", ""))))
	var animal_count: int = int(state.get("animal_count", 0))
	var water_count: int = int(state.get("water_count", 0))
	var storage_count: int = int(state.get("storage_items", 0))
	_farm_status_label.text = (
		"%s\nAnimals %d · Rainwater flasks %d · Basket items %d"
		% [
			str(state.get("status", "Farm state unavailable.")),
			animal_count,
			water_count,
			storage_count,
		]
	)
	_set_farm_button_enabled(
		"prepare",
		bool(state.get("can_prepare", false)) and bool(state.get("has_plot_material", false))
	)
	_set_farm_button_enabled("plant", bool(state.get("can_plant", false)))
	_set_farm_button_enabled("water", bool(state.get("can_water", false)))
	_set_farm_button_enabled("remove_crop", bool(state.get("can_remove_crop", false)))
	_set_farm_button_enabled("remove_plot", bool(state.get("can_remove_plot", false)))
	_set_farm_button_enabled("starter", bool(state.get("can_claim_starter_pack", false)))
	_set_farm_button_enabled("store", bool(state.get("storage_nearby", false)))
	_set_farm_button_enabled(
		"withdraw", bool(state.get("storage_nearby", false)) and storage_count > 0
	)
	_set_farm_button_enabled("invite", bool(state.get("can_invite_animal", false)))


func _set_farm_button_enabled(action_key: String, enabled: bool) -> void:
	var button: Button = _farm_buttons.get(action_key) as Button
	if is_instance_valid(button):
		button.disabled = not enabled


func _select_option_metadata(option: OptionButton, selected_id: StringName) -> void:
	if not is_instance_valid(option) or selected_id == &"":
		return
	for index in range(option.item_count):
		if StringName(str(option.get_item_metadata(index))) == selected_id:
			if option.selected != index:
				option.select(index)
			return


func show_farm_panel(enabled: bool) -> void:
	if not is_instance_valid(_farm_panel):
		return
	_farm_panel.visible = enabled
	_farm_button.text = "Farm ×" if enabled else "Farm"
	if enabled:
		_build_panel.visible = false
		_craft_panel.visible = false
	farm_panel_toggled.emit(enabled)


func toggle_farm_panel() -> void:
	if is_instance_valid(_farm_panel):
		show_farm_panel(not _farm_panel.visible)


func _on_farm_crop_option_selected(index: int) -> void:
	if index >= 0 and index < _farm_crop_option.item_count:
		farm_crop_selected.emit(StringName(str(_farm_crop_option.get_item_metadata(index))))


func _on_farm_soil_option_selected(index: int) -> void:
	if index >= 0 and index < _farm_soil_option.item_count:
		farm_soil_selected.emit(StringName(str(_farm_soil_option.get_item_metadata(index))))


func show_build_panel(enabled: bool) -> void:
	if not is_instance_valid(_build_panel):
		return
	_build_panel.visible = enabled
	if enabled:
		if is_instance_valid(_farm_panel) and _farm_panel.visible:
			_farm_panel.visible = false
			_farm_button.text = "Farm"
			farm_panel_toggled.emit(false)
		_craft_panel.visible = false
		_rebuild_building_buttons()
		_dismantle_button.set_pressed_no_signal(false)
		_selected_recipe_id = &""


func update_construction_state(state: Dictionary) -> void:
	if not is_instance_valid(_build_status_label):
		return
	_selected_building_id = StringName(str(state.get("building_id", "")))
	var dismantle_mode: bool = bool(state.get("dismantle_mode", false))
	var target_id: StringName = StringName(str(state.get("target_structure_id", "")))
	_dismantle_button.set_pressed_no_signal(dismantle_mode)
	_place_button.disabled = not bool(state.get("ok", false)) or dismantle_mode
	_dismantle_confirm_button.disabled = not dismantle_mode or target_id == &""
	var status_text: String = str(state.get("error", "Aim at a valid location."))
	if dismantle_mode:
		_build_status_label.text = (
			"Dismantle · %s" % status_text if target_id != &"" else status_text
		)
	else:
		var selected: BuildingDefinition = _find_building(_selected_building_id)
		if selected != null:
			_build_status_label.text = (
				"%s · %s placement · turn %d/4\n%s"
				% [
					selected.display_name,
					str(state.get("placement_mode", "free")).capitalize(),
					int(state.get("rotation_steps", 0)) + 1,
					status_text,
				]
			)
		else:
			_build_status_label.text = status_text
	var mode_id: String = str(state.get("placement_mode", "free"))
	var mode_index: int = 0 if mode_id == "free" else 1
	if _placement_mode_option.selected != mode_index:
		_placement_mode_option.select(mode_index)


func show_crafting_panel(station_id: StringName, recipes: Array[RecipeDefinition]) -> void:
	if not is_instance_valid(_craft_panel):
		return
	_craft_station_id = station_id
	_available_recipes = recipes.duplicate()
	_selected_recipe_id = &""
	_craft_confirm_button.disabled = true
	_craft_panel.visible = true
	_build_panel.visible = false
	if is_instance_valid(_farm_panel) and _farm_panel.visible:
		_farm_panel.visible = false
		_farm_button.text = "Farm"
		farm_panel_toggled.emit(false)
	_craft_status_label.text = (
		"Hand crafting"
		if station_id == &"hand"
		else "Field Workbench · confirm to consume materials"
	)
	_rebuild_recipe_buttons()


func set_craft_selection_result(result: Dictionary) -> void:
	if not is_instance_valid(_craft_status_label):
		return
	if not bool(result.get("ok", false)):
		_selected_recipe_id = &""
		_craft_confirm_button.disabled = true
		_craft_status_label.text = str(result.get("error", "Recipe cannot be selected."))
		return
	var recipe: RecipeDefinition = _find_recipe(_selected_recipe_id)
	if recipe != null:
		_craft_status_label.text = (
			"Ready: %s · confirm to craft; Cancel consumes nothing." % recipe.display_name
		)
		_craft_confirm_button.disabled = false


func set_craft_result(result: Dictionary) -> void:
	if not is_instance_valid(_craft_status_label):
		return
	_craft_status_label.text = str(result.get("message", result.get("error", "Crafting finished.")))
	if bool(result.get("ok", false)):
		_craft_panel.visible = false
		show_feedback(_craft_status_label.text)


func hide_crafting_panel() -> void:
	if is_instance_valid(_craft_panel):
		_craft_panel.visible = false
	_selected_recipe_id = &""


func _rebuild_building_buttons() -> void:
	if not is_instance_valid(_building_list):
		return
	for child in _building_list.get_children():
		child.queue_free()
	for building in _available_buildings:
		var button := Button.new()
		button.text = "%s  ·  %s" % [building.display_name, _format_costs(building.costs)]
		button.custom_minimum_size = Vector2(0.0, 38.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_building_button_pressed.bind(building.building_id))
		_building_list.add_child(button)


func _rebuild_recipe_buttons() -> void:
	if not is_instance_valid(_recipe_list):
		return
	for child in _recipe_list.get_children():
		child.queue_free()
	if _available_recipes.is_empty():
		_craft_status_label.text = "No recipes are available at this station."
		return
	for recipe in _available_recipes:
		var button := Button.new()
		var output_name: String = _item_name(recipe.output_item_id)
		button.text = (
			"%s · %s → %d %s"
			% [
				recipe.display_name,
				_format_costs(recipe.ingredients),
				recipe.output_quantity,
				output_name,
			]
		)
		button.custom_minimum_size = Vector2(0.0, 44.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_on_recipe_button_pressed.bind(recipe.recipe_id))
		_recipe_list.add_child(button)


func _find_building(building_id: StringName) -> BuildingDefinition:
	for building in _available_buildings:
		if building.building_id == building_id:
			return building
	return null


func _find_recipe(recipe_id: StringName) -> RecipeDefinition:
	for recipe in _available_recipes:
		if recipe.recipe_id == recipe_id:
			return recipe
	return null


func _format_costs(costs: Array[Dictionary]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for cost in costs:
		parts.append(
			(
				"%d %s"
				% [
					int(cost.get("quantity", 0)),
					_item_name(StringName(str(cost.get("item_id", ""))))
				]
			)
		)
	return ", ".join(parts)


func _item_name(item_id: StringName) -> String:
	var definition: ItemDefinition = (
		_player.inventory.get_definition(item_id) if is_instance_valid(_player) else null
	)
	if definition != null:
		return definition.display_name
	var suffix: String = str(item_id).get_slice(".", str(item_id).get_slice_count(".") - 1)
	return suffix.replace("_", " ").capitalize()


func _on_building_button_pressed(building_id: StringName) -> void:
	_selected_building_id = building_id
	building_selected.emit(building_id)


func _on_recipe_button_pressed(recipe_id: StringName) -> void:
	_selected_recipe_id = recipe_id
	_craft_confirm_button.disabled = true
	_craft_status_label.text = "Checking ingredients and output capacity..."
	recipe_selected.emit(recipe_id)


func _on_placement_mode_option_selected(index: int) -> void:
	placement_mode_selected.emit(StringName(str(_placement_mode_option.get_item_metadata(index))))


func _on_dismantle_mode_toggled(enabled: bool) -> void:
	dismantle_mode_toggled.emit(enabled)


func _on_craft_cancel_pressed() -> void:
	craft_cancel_requested.emit()
	hide_crafting_panel()


func _on_interaction_attempted(target: Object) -> void:
	if not target is PlacedStructure:
		return
	var structure: PlacedStructure = target as PlacedStructure
	if structure.definition != null and not str(structure.definition.workstation_id).is_empty():
		craft_station_requested.emit(structure.definition.workstation_id)


func _toggle_camera() -> void:
	if is_instance_valid(_player):
		_player.camera_manager.toggle_mode()
	_refresh_camera_button()


func _on_camera_mode_changed(_mode_name: String) -> void:
	_refresh_camera_button()


func _refresh_camera_button() -> void:
	if not is_instance_valid(_camera_button):
		return
	if not is_instance_valid(_player):
		_camera_button.text = "Camera unavailable"
		return
	var label: String = (
		"First person"
		if _player.camera_manager.camera_mode == CameraManager.CameraMode.FIRST_PERSON
		else "Third person"
	)
	_camera_button.text = "Camera: %s" % label


func _on_quality_selected(index: int) -> void:
	var mode_name: String = str(_quality_option.get_item_metadata(index))
	if (
		not is_instance_valid(_quality_manager)
		or not bool(_quality_manager.call("set_quality_mode", mode_name))
	):
		show_notice("That graphics mode could not be selected.")


func _sync_quality_option() -> void:
	if not is_instance_valid(_quality_option):
		return
	if not is_instance_valid(_quality_manager):
		return
	var mode_index: int = ["adaptive", "high", "medium", "low"].find(
		str(_quality_manager.get("requested_mode"))
	)
	if mode_index >= 0:
		_quality_option.select(mode_index)


func _on_quality_changed(_requested_mode: String, _active_profile: String) -> void:
	_sync_quality_option()


func _on_save_pressed() -> void:
	manual_save_requested.emit()


func _on_interaction_target_changed(_target: Interactable, prompt: String) -> void:
	set_interaction_prompt(prompt)


func _on_inventory_changed(_owner_id: StringName, _revision: int) -> void:
	_refresh_inventory()


func _refresh_inventory() -> void:
	if not is_instance_valid(_inventory_label) or not is_instance_valid(_player):
		return
	var inventory: InventorySystem = _player.inventory
	var occupied_slots: int = 0
	for stack in inventory.get_all_slots():
		if not stack.is_empty():
			occupied_slots += 1
	var fiber_count: int = inventory.get_item_count(&"solarworld.material.plant_fiber")
	var wood_count: int = inventory.get_item_count(&"solarworld.material.wood")
	var stone_count: int = inventory.get_item_count(&"solarworld.material.stone")
	var cord_count: int = inventory.get_item_count(&"solarworld.material.fiber_cord")
	var plank_count: int = inventory.get_item_count(&"solarworld.material.timber_plank")
	var sunbean_count: int = inventory.get_item_count(&"solarworld.seed.sunbean")
	var cloudroot_count: int = inventory.get_item_count(&"solarworld.seed.cloudroot")
	var water_count: int = inventory.get_item_count(&"solarworld.liquid.rainwater_flask")
	var meal_count: int = inventory.get_item_count(&"solarworld.food.forager_meal")
	var backpack_summary: String = (
		"Pack %d/%d · Fiber %d · Wood %d · Stone %d · Cord %d · Plank %d"
		% [
			occupied_slots,
			inventory.get_slot_count(),
			fiber_count,
			wood_count,
			stone_count,
			cord_count,
			plank_count,
		]
	)
	var farm_summary: String = (
		"Seeds %d/%d · Water %d · Meals %d"
		% [sunbean_count, cloudroot_count, water_count, meal_count]
	)
	_inventory_label.text = backpack_summary + "\n" + farm_summary


func _update_status() -> void:
	if not is_instance_valid(_status_label) or not is_instance_valid(_performance_label):
		return
	if Time.get_ticks_msec() < _notice_expires_msec:
		_status_label.text = _notice_text
	else:
		var quality: Dictionary = {}
		if is_instance_valid(_quality_manager):
			var raw_quality: Variant = _quality_manager.call("get_status")
			if raw_quality is Dictionary:
				quality = raw_quality
		else:
			quality = {"requested_mode": "adaptive", "active_profile": "medium"}
		var mode_name: String = str(quality.get("requested_mode", "adaptive")).capitalize()
		var profile_name: String = str(quality.get("active_profile", "medium")).capitalize()
		var frame_ms: float = float(quality.get("p90_frame_ms", 0.0))
		var benchmark_text: String = (
			" · calibrating" if bool(quality.get("is_assessing", false)) else ""
		)
		var frame_text: String = " · p90 %.1f ms" % frame_ms if frame_ms > 0.0 else ""
		_status_label.text = (
			"Graphics: %s / %s%s%s" % [mode_name, profile_name, frame_text, benchmark_text]
		)
	var fps: int = Engine.get_frames_per_second()
	var performance_text: String = (
		"FPS %d  ·  WASD / joystick move  ·  Shift sprint  ·  Space jump  ·  "
		+ "E use  ·  B build  ·  F farm  ·  drag / mouse look  ·  C camera  ·  F5 save"
	)
	_performance_label.text = performance_text % fps
