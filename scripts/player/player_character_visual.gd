class_name PlayerCharacterVisual
extends Node3D

# Original low-poly field character. Collision remains on PlayerController and is never animated.
enum LocomotionState { IDLE, WALK, RUN, JUMP, FALL, LAND, INTERACT }

var locomotion_state: LocomotionState = LocomotionState.IDLE
var _torso_pivot: Node3D
var _head_pivot: Node3D
var _left_arm_pivot: Node3D
var _right_arm_pivot: Node3D
var _left_elbow_pivot: Node3D
var _right_elbow_pivot: Node3D
var _left_leg_pivot: Node3D
var _right_leg_pivot: Node3D
var _left_knee_pivot: Node3D
var _right_knee_pivot: Node3D
var _left_boot: MeshInstance3D
var _right_boot: MeshInstance3D
var _walk_phase: float = 0.0
var _land_time: float = 0.0
var _interaction_time: float = 0.0


func _ready() -> void:
	_build_field_character()


func notify_landed() -> void:
	_land_time = 0.24


func notify_interaction() -> void:
	_interaction_time = 0.34


func update_locomotion(
	horizontal_speed: float, vertical_speed: float, grounded: bool, sprinting: bool, delta: float
) -> void:
	_land_time = maxf(0.0, _land_time - delta)
	_interaction_time = maxf(0.0, _interaction_time - delta)
	if _interaction_time > 0.0:
		locomotion_state = LocomotionState.INTERACT
	elif not grounded:
		locomotion_state = (LocomotionState.JUMP if vertical_speed > 0.25 else LocomotionState.FALL)
	elif _land_time > 0.0:
		locomotion_state = LocomotionState.LAND
	elif horizontal_speed > 0.32:
		locomotion_state = LocomotionState.RUN if sprinting else LocomotionState.WALK
	else:
		locomotion_state = LocomotionState.IDLE
	var stride_strength: float = clampf(horizontal_speed / 4.5, 0.0, 1.35)
	var stride_frequency: float = 7.0 if locomotion_state == LocomotionState.RUN else 5.3
	_walk_phase = fmod(_walk_phase + delta * stride_frequency, TAU)
	var swing: float = sin(_walk_phase) * stride_strength
	var bob: float = absf(cos(_walk_phase * 0.5)) * 0.045 * stride_strength
	var body_pitch: float = 0.0
	var arm_swing: float = 0.54 * swing
	var leg_swing: float = 0.72 * swing
	var left_arm_z: float = 0.0
	var right_arm_z: float = 0.0
	var elbow_bend: float = 0.05
	var knee_bend: float = 0.04
	var desired_body_y: float = 1.0 + bob
	var head_tilt: float = 0.0
	match locomotion_state:
		LocomotionState.IDLE:
			arm_swing = 0.025 * sin(_walk_phase * 0.7)
			body_pitch = 0.015 * sin(_walk_phase * 0.55)
			bob = 0.012 * sin(_walk_phase * 0.7)
			desired_body_y = 1.0 + bob
			elbow_bend = 0.08
			knee_bend = 0.0
		LocomotionState.WALK:
			elbow_bend = 0.16
			knee_bend = 0.10
		LocomotionState.RUN:
			arm_swing = 0.72 * swing
			leg_swing = 0.88 * swing
			elbow_bend = 0.38
			knee_bend = 0.18
			body_pitch = 0.10
		LocomotionState.JUMP:
			arm_swing = -0.75
			leg_swing = -0.16
			left_arm_z = -0.18
			right_arm_z = 0.18
			elbow_bend = 0.25
			knee_bend = 0.24
			desired_body_y = 1.0
		LocomotionState.FALL:
			arm_swing = -0.22
			leg_swing = 0.10
			left_arm_z = -0.44
			right_arm_z = 0.44
			elbow_bend = 0.42
			knee_bend = 0.16
			body_pitch = -0.08
		LocomotionState.LAND:
			var land_blend: float = clampf(_land_time / 0.24, 0.0, 1.0)
			arm_swing = 0.46 * land_blend
			leg_swing = 0.0
			elbow_bend = 0.3 * land_blend
			knee_bend = 0.48 * land_blend
			body_pitch = -0.12 * land_blend
			desired_body_y = 1.0 - 0.06 * land_blend
		LocomotionState.INTERACT:
			arm_swing = 0.0
			elbow_bend = 0.08
			knee_bend = 0.0
			head_tilt = -0.06
	if locomotion_state == LocomotionState.INTERACT:
		right_arm_z = 0.0
	var blend: float = 1.0 - exp(-13.0 * maxf(delta, 0.0))
	_torso_pivot.position.y = lerpf(_torso_pivot.position.y, desired_body_y, blend)
	_torso_pivot.rotation.x = lerpf(_torso_pivot.rotation.x, body_pitch, blend)
	_head_pivot.rotation.z = lerpf(_head_pivot.rotation.z, head_tilt, blend)
	_left_arm_pivot.rotation.x = lerpf(_left_arm_pivot.rotation.x, arm_swing, blend)
	_right_arm_pivot.rotation.x = lerpf(_right_arm_pivot.rotation.x, -arm_swing, blend)
	_left_arm_pivot.rotation.z = lerpf(_left_arm_pivot.rotation.z, left_arm_z, blend)
	_right_arm_pivot.rotation.z = lerpf(_right_arm_pivot.rotation.z, right_arm_z, blend)
	_left_elbow_pivot.rotation.x = lerpf(_left_elbow_pivot.rotation.x, elbow_bend, blend)
	_right_elbow_pivot.rotation.x = lerpf(
		_right_elbow_pivot.rotation.x,
		1.0 if locomotion_state == LocomotionState.INTERACT else elbow_bend,
		blend
	)
	_left_leg_pivot.rotation.x = lerpf(_left_leg_pivot.rotation.x, leg_swing, blend)
	_right_leg_pivot.rotation.x = lerpf(_right_leg_pivot.rotation.x, -leg_swing, blend)
	_left_knee_pivot.rotation.x = lerpf(_left_knee_pivot.rotation.x, knee_bend, blend)
	_right_knee_pivot.rotation.x = lerpf(_right_knee_pivot.rotation.x, knee_bend, blend)
	if is_instance_valid(_left_boot):
		_left_boot.rotation.x = lerpf(_left_boot.rotation.x, -leg_swing * 0.35, blend)
	if is_instance_valid(_right_boot):
		_right_boot.rotation.x = lerpf(_right_boot.rotation.x, leg_swing * 0.35, blend)
	if locomotion_state == LocomotionState.INTERACT:
		_right_arm_pivot.rotation.x = lerpf(_right_arm_pivot.rotation.x, -0.88, blend)
		_right_elbow_pivot.rotation.x = lerpf(_right_elbow_pivot.rotation.x, 0.18, blend)


func get_locomotion_state_name() -> String:
	return LocomotionState.keys()[locomotion_state].to_lower()


func _build_field_character() -> void:
	var rig := Node3D.new()
	rig.name = "FieldRig"
	add_child(rig)
	var tunic_material := _material(Color(0.20, 0.45, 0.43, 1.0), 0.9)
	var vest_material := _material(Color(0.79, 0.63, 0.37, 1.0), 0.91)
	var trim_material := _material(Color(0.91, 0.79, 0.55, 1.0), 0.94)
	var skin_material := _material(Color(0.72, 0.49, 0.34, 1.0), 0.94)
	var hair_material := _material(Color(0.20, 0.27, 0.24, 1.0), 0.9)
	var pant_material := _material(Color(0.22, 0.33, 0.37, 1.0), 0.95)
	var boot_material := _material(Color(0.25, 0.24, 0.19, 1.0), 0.98)
	var pack_material := _material(Color(0.71, 0.38, 0.20, 1.0), 0.93)
	var eye_material := _material(Color(0.09, 0.16, 0.16, 1.0), 0.68)
	var metal_material := _material(Color(0.74, 0.69, 0.48, 1.0), 0.52)

	_torso_pivot = _pivot(rig, "TorsoPivot", Vector3(0.0, 1.02, 0.0))
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.29
	body_mesh.height = 0.78
	body_mesh.radial_segments = 12
	body_mesh.rings = 5
	_add_mesh(_torso_pivot, "Tunic", body_mesh, tunic_material, Vector3.ZERO)
	var vest_mesh := CapsuleMesh.new()
	vest_mesh.radius = 0.235
	vest_mesh.height = 0.62
	vest_mesh.radial_segments = 10
	vest_mesh.rings = 4
	_add_mesh(
		_torso_pivot,
		"FieldVest",
		vest_mesh,
		vest_material,
		Vector3(0.0, -0.005, -0.205),
		Vector3(0.88, 0.91, 0.27)
	)
	var strap_mesh := BoxMesh.new()
	strap_mesh.size = Vector3(0.07, 0.50, 0.065)
	_add_mesh(
		_torso_pivot,
		"PackStrapLeft",
		strap_mesh,
		trim_material,
		Vector3(-0.135, 0.005, -0.252),
		Vector3.ONE,
		Vector3(0.0, 0.0, -0.13)
	)
	_add_mesh(
		_torso_pivot,
		"PackStrapRight",
		strap_mesh,
		trim_material,
		Vector3(0.135, 0.005, -0.252),
		Vector3.ONE,
		Vector3(0.0, 0.0, 0.13)
	)
	var belt_mesh := BoxMesh.new()
	belt_mesh.size = Vector3(0.52, 0.12, 0.34)
	_add_mesh(_torso_pivot, "UtilityBelt", belt_mesh, pack_material, Vector3(0.0, -0.29, 0.0))
	var clasp_mesh := BoxMesh.new()
	clasp_mesh.size = Vector3(0.09, 0.10, 0.04)
	_add_mesh(_torso_pivot, "BeltClasp", clasp_mesh, metal_material, Vector3(0.0, -0.29, -0.185))
	var pack_mesh := BoxMesh.new()
	pack_mesh.size = Vector3(0.39, 0.46, 0.23)
	_add_mesh(
		_torso_pivot,
		"FieldPack",
		pack_mesh,
		pack_material,
		Vector3(0.0, 0.015, 0.285),
		Vector3.ONE,
		Vector3(0.04, 0.0, 0.0)
	)
	var collar_mesh := CylinderMesh.new()
	collar_mesh.top_radius = 0.19
	collar_mesh.bottom_radius = 0.255
	collar_mesh.height = 0.11
	collar_mesh.radial_segments = 10
	_add_mesh(_torso_pivot, "WovenCollar", collar_mesh, trim_material, Vector3(0.0, 0.37, 0.0))
	for button_index in range(3):
		var button_mesh := SphereMesh.new()
		button_mesh.radius = 0.025
		button_mesh.height = 0.05
		button_mesh.radial_segments = 6
		button_mesh.rings = 3
		_add_mesh(
			_torso_pivot,
			"VestButton%d" % button_index,
			button_mesh,
			metal_material,
			Vector3(0.0, 0.13 - 0.11 * float(button_index), -0.278)
		)

	_head_pivot = _pivot(rig, "HeadPivot", Vector3(0.0, 1.55, 0.0))
	var neck_mesh := CylinderMesh.new()
	neck_mesh.top_radius = 0.10
	neck_mesh.bottom_radius = 0.12
	neck_mesh.height = 0.22
	neck_mesh.radial_segments = 8
	_add_mesh(_head_pivot, "Neck", neck_mesh, skin_material, Vector3(0.0, -0.14, 0.0))
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.225
	head_mesh.height = 0.45
	head_mesh.radial_segments = 12
	head_mesh.rings = 7
	_add_mesh(
		_head_pivot,
		"Face",
		head_mesh,
		skin_material,
		Vector3(0.0, 0.015, 0.0),
		Vector3(0.93, 1.0, 0.90)
	)
	var hair_mesh := SphereMesh.new()
	hair_mesh.radius = 0.23
	hair_mesh.height = 0.32
	hair_mesh.radial_segments = 10
	hair_mesh.rings = 5
	_add_mesh(
		_head_pivot,
		"ShortHair",
		hair_mesh,
		hair_material,
		Vector3(0.0, 0.135, 0.045),
		Vector3(1.0, 0.72, 0.96)
	)
	var cap_brim_mesh := CylinderMesh.new()
	cap_brim_mesh.top_radius = 0.23
	cap_brim_mesh.bottom_radius = 0.31
	cap_brim_mesh.height = 0.085
	cap_brim_mesh.radial_segments = 12
	_add_mesh(_head_pivot, "SunwovenBrim", cap_brim_mesh, vest_material, Vector3(0.0, 0.22, 0.0))
	var cap_crown_mesh := SphereMesh.new()
	cap_crown_mesh.radius = 0.19
	cap_crown_mesh.height = 0.21
	cap_crown_mesh.radial_segments = 10
	cap_crown_mesh.rings = 5
	_add_mesh(
		_head_pivot,
		"SunwovenCrown",
		cap_crown_mesh,
		vest_material,
		Vector3(0.0, 0.31, 0.02),
		Vector3(1.0, 0.58, 1.0)
	)
	var eye_mesh := SphereMesh.new()
	eye_mesh.radius = 0.028
	eye_mesh.height = 0.05
	eye_mesh.radial_segments = 7
	eye_mesh.rings = 4
	for eye_index in range(2):
		var x_position: float = -0.075 if eye_index == 0 else 0.075
		_add_mesh(
			_head_pivot,
			"Eye%d" % eye_index,
			eye_mesh,
			eye_material,
			Vector3(x_position, 0.025, -0.194)
		)
	var eyebrow_mesh := BoxMesh.new()
	eyebrow_mesh.size = Vector3(0.072, 0.018, 0.025)
	for brow_index in range(2):
		var brow_x: float = -0.075 if brow_index == 0 else 0.075
		_add_mesh(
			_head_pivot,
			"Brow%d" % brow_index,
			eyebrow_mesh,
			hair_material,
			Vector3(brow_x, 0.082, -0.188)
		)
	var nose_mesh := SphereMesh.new()
	nose_mesh.radius = 0.035
	nose_mesh.height = 0.07
	nose_mesh.radial_segments = 6
	nose_mesh.rings = 3
	_add_mesh(
		_head_pivot,
		"Nose",
		nose_mesh,
		skin_material,
		Vector3(0.0, -0.005, -0.205),
		Vector3(0.72, 0.82, 1.25)
	)

	_left_arm_pivot = _pivot(rig, "LeftArmPivot", Vector3(-0.34, 1.28, 0.0))
	_right_arm_pivot = _pivot(rig, "RightArmPivot", Vector3(0.34, 1.28, 0.0))
	var upper_arm_mesh := CapsuleMesh.new()
	upper_arm_mesh.radius = 0.105
	upper_arm_mesh.height = 0.57
	upper_arm_mesh.radial_segments = 8
	upper_arm_mesh.rings = 4
	var forearm_mesh := CapsuleMesh.new()
	forearm_mesh.radius = 0.085
	forearm_mesh.height = 0.46
	forearm_mesh.radial_segments = 8
	forearm_mesh.rings = 4
	var hand_mesh := SphereMesh.new()
	hand_mesh.radius = 0.09
	hand_mesh.height = 0.17
	hand_mesh.radial_segments = 8
	hand_mesh.rings = 4
	for is_left in [true, false]:
		var side_name: String = "Left" if is_left else "Right"
		var arm_pivot: Node3D = _left_arm_pivot if is_left else _right_arm_pivot
		_add_mesh(
			arm_pivot,
			side_name + "Sleeve",
			upper_arm_mesh,
			tunic_material,
			Vector3(0.0, -0.22, 0.0),
			Vector3(1.0, 1.0, 1.0),
			Vector3(0.0, 0.0, -0.08 if is_left else 0.08)
		)
		var elbow := _pivot(arm_pivot, side_name + "ElbowPivot", Vector3(0.0, -0.43, 0.0))
		if is_left:
			_left_elbow_pivot = elbow
		else:
			_right_elbow_pivot = elbow
		_add_mesh(
			elbow, side_name + "Forearm", forearm_mesh, vest_material, Vector3(0.0, -0.18, -0.005)
		)
		_add_mesh(
			elbow,
			side_name + "Hand",
			hand_mesh,
			skin_material,
			Vector3(0.0, -0.39, -0.015),
			Vector3(0.90, 0.85, 0.85)
		)
		var cuff_mesh := CylinderMesh.new()
		cuff_mesh.top_radius = 0.086
		cuff_mesh.bottom_radius = 0.09
		cuff_mesh.height = 0.09
		cuff_mesh.radial_segments = 8
		_add_mesh(
			elbow,
			side_name + "Cuff",
			cuff_mesh,
			trim_material,
			Vector3(0.0, -0.31, 0.0),
			Vector3.ONE,
			Vector3(PI * 0.5, 0.0, 0.0)
		)

	_left_leg_pivot = _pivot(rig, "LeftLegPivot", Vector3(-0.15, 0.75, 0.0))
	_right_leg_pivot = _pivot(rig, "RightLegPivot", Vector3(0.15, 0.75, 0.0))
	var leg_mesh := CapsuleMesh.new()
	leg_mesh.radius = 0.125
	leg_mesh.height = 0.50
	leg_mesh.radial_segments = 8
	leg_mesh.rings = 4
	var shin_mesh := CapsuleMesh.new()
	shin_mesh.radius = 0.105
	shin_mesh.height = 0.42
	shin_mesh.radial_segments = 8
	shin_mesh.rings = 4
	var boot_mesh := BoxMesh.new()
	boot_mesh.size = Vector3(0.28, 0.16, 0.40)
	for is_left in [true, false]:
		var side_name: String = "Left" if is_left else "Right"
		var leg_pivot: Node3D = _left_leg_pivot if is_left else _right_leg_pivot
		_add_mesh(
			leg_pivot, side_name + "Trousers", leg_mesh, pant_material, Vector3(0.0, -0.18, 0.0)
		)
		var knee := _pivot(leg_pivot, side_name + "KneePivot", Vector3(0.0, -0.36, 0.0))
		if is_left:
			_left_knee_pivot = knee
		else:
			_right_knee_pivot = knee
		_add_mesh(knee, side_name + "Shin", shin_mesh, pant_material, Vector3(0.0, -0.17, 0.0))
		var boot := _add_mesh(
			knee, side_name + "Boot", boot_mesh, boot_material, Vector3(0.0, -0.38, -0.055)
		)
		if is_left:
			_left_boot = boot
		else:
			_right_boot = boot
	var boot_seam_mesh := BoxMesh.new()
	boot_seam_mesh.size = Vector3(0.18, 0.035, 0.025)
	for is_left in [true, false]:
		var boot: MeshInstance3D = _left_boot if is_left else _right_boot
		var seam := MeshInstance3D.new()
		seam.name = "BootSeam"
		seam.mesh = boot_seam_mesh
		seam.material_override = trim_material
		seam.position = Vector3(0.0, 0.035, -0.212)
		boot.add_child(seam)


func _pivot(parent: Node3D, node_name: String, position: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = node_name
	pivot.position = position
	parent.add_child(pivot)
	return pivot


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material


func _add_mesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	material: Material,
	position: Vector3,
	scale: Vector3 = Vector3.ONE,
	rotation: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	instance.scale = scale
	instance.rotation = rotation
	parent.add_child(instance)
	return instance
