import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        if let u = urls.first(where: { $0.pathExtension == "vitra" }) {
            Task { @MainActor in BoardModel.shared.load(u) }
        }
    }
}

@main
struct VitraApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    private var m: BoardModel { BoardModel.shared }

    var body: some Scene {
        Window("Vitra", id: "board") {
            BoardView()
                .background(TransparentWindow())
                .frame(minWidth: 760, minHeight: 480)
        }
        .windowStyle(.hiddenTitleBar)
        .windowBackgroundDragBehavior(.disabled)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Nueva pizarra") { m.newBoard() }.keyboardShortcut("n")
                Button("Abrir…") { m.openPanel() }.keyboardShortcut("o")
            }
            CommandGroup(replacing: .saveItem) {
                Button("Guardar") { m.save() }.keyboardShortcut("s")
                Button("Guardar como…") { m.saveAs() }.keyboardShortcut("s", modifiers: [.command, .shift])
            }
            CommandGroup(replacing: .importExport) {
                Button("Exportar PNG…") { m.exportPNG() }.keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Exportar PDF…") { m.exportPDF() }.keyboardShortcut("e", modifiers: [.command, .option, .shift])
            }
            CommandGroup(replacing: .undoRedo) {
                Button("Deshacer") { m.undo() }.keyboardShortcut("z")
                Button("Rehacer") { m.redo() }.keyboardShortcut("z", modifiers: [.command, .shift])
            }
        }
    }
}

/// Hace la ventana totalmente transparente (se ve el escritorio detrás).
struct TransparentWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.styleMask.insert(.fullSizeContentView)
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
