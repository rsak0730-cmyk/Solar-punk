class_name CloudLayer
extends Node3D

@export_range(3, 18, 1) var cluster_count: int = 9
@export_range(3, 9, 1) var puffs_per_cluster: int = 6
@export_range(0.0, 1.5, 0.05) var drift_speed: float = 0.24
@export_range(40.0, 180.0, 1.0) var drift_distance: float = 96.0
@export_range(24.0, 90.0, 1.0) var radius_minimum: float = 34.0
@export_range(30.0, 120.0, 1.0) var radius_maximum: float = 72.0

var _cloud_batch: MultiMeshInstance3D
var _drift_offset: float = 0.0


func _ready() -> void:
	_build_clouds()


func _process(delta: float) -> void:
	if not is_instance_valid(_cloud_batch):
		return
	_drift_offset = fposmod(_drift_offset + drift_speed * delta, drift_distance)
	_cloud_batch.position.x = _drift_offset - drift_distance * 0.5


func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 620241
	var cloud_mesh := SphereMesh.new()
	cloud_mesh.radius = 1.0
	cloud_mesh.height = 2.0
	cloud_mesh.radial_segments = 12
	cloud_mesh.rings = 7
	var cloud_material := StandardMaterial3D.new()
	cloud_material.albedo_color = Color(0.90, 0.96, 0.94, 1.0)
	cloud_material.vertex_color_use_as_albedo = true
	cloud_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_material.roughness = 1.0
	var transforms: Array[Transform3D] = []
	var cluster_colors: Array[Color] = []
	for cluster_index in range(cluster_count):
		var angle: float = TAU * float(cluster_index) / float(cluster_count)
		angle += rng.randf_range(-0.24, 0.24)
		var radius: float = rng.randf_range(radius_minimum, radius_maximum)
		var center := Vector3(cos(angle) * radius, rng.randf_range(-1.2, 2.8), sin(angle) * radius)
		var base_scale: float = rng.randf_range(0.82, 1.28)
		for puff_index in range(puffs_per_cluster):
			var puff_angle: float = rng.randf_range(0.0, TAU)
			var puff_radius: float = rng.randf_range(0.0, 3.4) * base_scale
			var puff_position := (
				center
				+ Vector3(
					cos(puff_angle) * puff_radius,
					rng.randf_range(-0.45, 0.55),
					sin(puff_angle) * puff_radius
				)
			)
			var scale := Vector3(
				rng.randf_range(2.1, 4.2) * base_scale,
				rng.randf_range(0.62, 1.20) * base_scale,
				rng.randf_range(1.8, 3.4) * base_scale
			)
			transforms.append(Transform3D(Basis().scaled(scale), puff_position))
			cluster_colors.append(
				(
					Color(0.89, 0.95, 0.94, 1.0)
					if puff_index % 3 == 0
					else Color(0.96, 0.98, 0.95, 1.0)
				)
			)
	var cloud_multimesh := MultiMesh.new()
	cloud_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	cloud_multimesh.use_colors = true
	cloud_multimesh.mesh = cloud_mesh
	cloud_multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		cloud_multimesh.set_instance_transform(index, transforms[index])
		cloud_multimesh.set_instance_color(index, cluster_colors[index])
	_cloud_batch = MultiMeshInstance3D.new()
	_cloud_batch.name = "CloudPuffBatches"
	_cloud_batch.multimesh = cloud_multimesh
	_cloud_batch.material_override = cloud_material
	_cloud_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_batch.visibility_range_end = 180.0
	add_child(_cloud_batch)
