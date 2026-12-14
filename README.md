<p align="center"><img src="docs/icon.png" width="128" alt="Vitra icon"></p>

# Vitra

A native macOS whiteboard built with **SwiftUI and Liquid Glass** (macOS 26), plus an **MCP server** that lets an AI read — and draw on — your boards while spending very few tokens.

<p align="center"><img src="docs/demo.png" width="640" alt="Sample board drawn with Vitra"></p>

## What's inside

| Part | Tech | Folder |
|---|---|---|
| Drawing app | Swift 5, SwiftUI, Liquid Glass | [`Vitra/`](Vitra/) |
| MCP server | Node.js, `@modelcontextprotocol/sdk` | [`vitra-mcp/`](vitra-mcp/) |
| Renderer | Swift (shares the drawing engine with the app) | [`vitra-mcp/renderer/`](vitra-mcp/renderer/) |

## App

- **Drawing**: drag with the mouse, or hold **Space** and move your finger on the trackpad without clicking.
- **Tools**: pen, marker, eraser, shapes (line, arrow, rectangle, ellipse, triangle, diamond; hold **Shift** for perfect proportions), colors, stroke width, undo and redo.
- **Backgrounds**: transparent, frosted glass, or white with a dot grid.
- **Files**: `.vitra` (⌘S / ⌘O), export to PNG (⇧⌘E) and PDF (⌥⇧⌘E).
- The toolbar adapts to the window width.

### Build

Requires macOS 26 and Xcode 26.

```bash
open Vitra/Vitra.xcodeproj    # then press Run
./scripts/package.sh          # builds dist/Vitra.zip (ad-hoc signed)
```

> The app is not notarized. If you download a prebuilt copy, right-click it → **Open** the first time.

## MCP server

Lets Claude and other AIs read `.vitra` boards for roughly 350–1400 tokens (compressed JPEG), zoom into a region, request simplified SVG, or create and write on boards. Setup and tools are in [`vitra-mcp/README.md`](vitra-mcp/README.md).

```bash
cd vitra-mcp && npm install
claude mcp add vitra -s user -- node "$PWD/index.js"
```

## `.vitra` format

A macOS package (folder) containing `board.json`, `meta.json`, `preview.png` and `full.png`. Strokes store flat points rounded to 0.1 to keep files small. Details in [`vitra-mcp/README.md`](vitra-mcp/README.md#vitra-format). A sample board lives in [`examples/`](examples/).

## AI disclosure

Parts of this project's code were written with the help of an AI assistant (Claude); other parts were written by me. Every change the AI made was supervised and reviewed by me throughout development.

## License

[MIT](LICENSE)
