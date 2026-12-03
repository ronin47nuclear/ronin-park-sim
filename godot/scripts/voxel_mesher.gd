class_name VoxelMesher
extends RefCounted
## Mallas voxel simples para la maqueta: voxels con caras ocultas eliminadas y cajas sueltas,
## todo con color por vértice (colores sRGB; se pasan a lineal al escribir).

const DIRS := [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 1, 0), Vector3i(0, -1, 0),
	Vector3i(0, 0, 1), Vector3i(0, 0, -1)]


## vox: Vector3i -> Color. Cada voxel mide `size`; el voxel (0,0,0) empieza en `offset`.
static func voxels(vox: Dictionary, size: float, offset := Vector3.ZERO) -> ArrayMesh:
	var st := begin()
	for p in vox:
		var c: Color = vox[p]
		var mn: Vector3 = Vector3(p) * size + offset
		for d in DIRS:
			if not vox.has(p + d):
				face(st, mn, Vector3.ONE * size, d, c)
	return commit(st)


## Rellena cajas [desde, hasta (inclusive), color] en coordenadas de voxel.
static func fill(vox: Dictionary, a: Vector3i, b: Vector3i, c: Color) -> void:
	for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
		for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
			for z in range(mini(a.z, b.z), maxi(a.z, b.z) + 1):
				vox[Vector3i(x, y, z)] = c


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func box(st: SurfaceTool, mn: Vector3, sz: Vector3, c: Color) -> void:
	for d in DIRS:
		face(st, mn, sz, d, c)


## Una cara de la caja [mn, mn + sz] mirando hacia d (orden horario = cara frontal en Godot).
static func face(st: SurfaceTool, mn: Vector3, sz: Vector3, d: Vector3i, c: Color) -> void:
	var a := 0 if d.x != 0 else (1 if d.y != 0 else 2)
	var sg := d.x + d.y + d.z
	var n := Vector3(d)
	var center := mn + sz * 0.5 + n * sz * 0.5
	var u := Vector3.ZERO
	var v := Vector3.ZERO
	u[(a + 1) % 3] = sz[(a + 1) % 3] * 0.5
	v[(a + 2) % 3] = sz[(a + 2) % 3] * 0.5
	if sg < 0:
		var t := u
		u = v
		v = t
	var c0 := center - u - v
	var c1 := center + u - v
	var c2 := center + u + v
	var c3 := center - u + v
	var lin := c.srgb_to_linear()
	for p in [c0, c2, c1, c0, c3, c2]:
		st.set_normal(n)
		st.set_color(lin)
		st.add_vertex(p)


static func commit(st: SurfaceTool) -> ArrayMesh:
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
	return mesh
