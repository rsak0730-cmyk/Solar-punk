class_name CameraManager
extends Node3D

signal camera_mode_changed(mode_name: String)
signal interaction_target_changed(target: Interactable, prompt: String)

enum CameraMode { THIRD_PERSON, FIRST_PERSON }

@export var target: Node3D
@export var camera: Camera3D
@export var first_person_height: float = 1.58
@export var third_person_height: float = 1.45
@export_range(1.0, 12.0, 0.1) var camera_distance: float = 4.2
@export_range(0.0, 40.0, 0.1) var camera_smoothing: float = 16.0
@export_range(0.01, 0.5, 0.01) var collision_margin: float = 0.15
@export_range(0.5, 20.0, 0.1) var interaction_range: float = 4.0
@export_flags_3d_physics var camera_collision_mask: int = 5
@export_flags_3d_physics var interaction_collision_mask: int = 5
@export var first_person_show_body: bool = false
@export_range(0.1, 5.0, 0.01) var third_person_sensitivity: float = 1.0
@export_range(0.1, 5.0, 0.01) var first_person_sensitivity: float = 1.0

var camera_mode: CameraMode = CameraMode.THIRD_PERSON
var _yaw: float = 0.0
var _pitch: float = 0.0
var _interaction_detector: InteractionDetector
var _player_visual: Node3D
var _camera_initialized: bool = false


func _ready() -> void:
	if target == null:
		target = get_parent() as Node3D
	if camera == null:
		camera = get_node_or_null("Camera3D") as Camera3D
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		add_child(camera)
	camera.current = true
	camera.near = 0.05
	camera.fov = 75.0
	if target != null:
		_player_visual = target.get_node_or_null("Visual") as Node3D
	_build_interaction_ray()
	_update_player_visibility()
	_update_camera(0.0, true)


func _process(delta: float) -> void:
	_update_camera(delta, false)


func toggle_mode() -> void:
	set_camera_mode(
		(
			CameraMode.FIRST_PERSON
			if camera_mode == CameraMode.THIRD_PERSON
			else CameraMode.THIRD_PERSON
		)
	)


func set_camera_mode(new_mode: CameraMode) -> void:
	if new_mode == camera_mode:
		return
	camera_mode = new_mode
	_update_player_visibility()
	camera_mode_changed.emit(get_mode_name())


func set_camera_mode_by_name(mode_name: String) -> bool:
	match mode_name.to_lower():
		"first_person", "first-person":
			set_camera_mode(CameraMode.FIRST_PERSON)
			return true
		"third_person", "third-person":
			set_camera_mode(CameraMode.THIRD_PERSON)
			return true
		_:
			return false


func get_mode_name() -> String:
	return "first_person" if camera_mode == CameraMode.FIRST_PERSON else "third_person"


func get_planar_forward() -> Vector3:
	return Vector3(-sin(_yaw), 0.0, -cos(_yaw)).normalized()


func get_planar_right() -> Vector3:
	return Vector3(cos(_yaw), 0.0, -sin(_yaw)).normalized()


func get_interaction_collider() -> Object:
	if not is_instance_valid(_interaction_detector):
		return null
	_interaction_detector.refresh_target()
	return _interaction_detector.get_collider() if _interaction_detector.is_colliding() else null


func get_interaction_target() -> Interactable:
	if not is_instance_valid(_interaction_detector):
		return null
	_interaction_detector.refresh_target()
	return _interaction_detector.current_target


func get_interaction_detector() -> InteractionDetector:
	return _interaction_detector


func try_interact(actor: Node = null) -> Dictionary:
	if not is_instance_valid(_interaction_detector):
		return {"ok": false, "error": "Interaction detection is unavailable."}
	return _interaction_detector.try_interact(actor)


func get_camera_state() -> Dictionary:
	return {
		"mode": get_mode_name(),
		"yaw": _yaw,
		"pitch": _pitch,
	}


func restore_camera_state(state: Dictionary) -> void:
	set_camera_mode_by_name(str(state.get("mode", "third_person")))
	_yaw = wrapf(float(state.get("yaw", _yaw)), -PI, PI)
	_pitch = clampf(float(state.get("pitch", _pitch)), -1.35, 1.35)
	_update_camera(0.0, true)


func add_look_delta(raw_delta: Vector2) -> void:
	var sensitivity: float = (
		first_person_sensitivity
		if camera_mode == CameraMode.FIRST_PERSON
		else third_person_sensitivity
	)
	_yaw = wrapf(_yaw - raw_delta.x * sensitivity * 0.0018, -PI, PI)
	_pitch = clampf(_pitch - raw_delta.y * sensitivity * 0.0018, -1.25, 1.25)


func _build_interaction_ray() -> void:
	_interaction_detector = InteractionDetector.new()
	_interaction_detector.name = "InteractionDetector"
	_interaction_detector.max_interaction_distance = interaction_range
	_interaction_detector.target_collision_mask = interaction_collision_mask
	_interaction_detector.actor = target
	_interaction_detector.target_changed.connect(_on_interaction_target_changed)
	camera.add_child(_interaction_detector)


func _on_interaction_target_changed(target_node: Interactable, prompt: String) -> void:
	interaction_target_changed.emit(target_node, prompt)


func _update_player_visibility() -> void:
	if not is_instance_valid(_player_visual):
		return
	_player_visual.visible = camera_mode != CameraMode.FIRST_PERSON or first_person_show_body


func _update_camera(delta: float, snap: bool) -> void:
	if not is_instance_valid(camera) or not is_instance_valid(target):
		return
	var target_position: Vector3
	var view_basis: Basis
	var camera_position: Vector3
	if camera_mode == CameraMode.FIRST_PERSON:
		target_position = target.global_position + Vector3.UP * first_person_height
		view_basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
		camera_position = target_position
	else:
		target_position = target.global_position + Vector3.UP * third_person_height
		view_basis = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch)
		camera_position = target_position + view_basis * Vector3(0.0, 0.0, camera_distance)
		camera_position = _resolve_camera_collision(target_position, camera_position)
	var desired_transform := Transform3D(view_basis, camera_position)
	if snap or not _camera_initialized:
		camera.global_transform = desired_transform
		_camera_initialized = true
		return
	var blend: float = 1.0 - exp(-camera_smoothing * maxf(delta, 0.0))
	camera.global_transform = camera.global_transform.interpolate_with(desired_transform, blend)


func _resolve_camera_collision(origin: Vector3, destination: Vector3) -> Vector3:
	if camera_collision_mask == 0 or get_world_3d() == null:
		return destination
	var query := PhysicsRayQueryParameters3D.create(origin, destination)
	query.collision_mask = camera_collision_mask
	var excluded_rids: Array[RID] = []
	if target is CollisionObject3D:
		excluded_rids.append((target as CollisionObject3D).get_rid())
	query.exclude = excluded_rids
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return destination
	var hit_position: Vector3 = hit["position"]
	var hit_normal: Vector3 = hit["normal"]
	return hit_position + hit_normal * collision_margin
