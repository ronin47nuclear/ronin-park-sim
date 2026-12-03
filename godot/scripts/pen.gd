class_name Pen
extends RefCounted
## Un corral: rectángulo de columnas de valla (x0..x1, z0..z1, en metros de la maqueta) con su
## comedero. Las columnas viven en el diccionario `fence` de la maqueta; acá está la geometría.

var id := 0
var x0 := 0
var x1 := 0
var z0 := 0
var z1 := 0
var feeder_inside := Vector3.ZERO
var feeder_outside := Vector3.ZERO
var feeder_full := true
var meat: MeshInstance3D
var dino: Node3D      # el dino que vive acá (DinoAgent) o null si está vacío


func _init(i: int, ax: int, bx: int, az: int, bz: int, feeder_z: float) -> void:
	id = i
	x0 = ax
	x1 = bx
	z0 = az
	z1 = bz
	# El comedero está pegado a la valla del este, adentro; se llena desde afuera.
	feeder_inside = Vector3(x1 - 0.9, 0, feeder_z)
	feeder_outside = Vector3(x1 + 1.4, 0, feeder_z)


func center() -> Vector3:
	return Vector3((x0 + x1 + 1) * 0.5, 0, (z0 + z1 + 1) * 0.5)


func random_point(rng: RandomNumberGenerator) -> Vector3:
	return Vector3(rng.randf_range(x0 + 1.6, x1 - 0.6), 0, rng.randf_range(z0 + 1.6, z1 - 0.6))


func clamp_in(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, x0 + 1.4, x1 - 0.4), 0, clampf(p.z, z0 + 1.4, z1 - 0.4))


## ¿Está adentro (del lado de adentro de las líneas de valla)?
func contains(p: Vector3, margin := 0.0) -> bool:
	return p.x > x0 + 0.5 - margin and p.x < x1 + 0.5 + margin and p.z > z0 + 0.5 - margin and p.z < z1 + 0.5 + margin


## Distancia (horizontal) del punto al borde del corral; negativa adentro.
func edge_distance(p: Vector3) -> float:
	var dx := maxf((x0 + 0.5) - p.x, p.x - (x1 + 0.5))
	var dz := maxf((z0 + 0.5) - p.z, p.z - (z1 + 0.5))
	if dx > 0.0 and dz > 0.0:
		return Vector2(dx, dz).length()
	return maxf(dx, dz)


func columns() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in range(x0, x1 + 1):
		for z in range(z0, z1 + 1):
			if x == x0 or x == x1 or z == z0 or z == z1:
				out.append(Vector2i(x, z))
	return out


func has_column(c: Vector2i) -> bool:
	var on_x := c.x == x0 or c.x == x1
	var on_z := c.y == z0 or c.y == z1
	return (on_x and c.y >= z0 and c.y <= z1) or (on_z and c.x >= x0 and c.x <= x1)


func is_corner(c: Vector2i) -> bool:
	return (c.x == x0 or c.x == x1) and (c.y == z0 or c.y == z1)


func normal(c: Vector2i) -> Vector3:
	if c.x == x0:
		return Vector3(-1, 0, 0)
	if c.x == x1:
		return Vector3(1, 0, 0)
	if c.y == z0:
		return Vector3(0, 0, -1)
	return Vector3(0, 0, 1)
