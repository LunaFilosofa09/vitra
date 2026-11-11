import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension UTType { static let vitra = UTType(exportedAs: "com.local.vitra.board") }

enum BoardBackground: String, CaseIterable, Codable { case clear, frosted, dots }

struct RGBA: Codable, Hashable {
    var r, g, b, a: Double
    init(_ c: Color) {
        let n = NSColor(c).usingColorSpace(.sRGB) ?? .white
        r = Double(n.redComponent); g = Double(n.greenComponent); b = Double(n.blueComponent); a = Double(n.alphaComponent)
    }
    var color: Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
    var hex: String { String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255)) }
    var luminance: Double { 0.2126 * r + 0.7152 * g + 0.0722 * b }
    // En JSON se guarda como "#RRGGBB" (compacto y legible para IAs)
    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        let v = Int(s.dropFirst(), radix: 16) ?? 0xFFFFFF
        r = Double((v >> 16) & 255) / 255; g = Double((v >> 8) & 255) / 255; b = Double(v & 255) / 255; a = 1
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(hex) }
}

struct Stroke: Identifiable, Codable {
    var id = UUID()
    var points: [CGPoint]
    var rgba: RGBA
    var width: CGFloat
    var opacity: Double
    var color: Color { rgba.color }

    init(points: [CGPoint], color: Color, width: CGFloat, opacity: Double) {
        self.points = points; rgba = RGBA(color); self.width = width; self.opacity = opacity
    }
    enum CodingKeys: String, CodingKey { case color, width, opacity, points }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        rgba = try c.decode(RGBA.self, forKey: .color)
        width = try c.decode(CGFloat.self, forKey: .width)
        opacity = try c.decode(Double.self, forKey: .opacity)
        let flat = try c.decode([Double].self, forKey: .points)
        points = stride(from: 0, to: flat.count - 1, by: 2).map { CGPoint(x: flat[$0], y: flat[$0 + 1]) }
    }
    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(rgba, forKey: .color)
        try c.encode(width, forKey: .width)
        try c.encode(opacity, forKey: .opacity)
        // puntos planos [x0,y0,x1,y1,...] redondeados a 0.1
        try c.encode(points.flatMap { [($0.x * 10).rounded() / 10, ($0.y * 10).rounded() / 10] }, forKey: .points)
    }
}

struct BoardFile: Codable {
    var format = "vitra"
    var version = 1
    var background: BoardBackground
    var width: Double
    var height: Double
    var strokes: [Stroke]
}

struct BoardMeta: Codable {
    var format = "vitra"
    var version = 1
    var title: String
    var app = "Vitra"
    var created: Date
    var modified: Date
    var background: BoardBackground
    var canvas: [String: Double]
    var strokeCount: Int
    var colors: [String]
    var files = [
        "preview.png": "Imagen de la pizarra (máx 1024 px). Úsala para entender el contenido.",
        "full.png": "Imagen en alta resolución (máx 2048 px) para hacer zoom.",
        "board.json": "Trazos vectoriales: points = [x0,y0,x1,y1,...] en puntos del lienzo."
    ]
}

// MARK: - Dibujo compartido (pantalla y exportación)

enum BoardRenderer {
    static func path(for pts: [CGPoint]) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: first)
        if pts.count == 1 { p.addLine(to: first); return p }
        for i in 1..<pts.count {
            let mid = CGPoint(x: (pts[i-1].x + pts[i].x) / 2, y: (pts[i-1].y + pts[i].y) / 2)
            p.addQuadCurve(to: mid, control: pts[i-1])
        }
        p.addLine(to: pts.last!)
        return p
    }

    static func draw(_ ctx: GraphicsContext, size: CGSize, strokes: [Stroke], dots: Bool) {
        if dots {
            let step: CGFloat = 24, r: CGFloat = 1.3
            var d = Path()
            var y = step / 2
            while y < size.height {
                var x = step / 2
                while x < size.width { d.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)); x += step }
                y += step
            }
            ctx.fill(d, with: .color(.black.opacity(0.22)))
        }
        for s in strokes {
            ctx.stroke(path(for: s.points), with: .color(s.color.opacity(s.opacity)),
                       style: StrokeStyle(lineWidth: s.width, lineCap: .round, lineJoin: .round))
        }
    }
}

struct StaticBoard: View {
    let strokes: [Stroke]; let bg: BoardBackground; let size: CGSize; let fill: Color?
    var body: some View {
        Canvas { ctx, sz in BoardRenderer.draw(ctx, size: sz, strokes: strokes, dots: bg == .dots) }
            .frame(width: size.width, height: size.height)
            .background(fill ?? .clear)
    }
}

// MARK: - Modelo

@MainActor @Observable
final class BoardModel {
    static let shared = BoardModel()
    init() {}

    var strokes: [Stroke] = []
    var redoStack: [Stroke] = []
    var current: Stroke?
    var bg: BoardBackground = .clear
    var boardSize: CGSize = CGSize(width: 1200, height: 800)
    var fileURL: URL?
    var created = Date()
    var errorMessage: String?

    var title: String { fileURL?.deletingPathExtension().lastPathComponent ?? "Sin título" }

    func undo() { if let s = strokes.popLast() { redoStack.append(s) } }
    func redo() { if let s = redoStack.popLast() { strokes.append(s) } }

    func newBoard() {
        strokes = []; redoStack = []; current = nil; fileURL = nil; created = Date()
    }

    /// Fondo que se usa para las imágenes: el blanco de puntos, o un fondo
    /// que contraste con los trazos cuando la pizarra es transparente.
    private var exportFill: Color {
        if bg == .dots { return .white }
        let lum = strokes.isEmpty ? 0 : strokes.map(\.rgba.luminance).reduce(0, +) / Double(strokes.count)
        return lum > 0.6 ? Color(white: 0.12) : .white
    }

    private func png(maxSide: CGFloat, fill: Color?) -> Data? {
        let r = ImageRenderer(content: StaticBoard(strokes: strokes, bg: bg, size: boardSize, fill: fill))
        r.scale = maxSide / max(boardSize.width, boardSize.height, 1)
        guard let cg = r.cgImage else { return nil }
        return NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
    }

    // MARK: Guardar / abrir

    func save() { if let u = fileURL { write(to: u) } else { saveAs() } }

    func saveAs() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.vitra]
        p.nameFieldStringValue = title == "Sin título" ? "Pizarra.vitra" : title + ".vitra"
        if p.runModal() == .OK, let u = p.url { write(to: u) }
    }

    func write(to url: URL) {
        do {
            let enc = JSONEncoder()
            enc.dateEncodingStrategy = .iso8601
            let file = BoardFile(background: bg, width: boardSize.width, height: boardSize.height, strokes: strokes)
            let meta = BoardMeta(title: url.deletingPathExtension().lastPathComponent, created: created, modified: Date(),
                                 background: bg, canvas: ["width": boardSize.width, "height": boardSize.height],
                                 strokeCount: strokes.count, colors: Array(Set(strokes.map(\.rgba.hex))).sorted())
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            var files: [String: FileWrapper] = [
                "board.json": FileWrapper(regularFileWithContents: try JSONEncoder().encode(file)),
                "meta.json": FileWrapper(regularFileWithContents: try enc.encode(meta)),
            ]
            if let d = png(maxSide: 1024, fill: exportFill) { files["preview.png"] = FileWrapper(regularFileWithContents: d) }
            if let d = png(maxSide: 2048, fill: exportFill) { files["full.png"] = FileWrapper(regularFileWithContents: d) }
            try FileWrapper(directoryWithFileWrappers: files).write(to: url, options: .atomic, originalContentsURL: nil)
            fileURL = url
        } catch { errorMessage = "No se pudo guardar: \(error.localizedDescription)" }
    }

    func openPanel() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.vitra]
        p.treatsFilePackagesAsDirectories = false
        if p.runModal() == .OK, let u = p.url { load(u) }
    }

    func load(_ url: URL) {
        do {
            let data = try Data(contentsOf: url.appendingPathComponent("board.json"))
            let file = try JSONDecoder().decode(BoardFile.self, from: data)
            strokes = file.strokes; redoStack = []; current = nil
            bg = file.background
            boardSize = CGSize(width: file.width, height: file.height)
            fileURL = url
            if let m = try? Data(contentsOf: url.appendingPathComponent("meta.json")) {
                let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
                created = (try? dec.decode(BoardMeta.self, from: m))?.created ?? Date()
            }
        } catch { errorMessage = "No se pudo abrir: \(error.localizedDescription)" }
    }

    // MARK: Exportar

    func exportPNG() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.png]
        p.nameFieldStringValue = title + ".png"
        guard p.runModal() == .OK, let u = p.url else { return }
        // PNG conserva la transparencia salvo en el modo de puntos
        if let d = png(maxSide: max(boardSize.width, boardSize.height) * 2, fill: bg == .dots ? .white : nil) {
            try? d.write(to: u)
        }
    }

    func exportPDF() {
        let p = NSSavePanel()
        p.allowedContentTypes = [.pdf]
        p.nameFieldStringValue = title + ".pdf"
        guard p.runModal() == .OK, let u = p.url else { return }
        let r = ImageRenderer(content: StaticBoard(strokes: strokes, bg: bg, size: boardSize, fill: bg == .dots ? .white : nil))
        r.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(u as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil); draw(ctx); ctx.endPDFPage(); ctx.closePDF()
        }
    }
}
