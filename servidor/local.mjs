// Servidor de salas en este PC: node local.mjs  (puerto 8790)
// Usa el wrangler que ya está instalado en el servidor de Escaramuza; si no está, `npm i -D wrangler` aquí.
import { existsSync } from "node:fs";
import { spawn } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const aqui = dirname(fileURLToPath(import.meta.url));
const w = [join(aqui, "node_modules/wrangler/bin/wrangler.js"),
  join(aqui, "../../laforja v20/servidor/node_modules/wrangler/bin/wrangler.js")].find(existsSync);
if (!w) { console.error("Falta wrangler: ejecuta `npm i -D wrangler` en esta carpeta."); process.exit(1); }
const p = spawn(process.execPath, [w, "dev", "--port", "8790", "--ip", "127.0.0.1"], { cwd: aqui, stdio: "inherit" });
p.on("exit", (c) => process.exit(c ?? 0));
for (const s of ["SIGINT", "SIGTERM"]) process.on(s, () => p.kill(s));
