// vitra-render <archivo.vitra>
// Regenera meta.json, preview.png y full.png con el mismo dibujado que la app.
import Foundation

@main struct VitraRender {
    @MainActor static func main() {
        guard CommandLine.arguments.count > 1 else { print("uso: vitra-render <archivo.vitra>"); exit(2) }
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let m = BoardModel()
        m.load(url)
        if m.errorMessage == nil { m.write(to: url) }
        if let e = m.errorMessage { FileHandle.standardError.write(Data((e + "\n").utf8)); exit(1) }
    }
}
