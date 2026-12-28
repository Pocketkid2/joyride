class_name FieldLights
extends Node3D
## The lights of all airfields, drawn at once, and the white marks along the bare strips in
## the country.

const MARKS_TO := 900.0


func _init() -> void:
	name = "FieldLights"
	var isl := Island.get_it()
	var kinds := PackedInt32Array()
	var marks: Array[Vector3] = []
	var many := 0
	for m in range(0, isl.lights.size(), 3):
		if int(isl.lights[m]) != Island.L_MARK:
			many += 1
	if many == 0:
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mm.mesh = quad
	mm.instance_count = many
	var n := 0
	var slope := 0
	for m in range(0, isl.lights.size(), 3):
		var kind := int(isl.lights[m])
		var x := isl.lights[m + 1]
		var z := isl.lights[m + 2]
		var y := isl.land_y(x, z)
		if kind == Island.L_MARK:
			marks.append(Vector3(x, y, z))
			continue
		y += 41.5 if kind == Island.L_BEACON else 0.4
		mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, Vector3(x, y, z)))
		mm.set_instance_custom_data(n, Color(kind, slope % 4 if kind == Island.L_SLOPE else 0, 0, 0))
		slope += int(kind == Island.L_SLOPE)
		n += 1
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = Looks.material("field_light")
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-Island.HALF, -10, -Island.HALF), Vector3(Island.HALF * 2, 900, Island.HALF * 2))
	add_child(node)
	# Along each strip those that belong to it.
	var k := MeshKit.new()
	k.box(Transform3D(Basis.IDENTITY, Vector3(0, 0.16, 0)), Vector3(0.55, 0.18, 0.55), MeshKit.hex("f4f1e8"), Vector2(0.35, 0.35), false)
	var mesh := MeshKit.to_mesh(k.arrays(), Looks.material("prop"))
	for r in isl.runways:
		if r[5]:
			continue
		var here: Array[Vector3] = []
		var mid := Vector3(r[1], isl.land_y(r[1], r[2]), r[2])
		for p in marks:
			if absf(p.x - mid.x) < r[3] + 30.0 and absf(p.z - mid.z) < r[4] + 30.0:
				here.append(p)
		var row := MultiMesh.new()
		row.transform_format = MultiMesh.TRANSFORM_3D
		row.mesh = mesh
		row.instance_count = here.size()
		for m in here.size():
			row.set_instance_transform(m, Transform3D(Basis.IDENTITY, here[m] - mid))
		var line := MultiMeshInstance3D.new()
		line.multimesh = row
		line.position = mid
		line.visibility_range_end = MARKS_TO
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(line)
