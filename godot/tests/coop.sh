#!/usr/bin/env bash
# Tres juegos conectados al servidor local (antes: node servidor/local.mjs; otro servidor: SERVIDOR=https://…). Desde godot/:
#   GODOT=ruta/al/Godot_console.exe bash tests/coop.sh
T="$(mktemp -d)"; W="$(cygpath -m "$T" 2>/dev/null || echo "$T")"
juego() {  # nombre rol
	mkdir -p "$T/datos-$1"
	APPDATA="$W/datos-$1" LOCALAPPDATA="$W/datos-$1" XDG_DATA_HOME="$T/datos-$1" timeout 90 \
		"${GODOT:-godot}" --headless --audio-driver Dummy --path . -s res://tests/coop_test.gd -- "$2" "$W" "$1" "--servidor=${SERVIDOR:-http://127.0.0.1:8790}" >"$T/$1.log" 2>&1
}
juego Ana anfitrion & juego Gus invitado & juego Caro invitado & wait
grep -hE "^\[|SCRIPT ERROR|Parse Error" "$T"/*.log
[ "$(cat "$T"/*.log | grep -c "RESULTADO: OK")" = 3 ]
