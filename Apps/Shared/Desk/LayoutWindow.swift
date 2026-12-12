import SwiftUI
import GrandOSCCore

/// Layout des Pults als 2D-Gitter: Zellen antippen oder mit einem Rechteck ueberstreichen.
struct LayoutWindow: View {
    @Environment(AppModel.self) private var model
    @Environment(ThemeStore.self) private var theme
    @State private var band: (from: CGPoint, to: CGPoint)?

    var body: some View {
        VStack(spacing: 8) {
            slotRow(.layout, title: "Layout") { model.desk(.runtime(.loadLayout(slot: $0))) }
            HStack(spacing: 8) {
                canvas
                MasterBank()
            }
            slotRow(.group, title: "Gruppen") { model.desk(.recallGroup($0)) }
            slotRow(.preset, title: "Phaser") { model.desk(.recallPreset($0)) }
        }
    }

    private func slotRow(_ kind: SlotKind, title: LocalizedStringKey, action: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 5) {
            Text(title).font(.system(size: 11, weight: .semibold)).frame(width: 62, alignment: .leading)
            ForEach(1...8, id: \.self) { i in
                let info = model.deskSlots[kind]?[i]
                DeskKey(title: info?.name ?? "\(i)", tint: info?.color?.swiftUI, lit: info != nil,
                        onDown: { if info != nil { action(i) } })
                    .opacity(info == nil ? 0.4 : 1)
            }
            if kind == .group {
                DeskKey(title: "Clear", onDown: { model.desk(.command("Clear")) })
            }
        }
        .frame(height: 38)
    }

    private var canvas: some View {
        GeometryReader { g in
            if let layout = model.deskLayout, !layout.cells.isEmpty {
                let geometry = LayoutGeometry(cells: Array(layout.cells.values))
                let area = fit(aspect: geometry.aspect, in: g.size)
                ZStack(alignment: .topLeading) {
                    Canvas { context, _ in draw(context, layout: layout, geometry: geometry, area: area) }
                    if let band {
                        let r = CGRect(x: min(band.from.x, band.to.x), y: min(band.from.y, band.to.y),
                                       width: abs(band.from.x - band.to.x), height: abs(band.from.y - band.to.y))
                        Rectangle().stroke(theme.palette.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                            .frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                    }
                }
                .overlay {
                    TouchSurface(
                        onBegin: { p, _ in band = (p, p) },
                        onMove: { p, _ in band?.to = p },
                        onEnd: { select(layout: layout, geometry: geometry, area: area) })
                }
                .accessibilityLabel(Text("Layout \(layout.info.name)"))
            } else {
                Text(model.deskLayout == nil ? "Warte auf ein Layout vom Pult" : "Dieses Layout ist leer")
                    .font(.system(size: 13)).opacity(0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(theme.palette.panel, in: RoundedRectangle(cornerRadius: 8))
    }

    private func fit(aspect: Double, in size: CGSize) -> CGRect {
        let inset = CGSize(width: max(size.width - 16, 1), height: max(size.height - 16, 1))
        let width = min(inset.width, inset.height * aspect)
        let height = width / max(aspect, 0.001)
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }

    private func draw(_ context: GraphicsContext, layout: LayoutGrid, geometry: LayoutGeometry, area: CGRect) {
        for (index, f) in geometry.frames {
            guard let cell = layout.cells[index] else { continue }
            let r = CGRect(x: area.minX + f.x * area.width, y: area.minY + f.y * area.height,
                           width: f.width * area.width, height: f.height * area.height).insetBy(dx: 1, dy: 1)
            let path = Path(roundedRect: r, cornerRadius: 4)
            let color = cell.color?.swiftUI ?? theme.palette.key
            context.fill(path, with: .color(color.opacity(0.18 + 0.72 * (cell.dimmer ?? 0.3))))
            context.stroke(path, with: .color(cell.selected ? theme.palette.legend : .white.opacity(0.1)),
                           lineWidth: cell.selected ? 2.5 : 1)
            if r.width > 22 {
                context.draw(Text(verbatim: cell.label).font(.system(size: min(11, r.width / 3.4))).foregroundColor(theme.palette.legend),
                             at: CGPoint(x: r.midX, y: r.midY))
            }
        }
    }

    private func select(layout: LayoutGrid, geometry: LayoutGeometry, area: CGRect) {
        guard let band, area.width > 0, area.height > 0 else { return }
        self.band = nil
        func unit(_ p: CGPoint) -> (x: Double, y: Double) {
            ((p.x - area.minX) / area.width, (p.y - area.minY) / area.height)
        }
        let labels = geometry.hits(.init(from: unit(band.from), to: unit(band.to))).compactMap { layout.cells[$0]?.label }
        if !labels.isEmpty { model.desk(.selectFixtures(labels)) }
    }
}
