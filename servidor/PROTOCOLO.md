# Salas de Ronin Park Sim

El juego del **anfitrión** simula la isla. Los invitados mueven a su propia persona y muestran lo que el anfitrión les manda. El servidor une a la gente con una clave y reparte mensajes: no mira ni guarda el mundo.

| Ruta | Qué hace |
|---|---|
| `GET /api/sala/nueva` | Crea la sala: `{"codigo":"KBXMR","llave":"…"}`. La `llave` es solo del anfitrión |
| `GET /api/sala/<CODIGO>?cid=&nombre=` (WebSocket) | Entra como invitado. El anfitrión agrega `&llave=` |

- 4 personas por sala. Se puede entrar con la partida empezada.
- Con el mismo `cid` (o la `llave`) se recupera el puesto durante 60 s tras una caída.
- Si el anfitrión sale, o no vuelve en 60 s, la sala se cierra.

**Texto (JSON).** Servidor: `hola {puesto,nombre,anfitrion}`, `jugadores {jugadores:[{puesto,nombre,conectado,anfitrion}]}`, `chat {puesto,nombre,texto}`, `pong {n}`, `error {codigo,mensaje}`, `cerrada {motivo}`. Cliente: `ping {n}`, `chat {texto}`, `salir`.

**Binario.** El primer byte es el tipo:

| Tipo | De → a | Contenido |
|---|---|---|
| 1 | anfitrión → todos | instantánea (10 por segundo): hora, dinos, personas y jeep |
| 2 | anfitrión → byte 1 (0 = todos) | `var_to_bytes` comprimido con gzip: mundo, lista de dinos y personas, cambios, avisos |
| 3 | invitado → anfitrión | byte 1 = puesto (lo pone la sala) y `var_to_bytes`: dónde está y qué hace |

Cierres: 4000 reemplazada, 4001 sala inexistente, 4002 llena, 4004 datos inválidos, 4005 sala cerrada, 1008 abuso.

En este PC: `node local.mjs` (puerto 8790) y `node prueba/salas.mjs` para probarlo.
