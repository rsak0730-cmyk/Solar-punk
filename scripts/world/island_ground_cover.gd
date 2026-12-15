class_name IslandGroundCover
extends RefCounted


static func build(owner: IslandScene, rng: RandomNumberGenerator) -> void:
	var grass_transforms: Array[Transform3D] = _scatter(
		owner, rng, owner.definition.grass_instance_count, Vector2(0.72, 1.30), 0.82
	)
	var grass_material := StandardMaterial3D.new()
	grass_material.vertex_color_use_as_albedo = true
	grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_material.roughness = 1.0
	owner._add_multimesh_batch(
		"BatchedMeadowGrass", _make_grass_tuft(owner), grass_transforms, grass_material, 34.0, false
	)
	var flower_transforms: Array[Transform3D] = _scatter(
		owner, rng, owner.definition.flower_instance_count, Vector2(0.75, 1.25), 0.70
	)
	var flower_mesh := SphereMesh.new()
	flower_mesh.radius = 0.12
	flower_mesh.height = 0.20
	flower_mesh.radial_segments = 6
	flower_mesh.rings = 3
	var flower_material := StandardMaterial3D.new()
	flower_material.albedo_color = Color(0.95, 0.79, 0.48, 1.0)
	flower_material.roughness = 0.9
	owner._add_multimesh_batch(
		"BatchedMeadowFlowers", flower_mesh, flower_transforms, flower_material, 32.0, false
	)


static func _scatter(
	owner: IslandScene,
	rng: RandomNumberGenerator,
	requested_count: int,
	scale_range: Vector2,
	edge_limit: float
) -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	var extents: Vector2 = owner.definition.half_extents
	var attempts: int = maxi(requested_count * 10, 1)
	for _attempt in range(attempts):
		if transforms.size() >= requested_count:
			break
		var x: float = rng.randf_range(-extents.x * edge_limit, extents.x * edge_limit)
		var z: float = rng.randf_range(-extents.y * edge_limit, extents.y * edge_limit)
		var point := Vector2(x, z)
		if not owner._is_inside_surface(point, edge_limit):
			continue
		if owner._is_reserved_for_landmark(point):
			continue
		var scale: float = rng.randf_range(scale_range.x, scale_range.y)
		var yaw: float = rng.randf_range(0.0, TAU)
		var height: float = owner.get_surface_height(x, z)
		var transform_basis := Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale)
		transforms.append(Transform3D(transform_basis, Vector3(x, height + 0.015 * scale, z)))
	return transforms


static func _make_grass_tuft(owner: IslandScene) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for blade_index in range(5):
		var angle: float = PI * float(blade_index) / 5.0
		var side := Vector3(cos(angle), 0.0, sin(angle)) * 0.075
		var bend := Vector3(-sin(angle), 0.0, cos(angle)) * 0.045
		var height: float = 0.34 + 0.06 * float(blade_index % 3)
		var first: int = vertices.size()
		vertices.append(-side)
		vertices.append(side)
		vertices.append(bend + Vector3.UP * height)
		colors.append(Color(0.20, 0.44, 0.25, 1.0))
		colors.append(Color(0.25, 0.50, 0.28, 1.0))
		colors.append(Color(0.42, 0.65, 0.34, 1.0))
		indices.append_array(PackedInt32Array([first, first + 1, first + 2]))
	return owner._create_colored_mesh(vertices, indices, colors, StandardMaterial3D.new())
