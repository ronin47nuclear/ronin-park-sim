class_name Dinopedia
extends RefCounted
## Fichas de la enciclopedia del parque. Cada dato se descubre con una foto: "foto" = cualquier
## foto de la especie, una conducta (ver BEHAVIOURS; "a|b" = cualquiera de las dos) = una foto
## haciéndola, "estrellas" = una foto de 3 estrellas. Los datos de especies reales están basados en
## la paleontología actual; los híbridos son inventados y la ficha lo dice.

## conducta -> [etiqueta, puntos de comportamiento]
const BEHAVIOURS := {
	"descansar": ["descansando", 8], "pasear": ["caminando", 12], "correr": ["corriendo", 20],
	"huir": ["huyendo", 22], "cazar": ["cazando", 25], "pastar": ["comiendo plantas", 20], "comer": ["comiendo", 22],
	"beber": ["bebiendo", 20], "dormir": ["durmiendo", 18], "llamar": ["llamando a la manada", 24],
	"volar": ["volando", 20], "mareado": ["mareado", 14], "rugir": ["rugiendo", 25],
	"embestir": ["embistiendo la valla", 25], "cargar": ["a punto de cargar", 25], "red": ["en la red", 8],
	"trasladado": ["de vuelta al corral", 6],
	"acechar": ["acechando", 25], "emboscada": ["al acecho, escondido", 25], "buscar": ["olfateando un rastro", 18],
}

const ENTRIES := {
	"raptor": {
		"titulo": "Velociraptor", "real": true,
		"ficha": "Cretácico superior · hace 75 a 71 millones de años · Mongolia y China · carnívoro",
		"datos": [
			["foto", "Velociraptor significa «ladrón veloz». Vivió en lo que hoy es el desierto de Gobi."],
			["foto", "Medía unos 2 m de largo contando la cola, pero apenas medio metro de alto en la cadera: como un pavo grande."],
			["pasear", "Caminaba sobre dos dedos de cada pata: la garra curva del segundo dedo iba levantada, sin tocar el suelo."],
			["correr|huir|cazar", "Pesaba unos 15 kg. Era liviano, ágil y de patas largas."],
			["comer|cazar", "Era carnívoro. En 1971 se encontró un fósil de Velociraptor trabado en plena pelea con un Protoceratops."],
			["dormir", "Tenía plumas: en 2007 se hallaron en un hueso de su brazo los puntos donde se sujetaban."],
			["embestir|rugir|beber", "Los «raptores» gigantes de las películas se parecen más a Deinonychus, un pariente bastante más grande."],
			["estrellas", "Los científicos creen que no volaba: sus plumas servirían para abrigarse, exhibirse o proteger los huevos."],
		],
	},
	"triceratops": {
		"titulo": "Triceratops", "real": true,
		"ficha": "Cretácico superior · hace 68 a 66 millones de años · oeste de Norteamérica · herbívoro",
		"datos": [
			["foto", "Triceratops significa «cara con tres cuernos». Fue de los últimos dinosaurios no avianos."],
			["foto", "Medía unos 8 a 9 m de largo y podía pesar entre 6 y 12 toneladas."],
			["pastar", "Cortaba plantas duras con su pico y las trituraba con cientos de dientes que se iban reemplazando."],
			["pasear", "Caminaba en cuatro patas; su cabeza, con la gola, era de las más grandes de cualquier animal terrestre."],
			["embestir|llamar", "Se han encontrado golas y cuernos con heridas curadas: quizás peleaban entre ellos trabando los cuernos."],
			["dormir|beber", "La gola le servía para exhibirse y reconocer a otros de su especie, además de proteger el cuello."],
			["correr|huir", "Hay huesos de Triceratops con marcas de dientes de T. rex: vivieron en el mismo lugar y época."],
			["estrellas", "Los Triceratops jóvenes tenían los cuernos curvados hacia atrás; al crecer se enderezaban hacia adelante."],
		],
	},
	"trex": {
		"titulo": "Tyrannosaurus rex", "real": true,
		"ficha": "Cretácico superior · hace 68 a 66 millones de años · oeste de Norteamérica · carnívoro",
		"datos": [
			["foto", "Su nombre significa «rey de los lagartos tiranos». Vivió al final de la era de los dinosaurios."],
			["foto", "Medía unos 12 m de largo y pesaba de 6 a 9 toneladas."],
			["pasear", "Sus brazos eran cortos pero muy fuertes; cada mano tenía solo dos dedos con garras."],
			["cazar|rugir", "Tenía una de las mordidas más poderosas de cualquier animal terrestre conocido: podía romper huesos."],
			["dormir|descansar", "Tenía un olfato excelente: la parte de su cerebro dedicada al olor era muy grande."],
			["llamar", "No sabemos cómo sonaba: el rugido de las películas es inventado. Quizás hacía sonidos graves con la boca cerrada, como los cocodrilos."],
			["estrellas", "«Sue», uno de los esqueletos más completos de T. rex, se encontró en 1990 en Dakota del Sur."],
		],
	},
	"braquiosaurio": {
		"titulo": "Braquiosaurio", "real": true,
		"ficha": "Jurásico superior · hace unos 154 a 150 millones de años · Norteamérica · herbívoro",
		"datos": [
			["foto", "Sus patas delanteras eran más largas que las traseras: el lomo bajaba hacia la cola, como en una jirafa."],
			["foto", "Medía más de 20 m de largo y podía pesar más de 30 toneladas."],
			["pastar", "Comía hojas de árboles altos: con el cuello llegaba a unos 9 m de altura."],
			["beber", "Antes se creía que vivía metido en lagos para aguantar su peso; hoy se sabe que vivía en tierra firme."],
			["dormir|descansar", "Tragaba la comida casi sin masticar, como todos los saurópodos."],
			["estrellas", "Su nombre significa «lagarto brazo», por sus largas patas delanteras."],
		],
	},
	"pteranodon": {
		"titulo": "Pteranodon", "real": true,
		"ficha": "Cretácico superior · hace unos 86 a 84 millones de años · mar interior de Norteamérica · comía peces",
		"datos": [
			["foto", "Pteranodon no era un dinosaurio: era un pterosaurio, un reptil volador pariente de los dinosaurios."],
			["volar", "Las alas de los adultos más grandes medían de 6 a 7 m de punta a punta."],
			["descansar|pasear", "No tenía dientes: su nombre significa «ala sin dientes»."],
			["foto", "Volaba sobre un mar poco profundo que entonces partía Norteamérica en dos."],
			["estrellas", "Se han encontrado restos de peces junto a sus fósiles: los atrapaba en el mar, como algunas aves marinas actuales."],
		],
	},
	"estegosaurio": {
		"titulo": "Estegosaurio", "real": true,
		"ficha": "Jurásico superior · hace unos 155 a 150 millones de años · Norteamérica y Portugal · herbívoro",
		"datos": [
			["foto", "El T. rex vivió más cerca de nuestra época que de la época del Stegosaurus."],
			["pastar", "Comía plantas bajas, como helechos y cícadas, con un pico sin dientes adelante."],
			["pasear", "Las placas del lomo no eran armas: quizás servían para exhibirse o para regular su temperatura."],
			["huir|correr", "Se defendía con las cuatro púas de la cola. Los científicos las llaman «thagomizer», por una historieta."],
			["dormir|descansar", "Su cerebro era muy pequeño para su tamaño: más o menos como el de un perro."],
		],
	},
	"anquilosaurio": {
		"titulo": "Anquilosaurio", "real": true,
		"ficha": "Cretácico superior · hace 68 a 66 millones de años · Norteamérica · herbívoro",
		"datos": [
			["foto", "Vivió al mismo tiempo y en el mismo lugar que el T. rex."],
			["foto", "Estaba cubierto de placas de hueso metidas en la piel, llamadas osteodermos."],
			["huir|correr", "Tenía una maza de hueso en la punta de la cola que podía balancear para defenderse."],
			["pastar", "Comía plantas bajas. Era lento y pesado: de 5 a 8 toneladas."],
			["dormir|descansar", "Medía de 6 a 8 m de largo: es el anquilosaurio más grande que se conoce."],
		],
	},
	"dilofosaurio": {
		"titulo": "Dilofosaurio", "real": true,
		"ficha": "Jurásico inferior · hace unos 193 millones de años · Arizona (EE. UU.) · carnívoro",
		"datos": [
			["foto", "Medía unos 7 m de largo y tenía dos crestas finas sobre la cabeza."],
			["cazar|comer", "Fue uno de los carnívoros más grandes de su época."],
			["llamar", "No hay pruebas de que escupiera veneno ni de que tuviera una gola en el cuello: eso es de las películas."],
			["dormir|descansar", "Sus crestas eran delicadas: seguramente servían para exhibirse, no para pelear."],
			["beber", "Vivía en un paisaje de ríos que se secaban por temporadas, con dunas cerca, en el norte de lo que hoy es Arizona."],
		],
	},
	"parasaurolofo": {
		"titulo": "Parasaurolofo", "real": true,
		"ficha": "Cretácico superior · hace unos 76 a 73 millones de años · Norteamérica · herbívoro",
		"datos": [
			["foto", "Era un hadrosaurio, un dinosaurio herbívoro con «pico de pato»."],
			["llamar", "Su cresta era hueca, con tubos por dentro: pudo usarla para hacer sonidos graves, como una trompeta."],
			["pastar", "Masticaba plantas con cientos de dientes apretados en hileras."],
			["huir|correr", "Podía andar en cuatro patas y correr en dos."],
			["beber", "Medía unos 9,5 m de largo."],
			["estrellas", "Vivía en manadas: seguramente la cresta también le servía para reconocerse entre ellos."],
		],
	},
	"compsognathus": {
		"titulo": "Compsognathus", "real": true,
		"ficha": "Jurásico superior · hace unos 150 millones de años · Alemania y Francia · carnívoro",
		"datos": [
			["foto", "Era del tamaño de un pavo: cerca de 1 m de largo y unos 3 kg."],
			["cazar|comer", "Un fósil tiene en la panza los restos de una lagartija que se había comido."],
			["dormir|descansar", "Durante mucho tiempo fue el dinosaurio más pequeño que se conocía."],
			["huir|correr", "Era liviano y de patas largas: seguramente muy rápido."],
		],
	},
	"gallimimus": {
		"titulo": "Gallimimus", "real": true,
		"ficha": "Cretácico superior · hace unos 70 millones de años · Mongolia · omnívoro",
		"datos": [
			["foto", "Su nombre significa «imitador de gallina», aunque se parecía más a un avestruz."],
			["huir|correr", "Era uno de los dinosaurios más rápidos: sus patas largas lo hacían un gran corredor."],
			["pastar", "No tenía dientes: con su pico probablemente comía de todo, plantas, insectos y animales pequeños."],
			["beber", "Medía unos 6 m de largo, de los más grandes de su familia."],
			["estrellas", "Probablemente tenía plumas, como sus parientes cercanos."],
		],
	},
	"hibrido": {
		"titulo": "Híbrido del laboratorio", "real": false,
		"ficha": "INVENTADO · creado en el laboratorio de Biobloque · nunca existió en la naturaleza",
		"datos": [
			["foto", "Este animal no existió nunca: es una mezcla inventada de rasgos de distintos dinosaurios."],
			["correr|huir|cazar", "En la ciencia real no se pueden mezclar dinosaurios: su ADN no se conserva en fósiles tan antiguos."],
			["cargar|rugir", "Lo más antiguo que se ha logrado recuperar es ADN de mamuts de más de un millón de años, mucho menos que 66 millones."],
			["dormir", "Duerme más profundo con los dardos del parque: así el equipo puede llevarlo a un lugar seguro."],
		],
	},
}


## Conducta que se ve en la foto: [etiqueta, puntos].
static func behaviour(act: String) -> Array:
	return BEHAVIOURS.get(act, ["quieto", 5])


static func act_label(act: String) -> String:
	return String(behaviour(act)[0])


static func _met(need: String, d: Dictionary) -> bool:
	if need == "foto":
		return true
	if need == "estrellas":
		return int(d.get("stars", 0)) >= 3
	for alt in need.split("|"):
		if (d["beh"] as Dictionary).has(alt):
			return true
	return false


## Índices de los datos de una ficha ya descubiertos según lo fotografiado.
static func unlocked(key: String, dex: Dictionary) -> Array[int]:
	var out: Array[int] = []
	if not ENTRIES.has(key) or not dex.has(key):
		return out
	var datos: Array = ENTRIES[key]["datos"]
	for i in datos.size():
		if _met(datos[i][0], dex[key]):
			out.append(i)
	return out


## Qué hay que fotografiar para descubrir el dato (texto para la ficha bloqueada).
static func hint(key: String, need: String) -> String:
	var who: String = ENTRIES[key]["titulo"] if ENTRIES.has(key) else "este dinosaurio"
	if need == "foto":
		return "Saca cualquier foto de %s." % who
	if need == "estrellas":
		return "Saca una foto de 3 estrellas de %s." % who
	var labels := PackedStringArray()
	for alt in need.split("|"):
		labels.append(act_label(alt))
	return "Fotografía a %s %s." % [who, " o ".join(labels)]


static func total_facts() -> int:
	var n := 0
	for k in ENTRIES:
		n += (ENTRIES[k]["datos"] as Array).size()
	return n


static func found_facts(dex: Dictionary) -> int:
	var n := 0
	for k in ENTRIES:
		n += unlocked(k, dex).size()
	return n
