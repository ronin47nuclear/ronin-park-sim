class_name VoxelDinoBuilder
extends RefCounted
## Arma un dinosaurio voxel a partir de un genoma (ver DinoDNA) y lo malla con fusión "greedy".
## Grilla local: x = adelante, y = izquierda, z = arriba. En Godot el dino mira a +Z (frente de
## modelo), con el origen en el centro de la base. Colores por vértice (lineales).

const FIXED := {"pupil": Color(0.05, 0.05, 0.05), "tooth": Color(0.96, 0.94, 0.86),
	"mouth": Color(0.55, 0.12, 0.12), "claw": Color(0.22, 0.19, 0.16), "horn": Color(0.93, 0.89, 0.76)}
## Tamaño relativo de cada cabeza (1 = cabeza de T-rex en un terópodo).
const HEAD_FACTOR := {"trex": 1.0, "raptor": 0.8, "triceratops": 1.0, "braquiosaurio": 0.8, "pteranodon": 1.0,
	"estegosaurio": 0.8, "anquilosaurio": 1.0, "dilofosaurio": 0.85, "parasaurolofo": 0.9, "gallimimus": 0.7}
## Profundidad (voxels) a la que una cara tapada por otra parte deja de dibujarse en el rig.
const BURY := 5
const HEAD_TOP :={"trex": 9.0, "raptor": 8.0, "triceratops": 6.0, "braquiosaurio": 5.0, "pteranodon": 5.0,
	"estegosaurio": 4.0, "anquilosaurio": 5.0, "dilofosaurio": 8.0, "parasaurolofo": 7.0, "gallimimus": 5.0}

var vox := {}          # Vector3i -> clave de color
var colors := {}       # clave -> Color lineal
var pattern := "rayas"
var period := 4.0
var ha := Vector3.ZERO # ancla de la cabeza
var hs := 1.0          # escala de la cabeza
var htop := 9.0
# Rig: cada voxel pertenece a una parte rígida que gira sobre su articulación.
var part := {}         # Vector3i -> nombre de la parte
var cur := "body"      # parte que se está dibujando
var joints := {}       # nombre -> {pivot (grilla), parent}
var order: Array[String] = []
var _lo := Vector3.ZERO
var _hi := Vector3.ZERO
var _mat: StandardMaterial3D


## Devuelve {mesh, tris, voxel (m), size (Vector3 m), voxels}.
static func build(genome: Dictionary) -> Dictionary:
	return VoxelDinoBuilder.new()._build(genome)


## Igual que build() pero separado en partes articuladas. Devuelve
## {parts: [{name, parent, pivot (Godot, absoluto), mesh}], tris, voxel, size}, con los padres antes
## que los hijos. La malla de cada parte tiene el origen en su articulación.
static func build_rig(genome: Dictionary) -> Dictionary:
	var b := VoxelDinoBuilder.new()
	b._build(genome, false)
	return b._rig(float(genome.get("tamano", 10.0)))


static func save_glb(mesh: ArrayMesh, node_name: String, path: String) -> Error:
	var root := Node3D.new()
	root.name = node_name
	var mi := MeshInstance3D.new()
	mi.name = node_name + "_malla"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, path)
	root.free()
	return err


func _build(g: Dictionary, make_mesh := true) -> Dictionary:
	pattern = g.get("patron", "rayas")
	var plan := _plan(g["plan"])
	period = plan["period"]
	_setup_colors(DinoDNA.palette(g))
	var bp: Array = plan["body"]
	_joint("body", bp[0][0].lerp(bp[bp.size() - 1][0], 0.35), "")
	cur = "body"
	chain(plan["body"], "body", plan["ry"], plan.get("rz", 1.0))
	var neck_last := _chain_parts(plan["neck"], "neck", "body", "body", plan["ry"])
	_tail(g["cola"], plan["tail"], plan["tail_r"])
	_legs(plan["legs"])
	if plan["arms"] != null and g["brazos"] != "ninguno":
		_arms(g["brazos"], plan["arms"])
	hs = plan["head_w"] * HEAD_FACTOR[g["cabeza"]] / 10.0
	ha = plan["head"]
	htop = HEAD_TOP[g["cabeza"]]
	_joint("head", ha, neck_last)
	cur = "head"
	_head(g["cabeza"])
	_ornament(g["adorno"])
	cur = "body"
	_back(g["lomo"], plan)
	if g["alas"] == "membrana":
		_wings(plan["shoulder"], plan["span"])
	cur = "body"
	if not make_mesh:
		return {}
	return _mesh(float(g.get("tamano", 10.0)))


func _joint(id: String, pivot: Vector3, parent: String) -> void:
	if not joints.has(id):
		order.append(id)
	joints[id] = {"pivot": pivot, "parent": parent}


## Cadena de cápsulas con una parte por tramo (cuello, cola). Devuelve el nombre del último tramo.
func _chain_parts(pts: Array, prefix: String, parent: String, mode: String, ry := 1.0) -> String:
	var last := parent
	for i in range(pts.size() - 1):
		var id := "%s%d" % [prefix, i]
		_joint(id, pts[i][0], last)
		cur = id
		caps(pts[i][0], pts[i + 1][0], pts[i][1], pts[i + 1][1], mode, ry)
		last = id
	return last


## Pata de dos tramos: muslo (gira en la cadera) y pierna + pie (gira en la rodilla). Si viene un
## solo tramo, se parte por la mitad para que tenga rodilla. Deja `cur` en la pierna para el pie.
func _leg(id: String, segs: Array) -> void:
	if segs.size() == 1:
		var s0: Array = segs[0]
		var m: Vector3 = (s0[0] + s0[1]) * 0.5
		var rm: float = (s0[2] + s0[3]) * 0.5
		segs = [[s0[0], m, s0[2], rm], [m, s0[1], rm, s0[3]]]
	_joint(id + "a", segs[0][0], "")
	cur = id + "a"
	caps(segs[0][0], segs[0][1], segs[0][2], segs[0][3], "plain")
	_joint(id + "b", segs[1][0], id + "a")
	cur = id + "b"
	for i in range(1, segs.size()):
		caps(segs[i][0], segs[i][1], segs[i][2], segs[i][3], "plain")


# ------------------------------------------------------------------ cuerpos
func _plan(id: String) -> Dictionary:
	match id:
		"corredor":
			return {"period": 4.0, "ry": 0.85,
				"body": [[Vector3(-4, 0, 28), 8.0], [Vector3(14, 0, 32), 7.0]],
				"neck": [[Vector3(14, 0, 32), 5.0], [Vector3(22, 0, 40), 4.0]],
				"head": Vector3(21, 0, 38), "head_w": 10.0, "tail": Vector3(-4, 0, 29), "tail_r": 7.0,
				"arms": Vector3(16, 4, 27), "legs": "corredor", "shoulder": Vector3(10, 0, 37), "span": 34.0}
		"cuadrupedo":
			return {"period": 4.0, "ry": 0.9,
				"body": [[Vector3(-10, 0, 18), 10.0], [Vector3(10, 0, 19), 11.0]],
				"neck": [[Vector3(12, 0, 18), 7.5], [Vector3(16, 0, 17), 6.5]],
				"head": Vector3(15, 0, 14), "head_w": 12.0, "tail": Vector3(-14, 0, 18), "tail_r": 7.0,
				"arms": null, "legs": "cuadrupedo", "shoulder": Vector3(6, 0, 28), "span": 50.0}
		"sauropodo":
			return {"period": 5.0, "ry": 0.85,
				"body": [[Vector3(-6, 0, 22), 9.0], [Vector3(8, 0, 25), 10.0]],
				"neck": [[Vector3(10, 0, 28), 6.0], [Vector3(16, 0, 42), 4.2], [Vector3(20, 0, 58), 3.0]],
				"head": Vector3(19, 0, 56), "head_w": 10.0, "tail": Vector3(-12, 0, 22), "tail_r": 6.5,
				"arms": null, "legs": "sauropodo", "shoulder": Vector3(5, 0, 33), "span": 50.0}
		"volador":
			return {"period": 3.0, "ry": 0.9,
				"body": [[Vector3(-10, 0, 20), 5.0], [Vector3(8, 0, 21), 5.0]],
				"neck": [[Vector3(8, 0, 22), 3.6], [Vector3(14, 0, 25), 3.2]],
				"head": Vector3(13, 0, 24), "head_w": 12.0, "tail": Vector3(-10, 0, 20), "tail_r": 3.0,
				"arms": null, "legs": "volador", "shoulder": Vector3(4, 0, 21), "span": 60.0}
		"acorazado":
			return {"period": 4.0, "ry": 1.15, "rz": 0.65,
				"body": [[Vector3(-10, 0, 13), 11.0], [Vector3(10, 0, 14), 11.0]],
				"neck": [[Vector3(11, 0, 13), 6.0], [Vector3(15, 0, 12), 5.5]],
				"head": Vector3(15, 0, 10), "head_w": 11.0, "tail": Vector3(-14, 0, 13), "tail_r": 6.0,
				"arms": null, "legs": "acorazado", "shoulder": Vector3(6, 0, 20), "span": 50.0}
		"hadrosaurio":
			return {"period": 4.0, "ry": 0.85,
				"body": [[Vector3(-4, 0, 24), 8.5], [Vector3(8, 0, 23), 8.5], [Vector3(13, 0, 22), 6.5]],
				"neck": [[Vector3(13, 0, 22), 5.5], [Vector3(19, 0, 30), 4.2]],
				"head": Vector3(18, 0, 29), "head_w": 11.0, "tail": Vector3(-4, 0, 25), "tail_r": 7.0,
				"arms": Vector3(13, 4, 18), "legs": "teropodo", "shoulder": Vector3(6, 0, 31), "span": 40.0}
		"avestruz":
			return {"period": 3.0, "ry": 0.85,
				"body": [[Vector3(-3, 0, 30), 6.0], [Vector3(8, 0, 31), 5.5]],
				"neck": [[Vector3(8, 0, 32), 3.2], [Vector3(14, 0, 42), 2.4], [Vector3(17, 0, 48), 2.2]],
				"head": Vector3(16, 0, 47), "head_w": 9.0, "tail": Vector3(-3, 0, 30), "tail_r": 5.5,
				"arms": Vector3(10, 3, 27), "legs": "avestruz", "shoulder": Vector3(5, 0, 35), "span": 34.0}
	return {"period": 4.0, "ry": 0.85,
		"body": [[Vector3(-4, 0, 26), 8.0], [Vector3(6, 0, 27), 9.5], [Vector3(12, 0, 29), 8.0]],
		"neck": [[Vector3(12, 0, 29), 7.0], [Vector3(17, 0, 32), 6.0]],
		"head": Vector3(16, 0, 30), "head_w": 10.0, "tail": Vector3(-4, 0, 27), "tail_r": 7.5,
		"arms": Vector3(14, 5, 24), "legs": "teropodo", "shoulder": Vector3(8, 0, 35), "span": 40.0}


func _legs(kind: String) -> void:
	for k in [1, -1]:
		var sd := "L" if k == 1 else "R"   # +y = izquierda
		match kind:
			"teropodo":
				_leg("leg%sB" % sd, [[Vector3(2, 6 * k, 25), Vector3(5, 7 * k, 14), 6.0, 4.2],
					[Vector3(5, 7 * k, 14), Vector3(1, 7 * k, 4), 3.6, 2.4]])
				box(-2, 6, 7 * k - 3, 7 * k + 3, 0, 2, "dark")
				for y in [-2, 0, 2]:
					put(Vector3i(7, 7 * k + y, 0), "claw", true)
					put(Vector3i(7, 7 * k + y, 1), "claw", true)
			"corredor":
				_leg("leg%sB" % sd, [[Vector3(2, 6 * k, 26), Vector3(6, 6 * k, 14), 5.0, 3.6],
					[Vector3(6, 6 * k, 14), Vector3(-2, 6 * k, 4), 2.8, 2.0],
					[Vector3(-2, 6 * k, 4), Vector3(0, 6 * k, 1), 2.0, 2.0]])
				box(0, 8, 6 * k - 1, 6 * k + 1, 0, 1, "dark")
				for y in [-1, 0, 1]:
					put(Vector3i(9, 6 * k + y, 0), "claw", true)
				put(Vector3i(2, 6 * k, 3), "claw", true)
				put(Vector3i(3, 6 * k, 4), "claw", true)
			"cuadrupedo":
				_leg("leg%sF" % sd, [[Vector3(11, 8 * k, 14), Vector3(12, 8 * k, 1), 4.2, 3.6]])
				box(9, 15, 8 * k - 3, 8 * k + 3, 0, 1, "beak")
				_leg("leg%sB" % sd, [[Vector3(-8, 8 * k, 14), Vector3(-8, 8 * k, 1), 5.0, 4.0]])
				box(-11, -5, 8 * k - 3, 8 * k + 3, 0, 1, "beak")
			"sauropodo":
				for x0 in [9, -6]:
					if x0 > 0:
						_leg("leg%sF" % sd, [[Vector3(8, 6 * k, 20), Vector3(9, 6 * k, 1), 4.2, 3.4]])
					else:
						_leg("leg%sB" % sd, [[Vector3(-6, 6 * k, 18), Vector3(-6, 6 * k, 1), 4.6, 3.8]])
					box(x0 - 3, x0 + 3, 6 * k - 3, 6 * k + 3, 0, 1, "plain")
					for y in [-2, 0, 2]:
						put(Vector3i(x0 + 4, 6 * k + y, 0), "claw", true)
			"acorazado":
				_leg("leg%sF" % sd, [[Vector3(10, 9 * k, 9), Vector3(11, 9 * k, 1), 3.6, 3.0]])
				box(8, 13, 9 * k - 2, 9 * k + 2, 0, 1, "beak")
				_leg("leg%sB" % sd, [[Vector3(-8, 9 * k, 9), Vector3(-8, 9 * k, 1), 4.2, 3.6]])
				box(-11, -5, 9 * k - 3, 9 * k + 3, 0, 1, "beak")
			"avestruz":
				_leg("leg%sB" % sd, [[Vector3(1, 4 * k, 28), Vector3(4, 4 * k, 18), 4.0, 2.8],
					[Vector3(4, 4 * k, 18), Vector3(-1, 4 * k, 6), 2.2, 1.6],
					[Vector3(-1, 4 * k, 6), Vector3(1, 4 * k, 1), 1.6, 1.6]])
				box(1, 7, 4 * k - 1, 4 * k + 1, 0, 1, "dark")
				for y in [-1, 0, 1]:
					put(Vector3i(8, 4 * k + y, 0), "claw", true)
			"volador":
				_leg("leg%sB" % sd, [[Vector3(-8, 3 * k, 18), Vector3(-17, 4 * k, 16), 1.6, 1.3]])
				put(Vector3i(-18, 4 * k, 16), "claw", true)
	cur = "body"


func _arms(kind: String, anchor: Vector3) -> void:
	for k in [1, -1]:
		var a := Vector3(anchor.x, anchor.y * k, anchor.z)
		cur = "arm%s" % ("L" if k == 1 else "R")
		_joint(cur, a, "body")
		if kind == "chiquitos":
			caps(a, a + Vector3(4, k, -4), 1.6, 1.3, "plain")
			put(Vector3i(a + Vector3(5, k, -5)), "claw", true)
			put(Vector3i(a + Vector3(5, k, -6)), "claw", true)
		else:
			caps(a, a + Vector3(6, k, -6), 2.2, 1.8, "plain")
			put(Vector3i(a + Vector3(7, k, -7)), "claw", true)
			put(Vector3i(a + Vector3(8, k, -8)), "claw", true)
	cur = "body"


func _tail(kind: String, a: Vector3, r0: float) -> void:
	if kind == "ninguna":
		_chain_parts([[a, r0 * 0.7], [a + Vector3(-4, 0, 0), r0 * 0.3]], "tail", "body", "body", 0.9)
		cur = "body"
		return
	var f := r0 / 7.0
	var spec: Array = {
		"pesada": [[0, 0, 1.0], [-14, -1, 0.67], [-26, -3, 0.4], [-36, -5, 0.16]],
		"rigida": [[0, 0, 0.95], [-12, 1, 0.55], [-26, 2, 0.2], [-32, 2, 0.1]],
		"corta": [[0, 0, 1.0], [-14, -5, 0.36], [-20, -7, 0.14]],
		"latigo": [[0, 0, 1.0], [-14, -5, 0.5], [-30, -11, 0.15]],
		"maza": [[0, 0, 1.0], [-16, -3, 0.35], [-24, -4, 0.3]],
		"pinchos": [[0, 0, 1.0], [-14, -2, 0.45], [-26, -3, 0.18]],
	}[kind]
	var pts := []
	for e in spec:
		pts.append([a + Vector3(e[0] * f, 0, e[1] * f), maxf(r0 * e[2], 0.6)])
	_chain_parts(pts, "tail", "body", "body", 0.9)  # deja `cur` en la punta para pinchos y maza
	if kind == "pinchos":
		for tx in [-19.0, -24.0]:
			var p := a + Vector3(tx * f, 0, -2.6 * f)
			for k in [1, -1]:
				caps(p, p + Vector3(-2, 3.5 * k, 4) * f, maxf(0.9 * f, 0.6), 0.4, "horn", 1.0, 1.0, true)
	if kind == "maza":
		var c := a + Vector3(-27 * f, 0, -4 * f)
		caps(c, c, r0 * 0.55, r0 * 0.55, "stripe", 1.4, 1.0, true)
	cur = "body"


# ------------------------------------------------------------------ cabezas y adornos
func _head(kind: String) -> void:
	var big := hs >= 0.9
	match kind:
		"trex":
			hbox(0, 12, -5, 5, 2, 9, "plain")
			hbox(9, 15, -4, 4, 2, 7, "plain")
			hbox(1, 13, -4, 4, -2, 0, "belly")
			hbox(3, 14, -3, 3, 1, 1, "mouth", true)
			for x in range(4, 15, 2):
				for y in [-3, 3]:
					hput(x, y, 1, "tooth")
			for y in [5.5, -5.5]:
				heye(6, y, 6, big)
			for y in [2, -2]:
				hput(14, y, 7, "stripe")
		"raptor":
			hbox(0, 9, -5, 5, 1, 8, "plain")
			hbox(8, 18, -3, 3, 1, 6, "plain")
			hbox(1, 17, -3, 3, -1, 0, "belly")
			for x in range(6, 17, 3):
				for y in [-2.5, 2.5]:
					hput(x, y, 1, "tooth")
			for y in [5.5, -5.5]:
				heye(5, y, 6, big)
			for y in [1.5, -1.5]:
				hput(17, y, 5, "stripe")
		"triceratops":
			hbox(0, 11, -5, 5, -3, 6, "plain")
			hbox(10, 14, -4, 4, -3, 3, "plain")
			hbox(14, 16, -2, 2, -3, 1, "beak", true)
			hbox(11, 15, -3, 3, -4, -3, "beak")
			hcaps(Vector3(12, 0, 3), Vector3(14, 0, 7), 1.1, 0.4, "horn")
			for y in [5.5, -5.5]:
				heye(7, y, 3, big)
		"braquiosaurio":
			hbox(0, 10, -4, 4, 0, 5, "plain")
			hbox(1, 9, -3, 3, -1, -1, "belly")
			for y in [4.5, -4.5]:
				heye(5, y, 3, big)
			for y in [1.5, -1.5]:
				hput(9, y, 5, "stripe")
		"estegosaurio":
			hbox(4, 13, -3, 3, -1, 4, "plain")
			hbox(12, 16, -2, 2, -1, 2, "plain")
			hbox(16, 17, -1, 1, -1, 1, "beak", true)
			hbox(5, 15, -2, 2, -2, -2, "belly")
			for y in [3.5, -3.5]:
				heye(9, y, 2, big)
		"anquilosaurio":
			hbox(0, 10, -6, 6, -2, 5, "plain")
			hbox(9, 13, -5, 5, -2, 3, "plain")
			hbox(13, 14, -3, 3, -2, 1, "beak", true)
			for k in [1, -1]:
				hcaps(Vector3(2, 6 * k, 4), Vector3(-1, 8 * k, 6), 1.0, 0.4, "horn")
				hcaps(Vector3(2, 6 * k, -1), Vector3(-1, 8 * k, -2), 1.0, 0.4, "horn")
				heye(8, 6.5 * k, 3, big)
		"dilofosaurio":
			hbox(0, 10, -4, 4, 1, 8, "plain")
			hbox(9, 17, -3, 3, 1, 6, "plain")
			hbox(1, 16, -3, 3, -1, 0, "belly")
			for x in range(6, 16, 3):
				for y in [-2.5, 2.5]:
					hput(x, y, 1, "tooth")
			for y in [4.5, -4.5]:
				heye(6, y, 6, big)
		"parasaurolofo":
			hbox(0, 9, -4, 4, 0, 7, "plain")
			hbox(8, 16, -3, 3, 0, 4, "plain")
			hbox(14, 17, -3.5, 3.5, 0, 2, "beak", true)
			hbox(1, 15, -3, 3, -1, -1, "belly")
			for y in [4.5, -4.5]:
				heye(5, y, 5, big)
		"gallimimus":
			hbox(0, 7, -3, 3, 0, 5, "plain")
			hcaps(Vector3(6, 0, 2), Vector3(13, 0, 0), 1.8, 0.5, "beak")
			for y in [3.5, -3.5]:
				heye(3, y, 3, true)
		"pteranodon":
			hcaps(Vector3(0, 0, 2), Vector3(3, 0, 2), 3.0, 3.0, "plain", false)
			hcaps(Vector3(2, 0, 2), Vector3(18, 0, 0), 2.6, 0.6, "beak")
			for y in [3.0, -3.0]:
				heye(2, y, 3, big)


func _ornament(kind: String) -> void:
	if kind == "gola" or kind == "gola_cuernos":
		_frill()
	if kind == "cuernos" or kind == "gola_cuernos":
		var dz := htop - 6.0
		for k in [1, -1]:
			hcaps(Vector3(7.5, 3.3 * k, 5.8 + dz), Vector3(15.8, 4.2 * k, 11.7 + dz), 1.4, 0.5, "horn")
	if kind == "cresta":
		hcaps(Vector3(1, 0, htop - 1.5), Vector3(-8, 0, htop + 4), 1.2, 0.3, "crest")
	if kind == "doble_cresta":
		for k in [1, -1]:
			for x in range(1, 13):
				var h := 1.5 + 3.5 * sin(PI * (x - 1) / 11.0)
				hbox(x, x, 1.5 * k, 1.5 * k, htop + 1, htop + h, "crest", true)
	if kind == "tubo":
		hcaps(Vector3(3, 0, htop), Vector3(-12, 0, htop + 8), 1.7, 1.3, "crest")
	if kind == "domo":
		hbox(2, 6, -3, 3, htop + 1, htop + 3, "stripe")


func _frill() -> void:
	var r_max := 10.4 * hs
	var cz := ha.z + 7.5 * hs
	var zmin := ha.z - 2.0 * hs
	var x0 := roundi(ha.x)
	var edge_w := 1.6 * maxf(hs, 0.7)
	for y in range(floori(-r_max) - 1, ceili(r_max) + 2):
		for z in range(floori(cz - r_max) - 1, ceili(cz + r_max) + 2):
			if z < zmin:
				continue
			var r := Vector2(y, (z - cz) * 1.05).length()
			if r > r_max:
				continue
			var col := "accent"
			if r > r_max - edge_w:
				col = "spot" if posmod(y + z, 3) == 0 else "stripe"
			var back := 1 if r > r_max * 0.65 else 0
			for dx in [0, 1]:
				put(Vector3i(x0 + dx - back, y, z), col, true)


func _back(kind: String, plan: Dictionary) -> void:
	if kind == "liso":
		return
	if kind == "coraza":
		_armor(plan)
		return
	var top := {}
	for p in vox:
		if p.y == 0 and (not top.has(p.x) or p.z > top[p.x]):
			top[p.x] = p.z
	var size_f: float = plan["tail_r"] / 7.0
	var x_from := int(plan["tail"].x - 16.0 * size_f)
	var x_to := int(plan["shoulder"].x)
	var step := 4 if kind == "placas" else 3
	var i := 0
	for x in range(x_from, x_to + 1, step):
		if not top.has(x):
			continue
		var z0: int = top[x]
		if kind == "placas":
			var t := float(x - x_from) / maxf(1.0, x_to - x_from)
			var h := maxi(2, roundi((3.0 + 5.0 * sin(PI * t) + (i % 2)) * size_f))
			for dz in range(1, h + 1):
				var hw := roundi(1.8 * size_f * (1.0 - float(dz) / (h + 1)) + 0.3)
				for dx in range(-hw, hw + 1):
					put(Vector3i(x + dx, 0, z0 + dz - 1), "accent", true)
		else:
			for dz in range(1, roundi(2.0 * size_f) + 2):
				put(Vector3i(x, 0, z0 + dz), "accent", true)
		i += 1


func _armor(plan: Dictionary) -> void:
	var f: float = plan["tail_r"] / 7.0
	var x_from := int(plan["tail"].x - 10.0 * f)
	var x_to := int(plan["shoulder"].x) + 4
	var zc := roundi(plan["body"][0][0].z)
	var tops := {}
	for p in vox:
		var key := Vector2i(p.x, p.y)
		if not tops.has(key) or p.z > tops[key]:
			tops[key] = p.z
	for key in tops:
		if key.x >= x_from and key.x <= x_to and tops[key] >= zc and posmod(key.x, 3) == 0 and posmod(key.y, 3) == 0:
			put(Vector3i(key.x, key.y, tops[key] + 1), "accent", true)
	for x in range(x_from + 4, x_to - 2, 4):
		var ym := 0
		while vox.has(Vector3i(x, ym + 1, zc)):
			ym += 1
		if ym == 0:
			continue
		for k in [1, -1]:
			for dy in [1, 2]:
				put(Vector3i(x, (ym + dy) * k, zc), "horn", true)
			put(Vector3i(x - 1, (ym + 1) * k, zc), "horn", true)


func _wings(sh: Vector3, span: float) -> void:
	var c := span * 0.42
	for k in [1, -1]:
		cur = "wing%s" % ("L" if k == 1 else "R")
		_joint(cur, Vector3(sh.x, 2 * k, sh.z), "body")
		for ay in range(2, int(span) + 1):
			var u := float(ay - 2) / maxf(span - 2.0, 1.0)
			var fx := sh.x + c * 0.3 - u * c * 0.45
			var bx := sh.x - c * 0.6 + u * c * 0.4 - c * 0.25 * sin(PI * u)
			var z := roundi(sh.z + u * span * 0.12)
			var fxi := ceili(fx)
			for x in range(floori(bx), fxi + 1):
				var col := "accent"
				if x >= fxi:
					col = "stripe"
				elif ay % 7 == 0 or x == floori(bx):
					col = "vein"
				put(Vector3i(x, ay * k, z), col, true)


# ------------------------------------------------------------------ primitivas
func put(p: Vector3i, c: String, over := false) -> void:
	if over and cur.begins_with("wing") and part.get(p, cur) != cur:
		return  # el ala no le roba voxels al cuerpo: quedaría un hueco al aletear
	if over or not vox.has(p):
		vox[p] = c
		part[p] = cur


func _skin(p: Vector3i, cz: float, r: float, mode: String) -> String:
	var h := ((p.x * 73856093) ^ (p.y * 19349663) ^ (p.z * 83492791)) & 1023
	if mode == "body":
		var rel := (p.z - cz) / maxf(r, 0.5)
		if rel < -0.4:
			return "belly"
		if rel > -0.1:
			if pattern == "rayas" and posmod(floori((p.x + 0.5 * p.z) / period), 3) == 0:
				return "stripe"
			if pattern == "manchas":
				var hc := ((floori(p.x / 3.0) * 92837111) ^ (floori(p.y / 3.0) * 689287499) ^ (floori(p.z / 3.0) * 283923481)) & 255
				if hc % 4 == 0:
					return "stripe"
	elif mode != "plain":
		return mode
	if h < 110:
		return "light"
	if h < 180:
		return "dark"
	return "base"


func caps(a: Vector3, b: Vector3, ra: float, rb: float, mode := "body", ry := 1.0, rz := 1.0, over := false) -> void:
	var r := maxf(ra, rb) * maxf(1.0, maxf(ry, rz))
	var lo := Vector3i(floori(minf(a.x, b.x) - r) - 1, floori(minf(a.y, b.y) - r) - 1, floori(minf(a.z, b.z) - r) - 1)
	var hi := Vector3i(ceili(maxf(a.x, b.x) + r) + 1, ceili(maxf(a.y, b.y) + r) + 1, ceili(maxf(a.z, b.z) + r) + 1)
	var d := b - a
	var l2 := maxf(d.length_squared(), 1e-9)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for z in range(lo.z, hi.z + 1):
				var q := Vector3(x, y, z) - a
				var t := clampf(q.dot(d) / l2, 0.0, 1.0)
				var c := a + d * t
				var rr := lerpf(ra, rb, t)
				var dx := x - c.x
				var dy := (y - c.y) / ry
				var dz := (z - c.z) / rz
				if dx * dx + dy * dy + dz * dz <= rr * rr + 0.25:
					var p := Vector3i(x, y, z)
					put(p, _skin(p, c.z, rr, mode), over)


func chain(pts: Array, mode := "body", ry := 1.0, rz := 1.0) -> void:
	for i in range(pts.size() - 1):
		caps(pts[i][0], pts[i + 1][0], pts[i][1], pts[i + 1][1], mode, ry, rz)


func box(x0: int, x1: int, y0: int, y1: int, z0: int, z1: int, mode := "plain", over := false) -> void:
	for x in range(mini(x0, x1), maxi(x0, x1) + 1):
		for y in range(mini(y0, y1), maxi(y0, y1) + 1):
			for z in range(mini(z0, z1), maxi(z0, z1) + 1):
				var p := Vector3i(x, y, z)
				put(p, _skin(p, 0.0, 1.0, mode), over)


func _hv(x: float, y: float, z: float) -> Vector3i:
	return Vector3i(roundi(ha.x + x * hs), roundi(ha.y + y * hs), roundi(ha.z + z * hs))


func hbox(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, mode: String, over := false) -> void:
	var a := _hv(x0, y0, z0)
	var b := _hv(x1, y1, z1)
	if mode == "plain" or mode == "belly":
		rbox(a, b, mode, over)
	else:
		box(a.x, b.x, a.y, b.y, a.z, b.z, mode, over)


## Caja redondeada (superelipsoide): las cabezas dejan de ser ladrillos. Los ejes de 3 voxels o
## menos no se redondean, para no comerse hocicos ni mandíbulas finas.
const ROUND_E := 2.6

func rbox(a: Vector3i, b: Vector3i, mode: String, over := false) -> void:
	var lo := Vector3(mini(a.x, b.x), mini(a.y, b.y), mini(a.z, b.z))
	var hi := Vector3(maxi(a.x, b.x), maxi(a.y, b.y), maxi(a.z, b.z))
	var c := (lo + hi) * 0.5
	var h := (hi - lo) * 0.5 + Vector3.ONE * 0.5
	for x in range(int(lo.x), int(hi.x) + 1):
		for y in range(int(lo.y), int(hi.y) + 1):
			for z in range(int(lo.z), int(hi.z) + 1):
				var s := 0.0
				for i in 3:
					if h[i] > 1.6:
						s += pow(absf([x, y, z][i] - c[i]) / h[i], ROUND_E)
				if s <= 1.0:
					var p := Vector3i(x, y, z)
					put(p, _skin(p, 0.0, 1.0, mode), over)


func hcaps(a: Vector3, b: Vector3, ra: float, rb: float, mode: String, over := true) -> void:
	caps(ha + a * hs, ha + b * hs, maxf(ra * hs, 0.5), maxf(rb * hs, 0.4), mode, 1.0, 1.0, over)


func hput(x: float, y: float, z: float, c: String) -> void:
	put(_hv(x, y, z), c, true)


func heye(x: float, y: float, z: float, big: bool) -> void:
	var p := _hv(x, y, z)
	var k := 1 if y > 0 else -1
	put(p, "eye", true)
	put(p + Vector3i(1, 0, 0), "pupil", true)
	if big:
		put(p + Vector3i(0, 0, 1), "eye", true)
		put(p + Vector3i(1, 0, 1), "pupil", true)
	for dx in range(-1, 3):
		put(p + Vector3i(dx, -k, 2 if big else 1), "stripe", true)


func _setup_colors(pal: Dictionary) -> void:
	var base: Color = pal["base"]
	var accent: Color = pal["accent"]
	var srgb := {
		"base": base, "light": base.lightened(0.15), "dark": base.darkened(0.15),
		"stripe": pal["stripe"], "belly": pal["belly"], "accent": accent, "vein": accent.darkened(0.2),
		"crest": Color(accent.r, accent.g * 0.6, accent.b * 0.8), "spot": Color(pal["belly"]).lightened(0.15),
		"eye": pal["eye"], "beak": pal["beak"],
	}
	srgb.merge(FIXED)
	for k in srgb:
		colors[k] = Color(srgb[k]).srgb_to_linear()


# ------------------------------------------------------------------ malla
static func _uw(a: int) -> Vector2i:
	return [Vector2i(1, 2), Vector2i(0, 2), Vector2i(0, 1)][a]


func _mesh(size_m: float) -> Dictionary:
	var s := _scale(size_m)
	var quads := _quads(vox.keys(), "")
	var tris := quads.size() * 2
	return {"mesh": _to_mesh(quads, s, Vector3.ZERO), "tris": tris, "voxel": s, "voxels": vox.size(),
		"size": Vector3(_hi.y - _lo.y, _hi.z - _lo.z, _hi.x - _lo.x) * s}


## Escala de la grilla a metros (y calcula los límites). El largo o el ancho mayor = size_m.
func _scale(size_m: float) -> float:
	_lo = Vector3(INF, INF, INF)
	_hi = -_lo
	for p in vox:
		_lo = _lo.min(Vector3(p))
		_hi = _hi.max(Vector3(p) + Vector3.ONE)
	var ext := _hi - _lo
	return size_m / maxf(1.0, maxf(ext.x, ext.y))


## Grilla -> espacio Godot (x = izquierda, y = arriba, z = adelante), centrado en la base.
func _gp(v: Vector3, s: float) -> Vector3:
	var cx := (_lo.x + _hi.x) * 0.5
	var cy := (_lo.y + _hi.y) * 0.5
	return Vector3((v.y - cy) * s, (v.z - _lo.z) * s, (v.x - cx) * s)


func _rig(size_m: float) -> Dictionary:
	var s := _scale(size_m)
	var by_part := {}
	for p in vox:
		var id: String = part.get(p, "body")
		if not by_part.has(id):
			by_part[id] = []
		by_part[id].append(p)
	var parts := []
	var tris := 0
	for id in order:
		var j: Dictionary = joints[id]
		# +0.5: la cápsula se evalúa en el centro del voxel; la malla, en sus esquinas.
		var pivot := _gp(j["pivot"] + Vector3(0.5, 0.5, 0.5), s)
		var mesh: ArrayMesh = null
		if by_part.has(id):
			var quads := _quads(by_part[id], id)
			tris += quads.size() * 2
			mesh = _to_mesh(quads, s, pivot)
		parts.append({"name": id, "parent": j["parent"], "pivot": pivot, "mesh": mesh})
	return {"parts": parts, "tris": tris, "voxel": s, "voxels": vox.size(),
		"size": Vector3(_hi.y - _lo.y, _hi.z - _lo.z, _hi.x - _lo.x) * s}


## Caras visibles fusionadas. Con `only` != "", una cara se tapa solo con voxels de la misma parte,
## así las juntas siguen cerradas cuando la parte gira.
func _quads(cells_in: Array, only: String) -> Array:
	var faces := {}
	var dirs := [[0, 1], [0, -1], [1, 1], [1, -1], [2, 1], [2, -1]]
	for p in cells_in:
		for d in dirs:
			var a: int = d[0]
			var sg: int = d[1]
			var n: Vector3i = p
			n[a] += sg
			if vox.has(n) and (only == "" or part.get(n, "body") == only):
				continue
			if only != "" and vox.has(n):
				# Tapada por otra parte: se oculta solo si queda enterrada a BURY voxels de profundidad
				# (los giros son chicos y la junta no se abre).
				var n2: Vector3i = n
				var buried := true
				for i in BURY - 1:
					n2[a] += sg
					if not vox.has(n2):
						buried = false
						break
				if buried:
					continue
			var uw := _uw(a)
			var key := Vector3i(a, sg, p[a] + (1 if sg > 0 else 0))
			if not faces.has(key):
				faces[key] = {}
			faces[key][Vector2i(p[uw.x], p[uw.y])] = vox[p]
	var quads := []
	for key in faces:
		var a: int = key.x
		var sg: int = key.y
		var uw := _uw(a)
		var cel: Dictionary = faces[key]
		var cells := cel.keys()
		cells.sort()
		var done := {}
		for cell in cells:
			if done.has(cell):
				continue
			var col: String = cel[cell]
			var w := 1
			while cel.get(cell + Vector2i(w, 0), "") == col and not done.has(cell + Vector2i(w, 0)):
				w += 1
			var h := 1
			var grow := true
			while grow:
				for i in w:
					var q: Vector2i = cell + Vector2i(i, h)
					if cel.get(q, "") != col or done.has(q):
						grow = false
						break
				if grow:
					h += 1
			for i in w:
				for j in h:
					done[cell + Vector2i(i, j)] = true
			var corners := []
			for off in [Vector2i(0, 0), Vector2i(w, 0), Vector2i(w, h), Vector2i(0, h)]:
				var v := Vector3i.ZERO
				v[a] = key.z
				v[uw.x] = cell.x + off.x
				v[uw.y] = cell.y + off.y
				corners.append(Vector3(v))
			var cr: Vector3 = (corners[1] - corners[0]).cross(corners[3] - corners[0])
			if cr[a] * sg < 0:
				corners.reverse()
			var nrm := Vector3.ZERO
			nrm[a] = sg
			quads.append([corners, nrm, col])
	return quads


## Malla con color por vértice; `origin` (espacio Godot) queda en el (0,0,0) de la malla.
func _to_mesh(quads: Array, s: float, origin: Vector3) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for qd in quads:
		var base := verts.size()
		var nl: Vector3 = qd[1]
		var c: Color = colors.get(qd[2], Color.MAGENTA)
		for v in qd[0]:
			verts.append(_gp(v, s) - origin)
			normals.append(Vector3(nl.y, nl.z, nl.x))
			cols.append(c)
		idx.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if _mat == null:  # un solo material para todas las partes
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.85
	mesh.surface_set_material(0, _mat)
	return mesh
