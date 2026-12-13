import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif


/// Meldet Beginn, Bewegung und Ende eines einzelnen Fingers in den Koordinaten der Flaeche.
/// iOS: eigene `UIView` mit `touchesBegan/Moved/Ended`, keine Gestenerkennung, also keine Wartezeit und kein Wettstreit mit anderen Gesten.
struct TouchSurface: View {
    var onBegin: (CGPoint, CGSize) -> Void
    var onMove: (CGPoint, CGSize) -> Void
    var onEnd: () -> Void

    var body: some View {
        #if os(iOS)
        TouchSurfaceRepresentable(onBegin: onBegin, onMove: onMove, onEnd: onEnd)
        #else
        GeometryReader { g in
            Color.clear.contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { v in
                        if v.translation == .zero { onBegin(v.location, g.size) } else { onMove(v.location, g.size) }
                    }
                    .onEnded { _ in onEnd() })
        }
        #endif
    }
}

#if os(iOS)
private struct TouchSurfaceRepresentable: UIViewRepresentable {
    var onBegin: (CGPoint, CGSize) -> Void
    var onMove: (CGPoint, CGSize) -> Void
    var onEnd: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let v = TouchView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = false   // je Flaeche ein Finger; mehrere Flaechen nebeneinander laufen parallel
        v.isExclusiveTouch = false
        return v
    }
    func updateUIView(_ v: TouchView, context: Context) { v.onBegin = onBegin; v.onMove = onMove; v.onEnd = onEnd }

    final class TouchView: UIView {
        var onBegin: ((CGPoint, CGSize) -> Void)?
        var onMove: ((CGPoint, CGSize) -> Void)?
        var onEnd: (() -> Void)?
        private var tracked: UITouch?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard tracked == nil, let t = touches.first else { return }
            tracked = t
            onBegin?(t.location(in: self), bounds.size)
        }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            guard let t = tracked, touches.contains(t) else { return }
            onMove?(t.location(in: self), bounds.size)
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
        private func finish(_ touches: Set<UITouch>) {
            guard let t = tracked, touches.contains(t) else { return }
            tracked = nil
            onEnd?()
        }
    }
}
#endif

