class_name Maqueta
extends Node3D
## Prototipo de la maqueta: el parque como diorama voxel sobre una mesa, con figuritas 1/64 que se
## agarran y se sueltan, accesorios intercambiables (balde, red, llave, escoba), un raptor que
## rompe vallas y zoom continuo hasta meterse dentro de una figurita.
## 1 bloque = 1 m. Las figuritas miden ~1,9 m.

const W := 48
const D := 48
const PX0 := 8   # corral: columnas de valla en el perímetro de este rectángulo
const PX1 := 22
const PZ0 := 8
const PZ1 := 20
const FENCE_HP := 4
const MIN_DIST := 12.0
const MAX_DIST := 70.0
const SCREAMS := ["¡AAAH!", "¡UAAA!", "¡NOOO!", "¡AY, AY, AY!", "¡MAMÁÁÁ!", "¡SOCORRO!"]
const UI_COLOR := Color(1.0, 0.82, 0.3)

var _jeep_btn: Button
var fence := {}          # Vector2i -> hp (columnas de todos los corrales)
var pens: Array[Pen] = []
var dinos: Array[DinoAgent] = []
var figures: Array[Figurita] = []
var tourists: Array[Figurita] = []
var dino: DinoAgent      # el primero (Raspita); las pruebas y el modo simple usan solo este
## Compatibilidad: el comedero "principal" es el del primer corral.
var feeder_full: bool:
	get: return pens[0].feeder_full
	set(v): pens[0].feeder_full = v
var feeder_inside: Vector3:
	get: return pens[0].feeder_inside
var feeder_outside: Vector3:
	get: return pens[0].feeder_outside
var stats := {"breaks": 0, "escapes": 0, "captures": 0, "repairs": 0, "cleaned": 0, "knocks": 0, "fed": 0}
var events: Array[String] = []
var selected: Figurita
var possessed: Figurita
var jeep: Jeep
var album: Album
var photo: PhotoMode   # visor de cámara (tecla C dentro de una figurita)
var holding: Figurita
var sound: SoundDirector
var juice: Juice  # polvo, astillas, hit-stop y temblor de cámara

var _reserved := {}
var _debris: Array[Dictionary] = []
var _debris_mesh: BoxMesh
var _fence_mi: MeshInstance3D
var _rng := RandomNumberGenerator.new()

var fence_max := FENCE_HP      # golpes que aguanta cada columna (se mejora en la tienda)
var trouble_enabled := true      # el raptor se inquieta solo cada tanto
var trouble_range := Vector2(35.0, 50.0)
var counters := {"drag": 0, "acc": 0, "possess": 0, "unpossess": 0, "box": 0, "order": 0}  # para los tutoriales
var rts_enabled := false         # modo emergencia: recuadro para elegir varias y clic derecho para mandarlas
var group: Array[Figurita] = []  # figuritas elegidas con el recuadro
var night := false
var _box_from := Vector2.INF
var _box_rect: Panel
var _rpress := Vector2.ZERO
var _rmoved := 0.0
var park: ParkDay                # el día de parque del demo (null en el modo libre)
var pause_menu: PauseMenu
var _camera: Camera3D
var _cam_target := Vector3(24, 0, 22)
var _cam_yaw := -0.55
var _cam_pitch := 0.9
var _cam_dist := 46.0
var _cam_eye := Vector3(0, 40, 60)
var _cam_look := Vector3(24, 0, 22)
var _rotating := false
var _status: Label
var _log: Label
var _sel_label: Label
var _hint: Label
var _slow_label: Label
var _ui_t := 0.0
var _ui_layer: CanvasLayer
var ui_title := "MAQUETA DEL PARQUE"


func _ready() -> void:
	_rng.seed = 64
	sound = SoundDirector.new()
	add_child(sound)
	juice = Juice.new()
	add_child(juice)
	var demo := Demo.mode == "campaign"
	night = demo and Demo.chapter >= 4
	if demo:
		fence_max = FENCE_HP + 2 * Demo.level("valla")
	# Corral 1: Raspita (raptor). Corral 2: Tambor (triceratops), vacío hasta que llega.
	pens.append(Pen.new(0, PX0, PX1, PZ0, PZ1, 14.5))
	pens.append(Pen.new(1, 26, 36, 6, 18, 12.0))
	_build_environment()
	_build_terrain()
	_build_fence()
	_build_feeder()
	_build_vehicles()
	_build_hut()
	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3(0.22, 0.22, 0.22)
	dino = add_dino("raptor", pens[0], "Raspita")
	if Demo.mode == "libre" or (demo and Demo.chapter >= 2):
		add_dino("triceratops", pens[1], "Tambor")
	# [nombre, accesorio, oficio, piel, pelo, color de pelo] — ver VoxelHuman.crew
	var crew := [["Beto", "balde", "cuidador", 3, "cola", 0], ["Tita", "llave", "mecanico", 1, "rapado", 1],
		["Rulo", "red", "captura", 4, "rulos", 0], ["Pía", "escoba", "limpieza", 0, "largo", 4],
		["Lila", "dardo", "guardaparque", 2, "corto", 2]]
	if demo:
		for h in HELPERS:
			if h[0] in Demo.hired:
				crew.append(h)
	for i in crew.size():
		var f := Figurita.new()
		add_child(f)
		var c: Array = crew[i]
		var start := Vector3(33.5 + (i % 6) * 1.1, 0, 28.6 + (i / 6) * 1.4)
		if night:  # de noche el equipo estaba cerrando la entrada
			start = Vector3(42.0 + (i % 3) * 1.1, 0, 23.5 + (i / 3) * 1.3)
		f.setup(self, c[0], false, VoxelHuman.crew(c[2], c[3], c[4], c[5]), start)
		f.set_accessory(c[1])
		figures.append(f)
	if not demo:  # en el demo los turistas llegan por la entrada a lo largo del día
		for i in 5:
			spawn_tourist(tourist_point())
	_camera = Camera3D.new()
	_camera.fov = 38
	_camera.far = 300
	add_child(_camera)
	_build_ui()
	pause_menu = PauseMenu.new()
	add_child(pause_menu)
	album = Album.new()
	add_child(album)
	if demo:
		park = ParkDay.new()
		add_child(park)
		park.setup(self)
	else:
		event("Bienvenido al parque. Arrastra a las figuritas para darles trabajo.")
	_update_ui()
	_update_camera(1.0)
	sound.start_ambient()


## Ayudantes que se pueden contratar en la tienda del demo (nombres de la lista del proyecto).
const HELPERS := [["Nando", "red", "captura", 5, "corto", 3], ["Mimo", "escoba", "limpieza", 1, "rulos", 2],
	["Chispa", "llave", "mecanico", 2, "cola", 5]]


## Suma un dino. Con corral, vive ahí; sin corral (el híbrido del laboratorio) anda suelto.
func add_dino(species: String, pen: Pen, apodo: String, genome := {}, at: Variant = null) -> DinoAgent:
	var d := DinoAgent.new()
	add_child(d)
	var p: Vector3 = at if at != null else (pen.center() if pen else Vector3(36, 0, 28))
	d.setup(self, species, p, pen, apodo, genome)
	if pen:
		pen.dino = d
	dinos.append(d)
	return d


func spawn_tourist(at: Vector3, look := {}) -> Figurita:
	var t := Figurita.new()
	add_child(t)
	t.setup(self, "Turista", true, look if not look.is_empty() else VoxelHuman.tourist(_rng), at)
	tourists.append(t)
	return t


func remove_tourist(t: Figurita) -> void:
	tourists.erase(t)
	if holding == t:
		holding = null
	t.queue_free()


## Sonido de un evento (ver SoundDirector y assets/sonido/banco.json).
func sfx(cat: String, at: Variant = null, vol := 0.0) -> void:
	if sound:
		sound.play(cat, at, vol)


# ------------------------------------------------------------------ mundo
func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.78, 0.9)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -40, 0)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)
	if night:
		_apply_night(env, sun)
	# la mesa donde está apoyada la maqueta
	var table := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	table.mesh = pm
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.32, 0.2, 0.12)
	tm.roughness = 0.6
	table.material_override = tm
	table.position = Vector3(W * 0.5, -3.02, D * 0.5)
	add_child(table)


func _build_terrain() -> void:
	var vox := {}
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.08
	for x in W:
		for z in D:
			var top := _ground_color(x, z, noise)
			vox[Vector3i(x, -3, z)] = Color(0.36, 0.25, 0.16)
			vox[Vector3i(x, -2, z)] = Color(0.45, 0.31, 0.19) if top != _water() else _water().darkened(0.2)
			vox[Vector3i(x, -1, z)] = top
			var hill := 0
			if x >= 44 or z <= 2:
				hill = 1 + int(noise.get_noise_2d(x * 3.0, z * 3.0) > 0.0)
			for y in hill:
				vox[Vector3i(x, y, z)] = Color(0.3, 0.6, 0.25) if y == hill - 1 else Color(0.45, 0.31, 0.19)
	# árboles en los bordes
	for i in 34:
		var x := _rng.randi_range(1, W - 2)
		var z := _rng.randi_range(1, D - 2)
		if not _free_for_tree(x, z):
			continue
		var base := 0
		while vox.has(Vector3i(x, base, z)):
			base += 1
		var h := _rng.randi_range(2, 3)
		VoxelMesher.fill(vox, Vector3i(x, base, z), Vector3i(x, base + h - 1, z), Color(0.42, 0.28, 0.16))
		var leaf := Color(0.18, 0.5, 0.2).lerp(Color(0.35, 0.62, 0.22), _rng.randf())
		VoxelMesher.fill(vox, Vector3i(x - 1, base + h, z - 1), Vector3i(x + 1, base + h + 1, z + 1), leaf)
		vox[Vector3i(x, base + h + 2, z)] = leaf.lightened(0.1)
	# caseta de rangers
	VoxelMesher.fill(vox, Vector3i(34, 0, 30), Vector3i(38, 2, 33), Color(0.62, 0.46, 0.3))
	VoxelMesher.fill(vox, Vector3i(35, 0, 30), Vector3i(37, 1, 33), Color(0.55, 0.4, 0.26))
	vox.erase(Vector3i(36, 0, 30))
	vox.erase(Vector3i(36, 1, 30))
	VoxelMesher.fill(vox, Vector3i(33, 3, 29), Vector3i(39, 3, 34), Color(0.66, 0.27, 0.2))  # techo rojo (se lee como casa, no como árbol)
	# puesto de pollo frito (marca propia pendiente)
	VoxelMesher.fill(vox, Vector3i(11, 0, 31), Vector3i(16, 0, 32), Color(0.95, 0.95, 0.9))
	for px in [11, 16]:
		VoxelMesher.fill(vox, Vector3i(px, 1, 31), Vector3i(px, 1, 31), Color(0.85, 0.2, 0.15))
	for x in range(10, 18):
		VoxelMesher.fill(vox, Vector3i(x, 2, 30), Vector3i(x, 2, 33), Color(0.9, 0.18, 0.15) if x % 2 == 0 else Color(0.98, 0.98, 0.95))
	vox[Vector3i(13, 3, 31)] = Color(0.98, 0.85, 0.3)
	vox[Vector3i(14, 3, 31)] = Color(0.98, 0.85, 0.3)
	var mi := MeshInstance3D.new()
	mi.mesh = VoxelMesher.voxels(vox, 1.0)
	add_child(mi)


func _ground_color(x: int, z: int, noise: FastNoiseLite) -> Color:
	if x >= 38 and x <= 44 and z >= 8 and z <= 15:
		return _water()
	if z == 26 or z == 27 or ((x == 30 or x == 31) and z > 27) or (z >= 28 and z <= 29 and x >= 32 and x <= 38):
		return Color(0.86, 0.77, 0.55)
	var n := noise.get_noise_2d(x, z)
	var g := Color(0.36, 0.64, 0.27).lerp(Color(0.46, 0.7, 0.3), n * 0.5 + 0.5)
	for pen in pens:
		if x > pen.x0 and x < pen.x1 and z > pen.z0 and z < pen.z1:
			g = g.darkened(0.08)
	return g


func _water() -> Color:
	return Color(0.25, 0.55, 0.85)


func _free_for_tree(x: int, z: int) -> bool:
	for pen in pens:
		if x >= pen.x0 - 2 and x <= pen.x1 + 3 and z >= pen.z0 - 2 and z <= pen.z1 + 2:
			return false
	if z >= 24 and z <= 29:
		return false
	if x >= 28 and x <= 40 and z >= 26:
		return false
	if x >= 9 and x <= 18 and z >= 28 and z <= 35:
		return false
	if x >= 37 and x <= 45 and z >= 7 and z <= 16:
		return false
	return true


# ------------------------------------------------------------------ valla
func _build_fence() -> void:
	for pen in pens:
		for col in pen.columns():
			fence[col] = fence_max
			_col_pen[col] = pen
	_fence_mi = MeshInstance3D.new()
	add_child(_fence_mi)
	_rebuild_fence()


func _rebuild_fence() -> void:
	var st := VoxelMesher.begin()
	var wood := Color(0.62, 0.45, 0.28)
	var hurt := Color(0.35, 0.22, 0.14)
	for col in fence:
		var hp: int = fence[col]
		var c := column_center(col)
		if hp <= 0:
			VoxelMesher.box(st, c + Vector3(-0.14, 0, -0.14), Vector3(0.28, 0.35, 0.28), hurt.darkened(0.3))
			continue
		var dmg := 1.0 - float(hp) / fence_max
		VoxelMesher.box(st, c + Vector3(-0.13, 0, -0.13), Vector3(0.26, 2.1, 0.26), wood.lerp(hurt, dmg))
		for n in [Vector2i(1, 0), Vector2i(0, 1)]:
			var other: Vector2i = col + n
			if not fence.has(other) or int(fence[other]) <= 0:
				continue
			var weak := mini(hp, int(fence[other]))
			var rc := wood.lerp(hurt, 1.0 - float(weak) / fence_max)
			var sag := 0.18 if weak <= 2 else 0.0
			for y in [0.65, 1.45]:
				var yy: float = y - (sag if y > 1.0 else 0.0)
				if n.x == 1:
					VoxelMesher.box(st, c + Vector3(0, yy, -0.05), Vector3(1.0, 0.14, 0.1), rc)
				else:
					VoxelMesher.box(st, c + Vector3(-0.05, yy, 0), Vector3(0.1, 0.14, 1.0), rc)
	_fence_mi.mesh = VoxelMesher.commit(st)


func column_center(col: Vector2i) -> Vector3:
	return Vector3(col.x + 0.5, 0, col.y + 0.5)


var _col_pen := {}  # Vector2i -> Pen

func pen_of(col: Vector2i) -> Pen:
	return _col_pen.get(col, pens[0])


func column_normal(col: Vector2i) -> Vector3:
	return pen_of(col).normal(col)


func column_inside(col: Vector2i) -> Vector3:
	return column_center(col) - column_normal(col) * 1.1


func column_outside(col: Vector2i) -> Vector3:
	return column_center(col) + column_normal(col) * 0.9


## Movimiento de una figurita con la valla sólida: desde afuera no se puede cruzar un tramo con
## travesaños (solo por los huecos de columnas rotas); se desliza a lo largo de la valla. Quien
## quedó adentro del corral (voló o lo soltaste ahí) puede trepar para salir.
const FENCE_MARGIN := 0.3

func fence_move(from: Vector3, to: Vector3) -> Vector3:
	var r := to
	for pen in pens:
		r = _fence_move_pen(pen, from, r)
	return r


func _fence_move_pen(pen: Pen, from: Vector3, to: Vector3) -> Vector3:
	var x0 := pen.x0 + 0.5
	var x1 := pen.x1 + 0.5
	var z0 := pen.z0 + 0.5
	var z1 := pen.z1 + 0.5
	if from.x > x0 and from.x < x1 and from.z > z0 and from.z < z1:
		return to
	var m := FENCE_MARGIN
	var r := to
	var in_z := r.z > z0 - m and r.z < z1 + m
	var in_x := r.x > x0 - m and r.x < x1 + m
	if in_z and from.x <= x0 and r.x > x0 - m and _rail_solid(pen, pen.x0, true, r.z):
		r.x = x0 - m
	if in_z and from.x >= x1 and r.x < x1 + m and _rail_solid(pen, pen.x1, true, r.z):
		r.x = x1 + m
	if in_x and from.z <= z0 and r.z > z0 - m and _rail_solid(pen, pen.z0, false, r.x):
		r.z = z0 - m
	if in_x and from.z >= z1 and r.z < z1 + m and _rail_solid(pen, pen.z1, false, r.x):
		r.z = z1 + m
	return r


## ¿Hay travesaño en ese punto de la línea de valla? `vertical` = línea de x fija (oeste/este).
func _rail_solid(pen: Pen, line: int, vertical: bool, along: float) -> bool:
	var lo := pen.z0 if vertical else pen.x0
	var hi := pen.z1 if vertical else pen.x1
	var k := clampi(floori(along - 0.5), lo, hi - 1)
	var a := Vector2i(line, k) if vertical else Vector2i(k, line)
	var b := Vector2i(line, k + 1) if vertical else Vector2i(k + 1, line)
	return not is_broken(a) and not is_broken(b)


## ¿La línea de a a b pasa por los travesaños de alguna valla? (para las fotos)
func fence_blocks(a: Vector3, b: Vector3) -> bool:
	for pen in pens:
		for side in 4:
			var vertical := side < 2
			var line: int = [pen.x0, pen.x1, pen.z0, pen.z1][side]
			var at := line + 0.5
			var da := (a.x if vertical else a.z) - at
			var db := (b.x if vertical else b.z) - at
			if da * db >= 0.0:
				continue
			var p := a.lerp(b, da / (da - db))
			var along := p.z if vertical else p.x
			var lo := (pen.z0 if vertical else pen.x0) + 0.5
			var hi := (pen.z1 if vertical else pen.x1) + 0.5
			if along < lo or along > hi or p.y < 0.5 or p.y > 1.65:
				continue
			if _rail_solid(pen, line, vertical, along):
				return true
	return false


## Lo que puede salir en una foto (la reserva suma los dinos salvajes).
func photo_subjects() -> Array:
	return dinos


func ground_y(_p: Vector3) -> float:
	return 0.0


func is_inside_pen(p: Vector3) -> bool:
	return pen_at(p) != null


func pen_at(p: Vector3) -> Pen:
	for pen in pens:
		if pen.contains(p):
			return pen
	return null


func _is_corner(col: Vector2i) -> bool:
	return pen_of(col).is_corner(col)


func is_broken(col: Vector2i) -> bool:
	return int(fence.get(col, 1)) <= 0


## Embestida del dino: devuelve true si la columna se rompió. `hits` = golpes de una vez (el
## triceratops pega doble).
func damage_column(col: Vector2i, hits := 1) -> bool:
	if is_broken(col):
		return true
	fence[col] = maxi(0, int(fence[col]) - hits)
	_rebuild_fence()
	spawn_debris(column_center(col) + Vector3(0, 1.2, 0), 2 * hits, Color(0.55, 0.38, 0.22))
	sfx("golpe", column_center(col))
	juice.impact(column_center(col), 0.35 * hits, true)
	var who: String = pen_of(col).dino.nombre if pen_of(col).dino else "Algo"
	if int(fence[col]) <= 0:
		stats["breaks"] += 1
		sfx("choque", column_center(col))
		juice.impact(column_center(col), 1.0, true)
		spawn_debris(column_center(col) + Vector3(0, 1.0, 0), 12, Color(0.55, 0.38, 0.22))
		event("¡CRAC! %s rompió la valla." % who)
		return true
	if int(fence[col]) >= fence_max - hits:
		event("%s está embistiendo la valla." % who)
	return false


func repair(col: Vector2i, by: Figurita) -> void:
	if int(fence.get(col, fence_max)) >= fence_max:
		return
	var was_broken := is_broken(col)
	fence[col] = fence_max
	_rebuild_fence()
	stats["repairs"] += 1
	sfx("metal", column_center(col))
	juice.dust(column_center(col), 4, 0.35, Color(0.7, 0.7, 0.72))
	juice.shake(0.08, column_center(col))
	if was_broken:
		sfx("exito")
		event("%s reparó el agujero de la valla." % by.nombre)


func broken_column_near(p: Vector3, pen: Pen = null) -> Variant:
	var best: Variant = null
	var bd := INF
	for col in fence:
		if pen and not pen.has_column(col):
			continue
		if is_broken(col) and not _is_corner(col):
			var d := p.distance_to(column_inside(col))
			if d < bd:
				bd = d
				best = col
	return best


## La valla "más débil" a la vista: cercana y, mejor aún, ya dañada.
func weakest_column(p: Vector3, pen: Pen = null) -> Vector2i:
	var best := Vector2i(PX1, 14)
	var bs := INF
	for col in fence:
		if _is_corner(col) or (pen and not pen.has_column(col)):
			continue
		var s := p.distance_to(column_inside(col)) - (fence_max - int(fence[col])) * 2.0
		if s < bs:
			bs = s
			best = col
	return best


# ------------------------------------------------------------------ comedero
func _build_feeder() -> void:
	for pen in pens:
		var trough := MeshInstance3D.new()
		var st := VoxelMesher.begin()
		VoxelMesher.box(st, Vector3(-0.45, 0, -0.6), Vector3(0.9, 0.45, 1.2), Color(0.5, 0.35, 0.2))
		trough.mesh = VoxelMesher.commit(st)
		trough.position = pen.feeder_inside + Vector3(0.35, 0, 0)
		add_child(trough)
		pen.meat = MeshInstance3D.new()
		var st2 := VoxelMesher.begin()
		# El raptor come carne; el corral 2 (herbívoros) recibe un fardo de pasto.
		if pen.id == 0:
			VoxelMesher.box(st2, Vector3(-0.3, 0.45, -0.45), Vector3(0.6, 0.25, 0.9), Color(0.75, 0.2, 0.2))
			VoxelMesher.box(st2, Vector3(-0.1, 0.7, -0.1), Vector3(0.2, 0.2, 0.2), Color(0.95, 0.9, 0.8))
		else:
			VoxelMesher.box(st2, Vector3(-0.32, 0.45, -0.5), Vector3(0.64, 0.4, 1.0), Color(0.55, 0.72, 0.28))
			VoxelMesher.box(st2, Vector3(-0.34, 0.6, -0.52), Vector3(0.68, 0.06, 1.04), Color(0.7, 0.5, 0.25))
		pen.meat.mesh = VoxelMesher.commit(st2)
		pen.meat.position = trough.position
		add_child(pen.meat)


func fill_feeder(by: Figurita, pen: Pen = null) -> void:
	if pen == null:
		pen = pens[0]
	if not pen.feeder_full:
		pen.feeder_full = true
		pen.meat.visible = true
		stats["fed"] += 1
		if by:
			by.say("¡A comer!")
		sfx("red", pen.feeder_inside, -4.0)  # "plop" de la comida en el comedero


func eat_feeder(pen: Pen = null) -> void:
	if pen == null:
		pen = pens[0]
	pen.feeder_full = false
	pen.meat.visible = false


# ------------------------------------------------------------------ vehículos de colección (CC0, Kytric)
func _build_vehicles() -> void:
	var spots := [["res://assets/vehiculos/kytric/truck-v1-green.gltf", Vector3(32.0, 0, 30.5), 0.0],
		["res://assets/vehiculos/kytric/truck-v4-orange.gltf", Vector3(40.0, 0, 28.6), PI / 2.0]]
	jeep = Jeep.new()
	add_child(jeep)
	jeep.setup(self, Vector3(28.6, 0, 26.6), -PI / 2.0)
	for s in spots:
		if not ResourceLoader.exists(s[0]):
			continue
		var scene: PackedScene = load(s[0])
		var car := scene.instantiate() as Node3D
		add_child(car)
		var box := _scene_aabb(car)
		var sc := 4.2 / maxf(0.01, maxf(box.size.x, box.size.z))
		car.scale = Vector3.ONE * sc
		car.rotation.y = s[2]
		car.position = s[1] - Vector3(0, box.position.y * sc, 0)


func _scene_aabb(n: Node) -> AABB:
	var box := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var b: AABB = (n as Node3D).global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


# ------------------------------------------------------------------ escombros
func spawn_debris(at: Vector3, count: int, c: Color) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	for i in count:
		var mi := MeshInstance3D.new()
		mi.mesh = _debris_mesh
		mi.material_override = mat
		mi.position = at
		add_child(mi)
		var v := Vector3(_rng.randf_range(-3, 3), _rng.randf_range(3, 7), _rng.randf_range(-3, 3))
		_debris.append({"n": mi, "v": v, "rest": false})


func _update_debris(delta: float) -> void:
	for d in _debris:
		if d["rest"]:
			continue
		var mi: MeshInstance3D = d["n"]
		var v: Vector3 = d["v"]
		v.y -= 16.0 * delta
		mi.position += v * delta
		mi.rotation += Vector3(7, 5, 3) * delta
		if mi.position.y <= 0.11:
			mi.position.y = 0.11
			d["rest"] = true
		d["v"] = v


func clean_near(p: Vector3, r: float) -> int:
	var n := 0
	for i in range(_debris.size() - 1, -1, -1):
		var d: Dictionary = _debris[i]
		var mi: MeshInstance3D = d["n"]
		if d["rest"] and Vector3(mi.position.x, 0, mi.position.z).distance_to(Vector3(p.x, 0, p.z)) <= r:
			mi.queue_free()
			_debris.remove_at(i)
			n += 1
	if n > 0:
		stats["cleaned"] += 1
		sfx("escombros", p)
		juice.dust(p, 5, 0.45)
	return n


# ------------------------------------------------------------------ trabajos de las figuritas
func find_job(f: Figurita) -> Dictionary:
	match f.accessory:
		"balde":
			for pen in pens:  # solo los corrales habitados, el más cercano primero
				if pen.dino and not pen.feeder_full and not _is_reserved("feeder%d" % pen.id):
					return _reserve(f, {"kind": "feeder", "key": "feeder%d" % pen.id, "pen": pen, "time": 2.0, "reach": 0.4})
		"llave":
			var best: Variant = null
			var bd := INF
			for col in fence:
				if int(fence[col]) < fence_max and not _is_reserved("col%s" % col):
					var d := f.pos.distance_to(column_center(col))
					if d < bd:
						bd = d
						best = col
			if best != null:
				return _reserve(f, {"kind": "repair", "key": "col%s" % best, "col": best, "time": 2.5, "reach": 0.4})
		"red":
			var dn := _nearest_dino(f.pos, func(d: DinoAgent) -> bool: return d.can_net() and not _is_reserved("dino%d" % d.get_instance_id()))
			if dn:
				return _reserve(f, {"kind": "net", "key": "dino%d" % dn.get_instance_id(), "dino": dn, "time": 0.6, "reach": 3.0, "speed": 1.15})
			# Ninguno se deja atrapar todavía: sigue de lejos al grande suelto, listo para cuando se duerma.
			var big := _nearest_dino(f.pos, func(d: DinoAgent) -> bool: return d.net_needs_sleep and d.can_dart())
			if big:
				return {"kind": "follow", "key": "", "dino": big, "time": 0.4, "reach": 1.2}
		"dardo":
			var dd := _nearest_dino(f.pos, func(d: DinoAgent) -> bool: return d.can_dart() and not _is_reserved("dart%d" % d.get_instance_id()))
			if dd:
				return _reserve(f, {"kind": "dart", "key": "dart%d" % dd.get_instance_id(), "dino": dd, "time": 1.2, "reach": DART_RANGE - 1.5, "speed": 1.1})
		"escoba":
			var bestd: Variant = null
			var bdd := INF
			for d in _debris:
				var mi: MeshInstance3D = d["n"]
				var key := "deb%d" % mi.get_instance_id()
				if d["rest"] and not _is_reserved(key):
					var dd := f.pos.distance_to(mi.position)
					if dd < bdd:
						bdd = dd
						bestd = d
			if bestd != null:
				var mi2: MeshInstance3D = bestd["n"]
				return _reserve(f, {"kind": "clean", "key": "deb%d" % mi2.get_instance_id(), "node": mi2,
					"pos": Vector3(mi2.position.x, 0, mi2.position.z), "time": 0.8, "reach": 0.5})
	return {}


func _nearest_dino(p: Vector3, ok: Callable) -> DinoAgent:
	var best: DinoAgent = null
	var bd := INF
	for d in dinos:
		if is_instance_valid(d) and ok.call(d):
			var dist := p.distance_to(d.pos)
			if dist < bd:
				bd = dist
				best = d
	return best


func job_valid(_f: Figurita, job: Dictionary) -> bool:
	match job["kind"]:
		"feeder":
			return not (job["pen"] as Pen).feeder_full
		"repair":
			return int(fence[job["col"]]) < fence_max
		"net":
			return is_instance_valid(job["dino"]) and job["dino"].can_net()
		"dart":
			return is_instance_valid(job["dino"]) and job["dino"].can_dart()
		"follow":
			return is_instance_valid(job["dino"]) and job["dino"].can_dart() and not _any_netable()
		"clean":
			return is_instance_valid(job["node"])
	return false


func job_target(f: Figurita, job: Dictionary) -> Vector3:
	match job["kind"]:
		"feeder":
			return (job["pen"] as Pen).feeder_outside
		"repair":
			var col: Vector2i = job["col"]
			return column_center(col) if is_broken(col) else column_outside(col)
		"net", "dart":
			return job["dino"].pos
		"follow":  # a 5 m del dino, del lado de la figurita
			var dp: Vector3 = job["dino"].pos
			var away := Vector3(f.pos.x - dp.x, 0, f.pos.z - dp.z)
			return clamp_to_map(dp + (away.normalized() if away.length() > 0.1 else Vector3.RIGHT) * 5.0)
		"clean":
			return job["pos"]
	return f.pos


func finish_job(f: Figurita, job: Dictionary) -> void:
	match job["kind"]:
		"feeder":
			fill_feeder(f, job["pen"])
		"repair":
			repair(job["col"], f)
		"net":
			var d: DinoAgent = job["dino"]
			if is_instance_valid(d) and d.can_net() and _flat_dist(f.pos, d.pos) <= 3.8:
				d.net(f)
			elif is_instance_valid(d) and d.is_loose() and not d.can_net() and _flat_dist(f.pos, d.pos) <= 3.8:
				f.say("¡Es muy fuerte! Primero el dardo")
			else:
				f.say("¡Fallé!")
		"dart":
			fire_dart(f, job["dino"])
		"clean":
			clean_near(job["pos"], 1.6)
	release(f)


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


## Dardo tranquilizante: vuela en arco desde el rifle. Los dinos chicos se duermen con uno; los
## grandes necesitan más (ver DinoAgent.darts_needed). Dormido, la red lo atrapa sin pelear.
const DART_RANGE := 9.0

func fire_dart(f: Figurita, target: DinoAgent = null) -> void:
	if target == null or not is_instance_valid(target):
		target = _nearest_dino(f.pos, func(d: DinoAgent) -> bool: return d.can_dart())
	if target == null:
		f.say("¡Fallé!")
		return
	var from := f.hand_tip()
	var to := target.pos + Vector3(0, target.rig.size.y * 0.5, 0)
	var hit := target.can_dart() and _flat_dist(f.pos, target.pos) <= DART_RANGE
	if not hit:  # se pasa de largo
		to = from + (to - from).normalized() * DART_RANGE + Vector3(0, -from.y, 0)
	sfx("ui", from, -2.0)
	var dart := MeshInstance3D.new()
	var st := VoxelMesher.begin()
	VoxelMesher.box(st, Vector3(-0.04, -0.04, -0.2), Vector3(0.08, 0.08, 0.32), Color(0.85, 0.85, 0.9))
	VoxelMesher.box(st, Vector3(-0.07, -0.07, -0.26), Vector3(0.14, 0.14, 0.08), Color(1.0, 0.5, 0.1))
	dart.mesh = VoxelMesher.commit(st)
	add_child(dart)
	dart.position = from
	dart.look_at_from_position(from, to + Vector3(0, 0.001, 0))
	var t := from.distance_to(to) / 18.0
	var tw := create_tween()
	tw.tween_method(func(u: float) -> void:
		dart.position = from.lerp(to, u) + Vector3(0, sin(u * PI) * 0.35, 0), 0.0, 1.0, t)
	tw.tween_callback(func() -> void:
		if hit and is_instance_valid(target) and target.can_dart():
			target.dart_hit(f)
			juice.impact(target.pos + Vector3(0, 0.9, 0), 0.2)
			sfx("golpe", target.pos, -6.0)
		else:
			f.say("¡Fallé!")
		dart.queue_free())


## El jugador metido en una figurita usa su accesorio sobre lo que tenga cerca (al doble de velocidad).
func player_action(f: Figurita) -> void:
	if f.state == Figurita.S.WORK:
		return
	release(f)
	var job := find_job(f)
	if job.is_empty() or f.pos.distance_to(job_target(f, job)) > float(job["reach"]) + 1.5:
		release(f)
		f.job = {}
		f.say("Nada que hacer aquí")
		return
	f.job = job
	f.start_work(float(job["time"]) * 0.5)


## Una figurita no puede llegar (la valla la frena): el objetivo queda vedado 8 s para todos y se
## busca otra cosa. Así nadie se queda empujando la valla para siempre.
var _blocked := {}  # key -> momento (reloj de juego) en que se puede volver a intentar
var _clock := 0.0

func give_up(f: Figurita) -> void:
	var key: String = f.job.get("key", "")
	if key != "":
		_blocked[key] = _clock + 8.0
	release(f)
	f.say("No llego…", 1.0)


func _reserve(f: Figurita, job: Dictionary) -> Dictionary:
	_reserved[job["key"]] = f
	return job


func _is_reserved(key: String) -> bool:
	if _blocked.has(key):
		if _clock < float(_blocked[key]):
			return true
		_blocked.erase(key)
	if not _reserved.has(key):
		return false
	var f: Variant = _reserved[key]
	if not is_instance_valid(f):
		_reserved.erase(key)
		return false
	return (f as Figurita).job.get("key", "") == key


func release(f: Figurita) -> void:
	var key: String = f.job.get("key", "")
	if key != "" and _reserved.get(key) == f:
		_reserved.erase(key)


# ------------------------------------------------------------------ consultas del parque
func pen_center(pen: Pen = null) -> Vector3:
	return (pen if pen else pens[0]).center()


func random_pen_point(pen: Pen = null) -> Vector3:
	return (pen if pen else pens[0]).random_point(_rng)


func random_map_point() -> Vector3:
	return Vector3(_rng.randf_range(4, W - 6), 0, _rng.randf_range(23, D - 4))


func tourist_point() -> Vector3:
	var pts := [Vector3(3, 0, 27), Vector3(20, 0, 27), Vector3(30, 0, 27), Vector3(44, 0, 27),
		Vector3(31, 0, 38), Vector3(13.5, 0, 29.6), Vector3(14.5, 0, 29.4),
		Vector3(12, 0, 22.4), Vector3(16, 0, 22.4), Vector3(19.5, 0, 22.4),  # miradores junto a los corrales
		Vector3(28.5, 0, 20.4), Vector3(32.5, 0, 20.4)]
	return pts[_rng.randi_range(0, pts.size() - 1)] + Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.4, 0.4))


func clamp_to_map(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, 0.5, W - 0.5), 0, clampf(p.z, 0.5, D - 0.5))


func clamp_pen(p: Vector3, pen: Pen = null) -> Vector3:
	return (pen if pen else pens[0]).clamp_in(p)


func humans() -> Array[Figurita]:
	var all: Array[Figurita] = []
	all.append_array(figures)
	all.append_array(tourists)
	return all


func nearest_human(p: Vector3, r: float) -> Figurita:
	var best: Figurita = null
	var bd := r
	for h in humans():
		if not h.is_available():
			continue
		var d := Vector3(h.pos.x, 0, h.pos.z).distance_to(Vector3(p.x, 0, p.z))
		if d < bd:
			bd = d
			best = h
	return best


func knock_near(p: Vector3, r: float, from: Vector3) -> void:
	for h in humans():
		if h.is_available() and Vector3(h.pos.x, 0, h.pos.z).distance_to(Vector3(p.x, 0, p.z)) <= r:
			stats["knocks"] += 1
			sfx("golpe", h.pos, 2.0)
			h.knock(from)
			juice.impact(h.pos, 0.6)


func dino_loose_near(p: Vector3, r: float) -> bool:
	return loose_dino_near(p, r) != null


## El dino suelto (y despierto) más cercano dentro de r, o null.
func loose_dino_near(p: Vector3, r: float) -> DinoAgent:
	return _nearest_dino(p, func(d: DinoAgent) -> bool: return d.is_threat() and p.distance_to(d.pos) < r)


func on_escaped(d: DinoAgent) -> void:
	stats["escapes"] += 1
	sfx("rugido", d.pos, 0.0)
	sfx("publico")
	event("¡%s se escapó! %s" % [d.nombre, "Duérmelo con el dardo y tráelo con la red." if d.net_needs_sleep else "Manda a alguien con la red."])


func on_captured(d: DinoAgent, by: Node3D) -> void:
	stats["captures"] += 1
	stats["cap_" + d.nombre] = int(stats.get("cap_" + d.nombre, 0)) + 1
	sfx("red", d.pos)
	juice.dust(d.pos, 10, 0.9)
	juice.shake(0.3, d.pos)
	sfx("exito")
	var who: String = by.nombre if by is Figurita else "Alguien"
	event("¡%s atrapó a %s con la red!" % [who, d.nombre])


## Grito de slapstick: a veces sale el grito legendario (más grande y más largo).
func scream(f: Figurita) -> void:
	# El director de sonido decide si sale el legendario (1 de cada 15, nunca dos seguidos).
	var legendary := sound.scream(f.pos) if sound and sound.enabled else _rng.randf() < 1.0 / 15.0
	var lb := Label3D.new()
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.outline_size = 18
	lb.pixel_size = 0.008
	lb.font_size = 96 if legendary else 60
	lb.modulate = Color(1.0, 0.95, 0.4) if legendary else Color(1, 1, 1)
	lb.text = "¡AAAAAAAAAAAH!" if legendary else SCREAMS[_rng.randi_range(0, SCREAMS.size() - 1)]
	lb.position = f.pos + Vector3(0, 2.6, 0)
	add_child(lb)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lb, "position", lb.position + Vector3(0, 1.8, 0), 1.6 if legendary else 1.1)
	tw.tween_property(lb, "modulate:a", 0.0, 1.6 if legendary else 1.1).set_delay(0.3)
	tw.chain().tween_callback(lb.queue_free)


func event(msg: String) -> void:
	events.push_front(msg)
	if events.size() > 5:
		events.resize(5)
	if _log:
		_log.text = "\n".join(events)


func figure(n: String) -> Figurita:
	for f in figures:
		if f.nombre == n:
			return f
	return null


# ------------------------------------------------------------------ bucle
func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	_update_debris(delta)
	_clock += delta
	if trouble_enabled:  # cada dino en su corral se inquieta cada tanto
		for d in dinos:
			if not d.in_pen():
				continue
			d.trouble -= delta
			if d.trouble <= 0.0:
				d.trouble = _rng.randf_range(trouble_range.x, trouble_range.y) * (1.3 if d != dino else 1.0)
				d.stress = maxf(d.stress, 90.0)
				event("%s está inquieto: busca la valla más débil." % d.nombre)
	_control_possessed(real_dt)
	if not possessed:
		_pan_camera(real_dt)
	_update_camera(real_dt)
	_ui_layer.visible = not photo.active
	_ui_t -= delta
	if _ui_t <= 0.0:
		_ui_t = 0.2
		_update_ui()


func _control_possessed(real_dt: float) -> void:
	if not possessed:
		return
	var fwd := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		fwd += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		fwd -= 1.0
	var turn := 0.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		turn += 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		turn -= 1.0
	if photo and photo.active:  # mirando por el visor: el jeep sigue de largo y frena solo
		if jeep and possessed.vehicle == jeep:
			jeep.throttle = 0.0
			jeep.steer = 0.0
		possessed.move_input = Vector3.ZERO
		return
	if possessed.vehicle == jeep and jeep:  # al volante: el jeep recibe los mandos
		jeep.throttle = fwd
		jeep.steer = turn
		possessed.move_input = Vector3.ZERO
		return
	if possessed.is_available():
		possessed.heading += turn * 2.6 * real_dt
	possessed.move_input = Vector3(sin(possessed.heading), 0, cos(possessed.heading)) * fwd


func _pan_camera(real_dt: float) -> void:
	var mv := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		mv.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		mv.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		mv.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		mv.x += 1
	if Input.is_key_pressed(KEY_Q):
		_cam_yaw += 1.6 * real_dt
	if Input.is_key_pressed(KEY_E):
		_cam_yaw -= 1.6 * real_dt
	if mv != Vector2.ZERO:
		var right := Vector3(cos(_cam_yaw), 0, -sin(_cam_yaw))
		var back := Vector3(sin(_cam_yaw), 0, cos(_cam_yaw))
		_cam_target += (right * mv.x + back * mv.y).normalized() * _cam_dist * 0.7 * real_dt
		_cam_target = clamp_to_map(_cam_target)


func _update_camera(real_dt: float) -> void:
	var eye: Vector3
	var look: Vector3
	if possessed and possessed.vehicle == jeep and jeep:  # cámara de persecución, más lejos y más alta
		var jb := -jeep.forward()
		eye = jeep.position + jb * 8.5 + Vector3(0, 5.2, 0)
		look = jeep.position + Vector3(0, 1.2, 0) - jb * 7.0
	elif possessed:
		var p := possessed.pos
		var back := -Vector3(sin(possessed.heading), 0, cos(possessed.heading))
		eye = p + back * 4.2 + Vector3(0, 2.9, 0)
		look = p + Vector3(0, 0.9, 0) - back * 3.0
	if possessed:  # que la cámara nunca quede dentro de una loma
		eye.y = maxf(eye.y, maxf(ground_y(eye), ground_y((eye + look) * 0.5)) + 2.2)
	else:
		var off := Vector3(sin(_cam_yaw) * cos(_cam_pitch), sin(_cam_pitch), cos(_cam_yaw) * cos(_cam_pitch))
		eye = _cam_target + off * _cam_dist
		look = _cam_target
	if photo and photo.active:
		photo.apply_camera(_camera)
		_cam_eye = _camera.global_position
		_cam_look = _cam_eye + photo.look_dir()
		return
	_camera.fov = lerpf(_camera.fov, 38.0, 1.0 - exp(-8.0 * real_dt))
	var k := 1.0 - exp(-6.0 * real_dt)
	_cam_eye = _cam_eye.lerp(eye, k)
	_cam_look = _cam_look.lerp(look, k)
	var sh := juice.shake_offset() if juice else Vector3.ZERO
	_camera.look_at_from_position(_cam_eye + sh, _cam_look + sh * 0.5)
	if juice:
		juice.camera_pos = _cam_eye


func possess(f: Figurita) -> void:
	if f == null or f.turista:
		return
	if possessed:
		unpossess()
	possessed = f
	counters["possess"] += 1
	f.possessed = true
	release(f)
	f.job = {}
	if f.state == Figurita.S.WORK:
		f.state = Figurita.S.IDLE
	event("Estás dentro de %s. Espacio: usar %s." % [f.nombre, f.accessory if f.accessory != "" else "las manos"])


func unpossess() -> void:
	if not possessed:
		return
	if possessed.vehicle:
		leave_jeep(possessed)
	possessed.possessed = false
	possessed.move_input = Vector3.ZERO
	possessed.home = possessed.pos
	_cam_target = possessed.pos
	_cam_dist = MIN_DIST
	possessed = null
	counters["unpossess"] += 1


## Sube a la figurita al jeep (parada atrás, lista para sacar fotos).
func board_jeep(f: Figurita) -> void:
	if f == null or jeep == null or jeep.rider != null:
		return
	release(f)
	f.job = {}
	f.order = Vector3.INF
	f.state = Figurita.S.IDLE
	f.vehicle = jeep
	jeep.rider = f
	f.pos = jeep.seat_pos()
	counters["jeep"] = counters.get("jeep", 0) + 1
	sfx("metal", jeep.position, -8.0)
	event("%s se sube al jeep." % f.nombre)


func leave_jeep(f: Figurita) -> void:
	if f == null or f.vehicle == null:
		return
	f.vehicle = null
	if jeep.rider == f:
		jeep.rider = null
	if f.is_available():
		f.pos = jeep.exit_pos()
	f.home = f.pos
	jeep.throttle = 0.0
	jeep.steer = 0.0


## Atajo desde la vista de la maqueta: la figurita va al jeep y tú manejas.
func drive_jeep(f: Figurita) -> void:
	if f == null or jeep == null or not f.is_available():
		return
	if jeep.rider and jeep.rider != f:
		leave_jeep(jeep.rider)
	select(f)
	board_jeep(f)
	possess(f)


func select(f: Figurita) -> void:
	if selected:
		selected.selected = false
	selected = f
	if f:
		f.selected = true


# ------------------------------------------------------------------ entrada
func _unhandled_input(event_in: InputEvent) -> void:
	if event_in is InputEventMouseButton:
		var mb := event_in as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed and not possessed:
				var f := _pick(mb.position)
				set_group([])
				select(f)
				if f:
					holding = f
					f.pickup()
					sfx("ui")
					juice.time_base = 0.25
				elif rts_enabled:  # sobre el pasto: empieza el recuadro de selección
					_box_from = mb.position
					_box_rect.position = mb.position
					_box_rect.size = Vector2.ZERO
					_box_rect.visible = true
			elif not mb.pressed and _box_from != Vector2.INF:
				_finish_box(mb.position)
			elif not mb.pressed and holding:
				holding.drop(holding.pos)
				sfx("caida", holding.pos, -6.0)
				juice.dust(holding.pos, 5, 0.4)
				counters["drag"] += 1
				holding = null
				juice.time_base = 1.0
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			# Arrastrar con el derecho gira la cámara; un clic corto (modo emergencia) es una orden.
			if mb.pressed:
				_rpress = mb.position
				_rmoved = 0.0
			elif rts_enabled and _rmoved < 8.0 and not possessed:
				var gp: Variant = _ground_point(mb.position)
				if gp != null:
					order_group(gp)
			_rotating = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_in()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_out()
	elif event_in is InputEventMouseMotion:
		var mm := event_in as InputEventMouseMotion
		if _rotating:
			_rmoved += mm.relative.length()
		if holding:
			var gp: Variant = _ground_point(mm.position)
			if gp != null:
				holding.pos = clamp_to_map(gp)
		elif _box_from != Vector2.INF:
			_box_rect.position = Vector2(minf(_box_from.x, mm.position.x), minf(_box_from.y, mm.position.y))
			_box_rect.size = (mm.position - _box_from).abs()
		elif _rotating and not possessed:
			_cam_yaw -= mm.relative.x * 0.006
			_cam_pitch = clampf(_cam_pitch + mm.relative.y * 0.004, 0.35, 1.35)
	elif event_in is InputEventKey and event_in.pressed and not event_in.echo:
		var k := event_in as InputEventKey
		match k.keycode:
			KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
				_set_acc(Figurita.ACCESSORIES[k.keycode - KEY_1])
			KEY_0:
				_set_acc("")
			KEY_F:
				if possessed:
					unpossess()
				else:
					possess(selected)
			KEY_TAB:
				album.open(photo.last.get("key", ""))
			KEY_C:
				if possessed:
					photo.open()
			KEY_E:
				if possessed:
					if possessed.vehicle:
						leave_jeep(possessed)
					elif jeep and jeep.can_board(possessed.pos):
						board_jeep(possessed)
			KEY_J:
				if not possessed:
					drive_jeep(selected if selected and not selected.turista else figure("Lila"))
			KEY_ESCAPE:
				if possessed:
					unpossess()
				else:
					pause_menu.open()
			KEY_SPACE:
				if possessed:
					player_action(possessed)


## La rueda es el zoom continuo: al llegar al mínimo con una figurita elegida, te metes en ella.
func zoom_in() -> void:
	if possessed:
		return
	if selected and _cam_dist <= MIN_DIST + 0.01:
		possess(selected)
		return
	_cam_dist = maxf(MIN_DIST, _cam_dist * 0.85)
	if selected:
		_cam_target = _cam_target.lerp(selected.pos, 0.35)


func zoom_out() -> void:
	if possessed:
		unpossess()
		return
	_cam_dist = minf(MAX_DIST, _cam_dist * 1.15)


func _set_acc(a: String) -> void:
	if selected and not selected.turista:
		selected.set_accessory(a)
		counters["acc"] += 1
		if a != "":
			event("%s ahora usa %s." % [selected.nombre, Figurita.ACC_LABELS[a].to_lower()])


func _pick(m: Vector2) -> Figurita:
	var best: Figurita = null
	var bd := 40.0
	for f in figures:
		var p := f.pos + Vector3(0, 0.9, 0)
		if _camera.is_position_behind(p):
			continue
		var d := _camera.unproject_position(p).distance_to(m)
		if d < bd:
			bd = d
			best = f
	return best


func _ground_point(m: Vector2) -> Variant:
	var o := _camera.project_ray_origin(m)
	var dir := _camera.project_ray_normal(m)
	if dir.y > -0.001:
		return null
	return o + dir * (-o.y / dir.y)


# ------------------------------------------------------------------ interfaz
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := _panel(Vector2(16, 16), Vector2(430, 0))
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = ui_title
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UI_COLOR)
	box.add_child(title)
	_status = Label.new()
	box.add_child(_status)
	box.add_child(HSeparator.new())
	_log = Label.new()
	_log.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log.custom_minimum_size = Vector2(400, 0)
	_log.add_theme_color_override("font_color", Color(0.95, 0.92, 0.8))
	box.add_child(_log)

	var bottom := _panel(Vector2(0, 0), Vector2(0, 0))
	bottom.anchor_left = 0.5
	bottom.anchor_right = 0.5
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = -540
	bottom.offset_right = 540
	bottom.offset_top = -96
	bottom.offset_bottom = -16
	layer.add_child(bottom)
	bottom.theme = Demo.ui_theme()
	var vb := VBoxContainer.new()
	bottom.add_child(vb)
	_sel_label = Label.new()
	_sel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_sel_label)
	var hb := HBoxContainer.new()
	vb.add_child(hb)
	var names := ["1 Balde", "2 Red", "3 Llave", "4 Escoba", "5 Dardo"]
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_set_acc.bind(Figurita.ACCESSORIES[i]))
		hb.add_child(b)
	var bp := Button.new()
	bp.text = "Meterse (F)"
	bp.focus_mode = Control.FOCUS_NONE
	bp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bp.pressed.connect(func() -> void:
		if possessed:
			unpossess()
		else:
			possess(selected))
	hb.add_child(bp)
	for extra in [["Jeep (J)", func() -> void:
			if not possessed:
				drive_jeep(selected if selected and not selected.turista else figure("Lila"))],
		["Dinopedia (Tab)", func() -> void: album.open(photo.last.get("key", ""))]]:
		var be := Button.new()
		be.text = extra[0]
		if _jeep_btn == null:
			_jeep_btn = be
		be.focus_mode = Control.FOCUS_NONE
		be.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		be.pressed.connect(extra[1])
		hb.add_child(be)

	_hint = Label.new()
	_hint.anchor_left = 1.0
	_hint.anchor_right = 1.0
	_hint.offset_left = -560
	_hint.offset_right = -16
	_hint.offset_top = 16
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_color_override("font_color", Color(0.1, 0.12, 0.15))
	layer.add_child(_hint)
	_slow_label = Label.new()
	_slow_label.text = "TIEMPO LENTO: suelta la figurita donde quieras"
	_slow_label.anchor_left = 0.5
	_slow_label.anchor_right = 0.5
	_slow_label.offset_left = -220
	_slow_label.offset_right = 220
	_slow_label.offset_top = 20
	_slow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slow_label.add_theme_font_size_override("font_size", 20)
	_slow_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_slow_label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_slow_label.add_theme_constant_override("outline_size", 8)
	_slow_label.visible = false
	layer.add_child(_slow_label)
	_ui_layer = layer
	var photo_layer := CanvasLayer.new()
	photo_layer.layer = 5
	add_child(photo_layer)
	photo = PhotoMode.new()
	photo.world = self
	photo_layer.add_child(photo)
	photo.build_card(photo_layer)
	_box_rect = Panel.new()
	var bs := StyleBoxFlat.new()
	bs.bg_color = Color(1.0, 0.85, 0.2, 0.15)
	bs.border_color = Color(1.0, 0.85, 0.2, 0.9)
	bs.set_border_width_all(2)
	_box_rect.add_theme_stylebox_override("panel", bs)
	_box_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box_rect.visible = false
	layer.add_child(_box_rect)


func _panel(at: Vector2, min_size: Vector2) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = at
	panel.custom_minimum_size = min_size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.08, 0.05, 0.85)
	sb.border_color = UI_COLOR
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


func _update_ui() -> void:
	var broken := 0
	var damaged := 0
	for col in fence:
		if int(fence[col]) <= 0:
			broken += 1
		elif int(fence[col]) < fence_max:
			damaged += 1
	var scared := 0
	for t in tourists:
		if t.scared > 0.0 or t.state == Figurita.S.DOWN:
			scared += 1
	var resting := 0
	for d in _debris:
		if d["rest"]:
			resting += 1
	var lines := PackedStringArray()
	for d in dinos:
		if is_instance_valid(d):
			lines.append("%s: %s%s" % [d.nombre, d.mood(), "" if d.pen == null else " · comedero %s" % ("lleno" if d.pen.feeder_full else "VACÍO")])
	lines.append("Valla: %d rotas · %d dañadas" % [broken, damaged])
	lines.append("Escombros: %d · Turistas asustados: %d/%d" % [resting, scared, tourists.size()])
	_status.text = "\n".join(lines)
	if possessed and possessed.vehicle:
		_sel_label.text = "%s en el jeep — W/S acelerar y frenar · A/D doblar · C: cámara · E: bajarse · rueda abajo: volver" % possessed.nombre
	elif possessed and jeep and jeep.can_board(possessed.pos):
		_sel_label.text = "Dentro de %s — E: subirse al jeep" % possessed.nombre
	elif possessed:
		_sel_label.text = "Dentro de %s (%s) — W/S avanzar · A/D girar · Espacio usar · C: cámara · rueda abajo: volver" % [
			possessed.nombre, Figurita.ACC_LABELS[possessed.accessory]]
	elif selected:
		_sel_label.text = "%s · %s — rueda hacia adelante para meterte" % [selected.nombre, Figurita.ACC_LABELS[selected.accessory]]
	else:
		_sel_label.text = "Haz clic en una figurita para elegirla"
	var rts := "EMERGENCIA · arrastrar en el pasto: elegir varias\nClic derecho en el suelo: mandarlas\n" if rts_enabled else ""
	_hint.text = "" if possessed else rts + "Arrastrar: mover figurita\nWASD: mover cámara · Q/E o clic derecho: girar\nRueda: zoom (hasta meterte en la figurita)\n1-5: accesorio · F: meterse · J: jeep · Tab: Dinopedia · Esc: pausa"
	if night:
		_hint.add_theme_color_override("font_color", Color(0.9, 0.92, 1.0))
	_slow_label.visible = holding != null


## Una figurita que vuela cae al suelo: polvo y un temblorcito.
func land(p: Vector3) -> void:
	sfx("caida", p)
	juice.dust(p, 6, 0.5)
	juice.shake(0.1, p)


## Pisada fuerte del dino corriendo o cargando: un poco de polvo a sus pies.
func kick_dust(p: Vector3) -> void:
	juice.dust(p, 2, 0.35)


## Un turista llegó a la salida (en el demo lo evalúa el día de parque).
func tourist_left(t: Figurita) -> void:
	if park:
		park.tourist_left(t)
	else:
		remove_tourist(t)


func debris_left() -> int:
	var n := 0
	for d in _debris:
		if d["rest"]:
			n += 1
	return n


## Puerta de la caseta de rangers: debajo está el laboratorio secreto.
func lab_door() -> Vector3:
	return Vector3(36.5, 0, 29.2)


## Un dino volvió a su corral arrastrado por el equipo.
func on_returned(d: DinoAgent) -> void:
	sfx("exito", d.pos, -4.0)
	event("%s volvió a su corral." % d.nombre)


## El híbrido quedó encerrado en el laboratorio.
func on_secured(d: DinoAgent) -> void:
	stats["secured"] = int(stats.get("secured", 0)) + 1
	sfx("exito")
	juice.dust(d.pos, 12, 1.0)
	event("¡%s quedó encerrado en el laboratorio!" % d.nombre)


## Ruta simple para las figuritas: si la línea recta cruza un corral, primero van a la esquina de
## afuera que deja el camino más corto (así rodean el corral en vez de quedarse contra la valla).
func route(from: Vector3, to: Vector3) -> Vector3:
	var f2 := Vector2(from.x, from.z)
	var t2 := Vector2(to.x, to.z)
	for pen in pens:
		if pen.contains(from) or pen.contains(to, -0.2):
			continue
		var a := Vector2(pen.x0 + 0.5, pen.z0 + 0.5)
		var b := Vector2(pen.x1 + 0.5, pen.z1 + 0.5)
		# El rectángulo se infla un poco (el radio de la figurita) y los puntos pegados a la valla
		# (columnas a reparar, o la figurita que se desliza contra ella) se miran desde afuera.
		var lo := a - Vector2.ONE * 0.4
		var hi := b + Vector2.ONE * 0.4
		var fp := _push_out(f2, a, b)
		var tp := _push_out(t2, a, b)
		if not _seg_hits_rect(fp, tp, lo, hi):
			continue
		# Camino más corto por las 4 esquinas de afuera (grafo de visibilidad chiquito: 6 nodos).
		var nodes: Array[Vector2] = [fp, Vector2(a.x - 1.0, a.y - 1.0), Vector2(b.x + 1.0, a.y - 1.0),
			Vector2(b.x + 1.0, b.y + 1.0), Vector2(a.x - 1.0, b.y + 1.0), tp]
		var dist: Array[float] = [0.0, INF, INF, INF, INF, INF]
		var first: Array[int] = [-1, -1, -1, -1, -1, -1]
		var done: Array[bool] = [false, false, false, false, false, false]
		for _i in 6:
			var u := -1
			for k in 6:
				if not done[k] and (u < 0 or dist[k] < dist[u]):
					u = k
			if u < 0 or dist[u] == INF:
				break
			done[u] = true
			for v in 6:
				if done[v] or _seg_hits_rect(nodes[u], nodes[v], lo, hi):
					continue
				var nd: float = dist[u] + nodes[u].distance_to(nodes[v])
				if nd < dist[v]:
					dist[v] = nd
					first[v] = v if u == 0 else first[u]
		if first[5] > 0 and first[5] < 5:
			var c := nodes[first[5]]
			return Vector3(c.x, 0, c.y)
	return to


## ¿El segmento p-q pasa por el interior del rectángulo [lo, hi]? (recorte de Liang-Barsky)
static func _seg_hits_rect(p: Vector2, q: Vector2, lo: Vector2, hi: Vector2) -> bool:
	var d := q - p
	var t0 := 0.0
	var t1 := 1.0
	for i in 2:
		var pi: float = p[i]
		var di: float = d[i]
		if absf(di) < 0.00001:
			if pi < lo[i] or pi > hi[i]:
				return false
		else:
			var ta: float = (lo[i] - pi) / di
			var tb: float = (hi[i] - pi) / di
			if ta > tb:
				var tmp := ta
				ta = tb
				tb = tmp
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				return false
	return true


## Un punto pegado al borde de un corral (por afuera) se corre 0.7 m hacia afuera.
static func _push_out(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	const E := 0.7
	if p.x < a.x - E or p.x > b.x + E or p.y < a.y - E or p.y > b.y + E:
		return p
	var q := p
	var dl := absf(p.x - a.x)
	var dr := absf(p.x - b.x)
	var dt := absf(p.y - a.y)
	var db := absf(p.y - b.y)
	var m := minf(minf(dl, dr), minf(dt, db))
	if m == dl:
		q.x = a.x - E
	elif m == dr:
		q.x = b.x + E
	elif m == dt:
		q.y = a.y - E
	else:
		q.y = b.y + E
	return q


# ------------------------------------------------------------------ modo emergencia (RTS)
## Elige a varias figuritas del equipo a la vez (el recuadro). Vacío = no hay grupo.
func set_group(list: Array) -> void:
	for f in group:
		if is_instance_valid(f):
			f.selected = false
	group.clear()
	for f in list:
		if f is Figurita and not f.turista:
			group.append(f)
			f.selected = true
	if group.size() == 1:
		select(group[0])


func _finish_box(at: Vector2) -> void:
	var r := Rect2(_box_from, Vector2.ZERO).expand(at)
	_box_from = Vector2.INF
	_box_rect.visible = false
	if r.size.length() < 8.0:
		return
	var picked: Array[Figurita] = []
	for f in figures:
		var p := f.pos + Vector3(0, 0.6, 0)
		if not _camera.is_position_behind(p) and r.has_point(_camera.unproject_position(p)):
			picked.append(f)
	set_group(picked)
	if not picked.is_empty():
		counters["box"] += 1
		sfx("ui")
		event("Elegiste a %d: clic derecho en el suelo para mandarlos." % picked.size())


## Manda al grupo (o a la figurita elegida) a un punto, en formación para que no se amontonen.
func order_group(p: Vector3) -> void:
	var list: Array[Figurita] = []
	for f in group:
		if is_instance_valid(f):
			list.append(f)
	if list.is_empty() and selected:
		list.append(selected)
	if list.is_empty():
		return
	var cols := ceili(sqrt(float(list.size())))
	for i in list.size():
		var off := Vector3((i % cols - (cols - 1) * 0.5) * 1.1, 0, (i / cols - (ceili(float(list.size()) / cols) - 1) * 0.5) * 1.1)
		var f := list[i]
		if f.possessed or f.state == Figurita.S.HELD:
			continue
		f.order = clamp_to_map(p + off)
		f.stuck = 0.0
		f.say("¡Voy!", 1.0)
	counters["order"] += 1
	sfx("ui")
	_order_marker(p)


func _order_marker(p: Vector3) -> void:
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.7
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.2)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mat
	ring.position = Vector3(p.x, 0.08, p.z)
	add_child(ring)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * 1.8, 0.6)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.6)
	tw.chain().tween_callback(ring.queue_free)


# ------------------------------------------------------------------ la caseta de los rangers y la noche
## La caseta (encima del laboratorio secreto). De noche, la puerta del sótano brilla verde.
func _build_hut() -> void:
	# La caseta es parte del terreno (vóxeles 34..38 × 30..33, puerta en x=36). Acá: cartel y, de noche,
	# la puerta que brilla verde porque el laboratorio secreto está abajo.
	var sign := Label3D.new()
	sign.text = "RANGERS"
	sign.font_size = 64
	sign.pixel_size = 0.006
	sign.outline_size = 10
	sign.modulate = Color(1.0, 0.92, 0.65)
	sign.position = Vector3(36.5, 2.5, 29.96)
	sign.rotation.y = PI
	add_child(sign)
	if not night:
		return
	var door := _hut_box(Vector3(0.96, 1.96, 0.05), Vector3(36.5, 0.98, 30.45), Color(0.3, 1.0, 0.45))
	var mat := door.material_override as StandardMaterial3D
	mat.emission_enabled = true
	mat.emission = Color(0.3, 1.0, 0.45)
	mat.emission_energy_multiplier = 2.2
	var gl := OmniLight3D.new()
	gl.light_color = Color(0.35, 1.0, 0.5)
	gl.light_energy = 2.5
	gl.omni_range = 7.0
	gl.position = Vector3(36.5, 1.2, 29.0)
	add_child(gl)


func _hut_box(size: Vector3, at: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mi.material_override = mat
	mi.position = at
	add_child(mi)
	return mi


## Noche: cielo oscuro, luz de luna y faroles amarillos por los caminos.
func _apply_night(env: Environment, sun: DirectionalLight3D) -> void:
	env.background_color = Color(0.05, 0.07, 0.15)
	env.ambient_light_color = Color(0.35, 0.42, 0.65)
	env.ambient_light_energy = 0.45
	sun.light_color = Color(0.6, 0.7, 1.0)
	sun.light_energy = 0.35
	for p in [Vector3(12, 0, 24), Vector3(24, 0, 24.5), Vector3(36, 0, 22), Vector3(44, 0, 30),
			Vector3(8, 0, 36), Vector3(22, 0, 38), Vector3(34, 0, 42)]:
		var post := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.08
		cm.height = 2.4
		post.mesh = cm
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color(0.15, 0.15, 0.17)
		post.material_override = pm
		post.position = p + Vector3(0, 1.2, 0)
		add_child(post)
		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.4
		bulb.mesh = sm
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(1.0, 0.85, 0.45)
		bmat.emission_enabled = true
		bmat.emission = Color(1.0, 0.8, 0.4)
		bmat.emission_energy_multiplier = 3.0
		bulb.material_override = bmat
		bulb.position = p + Vector3(0, 2.5, 0)
		add_child(bulb)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.82, 0.5)
		l.light_energy = 1.8
		l.omni_range = 8.0
		l.position = p + Vector3(0, 2.3, 0)
		add_child(l)


func _any_netable() -> bool:
	for d in dinos:
		if is_instance_valid(d) and d.can_net():
			return true
	return false
