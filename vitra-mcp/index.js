#!/usr/bin/env node
// vitra-mcp — deja que Claude, ChatGPT u otras IAs lean pizarras .vitra
// gastando pocos tokens: lista → imagen pequeña → zoom solo si hace falta.
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { z } from "zod";
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";

const HOME = os.homedir();
const EXTRA_DIRS = (process.env.VITRA_DIRS || "").split(":").filter(Boolean);
const SCAN_DIRS = [...EXTRA_DIRS, "Documents", "Desktop", "Downloads", "Library/Mobile Documents/com~apple~CloudDocs"]
  .map((d) => (path.isAbsolute(d) ? d : path.join(HOME, d)));
const TMP = fs.mkdtempSync(path.join(os.tmpdir(), "vitra-mcp-"));

// ---------- Búsqueda de pizarras ----------

function scan(dir, depth, out) {
  if (depth < 0) return;
  let entries;
  try { entries = fs.readdirSync(dir, { withFileTypes: true }); } catch { return; }
  for (const e of entries) {
    if (!e.isDirectory() || e.name.startsWith(".") || e.name === "node_modules") continue;
    const p = path.join(dir, e.name);
    if (e.name.endsWith(".vitra")) out.add(p);
    else scan(p, depth - 1, out);
  }
}

function findBoards() {
  const found = new Set();
  try {
    const r = execFileSync("mdfind", ['kMDItemFSName == "*.vitra"'], { encoding: "utf8", timeout: 4000 });
    r.split("\n").filter((l) => l.endsWith(".vitra")).forEach((l) => found.add(l));
  } catch {}
  SCAN_DIRS.forEach((d) => scan(d, 4, found));
  return [...found]
    .filter((p) => fs.existsSync(path.join(p, "board.json")))
    .map((p) => ({ path: p, meta: readMeta(p) }))
    .sort((a, b) => String(b.meta.modified).localeCompare(String(a.meta.modified)));
}

function readMeta(p) {
  try { return JSON.parse(fs.readFileSync(path.join(p, "meta.json"), "utf8")); }
  catch { return { title: path.basename(p, ".vitra") }; }
}

function resolve(name) {
  if (name.endsWith(".vitra") && fs.existsSync(name)) return name;
  const all = findBoards();
  const n = name.toLowerCase().replace(/\.vitra$/, "");
  const hit = all.find((b) => path.basename(b.path, ".vitra").toLowerCase() === n)
    || all.find((b) => path.basename(b.path, ".vitra").toLowerCase().includes(n));
  if (!hit) throw new Error(`No encontré la pizarra "${name}". Usa list_boards para ver las disponibles.`);
  return hit.path;
}

// ---------- Imágenes (con sips, incluido en macOS) ----------

function imageSize(file) {
  const out = execFileSync("sips", ["-g", "pixelWidth", "-g", "pixelHeight", file], { encoding: "utf8" });
  return { w: +out.match(/pixelWidth: (\d+)/)[1], h: +out.match(/pixelHeight: (\d+)/)[1] };
}

// Devuelve JPEG (mucho más ligero que PNG) con el lado mayor <= maxSide
function toJpeg(src, maxSide, crop) {
  const out = path.join(TMP, `${Date.now()}-${Math.random().toString(36).slice(2)}.jpg`);
  let input = src;
  if (crop) { // sips aplica -Z antes que -c, así que recortamos en un paso aparte
    input = out.replace(/\.jpg$/, "-crop.png");
    execFileSync("sips", ["-c", String(crop.h), String(crop.w), "--cropOffset", String(crop.y), String(crop.x), src, "--out", input], { stdio: "ignore" });
  }
  execFileSync("sips", ["-Z", String(maxSide), "-s", "format", "jpeg", "-s", "formatOptions", "70", input, "--out", out], { stdio: "ignore" });
  if (crop) fs.unlinkSync(input);
  const data = fs.readFileSync(out).toString("base64");
  fs.unlinkSync(out);
  return { type: "image", data, mimeType: "image/jpeg" };
}

// ---------- Vectores simplificados ----------

function rdp(pts, eps) {
  if (pts.length < 3) return pts;
  const [a, b] = [pts[0], pts[pts.length - 1]];
  let idx = 0, dmax = 0;
  for (let i = 1; i < pts.length - 1; i++) {
    const p = pts[i];
    const num = Math.abs((b[1] - a[1]) * p[0] - (b[0] - a[0]) * p[1] + b[0] * a[1] - b[1] * a[0]);
    const d = num / (Math.hypot(b[0] - a[0], b[1] - a[1]) || 1);
    if (d > dmax) { dmax = d; idx = i; }
  }
  if (dmax <= eps) return [a, b];
  return [...rdp(pts.slice(0, idx + 1), eps).slice(0, -1), ...rdp(pts.slice(idx), eps)];
}

// ---------- Servidor ----------

const server = new McpServer({ name: "vitra", version: "1.0.0" });
const text = (t) => ({ content: [{ type: "text", text: t }] });

server.registerTool("list_boards", {
  description: "Lista las pizarras Vitra (.vitra) del Mac: nombre, fecha, nº de trazos y colores. Úsala primero; es muy barata.",
  inputSchema: { limit: z.number().int().min(1).max(100).optional().describe("Máximo de resultados (20 por defecto)") },
}, async ({ limit = 20 }) => {
  const boards = findBoards().slice(0, limit);
  if (!boards.length) return text("No hay pizarras .vitra. Guarda una desde Vitra con ⌘S.");
  return text(boards.map((b) => {
    const m = b.meta;
    return `${path.basename(b.path, ".vitra")} | ${String(m.modified || "").slice(0, 16).replace("T", " ")} | ${m.strokeCount ?? "?"} trazos | fondo ${m.background ?? "?"} | ${(m.colors || []).join(" ")} | ${b.path}`;
  }).join("\n"));
});

server.registerTool("get_board", {
  description: "Devuelve la imagen de una pizarra (JPEG comprimido). size 512 ≈ 350 tokens, 768 ≈ 800, 1024 ≈ 1400. Empieza pequeño y usa zoom para detalles.",
  inputSchema: {
    name: z.string().describe("Nombre de la pizarra (de list_boards) o ruta absoluta al .vitra"),
    size: z.number().int().min(256).max(1024).optional().describe("Lado mayor en píxeles (768 por defecto)"),
  },
}, async ({ name, size = 768 }) => {
  const p = resolve(name);
  const m = readMeta(p);
  const img = fs.existsSync(path.join(p, "preview.png")) ? path.join(p, "preview.png") : path.join(p, "full.png");
  const c = m.canvas || {};
  return { content: [
    { type: "text", text: `"${m.title}" · lienzo ${c.width}×${c.height} pt · ${m.strokeCount} trazos · fondo ${m.background}. Para zoom usa coordenadas del lienzo.` },
    toJpeg(img, size),
  ] };
});

server.registerTool("zoom", {
  description: "Recorta una zona de la pizarra en alta resolución para leer detalles (texto pequeño, etc.). Coordenadas en puntos del lienzo (ver get_board).",
  inputSchema: {
    name: z.string(),
    x: z.number().min(0), y: z.number().min(0),
    width: z.number().positive(), height: z.number().positive(),
    size: z.number().int().min(256).max(1024).optional().describe("Lado mayor del recorte (768 por defecto)"),
  },
}, async ({ name, x, y, width, height, size = 768 }) => {
  const p = resolve(name);
  const m = readMeta(p);
  const src = path.join(p, "full.png");
  const { w } = imageSize(src);
  const k = w / (m.canvas?.width || w);
  const crop = { x: Math.round(x * k), y: Math.round(y * k), w: Math.round(width * k), h: Math.round(height * k) };
  return { content: [toJpeg(src, size, crop)] };
});

server.registerTool("get_vectors", {
  description: "Devuelve los trazos como SVG simplificado (texto). Más caro que get_board; úsalo solo si necesitas geometría exacta o editar el dibujo.",
  inputSchema: {
    name: z.string(),
    tolerance: z.number().min(0.5).max(20).optional().describe("Simplificación en puntos: más alto = menos tokens (2 por defecto)"),
  },
}, async ({ name, tolerance = 2 }) => {
  const p = resolve(name);
  const b = JSON.parse(fs.readFileSync(path.join(p, "board.json"), "utf8"));
  const paths = b.strokes.map((s) => {
    const pts = [];
    for (let i = 0; i + 1 < s.points.length; i += 2) pts.push([s.points[i], s.points[i + 1]]);
    const d = rdp(pts, tolerance).map(([x, y], i) => `${i ? "L" : "M"}${Math.round(x)} ${Math.round(y)}`).join("");
    const op = s.opacity < 1 ? ` stroke-opacity="${s.opacity}"` : "";
    return `<path d="${d}" stroke="${s.color}" stroke-width="${s.width}"${op}/>`;
  });
  const bg = b.background === "dots" ? `<rect width="100%" height="100%" fill="#fff"/>` : "";
  return text(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${Math.round(b.width)} ${Math.round(b.height)}" fill="none" stroke-linecap="round" stroke-linejoin="round">${bg}${paths.join("")}</svg>`);
});

process.on("exit", () => fs.rmSync(TMP, { recursive: true, force: true }));
await server.connect(new StdioServerTransport());
