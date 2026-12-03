class_name SoundDirector
extends Node3D
## Director de caos sonoro. Lee el banco intercambiable (assets/sonido/banco.json + una carpeta por
## categoría) y reparte los sonidos para que el caos no canse:
## - cada categoría tiene enfriamiento, voces máximas y variación de tono y volumen;
## - nunca repite el mismo archivo dos veces seguidas si hay otro;
## - "fatiga": cuantos más sonidos de una categoría en poco tiempo, más bajos suenan y más se saltan;
## - el grito legendario sale 1 de cada 15 gritos, nunca dos seguidos ni antes de 40 s, y calla a
##   los demás gritos para lucirse.
## Para cambiar un sonido basta con tocar su carpeta y su entrada en banco.json.

const ROOT := "res://assets/sonido"
const LEGENDARY_CHANCE := 1.0 / 15.0
const MAX_VOICES := 14

var cats := {}        # categoría -> ajustes (del json)
var files := {}       # archivo relativo -> datos de licencia
var streams := {}     # categoría -> [{path, stream}]
var missing: Array[String] = []   # archivos en carpetas sin entrada en el banco (no se cargan)
var enabled := true
var log_plays := false
var plays := {}       # categoría -> veces que sonó (para pruebas)

var _last_time := {}
var _last_file := {}
var _fatigue := {}
var _clock := 0.0
var _screams_since_legend := 99
var _last_legend := -999.0
var _pool: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _ambient: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	load_bank()
	for i in MAX_VOICES:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 14.0          # la maqueta se mira de lejos: el sonido no debe apagarse rápido
		p.max_distance = 140.0
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p)
		_pool.append(p)
	for i in 4:
		var q := AudioStreamPlayer.new()
		add_child(q)
		_pool2d.append(q)


func load_bank() -> void:
	var f := FileAccess.open(ROOT.path_join("banco.json"), FileAccess.READ)
	if f == null:
		push_warning("SoundDirector: falta banco.json; el juego sigue sin sonido")
		enabled = false
		return
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	cats = data.get("categorias", {})
	files = data.get("archivos", {})
	for cat in cats:
		streams[cat] = []
		var dir := DirAccess.open(ROOT.path_join(cat))
		if dir == null:
			continue
		var seen := {}
		for name in dir.get_files():
			# En un juego exportado el directorio lista ".import"/".remap": se usa el nombre original.
			name = name.trim_suffix(".import").trim_suffix(".remap")
			if seen.has(name) or not name.get_extension().to_lower() in ["wav", "ogg", "mp3"]:
				continue
			seen[name] = true
			var rel: String = cat + "/" + name
			if not files.has(rel):
				missing.append(rel)
				continue
			var s: AudioStream = load(ROOT.path_join(rel))
			if s != null:
				streams[cat].append({"path": rel, "stream": s})


func count(cat: String) -> int:
	return streams.get(cat, []).size()


## Grito de slapstick en `at`. Devuelve true si salió el legendario.
func scream(at: Vector3) -> bool:
	_screams_since_legend += 1
	var legend := count("grito_legendario") > 0 and _screams_since_legend > 1 \
		and _clock - _last_legend > float(cats["grito_legendario"]["cooldown"]) \
		and _rng.randf() < LEGENDARY_CHANCE
	if legend:
		_screams_since_legend = 0
		_last_legend = _clock
		for p in _pool:  # silencio para que el legendario se luzca
			if p.playing and p.get_meta("cat", "") == "grito":
				p.stop()
		play("grito_legendario", at, 0.0, true)
		return true
	play("grito", at)
	return false


## Reproduce un sonido de la categoría. `at` = posición (null = 2D). Devuelve true si sonó.
func play(cat: String, at: Variant = null, vol_offset := 0.0, force := false) -> bool:
	if not enabled or not cats.has(cat) or count(cat) == 0:
		return false
	var c: Dictionary = cats[cat]
	if not force and _clock - float(_last_time.get(cat, -999.0)) < float(c["cooldown"]):
		return false
	# Fatiga: decae con el tiempo; pasado el umbral, cada sonido extra tiene más chance de saltarse.
	var fat: float = _fatigue.get(cat, 0.0)
	var limit: float = c["fatiga"]
	if not force and fat > limit and _rng.randf() < clampf((fat - limit) / limit, 0.0, 0.85):
		return false
	_fatigue[cat] = fat + 1.0
	_last_time[cat] = _clock
	var pick: Dictionary = _pick(cat)
	var vol: float = float(c["vol"]) + vol_offset + _rng.randf_range(-1.5, 1.5) - maxf(0.0, fat - limit * 0.5) * 1.2
	var pr: Array = c["pitch"]
	var pitch := _rng.randf_range(float(pr[0]), float(pr[1]))
	plays[cat] = int(plays.get(cat, 0)) + 1
	if log_plays:
		print("sonido ", cat, " ", pick["path"], " %.1f dB" % vol)
	if c.get("2d", false) or at == null:
		var q := _free2d()
		q.stream = pick["stream"]
		q.volume_db = vol
		q.pitch_scale = pitch
		q.play()
		return true
	var voices := 0
	for p in _pool:
		if p.playing and p.get_meta("cat", "") == cat:
			voices += 1
	if voices >= int(c["voces"]) and not force:
		return false
	var pl := _free3d()
	pl.stream = pick["stream"]
	pl.global_position = at
	pl.volume_db = vol
	pl.pitch_scale = pitch
	pl.set_meta("cat", cat)
	pl.set_meta("t", _clock)
	pl.play()
	return true


## Bucle de ambiente (viento del parque) en 2D, bajito.
func start_ambient() -> void:
	if not enabled or count("ambiente") == 0 or _ambient != null:
		return
	var s: AudioStream = streams["ambiente"][0]["stream"].duplicate()
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	elif "loop" in s:
		s.set("loop", true)
	_ambient = AudioStreamPlayer.new()
	_ambient.stream = s
	_ambient.volume_db = float(cats["ambiente"]["vol"])
	add_child(_ambient)
	_ambient.play()


func _process(delta: float) -> void:
	_clock += delta
	for cat in _fatigue:
		_fatigue[cat] = maxf(0.0, float(_fatigue[cat]) - delta * 0.8)


func _pick(cat: String) -> Dictionary:
	var list: Array = streams[cat]
	if list.size() == 1:
		return list[0]
	var last: String = _last_file.get(cat, "")
	var pick: Dictionary = list[_rng.randi() % list.size()]
	while pick["path"] == last:
		pick = list[_rng.randi() % list.size()]
	_last_file[cat] = pick["path"]
	return pick


func _free3d() -> AudioStreamPlayer3D:
	var oldest: AudioStreamPlayer3D = _pool[0]
	for p in _pool:
		if not p.playing:
			return p
		if p.get_meta("cat", "") != "grito_legendario" and float(p.get_meta("t", 0.0)) < float(oldest.get_meta("t", 0.0)):
			oldest = p
	oldest.stop()
	return oldest


func _free2d() -> AudioStreamPlayer:
	for q in _pool2d:
		if not q.playing:
			return q
	return _pool2d[0]
