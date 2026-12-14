import SwiftUI

enum Tool: String, CaseIterable {
    case pen, marker, eraser, line, arrow, rect, ellipse, triangle, diamond

    static let shapes: [Tool] = [.line, .arrow, .rect, .ellipse, .triangle, .diamond]
    var shape: ShapeKind? {
        switch self {
        case .line: .line
        case .arrow: .arrow
        case .rect: .rect
        case .ellipse: .ellipse
        case .triangle: .triangle
        case .diamond: .diamond
        default: nil
        }
    }
    var icon: String {
        switch self {
        case .pen: "pencil.tip"
        case .marker: "highlighter"
        case .eraser: "eraser"
        case .line: "line.diagonal"
        case .arrow: "arrow.up.right"
        case .rect: "rectangle"
        case .ellipse: "circle"
        case .triangle: "triangle"
        case .diamond: "diamond"
        }
    }
    var label: String {
        switch self {
        case .pen: "Lápiz"
        case .marker: "Marcador"
        case .eraser: "Borrador"
        case .line: "Línea"
        case .arrow: "Flecha"
        case .rect: "Rectángulo"
        case .ellipse: "Círculo / elipse"
        case .triangle: "Triángulo"
        case .diamond: "Rombo"
        }
    }
}

struct BoardView: View {
    @State private var m = BoardModel.shared
    @State private var tool: Tool = .pen
    @State private var color: Color = .white
    @State private var width: CGFloat = 4
    @State private var hoverDrawing = false   // mantener Espacio = dibujar sin hacer clic
    @State private var showColors = false
    @State private var showWidth = false
    @State private var shapeStart: CGPoint?
    @State private var lastShape: Tool = .rect
    @FocusState private var focused: Bool

    private let palette: [Color] = [.white, .black, .red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink]

    var body: some View {
        ZStack {
            board
            VStack {
                titlePill.padding(.top, 14)
                Spacer()
                toolbar.padding(.bottom, 18)
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(.space, phases: [.down, .up]) { press in
            if press.phase == .down, !hoverDrawing { hoverDrawing = true }
            else if press.phase == .up { hoverDrawing = false; finishStroke() }
            return .handled
        }
        .alert("Vitra", isPresented: Binding(get: { m.errorMessage != nil }, set: { if !$0 { m.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(m.errorMessage ?? "") }
    }

    private var titlePill: some View {
        Text(m.title)
            .font(.callout.weight(.medium))
            .padding(.horizontal, 14).padding(.vertical, 6)
            .glassEffect(.regular, in: .capsule)
    }

    // MARK: - Pizarra

    private var board: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return Canvas { ctx, size in
            BoardRenderer.draw(ctx, size: size, strokes: m.strokes + (m.current.map { [$0] } ?? []), dots: m.bg == .dots)
        }
        // casi invisible: necesario para que la ventana reciba los clics en vez de dejarlos pasar
        .background(m.bg == .dots ? Color.white : Color.white.opacity(m.bg == .frosted ? 0 : 0.012))
        .glassEffect(m.bg == .frosted ? .regular : .clear, in: shape)
        .overlay(shape.strokeBorder(.white.opacity(0.18), lineWidth: 1))
        .clipShape(shape)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { m.boardSize = $0 }
        .padding(6)
        .contentShape(shape)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { add(CGPoint(x: $0.location.x - 6, y: $0.location.y - 6)) }
                .onEnded { _ in finishStroke() }
        )
        .onContinuousHover(coordinateSpace: .local) { phase in
            guard hoverDrawing, case .active(let p) = phase else { return }
            add(CGPoint(x: p.x - 6, y: p.y - 6))
        }
    }

    // MARK: - Lógica de dibujo

    private func add(_ p: CGPoint) {
        if tool == .eraser {
            let r = max(width * 3, 12)
            let before = m.strokes.count
            m.strokes.removeAll { s in s.points.contains { hypot($0.x - p.x, $0.y - p.y) < r + s.width / 2 } }
            if m.strokes.count != before { m.redoStack.removeAll() }
            return
        }
        if let kind = tool.shape {
            if shapeStart == nil { shapeStart = p }
            let pts = ShapeBuilder.points(kind, from: shapeStart!, to: p,
                                          constrain: NSEvent.modifierFlags.contains(.shift), width: width)
            m.current = Stroke(points: pts, color: color, width: width, opacity: 1, sharp: kind != .ellipse)
            return
        }
        if m.current == nil {
            m.current = Stroke(points: [p], color: color,
                               width: tool == .marker ? width * 4 : width,
                               opacity: tool == .marker ? 0.35 : 1)
        } else if let last = m.current?.points.last, hypot(last.x - p.x, last.y - p.y) > 0.8 {
            m.current?.points.append(p)
        }
    }

    private func finishStroke() {
        shapeStart = nil
        if let c = m.current, tool.shape == nil || hypot((c.points.map(\.x).max() ?? 0) - (c.points.map(\.x).min() ?? 0), (c.points.map(\.y).max() ?? 0) - (c.points.map(\.y).min() ?? 0)) > 3 { m.strokes.append(c); m.redoStack.removeAll() }
        m.current = nil
    }

    // MARK: - Barra de herramientas Liquid Glass

    /// La barra se adapta al ancho: pasa por 4 versiones, de completa a compacta.
    private var toolbar: some View {
        ViewThatFits(in: .horizontal) {
            bar(palette: false, slider: false, history: false)
            bar(palette: true, slider: false, history: false)
            bar(palette: true, slider: true, history: false)
            bar(palette: true, slider: true, history: true)
        }
        .padding(.horizontal, 12)
        .overlay(alignment: .top) {
            if hoverDrawing {
                Text("Dibujando con el trackpad · suelta Espacio para parar")
                    .font(.caption).padding(.horizontal, 12).padding(.vertical, 6)
                    .glassEffect(.regular, in: .capsule)
                    .offset(y: -40)
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: hoverDrawing)
    }

    /// `palette`/`slider`/`history` = true → esa parte va colapsada en un botón.
    private func bar(palette collapsePalette: Bool, slider collapseSlider: Bool, history collapseAll: Bool) -> some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                if !collapseAll { fileGroup }

                HStack(spacing: 4) {
                    toolButton(.pen, "pencil.tip")
                    toolButton(.marker, "highlighter")
                    shapeMenu
                    toolButton(.eraser, "eraser")
                }
                .padding(6)
                .glassEffect(.regular.interactive(), in: .capsule)

                if collapsePalette { compactColor } else { fullPalette }
                if collapseSlider { compactWidth } else { fullWidth }

                if collapseAll { moreMenu } else { historyGroup }
            }
        }
    }

    private var fileGroup: some View {
        HStack(spacing: 4) {
            iconButton("folder", "Abrir (⌘O)") { m.openPanel() }
            iconButton("square.and.arrow.down", "Guardar .vitra (⌘S)") { m.save() }
            Menu {
                Button("PNG…") { m.exportPNG() }
                Button("PDF…") { m.exportPDF() }
            } label: {
                Image(systemName: "square.and.arrow.up").font(.system(size: 14, weight: .medium)).frame(width: 30, height: 30)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
            .help("Exportar")
        }
        .padding(6)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private func pick(_ c: Color) {
        withAnimation(.snappy) { color = c; if tool == .eraser { tool = .pen } }
    }

    private func swatch(_ c: Color) -> some View {
        Circle()
            .fill(c)
            .frame(width: 20, height: 20)
            .overlay(Circle().strokeBorder(.white.opacity(color == c ? 0.95 : 0.25), lineWidth: color == c ? 2.5 : 1))
            .scaleEffect(color == c ? 1.15 : 1)
            .onTapGesture { pick(c) }
    }

    private var fullPalette: some View {
        HStack(spacing: 6) {
            ForEach(palette, id: \.self) { swatch($0) }
            ColorPicker("", selection: $color, supportsOpacity: false).labelsHidden()
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var compactColor: some View {
        Button { showColors.toggle() } label: {
            Circle().fill(color).frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(.white.opacity(0.9), lineWidth: 2))
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .padding(6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .help("Color")
        .popover(isPresented: $showColors) {
            VStack(spacing: 10) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(22), spacing: 8), count: 5), spacing: 8) {
                    ForEach(palette, id: \.self) { swatch($0) }
                }
                ColorPicker("Otro color", selection: $color, supportsOpacity: false)
            }
            .padding(14)
        }
    }

    private var fullWidth: some View {
        HStack(spacing: 8) {
            Image(systemName: "scribble").font(.caption)
            Slider(value: $width, in: 1...24).frame(width: 80)
            Text("\(Int(width))").monospacedDigit().font(.caption).frame(width: 18)
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    private var compactWidth: some View {
        Button { showWidth.toggle() } label: {
            Image(systemName: "scribble").font(.system(size: 14, weight: .medium)).frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .padding(6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .help("Grosor")
        .popover(isPresented: $showWidth) {
            HStack(spacing: 8) {
                Slider(value: $width, in: 1...24).frame(width: 140)
                Text("\(Int(width))").monospacedDigit().font(.caption).frame(width: 20)
            }
            .padding(14)
        }
    }

    private var historyGroup: some View {
        HStack(spacing: 4) {
            iconButton("arrow.uturn.backward", "Deshacer (⌘Z)", disabled: m.strokes.isEmpty) { m.undo() }
            iconButton("arrow.uturn.forward", "Rehacer (⇧⌘Z)", disabled: m.redoStack.isEmpty) { m.redo() }
            iconButton(bgIcon, "Fondo: transparente → esmerilado → blanco con puntos") { cycleBackground() }
            iconButton("trash", "Borrar todo", disabled: m.strokes.isEmpty) { clearAll() }
        }
        .padding(6)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    /// Versión mínima: archivo, historial y fondo en un solo menú.
    private var moreMenu: some View {
        Menu {
            Button("Abrir…", systemImage: "folder") { m.openPanel() }
            Button("Guardar", systemImage: "square.and.arrow.down") { m.save() }
            Button("Exportar PNG…", systemImage: "photo") { m.exportPNG() }
            Button("Exportar PDF…", systemImage: "doc") { m.exportPDF() }
            Divider()
            Button("Deshacer", systemImage: "arrow.uturn.backward") { m.undo() }.disabled(m.strokes.isEmpty)
            Button("Rehacer", systemImage: "arrow.uturn.forward") { m.redo() }.disabled(m.redoStack.isEmpty)
            Button("Cambiar fondo", systemImage: bgIcon) { cycleBackground() }
            Button("Borrar todo", systemImage: "trash") { clearAll() }.disabled(m.strokes.isEmpty)
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 14, weight: .medium)).frame(width: 30, height: 30)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .padding(6)
        .glassEffect(.regular.interactive(), in: .capsule)
        .help("Más")
    }

    private var bgIcon: String {
        m.bg == .clear ? "square.dashed" : m.bg == .frosted ? "square.fill" : "circle.grid.3x3"
    }

    private func cycleBackground() {
        withAnimation(.smooth) {
            let all = BoardBackground.allCases
            m.bg = all[(all.firstIndex(of: m.bg)! + 1) % all.count]
            if m.bg == .dots && color == .white { color = .black }
        }
    }

    private func clearAll() { withAnimation { m.strokes.removeAll(); m.redoStack.removeAll() } }

    private var shapeMenu: some View {
        let active = tool.shape != nil
        let shown = active ? tool : lastShape
        return Menu {
            ForEach(Tool.shapes, id: \.self) { t in
                Button { withAnimation(.snappy) { tool = t; lastShape = t } } label: { Label(t.label, systemImage: t.icon) }
            }
            Text("Mantén ⇧ para cuadrado, círculo o 45°")
        } label: {
            Image(systemName: shown.icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 34, height: 30)
                .background(active ? AnyShapeStyle(.white.opacity(0.25)) : AnyShapeStyle(.clear), in: .capsule)
        } primaryAction: {
            withAnimation(.snappy) { tool = shown }
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .help("Figuras: \(shown.label) (⇧ = proporcional)")
    }

    private func toolButton(_ t: Tool, _ icon: String) -> some View {
        Button { withAnimation(.snappy) { tool = t } } label: {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 34, height: 30)
                .background(tool == t ? AnyShapeStyle(.white.opacity(0.25)) : AnyShapeStyle(.clear), in: .capsule)
        }
        .buttonStyle(.plain)
        .help(t.label)
    }

    private func iconButton(_ icon: String, _ help: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 14, weight: .medium)).frame(width: 30, height: 30)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .help(help)
    }
}
