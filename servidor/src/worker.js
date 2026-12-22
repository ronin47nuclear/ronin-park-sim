// Rutas: GET /api/sala/nueva → {codigo, llave} · GET /api/sala/<CODIGO>?cid=&nombre=[&llave=] (WebSocket)
import { Sala } from "./sala.js";
export { Sala };

const ALFABETO = "ABCDEFGHJKMNPRSTUVWXYZ"; // sin I, L, O ni Q
const LARGO = 5;
const RE_CODIGO = new RegExp(`^[${ALFABETO}]{${LARGO}}$`);

function generarCodigo() {
  const limite = 256 - (256 % ALFABETO.length); // evita sesgo
  let s = "";
  while (s.length < LARGO) {
    for (const x of crypto.getRandomValues(new Uint8Array(16))) {
      if (x < limite && s.length < LARGO) s += ALFABETO[x % ALFABETO.length];
    }
  }
  return s;
}

// Límite por IP (en memoria, por instancia): 10 salas y 40 entradas por minuto, para que no se
// puedan adivinar claves a lo bruto. La IP no se guarda en ningún lado.
const usos = new Map();
function pasado(clave, max) {
  const ahora = Date.now();
  const lista = (usos.get(clave) || []).filter((t) => ahora - t < 60_000);
  const lleno = lista.length >= max;
  if (!lleno) lista.push(ahora);
  usos.set(clave, lista);
  if (usos.size > 2000) for (const [k, v] of usos) if (!v.some((t) => ahora - t < 60_000)) usos.delete(k);
  return lleno;
}

const json = (obj, status = 200) => new Response(JSON.stringify(obj), {
  status, headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
});

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname === "/") return new Response("Salas de Ronin Park Sim: en marcha.\n", { headers: { "content-type": "text/plain; charset=utf-8" } });
    const m = url.pathname.match(/^\/api\/sala\/([A-Za-z]{1,12})\/?$/);
    if (!m) return json({ error: "no_encontrado" }, 404);
    if (request.headers.get("Origin")) return json({ error: "origen_no_permitido" }, 403); // solo el juego, no páginas web
    const ip = request.headers.get("cf-connecting-ip") || "local";
    const parte = m[1].toUpperCase();

    if (parte === "NUEVA") {
      if (pasado("n" + ip, 10)) return json({ error: "demasiadas_salas" }, 429);
      const llave = crypto.randomUUID();
      for (let i = 0; i < 8; i++) {
        const codigo = generarCodigo();
        const r = await env.SALA.get(env.SALA.idFromName(codigo)).fetch("https://sala/init", { method: "POST", body: llave });
        if (r.status === 200) return json({ codigo, llave });
      }
      return json({ error: "sin_codigo" }, 503);
    }
    if (!RE_CODIGO.test(parte)) return json({ error: "codigo_invalido" }, 400);
    if (request.headers.get("Upgrade") !== "websocket") return json({ error: "se_espera_websocket" }, 426);
    if (pasado("e" + ip, 40)) return json({ error: "demasiados_intentos" }, 429);
    const destino = new URL("https://sala/ws");
    destino.search = url.search;
    return env.SALA.get(env.SALA.idFromName(parte)).fetch(new Request(destino, request));
  },
};
