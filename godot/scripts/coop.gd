class_name Coop
extends Node
## Conexión a una sala con clave para jugar la Reserva entre varios (ver servidor/PROTOCOLO.md).
## Vive en la raíz del árbol, así sobrevive al cambio de escena. Solo transporta: quién simula y qué
## se manda lo decide ReserveNet. El anfitrión manda bytes tipo 1 (instantánea) y 2 (mensaje); los
## invitados, tipo 3. Los mensajes son Variant sin objetos (bytes_to_var nunca crea objetos).

const SERVIDOR := "https://parque-salas.nuclear-ronin.online"   # otro: -- --servidor=http://127.0.0.1:8790
const CONFIG := "user://coop.cfg"
const VERSION := 2                 # sube cuando cambia lo que se mandan los juegos
const REINTENTOS := 20
const MAX_MUNDO := 32 * 1024 * 1024

signal conectado                   # ya estoy en la sala
signal fallo(texto: String)        # no se pudo entrar, o la sala se cerró
signal mundo_listo                 # invitado: llegó la isla del anfitrión
signal lista_cambio
signal chat(puesto: int, nombre: String, texto: String)

var servidor := servidor_elegido()
var nombre := ""
var codigo := ""
var anfitrion := false
var puesto := 0
var jugadores: Array = []          # [{puesto, nombre, conectado, anfitrion}]
var mundo := {}                    # invitado: datos para armar la isla
var cola: Array = []               # [[puesto, mensaje]] sin leer
var foto := PackedByteArray()      # última instantánea sin leer
var en_linea := false
var cerrada := false
var enviados := 0
var recibidos := 0
var _cid := ""
var _llave := ""
var _ws: WebSocketPeer
var _http: HTTPRequest
var _reintento := 0.0
var _intentos := 0
var _pedir_t := 0.0
var _entro := false


func _init() -> void:
	name = "Coop"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cid = Crypto.new().generate_random_bytes(12).hex_encode()


static func servidor_elegido() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--servidor="):
			return a.trim_prefix("--servidor=").trim_suffix("/")
	return SERVIDOR


## Nombre de la última vez.
static func recordado() -> String:
	var c := ConfigFile.new()
	c.load(CONFIG)
	return String(c.get_value("coop", "nombre", ""))


static func recordar(n: String) -> void:
	var c := ConfigFile.new()
	c.set_value("coop", "nombre", n)
	c.save(CONFIG)


# ------------------------------------------------------------------ entrar y salir
func crear() -> void:
	anfitrion = true
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_sala_creada)
	_pedir_sala()


func _pedir_sala() -> void:
	if not cerrada and _http.request(servidor + "/api/sala/nueva") != OK:
		_fallar("La dirección del servidor no es válida.")


func _sala_creada(res: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	var d: Variant = JSON.parse_string(body.get_string_from_utf8()) if res == HTTPRequest.RESULT_SUCCESS else null
	if code == 429:
		_fallar("Creaste muchas salas seguidas. Espera un minuto.")
	elif not d is Dictionary or not (d as Dictionary).has("codigo"):
		_intentos += 1
		if _intentos < 4:              # un tropiezo de la red no es para rendirse
			get_tree().create_timer(1.5).timeout.connect(_pedir_sala)
			return
		push_warning("Sala nueva: resultado %d, http %d" % [res, code])
		_fallar("No responde el servidor de salas. Revisa tu internet y prueba de nuevo.")
	else:
		codigo = String(d["codigo"])
		_llave = String(d["llave"])
		_intentos = 0
		_abrir()


func unirse(clave: String) -> void:
	anfitrion = false
	codigo = clave.strip_edges().to_upper()
	_abrir()


func _abrir() -> void:
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 4 * 1024 * 1024   # mientras se arma la isla se acumulan instantáneas
	_ws.outbound_buffer_size = 4 * 1024 * 1024
	_ws.max_queued_packets = 4096
	var url := servidor.replace("https://", "wss://").replace("http://", "ws://")
	url += "/api/sala/%s?cid=%s&nombre=%s" % [codigo.uri_encode(), _cid, nombre.uri_encode()]
	if _llave != "":
		url += "&llave=" + _llave
	if _ws.connect_to_url(url) != OK:
		_ws = null
		_caida()


## Sale de la sala avisando a los demás (espera un instante a que el aviso salga).
func salir() -> void:
	cerrada = true
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text('{"t":"salir"}')
		for i in 10:
			_ws.poll()
			OS.delay_msec(10)
			if _ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
				break
		_ws.close()
	_ws = null
	en_linea = false
	if Demo.coop == self:
		Demo.coop = null
	queue_free()


func _fallar(texto: String) -> void:
	if cerrada:
		return
	cerrada = true
	en_linea = false
	_ws = null
	fallo.emit(texto)


func _caida() -> void:
	en_linea = false
	_intentos += 1
	if not _entro and _intentos >= 4:
		_fallar("No se pudo entrar: revisa la clave y tu internet.")
	elif _intentos > REINTENTOS:
		_fallar("Se perdió la conexión con la sala.")
	else:
		_reintento = minf(1.0 + _intentos * 0.25, 4.0)


# ------------------------------------------------------------------ bucle
func _process(delta: float) -> void:
	if cerrada:
		return
	if _ws == null:
		if _reintento > 0.0:
			_reintento -= delta
			if _reintento <= 0.0:
				_abrir()
		return
	_ws.poll()
	while _ws and _ws.get_available_packet_count() > 0:
		var p := _ws.get_packet()
		recibidos += p.size()
		if _ws.was_string_packet():
			_texto(p.get_string_from_utf8())
		else:
			_bytes(p)
	if _ws == null or cerrada:
		return
	if _ws.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		var cod := _ws.get_close_code()
		var motivo := _ws.get_close_reason()
		_ws = null
		if cod == 4005:                # el aviso "cerrada" puede perderse si llega junto con el cierre
			_sala_cerrada(motivo)
		elif cod in [4000, 4001, 4002, 4004]:
			_fallar("La sala ya no está disponible.")
		else:
			_caida()
		return
	if en_linea and not anfitrion and mundo.is_empty():
		_pedir_t -= delta
		if _pedir_t <= 0.0:
			_pedir_t = 3.0
			enviar({"k": "mundo", "v": VERSION})


func _sala_cerrada(motivo: String) -> void:
	_fallar("La sala se cerró: se perdió al anfitrión." if motivo == "anfitrion_perdido" else "El anfitrión cerró la sala.")


func _texto(s: String) -> void:
	var m: Variant = JSON.parse_string(s)
	if not m is Dictionary:
		return
	match String(m.get("t", "")):
		"hola":
			puesto = int(m["puesto"])
			nombre = String(m["nombre"])
			en_linea = true
			_intentos = 0
			if _entro:
				cola.append([0, {"k": "volvi"}])
			_entro = true
			conectado.emit()
		"jugadores":
			jugadores = m["jugadores"]
			lista_cambio.emit()
		"chat":
			chat.emit(int(m["puesto"]), String(m["nombre"]), String(m["texto"]))
		"error":
			if String(m.get("codigo", "")) != "tamano":
				_fallar(String(m.get("mensaje", "Error de la sala")))
		"cerrada":
			_sala_cerrada(String(m.get("motivo", "")))


func _bytes(p: PackedByteArray) -> void:
	if p.size() < 2:
		return
	if p[0] == 1 and not anfitrion:
		foto = p
	elif p[0] == 2 and not anfitrion:
		var d: Variant = bytes_to_var(p.slice(2).decompress_dynamic(MAX_MUNDO, FileAccess.COMPRESSION_GZIP))
		if not d is Dictionary:
			return
		if d.get("k", "") == "mundo":
			if mundo.is_empty():
				if int(d.get("v", 0)) != VERSION:
					_fallar("Tu juego y el del anfitrión son de versiones distintas: descarguen los dos la última.")
					return
				mundo = d
				mundo_listo.emit()
		elif d.get("k", "") == "version":
			_fallar("Tu juego y el del anfitrión son de versiones distintas: descarguen los dos la última.")
		else:
			cola.append([1, d])
	elif p[0] == 3 and anfitrion:
		var d: Variant = bytes_to_var(p.slice(2))
		if d is Dictionary and cola.size() < 2000:
			cola.append([p[1], d])


# ------------------------------------------------------------------ mandar
## Mensaje suelto. Anfitrión: a un puesto (0 = todos). Invitado: siempre va al anfitrión.
func enviar(d: Dictionary, a := 0) -> void:
	if not en_linea or _ws == null:
		return
	var b: PackedByteArray
	if anfitrion:
		b = PackedByteArray([2, a])
		b.append_array(var_to_bytes(d).compress(FileAccess.COMPRESSION_GZIP))
	else:
		b = PackedByteArray([3, 0])
		b.append_array(var_to_bytes(d))
	enviar_bytes(b)


func enviar_bytes(b: PackedByteArray) -> void:
	if en_linea and _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		enviados += b.size()
		_ws.send(b)


func decir(texto: String) -> void:
	if en_linea and _ws:
		_ws.send_text(JSON.stringify({"t": "chat", "texto": texto.left(200)}))


## Los mensajes que llegaron desde la última vez.
func tomar() -> Array:
	var c := cola
	cola = []
	return c


func nombre_de(p: int) -> String:
	if p == puesto:
		return nombre
	for j in jugadores:
		if int(j["puesto"]) == p:
			return String(j["nombre"])
	return "Jugador %d" % p


func esta(p: int) -> bool:
	return jugadores.any(func(j: Dictionary) -> bool: return int(j["puesto"]) == p and bool(j["conectado"]))
