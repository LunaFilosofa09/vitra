# vitra-mcp

Servidor MCP para que Claude, ChatGPT y otras IAs lean pizarras `.vitra` de la app Vitra gastando pocos tokens.

## Herramientas

| Herramienta | Devuelve | Coste aprox. |
|---|---|---|
| `list_boards` | Una línea por pizarra (nombre, fecha, trazos, colores, ruta) | ~50 tokens/pizarra |
| `get_board` | JPEG comprimido (512 / 768 / 1024 px) | ~350 / 800 / 1400 tokens |
| `zoom` | Recorte en alta resolución de una zona | ~300–800 tokens |
| `get_vectors` | SVG simplificado (Douglas-Peucker) | Depende del dibujo |
| `create_board` | Crea una pizarra vacía en `~/Documents/Vitra` (o `VITRA_HOME`) | Escribe |
| `write_text` | Escribe texto a mano alzada (mayúsculas, números, signos, ñ) | Escribe |
| `add_strokes` | Dibuja trazos libres: líneas, flechas, figuras | Escribe |

Las herramientas que escriben regeneran las imágenes con `renderer/vitra-render`. Es un pequeño binario de Swift que usa el mismo motor de dibujo que la app, y se compila solo la primera vez si no existe.

Busca pizarras con Spotlight y en Documentos, Escritorio, Descargas e iCloud Drive.
Para añadir más carpetas: `VITRA_DIRS=/ruta/uno:/ruta/dos`.

## Instalar

```bash
npm install
```

**Claude Code**
```bash
claude mcp add vitra -s user -- node /RUTA/A/vitra-mcp/index.js
```

**Claude Desktop** (`~/Library/Application Support/Claude/claude_desktop_config.json`)
```json
{ "mcpServers": { "vitra": { "command": "node", "args": ["/RUTA/A/vitra-mcp/index.js"] } } }
```

**ChatGPT**: los conectores MCP de ChatGPT necesitan un servidor HTTP remoto; este funciona por stdio en local.
Mientras tanto, arrastra el `preview.png` de dentro del `.vitra` al chat (clic derecho → Mostrar contenido del paquete).

## Formato `.vitra`

Es una carpeta (paquete de macOS):

- `board.json`: trazos `{color:"#RRGGBB", width, opacity, points:[x0,y0,x1,y1,…]}`
- `meta.json`: título, fechas, fondo, tamaño del lienzo, número de trazos, colores
- `preview.png`: lado mayor de 1024 px, para que las IAs entiendan el dibujo
- `full.png`: lado mayor de 2048 px, para hacer zoom
