import SwiftUI
import GrandOSCCore

/// Rasterflaeche einer Seite. Live Mode: Widgets bedienen. Edit Mode: verschieben, vergroessern, auswaehlen.
struct CanvasView: View {
    @Environment(AppModel.self) private var model
    var pageID: UUID?
    /// Nur dieser Spaltenbereich der Seite wird gezeigt (Sektion eines Mehrgeraete-Pults).
    var columns: Range<Int>?
    private var page: LayoutPage {
        model.layout.pages.first { $0.id == (pageID ?? model.selectedPageID) } ?? model.currentPage
    }

    var body: some View {
        GeometryReader { geo in
            let dim = model.layout.dimensions(ofPage: page.id)
            let cols = dim.columns, rows = dim.rows
            // Zellen duerfen hoeher als breit sein, damit Flaeche genutzt wird (Seitenverhaeltnis begrenzt).
            let visible = columns.map { $0.count } ?? cols
            let lower = columns?.lowerBound ?? 0
            let cw = max(geo.size.width / CGFloat(visible), 1)
            let full = cols > 100
            let ch = full ? max(geo.size.height / CGFloat(rows), 8) : model.layoutEditorEnabled
                ? max(min(geo.size.height / CGFloat(rows), cw * 1.7), cw * 0.6)
                : max(min(geo.size.height / CGFloat(rows), cw * 1.05), 8)
            let cell = CGSize(width: cw, height: ch)
            ZStack(alignment: .topLeading) {
                if model.editMode { GridBackdrop(cols: cols, rows: rows, cell: cell) }
                ForEach(Array((page.groups ?? []).enumerated()), id: \.offset) { _, g in
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(Color.black.opacity(0.32))
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).stroke(Color.white.opacity(0.045), lineWidth: 1))
                        .overlay(alignment: .top) { Rectangle().fill(Color.black.opacity(0.5)).frame(height: 1).padding(.horizontal, 2) }
                        .frame(width: CGFloat(g.cols) * cell.width, height: CGFloat(g.rows) * cell.height)
                        .offset(x: CGFloat(g.col) * cell.width, y: CGFloat(g.row) * cell.height)
                        .allowsHitTesting(false)
                }
                ForEach(page.widgets) { w in
                    PlacedWidget(widget: w, cell: cell)
                }
            }
            .frame(width: cell.width * CGFloat(cols), height: cell.height * CGFloat(rows), alignment: .topLeading)
            .offset(x: -CGFloat(lower) * cell.width)
            .frame(width: cell.width * CGFloat(visible), height: cell.height * CGFloat(rows), alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .onTapGesture { if model.editMode { model.selectedWidgetID = nil } }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(model.layoutEditorEnabled ? 8 : 0)
        .overlay {
            if model.editMode {
                RoundedRectangle(cornerRadius: 6).stroke(Theme.edit, lineWidth: 2).allowsHitTesting(false)
            }
        }
    }
}

private struct GridBackdrop: View {
    let cols: Int, rows: Int, cell: CGSize

    var body: some View {
        Canvas { ctx, size in
            var path = Path()
            for c in 0...cols { path.move(to: CGPoint(x: CGFloat(c) * cell.width, y: 0)); path.addLine(to: CGPoint(x: CGFloat(c) * cell.width, y: CGFloat(rows) * cell.height)) }
            for r in 0...rows { path.move(to: CGPoint(x: 0, y: CGFloat(r) * cell.height)); path.addLine(to: CGPoint(x: CGFloat(cols) * cell.width, y: CGFloat(r) * cell.height)) }
            ctx.stroke(path, with: .color(Theme.edit.opacity(0.18)), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }
}

private struct PlacedWidget: View {
    @Environment(AppModel.self) private var model
    let widget: PanelWidget
    let cell: CGSize
    @State private var dragOffset: CGSize = .zero
    @State private var resizeOffset: CGSize = .zero

    private var gap: CGFloat { model.layoutEditorEnabled ? 4 : (cell.width < 12 ? 3 : (cell.width < 20 ? 1.5 : 2.5)) }

    private var moveTarget: (col: Int, row: Int) {
        (widget.rect.col + Int((dragOffset.width / cell.width).rounded()),
         widget.rect.row + Int((dragOffset.height / cell.height).rounded()))
    }

    private var resizeTarget: (cols: Int, rows: Int) {
        (max(1, widget.rect.cols + Int((resizeOffset.width / cell.width).rounded())),
         max(1, widget.rect.rows + Int((resizeOffset.height / cell.height).rounded())))
    }

    private var ghostRect: GridRect? {
        if dragOffset != .zero {
            let t = moveTarget
            return GridRect(col: t.col, row: t.row, cols: widget.rect.cols, rows: widget.rect.rows)
        }
        if resizeOffset != .zero {
            let t = resizeTarget
            return GridRect(col: widget.rect.col, row: widget.rect.row, cols: t.cols, rows: t.rows)
        }
        return nil
    }

    var body: some View {
        let r = widget.rect
        let selected = model.selectedWidgetID == widget.id
        ZStack(alignment: .bottomTrailing) {
            WidgetContentView(widget: widget)
            if model.editMode {
                Rectangle().fill(Color.white.opacity(0.001))   // faengt Gesten im Edit Mode
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selected ? Theme.edit : Theme.edit.opacity(0.45), lineWidth: selected ? 3 : 1.5)
                if selected { resizeHandle }
            }
        }
        .frame(width: CGFloat(r.cols) * cell.width - gap * 2, height: CGFloat(r.rows) * cell.height - gap * 2)
        .offset(x: CGFloat(r.col) * cell.width + gap + dragOffset.width, y: CGFloat(r.row) * cell.height + gap + dragOffset.height)
        .zIndex(dragOffset != .zero || resizeOffset != .zero ? 2 : 0)
        .gesture(model.editMode ? moveGesture : nil)
        .onTapGesture {
            guard model.editMode else { return }
            if model.selectedWidgetID == widget.id { model.inspectorOpen = true }
            else { model.selectedWidgetID = widget.id }
        }
        .background(alignment: .topLeading) { ghost }
    }

    @ViewBuilder private var ghost: some View {
        if let g = ghostRect {
            let ok = model.layout.canPlace(g, onPage: model.selectedPageID, ignoring: widget.id)
            RoundedRectangle(cornerRadius: 12)
                .fill((ok ? Theme.edit : Theme.error).opacity(0.22))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(ok ? Theme.edit : Theme.error, style: StrokeStyle(lineWidth: 2, dash: [6, 4])))
                .frame(width: CGFloat(g.cols) * cell.width - gap * 2, height: CGFloat(g.rows) * cell.height - gap * 2)
                .offset(x: CGFloat(g.col - widget.rect.col) * cell.width - dragOffset.width,
                        y: CGFloat(g.row - widget.rect.row) * cell.height - dragOffset.height)
        }
    }

    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 6)
            .onChanged { g in
                model.selectedWidgetID = widget.id
                dragOffset = g.translation
            }
            .onEnded { _ in
                let t = moveTarget
                model.moveWidget(widget.id, col: t.col, row: t.row)
                dragOffset = .zero
            }
    }

    private var resizeHandle: some View {
        Image(systemName: "arrow.up.left.and.arrow.down.right")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Theme.edit, in: Circle())
            .padding(2)
            .highPriorityGesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { resizeOffset = $0.translation }
                    .onEnded { _ in
                        let t = resizeTarget
                        model.resizeWidget(widget.id, cols: t.cols, rows: t.rows)
                        resizeOffset = .zero
                    })
            .accessibilityLabel("Groesse aendern")
    }
}
