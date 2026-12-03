class_name MenuMusic
extends AudioStreamPlayer
## Música del menú y del laboratorio, generada en vivo (sin archivos ni licencias): un arpegio
## tranquilo de marimba sobre un bajo suave, en La menor pentatónica. Liviana para PCs modestas.

const RATE := 22050.0
const SCALE := [0, 3, 5, 7, 10, 12, 15, 17]
const CHORDS := [[57, 0], [53, 0], [48, 3], [55, 2]]   # nota base MIDI del bajo, desplazamiento del arpegio
const STEP := 0.26                                       # segundos por nota

var _pb: AudioStreamGeneratorPlayback
var _t := 0.0
var _voices: Array = []     # [frecuencia, fase, edad, volumen]
var _next := 0.0
var _step := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = RATE
	gen.buffer_length = 0.3
	stream = gen
	volume_db = -12.0
	_rng.seed = 7
	play()
	_pb = get_stream_playback()


static func _hz(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


func _process(_delta: float) -> void:
	if _pb == null:
		return
	var n := _pb.get_frames_available()
	for i in n:
		if _t >= _next:
			_note()
			_next += STEP
		var s := 0.0
		for v in _voices:
			v[1] += TAU * float(v[0]) / RATE
			v[2] += 1.0 / RATE
			var env := exp(-float(v[2]) * (3.5 if float(v[0]) > 150.0 else 1.2))
			s += sin(float(v[1])) * env * float(v[3]) + sin(float(v[1]) * 4.0) * env * env * float(v[3]) * 0.15
		_t += 1.0 / RATE
		_pb.push_frame(Vector2(s, s) * 0.3)
	_voices = _voices.filter(func(v: Array) -> bool: return float(v[2]) < 3.0)


func _note() -> void:
	var ch: Array = CHORDS[(_step / 16) % CHORDS.size()]
	if _step % 8 == 0:
		_voices.append([_hz(float(ch[0]) - 12.0), 0.0, 0.0, 0.5])
	if _step % 4 != 3 or _rng.randf() < 0.4:
		var deg: int = SCALE[(_step * 3 + int(ch[1]) + (_rng.randi_range(0, 2) if _rng.randf() < 0.3 else 0)) % SCALE.size()]
		_voices.append([_hz(69.0 + deg), 0.0, 0.0, 0.32])
	_step += 1
