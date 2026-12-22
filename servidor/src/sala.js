// Durable Object "Sala": una por partida. El anfitrión simula la isla; la sala lleva los puestos y
// reparte los mensajes sin mirar su contenido. Usa WebSockets hibernables: lo poco que guarda (quién
// está) se borra al vaciarse la sala. El protocolo está en PROTOCOLO.md.
import { DurableObject } from "cloudflare:workers";

const MAX_JUGADORES = 4;
const GRACIA_MS = 60_000;            // para volver con el mismo cid (o la misma llave)
const VIDA_SIN_USO_MS = 10 * 60_000; // sala creada a la que nadie entra
const MAX_ANFITRION = 1000 * 1024;   // el mundo comprimido viaja en un solo mensaje
const MAX_INVITADO = 8 * 1024;
const MAX_CHAT = 200;
const TASA = { anfitrion: { cap: 300, ritmo: 80 }, invitado: { cap: 90, ritmo: 30 } };
const RE_CID = /^[A-Za-z0-9_-]{8,40}$/;

const limpiar = (s, n) => String(s ?? "").replace(/[\u0000-\u001f\u007f<>\[\]]/g, " ").trim().slice(0, n);

export class Sala extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.e = null;
    this.cubos = new WeakMap();
    ctx.blockConcurrencyWhile(async () => { this.e = (await ctx.storage.get("e")) ?? null; });
  }

  guardar() { return this.ctx.storage.put("e", this.e); }
  vista() { return this.e.jugadores.map((j) => ({ puesto: j.puesto, nombre: j.nombre, conectado: j.conectado, anfitrion: j.puesto === 1 })); }
  enviar(ws, obj) { try { ws.send(JSON.stringify(obj)); } catch {} }
  difundir(obj) { for (const w of this.ctx.getWebSockets("dentro")) this.enviar(w, obj); }
  socketDe(puesto) { return this.ctx.getWebSockets("p" + puesto).find((w) => w.readyState === 1); }
  jugadorDe(ws) { const p = ws.deserializeAttachment()?.puesto; return this.e?.jugadores.find((j) => j.puesto === p) ?? null; }

  async cerrar(motivo) {
    for (const w of this.ctx.getWebSockets("dentro")) {
      this.enviar(w, { t: "cerrada", motivo });
      try { w.close(4005, motivo); } catch {}
    }
    this.e = null;
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
  }

  async alarma() {
    const t = this.e.jugadores.filter((j) => !j.conectado).map((j) => j.desde + GRACIA_MS);
    if (!this.e.jugadores.length) t.push(this.e.creada + VIDA_SIN_USO_MS);
    if (t.length) await this.ctx.storage.setAlarm(Math.max(Math.min(...t), Date.now() + 100));
    else await this.ctx.storage.deleteAlarm();
  }

  async quitar(j, motivo) {
    if (j.puesto === 1) return this.cerrar(motivo); // sin anfitrión no hay isla
    this.e.jugadores = this.e.jugadores.filter((x) => x !== j);
    await this.guardar();
    this.difundir({ t: "jugadores", jugadores: this.vista() });
    await this.alarma();
  }

  async fetch(request) {
    const url = new URL(request.url);
    if (url.pathname === "/init") {
      if (this.e) return new Response("existe", { status: 409 });
      this.e = { creada: Date.now(), llave: await request.text(), jugadores: [] };
      await this.guardar();
      await this.alarma();
      return new Response("ok");
    }
    const [cliente, ws] = Object.values(new WebSocketPair());
    const rechazar = (codigo, cierre, mensaje) => {
      ws.accept();
      ws.send(JSON.stringify({ t: "error", codigo, mensaje }));
      ws.close(cierre, codigo);
      return new Response(null, { status: 101, webSocket: cliente });
    };
    const q = url.searchParams;
    const cid = q.get("cid") || "";
    if (!RE_CID.test(cid)) return rechazar("cliente_invalido", 4004, "Identificador de cliente inválido");
    if (!this.e) return rechazar("sala_inexistente", 4001, "Esa sala no existe o ya se cerró");
    const llave = q.get("llave");
    if (llave && llave !== this.e.llave) return rechazar("llave_invalida", 4004, "Esa sala es de otra persona");

    let j = llave ? this.e.jugadores.find((x) => x.puesto === 1) : this.e.jugadores.find((x) => x.cid === cid && x.puesto !== 1);
    if (!j) {
      let puesto = 1;
      if (!llave) {
        if (!this.e.jugadores.some((x) => x.puesto === 1)) return rechazar("sin_anfitrion", 4001, "El anfitrión todavía no entró");
        if (this.e.jugadores.length >= MAX_JUGADORES) return rechazar("sala_llena", 4002, "La sala está llena (4 personas)");
        const usados = new Set(this.e.jugadores.map((x) => x.puesto));
        puesto = 2;
        while (usados.has(puesto)) puesto++;
      }
      j = { cid, puesto, nombre: limpiar(q.get("nombre"), 16) || `Jugador ${puesto}` };
      this.e.jugadores.push(j);
    }
    j.conectado = true;
    j.desde = 0;
    for (const viejo of this.ctx.getWebSockets("p" + j.puesto)) { try { viejo.close(4000, "reemplazada"); } catch {} }
    this.ctx.acceptWebSocket(ws, ["dentro", "p" + j.puesto]);
    ws.serializeAttachment({ puesto: j.puesto });
    await this.guardar();
    await this.alarma();
    this.enviar(ws, { t: "hola", puesto: j.puesto, nombre: j.nombre, anfitrion: j.puesto === 1, max: MAX_JUGADORES });
    this.difundir({ t: "jugadores", jugadores: this.vista() });
    return new Response(null, { status: 101, webSocket: cliente });
  }

  ficha(ws, puesto) {
    const c = puesto === 1 ? TASA.anfitrion : TASA.invitado, ahora = Date.now();
    const b = this.cubos.get(ws) ?? { n: c.cap, t: ahora };
    b.n = Math.min(c.cap, b.n + ((ahora - b.t) / 1000) * c.ritmo) - 1;
    b.t = ahora;
    this.cubos.set(ws, b);
    return b.n;
  }

  async webSocketMessage(ws, m) {
    const j = this.jugadorDe(ws);
    if (!j) { try { ws.close(4005, "cerrada"); } catch {} return; }
    const f = this.ficha(ws, j.puesto);
    if (f < -200) { try { ws.close(1008, "demasiados mensajes"); } catch {} return; }
    if (f < 0) return;
    const jefe = j.puesto === 1;

    if (typeof m !== "string") {
      const b = new Uint8Array(m);
      if (b.length < 2 || b.length > (jefe ? MAX_ANFITRION : MAX_INVITADO)) return this.enviar(ws, { t: "error", codigo: "tamano", mensaje: "Mensaje demasiado grande" });
      if (jefe && b[0] === 1) { // instantánea para todos los invitados
        for (const x of this.e.jugadores) if (x.puesto !== 1) { try { this.socketDe(x.puesto)?.send(m); } catch {} }
      } else if (jefe && b[0] === 2) { // mensaje: byte 1 = puesto (0 = todos)
        for (const x of this.e.jugadores) if (x.puesto !== 1 && (b[1] === 0 || b[1] === x.puesto)) { try { this.socketDe(x.puesto)?.send(m); } catch {} }
      } else if (!jefe && b[0] === 3) { // del invitado al anfitrión; el puesto lo pone la sala
        b[1] = j.puesto;
        try { this.socketDe(1)?.send(b); } catch {}
      }
      return;
    }
    if (m.length > 1024) return;
    let o;
    try { o = JSON.parse(m); } catch { return; }
    if (o?.t === "ping") return this.enviar(ws, { t: "pong", n: Number(o.n) || 0 });
    if (o?.t === "salir") { await this.quitar(j, "anfitrion_salio"); try { ws.close(1000, "salir"); } catch {} return; }
    if (o?.t === "chat") {
      const texto = limpiar(o.texto, MAX_CHAT);
      if (texto) this.difundir({ t: "chat", puesto: j.puesto, nombre: j.nombre, texto });
    }
  }

  async webSocketClose(ws, code) { await this.caida(ws); try { ws.close(code === 1005 || code === 1006 ? 1000 : code, "ok"); } catch {} }
  async webSocketError(ws) { await this.caida(ws); }

  async caida(ws) {
    const j = this.jugadorDe(ws);
    if (!j || !j.conectado) return;
    if (this.ctx.getWebSockets("p" + j.puesto).some((w) => w !== ws && w.readyState === 1)) return; // reemplazo
    j.conectado = false;
    j.desde = Date.now();
    await this.guardar();
    this.difundir({ t: "jugadores", jugadores: this.vista() });
    await this.alarma();
  }

  async alarm() {
    if (!this.e) return;
    const ahora = Date.now();
    if (!this.e.jugadores.length && ahora - this.e.creada >= VIDA_SIN_USO_MS) return this.cerrar("sin_uso");
    for (const j of this.e.jugadores.filter((x) => !x.conectado && ahora - x.desde >= GRACIA_MS)) {
      await this.quitar(j, "anfitrion_perdido");
      if (!this.e) return;
    }
    await this.alarma();
  }
}
