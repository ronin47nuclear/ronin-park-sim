class_name IslandGen
extends RefCounted
## Isla de la reserva generada por semilla: alturas en escalones de voxel, biomas por altura y
## humedad, distancia al agua, vegetación (comida de los herbívoros) y las mallas: el terreno en
## trozos de 32×32 (con oclusión horneada en los vértices), el agua y la vegetación con MultiMesh.

static var N := 160       # columnas por lado (1 columna = 1 m); la reserva lo cambia según el tamaño de isla
const HS := 0.5           # alto de cada escalón
const WL := 3             # nivel del agua: columnas más bajas quedan bajo el agua
const CHUNK := 32
const B := Ecology.B

var seed_value := 0
var level := PackedInt32Array()     # escalón de cada columna
var biome := PackedByteArray()
var water_dist := PackedFloat32Array()  # columnas hasta el agua más cercana
var food := PackedFloat32Array()    # vegetación comestible (0..1)
var biome_count := {}               # bioma -> columnas
var camp := Vector3.ZERO            # campamento: punto plano de pradera cerca de la costa
var plants := {}                    # tipo -> Array[Transform3D]
var canopy := {}                     # columna -> Vector2(alto mínimo, máximo) de copas (tapan fotos)
var trunks := {}                     # columnas con tronco de árbol (no se atraviesan)
var _rng := RandomNumberGenerator.new()
var flat := false                   # isla plana para construir (modo creativo)
var edits := {}                     # columna -> [escalón, bioma] cambiados con el editor
var _plant_mmi := {}                # tipo -> MultiMeshInstance3D (para mover plantas al editar)
var harvested: Array = []           # [tipo, índice] de plantas recolectadas (se guardan)
var _chunks := {}                   # Vector2i(cx, cz) -> MeshInstance3D


func generate(s: int, flat_island := false) -> void:
	flat = flat_island
	seed_value = s
	_rng.seed = s
	level.resize(N * N)
	biome.resize(N * N)
	food.resize(N * N)
	var ne := _noise(s, 0.011, 5)
	var nm := _noise(s + 101, 0.009, 3)
	var nd := _noise(s + 202, 0.03, 2)
	var c := Vector2(N, N) * 0.5
	for z in N:
		for x in N:
			var d := Vector2(x, z).distance_to(c) / (N * 0.5)
			d += nd.get_noise_2d(x, z) * 0.18
			var mask := 1.0 - smoothstep(0.5, 0.95, d)
			var e := (ne.get_noise_2d(x, z) * 0.5 + 0.5) * 0.85 + 0.3
			var lv := int(floor(e * mask * 15.0))
			if flat:
				lv = WL + 1 if d < 0.62 else (WL if d < 0.7 else 0)
			level[z * N + x] = clampi(lv, 0, 14)
	_water_distance()
	for z in N:
		for x in N:
			var i := z * N + x
			var lv := level[i]
			var m := nm.get_noise_2d(x, z) * 0.5 + 0.5 + (0.12 if water_dist[i] < 4.0 else 0.0)
			var b := B.PRADERA
			if lv < WL:
				b = B.AGUA
			elif lv <= WL and _near_sea(x, z):
				b = B.PLAYA
			elif flat:
				b = B.PRADERA
			elif lv >= 11:
				b = B.MONTANA
			elif m > 0.64 and lv <= WL + 3:
				b = B.PANTANO
			elif m < 0.36:
				b = B.ARENAL
			elif m > 0.5:
				b = B.BOSQUE
			biome[i] = b
			biome_count[b] = int(biome_count.get(b, 0)) + 1
	_find_camp()
	_vegetation()


static func _noise(s: int, f: float, oct: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.frequency = f
	n.fractal_octaves = oct
	return n


func _near_sea(x: int, z: int) -> bool:
	return Vector2(x, z).distance_to(Vector2(N, N) * 0.5) > N * 0.28


func _water_distance() -> void:
	water_dist.resize(N * N)
	var q: Array[int] = []
	for i in N * N:
		if level[i] < WL:
			water_dist[i] = 0.0
			q.append(i)
		else:
			water_dist[i] = 999.0
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var x := i % N
		var z := i / N
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + o.x
			var nz: int = z + o.y
			if nx < 0 or nz < 0 or nx >= N or nz >= N:
				continue
			var j := nz * N + nx
			if water_dist[j] > water_dist[i] + 1.0:
				water_dist[j] = water_dist[i] + 1.0
				q.append(j)


func _find_camp() -> void:
	var best := Vector2i(N / 2, N / 2)
	var bs := -INF
	for k in 2500:
		var x := _rng.randi_range(8, N - 9)
		var z := _rng.randi_range(8, N - 9)
		var i := z * N + x
		if biome[i] != B.PRADERA and biome[i] != B.PLAYA:
			continue
		var flat := 0
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				flat += 1 if level[(z + dz) * N + x + dx] == level[i] and biome[(z + dz) * N + x + dx] != B.AGUA else 0
		var s := flat * 2.0 - absf(water_dist[i] - 10.0)
		if s > bs:
			bs = s
			best = Vector2i(x, z)
	camp = Vector3(best.x + 0.5, 0, best.y + 0.5)
	camp.y = height_at(camp)


# ------------------------------------------------------------------ consultas
func idx(p: Vector3) -> int:
	var x := clampi(int(floor(p.x)), 0, N - 1)
	var z := clampi(int(floor(p.z)), 0, N - 1)
	return z * N + x


func level_at(p: Vector3) -> int:
	return level[idx(p)]


func height_at(p: Vector3) -> float:
	return level_at(p) * HS


func biome_at(p: Vector3) -> int:
	return biome[idx(p)]


func is_deep(p: Vector3) -> bool:
	return level_at(p) < WL - 1


func water_y() -> float:
	return WL * HS - 0.2


func in_map(p: Vector3) -> bool:
	return p.x >= 1.0 and p.z >= 1.0 and p.x <= N - 1.0 and p.z <= N - 1.0


## Punto al azar de un bioma (o cualquier tierra si no hay).
func random_point(b: int, rng: RandomNumberGenerator) -> Vector3:
	for k in 600:
		var p := Vector3(rng.randf_range(2, N - 2), 0, rng.randf_range(2, N - 2))
		if (b < 0 and biome_at(p) != B.AGUA) or biome_at(p) == b:
			p.y = height_at(p)
			return p
	return camp


## Orilla más cercana (columna seca pegada al agua) dentro de un radio.
func nearest_shore(p: Vector3, r := 40.0) -> Variant:
	var best: Variant = null
	var bd := INF
	var step := 2
	for dz in range(-int(r), int(r) + 1, step):
		for dx in range(-int(r), int(r) + 1, step):
			var q := p + Vector3(dx, 0, dz)
			if not in_map(q):
				continue
			var i := idx(q)
			if water_dist[i] >= 1.0 and water_dist[i] <= 2.0 and level[i] >= WL:
				var d := dx * dx + dz * dz
				if d < bd:
					bd = d
					best = Vector3(floor(q.x) + 0.5, height_at(q), floor(q.z) + 0.5)
	return best


# ------------------------------------------------------------------ vegetación
const DENSITY := {  # bioma -> [[tipo, probabilidad por columna], ...]
	B.BOSQUE: [["conifera", 0.05], ["frondoso", 0.025], ["helecho", 0.09]],
	B.PRADERA: [["frondoso", 0.006], ["arbusto", 0.03], ["helecho", 0.01]],
	B.PANTANO: [["cicada", 0.03], ["helecho", 0.08], ["junco", 0.06]],
	B.ARENAL: [["seco", 0.025], ["roca", 0.01]],
	B.MONTANA: [["roca", 0.05], ["conifera", 0.01]],
	B.PLAYA: [["cicada", 0.008], ["roca", 0.004]],
}
const FOOD := {"conifera": 0.25, "frondoso": 0.5, "helecho": 0.6, "arbusto": 0.4, "cicada": 0.5, "junco": 0.4, "seco": 0.15}


func _vegetation() -> void:
	for t in ["conifera", "frondoso", "helecho", "arbusto", "cicada", "junco", "seco", "roca"]:
		plants[t] = []
	for z in N:
		for x in N:
			var i := z * N + x
			if absf(x + 0.5 - camp.x) < 5 and absf(z + 0.5 - camp.z) < 5:
				continue
			for opt in DENSITY.get(int(biome[i]), []):
				if _rng.randf() < float(opt[1]):
					add_plant(opt[0], Vector3(x + _rng.randf_range(0.2, 0.8), level[i] * HS, z + _rng.randf_range(0.2, 0.8)))
					break


func add_plant(t: String, at: Vector3) -> void:
	var s := _rng.randf_range(0.8, 1.25)
	var tr := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), at)
	plants[t].append(tr)
	if t == "conifera" or t == "frondoso":
		trunks[idx(at)] = true
	_add_crown(t, at, s)
	var f: float = FOOD.get(t, 0.0)
	if f <= 0.0:
		return
	var cx := int(at.x)
	var cz := int(at.z)
	for dz in range(-3, 4):
		for dx in range(-3, 4):
			var x := cx + dx
			var z := cz + dz
			if x >= 0 and z >= 0 and x < N and z < N:
				food[z * N + x] = minf(1.0, food[z * N + x] + f * 0.12)


const CROWNS := {"frondoso": [1.8, 3.2, 5.8], "conifera": [1.3, 1.8, 8.6], "cicada": [1.1, 1.6, 2.1]}


func _add_crown(t: String, at: Vector3, s: float) -> void:
	var crown: Variant = CROWNS.get(t)
	if crown != null:
		var rr: float = crown[0] * s
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				if Vector2(dx, dz).length() <= rr:
					var q := at + Vector3(dx, 0, dz)
					if in_map(q):
						var k := idx(q)
						var span := Vector2(at.y + crown[1] * s, at.y + crown[2] * s)
						if canopy.has(k):
							span = Vector2(minf(span.x, canopy[k].x), maxf(span.y, canopy[k].y))
						canopy[k] = span


## Comida promedio alrededor de un punto.
## ¿Las copas de los árboles tapan la línea de a a b? (para las fotos)
func canopy_blocks(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b) / 0.7)
	for i in range(2, n - 1):
		var p := a.lerp(b, float(i) / n)
		var k := idx(p)
		if canopy.has(k) and p.y >= canopy[k].x and p.y <= canopy[k].y:
			return true
	return false


func food_near(p: Vector3, r := 10.0) -> float:
	var s := 0.0
	var n := 0
	for dz in range(-int(r), int(r) + 1, 2):
		for dx in range(-int(r), int(r) + 1, 2):
			var q := p + Vector3(dx, 0, dz)
			if in_map(q):
				s += food[idx(q)]
				n += 1
	return s / maxf(1.0, n)


func biome_share(p: Vector3, wanted: Array, r := 10.0) -> float:
	var hit := 0
	var n := 0
	for dz in range(-int(r), int(r) + 1, 2):
		for dx in range(-int(r), int(r) + 1, 2):
			var q := p + Vector3(dx, 0, dz)
			if in_map(q):
				n += 1
				if int(biome[idx(q)]) in wanted:
					hit += 1
	return float(hit) / maxf(1.0, n)


# ------------------------------------------------------------------ mallas
func build_nodes(parent: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	for cz in range(0, N, CHUNK):
		for cx in range(0, N, CHUNK):
			var mi := MeshInstance3D.new()
			mi.mesh = _chunk_mesh(cx, cz)
			mi.material_override = mat
			parent.add_child(mi)
			_chunks[Vector2i(cx, cz)] = mi
	# agua: un plano grande, apenas transparente
	var w := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(N + 400, N + 400)
	w.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.22, 0.38, 0.42, 0.82)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.25
	wm.metallic_specular = 0.6
	w.material_override = wm
	w.position = Vector3(N * 0.5, water_y(), N * 0.5)
	w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(w)
	for t in plants:
		if (plants[t] as Array).is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = plant_mesh(t)
		mm.instance_count = plants[t].size()
		for k in plants[t].size():
			mm.set_instance_transform(k, plants[t][k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.set_meta("plant", t)
		_plant_mmi[t] = mmi
		parent.add_child(mmi)


# ------------------------------------------------------------------ editor de isla
## Pincel del editor: "subir", "bajar", "aplanar" (al escalón del centro), "agua" o "bioma" (arg = bioma).
func brush(p: Vector3, r: float, mode: String, arg := 0) -> void:
	var cx := int(floor(p.x))
	var cz := int(floor(p.z))
	var ri := int(ceil(r))
	var target := level_at(p)
	for dz in range(-ri, ri + 1):
		for dx in range(-ri, ri + 1):
			var x := cx + dx
			var z := cz + dz
			if x < 2 or z < 2 or x > N - 3 or z > N - 3 or Vector2(dx, dz).length() > r:
				continue
			var i := z * N + x
			var lv := level[i]
			var b := int(biome[i])
			match mode:
				"subir":
					lv += 1
				"bajar":
					lv -= 1
				"aplanar":
					lv = target
				"agua":
					lv = WL - 2
			lv = clampi(lv, 0, 14)
			if lv < WL:
				b = B.AGUA
			elif mode == "bioma":
				b = arg
			elif b == B.AGUA:
				b = B.PLAYA if lv == WL else B.PRADERA
			level[i] = lv
			biome[i] = b
			edits[i] = [lv, b]
	rebuild_area(cx, cz, ri + 1)
	settle_plants(cx - ri - 1, cz - ri - 1, cx + ri + 1, cz + ri + 1)


## Las plantas del rectángulo siguen al terreno: suben o bajan a su escalón; las que quedan bajo el
## agua desaparecen (y su tronco deja de estorbar). Las copas de la zona se recalculan.
func settle_plants(x0: int, z0: int, x1: int, z1: int) -> void:
	var moved := false
	for t: String in plants:
		var arr: Array = plants[t]
		var mmi: MultiMeshInstance3D = _plant_mmi.get(t)
		for k in arr.size():
			var tr: Transform3D = arr[k]
			var o := tr.origin
			if o.x < x0 or o.x >= x1 + 1 or o.z < z0 or o.z >= z1 + 1:
				continue
			var i := idx(o)
			var gone := tr.basis.get_scale().x < 0.01
			if gone:
				continue
			var y := level[i] * HS
			if level[i] < WL:
				tr.basis = Basis().scaled(Vector3.ONE * 0.001)
				trunks.erase(i)
			elif absf(y - o.y) > 0.001:
				tr.origin.y = y
			else:
				continue
			arr[k] = tr
			moved = true
			if mmi and k < mmi.multimesh.instance_count:
				mmi.multimesh.set_instance_transform(k, tr)
	if not moved:
		return
	_recrown(x0, z0, x1, z1)


func _recrown(x0: int, z0: int, x1: int, z1: int) -> void:
	# copas: borrar las de la zona y volver a ponerlas con los árboles cercanos
	for z in range(maxi(0, z0 - 2), mini(N, z1 + 3)):
		for x in range(maxi(0, x0 - 2), mini(N, x1 + 3)):
			canopy.erase(z * N + x)
	for t: String in CROWNS:
		for tr: Transform3D in plants.get(t, []):
			var o := tr.origin
			var s := tr.basis.get_scale().x
			if s >= 0.01 and o.x >= x0 - 5 and o.x < x1 + 6 and o.z >= z0 - 5 and o.z < z1 + 6:
				_add_crown(t, o, s)


## Plantas vivas del mapa (no las de objetos puestos después) a menos de r de p: [[tipo, índice], ...]
func plants_in(p: Vector3, r: float, types: Array) -> Array:
	var out := []
	for t in types:
		var arr: Array = plants.get(t, [])
		var lim: int = (_plant_mmi[t] as MultiMeshInstance3D).multimesh.instance_count if _plant_mmi.has(t) else arr.size()
		for k in mini(lim, arr.size()):
			var tr: Transform3D = arr[k]
			if tr.basis.get_scale().x >= 0.01 and Vector2(tr.origin.x - p.x, tr.origin.z - p.z).length() <= r:
				out.append([t, k])
	return out


func nearest_plant(p: Vector3, r: float, types: Array) -> Array:
	var best := []
	var bd := INF
	for e in plants_in(p, r, types):
		var d := Vector2(plant_pos(e[0], e[1]).x - p.x, plant_pos(e[0], e[1]).z - p.z).length()
		if d < bd:
			bd = d
			best = e
	return best


func plant_pos(t: String, k: int) -> Vector3:
	return (plants[t][k] as Transform3D).origin


func plant_alive(t: String, k: int) -> bool:
	var arr: Array = plants.get(t, [])
	return k < arr.size() and (arr[k] as Transform3D).basis.get_scale().x >= 0.01


## Saca una planta (talada, picada o recogida): se esconde, deja de ser tronco y se recalculan las copas.
func remove_plant(t: String, k: int) -> void:
	if not plant_alive(t, k):
		return
	var arr: Array = plants[t]
	var tr: Transform3D = arr[k]
	var o := tr.origin
	tr.basis = Basis().scaled(Vector3.ONE * 0.001)
	arr[k] = tr
	harvested.append([t, k])
	if t == "conifera" or t == "frondoso":
		trunks.erase(idx(o))
	var mmi: MultiMeshInstance3D = _plant_mmi.get(t)
	if mmi and k < mmi.multimesh.instance_count:
		mmi.multimesh.set_instance_transform(k, tr)
	if CROWNS.has(t):
		_recrown(int(o.x) - 2, int(o.z) - 2, int(o.x) + 2, int(o.z) + 2)


func rebuild_area(x: int, z: int, r: int) -> void:
	for key: Vector2i in _chunks:
		if x + r + 1 >= key.x and x - r - 1 < key.x + CHUNK and z + r + 1 >= key.y and z - r - 1 < key.y + CHUNK:
			(_chunks[key] as MeshInstance3D).mesh = _chunk_mesh(key.x, key.y)


## Recalcula la distancia al agua (después de una pincelada).
func refresh_water() -> void:
	_water_distance()


## Aplica los cambios guardados del editor (antes de armar las mallas).
func apply_edits(e: Dictionary) -> void:
	for i in e:
		level[int(i)] = int(e[i][0])
		biome[int(i)] = int(e[i][1])
	edits = e.duplicate(true)
	settle_plants(0, 0, N - 1, N - 1)
	_water_distance()


## Cambios de terreno que llegan con la isla ya armada (sala compartida).
func merge_edits(e: Dictionary) -> void:
	var box := Rect2i()
	var any := false
	for i: int in e:
		var lv := int(e[i][0])
		var b := int(e[i][1])
		edits[i] = [lv, b]
		if i < 0 or i >= level.size() or (level[i] == lv and biome[i] == b):
			continue
		level[i] = lv
		biome[i] = b
		var at := Rect2i(i % N, i / N, 1, 1)
		box = box.merge(at) if any else at
		any = true
	if not any:
		return
	for key: Vector2i in _chunks:
		if box.grow(1).intersects(Rect2i(key, Vector2i(CHUNK, CHUNK))):
			(_chunks[key] as MeshInstance3D).mesh = _chunk_mesh(key.x, key.y)
	settle_plants(box.position.x, box.position.y, box.end.x, box.end.y)
	_water_distance()


func _tile_color(x: int, z: int) -> Color:
	var i := z * N + x
	var b := int(biome[i])
	var c: Color = Ecology.BIOME_COLORS[b]
	if b == B.AGUA:
		c = Color(0.62, 0.58, 0.44) if level[i] == WL - 1 else Color(0.42, 0.4, 0.33)  # fondo
	var h := float(((x * 73856093) ^ (z * 19349663) ^ seed_value) & 1023) / 1023.0
	c = c * (0.93 + h * 0.12)
	if b == B.PRADERA and food[i] < 0.05 and h > 0.7:
		c = c.lerp(Color(0.68, 0.62, 0.40), 0.4)  # pasto seco
	c.a = 1.0
	return c


func _lv(x: int, z: int) -> int:
	if x < 0 or z < 0 or x >= N or z >= N:
		return -2
	return level[z * N + x]


func _chunk_mesh(cx: int, cz: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	for z in range(cz, mini(cz + CHUNK, N)):
		for x in range(cx, mini(cx + CHUNK, N)):
			var lv := level[z * N + x]
			var y := lv * HS
			var top := _tile_color(x, z)
			# tapa con oclusión en las esquinas (vecinos más altos oscurecen)
			var corners := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
			var cc: Array[Color] = []
			for k in corners:
				var sx := -1 if k.x == 0 else 1
				var sz := -1 if k.y == 0 else 1
				var occ := 0
				if _lv(x + sx, z) > lv: occ += 1
				if _lv(x, z + sz) > lv: occ += 1
				if _lv(x + sx, z + sz) > lv: occ += 1
				cc.append(top.darkened(0.11 * occ))
			var p0 := Vector3(x, y, z)
			var p1 := Vector3(x + 1, y, z)
			var p2 := Vector3(x + 1, y, z + 1)
			var p3 := Vector3(x, y, z + 1)
			_quad(verts, cols, norms, [p0, p1, p2, p3], cc, Vector3.UP)
			# costados hacia los vecinos más bajos
			var side := top.darkened(0.28) if int(biome[z * N + x]) != B.MONTANA else top.darkened(0.12)
			if int(biome[z * N + x]) in [B.PRADERA, B.BOSQUE, B.PANTANO]:
				side = Color(0.42, 0.32, 0.22)
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nl := _lv(x + o.x, z + o.y)
				if nl >= lv:
					continue
				var y0 := maxf(nl, -2) * HS
				var a: Vector3
				var b: Vector3
				match o:
					Vector2i(1, 0):
						a = Vector3(x + 1, 0, z + 1)
						b = Vector3(x + 1, 0, z)
					Vector2i(-1, 0):
						a = Vector3(x, 0, z)
						b = Vector3(x, 0, z + 1)
					Vector2i(0, 1):
						a = Vector3(x, 0, z + 1)
						b = Vector3(x + 1, 0, z + 1)
					_:
						a = Vector3(x + 1, 0, z)
						b = Vector3(x, 0, z)
				var lo := side.darkened(0.25)
				_quad(verts, cols, norms, [Vector3(a.x, y, a.z), Vector3(b.x, y, b.z), Vector3(b.x, y0, b.z), Vector3(a.x, y0, a.z)],
					[side, side, lo, lo], Vector3(o.x, 0, o.y))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Cuatro esquinas en orden antihorario visto desde afuera (dos triángulos).
static func _quad(v: PackedVector3Array, c: PackedColorArray, n: PackedVector3Array, p: Array, col: Array, nor: Vector3) -> void:
	for k in [0, 1, 2, 0, 2, 3]:
		v.append(p[k])
		c.append((col[k] as Color).srgb_to_linear())
		n.append(nor)


## Mallas voxel de cada planta (V = tamaño del voxel).
static func plant_mesh(t: String) -> ArrayMesh:
	var vox := {}
	var F := VoxelMesher
	var trunk := Color(0.38, 0.27, 0.18)
	var V := 0.3
	match t:
		"conifera":
			F.fill(vox, Vector3i(0, 0, 0), Vector3i(0, 6, 0), trunk)
			var g := Color(0.27, 0.39, 0.24)
			for k in 5:
				var r := 4 - k
				F.fill(vox, Vector3i(-r, 5 + k * 4, -r), Vector3i(r, 7 + k * 4, r), g.lightened(0.04 * k))
			vox[Vector3i(0, 26, 0)] = g.lightened(0.2)
			V = 0.32
		"frondoso":
			F.fill(vox, Vector3i(0, 0, 0), Vector3i(1, 9, 1), trunk)
			var g2 := Color(0.42, 0.52, 0.28)
			F.fill(vox, Vector3i(-4, 9, -4), Vector3i(5, 13, 5), g2)
			F.fill(vox, Vector3i(-2, 14, -2), Vector3i(3, 15, 3), g2.lightened(0.08))
			V = 0.36
		"helecho":
			var g3 := Color(0.32, 0.46, 0.22)
			for k in 4:
				var d: Vector3i = [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)][k]
				for s in 3:
					vox[d * (s + 1) + Vector3i(0, 1 + (1 if s < 2 else 0), 0)] = g3.lightened(0.05 * s)
			vox[Vector3i(0, 0, 0)] = g3.darkened(0.2)
			vox[Vector3i(0, 1, 0)] = g3
			V = 0.28
		"arbusto":
			F.fill(vox, Vector3i(-1, 0, -1), Vector3i(1, 1, 1), Color(0.42, 0.46, 0.25))
			vox[Vector3i(0, 2, 0)] = Color(0.46, 0.5, 0.28)
			V = 0.35
		"cicada":
			F.fill(vox, Vector3i(0, 0, 0), Vector3i(0, 5, 0), Color(0.45, 0.36, 0.24))
			var g4 := Color(0.30, 0.42, 0.20)
			for d in [Vector3i(1, 0, 0), Vector3i(-1, 0, 0), Vector3i(0, 0, 1), Vector3i(0, 0, -1)]:
				for s in 4:
					vox[d * (s + 1) + Vector3i(0, 6 - (s / 2), 0)] = g4
			vox[Vector3i(0, 6, 0)] = g4.lightened(0.1)
			V = 0.3
		"junco":
			for p in [Vector3i(0, 0, 0), Vector3i(2, 0, 1), Vector3i(-1, 0, 2), Vector3i(1, 0, -2)]:
				F.fill(vox, p, p + Vector3i(0, 4, 0), Color(0.45, 0.5, 0.28))
				vox[p + Vector3i(0, 5, 0)] = Color(0.42, 0.3, 0.2)
			V = 0.18
		"seco":
			for p in [Vector3i(0, 0, 0), Vector3i(1, 1, 0), Vector3i(-1, 1, 1), Vector3i(0, 2, -1), Vector3i(1, 2, 1)]:
				vox[p] = Color(0.55, 0.47, 0.32)
			V = 0.25
		_:  # roca
			F.fill(vox, Vector3i(-2, 0, -1), Vector3i(2, 2, 2), Color(0.5, 0.48, 0.44))
			F.fill(vox, Vector3i(-1, 3, 0), Vector3i(1, 3, 1), Color(0.56, 0.54, 0.5))
			V = 0.4
	return F.voxels(vox, V, Vector3(-0.5 * V, 0, -0.5 * V))
