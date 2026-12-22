class_name Jeep
extends Node3D
## Jeep de safari voxel, del tamaño de un auto de colección al lado de las figuritas 1/64.
## Lleva a una figurita parada atrás (la fotógrafa). W/S: acelerar y frenar, A/D: doblar.
## Choca con las vallas (sondas en las cuatro esquinas) y aparta a la gente que tiene adelante.

const V := 0.14            # tamaño de cada voxel
const MAX_SPEED := 9.0
const REVERSE := 3.5
const ACCEL := 6.5
const BRAKE := 14.0
const DRAG := 3.0
const STEER := 1.8
const HALF := Vector2(0.95, 2.0)   # medio ancho, medio largo
const SEAT := Vector3(0, 0.72, -1.15)  # dónde va parada la figurita (local)
const BOARD_DIST := 3.2

var world: Node
var net := false           # lo mueve otro juego (sala compartida)
var heading := 0.0
var speed := 0.0
var throttle := 0.0
var steer := 0.0
var rider: Figurita
var bumps := 0
var distance := 0.0
var _body: Node3D
var _wheels: Array[Node3D] = []
var _spin := 0.0
var _bump_cd := 0.0


func setup(w: Node, at: Vector3, h: float) -> void:
	world = w
	position = at
	heading = h
	rotation.y = h
	_body = Node3D.new()
	add_child(_body)
	var mi := MeshInstance3D.new()
	mi.mesh = _build_mesh()
	mi.material_override = _material()
	_body.add_child(mi)
	for wz in [-7.5, 8.5]:
		for wx in [-7.0, 6.0]:
			var wheel := Node3D.new()
			wheel.position = Vector3((wx + 0.5) * V, 2.5 * V, wz * V)
			add_child(wheel)
			var wm := MeshInstance3D.new()
			wm.mesh = _wheel_mesh()
			wm.material_override = mi.material_override
			wheel.add_child(wm)
			_wheels.append(wheel)


func forward() -> Vector3:
	return Vector3(sin(heading), 0, cos(heading))


func right() -> Vector3:
	return Vector3(cos(heading), 0, -sin(heading))


func seat_pos() -> Vector3:
	return position + right() * SEAT.x + Vector3(0, SEAT.y, 0) + forward() * SEAT.z


func can_board(p: Vector3) -> bool:
	return rider == null and Vector2(p.x - position.x, p.z - position.z).length() < BOARD_DIST


## Lugar para bajarse: al costado izquierdo, sin meterse en un corral.
func exit_pos() -> Vector3:
	for side in [-1.0, 1.0]:
		var p: Vector3 = position + right() * side * 1.7
		p.y = 0
		if not world.is_inside_pen(p):
			return world.clamp_to_map(p)
	return Vector3(position.x, 0, position.z)


func _process(delta: float) -> void:
	_bump_cd -= delta
	if rider == null:
		throttle = 0.0
		steer = 0.0
	if not net:
		_drive(delta)
	else:
		_push_people()
	# Ruedas que giran, carrocería que rebota un poco y se inclina al frenar o acelerar.
	_spin += speed * delta / (2.5 * V)
	for w in _wheels:
		w.rotation.x = _spin
	var moving := absf(speed) > 0.3
	_body.position.y = (0.012 * sin(Time.get_ticks_msec() * 0.03)) if moving else 0.0
	_body.rotation.x = lerpf(_body.rotation.x, -throttle * 0.03 * signf(speed + 0.01), 1.0 - exp(-6.0 * delta))
	rotation.y = heading
	if rider and is_instance_valid(rider) and not rider.is_available():  # un golpe la tira del jeep
		world.leave_jeep(rider)
	if rider and is_instance_valid(rider):
		rider.pos = seat_pos()
		rider.heading = heading


func _drive(delta: float) -> void:
	if throttle > 0.0:
		speed += (ACCEL * throttle if speed >= 0.0 else BRAKE) * delta
	elif throttle < 0.0:
		speed -= (BRAKE if speed > 0.0 else ACCEL * 0.6) * delta
	else:
		speed = move_toward(speed, 0.0, DRAG * delta)
	speed = clampf(speed, -REVERSE, MAX_SPEED)
	heading += steer * STEER * clampf(speed / 3.0, -1.0, 1.0) * delta
	if absf(speed) < 0.01:
		return
	var step := forward() * speed * delta
	var ok := _collide(step)
	if ok.length() < step.length() * 0.5 and absf(speed) > 1.5:
		_bump()
	position = world.clamp_to_map(position + ok)
	position.y = world.ground_y(position)
	distance += ok.length()
	_push_people()


## Corrige el paso con las vallas probando cada esquina y el centro: gana la corrección más fuerte.
func _collide(step: Vector3) -> Vector3:
	var res := step
	var f := forward()
	var r := right()
	for k in [Vector2(0, 0), Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 0)]:
		var p: Vector3 = position + r * k.x * HALF.x + f * k.y * HALF.y
		p.y = 0
		var d: Vector3 = world.fence_move(p, p + step) - p
		res.x = _limit(res.x, step.x, d.x)
		res.z = _limit(res.z, step.z, d.z)
	return res


## Achica el avance en un eje sin cambiarle el sentido (nunca empuja para atrás).
static func _limit(cur: float, want: float, got: float) -> float:
	if want > 0.0:
		return minf(cur, maxf(got, 0.0))
	if want < 0.0:
		return maxf(cur, minf(got, 0.0))
	return cur


func _bump() -> void:
	speed *= -0.25
	bumps += 1
	if _bump_cd <= 0.0:
		_bump_cd = 0.6
		world.sfx("metal", position, -4.0)
		if world.juice:
			world.juice.shake(0.25)
		if rider:
			rider.say("¡Uy!", 0.8)


## La gente que queda delante del jeep se corre a un costado (y se queja).
func _push_people() -> void:
	if absf(speed) < 1.0:
		return
	var f := forward()
	var r := right()
	for h in world.humans():
		if h == rider or h.net or not h.is_available():  # a la persona de otro la corre su propio juego
			continue
		var rel: Vector3 = h.pos - position
		var along := rel.dot(f)
		var side := rel.dot(r)
		if absf(along) < HALF.y + 0.5 and absf(side) < HALF.x + 0.35:
			var s := 1.0 if side >= 0.0 else -1.0
			h.pos += r * (s * (HALF.x + 0.4) - side)
			h.pos.y = world.ground_y(h.pos)
			h.say("¡Ey, cuidado!", 1.0)


# ------------------------------------------------------------------ malla
func _material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.85
	return m


## Coordenadas en voxels: x de -7 a 6 (ancho), y hacia arriba, z de -14 a 13 (adelante = +z).
func _build_mesh() -> ArrayMesh:
	var vox := {}
	var olive := Color(0.45, 0.47, 0.31)
	var olive_d := Color(0.34, 0.36, 0.24)
	var sand := Color(0.80, 0.74, 0.58)
	var dark := Color(0.17, 0.17, 0.16)
	var metal := Color(0.55, 0.55, 0.52)
	var seat := Color(0.42, 0.27, 0.17)
	var F := VoxelMesher
	F.fill(vox, Vector3i(-6, 2, -13), Vector3i(5, 3, 12), dark)            # chasis
	F.fill(vox, Vector3i(-7, 4, -13), Vector3i(6, 6, 12), olive)           # carrocería baja
	F.fill(vox, Vector3i(-7, 5, -13), Vector3i(6, 5, 12), sand)            # franja
	F.fill(vox, Vector3i(-7, 7, 5), Vector3i(6, 7, 12), olive)             # capó
	F.fill(vox, Vector3i(-5, 8, 7), Vector3i(4, 8, 11), olive_d)           # tapa del motor
	F.fill(vox, Vector3i(-7, 7, -13), Vector3i(-7, 8, 4), olive)           # costados de la caja abierta
	F.fill(vox, Vector3i(6, 7, -13), Vector3i(6, 8, 4), olive)
	F.fill(vox, Vector3i(-7, 7, -13), Vector3i(6, 8, -13), olive)          # puerta de atrás
	for x in [-7, 6]:                                                       # marco del parabrisas
		F.fill(vox, Vector3i(x, 8, 4), Vector3i(x, 12, 4), olive_d)
	F.fill(vox, Vector3i(-7, 12, 4), Vector3i(6, 12, 4), olive_d)
	F.fill(vox, Vector3i(-6, 9, 4), Vector3i(5, 11, 4), Color(0.62, 0.72, 0.74))  # vidrio
	for x in [-7, 6]:                                                       # barra antivuelco
		F.fill(vox, Vector3i(x, 9, -6), Vector3i(x, 15, -6), metal)
	F.fill(vox, Vector3i(-7, 15, -6), Vector3i(6, 15, -6), metal)
	F.fill(vox, Vector3i(-7, 15, -12), Vector3i(-7, 15, -6), metal)
	F.fill(vox, Vector3i(6, 15, -12), Vector3i(6, 15, -6), metal)
	F.fill(vox, Vector3i(-7, 9, -12), Vector3i(-7, 14, -12), metal)
	F.fill(vox, Vector3i(6, 9, -12), Vector3i(6, 14, -12), metal)
	F.fill(vox, Vector3i(-5, 7, -2), Vector3i(-1, 8, 1), seat)             # asientos
	F.fill(vox, Vector3i(1, 7, -2), Vector3i(4, 8, 1), seat)
	F.fill(vox, Vector3i(-5, 9, -2), Vector3i(-1, 10, -2), seat)
	F.fill(vox, Vector3i(1, 9, -2), Vector3i(4, 10, -2), seat)
	F.fill(vox, Vector3i(-6, 3, 13), Vector3i(5, 4, 13), dark)             # paragolpes
	F.fill(vox, Vector3i(-5, 6, 13), Vector3i(-4, 6, 13), Color(1.0, 0.93, 0.7))  # faros
	F.fill(vox, Vector3i(3, 6, 13), Vector3i(4, 6, 13), Color(1.0, 0.93, 0.7))
	F.fill(vox, Vector3i(-2, 5, 13), Vector3i(1, 6, 13), olive_d)          # parrilla
	F.fill(vox, Vector3i(-3, 5, -15), Vector3i(2, 10, -14), dark)          # rueda de auxilio
	F.fill(vox, Vector3i(-1, 7, -16), Vector3i(0, 8, -16), metal)
	F.fill(vox, Vector3i(3, 9, -10), Vector3i(4, 10, -8), Color(0.25, 0.25, 0.27))  # caja de la cámara
	return F.voxels(vox, V, Vector3(0, 0, 0))


func _wheel_mesh() -> ArrayMesh:
	var st := VoxelMesher.begin()
	VoxelMesher.box(st, Vector3(-1.5 * V, -2.5 * V, -2.5 * V), Vector3(3 * V, 5 * V, 5 * V), Color(0.13, 0.13, 0.12))
	VoxelMesher.box(st, Vector3(-1.6 * V, -1.0 * V, -1.0 * V), Vector3(3.2 * V, 2 * V, 2 * V), Color(0.6, 0.58, 0.5))
	return VoxelMesher.commit(st)
