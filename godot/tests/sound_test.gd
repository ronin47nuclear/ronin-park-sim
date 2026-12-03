extends SceneTree
## Prueba del banco de sonido y del director de caos:
##   godot --headless --audio-driver Dummy --path . -s res://tests/sound_test.gd
## - todo archivo en las carpetas tiene licencia anotada en banco.json, y todo lo anotado existe;
## - cada categoría tiene al menos un sonido;
## - anticansancio: 200 gritos pedidos en 20 s suenan bastante menos de 200;
## - el legendario nunca sale dos veces seguidas ni con menos de 40 s de diferencia.

var d: SoundDirector
var t := 0.0
var fails: Array[String] = []
var asked := 0
var legends: Array[float] = []
var last_was_legend := false


func _initialize() -> void:
	d = SoundDirector.new()
	root.add_child(d)


func _process(delta: float) -> bool:
	if t == 0.0:
		_static_checks()
	t += delta
	# 10 gritos por segundo durante 20 s (mucho más caos del que habrá en el juego).
	if t < 20.0:
		asked += 1
		var legend := d.scream(Vector3.ZERO)
		if legend:
			if last_was_legend:
				fails.append("dos legendarios seguidos")
			legends.append(t)
		last_was_legend = legend
		return false
	var played: int = d.plays.get("grito", 0) + d.plays.get("grito_legendario", 0)
	print("gritos pedidos=%d sonaron=%d legendarios=%d" % [asked, played, legends.size()])
	if played > asked * 0.5:
		fails.append("el anticansancio no frena: %d de %d" % [played, asked])
	for i in range(1, legends.size()):
		if legends[i] - legends[i - 1] < 40.0:
			fails.append("legendarios a %.1f s" % (legends[i] - legends[i - 1]))
	for f in fails:
		print("FALLA: ", f)
	print("RESULTADO: ", "OK" if fails.is_empty() else "FALLAS=%d" % fails.size())
	quit(0 if fails.is_empty() else 1)
	return true


func _static_checks() -> void:
	for m in d.missing:
		fails.append("archivo sin licencia en banco.json: " + m)
	for rel in d.files:
		if not FileAccess.file_exists(SoundDirector.ROOT.path_join(rel)):
			fails.append("anotado pero no existe: " + rel)
		var info: Dictionary = d.files[rel]
		if str(info.get("licencia", "")) == "":
			fails.append("sin licencia: " + rel)
		if info.get("provisorio", false):
			print("provisorio: ", rel, " — ", info.get("nota", ""))
	for cat in d.cats:
		if d.count(cat) == 0:
			fails.append("categoría vacía: " + cat)
	print("categorías=%d archivos=%d" % [d.cats.size(), d.files.size()])
	d.start_ambient()
