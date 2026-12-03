class_name DinoDNA
extends RefCounted
## ADN de los dinosaurios: genes, especies base, paletas y mezcla de híbridos.
## Un genoma es un Dictionary con un valor por gen + "tamano" (metros) + "a"/"b" (especies de origen).

const GENES := ["plan", "cabeza", "adorno", "lomo", "cola", "brazos", "alas", "paleta", "patron"]

const GENE_LABELS := {
	"plan": "Cuerpo", "cabeza": "Cabeza", "adorno": "Adorno", "lomo": "Lomo", "cola": "Cola",
	"brazos": "Brazos", "alas": "Alas", "paleta": "Colores", "patron": "Patrón",
}

const OPTIONS := {
	"plan": ["teropodo", "corredor", "cuadrupedo", "sauropodo", "volador", "acorazado", "hadrosaurio", "avestruz"],
	"cabeza": ["trex", "raptor", "triceratops", "braquiosaurio", "pteranodon", "estegosaurio", "anquilosaurio", "dilofosaurio", "parasaurolofo", "gallimimus"],
	"adorno": ["ninguno", "gola", "cuernos", "gola_cuernos", "cresta", "domo", "doble_cresta", "tubo"],
	"lomo": ["liso", "placas", "puas", "coraza"],
	"cola": ["pesada", "rigida", "corta", "latigo", "maza", "pinchos", "ninguna"],
	"brazos": ["chiquitos", "garras", "ninguno"],
	"alas": ["ninguna", "membrana"],
	"paleta": ["trex", "raptor", "triceratops", "braquiosaurio", "pteranodon", "estegosaurio", "anquilosaurio", "dilofosaurio", "parasaurolofo",
		"compsognathus", "gallimimus", "mezcla"],
	"patron": ["rayas", "manchas", "liso"],
}

const LABELS := {
	"teropodo": "Terópodo (T-rex)", "corredor": "Corredor (raptor)", "cuadrupedo": "Cuadrúpedo (trike)",
	"sauropodo": "Saurópodo (braquio)", "volador": "Volador (ptera)",
	"trex": "T-rex", "raptor": "Raptor", "triceratops": "Triceratops", "braquiosaurio": "Braquiosaurio",
	"pteranodon": "Pteranodon", "ninguno": "Ninguno", "ninguna": "Ninguna", "gola": "Gola",
	"cuernos": "Cuernos", "gola_cuernos": "Gola y cuernos", "cresta": "Cresta", "domo": "Domo",
	"liso": "Liso", "placas": "Placas", "puas": "Púas", "pesada": "Pesada", "rigida": "Rígida",
	"corta": "Corta", "latigo": "Látigo", "maza": "Maza", "chiquitos": "Chiquitos", "garras": "Garras",
	"membrana": "Membrana", "acorazado": "Acorazado (anquilo)", "hadrosaurio": "Hadrosaurio (paraso)",
	"avestruz": "Avestruz (gallimimus)", "estegosaurio": "Estegosaurio", "anquilosaurio": "Anquilosaurio",
	"dilofosaurio": "Dilofosaurio", "parasaurolofo": "Parasaurolofo", "compsognathus": "Compsognathus",
	"gallimimus": "Gallimimus", "doble_cresta": "Doble cresta", "tubo": "Tubo", "coraza": "Coraza", "pinchos": "Pinchos", "mezcla": "Mezcla A + B", "rayas": "Rayas", "manchas": "Manchas",
}

## Cuerpos que tienen brazos (los cuadrúpedos usan las patas delanteras).
const PLAN_HAS_ARMS := {"teropodo": true, "corredor": true, "cuadrupedo": false, "sauropodo": false, "volador": false,
	"acorazado": false, "hadrosaurio": true, "avestruz": true}

const SPECIES := {
	"trex": {"nombre": "T-rex", "pre": "Tiranno", "suf": "rex", "plan": "teropodo", "cabeza": "trex",
		"adorno": "ninguno", "lomo": "liso", "cola": "pesada", "brazos": "chiquitos", "alas": "ninguna",
		"paleta": "trex", "patron": "rayas", "tamano": 13.0},
	"raptor": {"nombre": "Raptor", "pre": "Rapto", "suf": "raptor", "plan": "corredor", "cabeza": "raptor",
		"adorno": "ninguno", "lomo": "liso", "cola": "rigida", "brazos": "garras", "alas": "ninguna",
		"paleta": "raptor", "patron": "rayas", "tamano": 3.4},
	"triceratops": {"nombre": "Triceratops", "pre": "Trici", "suf": "tops", "plan": "cuadrupedo",
		"cabeza": "triceratops", "adorno": "gola_cuernos", "lomo": "liso", "cola": "corta", "brazos": "ninguno",
		"alas": "ninguna", "paleta": "triceratops", "patron": "rayas", "tamano": 9.0},
	"braquiosaurio": {"nombre": "Braquiosaurio", "pre": "Braqui", "suf": "saurio", "plan": "sauropodo",
		"cabeza": "braquiosaurio", "adorno": "domo", "lomo": "liso", "cola": "latigo", "brazos": "ninguno",
		"alas": "ninguna", "paleta": "braquiosaurio", "patron": "rayas", "tamano": 17.0},
	"pteranodon": {"nombre": "Pteranodon", "pre": "Ptera", "suf": "don", "plan": "volador",
		"cabeza": "pteranodon", "adorno": "cresta", "lomo": "liso", "cola": "ninguna", "brazos": "ninguno",
		"alas": "membrana", "paleta": "pteranodon", "patron": "rayas", "tamano": 6.0},
	"estegosaurio": {"nombre": "Estegosaurio", "pre": "Estego", "suf": "stego", "plan": "cuadrupedo",
		"cabeza": "estegosaurio", "adorno": "ninguno", "lomo": "placas", "cola": "pinchos", "brazos": "ninguno",
		"alas": "ninguna", "paleta": "estegosaurio", "patron": "rayas", "tamano": 9.0},
	"anquilosaurio": {"nombre": "Anquilosaurio", "pre": "Anqui", "suf": "losaurio", "plan": "acorazado",
		"cabeza": "anquilosaurio", "adorno": "ninguno", "lomo": "coraza", "cola": "maza", "brazos": "ninguno",
		"alas": "ninguna", "paleta": "anquilosaurio", "patron": "liso", "tamano": 7.0},
	"dilofosaurio": {"nombre": "Dilofosaurio", "pre": "Dilo", "suf": "lofo", "plan": "corredor",
		"cabeza": "dilofosaurio", "adorno": "doble_cresta", "lomo": "liso", "cola": "rigida", "brazos": "garras",
		"alas": "ninguna", "paleta": "dilofosaurio", "patron": "manchas", "tamano": 6.0},
	"parasaurolofo": {"nombre": "Parasaurolofo", "pre": "Para", "suf": "rolofo", "plan": "hadrosaurio",
		"cabeza": "parasaurolofo", "adorno": "tubo", "lomo": "liso", "cola": "pesada", "brazos": "garras",
		"alas": "ninguna", "paleta": "parasaurolofo", "patron": "rayas", "tamano": 9.5},
	"compsognathus": {"nombre": "Compsognathus", "pre": "Compso", "suf": "gnathus", "plan": "corredor",
		"cabeza": "dilofosaurio", "adorno": "ninguno", "lomo": "liso", "cola": "latigo", "brazos": "garras",
		"alas": "ninguna", "paleta": "compsognathus", "patron": "manchas", "tamano": 1.0},
	"gallimimus": {"nombre": "Gallimimus", "pre": "Galli", "suf": "mimus", "plan": "avestruz",
		"cabeza": "gallimimus", "adorno": "ninguno", "lomo": "liso", "cola": "rigida", "brazos": "chiquitos",
		"alas": "ninguna", "paleta": "gallimimus", "patron": "rayas", "tamano": 6.0},
}

## Colores sRGB. accent = gola, placas, membrana de alas; beak = pico, uñas de patas.
const PALETTES := {
	"trex": {"base": Color(0.30, 0.50, 0.20), "stripe": Color(0.16, 0.30, 0.12), "belly": Color(0.80, 0.73, 0.48),
		"accent": Color(0.62, 0.30, 0.14), "eye": Color(0.98, 0.78, 0.15), "beak": Color(0.25, 0.22, 0.18)},
	"raptor": {"base": Color(0.82, 0.46, 0.15), "stripe": Color(0.38, 0.19, 0.08), "belly": Color(0.94, 0.84, 0.62),
		"accent": Color(0.20, 0.45, 0.62), "eye": Color(0.98, 0.85, 0.20), "beak": Color(0.30, 0.22, 0.15)},
	"triceratops": {"base": Color(0.52, 0.38, 0.26), "stripe": Color(0.35, 0.24, 0.16), "belly": Color(0.72, 0.60, 0.44),
		"accent": Color(0.66, 0.42, 0.28), "eye": Color(0.95, 0.80, 0.30), "beak": Color(0.30, 0.27, 0.24)},
	"braquiosaurio": {"base": Color(0.60, 0.72, 0.50), "stripe": Color(0.45, 0.57, 0.38), "belly": Color(0.88, 0.84, 0.66),
		"accent": Color(0.85, 0.55, 0.25), "eye": Color(0.20, 0.16, 0.10), "beak": Color(0.42, 0.40, 0.34)},
	"pteranodon": {"base": Color(0.46, 0.44, 0.43), "stripe": Color(0.30, 0.29, 0.28), "belly": Color(0.70, 0.67, 0.62),
		"accent": Color(0.88, 0.47, 0.16), "eye": Color(0.98, 0.82, 0.20), "beak": Color(0.92, 0.66, 0.22)},
	"estegosaurio": {"base": Color(0.50, 0.58, 0.28), "stripe": Color(0.34, 0.40, 0.18), "belly": Color(0.80, 0.74, 0.50),
		"accent": Color(0.88, 0.42, 0.16), "eye": Color(0.95, 0.75, 0.20), "beak": Color(0.32, 0.28, 0.22)},
	"anquilosaurio": {"base": Color(0.55, 0.42, 0.28), "stripe": Color(0.38, 0.28, 0.18), "belly": Color(0.74, 0.62, 0.44),
		"accent": Color(0.82, 0.68, 0.44), "eye": Color(0.95, 0.80, 0.30), "beak": Color(0.30, 0.26, 0.22)},
	"dilofosaurio": {"base": Color(0.36, 0.55, 0.42), "stripe": Color(0.20, 0.34, 0.26), "belly": Color(0.86, 0.82, 0.58),
		"accent": Color(0.85, 0.25, 0.20), "eye": Color(0.98, 0.80, 0.20), "beak": Color(0.25, 0.22, 0.18)},
	"parasaurolofo": {"base": Color(0.85, 0.62, 0.30), "stripe": Color(0.55, 0.32, 0.15), "belly": Color(0.95, 0.86, 0.62),
		"accent": Color(0.75, 0.30, 0.15), "eye": Color(0.95, 0.80, 0.25), "beak": Color(0.40, 0.32, 0.22)},
	"compsognathus": {"base": Color(0.48, 0.58, 0.26), "stripe": Color(0.28, 0.32, 0.14), "belly": Color(0.92, 0.86, 0.50),
		"accent": Color(0.90, 0.60, 0.20), "eye": Color(0.98, 0.60, 0.15), "beak": Color(0.30, 0.25, 0.18)},
	"gallimimus": {"base": Color(0.80, 0.70, 0.52), "stripe": Color(0.52, 0.38, 0.24), "belly": Color(0.95, 0.92, 0.82),
		"accent": Color(0.35, 0.55, 0.70), "eye": Color(0.95, 0.75, 0.20), "beak": Color(0.45, 0.38, 0.28)},
}


static func preset(id: String) -> Dictionary:
	var g := {}
	for gene in GENES:
		g[gene] = SPECIES[id][gene]
	g["tamano"] = SPECIES[id]["tamano"]
	g["a"] = id
	g["b"] = id
	return g


## Rasgos emblemáticos: lo que hace reconocible a cada especie de un vistazo. Cada opción es un
## conjunto de genes que viaja junto; la primera es la más reconocible. Un híbrido siempre lleva
## una opción de cada padre, sin que compitan por el mismo gen. "mini" = hereda el tamaño chico.
const SIGNATURES := {
	"trex": [{"cabeza": "trex"}, {"plan": "teropodo", "brazos": "chiquitos"}],
	"raptor": [{"cabeza": "raptor"}, {"plan": "corredor", "brazos": "garras"}],
	"triceratops": [{"adorno": "gola_cuernos"}, {"cabeza": "triceratops", "adorno": "cuernos"}],
	"braquiosaurio": [{"plan": "sauropodo"}, {"cabeza": "braquiosaurio", "adorno": "domo"}],
	"pteranodon": [{"alas": "membrana"}, {"cabeza": "pteranodon", "adorno": "cresta"}],
	"estegosaurio": [{"lomo": "placas"}, {"cola": "pinchos"}],
	"anquilosaurio": [{"lomo": "coraza", "cola": "maza"}, {"cola": "maza"}, {"lomo": "coraza"}],
	"dilofosaurio": [{"adorno": "doble_cresta"}, {"cabeza": "dilofosaurio", "patron": "manchas"}],
	"parasaurolofo": [{"adorno": "tubo"}, {"plan": "hadrosaurio"}],
	"compsognathus": [{"mini": true}],
	"gallimimus": [{"plan": "avestruz"}, {"cabeza": "gallimimus"}],
}


## Mezcla dos especies: cada gen sale de A o de B, y luego se garantiza un rasgo emblemático de
## cada padre. El tamaño viene de quien aportó el cuerpo (o es chico si un padre es compsognathus).
static func hybrid(a: String, b: String, rng: RandomNumberGenerator) -> Dictionary:
	var g := preset(a)
	g["b"] = b
	if a == b:
		return g
	var from_b := []
	for gene in GENES:
		from_b.append(rng.randf() < 0.5)
	if not from_b.has(true):
		from_b[rng.randi_range(0, GENES.size() - 1)] = true
	if not from_b.has(false):
		from_b[rng.randi_range(0, GENES.size() - 1)] = false
	for i in GENES.size():
		var src: Dictionary = SPECIES[b] if from_b[i] else SPECIES[a]
		g[GENES[i]] = src[GENES[i]]
	if rng.randf() < 0.3:
		g["paleta"] = "mezcla"
	# mutaciones: rasgos que ninguna especie base tiene (placas o coraza parecerían un tercer padre)
	if rng.randf() < 0.25:
		g["lomo"] = "puas"
	if rng.randf() < 0.25:
		g["patron"] = OPTIONS["patron"][rng.randi_range(1, 2)]
	var pair := _signature_pair(a, b, rng)
	for sig in pair:
		for gene in sig:
			if gene != "mini":
				g[gene] = sig[gene]
	if g["plan"] == "volador":
		g["alas"] = "membrana"
	g["tamano"] = SPECIES[b]["tamano"] if g["plan"] == SPECIES[b]["plan"] else SPECIES[a]["tamano"]
	if pair[0].has("mini") or pair[1].has("mini"):
		var other: String = b if a == "compsognathus" else a
		g["tamano"] = clampf(float(SPECIES[other]["tamano"]) * 0.3, 1.5, 3.0)
	return g


## Elige un rasgo emblemático de A y uno de B que no toquen los mismos genes y que se vean
## (unos brazos solo se ven si el cuerpo final los tiene). Entre los pares válidos prefiere
## los más reconocibles y sortea entre los empatados.
static func _signature_pair(a: String, b: String, rng: RandomNumberGenerator) -> Array:
	var best := []
	var best_rank := 999
	var sa: Array = SIGNATURES[a]
	var sb: Array = SIGNATURES[b]
	for i in sa.size():
		for j in sb.size():
			var x: Dictionary = sa[i]
			var y: Dictionary = sb[j]
			if not _compatible(x, y):
				continue
			var rank := i + j
			if rank < best_rank:
				best_rank = rank
				best = []
			if rank == best_rank:
				best.append([x, y])
	if best.is_empty():  # no debería pasar: cada especie tiene una opción sin choques posibles
		return [sa[0], {}]
	return best[rng.randi_range(0, best.size() - 1)]


static func _compatible(x: Dictionary, y: Dictionary) -> bool:
	for gene in x:
		if y.has(gene):
			return false
	var plan: String = x.get("plan", y.get("plan", ""))
	if plan != "":
		for sig in [x, y]:
			if sig.has("brazos") and not PLAN_HAS_ARMS[plan]:
				return false
	return true


## True si el genoma lleva al menos un rasgo emblemático completo de la especie.
static func has_signature(g: Dictionary, id: String) -> bool:
	for sig in SIGNATURES[id]:
		var ok := true
		for gene in sig:
			if gene == "mini":
				ok = ok and float(g["tamano"]) <= 3.0
			elif gene == "brazos":
				ok = ok and g["brazos"] == sig[gene] and PLAN_HAS_ARMS[g["plan"]]
			else:
				ok = ok and g[gene] == sig[gene]
		if ok:
			return true
	return false


static func name_of(g: Dictionary) -> String:
	var a: String = g.get("a", "trex")
	var b: String = g.get("b", a)
	if a == b:
		return SPECIES[a]["nombre"]
	return String(SPECIES[a]["pre"]) + String(SPECIES[b]["suf"])


static func palette(g: Dictionary) -> Dictionary:
	if g["paleta"] != "mezcla":
		return PALETTES[g["paleta"]]
	var pa: Dictionary = PALETTES[g.get("a", "trex")]
	var pb: Dictionary = PALETTES[g.get("b", "trex")]
	return {"base": pa["base"], "belly": pa["belly"], "eye": pa["eye"],
		"stripe": pb["stripe"], "accent": pb["accent"], "beak": pb["beak"]}


static func slug(text: String) -> String:
	var re := RegEx.new()
	re.compile("[^a-z0-9]+")
	var s := re.sub(text.to_lower().strip_edges(), "_", true).strip_edges()
	s = s.trim_prefix("_").trim_suffix("_")
	return s if s != "" else "hibrido"
