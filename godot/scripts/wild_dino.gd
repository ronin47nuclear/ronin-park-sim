class_name WildDino
extends Node3D
## Dino salvaje de la reserva. La manada (Reserve) le dice qué hacer (act) y adónde ir (goal);
## él camina por el terreno (sin cruzar agua honda ni acantilados), mira y elige la animación de
## DinoRig. Los voladores van por el aire. Lejos de la cámara se anima menos (y muy lejos se esconde).

const ANIMS := {"pasear": "walk", "pastar": "eat", "beber": "eat", "descansar": "idle", "dormir": "sleep",
	"huir": "run", "cazar": "run", "llamar": "windup", "volar": "walk", "mareado": "dazed", "rugir": "headbutt",
	"comer": "eat", "cria": "idle", "acechar": "walk", "emboscada": "idle", "buscar": "walk"}

var reserve: Node
var species := "triceratops"
var nombre := ""
var especie := ""
var dex_key := ""
var rare := false            # variante de color rara (vale más en la foto)
var palette := ""            # paleta de colores (se guarda para que la variante rara siga igual)
var baby := false
var rig: DinoRig
var pos := Vector3.ZERO
var heading := 0.0
var anim := "idle"
var act := "pasear"         # lo que está haciendo (lo lee la foto y la Dinopedia)
var goal := Vector3.INF
var speed_mul := 1.0
var timer := 0.0
var herd: Dictionary = {}
var flyer := false
var slot := Vector3.ZERO     # lugar dentro de la manada
var stuck := 0.0
var _visual: Node3D
var _clock := 0.0
var _gait := 0.0
var _last := Vector3.ZERO
var _frame := 0
var _acc := 0.0
var net := false             # lo mueve el juego del anfitrión (sala compartida)
var _net_from := Vector3.ZERO
var _net_goal := Vector3.ZERO
var _net_h := 0.0
var _net_t := 1.0
var push := Vector3.ZERO     # empujón para no encimarse con otro (lo calcula Reserve._separate)
var crowd := 0.0             # segundos que le quedan de "hay alguien en mi lugar"
var looking: Variant = null  # lo que mira (dino, figurita o jeep; null = nada)
var _look_t := 0.0

const NO_LOOK := ["dormir", "pastar", "beber", "comer", "mareado", "rugir", "huir"]
const LOOK_MAX := 0.9        # giro máximo de cuello + cabeza (rad)


func setup(r: Node, sp: String, p: Vector3, genome: Dictionary, is_rare := false, is_baby := false) -> void:
	reserve = r
	species = sp
	dex_key = sp
	rare = is_rare
	baby = is_baby
	especie = String(DinoDNA.SPECIES[sp]["nombre"])
	nombre = especie + (" (variante rara)" if rare else "") + (" (cría)" if baby else "")
	pos = p
	_last = p
	_visual = Node3D.new()
	add_child(_visual)
	rig = DinoRig.new()
	rig.build(genome)
	_visual.add_child(rig)
	flyer = rig.flyer
	if baby:
		_visual.scale = Vector3.ONE * 0.5
		rig.size *= 0.5
	heading = randf() * TAU
	_place()


func _process(delta: float) -> void:
	timer -= delta
	crowd = maxf(0.0, crowd - delta)
	var cam := get_viewport().get_camera_3d()
	var far := 0.0
	if cam:
		far = cam.global_position.distance_to(pos)
	visible = far < 130.0
	if net:
		_net_follow(delta)
	else:
		_move(delta)
	_frame += 1
	_acc += delta
	var every := 1 if far < 45.0 else (3 if far < 90.0 else 6)
	if visible and _frame % every == 0:
		_animate(_acc)
		_acc = 0.0
	_place()


func net_to(p: Vector3, h: float, a: String) -> void:
	_net_from = pos if pos.distance_to(p) < 10.0 else p
	_net_goal = p
	_net_h = h
	_net_t = 0.0
	act = a


func _net_follow(delta: float) -> void:
	_net_t += delta / 0.12
	pos = _net_from.lerp(_net_goal, minf(_net_t, 1.0))
	heading = lerp_angle(heading, _net_h, 1.0 - exp(-10.0 * delta))


## Medio largo y radio del cuerpo visto desde arriba: dos círculos, adelante y atrás.
func body() -> Vector2:
	var s := rig.size
	return Vector2(s.z * 0.25, minf(s.z * 0.5, s.x * 0.5) if flyer else maxf(s.x * 0.5, s.z * 0.16))


## Cuánto se enciman a y b (metros) y hacia dónde hay que correr a `a`. Cero si no se tocan.
static func overlap(a: WildDino, b: WildDino) -> Vector3:
	var dx := a.pos.x - b.pos.x
	var dz := a.pos.z - b.pos.z
	var ba := a.body()
	var bb := b.body()
	var reach := ba.x + ba.y + bb.x + bb.y
	if dx * dx + dz * dz > reach * reach:
		return Vector3.ZERO
	if a.pos.y > b.pos.y + b.rig.size.y or b.pos.y > a.pos.y + a.rig.size.y:
		return Vector3.ZERO  # uno vuela por encima del otro
	var fa := Vector2(sin(a.heading), cos(a.heading)) * ba.x
	var fb := Vector2(sin(b.heading), cos(b.heading)) * bb.x
	var best := 0.0
	var dir := Vector2.ZERO
	for i: float in [-1.0, 1.0]:
		for j: float in [-1.0, 1.0]:
			var v := Vector2(dx, dz) + fa * i - fb * j
			var depth := ba.y + bb.y - v.length()
			if depth > best:
				best = depth
				dir = v
	if best <= 0.0:
		return Vector3.ZERO
	# exactamente en el mismo punto: cada par elige un lado fijo
	dir = dir.normalized() if dir.length() > 0.01 else Vector2.from_angle(float(a.get_instance_id() % 628) * 0.01)
	return Vector3(dir.x, 0, dir.y) * best


func _shove(delta: float) -> void:
	if push == Vector3.ZERO:
		return
	var nxt := pos + push * delta
	if flyer and act == "volar":
		pos = reserve.clamp_flat(nxt)
	elif reserve.can_shove(pos, nxt):
		pos = reserve.clamp_flat(nxt)
		pos.y = reserve.ground(pos)


func _move(delta: float) -> void:
	_shove(delta)
	if goal == Vector3.INF or act in ["dormir", "descansar", "pastar", "beber", "llamar", "mareado", "rugir", "comer", "emboscada"]:
		if flyer and act != "volar":
			pos.y = move_toward(pos.y, reserve.ground(pos), 4.0 * delta)
		return
	var v: Array = Ecology.SPECIES[species]["vel"]
	var spd: float = (v[1] if act in ["huir", "cazar"] else v[0]) * speed_mul * (0.8 if baby else 1.0)
	var to := goal - pos
	to.y = 0
	var dist := to.length()
	if dist < 0.6:
		goal = Vector3.INF
		return
	var step := to / dist * minf(dist, spd * delta)
	var want := heading
	want = atan2(to.x, to.z)
	heading = lerp_angle(heading, want, 1.0 - exp(-5.0 * delta))
	var nxt := pos + step
	if flyer and act == "volar":
		nxt.y = move_toward(pos.y, reserve.ground(nxt) + 9.0, 3.0 * delta)
		pos = reserve.clamp_flat(nxt)
		return
	if reserve.dino_can_walk(self, pos, nxt):
		pos = reserve.clamp_flat(nxt)
		pos.y = reserve.ground(pos)
		stuck = 0.0
	else:
		stuck += delta
		if stuck > 0.8:
			goal = Vector3.INF
			stuck = 0.0


func _animate(dt: float) -> void:
	_clock += dt
	var moved := Vector2(pos.x - _last.x, pos.z - _last.z).length()
	_last = pos
	_gait += moved / maxf(0.3, rig.size.z * 0.55)
	anim = ANIMS.get(act, "idle")
	if anim == "walk" and moved / maxf(dt, 0.0001) > 3.0:
		anim = "run"
	if act == "pasear" and moved < 0.002:
		anim = "idle"
	_look(dt)
	var u := 1.0 if act == "dormir" else 0.5
	rig.pose(anim, _clock, _gait, u, int(_clock * 10.0) % 2 == 1, dt)


## Gira de a poco la cabeza hacia lo que le interesa (si no le queda a la espalda).
func _look(dt: float) -> void:
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.4 + float(get_instance_id() % 20) * 0.01
		looking = null if act in NO_LOOK else reserve.look_target(self)
	var w := 0.0
	if is_instance_valid(looking) and not act in NO_LOOK:
		var at: Vector3 = looking.position if looking is Jeep else looking.pos
		var tall: float = looking.rig.size.y * 0.7 if looking is WildDino else 0.9
		var dx := at.x - pos.x
		var dz := at.z - pos.z
		var yaw := angle_difference(heading, atan2(dx, dz))
		if absf(yaw) < 1.9:
			w = 1.0
			var k := 1.0 - exp(-6.0 * dt)
			var up := at.y + tall - (pos.y + rig.size.y * 0.8)
			rig.look_yaw = lerpf(rig.look_yaw, clampf(yaw, -LOOK_MAX, LOOK_MAX), k)
			rig.look_pitch = lerpf(rig.look_pitch, clampf(-atan2(up, Vector2(dx, dz).length()), -0.45, 0.45), k)
	rig.look_w = move_toward(rig.look_w, w, dt * 2.5)


func _place() -> void:
	_visual.position = pos
	_visual.rotation = Vector3(0, heading, 0)
