extends SceneTree

const WORLD_MANAGER_SCENE: PackedScene = preload("res://scenes/world/world_manager.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player_rig.tscn")
const HOME_ISLAND_SCENE: PackedScene = preload("res://scenes/islands/home_island.tscn")
const FOUNDATION_HUD_SCRIPT: Script = preload("res://scripts/ui/foundation_hud.gd")
const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/saving/save_manager.gd")
const MOBILE_CONTROLS_SCRIPT: Script = preload("res://scripts/ui/mobile_controls.gd")
const INVENTORY_SYSTEM_SCRIPT: Script = preload("res://scripts/inventory/inventory_system.gd")
const ITEM_DEFINITION_SCRIPT: Script = preload("res://scripts/inventory/item_definition.gd")
const APP_BOOTSTRAP_SCRIPT: Script = preload("res://scripts/core/app_bootstrap.gd")

var _failures: int = 0
var _game: Node3D
var _world_manager: WorldManager
var _player: PlayerController
var _hud: FoundationHUD
var _mobile_controls: CanvasLayer
var _save_manager: Node
var _last_feedback: String = ""


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_game = Node3D.new()
	_game.name = "PlayerGameplayTestRoot"
	root.add_child(_game)
	_mobile_controls = MOBILE_CONTROLS_SCRIPT.new() as CanvasLayer
	_mobile_controls.set("force_visible_for_testing", true)
	_game.add_child(_mobile_controls)
	_world_manager = WORLD_MANAGER_SCENE.instantiate() as WorldManager
	_game.add_child(_world_manager)
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_game.add_child(_player)
	_hud = FOUNDATION_HUD_SCRIPT.new() as FoundationHUD
	_game.add_child(_hud)
	_save_manager = SAVE_MANAGER_SCRIPT.new()
	_save_manager.set(
		"storage_root", "user://solarworld_player_gameplay_%d" % Time.get_ticks_usec()
	)
	_save_manager.call("set_active_slot", 1)
	_save_manager.call("set_autosave_enabled", false)
	_save_manager.call("set_snapshot_provider", Callable(self, "_capture_snapshot"))
	root.add_child(_save_manager)
	_player.interaction_feedback.connect(_on_interaction_feedback)
	await process_frame
	await physics_frame
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(8)
	_test_scene_contracts()
	await _test_locomotion_and_character()
	_test_mobile_controls()
	await _test_interaction_range_and_occlusion()
	await _test_harvest_pickup_and_inventory()
	_test_save_restore_and_legacy_compatibility()
	if _failures == 0:
		print("Player Gameplay and World Interaction tests passed.")
	else:
		push_error("Player Gameplay and World Interaction tests failed: %d" % _failures)
	_release_all_actions()
	_game.queue_free()
	_save_manager.queue_free()
	quit(_failures)


func _test_scene_contracts() -> void:
	var island: IslandScene = _world_manager.get_active_island()
	_check(island != null, "home island loads with the gameplay scene")
	if island == null:
		return
	_check(
		island.get_resource_nodes().size() == 13, "authored island builds stable harvestable nodes"
	)
	_check(
		_player.inventory.get_definition(&"solarworld.material.plant_fiber") != null,
		"player inventory registers fiber"
	)
	_check(
		_player.inventory.get_definition(&"solarworld.material.wood") != null,
		"player inventory registers wood"
	)
	_check(
		_player.inventory.get_definition(&"solarworld.material.stone") != null,
		"player inventory registers stone"
	)
	_check(
		_player.get_node_or_null("Visual/FieldRig/TorsoPivot") != null,
		"player uses the original articulated field-character rig"
	)
	_check(
		(
			_player.get_node_or_null("CameraManager/Camera3D/InteractionDetector")
			is InteractionDetector
		),
		"camera has a reusable interaction detector"
	)
	_check(
		_player.get_node_or_null("CollisionShape3D") is CollisionShape3D,
		"animated visuals retain an independent player collider"
	)


func _test_locomotion_and_character() -> void:
	_check(_player.is_on_floor(), "player starts grounded on the island")
	var collider: CollisionShape3D = _player.get_node("CollisionShape3D") as CollisionShape3D
	var original_collision_height: float = (collider.shape as CapsuleShape3D).height
	var start_position: Vector3 = _player.global_position
	Input.action_press("move_forward")
	await _wait_physics_frames(22)
	Input.action_release("move_forward")
	_check(
		_player.global_position.distance_to(start_position) > 0.45,
		"camera-relative movement advances the player"
	)
	_check(
		_player._visual.get_locomotion_state_name() in ["walk", "run"],
		"movement selects a matching character locomotion state"
	)
	_check(
		absf(float(_player._visual.get_node("FieldRig/LeftLegPivot").rotation.x)) > 0.01,
		"procedural gait animates an articulated leg"
	)
	Input.action_press("move_forward")
	Input.action_press("move_right")
	for _frame in range(40):
		await physics_frame
	var diagonal_speed: float = Vector2(_player.velocity.x, _player.velocity.z).length()
	Input.action_release("move_forward")
	Input.action_release("move_right")
	_check(
		diagonal_speed <= _player.walk_speed + 0.15,
		"diagonal input is normalized to the configured walk speed"
	)
	await _wait_physics_frames(12)
	var grounded_position: Vector3 = _player.global_position
	Input.action_press("jump")
	await _wait_physics_frames(2)
	var initial_jump_speed: float = _player.velocity.y
	Input.action_release("jump")
	await _wait_physics_frames(18)
	_check(
		initial_jump_speed > _player.jump_velocity * 0.75,
		"jump input applies a reliable upward impulse"
	)
	_check(
		_player.global_position.y > grounded_position.y + 0.45,
		"gravity and jump produce a measurable airborne arc"
	)
	_check(
		_player._visual.get_locomotion_state_name() in ["jump", "fall", "land"],
		"character animation follows the airborne movement state"
	)
	await _wait_until_grounded(90)
	_check(_player.is_on_floor(), "gravity returns the player to a walkable floor")
	_check(
		absf((collider.shape as CapsuleShape3D).height - original_collision_height) < 0.001,
		"locomotion animation does not distort the gameplay collider"
	)
	_player.camera_manager.toggle_mode()
	_check(
		_player.camera_manager.camera_mode == CameraManager.CameraMode.FIRST_PERSON,
		"camera switching remains available from the shared player"
	)
	_player.camera_manager.toggle_mode()
	_check(
		_player.camera_manager.camera_mode == CameraManager.CameraMode.THIRD_PERSON,
		"camera can switch back without replacing player state"
	)
	await _test_body_blockers()
	await _test_coyote_and_jump_buffer()


func _test_body_blockers() -> void:
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(6)
	var start_position: Vector3 = _player.global_position
	var wall := StaticBody3D.new()
	wall.name = "MovementCollisionTestWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(2.0, 2.8, 0.4)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	_game.add_child(wall)
	wall.global_position = start_position + Vector3(0.0, 1.4, -1.1)
	await _wait_physics_frames(2)
	Input.action_press("move_forward")
	await _wait_physics_frames(36)
	Input.action_release("move_forward")
	var forward_displacement: float = start_position.z - _player.global_position.z
	_check(
		forward_displacement < 1.1 and _player.is_on_wall(),
		"character collider slides against a blocking wall instead of passing through"
	)
	wall.queue_free()
	await _wait_physics_frames(2)
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(6)
	var jump_start_y: float = _player.global_position.y
	var ceiling := StaticBody3D.new()
	ceiling.name = "JumpCeilingTestBlock"
	ceiling.collision_layer = 1
	ceiling.collision_mask = 0
	var ceiling_shape := CollisionShape3D.new()
	var ceiling_box := BoxShape3D.new()
	ceiling_box.size = Vector3(2.0, 0.2, 2.0)
	ceiling_shape.shape = ceiling_box
	ceiling.add_child(ceiling_shape)
	_game.add_child(ceiling)
	ceiling.global_position = _player.global_position + Vector3(0.0, 2.05, 0.0)
	await _wait_physics_frames(2)
	Input.action_press("jump")
	await _wait_physics_frames(2)
	Input.action_release("jump")
	var maximum_height: float = _player.global_position.y
	for _frame in range(10):
		await physics_frame
		maximum_height = maxf(maximum_height, _player.global_position.y)
	_check(
		maximum_height - jump_start_y < 0.75,
		"jumping into a low ceiling is collision-limited rather than passing through"
	)
	ceiling.queue_free()
	await _wait_physics_frames(2)
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(6)


func _test_coyote_and_jump_buffer() -> void:
	var platform := StaticBody3D.new()
	platform.name = "CoyoteTimingTestPlatform"
	platform.collision_layer = 1
	platform.collision_mask = 0
	var platform_shape := CollisionShape3D.new()
	var platform_box := BoxShape3D.new()
	platform_box.size = Vector3(3.0, 0.5, 3.0)
	platform_shape.shape = platform_box
	platform.add_child(platform_shape)
	_game.add_child(platform)
	platform.global_position = Vector3(30.0, 30.0, 0.0)
	_player.global_position = Vector3(30.0, 30.37, 0.0)
	_player.velocity = Vector3.ZERO
	await _wait_until_grounded(30)
	_check(_player.is_on_floor(), "timing fixture provides a small isolated ledge")
	_player.global_position.x = 32.2
	_player.velocity = Vector3.ZERO
	await _wait_physics_frames(2)
	_check(not _player.is_on_floor(), "player can leave the ledge into a short fall")
	_check(
		_player._coyote_time_remaining > 0.0,
		"ground contact grants a bounded coyote-jump window after leaving the ledge"
	)
	Input.action_press("jump")
	await _wait_physics_frames(2)
	var coyote_jump_speed: float = _player.velocity.y
	Input.action_release("jump")
	_check(coyote_jump_speed > 0.0, "jump remains available briefly after walking off an edge")
	platform.queue_free()
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(8)
	var floor_position: Vector3 = _player.global_position
	_player.global_position.y += 0.28
	_player.velocity = Vector3.ZERO
	await _wait_physics_frames(2)
	var falling_before_buffer: bool = not _player.is_on_floor()
	_player.velocity.y = -1.2
	Input.action_press("jump")
	await _wait_physics_frames(10)
	Input.action_release("jump")
	_check(falling_before_buffer, "jump-buffer fixture presses during a short fall")
	_check(
		_player.velocity.y > 0.0 or _player.global_position.y > floor_position.y + 0.15,
		"buffered jump triggers as the player regains the floor"
	)
	await _wait_until_grounded(90)
	_world_manager.place_player_at_active_spawn(_player)
	await _wait_physics_frames(6)


func _test_mobile_controls() -> void:
	var joystick: SolarVirtualJoystick = (
		_mobile_controls.get_node("MobileControlsRoot/MovementJoystick") as SolarVirtualJoystick
	)
	var look_zone: Control = _mobile_controls.get_node("MobileControlsRoot/CameraLookZone")
	_check(
		(
			joystick.accessibility_name == "Movement joystick"
			and not joystick.accessibility_description.is_empty()
			and joystick.focus_mode == Control.FOCUS_ACCESSIBILITY
		),
		"movement joystick exposes a screen-reader name, description, and accessibility focus"
	)
	_check(
		(
			look_zone.accessibility_name == "Camera look area"
			and not look_zone.accessibility_description.is_empty()
			and look_zone.focus_mode == Control.FOCUS_ACCESSIBILITY
		),
		"camera look gesture area exposes a screen-reader name and usage description"
	)
	joystick.size = Vector2(176.0, 176.0)
	joystick._update_from_position(Vector2(88.0, 0.0))
	_check(
		Input.is_action_pressed("move_forward"), "virtual joystick drives the shared forward action"
	)
	joystick._release_joystick()
	_check(
		not Input.is_action_pressed("move_forward"), "joystick release clears its movement action"
	)
	_mobile_controls.call("_on_action_button_down", "jump", true)
	_check(Input.is_action_pressed("jump"), "touch jump presses the shared jump action")
	_mobile_controls.call("_on_action_button_up", "jump", true)
	_check(not Input.is_action_pressed("jump"), "touch jump release clears the shared action")
	var camera_before: Dictionary = _player.camera_manager.get_camera_state()
	var touch := InputEventScreenTouch.new()
	touch.index = 31
	touch.position = Vector2(640.0, 120.0)
	touch.pressed = true
	_mobile_controls.call("_on_look_zone_input", touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 31
	drag.position = Vector2(668.0, 143.0)
	_mobile_controls.call("_on_look_zone_input", drag)
	var camera_after: Dictionary = _player.camera_manager.get_camera_state()
	_check(
		(
			absf(float(camera_after["yaw"]) - float(camera_before["yaw"])) > 0.01
			and absf(float(camera_after["pitch"]) - float(camera_before["pitch"])) > 0.01
		),
		"touch drag is connected to camera look after scene initialization"
	)
	var release := InputEventScreenTouch.new()
	release.index = 31
	release.pressed = false
	_mobile_controls.call("_on_look_zone_input", release)
	var previous_mode: CameraManager.CameraMode = _player.camera_manager.camera_mode
	_mobile_controls.call("_on_action_button_down", "camera_toggle", false)
	_check(
		_player.camera_manager.camera_mode != previous_mode,
		"one-shot touch camera action switches modes immediately through the shared controller"
	)
	_mobile_controls.call("_on_action_button_down", "camera_toggle", false)
	await _wait_physics_frames(3)
	_check(
		_mobile_controls.visible, "touch controls can be exposed for deterministic acceptance tests"
	)
	_test_mobile_control_layout()


func _test_mobile_control_layout() -> void:
	var layouts: Array = _mobile_controls.get("_action_button_layouts")
	var viewport_sizes: Array[Vector2] = [
		Vector2(480.0, 320.0),
		Vector2(640.0, 360.0),
		Vector2(640.0, 480.0),
		Vector2(800.0, 480.0),
		Vector2(1280.0, 720.0),
		Vector2(1920.0, 1080.0)
	]
	for viewport_size in viewport_sizes:
		var scale: float = clampf(viewport_size.y / 720.0, 0.75, 1.25)
		var safe_margins := Vector4(18.0, 12.0, 24.0, 10.0)
		if viewport_size == Vector2(640.0, 360.0):
			safe_margins = Vector4(34.0, 24.0, 42.0, 30.0)
		var joystick_size: float = 176.0 * scale
		var joystick_rect := Rect2(
			Vector2(
				safe_margins.x + 24.0 * scale,
				viewport_size.y - safe_margins.w - joystick_size - 24.0 * scale
			),
			Vector2.ONE * joystick_size
		)
		_check(
			(
				joystick_rect.position.x >= safe_margins.x
				and joystick_rect.end.x <= viewport_size.x - safe_margins.z
				and joystick_rect.position.y >= safe_margins.y
				and joystick_rect.end.y <= viewport_size.y - safe_margins.w
			),
			"movement joystick stays inside the synthetic safe area at %s" % str(viewport_size)
		)
		var button_rects: Array[Rect2] = []
		for layout in layouts:
			var button := layout["button"] as Button
			var button_rect: Rect2 = _mobile_controls.call(
				"get_action_button_rect",
				viewport_size,
				safe_margins,
				layout["size"],
				float(layout["right_margin"]),
				float(layout["bottom_margin"]),
				bool(layout["top_aligned"])
			)
			var action_name: String = str(button.accessibility_name)
			_check(
				button_rect.size.x >= 48.0 and button_rect.size.y >= 48.0,
				"%s keeps a 48-unit touch target at %s" % [action_name, str(viewport_size)]
			)
			_check(
				(
					button_rect.position.x >= safe_margins.x
					and button_rect.end.x <= viewport_size.x - safe_margins.z
					and button_rect.position.y >= safe_margins.y
					and button_rect.end.y <= viewport_size.y - safe_margins.w
				),
				"%s stays inside the synthetic safe area at %s" % [action_name, str(viewport_size)]
			)
			_check(
				(
					button.accessibility_name.strip_edges() != ""
					and button.accessibility_description.strip_edges() != ""
					and button.focus_mode != Control.FOCUS_NONE
				),
				"%s has a spoken name, description, and keyboard/gamepad focus" % action_name
			)
			_check(
				not button_rect.intersects(joystick_rect),
				(
					"%s does not overlap the movement joystick at %s"
					% [action_name, str(viewport_size)]
				)
			)
			for previous_rect in button_rects:
				_check(
					not button_rect.intersects(previous_rect),
					"touch targets do not overlap at %s" % str(viewport_size)
				)
			button_rects.append(button_rect)


func _test_interaction_range_and_occlusion() -> void:
	var island: IslandScene = _world_manager.get_active_island()
	var tree: HarvestableResourceNode = _find_resource_style(island, "tree")
	if tree == null:
		_check(false, "authored canopy tree is available for interaction tests")
		return
	await _position_player_in_front_of(tree, 5.0)
	var detector: InteractionDetector = _player.camera_manager.get_interaction_detector()
	detector.max_interaction_distance = 3.6
	detector.refresh_target()
	_check(
		detector.current_target == null,
		"interaction detector rejects targets outside its configured range"
	)
	await _position_player_in_front_of(tree, 2.6)
	detector.refresh_target()
	_check(
		detector.current_target == tree, "camera ray selects an available resource target in range"
	)
	_check(
		detector.current_prompt == "Harvest Canopy Tree",
		"selected target exposes a contextual action prompt"
	)
	_check(
		_hud.get_node("HudRoot/InteractionPrompt").visible,
		"HUD presents the current available interaction"
	)
	var pre_touch_world_state: Dictionary = island.serialize_runtime_state()
	var uses_before_touch: int = tree.remaining_uses
	var wood_before_touch: int = _player.inventory.get_item_count(&"solarworld.material.wood")
	_mobile_controls.call("_on_action_button_down", "interact", false)
	await _wait_physics_frames(2)
	_check(
		(
			tree.remaining_uses == uses_before_touch - 1
			and island.get_resource_pickups().size() == 1
			and _player.inventory.get_item_count(&"solarworld.material.wood") == wood_before_touch
		),
		"touch USE routes through the shared interaction and harvests without skipping pickup"
	)
	_check(
		island.restore_runtime_state(pre_touch_world_state),
		"touch interaction fixture restores its pre-test world state"
	)
	await _wait_physics_frames(2)
	detector.refresh_target()
	detector.max_interaction_distance = 9.0
	_player.camera_manager.set_camera_mode(CameraManager.CameraMode.THIRD_PERSON)
	await _wait_physics_frames(3)
	detector.refresh_target()
	_check(
		detector.current_target == tree,
		"third-person camera continues to detect the same world target"
	)
	_player.camera_manager.set_camera_mode(CameraManager.CameraMode.FIRST_PERSON)
	detector.max_interaction_distance = 3.6
	await _wait_physics_frames(3)
	detector.refresh_target()
	var wall := StaticBody3D.new()
	wall.name = "InteractionOcclusionTestWall"
	wall.collision_layer = 1
	wall.collision_mask = 0
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(1.4, 2.6, 0.38)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	_game.add_child(wall)
	var wall_world_position: Vector3 = tree.global_position + Vector3(0.0, 1.4, 1.25)
	wall.global_position = wall_world_position
	await _wait_physics_frames(2)
	detector.refresh_target()
	_check(detector.current_target == null, "non-interactable collision blocks target selection")
	_check(
		not _hud.get_node("HudRoot/InteractionPrompt").visible,
		"occlusion clears the contextual HUD prompt"
	)
	wall.queue_free()
	await _wait_physics_frames(2)
	detector.refresh_target()
	_check(detector.current_target == tree, "prompt returns when the line of sight is clear")
	_check(
		_hud.get_node("HudRoot/InteractionPrompt").visible,
		"HUD restores the prompt for a visible target"
	)


func _test_harvest_pickup_and_inventory() -> void:
	var island: IslandScene = _world_manager.get_active_island()
	var tree: HarvestableResourceNode = _find_resource_style(island, "tree")
	if tree == null:
		_check(false, "harvestable tree remains available after interaction checks")
		return
	await _position_player_in_front_of(tree, 2.6)
	var before_uses: int = tree.remaining_uses
	var before_wood: int = _player.inventory.get_item_count(&"solarworld.material.wood")
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await _wait_physics_frames(2)
	_check(tree.remaining_uses == before_uses - 1, "interact harvests exactly one node use")
	_check(
		_player.inventory.get_item_count(&"solarworld.material.wood") == before_wood,
		"harvest output enters the world as a pickup before inventory transfer"
	)
	_check(
		island.get_resource_pickups().size() == 1, "successful harvest creates one stable-ID pickup"
	)
	_check(
		_last_feedback.contains("Harvested 3 Canopy Tree"),
		"successful harvest reports its actual yield to the player"
	)
	_check(
		_hud.get_node("HudRoot/InteractionFeedback").visible,
		"successful harvest appears as short-lived HUD feedback"
	)
	var detector: InteractionDetector = _player.camera_manager.get_interaction_detector()
	detector.refresh_target()
	_check(detector.current_target is ResourcePickup, "nearby pickup becomes the contextual target")
	_check(
		detector.current_prompt.begins_with("Collect Wood"),
		"pickup prompt uses the registered inventory item name"
	)
	var first_pickup: ResourcePickup = island.get_resource_pickups()[0]
	var first_pickup_id: StringName = first_pickup.pickup_id
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await _wait_physics_frames(2)
	_check(
		_player.inventory.get_item_count(&"solarworld.material.wood") == before_wood + 3,
		"pickup interaction transfers the exact resource quantity"
	)
	_check(
		str(_hud.get_node("HudRoot/FoundationPanel/HUDLayout/InventorySummary").text).contains(
			"Wood 3"
		),
		"inventory HUD reflects the real accepted pickup count"
	)
	_check(
		island.get_resource_pickups().is_empty(),
		"fully collected pickup is removed from the world registry"
	)
	_check(not is_instance_valid(first_pickup), "fully collected pickup is freed after transfer")
	_check(
		_last_feedback.contains("Collected 3 Wood"),
		"successful pickup reports the accepted inventory quantity"
	)
	_check(not str(first_pickup_id).is_empty(), "pickup identity is stable and non-empty")
	await _position_player_in_front_of(tree, 2.6)
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await _wait_physics_frames(2)
	_check(tree.remaining_uses == 0, "resource node visibly depletes after its configured uses")
	_check(
		island.get_resource_pickups().size() == 1,
		"depletion creates the final yield once instead of awarding it twice"
	)
	await _position_player_in_front_of(tree, 1.9)
	detector.refresh_target()
	_check(
		detector.current_target is ResourcePickup,
		"depleted node clears its collision so its remaining pickup is targetable"
	)
	Input.action_press("interact")
	await physics_frame
	Input.action_release("interact")
	await _wait_physics_frames(2)
	_check(
		_player.inventory.get_item_count(&"solarworld.material.wood") == before_wood + 6,
		"two harvests and two pickups conserve the exact wood total"
	)
	_check(island.get_resource_pickups().is_empty(), "last resource pickup is collected once")

	var fern: HarvestableResourceNode = _find_resource_style(island, "fern")
	var stone: HarvestableResourceNode = _find_resource_style(island, "stone")
	_check(fern != null and stone != null, "plant and stone resource definitions are instantiated")
	if fern != null and stone != null:
		var fern_result: Dictionary = fern.execute_interaction(_player)
		var stone_result: Dictionary = stone.execute_interaction(_player)
		_check(
			bool(fern_result.get("ok", false)),
			"plant-fiber resource uses the common interaction contract"
		)
		_check(
			bool(stone_result.get("ok", false)),
			"stone resource uses the common interaction contract"
		)
		_check(
			island.get_resource_pickups().size() == 2,
			"different nodes produce separate world pickups"
		)
		var saved_world_state: Dictionary = island.serialize_runtime_state()
		_check(
			island.can_restore_runtime_state(saved_world_state),
			"resource and pickup state validates before restore"
		)
		var malformed_world_state: Dictionary = _world_manager.serialize_state()
		var malformed_descriptor: Dictionary = malformed_world_state["active_island"]
		var malformed_runtime: Dictionary = malformed_descriptor["runtime_state"]
		var malformed_resources: Array = malformed_runtime["resources"]
		var malformed_resource: Dictionary = malformed_resources[0]
		malformed_resource["remaining_uses"] = 99
		malformed_resources[0] = malformed_resource
		malformed_runtime["resources"] = malformed_resources
		malformed_descriptor["runtime_state"] = malformed_runtime
		malformed_world_state["active_island"] = malformed_descriptor
		var live_world_state: Dictionary = island.serialize_runtime_state()
		_check(
			(
				not _world_manager.can_restore_state(malformed_world_state)
				and island.serialize_runtime_state() == live_world_state
			),
			"malformed world save is rejected during preflight without mutating resources"
		)
		var saved_inventory_state: Dictionary = _player.inventory.serialize_state()
		var save_result: Dictionary = _save_manager.call("save_current")
		_check(
			bool(save_result.get("ok", false)),
			"gameplay snapshot writes through the existing SaveManager"
		)
		var load_result: Dictionary = _save_manager.call("load_slot", 1)
		_check(
			bool(load_result.get("ok", false)),
			"gameplay snapshot reads through the existing SaveManager"
		)
		var loaded_data: Dictionary = load_result.get("data", {})
		var loaded_world: Variant = loaded_data.get("world", {})
		var loaded_inventory: Variant = loaded_data.get("inventory", {})
		_check(
			loaded_data.get("schema", 0) == 3 and loaded_inventory is Dictionary,
			"snapshot contains the new independently versioned inventory payload"
		)
		var fern_pickup: ResourcePickup = _find_pickup_for_item(
			island, &"solarworld.material.plant_fiber"
		)
		if fern_pickup != null:
			fern_pickup.execute_interaction(_player)
		_check(
			_player.inventory.get_item_count(&"solarworld.material.plant_fiber") == 2,
			"a saved plant pickup can be collected before restore"
		)
		_check(
			island.get_resource_pickups().size() == 1, "collecting one item leaves the other pickup"
		)
		var restored_world: bool = (
			_world_manager.restore_state(loaded_world) if loaded_world is Dictionary else false
		)
		var restored_inventory: Dictionary = _player.inventory.restore_state(loaded_inventory)
		_check(restored_world, "save restore returns depleted uses and stable world pickups")
		_check(
			bool(restored_inventory.get("ok", false)),
			"save restore returns inventory counts and owner"
		)
		_check(
			fern.remaining_uses == 2 and island.get_resource_pickups().size() == 2,
			"load restores node depletion and both uncollected pickup identities"
		)
		_check(
			(
				_player.inventory.serialize_state().get("slots", [])
				== saved_inventory_state.get("slots", [])
			),
			"inventory restore exactly matches the saved stack state"
		)
		_test_partial_pickup_capacity(island)


func _test_partial_pickup_capacity(island: IslandScene) -> void:
	var test_actor := Node3D.new()
	test_actor.name = "PickupCapacityTestActor"
	var inventory: InventorySystem = INVENTORY_SYSTEM_SCRIPT.new()
	inventory.name = "Inventory"
	inventory.owner_id = &"player.pickup-capacity-test"
	inventory.starting_slots = 1
	inventory.definition_paths = PackedStringArray(
		[
			"res://data/items/plant_fiber.tres",
			"res://data/items/wood.tres",
			"res://data/items/stone.tres",
		]
	)
	test_actor.add_child(inventory)
	root.add_child(test_actor)
	inventory.add_item(&"solarworld.material.stone", 99)
	var partial_pickup_id: StringName = &"solarworld.test.pickup.partial"
	var spawn_result: Dictionary = island.spawn_resource_pickup(
		partial_pickup_id,
		&"solarworld.material.stone",
		2,
		island.to_global(Vector3(2.0, island.get_surface_height(2.0, 3.0) + 0.9, 3.0))
	)
	_check(bool(spawn_result.get("ok", false)), "test pickup is registered before capacity checks")
	var pickup: ResourcePickup
	for candidate in island.get_resource_pickups():
		if candidate.pickup_id == partial_pickup_id:
			pickup = candidate
			break
	_check(pickup != null, "capacity test resolves its own stable pickup ID")
	if pickup == null:
		test_actor.queue_free()
		return
	var full_result: Dictionary = pickup.execute_interaction(test_actor)
	_check(
		not bool(full_result.get("ok", false)), "full inventory rejects pickup without losing it"
	)
	_check(pickup.quantity == 2, "zero-capacity pickup leaves the complete world stack")
	inventory.remove_item(&"solarworld.material.stone", 1)
	var partial_result: Dictionary = pickup.execute_interaction(test_actor)
	_check(
		bool(partial_result.get("ok", false)), "pickup accepts remaining inventory stack capacity"
	)
	_check(
		(
			int(partial_result.get("added", 0)) == 1
			and int(partial_result.get("remaining", 0)) == 1
			and pickup.quantity == 1
		),
		"partial pickup transfers only one available item and preserves its remainder"
	)
	_check(
		inventory.get_total_owned_count(&"solarworld.material.stone") == 99,
		"partial pickup preserves exact total item ownership"
	)
	island.remove_resource_pickup(pickup)
	test_actor.queue_free()


func _test_save_restore_and_legacy_compatibility() -> void:
	var current_snapshot: Dictionary = _capture_snapshot()
	var malformed_snapshot: Dictionary = current_snapshot.duplicate(true)
	var malformed_inventory: Dictionary = malformed_snapshot["inventory"]
	var malformed_slots: Array = malformed_inventory["slots"]
	var malformed_stack: Dictionary = malformed_slots[0]
	malformed_stack["quantity"] = 0
	malformed_slots[0] = malformed_stack
	malformed_inventory["slots"] = malformed_slots
	malformed_snapshot["inventory"] = malformed_inventory
	var world_before_rejected_restore: Dictionary = (
		_world_manager.get_active_island().serialize_runtime_state()
	)
	var inventory_before_rejected_restore: Dictionary = _player.inventory.serialize_state()
	var bootstrap_adapter: Node3D = _make_bootstrap_adapter()
	bootstrap_adapter.call("_restore_snapshot", malformed_snapshot)
	_check(
		(
			(
				_world_manager.get_active_island().serialize_runtime_state()
				== world_before_rejected_restore
			)
			and _player.inventory.serialize_state() == inventory_before_rejected_restore
		),
		"invalid inventory payload prevents partial world or inventory restore"
	)
	bootstrap_adapter.free()
	var current_world_state: Dictionary = current_snapshot["world"]
	var legacy_world_state: Dictionary = {
		"schema_version": current_world_state["schema_version"],
		"active_island_id": current_world_state["active_island_id"],
		"discovered_island_ids": current_world_state["discovered_island_ids"].duplicate(true),
	}
	var legacy_snapshot: Dictionary = {
		"schema": 2,
		"scene_id": "solarworld.solstice_reach",
		"world": legacy_world_state,
		"player": current_snapshot["player"],
	}
	_check(
		not legacy_world_state.has("active_island"),
		"M2 compatibility fixture uses the original identity-only world payload"
	)
	var legacy_save_result: Dictionary = _save_manager.call("save_slot", 2, legacy_snapshot)
	_check(
		bool(legacy_save_result.get("ok", false)),
		"M2-shaped snapshot remains writable by the existing envelope"
	)
	var legacy_load_result: Dictionary = _save_manager.call("load_slot", 2)
	_check(bool(legacy_load_result.get("ok", false)), "M2-shaped snapshot remains readable")
	var legacy_data: Dictionary = legacy_load_result.get("data", {})
	var legacy_world: Variant = legacy_data.get("world", {})
	var legacy_world_valid: bool = (
		legacy_world is Dictionary and _world_manager.can_restore_state(legacy_world)
	)
	_check(legacy_world_valid, "M2 world state validates without an M3 runtime payload")
	var legacy_adapter: Node3D = _make_bootstrap_adapter()
	legacy_adapter.call("_restore_snapshot", legacy_data)
	var island: IslandScene = _world_manager.get_active_island()
	var legacy_world_restored: bool = (
		legacy_world_valid
		and _world_manager.get_active_island_id() == &"solarworld.island.solstice_reach"
	)
	legacy_adapter.free()
	var fern: HarvestableResourceNode = (
		_find_resource_style(island, "fern") if island != null else null
	)
	_check(
		(
			legacy_data.get("schema", 0) == 2
			and not legacy_data.has("inventory")
			and legacy_world_restored
		),
		"legacy M2 world/player saves restore without an inventory or resource payload"
	)
	_check(
		fern != null and fern.remaining_uses == fern.definition.harvest_uses,
		"legacy M2 world data restores authored resource nodes to their fresh state"
	)
	_check(
		(
			island != null
			and island.get_resource_pickups().is_empty()
			and _player.inventory.get_item_count(&"solarworld.material.wood") == 0
		),
		"legacy M2 defaults clear M3 pickups and inventory instead of retaining prior state"
	)
	_check(
		int(_save_manager.get("SAVE_VERSION")) == 1,
		"M3 does not change the SaveManager envelope version"
	)


func _make_bootstrap_adapter() -> Node3D:
	var adapter: Node3D = APP_BOOTSTRAP_SCRIPT.new() as Node3D
	adapter.set("_player", _player)
	adapter.set("_hud", _hud)
	adapter.set("_world_manager", _world_manager)
	return adapter


func _capture_snapshot() -> Dictionary:
	var position: Vector3 = _player.global_position
	return {
		"schema": 3,
		"scene_id": "solarworld.solstice_reach",
		"world": _world_manager.serialize_state(),
		"player":
		{
			"position": [position.x, position.y, position.z],
			"camera": _player.camera_manager.get_camera_state(),
		},
		"inventory": _player.inventory.serialize_state(),
	}


func _position_player_in_front_of(target: Node3D, distance: float) -> void:
	var island: IslandScene = _world_manager.get_active_island()
	var target_local: Vector3 = island.to_local(target.global_position)
	var player_local_x: float = target_local.x
	var player_local_z: float = target_local.z + distance
	var player_local_y: float = island.get_surface_height(player_local_x, player_local_z) + 0.12
	_player.global_position = island.to_global(
		Vector3(player_local_x, player_local_y, player_local_z)
	)
	_player.velocity = Vector3.ZERO
	_player.camera_manager.set_camera_mode(CameraManager.CameraMode.FIRST_PERSON)
	_player.camera_manager.restore_camera_state({"mode": "first_person", "yaw": 0.0, "pitch": 0.0})
	await _wait_physics_frames(3)


func _find_resource_style(island: IslandScene, visual_style: String) -> HarvestableResourceNode:
	for resource_node in island.get_resource_nodes():
		if (
			resource_node.definition.visual_style == visual_style
			and resource_node.remaining_uses > 0
		):
			return resource_node
	return null


func _find_pickup_for_item(island: IslandScene, item_id: StringName) -> ResourcePickup:
	for pickup in island.get_resource_pickups():
		if pickup.item_id == item_id:
			return pickup
	return null


func _on_interaction_feedback(message: String) -> void:
	_last_feedback = message


func _wait_physics_frames(count: int) -> void:
	for _frame in range(count):
		await physics_frame


func _wait_until_grounded(max_frames: int) -> void:
	for _frame in range(max_frames):
		await physics_frame
		if _player.is_on_floor() and absf(_player.velocity.y) < 0.001:
			return


func _release_all_actions() -> void:
	for action_name in [
		"move_left",
		"move_right",
		"move_forward",
		"move_backward",
		"jump",
		"sprint",
		"interact",
		"camera_toggle",
	]:
		Input.action_release(action_name)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)
