// Prueba del servidor de salas (con local.mjs andando): node prueba/salas.mjs [http://127.0.0.1:8790]
const base = process.argv[2] || "http://127.0.0.1:8790";
let mal = 0;
const ok = (c, m) => { console.log((c ? "  ok    " : "  FALLA ") + m); if (!c) mal++; };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(f, ms = 4000) { const t = Date.now(); while (Date.now() - t < ms) { if (f()) return true; await espera(20); } return false; }
function entrar(codigo, nombre, cid, llave) {
  const ws = new WebSocket(`${base.replace("http", "ws")}/api/sala/${codigo}?cid=${cid}&nombre=${nombre}${llave ? "&llave=" + llave : ""}`);
  ws.binaryType = "arraybuffer";
  const c = { ws, txt: [], bin: [], cierre: 0 };
  ws.onmessage = (e) => typeof e.data === "string" ? c.txt.push(JSON.parse(e.data)) : c.bin.push(new Uint8Array(e.data));
  ws.onclose = (e) => { c.cierre = e.code; };
  c.ve = (t, f = () => true) => c.txt.some((m) => m.t === t && f(m));
  return c;
}
const { codigo, llave } = await (await fetch(base + "/api/sala/nueva")).json();
ok(/^[A-Z]{5}$/.test(codigo) && llave, "crea sala con clave de 5 letras");
const antes = entrar(codigo, "Apurado", "cid-apurado");
ok(await hasta(() => antes.ve("error", (m) => m.codigo === "sin_anfitrion")), "sin anfitrión no se entra");
const falso = entrar(codigo, "Falso", "cid-falso-1", "otra");
ok(await hasta(() => falso.ve("error", (m) => m.codigo === "llave_invalida")), "una llave falsa no entra como anfitrión");
const a = entrar(codigo, "Ana", "cid-ana-001", llave);
ok(await hasta(() => a.ve("hola", (m) => m.anfitrion && m.puesto === 1)), "el anfitrión tiene el puesto 1");
const b = entrar(codigo, "Beto", "cid-beto-01"); await hasta(() => b.ve("hola"));
const c = entrar(codigo, "Caro", "cid-caro-01"); await hasta(() => c.ve("hola"));
ok(b.txt[0].puesto === 2 && c.txt[0].puesto === 3, "los invitados toman los puestos 2 y 3");
a.ws.send(new Uint8Array([1, 9, 9])); a.ws.send(new Uint8Array([2, 3, 7])); a.ws.send(new Uint8Array([2, 0, 8]));
ok(await hasta(() => c.bin.length === 3 && b.bin.length === 2), "instantánea a todos y mensaje dirigido solo a su puesto");
b.ws.send(new Uint8Array([3, 1, 5])); b.ws.send(new Uint8Array([1, 6, 6]));
ok(await hasta(() => a.bin.length === 1) && a.bin[0][1] === 2, "la sala pone el puesto real del invitado");
await espera(150);
ok(c.bin.length === 3, "un invitado no puede hacerse pasar por el anfitrión");
b.ws.send(JSON.stringify({ t: "chat", texto: "hola" }));
ok(await hasta(() => c.ve("chat", (m) => m.nombre === "Beto" && m.texto === "hola")), "chat");
const d = entrar(codigo, "Dani", "cid-dani-01"); await hasta(() => d.ve("hola"));
const e = entrar(codigo, "Eva", "cid-eva-001");
ok(await hasta(() => e.cierre === 4002), "la quinta persona no entra");
b.ws.close();
ok(await hasta(() => a.ve("jugadores", (m) => m.jugadores.some((x) => x.puesto === 2 && !x.conectado))), "avisa si alguien se cae");
const b2 = entrar(codigo, "Beto", "cid-beto-01");
ok(await hasta(() => b2.ve("hola", (m) => m.puesto === 2)), "al volver recupera su puesto");
const conOrigen = await fetch(base + "/api/sala/nueva", { headers: { Origin: "https://ejemplo.com" } });
ok(conOrigen.status === 403, "una página web ajena no puede usarlo");
a.ws.send(JSON.stringify({ t: "salir" }));
ok(await hasta(() => c.ve("cerrada") && b2.ve("cerrada")), "si el anfitrión sale, la sala se cierra");
const tarde = entrar(codigo, "Tarde", "cid-tarde-1");
ok(await hasta(() => tarde.ve("error", (m) => m.codigo === "sala_inexistente")), "la clave deja de servir");
console.log("RESULTADO:", mal ? "FALLAS=" + mal : "OK");
process.exit(mal ? 1 : 0);
