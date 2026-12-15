extends SceneTree

const WORLD_MANAGER_SCENE: PackedScene = preload("res://scenes/world/world_manager.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player_rig.tscn")
const HOME_ISLAND_SCENE: PackedScene = preload("res://scenes/islands/home_island.tscn")
const SAVE_MANAGER_SCRIPT: Script = preload("res://scripts/saving/save_manager.gd")
const MOBILE_CONTROLS_SCRIPT: Script = preload("res://scripts/ui/mobile_controls.gd")

var _failures: int = 0
var _game: Node3D
var _world_manager: WorldManager
var _player: PlayerController
var _save_manager: Variant
var _mobile_controls: Variant
var _active_change_events: Array[StringName] = []


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_game = Node3D.new()
	_game.name = "WorldFoundationTestRoot"
	root.add_child(_game)
	_save_manager = SAVE_MANAGER_SCRIPT.new()
	_save_manager.storage_root = "user://solarworld_world_tests_%d" % Time.get_ticks_usec()
	_save_manager.set_active_slot(1)
	_save_manager.set_autosave_enabled(false)
	_save_manager.set_snapshot_provider(Callable(self, "_capture_test_snapshot"))
	root.add_child(_save_manager)
	_world_manager = WORLD_MANAGER_SCENE.instantiate() as WorldManager
	_game.add_child(_world_manager)
	_mobile_controls = MOBILE_CONTROLS_SCRIPT.new()
	_mobile_controls.force_visible_for_testing = true
	_game.add_child(_mobile_controls)
	_player = PLAYER_SCENE.instantiate() as PlayerController
	_game.add_child(_player)
	await process_frame
	await physics_frame
	_test_authored_island_and_collision()
	await _test_player_spawn_movement_and_cameras()
	_test_mobile_control_binding()
	_test_world_state_and_save_snapshot()
	await _test_fall_recovery_and_island_lifecycle()
	if _failures == 0:
		print("Playable World Foundation tests passed.")
	else:
		push_error("Playable World Foundation tests failed: %d" % _failures)
	_game.queue_free()
	quit(_failures)


func _test_authored_island_and_collision() -> void:
	var island: IslandScene = _world_manager.get_active_island()
	_check(island != null, "WorldManager loads its configured starting island")
	if island == null:
		return
	_check(
		island.definition.island_id == &"solarworld.island.solstice_reach",
		"starting island exposes a stable authored ID"
	)
	_check(
		island.definition.content_type == &"handcrafted",
		"main-island resource is explicitly authored, not a random-world claim"
	)
	var surface := island.get_node("TerrainVisuals/HandSculptedMeadow") as MeshInstance3D
	_check(
		surface != null and surface.mesh.get_surface_count() > 0, "terrain surface mesh is built"
	)
	var cliff := island.get_node("TerrainVisuals/StratifiedFloatingCliffs") as MeshInstance3D
	_check(
		cliff != null and cliff.mesh.get_surface_count() > 0, "floating rock strata mesh is built"
	)
	var collider := island.get_node("TerrainCollision/SurfaceAndCliffShape") as CollisionShape3D
	_check(
		collider != null and collider.shape is ConcavePolygonShape3D,
		"terrain and cliff geometry have static collision"
	)
	var cliff_probe := PhysicsRayQueryParameters3D.create(
		island.to_global(Vector3(26.0, -1.0, 0.0)), island.to_global(Vector3(17.0, -1.0, 0.0))
	)
	cliff_probe.collision_mask = 1
	var cliff_hit: Dictionary = island.get_world_3d().direct_space_state.intersect_ray(cliff_probe)
	var cliff_normal: Vector3 = cliff_hit.get("normal", Vector3.ZERO)
	_check(
		not cliff_hit.is_empty() and cliff_normal.dot(Vector3.RIGHT) > 0.7,
		"outer cliff collision faces away from the island"
	)
	var spawn_position: Vector3 = island.get_world_spawn_transform().origin
	var surface_probe := PhysicsRayQueryParameters3D.create(
		spawn_position + Vector3.UP * 2.0, spawn_position - Vector3.UP * 2.0
	)
	surface_probe.collision_mask = 1
	var surface_hit: Dictionary = island.get_world_3d().direct_space_state.intersect_ray(
		surface_probe
	)
	var surface_normal: Vector3 = surface_hit.get("normal", Vector3.ZERO)
	_check(
		not surface_hit.is_empty() and surface_normal.dot(Vector3.UP) > 0.85,
		"walkable terrain collision faces upward"
	)
	if collider != null and collider.shape is ConcavePolygonShape3D:
		_check(
			(collider.shape as ConcavePolygonShape3D).get_faces().size() > 3000,
			"collision shape contains the generated walkable terrain triangles"
		)
	_check(
		island.get_node_or_null("Scenery/BatchedMeadowGrass") is MultiMeshInstance3D,
		"repeated grass is batched in a MultiMesh"
	)
	_check(
		island.get_node_or_null("FallRecoveryBoundary") is Area3D,
		"island has a fall-recovery boundary volume"
	)


func _test_player_spawn_movement_and_cameras() -> void:
	_check(
		_world_manager.place_player_at_active_spawn(_player), "player is placed at the island spawn"
	)
	_check(
		_world_manager.is_position_within_active_island(_player.global_position),
		"spawn transform lies inside the active island boundary"
	)
	for _frame in range(15):
		await physics_frame
	_check(_player.is_on_floor(), "player collides with the generated island surface")
	var visual: Node3D = _player.get_node("Visual") as Node3D
	var camera: Camera3D = _player.camera_manager.camera
	_player.camera_manager.set_camera_mode(CameraManager.CameraMode.FIRST_PERSON)
	for _frame in range(40):
		await process_frame
	_check(not visual.visible, "first-person mode hides the original player body")
	_check(
		(
			camera.current
			and (
				camera.global_position.distance_to(
					(
						_player.global_position
						+ Vector3.UP * _player.camera_manager.first_person_height
					)
				)
				< 0.1
			)
		),
		"first-person camera occupies the configured eye-height target"
	)
	_player.camera_manager.set_camera_mode(CameraManager.CameraMode.THIRD_PERSON)
	for _frame in range(40):
		await process_frame
	_check(visual.visible, "third-person mode restores the same player body")
	_check(
		(
			camera.current
			and (
				camera.global_position.distance_to(
					(
						_player.global_position
						+ Vector3.UP * _player.camera_manager.third_person_height
					)
				)
				> 1.0
			)
		),
		"third-person camera follows at a distinct orbit distance"
	)
	var start_position: Vector3 = _player.global_position
	Input.action_press("move_forward")
	for _frame in range(24):
		await physics_frame
	Input.action_release("move_forward")
	_check(
		_player.global_position.distance_to(start_position) > 0.35,
		"shared movement input moves the player on the island"
	)


func _test_mobile_control_binding() -> void:
	var joystick: Node = _mobile_controls.get_node_or_null("MobileControlsRoot/MovementJoystick")
	_check(_mobile_controls.visible, "mobile controls can be exposed for touch acceptance tests")
	_check(joystick is SolarVirtualJoystick, "mobile movement joystick is built")
	_check(
		_mobile_controls.get_node_or_null("MobileControlsRoot/CameraLookZone") is Control,
		"mobile camera-look region is built"
	)
	_mobile_controls._on_action_button_down("jump", true)
	_check(Input.is_action_pressed("jump"), "touch jump uses the shared jump action")
	_mobile_controls._on_action_button_up("jump", true)
	_check(not Input.is_action_pressed("jump"), "touch release clears the shared jump action")
	var camera_before: Dictionary = _player.camera_manager.get_camera_state()
	var touch := InputEventScreenTouch.new()
	touch.index = 11
	touch.position = Vector2(10.0, 10.0)
	touch.pressed = true
	_mobile_controls._on_look_zone_input(touch)
	var drag := InputEventScreenDrag.new()
	drag.index = 11
	drag.position = Vector2(38.0, 28.0)
	_mobile_controls._on_look_zone_input(drag)
	var camera_after: Dictionary = _player.camera_manager.get_camera_state()
	_check(
		(
			absf(float(camera_after["yaw"]) - float(camera_before["yaw"])) > 0.01
			and absf(float(camera_after["pitch"]) - float(camera_before["pitch"])) > 0.01
		),
		"mobile drag look updates the shared camera state"
	)
	var release := InputEventScreenTouch.new()
	release.index = 11
	release.pressed = false
	_mobile_controls._on_look_zone_input(release)


func _capture_test_snapshot() -> Dictionary:
	var player_position: Vector3 = _player.global_position
	return {
		"world": _world_manager.serialize_state(),
		"player": {"position": [player_position.x, player_position.y, player_position.z]},
	}


func _test_world_state_and_save_snapshot() -> void:
	var state: Dictionary = _world_manager.serialize_state()
	_check(
		state.get("active_island_id", "") == "solarworld.island.solstice_reach",
		"world snapshot records the active island identity"
	)
	_check(_world_manager.restore_state(state), "world identity snapshot restores")
	var invalid_state: Dictionary = state.duplicate(true)
	invalid_state["active_island_id"] = "solarworld.island.missing"
	_check(not _world_manager.restore_state(invalid_state), "unknown active island is rejected")
	_check(
		_world_manager.get_active_island_id() == &"solarworld.island.solstice_reach",
		"invalid world snapshot leaves the active island unchanged"
	)
	var saved: Dictionary = _save_manager.save_current()
	_check(bool(saved.get("ok", false)), "local save writes player and world state")
	var loaded: Dictionary = _save_manager.load_slot(1)
	var saved_data: Dictionary = loaded.get("data", {})
	_check(bool(loaded.get("ok", false)), "local world save can be read back")
	var saved_world: Variant = saved_data.get("world", {})
	var restored_saved_world: bool = (
		_world_manager.restore_state(saved_world) if saved_world is Dictionary else false
	)
	_check(
		restored_saved_world,
		"JSON-decoded world state restores numeric schema, seed and generator values"
	)
	_check(
		(
			saved_data.get("world", {}).get("active_island_id", "")
			== "solarworld.island.solstice_reach"
		),
		"save envelope contains the stable active-island ID"
	)


func _test_fall_recovery_and_island_lifecycle() -> void:
	var home_id: StringName = _world_manager.get_active_island_id()
	var home_state: Dictionary = _world_manager.serialize_state()
	var home: IslandScene = _world_manager.get_active_island()
	_player.global_position = home.to_global(Vector3(0.0, -21.8, 0.0))
	_player.velocity = Vector3.DOWN * 3.0
	for _frame in range(4):
		await physics_frame
	_check(
		_world_manager.is_position_within_active_island(_player.global_position),
		"fall boundary returns the player to the island spawn"
	)
	var second_id: StringName = _world_manager.load_island(
		HOME_ISLAND_SCENE, false, &"solarworld.test.secondary"
	)
	_check(not str(second_id).is_empty(), "reusable island scene loads with a distinct stable ID")
	_check(
		_world_manager.get_loaded_island_ids().size() == 2, "world manager tracks loaded islands"
	)
	var second_island: IslandScene = _world_manager.get_island(second_id)
	var second_origin: Vector3 = second_island.global_position
	_check(_world_manager.unload_island(second_id), "inactive island unloads cleanly")
	_check(
		_world_manager.get_loaded_island_ids().size() == 1,
		"unloading removes the island from the live registry"
	)
	_check(_world_manager.reload_island(second_id, false), "unloaded island can be loaded again")
	second_island = _world_manager.get_island(second_id)
	_check(
		second_island != null and second_island.global_position == second_origin,
		"reloaded island preserves its world position and identity"
	)
	_check(_world_manager.set_active_island(second_id), "loaded island can become active")
	_active_change_events.clear()
	var active_change_callback := Callable(self, "_record_active_island_change")
	_world_manager.active_island_changed.connect(active_change_callback)
	_check(
		_world_manager.restore_state(home_state), "saved state restores a previously loaded island"
	)
	_world_manager.active_island_changed.disconnect(active_change_callback)
	_check(
		_world_manager.get_active_island_id() == home_id,
		"world restore selects its saved active island"
	)
	_check(_active_change_events == [home_id], "world restore notifies active-island observers")
	_check(
		_world_manager.set_active_island(second_id), "second island can be activated after restore"
	)
	_check(
		_world_manager.unload_island(home_id),
		"unloading the active island switches to another loaded island first"
	)
	_check(
		_world_manager.get_active_island_id() == second_id,
		"active-island identity remains valid after unloading the prior island"
	)
	_check(
		not _world_manager.unload_island(second_id),
		"WorldManager refuses to unload its final active island"
	)


func _record_active_island_change(island_id: StringName) -> void:
	_active_change_events.append(island_id)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)
