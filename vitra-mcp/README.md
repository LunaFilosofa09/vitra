# vitra-mcp

An MCP server that lets Claude, ChatGPT and other AIs read `.vitra` boards from the Vitra app while spending very few tokens.

## Tools

| Tool | Returns | Approx. cost |
|---|---|---|
| `list_boards` | One line per board (name, date, strokes, colors, path) | ~50 tokens/board |
| `get_board` | Compressed JPEG (512 / 768 / 1024 px) | ~350 / 800 / 1400 tokens |
| `zoom` | High-resolution crop of an area | ~300–800 tokens |
| `get_vectors` | Simplified SVG (Douglas-Peucker) | Depends on the drawing |
| `create_board` | Creates an empty board in `~/Documents/Vitra` (or `VITRA_HOME`) | Writes |
| `write_text` | Writes hand-drawn text (capitals, digits, punctuation, ñ) | Writes |
| `add_strokes` | Draws free strokes: lines, arrows, shapes | Writes |

Tools that write regenerate the images with `renderer/vitra-render`, a small Swift binary that uses the same drawing engine as the app. It is built automatically the first time if it doesn't exist.

Boards are found via Spotlight and in Documents, Desktop, Downloads and iCloud Drive.
To add more folders: `VITRA_DIRS=/path/one:/path/two`.

## Install

```bash
npm install
```

**Claude Code**
```bash
claude mcp add vitra -s user -- node /PATH/TO/vitra-mcp/index.js
```

**Claude Desktop** (`~/Library/Application Support/Claude/claude_desktop_config.json`)
```json
{ "mcpServers": { "vitra": { "command": "node", "args": ["/PATH/TO/vitra-mcp/index.js"] } } }
```

**ChatGPT**: ChatGPT's MCP connectors need a remote HTTP server; this one runs locally over stdio.
In the meantime, drag the `preview.png` from inside the `.vitra` into the chat (right-click → Show Package Contents).

## Vitra format

A `.vitra` is a folder (macOS package):

- `board.json`: strokes `{color:"#RRGGBB", width, opacity, points:[x0,y0,x1,y1,…], sharp?}` (`sharp` = hard corners, used for shapes)
- `meta.json`: title, dates, background, canvas size, stroke count, colors
- `preview.png`: longest side 1024 px, so AIs can understand the drawing
- `full.png`: longest side 2048 px, for zooming
