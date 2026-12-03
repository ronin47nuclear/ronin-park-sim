class_name VoxelHuman
extends RefCounted
## Humanos voxel modulares (figuritas 1/64). Un "look" es un Dictionary con una opción por ranura
## (pelo, sombrero, camisa, encima, pantalón, calzado, extras) y un color por ranura, como un
## creador de personajes. El cuerpo sale en partes rígidas articuladas: torso (raíz, en la cadera),
## cabeza, brazo y antebrazo de cada lado, muslo y pierna de cada lado.
##
## Grilla: x = izquierda de la figura, y = arriba, z = adelante. Voxel de 0,07 m: mide ~1,8 m.

const V := 0.07
const CENTER := Vector3(0.5, 0.0, 0.5)
## Pivotes (esquinas de voxel) y padre de cada parte. Las piernas cuelgan de la raíz, no del torso.
const JOINTS := {
	"torso": [Vector3(0.5, 11, 0.5), ""],
	"head": [Vector3(0.5, 19, 0.5), "torso"],
	"armUpL": [Vector3(4, 19, 0), "torso"], "armLoL": [Vector3(4, 14, 0), "armUpL"],
	"armUpR": [Vector3(-3, 19, 0), "torso"], "armLoR": [Vector3(-3, 14, 0), "armUpR"],
	"legUpL": [Vector3(2, 11, 0), ""], "legLoL": [Vector3(2, 6, 0), "legUpL"],
	"legUpR": [Vector3(-1, 11, 0), ""], "legLoR": [Vector3(-1, 6, 0), "legUpR"],
}
const ORDER := ["torso", "head", "armUpL", "armLoL", "armUpR", "armLoR", "legUpL", "legLoL", "legUpR", "legLoR"]
## La mano derecha (donde va el accesorio) respecto del antebrazo derecho.
const HAND_R := Vector3(0, -5.5 * V, 0)

const SKINS := [Color(0.98, 0.82, 0.68), Color(0.93, 0.72, 0.55), Color(0.80, 0.58, 0.40),
	Color(0.62, 0.42, 0.27), Color(0.45, 0.29, 0.18), Color(0.33, 0.21, 0.13)]
const HAIRS := [Color(0.1, 0.08, 0.07), Color(0.32, 0.2, 0.12), Color(0.55, 0.35, 0.18),
	Color(0.85, 0.68, 0.32), Color(0.72, 0.3, 0.12), Color(0.7, 0.7, 0.72)]
const OPTIONS := {
	"pelo": ["corto", "largo", "cola", "rulos", "rapado", "calvo"],
	"sombrero": ["ninguno", "safari", "casco", "gorra", "sol"],
	"camisa": ["manga_larga", "manga_corta", "hawaiana", "abrigo"],
	"encima": ["nada", "chaleco", "arnes", "overol", "mochila"],
	"pantalon": ["largo", "corto", "falda"],
	"calzado": ["botas", "zapatillas", "sandalias"],
}

var vox := {}    # Vector3i -> Color
var part := {}   # Vector3i -> nombre de parte
var cur := "torso"
var look := {}


## Devuelve {parts: [{name, parent, pos (relativa al padre), mesh}], height}.
static func build(l: Dictionary) -> Dictionary:
	var h := VoxelHuman.new()
	h.look = l
	h._draw()
	return h._meshes()


## Personal del parque con su uniforme según el oficio.
static func crew(role: String, skin: int, hair: String, hair_col: int) -> Dictionary:
	var l := {"piel": SKINS[skin], "pelo": hair, "pelo_col": HAIRS[hair_col], "sombrero": "safari",
		"sombrero_col": Color(0.78, 0.68, 0.45), "camisa": "manga_larga", "camisa_col": Color(0.74, 0.66, 0.44),
		"encima": "nada", "encima_col": Color(0.55, 0.3, 0.15), "pantalon": "largo",
		"pantalon_col": Color(0.36, 0.4, 0.26), "calzado": "botas", "calzado_col": Color(0.36, 0.22, 0.12),
		"placa": true, "barba": false, "lentes": false}
	match role:
		"cuidador":
			l["encima"] = "arnes"
		"mecanico":
			l["sombrero"] = "casco"
			l["sombrero_col"] = Color(0.98, 0.8, 0.12)
			l["encima"] = "chaleco"
			l["encima_col"] = Color(1.0, 0.45, 0.08)
			l["pantalon_col"] = Color(0.22, 0.32, 0.55)
		"captura":
			l["encima"] = "mochila"
			l["encima_col"] = Color(0.3, 0.36, 0.22)
			l["camisa_col"] = Color(0.42, 0.52, 0.3)
		"limpieza":
			l["sombrero"] = "gorra"
			l["sombrero_col"] = Color(0.2, 0.55, 0.75)
			l["encima"] = "overol"
			l["encima_col"] = Color(0.35, 0.68, 0.85)
			l["camisa"] = "manga_corta"
			l["camisa_col"] = Color(0.92, 0.92, 0.88)
			l["calzado"] = "zapatillas"
			l["calzado_col"] = Color(0.85, 0.25, 0.2)
			l["placa"] = false
		"guardaparque":  # sombrero de ala ancha verde, camisa caqui, chaleco oscuro
			l["sombrero"] = "sol"
			l["sombrero_col"] = Color(0.3, 0.42, 0.25)
			l["encima"] = "chaleco"
			l["encima_col"] = Color(0.24, 0.3, 0.2)
			l["camisa_col"] = Color(0.8, 0.72, 0.5)
			l["pantalon_col"] = Color(0.3, 0.3, 0.24)
	return l


## Turista al azar: camisas de colores, short o falda, cámara, sombrero de sol o gorra.
static func tourist(rng: RandomNumberGenerator) -> Dictionary:
	var bright := [Color(0.92, 0.25, 0.32), Color(0.25, 0.55, 0.95), Color(0.98, 0.82, 0.2),
		Color(0.62, 0.32, 0.82), Color(0.2, 0.75, 0.6), Color(0.98, 0.55, 0.2), Color(0.92, 0.4, 0.7)]
	var pants := [Color(0.85, 0.8, 0.65), Color(0.3, 0.42, 0.62), Color(0.22, 0.22, 0.25), Color(0.55, 0.62, 0.4)]
	var pick := func(a: Array): return a[rng.randi() % a.size()]
	var l := {"piel": pick.call(SKINS), "pelo": pick.call(["corto", "largo", "cola", "rulos", "rapado", "calvo"]),
		"pelo_col": pick.call(HAIRS), "sombrero": pick.call(["ninguno", "ninguno", "gorra", "sol"]),
		"sombrero_col": pick.call(bright), "camisa": pick.call(["manga_corta", "hawaiana", "hawaiana", "abrigo"]),
		"camisa_col": pick.call(bright), "encima": pick.call(["nada", "nada", "mochila"]),
		"encima_col": pick.call(pants), "pantalon": pick.call(["corto", "corto", "largo", "falda"]),
		"pantalon_col": pick.call(pants), "calzado": pick.call(["zapatillas", "sandalias"]),
		"calzado_col": pick.call(bright), "placa": false, "barba": rng.randf() < 0.2,
		"lentes": rng.randf() < 0.4, "camara": rng.randf() < 0.6}
	return l


# ------------------------------------------------------------------ dibujo
func _c(key: String, def := Color.MAGENTA) -> Color:
	return look.get(key, def)


func put(p: Vector3i, c: Color) -> void:
	vox[p] = c
	part[p] = cur


func fill(a: Vector3i, b: Vector3i, c: Color) -> void:
	for x in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
		for y in range(mini(a.y, b.y), maxi(a.y, b.y) + 1):
			for z in range(mini(a.z, b.z), maxi(a.z, b.z) + 1):
				put(Vector3i(x, y, z), c)


func _draw() -> void:
	var skin := _c("piel", SKINS[1])
	var shirt := _c("camisa_col")
	var pants := _c("pantalon_col")
	var shoes := _c("calzado_col")
	var sleeves_long: bool = look.get("camisa") in ["manga_larga", "abrigo"]
	# --- torso (raíz): pelvis, cinturón, pecho
	cur = "torso"
	fill(Vector3i(-2, 11, -1), Vector3i(2, 11, 1), pants)
	fill(Vector3i(-2, 12, -1), Vector3i(2, 18, 1), shirt)
	if look.get("camisa") == "hawaiana":
		for p in vox.keys():
			if part[p] == "torso" and p.y >= 12 and _hash(p) % 5 == 0:
				vox[p] = shirt.lightened(0.55)
	if look.get("camisa") == "abrigo":  # abrigo largo: tapa la pelvis y cae por delante
		fill(Vector3i(-2, 10, -1), Vector3i(2, 11, 1), shirt.darkened(0.08))
		fill(Vector3i(0, 11, 1), Vector3i(0, 18, 1), shirt.darkened(0.25))
	else:
		fill(Vector3i(-2, 12, -1), Vector3i(2, 12, 1), Color(0.25, 0.18, 0.12))  # cinturón
		put(Vector3i(0, 12, 1), Color(0.85, 0.75, 0.3))
	put(Vector3i(0, 18, 1), skin)  # cuello en V
	if look.get("camisa") == "manga_larga":
		for y in range(13, 18, 2):
			put(Vector3i(0, y, 1), shirt.darkened(0.3))  # botones
		put(Vector3i(-2, 16, 1), shirt.darkened(0.15))  # bolsillos
		put(Vector3i(2, 16, 1), shirt.darkened(0.15))
	match look.get("encima", "nada"):
		"chaleco":
			var vc := _c("encima_col")
			for y in range(13, 18):
				for x in [-2, -1, 1, 2]:
					put(Vector3i(x, y, 1), vc)
				for x in range(-2, 3):
					put(Vector3i(x, y, -1), vc)
				put(Vector3i(-2, y, 0), vc)
				put(Vector3i(2, y, 0), vc)
			for x in range(-2, 3):  # franja reflectante
				for z in [-1, 1]:
					if x != 0 or z == -1:
						put(Vector3i(x, 15, z), Color(0.88, 0.9, 0.86))
		"arnes":
			var ac := _c("encima_col")
			for y in range(13, 19):
				put(Vector3i(-1, y, 1), ac)
				put(Vector3i(1, y, 1), ac)
				put(Vector3i(-1, y, -1), ac)
				put(Vector3i(1, y, -1), ac)
			fill(Vector3i(-2, 15, 1), Vector3i(2, 15, 1), ac)
			for x in [-2, -1, 1, 2]:  # bolsillos del cinturón
				put(Vector3i(x, 12, 2), ac.darkened(0.15))
				put(Vector3i(x, 13, 2), ac)
		"overol":
			var oc := _c("encima_col")
			fill(Vector3i(-2, 11, -1), Vector3i(2, 14, 1), oc)
			fill(Vector3i(-1, 15, 1), Vector3i(1, 16, 1), oc)
			for y in range(15, 19):
				put(Vector3i(-2, y, 1), oc)
				put(Vector3i(2, y, 1), oc)
				put(Vector3i(-2, y, -1), oc)
				put(Vector3i(2, y, -1), oc)
			put(Vector3i(0, 16, 1), oc.darkened(0.25))  # bolsillo
		"mochila":
			var mc := _c("encima_col")
			fill(Vector3i(-2, 13, -3), Vector3i(2, 17, -2), mc)
			fill(Vector3i(-2, 17, -3), Vector3i(2, 17, -3), mc.darkened(0.2))
			for y in range(13, 19):
				put(Vector3i(-2, y, 1), mc.darkened(0.3))
				put(Vector3i(2, y, 1), mc.darkened(0.3))
	if look.get("placa", false):
		put(Vector3i(2, 17, 2), Color(0.95, 0.78, 0.2))
	if look.get("camara", false):
		fill(Vector3i(-1, 15, 2), Vector3i(0, 16, 2), Color(0.12, 0.12, 0.14))
		put(Vector3i(0, 15, 3), Color(0.35, 0.45, 0.6))
	# --- cabeza
	cur = "head"
	fill(Vector3i(-1, 19, -1), Vector3i(1, 19, 0), skin)  # cuello
	_head(skin)
	_face(skin)
	_hair()
	_hat()
	# --- brazos
	for k in [1, -1]:
		var sd := "L" if k == 1 else "R"
		var x0 := 3 if k == 1 else -4
		cur = "armUp" + sd
		fill(Vector3i(x0, 14, -1), Vector3i(x0 + 1, 18, 0), shirt)
		if not sleeves_long:
			fill(Vector3i(x0, 14, -1), Vector3i(x0 + 1, 15, 0), skin)
		if look.get("encima") in ["chaleco", "overol"]:
			pass
		cur = "armLo" + sd
		fill(Vector3i(x0, 10, -1), Vector3i(x0 + 1, 13, 0), shirt if sleeves_long else skin)
		if sleeves_long:
			fill(Vector3i(x0, 10, -1), Vector3i(x0 + 1, 10, 0), shirt.darkened(0.2))  # puño
		fill(Vector3i(x0, 8, -1), Vector3i(x0 + 1, 9, 0), skin)
		put(Vector3i(x0 + (1 if k == -1 else 0), 9, 1), skin)  # pulgar
	# --- piernas
	for k in [1, -1]:
		var sd := "L" if k == 1 else "R"
		var x0 := 1 if k == 1 else -2
		var trousers: String = look.get("pantalon", "largo")
		cur = "legUp" + sd
		fill(Vector3i(x0, 6, -1), Vector3i(x0 + 1, 10, 0), pants)
		if trousers == "corto":
			fill(Vector3i(x0, 6, -1), Vector3i(x0 + 1, 7, 0), skin)
		if trousers == "falda":
			fill(Vector3i(x0, 6, -1), Vector3i(x0 + 1, 7, 0), skin)
			fill(Vector3i(x0 - (1 if k == -1 else 0), 8, -2), Vector3i(x0 + 1 + (1 if k == 1 else 0), 10, 1), pants)
		if look.get("camisa") == "abrigo":
			fill(Vector3i(x0, 8, -1), Vector3i(x0 + 1, 10, 0), shirt.darkened(0.08))
			fill(Vector3i(x0, 8, 1), Vector3i(x0 + 1, 10, 1), shirt.darkened(0.08))
		cur = "legLo" + sd
		fill(Vector3i(x0, 2, -1), Vector3i(x0 + 1, 5, 0), pants if trousers == "largo" else skin)
		match look.get("calzado", "botas"):
			"botas":
				fill(Vector3i(x0, 0, -1), Vector3i(x0 + 1, 2, 0), shoes)
				fill(Vector3i(x0, 0, 1), Vector3i(x0 + 1, 1, 2), shoes)
				fill(Vector3i(x0, 0, -1), Vector3i(x0 + 1, 0, 2), shoes.darkened(0.45))
			"zapatillas":
				fill(Vector3i(x0, 0, -1), Vector3i(x0 + 1, 1, 2), shoes)
				fill(Vector3i(x0, 0, -1), Vector3i(x0 + 1, 0, 2), Color(0.95, 0.95, 0.93))
				put(Vector3i(x0, 1, 1), Color(0.95, 0.95, 0.93))
			"sandalias":
				fill(Vector3i(x0, 0, -1), Vector3i(x0 + 1, 1, 1), skin)
				fill(Vector3i(x0, 0, -1), Vector3i(x0 + 1, 0, 2), shoes.darkened(0.3))
				fill(Vector3i(x0, 1, 1), Vector3i(x0 + 1, 1, 1), shoes)
	# Ruido de color por voxel: el "pintado a mano" de las referencias.
	for p in vox:
		var n := (_hash(p) % 9 - 4) * 0.012
		var c: Color = vox[p]
		vox[p] = Color(clampf(c.r + n, 0, 1), clampf(c.g + n, 0, 1), clampf(c.b + n, 0, 1))


# ------------------------------------------------------------------ cabeza redonda
## La cabeza es una esfera achatada de voxels (7 de ancho) con las esquinas bien redondeadas.
## La cara se pinta sobre la superficie; el pelo es una cáscara alrededor; los sombreros apoyan arriba.
const HEAD_C := Vector3(0, 23, 0)
const HEAD_R := Vector3(3.45, 3.5, 3.4)
const HEAD_E := 2.3  # exponente: 2 = esfera; más alto = más cuadrada


static func _in_head(p: Vector3i, grow := 0.0) -> bool:
	var d := Vector3(p) - HEAD_C
	var s := pow(absf(d.x) / (HEAD_R.x + grow), HEAD_E) + pow(absf(d.y) / (HEAD_R.y + grow), HEAD_E) \
		+ pow(absf(d.z) / (HEAD_R.z + grow), HEAD_E)
	return s <= 1.0


func _head(skin: Color) -> void:
	for x in range(-4, 5):
		for y in range(19, 28):
			for z in range(-4, 5):
				if _in_head(Vector3i(x, y, z)):
					put(Vector3i(x, y, z), skin)


## z de la superficie de la cara en (x, y) (el voxel de cabeza más adelante).
static func _front(x: int, y: int) -> int:
	for z in range(4, -5, -1):
		if _in_head(Vector3i(x, y, z)):
			return z
	return 0


func _face(skin: Color) -> void:
	var eye := Color(0.97, 0.97, 0.95)
	var iris := Color(0.2, 0.35, 0.6) if _hash(Vector3i(7, 7, 7) + Vector3i(int(skin.r * 99), 0, 0)) % 2 == 0 \
		else Color(0.3, 0.2, 0.12)
	var f := func(x: int, y: int, c: Color, out := 0) -> void: put(Vector3i(x, y, _front(x, y) + out), c)
	for k in [-1, 1]:  # ojos: blanco afuera, iris adentro
		f.call(2 * k, 23, eye)
		f.call(1 * k, 23, iris)
	var brow := _c("pelo_col", Color(0.2, 0.15, 0.1)).darkened(0.1)
	if look.get("pelo") == "calvo":
		brow = skin.darkened(0.35)
	for x in [-2, -1, 1, 2]:
		f.call(x, 24, brow)
	f.call(0, 22, skin.darkened(0.12), 1)  # nariz
	var lips := skin.lerp(Color(0.85, 0.3, 0.35), 0.55)  # boca chiquita y rosada (no bigote)
	f.call(0, 21, lips)
	f.call(-1, 21, lips.lightened(0.08))
	f.call(-2, 22, skin.lerp(Color(0.9, 0.45, 0.45), 0.3))  # mejillas
	f.call(2, 22, skin.lerp(Color(0.9, 0.45, 0.45), 0.3))
	if look.get("barba", false):
		var b := _c("pelo_col")
		for x in range(-2, 3):
			f.call(x, 21, b)
			f.call(x, 20, b)
		for k in [-3, 3]:
			f.call(k, 22, b)
			f.call(k, 21, b)
		f.call(0, 21, skin.darkened(0.4))
	if look.get("lentes", false):
		for x in range(-2, 3):
			f.call(x, 23, Color(0.08, 0.08, 0.1), 1)
		for k in [-3, 3]:
			f.call(k, 23, Color(0.08, 0.08, 0.1))


## Cáscara de pelo: los voxels justo afuera de la cabeza que caen en la zona del peinado.
func _hair() -> void:
	var hc := _c("pelo_col")
	var style: String = look.get("pelo", "corto")
	if style == "calvo":  # solo los costados y la nuca, pintados sobre la piel
		for p in vox.keys():
			if part[p] == "head" and _in_head(p) and not _in_head(p, -1.0) and p.y >= 21 and p.y <= 23 and p.z <= 0 and p.y > 19:
				vox[p] = hc
		return
	var grow := 0.6 if style == "rapado" else 1.0
	var low := 22 if style == "rapado" else 21  # hasta dónde baja a los costados
	for x in range(-5, 6):
		for y in range(17, 29):
			for z in range(-5, 6):
				var p := Vector3i(x, y, z)
				if _in_head(p) or not _in_head(p, grow):
					continue
				var front := z >= 1 and y < 25  # la cara queda libre
				var keep := false
				if y >= 25:
					keep = true                     # coronilla y flequillo
				elif z <= 0 and y >= low:
					keep = true                     # nuca y costados
				elif absi(x) >= 3 and z <= 1 and y >= low:
					keep = true                     # patillas
				if style == "largo" and z <= 0 and y >= 17:
					keep = true
				if keep and not (front and y < 25):
					put(p, hc if _hash(p) % 4 else hc.lightened(0.1))
	match style:
		"largo":  # melena que cae por la espalda
			for x in range(-3, 4):
				for y in range(17, 23):
					put(Vector3i(x, y, -4), hc.darkened(0.06 * (y % 2)))
		"cola":
			fill(Vector3i(0, 18, -5), Vector3i(0, 23, -5), hc)
			put(Vector3i(0, 23, -4), Color(0.85, 0.2, 0.3))  # colet
		"rulos":  # bultitos alrededor de la cáscara
			for x in range(-5, 6):
				for y in range(22, 30):
					for z in range(-5, 4):
						var p := Vector3i(x, y, z)
						if _in_head(p, 1.0) or not _in_head(p, 1.9):
							continue
						if (z <= 1 or y >= 26) and (x + y + z) % 2 == 0:
							put(p, hc if (x * 3 + y + z) % 3 else hc.lightened(0.15))


## Altura de apoyo de los sombreros (arriba del pelo).
const HAT_Y := 27


func _hat() -> void:
	var hc := _c("sombrero_col")
	var y := HAT_Y
	match look.get("sombrero", "ninguno"):
		"safari":
			for x in range(-5, 6):
				for z in range(-5, 6):
					if Vector2(x, z).length() <= 5.3:
						put(Vector3i(x, y, z), hc)
			for x in range(-3, 4):
				for z in range(-3, 4):
					if Vector2(x, z).length() <= 3.3:
						put(Vector3i(x, y + 1, z), hc.darkened(0.35))  # cinta
						put(Vector3i(x, y + 2, z), hc)
					if Vector2(x, z).length() <= 2.2:
						put(Vector3i(x, y + 3, z), hc.lightened(0.08))
		"casco":
			for x in range(-4, 5):
				for z in range(-4, 5):
					var r := Vector2(x, z).length()
					if r <= 4.3:
						put(Vector3i(x, y - 1, z), hc)
					if r <= 3.6:
						put(Vector3i(x, y, z), hc)
					if r <= 2.8:
						put(Vector3i(x, y + 1, z), hc)
			fill(Vector3i(0, y, -4), Vector3i(0, y + 2, 4), hc.darkened(0.12))  # cresta
			fill(Vector3i(-2, y - 1, 5), Vector3i(2, y - 1, 5), hc)  # visera
		"gorra":
			for x in range(-3, 4):
				for z in range(-3, 4):
					var r := Vector2(x, z).length()
					if r <= 3.6:
						put(Vector3i(x, y - 1, z), hc)
					if r <= 2.6:
						put(Vector3i(x, y, z), hc)
			fill(Vector3i(-2, y - 1, 4), Vector3i(2, y - 1, 5), hc.darkened(0.2))
			put(Vector3i(0, y + 1, 0), hc.lightened(0.2))
		"sol":
			for x in range(-5, 6):
				for z in range(-5, 6):
					if Vector2(x, z).length() <= 4.8:
						put(Vector3i(x, y - 1, z), hc)
			for x in range(-3, 4):
				for z in range(-3, 4):
					if Vector2(x, z).length() <= 2.9:
						put(Vector3i(x, y, z), hc.lightened(0.1))
						put(Vector3i(x, y + 1, z), hc.lightened(0.1))


static func _hash(p: Vector3i) -> int:
	return absi((p.x * 73856093) ^ (p.y * 19349663) ^ (p.z * 83492791)) & 1023


# ------------------------------------------------------------------ mallas
func _meshes() -> Dictionary:
	var by := {}
	for p in vox:
		var id: String = part[p]
		if not by.has(id):
			by[id] = {}
		by[id][p] = vox[p]
	var parts := []
	for id in ORDER:
		var j: Array = JOINTS[id]
		var pivot: Vector3 = j[0]
		var parent: String = j[1]
		var rel: Vector3 = (pivot - CENTER) if parent == "" else (pivot - JOINTS[parent][0])
		var mesh: ArrayMesh = null
		if by.has(id):
			mesh = VoxelMesher.voxels(by[id], V, -pivot * V)
		parts.append({"name": id, "parent": parent, "pos": rel * V, "mesh": mesh})
	return {"parts": parts, "height": 31 * V}
