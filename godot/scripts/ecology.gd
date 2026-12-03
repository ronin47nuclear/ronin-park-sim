class_name Ecology
extends RefCounted
## Biomas de la reserva y lo que necesita cada especie para estar cómoda. Simplificado para el
## juego, pero inspirado en dónde y cómo vivían (o se cree que vivían).

enum B { AGUA, PLAYA, PRADERA, BOSQUE, PANTANO, ARENAL, MONTANA }

const BIOME_NAMES := ["Agua", "Playa", "Pradera", "Bosque", "Pantano", "Arenal", "Montaña"]
## Colores sRGB apagados ("voxel documental").
const BIOME_COLORS := [Color(0.24, 0.40, 0.43), Color(0.80, 0.74, 0.57), Color(0.50, 0.56, 0.31),
	Color(0.27, 0.38, 0.22), Color(0.36, 0.40, 0.25), Color(0.68, 0.58, 0.44), Color(0.52, 0.50, 0.46)]

## biomas: preferidos (el primero es el ideal) · dieta: herb / carn / pez / omni · manada: [mín, máx]
## agua: distancia máxima cómoda al agua · actividad: dia / noche / crepusculo · vel: [paso, carrera]
## caza: especies que persigue · miedo: distancia a la que huye de un carnívoro grande
## rareza: probabilidad de aparecer en una isla nueva (1 = siempre)
const SPECIES := {
	"trex": {"biomas": [B.BOSQUE, B.PRADERA], "dieta": "carn", "manada": [1, 1], "agua": 40.0,
		"actividad": "dia", "vel": [1.6, 5.5], "caza": ["triceratops", "parasaurolofo", "gallimimus", "estegosaurio"],
		"rareza": 0.55, "precio": 160},
	"raptor": {"biomas": [B.ARENAL, B.PRADERA], "dieta": "carn", "manada": [2, 3], "agua": 50.0,
		"actividad": "crepusculo", "vel": [1.8, 7.0], "caza": ["compsognathus", "gallimimus"], "rareza": 0.8, "precio": 70},
	"triceratops": {"biomas": [B.PRADERA, B.BOSQUE], "dieta": "herb", "manada": [2, 4], "agua": 30.0,
		"actividad": "dia", "vel": [1.2, 4.0], "caza": [], "rareza": 1.0, "precio": 90},
	"braquiosaurio": {"biomas": [B.BOSQUE, B.PANTANO], "dieta": "herb", "manada": [2, 3], "agua": 25.0,
		"actividad": "dia", "vel": [1.0, 2.2], "caza": [], "rareza": 0.6, "precio": 150},
	"pteranodon": {"biomas": [B.PLAYA, B.MONTANA], "dieta": "pez", "manada": [3, 5], "agua": 20.0,
		"actividad": "dia", "vel": [3.0, 6.0], "caza": [], "rareza": 0.8, "precio": 60},
	"estegosaurio": {"biomas": [B.PRADERA, B.BOSQUE], "dieta": "herb", "manada": [1, 3], "agua": 30.0,
		"actividad": "dia", "vel": [1.0, 3.0], "caza": [], "rareza": 0.75, "precio": 90},
	"anquilosaurio": {"biomas": [B.BOSQUE, B.MONTANA], "dieta": "herb", "manada": [1, 2], "agua": 35.0,
		"actividad": "dia", "vel": [0.9, 2.4], "caza": [], "rareza": 0.65, "precio": 80},
	"dilofosaurio": {"biomas": [B.PANTANO, B.BOSQUE], "dieta": "carn", "manada": [1, 2], "agua": 15.0,
		"actividad": "noche", "vel": [1.5, 5.0], "caza": ["compsognathus"], "rareza": 0.7, "precio": 70},
	"parasaurolofo": {"biomas": [B.PANTANO, B.PRADERA], "dieta": "herb", "manada": [4, 6], "agua": 18.0,
		"actividad": "dia", "vel": [1.3, 4.5], "caza": [], "rareza": 0.9, "precio": 70},
	"compsognathus": {"biomas": [B.ARENAL, B.BOSQUE], "dieta": "carn", "manada": [4, 6], "agua": 40.0,
		"actividad": "noche", "vel": [1.6, 5.0], "caza": [], "rareza": 0.85, "precio": 30},
	"gallimimus": {"biomas": [B.PRADERA, B.ARENAL], "dieta": "omni", "manada": [5, 7], "agua": 35.0,
		"actividad": "dia", "vel": [1.8, 8.0], "caza": [], "rareza": 0.9, "precio": 50},
}

## Objetos que se colocan en la reserva: [nombre, precio, radio de efecto]
const ITEMS := {
	"bebedero": ["Bebedero", 20, 0.0], "helechos": ["Helechos", 10, 8.0], "arboleda": ["Arboleda", 25, 10.0],
	"comedero": ["Comedero de carne", 30, 0.0], "mirador": ["Mirador", 40, 0.0],
}


## Especies que aprenden (velocidad de aprendizaje; ver PackMind). Se aburren más rápido.
const SMART := {"raptor": 1.0, "dilofosaurio": 0.55, "trex": 0.4}

## Desgaste por día de juego (1 = nuevo; bajo ROTO deja de servir). Las plantas no se gastan.
const WEAR := {"bebedero": 0.22, "comedero": 0.3, "mirador": 0.08, "generador": 0.18}
const BROKEN := 0.3


static func is_herbivore(sp: String) -> bool:
	return SPECIES[sp]["dieta"] in ["herb", "omni"]


static func is_big_hunter(sp: String) -> bool:
	return SPECIES[sp]["dieta"] == "carn" and not (SPECIES[sp]["caza"] as Array).is_empty()


static func awake(sp: String, hour: float) -> bool:
	var day := hour >= 6.5 and hour < 19.5
	var dusk := (hour >= 5.0 and hour < 9.0) or (hour >= 17.0 and hour < 22.0)
	match String(SPECIES[sp]["actividad"]):
		"noche":
			return not day or dusk
		"crepusculo":
			return dusk or (day and hour < 12.0)
	return day
