# Vitra

Pizarra para macOS hecha con SwiftUI y Liquid Glass (macOS 26). La pizarra es transparente y se dibuja con el trackpad.

- `Vitra/`: la app (proyecto de Xcode)
- `vitra-mcp/`: servidor MCP para que las IAs lean pizarras `.vitra` gastando pocos tokens

## App

- Dibujar: arrastra con clic, o mantén **Espacio** y mueve el dedo por el trackpad sin hacer clic
- Herramientas: lápiz, marcador, borrador, colores, grosor, deshacer y rehacer
- Fondos: transparente, vidrio esmerilado o blanco con cuadrícula de puntos
- Archivo: `.vitra` (⌘S / ⌘O), exportar PNG (⇧⌘E) y PDF (⌥⇧⌘E)

Para compilarla, abre `Vitra/Vitra.xcodeproj` en Xcode 26 y pulsa Run.

## Formato `.vitra`

Ver [vitra-mcp/README.md](vitra-mcp/README.md).
