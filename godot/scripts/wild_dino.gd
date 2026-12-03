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
	var cam := get_viewport().get_camera_3d()
	var far := 0.0
	if cam:
		far = cam.global_position.distance_to(pos)
	visible = far < 130.0
	_move(delta)
	_frame += 1
	_acc += delta
	var every := 1 if far < 45.0 else (3 if far < 90.0 else 6)
	if visible and _frame % every == 0:
		_animate(_acc)
		_acc = 0.0
	_place()


func _move(delta: float) -> void:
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
	var u := 1.0 if act == "dormir" else 0.5
	rig.pose(anim, _clock, _gait, u, int(_clock * 10.0) % 2 == 1, dt)


func _place() -> void:
	_visual.position = pos
	_visual.rotation = Vector3(0, heading, 0)
