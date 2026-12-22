class_name Figurita
extends Node3D
## Figurita de escala 1/64 con base de juguete: ranger (con accesorio intercambiable) o turista.
## Se mueve en "stop-motion" (pose y posición a 8 cuadros por segundo) salvo cuando el jugador
## está metido en ella, cuando vuela por los aires o mientras está en la mano: ahí es fluida.
## La lógica de trabajos vive en la maqueta (`world`); la figurita solo camina, trabaja y reacciona.

const STEP := 0.125
const BASE_H := 0.08  # alto de la base de juguete
const THIGH := 5 * VoxelHuman.V
const SHIN := 6 * VoxelHuman.V
const ACCESSORIES := ["balde", "red", "llave", "escoba", "dardo"]
const ACC_LABELS := {"balde": "Balde (cuidador)", "red": "Red (captura)", "llave": "Llave (mecánico)",
	"escoba": "Escoba (limpieza)", "dardo": "Dardo (tranquilizante)", "": "Sin accesorio"}

enum S { IDLE, WALK, WORK, HELD, FLYING, DOWN }

var world: Node
var nombre := ""
var turista := false
var accessory := ""
var state := S.IDLE
var pos := Vector3.ZERO
var home := Vector3.ZERO
var heading := 0.0
var possessed := false
var selected := false
var job := {}
var target := Vector3.ZERO
var speed := 1.6
var move_input := Vector3.ZERO  # control directo (mundo) cuando el jugador está metido
var scared := 0.0
var stuck := 0.0  # segundos sin poder avanzar (contra la valla)
var fun := 40.0     # turista: diversión 0..100 (feliz si se va con 50 o más)
var stay := 60.0    # turista: segundos que se queda antes de irse
var leaving := false
var exit_point := Vector3.ZERO
var escort: Node3D = null  # dino atrapado que esta figurita arrastra de vuelta (DinoAgent)
var order := Vector3.INF  # orden de movimiento del modo emergencia (RTS)
var kid := false   # turista chico (la excursión): más chiquito, se divierte y se asusta más
var vehicle: Node3D = null  # Jeep en el que va parada (la mueve el jeep)
var net := false   # persona o equipo que mueve otro juego (sala compartida)
var _net_from := Vector3.ZERO
var _net_to := Vector3.ZERO
var _net_h := 0.0
var _net_t := 1.0
var _tag: Label3D
var cower := false # turista escondido (la noche de la emergencia): espera a que lo vaya a buscar alguien del equipo

var _vel := Vector3.ZERO
var _t := 0.0
var _frame := 0
var _timer := 0.0
var _say_t := 0.0
var _scream_cd := 0.0
var _visual: Node3D
var _body: Node3D
var _bones := {}   # nombre de parte -> Node3D (ver VoxelHuman.JOINTS)
var _gait := 0.0
var _last_pos := Vector3.ZERO
var _acc: MeshInstance3D
var _base_mat: StandardMaterial3D
var _label: Label3D
var _anim_clock := 0.0


## look: ver VoxelHuman (VoxelHuman.crew / VoxelHuman.tourist).
func setup(w: Node, n: String, is_tourist: bool, look: Dictionary, p: Vector3) -> void:
	world = w
	nombre = n
	turista = is_tourist
	pos = p
	home = p
	_last_pos = p
	speed = 1.1 if turista else 1.6
	_build(look)
	_visual.position = pos


# ------------------------------------------------------------------ modelo
func _build(look: Dictionary) -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var base := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.34
	cyl.bottom_radius = 0.36
	cyl.height = 0.08
	cyl.radial_segments = 20
	base.mesh = cyl
	_base_mat = StandardMaterial3D.new()
	_base_mat.roughness = 0.35
	base.material_override = _base_mat
	base.position.y = 0.04
	_visual.add_child(base)

	# Cuerpo articulado (ver VoxelHuman): torso con cabeza y brazos; piernas colgando de la raíz.
	_body = Node3D.new()
	_body.position.y = BASE_H
	_visual.add_child(_body)
	for p in VoxelHuman.build(look)["parts"]:
		var node := Node3D.new()
		node.position = p["pos"]
		var parent: Node3D = _body if p["parent"] == "" else _bones[p["parent"]]
		parent.add_child(node)
		if p["mesh"] != null:
			var mi := MeshInstance3D.new()
			mi.mesh = p["mesh"]
			node.add_child(mi)
		_bones[p["name"]] = node
	_acc = MeshInstance3D.new()
	_acc.position = VoxelHuman.HAND_R
	_bones["armLoR"].add_child(_acc)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 56
	_label.outline_size = 14
	_label.pixel_size = 0.006
	_label.position.y = 2.45
	_visual.add_child(_label)


func set_accessory(a: String) -> void:
	if world:
		world.release(self)
	job = {}
	if state == S.WORK:
		state = S.IDLE
	accessory = a
	_acc.mesh = null if a == "" else VoxelMesher.voxels(_acc_voxels(a), 0.07, Vector3(-0.035, 0, -0.035))
	if a != "":
		say(ACC_LABELS[a].get_slice(" ", 0))


static func _acc_voxels(a: String) -> Dictionary:
	var v := {}
	var wood := Color(0.55, 0.36, 0.2)
	match a:
		"balde":
			VoxelMesher.fill(v, Vector3i(-2, -5, -2), Vector3i(1, -2, 1), Color(0.45, 0.58, 0.72))
			VoxelMesher.fill(v, Vector3i(-2, -2, -2), Vector3i(1, -2, 1), Color(0.7, 0.8, 0.9))
			VoxelMesher.fill(v, Vector3i(-2, -1, 0), Vector3i(1, 0, 0), Color(0.3, 0.3, 0.32))
		"red":
			VoxelMesher.fill(v, Vector3i(0, -3, 0), Vector3i(0, 12, 0), wood)
			for x in range(-3, 4):
				for z in range(-3, 4):
					if absi(x) == 3 or absi(z) == 3:
						v[Vector3i(x, 13, z)] = Color(0.2, 0.55, 0.3)
					elif (x + z) % 2 == 0:
						v[Vector3i(x, 13, z)] = Color(0.75, 0.9, 0.7)
		"llave":
			VoxelMesher.fill(v, Vector3i(0, -7, 0), Vector3i(0, 1, 0), Color(0.6, 0.62, 0.66))
			VoxelMesher.fill(v, Vector3i(-2, -9, 0), Vector3i(2, -8, 0), Color(0.7, 0.72, 0.76))
			VoxelMesher.fill(v, Vector3i(-2, -11, 0), Vector3i(-2, -10, 0), Color(0.7, 0.72, 0.76))
			VoxelMesher.fill(v, Vector3i(2, -11, 0), Vector3i(2, -10, 0), Color(0.7, 0.72, 0.76))
		"escoba":
			VoxelMesher.fill(v, Vector3i(0, -4, 0), Vector3i(0, 10, 0), wood)
			VoxelMesher.fill(v, Vector3i(-2, -8, -1), Vector3i(1, -5, 0), Color(0.88, 0.74, 0.32))
		"dardo":  # rifle de dardos: el caño sigue la dirección del brazo (hacia -y desde la mano)
			var metal := Color(0.28, 0.3, 0.33)
			VoxelMesher.fill(v, Vector3i(0, -1, 0), Vector3i(0, 4, 1), wood)          # culata
			VoxelMesher.fill(v, Vector3i(0, -11, 0), Vector3i(0, -1, 0), metal)       # caño
			VoxelMesher.fill(v, Vector3i(0, -6, -1), Vector3i(0, -3, -1), metal.lightened(0.2))  # cargador
			v[Vector3i(0, -12, 0)] = Color(1.0, 0.55, 0.1)                           # punta naranja
			v[Vector3i(0, -5, 1)] = Color(0.9, 0.9, 0.2)                             # mira
	return v


# ------------------------------------------------------------------ acciones
func pickup() -> void:
	if world:
		world.release(self)
	job = {}
	state = S.HELD
	say("¡Ey!")


func drop(p: Vector3) -> void:
	pos = Vector3(p.x, 0, p.z)
	home = pos
	state = S.IDLE
	_t = STEP


func knock(from: Vector3) -> void:
	if state == S.FLYING or state == S.DOWN or state == S.HELD:
		return
	if world:
		world.release(self)
	job = {}
	var d := pos - from
	d.y = 0
	if d.length() < 0.05:
		d = Vector3(randf() - 0.5, 0, randf() - 0.5)
	_vel = d.normalized() * 4.5 + Vector3.UP * 6.5
	if turista:
		fun = maxf(0.0, fun - 35.0)
	state = S.FLYING
	if world:
		world.scream(self)


func say(text: String, secs := 1.6) -> void:
	_label.text = text
	_say_t = secs


func start_work(seconds: float) -> void:
	state = S.WORK
	_timer = seconds


func is_available() -> bool:
	return state != S.FLYING and state != S.DOWN and state != S.HELD


# ------------------------------------------------------------------ comportamiento
func _process(delta: float) -> void:
	_scream_cd -= delta
	_say_t -= delta
	if _say_t <= 0.0 and _label.text != "":
		_label.text = ""
	if _tag:
		_tag.visible = net or not possessed   # tu propio nombre no te tapa la vista
	if net:
		if vehicle == null:
			_net_follow(delta)
		_animate(delta)
		return
	match state:
		S.FLYING:
			_fly(delta)
		S.DOWN:
			_timer -= delta
			if _timer <= 0.0:
				state = S.IDLE
				say("¡Estoy bien!", 1.0)
		S.HELD:
			pass
		_:
			if vehicle != null:
				state = S.IDLE
			elif possessed:
				_control(delta)
			elif turista:
				_tourist(delta)
			else:
				_think(delta)
	_animate(delta)


## Lo que manda el otro juego: va hacia ahí de a poco, así no salta entre instantáneas.
func net_to(p: Vector3, h: float, st: int) -> void:
	_net_from = pos if pos.distance_to(p) < 8.0 else p
	_net_to = p
	_net_h = h
	_net_t = 0.0
	state = clampi(st, 0, S.size() - 1) as S


func jump_to(p: Vector3) -> void:
	pos = p
	home = p
	_net_from = p
	_net_to = p


func _net_follow(delta: float) -> void:
	_net_t += delta / 0.12
	pos = _net_from.lerp(_net_to, minf(_net_t, 1.0))
	heading = lerp_angle(heading, _net_h, 1.0 - exp(-12.0 * delta))


## Nombre sobre la cabeza (las personas de una sala).
func tag(text: String, col: Color) -> void:
	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.font_size = 48
	_tag.outline_size = 14
	_tag.pixel_size = 0.006
	_tag.text = text
	_tag.modulate = col
	_tag.position.y = 2.3
	_visual.add_child(_tag)
	_label.position.y = 2.75


func _think(delta: float) -> void:
	if state == S.WORK:
		_work(delta)
		return
	if escort != null:  # arrastra al dino atrapado: camina delante tirando de la soga
		if not is_instance_valid(escort) or escort.state != DinoAgent.S.CARRIED and escort.state != DinoAgent.S.NETTED or stuck > 1.0:
			escort = null
			stuck = 0.0
		else:
			var lead: Vector3 = escort.drag_lead()
			if _flat(lead - pos).length() > 0.3:
				_walk(lead, delta, speed * 1.1)
			else:
				_face(escort.pos)
				state = S.IDLE
			return
	if order != Vector3.INF:  # orden del jugador (modo emergencia): primero llegar
		if _flat(order - pos).length() > 0.35 and stuck < 1.5:
			if not job.is_empty():
				world.release(self)
				job = {}
			_walk(order, delta, speed * 1.25)
			return
		order = Vector3.INF
		stuck = 0.0
		home = pos
	if not job.is_empty() and not world.job_valid(self, job):
		world.release(self)
		job = {}
	if job.is_empty():
		job = world.find_job(self)
	if job.is_empty():
		if state != S.WALK and randf() < delta * 0.25:
			target = home + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
		if stuck > 1.0:  # paseo bloqueado por la valla: se queda donde está
			target = pos
			stuck = 0.0
		if _flat(target - pos).length() > 0.2:
			_walk(target, delta, speed * 0.6)
		else:
			state = S.IDLE
		return
	target = world.job_target(self, job)
	if stuck > 1.5:  # la valla no la deja llegar: suelta el trabajo y prueba otro
		stuck = 0.0
		world.give_up(self)
		job = {}
		return
	if _flat(target - pos).length() > float(job["reach"]):
		_walk(target, delta, speed * float(job.get("speed", 1.0)))
	else:
		_face(target)
		start_work(float(job["time"]))


func _work(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		state = S.IDLE
		if not job.is_empty():
			world.finish_job(self, job)
		job = {}


func _control(delta: float) -> void:
	if state == S.WORK:
		_work(delta)
		return
	if move_input.length() > 0.01:
		pos = world.fence_move(pos, world.clamp_to_map(pos + move_input * speed * 1.4 * delta))
		state = S.WALK
	else:
		state = S.IDLE


func _tourist(delta: float) -> void:
	var threat: Node3D = world.loose_dino_near(pos, 8.0)
	if threat:
		var dino_pos: Vector3 = threat.pos
		var away := _flat(pos - dino_pos)
		if away.length() < 0.01:
			away = Vector3(1, 0, 0)
		if _scream_cd <= 0.0:
			world.scream(self)
			_scream_cd = 6.0
		scared = 4.0
		fun = maxf(0.0, fun - (24.0 if kid else 12.0) * delta)
		_walk(pos + away.normalized() * 3.0, delta, 2.4)
		return
	scared -= delta
	if cower:  # escondido: grita cada tanto hasta que llega alguien del equipo a buscarlo
		state = S.IDLE
		for f: Figurita in world.figures:
			if f.is_available() and _flat(f.pos - pos).length() < 2.6:
				cower = false
				leaving = true
				speed = 1.8
				say("¡Gracias, %s!" % f.nombre, 2.0)
				return
		if _scream_cd <= 0.0:
			say("¡Socorro!", 1.5)
			_scream_cd = randf_range(4.0, 7.0)
		return
	if leaving:  # se va a casa por la entrada
		_walk(exit_point, delta, speed * 1.2)
		if (_flat(exit_point - pos).length() < 0.6 or stuck > 3.0) and world.has_method("tourist_left"):
			world.tourist_left(self)
		return
	if _flat(target - pos).length() < 0.3 or target == Vector3.ZERO or stuck > 1.0:
		stuck = 0.0
		target = world.tourist_point()
	_walk(target, delta, speed)


func _fly(delta: float) -> void:
	_vel.y -= 16.0 * delta
	pos += _vel * delta
	pos = world.clamp_to_map(pos) + Vector3(0, pos.y, 0)
	var gy: float = world.ground_y(pos) if world and world.has_method("ground_y") else 0.0
	if pos.y <= gy and _vel.y < 0.0:
		pos.y = gy
		state = S.DOWN
		if world and world.has_method("land"):
			world.land(pos)
		_timer = 2.5
		say("@ @", 2.5)


func _walk(t: Vector3, delta: float, spd: float) -> void:
	if world != null and world.has_method("route"):
		t = world.route(pos, t)
	var d := _flat(t - pos)
	var dist := d.length()
	if dist < 0.001:
		return
	var step := minf(spd * delta, dist)
	var old := pos
	pos = world.fence_move(old, world.clamp_to_map(pos + d / dist * step))
	# Contra la valla se desliza; si casi no avanza, cuenta como atascado (y busca otro camino).
	stuck = stuck + delta if _flat(pos - old).length() < step * 0.3 else 0.0
	heading = atan2(d.x, d.z)
	state = S.WALK


func _face(t: Vector3) -> void:
	var d := _flat(t - pos)
	if d.length() > 0.01:
		heading = atan2(d.x, d.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


# ------------------------------------------------------------------ animación
func _animate(delta: float) -> void:
	var fluid := Demo.smooth_anim or possessed or state == S.FLYING or state == S.HELD
	_t += delta
	if fluid:
		_anim_clock += delta
		_pose(_anim_clock, true)
	elif _t >= STEP:
		_t = fmod(_t, STEP)
		_frame += 1
		_pose(_frame * STEP, false)
	if state == S.FLYING:
		_visual.rotation.x += 13.0 * delta
	var col := Color(0.35, 0.75, 0.35)
	if turista:
		col = Color(0.55, 0.58, 0.65)
	if state == S.WORK:
		col = Color(0.55, 0.95, 0.55)
	if state == S.DOWN:
		col = Color(0.9, 0.3, 0.25)
	if selected:
		col = Color(1.0, 0.85, 0.2)
	if state == S.HELD:
		col = Color(1, 1, 1)
	_base_mat.albedo_color = col


## Punta del accesorio en la mano derecha (de donde sale el dardo), en coordenadas del mundo.
func hand_tip() -> Vector3:
	return _acc.global_transform * Vector3(0, -12 * 0.07, 0)


## Pose del cuerpo articulado. Igual que los dinos: diccionario parte -> rotación, piernas en fase
## opuesta, rodilla que solo se dobla al avanzar y el pie que apoya siempre en la base.
## Rotación X positiva = el miembro va hacia atrás; Z positiva = el brazo izquierdo se abre.
func _pose(time: float, fluid: bool) -> void:
	var odd := _frame % 2 == 1
	var moved := _flat(pos - _last_pos).length()
	_last_pos = pos
	var spd := moved / (get_process_delta_time() if fluid else STEP) if moved > 0.0 else 0.0
	_gait += moved / 1.1
	var p := pos
	var rx := 0.0
	var r := {}
	var grounded := true
	match state:
		S.WALK:
			var run := spd > 1.9 or (turista and scared > 0.0)
			var amp := 0.8 if run else 0.5
			for sd in [["L", 0.0], ["R", 0.5]]:
				var a: float = TAU * (_gait + sd[1])
				r["legUp" + sd[0]] = Vector3(amp * sin(a), 0, 0)
				r["legLo" + sd[0]] = Vector3(0.1 + (1.4 if run else 0.8) * maxf(0.0, -cos(a)), 0, 0)
				r["armUp" + sd[0]] = Vector3(-amp * 0.9 * sin(a), 0, 0)
				r["armLo" + sd[0]] = Vector3(-1.3 if run else -0.3, 0, 0)
			if run:
				r["torso"] = Vector3(0.18, 0, 0)
			if turista and scared > 0.0:  # huye con los brazos arriba, mirando para atrás
				var f := 0.35 * sin(TAU * _gait * 2.0)
				r["armUpL"] = Vector3(-2.8 + f, 0, 0.35)
				r["armUpR"] = Vector3(-2.8 - f, 0, -0.35)
				r["armLoL"] = Vector3(-0.3, 0, 0)
				r["armLoR"] = Vector3(-0.3, 0, 0)
				r["torso"] = Vector3(-0.1, 0, 0)
				r["head"] = Vector3(-0.2, 0.7 * (1.0 if odd else 0.8), 0)
		S.WORK:
			var up: bool = sin(time * 9.0) > 0.0 if fluid else odd
			_work_pose(r, up)
		S.HELD:
			var f := sin(time * 14.0) * 0.4
			r["legUpL"] = Vector3(f, 0, 0.15)
			r["legUpR"] = Vector3(-f, 0, -0.15)
			r["legLoL"] = Vector3(0.6 + f, 0, 0)
			r["legLoR"] = Vector3(0.6 - f, 0, 0)
			r["armUpL"] = Vector3(-2.7 + f, 0, 0.4)
			r["armUpR"] = Vector3(-2.7 - f, 0, -0.4)
			r["head"] = Vector3(0.3, 0, 0)
			p += Vector3(0, 1.2 + sin(time * 3.0) * 0.06, 0)
			grounded = false
		S.FLYING:  # estrella de mar en el aire
			r["armUpL"] = Vector3(-0.3, 0, 2.2)
			r["armUpR"] = Vector3(-0.3, 0, -2.2)
			r["legUpL"] = Vector3(-0.5, 0, 0.5)
			r["legUpR"] = Vector3(0.4, 0, -0.5)
			r["legLoL"] = Vector3(0.9, 0, 0)
			r["head"] = Vector3(-0.4, 0, 0)
			grounded = false
		S.DOWN:  # de espaldas, agitando brazos y piernas
			rx = -PI / 2.0
			p += Vector3(0, 0.15, 0)
			r["armUpL"] = Vector3(-0.4 if odd else -0.9, 0, 0.6)
			r["armUpR"] = Vector3(-0.9 if odd else -0.4, 0, -0.6)
			r["legUpL"] = Vector3(-0.3 if odd else 0.0, 0, 0)
			r["legUpR"] = Vector3(0.0 if odd else -0.3, 0, 0)
			grounded = false
		_:  # quieto: respira y mira alrededor
			var b := sin(time * 2.2)
			r["torso"] = Vector3(0.02 * b, 0, 0)
			r["head"] = Vector3(0.0, 0.5 * sin(time * 0.6 + nombre.length()), 0)
			r["armUpL"] = Vector3(0, 0, 0.08 + 0.03 * b)
			r["armUpR"] = Vector3(0, 0, -0.08 - 0.03 * b)
			r["armLoL"] = Vector3(-0.15, 0, 0)
			r["armLoR"] = Vector3(-0.15, 0, 0)
	for id in _bones:
		_bones[id].rotation = r.get(id, Vector3.ZERO)
	var drop := 0.0
	if grounded:  # baja el cuerpo lo que haga falta para que el pie que apoya toque la base
		var reach := 0.0
		for sd in ["L", "R"]:
			var h: float = r.get("legUp" + sd, Vector3.ZERO).x
			var k: float = r.get("legLo" + sd, Vector3.ZERO).x
			reach = maxf(reach, THIGH * cos(h) + SHIN * cos(h + k))
		drop = THIGH + SHIN - reach
	_body.position.y = BASE_H - drop
	_visual.position = p
	_visual.rotation.y = heading
	if state != S.FLYING:
		_visual.rotation.x = rx


## Trabajo según el accesorio: martillar con la llave, barrer, volcar el balde, revolear la red,
## apuntar el dardo.
func _work_pose(r: Dictionary, up: bool) -> void:
	match accessory:
		"dardo":  # apunta con las dos manos; al disparar, culatazo
			r["armUpR"] = Vector3(-1.35 if up and _timer < 0.25 else -1.55, 0, 0)
			r["armLoR"] = Vector3(-0.05, 0, 0)
			r["armUpL"] = Vector3(-1.45, 0, -0.45)
			r["armLoL"] = Vector3(-0.35, 0, 0)
			r["head"] = Vector3(0.12, -0.1, 0)
			r["torso"] = Vector3(0.05, 0.15, 0)
			r["legUpL"] = Vector3(-0.35, 0, 0)
			r["legLoL"] = Vector3(0.35, 0, 0)
			r["legUpR"] = Vector3(0.25, 0, 0)
		"escoba":
			var s := 0.35 if up else -0.35
			r["torso"] = Vector3(0.25, s, 0)
			r["armUpR"] = Vector3(-0.7, 0, 0)
			r["armUpL"] = Vector3(-1.0, 0, 0.2)
			r["armLoR"] = Vector3(-0.5, 0, 0)
			r["armLoL"] = Vector3(-0.6, 0, 0)
			r["legUpL"] = Vector3(-0.3, 0, 0)
			r["legLoL"] = Vector3(0.4, 0, 0)
		"balde":
			r["torso"] = Vector3(0.15, 0, 0)
			r["head"] = Vector3(0.3, 0, 0)
			r["armUpR"] = Vector3(-1.1 if up else -0.6, 0, 0)
			r["armLoR"] = Vector3(-0.9, 0, 0)
			r["armUpL"] = Vector3(-0.8, 0, 0.1)
			r["armLoL"] = Vector3(-1.2, 0, 0)
		"red":
			r["torso"] = Vector3(0.1, 0.4 if up else -0.3, 0)
			r["armUpR"] = Vector3(-2.8 if up else -0.9, 0, -0.2)
			r["armLoR"] = Vector3(-0.2, 0, 0)
			r["armUpL"] = Vector3(-0.6, 0, 0.3)
			r["legUpL"] = Vector3(-0.5, 0, 0)
			r["legLoL"] = Vector3(0.6, 0, 0)
			r["legUpR"] = Vector3(0.3, 0, 0)
		_:  # llave (o manos vacías): agachado, martillando
			r["torso"] = Vector3(0.3, 0, 0)
			r["head"] = Vector3(0.2, 0, 0)
			r["legUpL"] = Vector3(-0.7, 0, 0)
			r["legLoL"] = Vector3(1.2, 0, 0)
			r["legUpR"] = Vector3(-0.7, 0, 0)
			r["legLoR"] = Vector3(1.2, 0, 0)
			r["armUpR"] = Vector3(-1.6 if up else -0.9, 0, 0)
			r["armLoR"] = Vector3(-0.9 if up else -0.3, 0, 0)
			r["armUpL"] = Vector3(-0.9, 0, 0.15)
			r["armLoL"] = Vector3(-0.7, 0, 0)


## Turista chico (la excursión de la escuela): más bajito y un poco más rápido.
func make_kid() -> void:
	kid = true
	speed = 1.3
	_visual.scale = Vector3.ONE * 0.72
