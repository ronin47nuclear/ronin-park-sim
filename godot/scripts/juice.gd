class_name Juice
extends Node3D
## "Jugo" de los impactos, al estilo juguete: nubes de polvo de cubitos que se inflan y se achican
## (sin transparencias, baratas en PCs modestas), astillas que saltan y desaparecen, una pausa
## breve al golpear (hit-stop) y temblor de cámara que se apaga solo.
##
## Uso: juice.impact(pos, fuerza) para todo junto; o dust(), splinters(), hit_stop(), shake().
## La escala de tiempo base (lenta cuando tienes una figurita en la mano) se fija con time_base.

const MAX_PARTS := 160          # tope de partículas vivas (las más viejas se reciclan)
const DUST_COLOR := Color(0.78, 0.72, 0.6)
const WOOD := Color(0.6, 0.42, 0.24)

var fixed_time := false         # sala compartida: el tiempo no se frena para nadie
var time_base := 1.0            # escala de tiempo sin hit-stop
var enabled := true
var camera_pos := Vector3.ZERO  # para que el temblor dependa de la distancia al golpe

var _parts: Array[Dictionary] = []
var _pool: Array[MeshInstance3D] = []
var _cube: BoxMesh
var _stick: BoxMesh
var _pixel: BoxMesh
var _mats := {}
var _stop := 0.0                # segundos reales de pausa que quedan
var _trauma := 0.0              # 0..1, el temblor es trauma²
var _t := 0.0
var _noise := FastNoiseLite.new()
var hitstops := 0               # contadores (las pruebas los miran)
var puffs := 0


func _ready() -> void:
	_cube = BoxMesh.new()
	_cube.size = Vector3.ONE * 0.2
	_stick = BoxMesh.new()
	_stick.size = Vector3(0.06, 0.06, 0.28)
	_pixel = BoxMesh.new()
	_pixel.size = Vector3.ONE * 0.11
	_noise.frequency = 2.2


## Golpe completo: polvo, astillas (si es madera), pausa y temblor según la fuerza (0..1).
func impact(at: Vector3, strength := 0.5, wood := false) -> void:
	if not enabled:
		return
	dust(at, int(4 + 8 * strength), 0.5 + 0.6 * strength)
	if wood:
		splinters(at + Vector3(0, 0.6, 0), int(4 + 10 * strength))
	hit_stop(0.03 + 0.09 * strength)
	shake(0.18 + 0.5 * strength, at)


## Nube de polvo: cubitos que salen hacia afuera y arriba, se inflan y se achican hasta cero.
func dust(at: Vector3, count := 6, size := 0.6, c := DUST_COLOR) -> void:
	if not enabled:
		return
	puffs += 1
	for i in count:
		var a := TAU * (float(i) + randf() * 0.6) / count
		var v := Vector3(cos(a), 0, sin(a)) * randf_range(0.8, 2.0) * size + Vector3(0, randf_range(0.4, 1.4), 0)
		var p := at + Vector3(cos(a), 0.05, sin(a)) * 0.2
		_spawn(_cube, _mat(c.lerp(Color.WHITE, randf() * 0.15)), p, v, 0.0, randf_range(0.45, 0.8),
			size * randf_range(0.9, 1.7), true)


## Explosión de píxeles (una figurita atrapada): cubitos de colores que saltan, giran y caen
## hasta floor_y (el suelo de ese lugar). Sin sangre: se deshace como un juguete de bloques.
func pixels(at: Vector3, colors: Array, count := 40, floor_y := 0.0) -> void:
	if not enabled:
		return
	for i in count:
		var v := Vector3(randf_range(-3.0, 3.0), randf_range(2.0, 7.0), randf_range(-3.0, 3.0))
		var c: Color = colors[i % colors.size()]
		_spawn(_pixel, _mat(c.lerp(Color.WHITE, randf() * 0.1)), at + Vector3(0, randf_range(0.2, 1.4), 0), v, 14.0,
			randf_range(1.2, 2.0), 1.0, false)
		_parts[-1]["floor"] = floor_y + 0.05


## Astillas de madera: palitos que giran, caen con gravedad y desaparecen al tocar el suelo.
func splinters(at: Vector3, count := 8, c := WOOD) -> void:
	if not enabled:
		return
	for i in count:
		var v := Vector3(randf_range(-3.5, 3.5), randf_range(2.5, 6.5), randf_range(-3.5, 3.5))
		_spawn(_stick, _mat(c.darkened(randf() * 0.25)), at, v, 16.0, randf_range(0.8, 1.4), 1.0, false)


## Pausa breve: el mundo casi se congela unos centésimos (en tiempo real), después sigue.
func hit_stop(secs: float) -> void:
	if not enabled:
		return
	hitstops += 1
	_stop = maxf(_stop, secs)


## Temblor de cámara; si se da un punto, pesa menos cuanto más lejos está la cámara.
func shake(amount: float, at: Variant = null) -> void:
	if not enabled:
		return
	var k := 1.0
	if at is Vector3:
		k = clampf(28.0 / maxf(8.0, camera_pos.distance_to(at)), 0.25, 1.0)
	_trauma = clampf(_trauma + amount * k, 0.0, 1.0)


## Desplazamiento de cámara de este cuadro (sumar al ojo y al punto de mira).
func shake_offset() -> Vector3:
	var s := _trauma * _trauma * 0.45
	return Vector3(_noise.get_noise_2d(_t * 40.0, 0.0), _noise.get_noise_2d(0.0, _t * 40.0),
		_noise.get_noise_2d(_t * 40.0, 50.0)) * s


func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.0001)
	_t += real_dt
	_trauma = maxf(0.0, _trauma - real_dt * 1.6)
	if _stop > 0.0:
		_stop -= real_dt
		Engine.time_scale = time_base * 0.05
	else:
		Engine.time_scale = time_base
	if fixed_time:
		Engine.time_scale = 1.0
	var i := 0
	while i < _parts.size():
		var p: Dictionary = _parts[i]
		var mi: MeshInstance3D = p["n"]
		p["age"] += delta
		var u: float = p["age"] / p["life"]
		if u >= 1.0 or (not p["puff"] and mi.position.y < float(p.get("floor", 0.03)) and p["v"].y < 0.0):
			_recycle(mi)
			_parts.remove_at(i)
			continue
		var v: Vector3 = p["v"]
		v.y -= p["g"] * delta
		if p["puff"]:
			v *= exp(-3.5 * delta)  # el polvo frena en el aire
			mi.scale = Vector3.ONE * p["s"] * sin(PI * minf(1.0, u * 1.15)) + Vector3.ONE * 0.001
		else:
			mi.rotation += Vector3(11, 7, 5) * delta
		mi.position += v * delta
		p["v"] = v
		i += 1


func _spawn(mesh: Mesh, mat: Material, at: Vector3, v: Vector3, g: float, life: float, s: float, puff: bool) -> void:
	if _parts.size() >= MAX_PARTS:
		var old: Dictionary = _parts.pop_front()
		_recycle(old["n"])
	var mi: MeshInstance3D = _pool.pop_back() if not _pool.is_empty() else MeshInstance3D.new()
	if mi.get_parent() == null:
		add_child(mi)
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, 0) if not puff else Vector3(0, randf() * TAU, 0)
	mi.scale = Vector3.ONE * (0.001 if puff else 1.0)
	mi.visible = true
	_parts.append({"n": mi, "v": v, "g": g, "age": 0.0, "life": life, "s": s, "puff": puff})


func _recycle(mi: MeshInstance3D) -> void:
	mi.visible = false
	_pool.append(mi)


func _mat(c: Color) -> StandardMaterial3D:
	var key := c.to_html(false).left(5)  # agrupa colores parecidos: pocos materiales
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		_mats[key] = m
	return _mats[key]


func live_parts() -> int:
	return _parts.size()
