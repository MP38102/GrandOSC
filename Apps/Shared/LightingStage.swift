import SwiftUI
import SceneKit
import GrandOSCCore

/// 2D-Geraeteansicht: Draufsicht, Farbe und Pegel live, Ziehen setzt die Position, Antippen und Halten ist Flash.
struct Stage2DView: View {
    let light: LightingModel
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(Theme.surface)
                ForEach(light.fixtures) { f in
                    let l = light.look(of: f)
                    let pos = CGPoint(x: w / 2 + f.x / 8 * w, y: h / 2 + f.z / 6 * h)
                    VStack(spacing: 2) {
                        Circle().fill(l.color.opacity(0.15 + 0.85 * l.level))
                            .overlay(Circle().stroke(Theme.line, lineWidth: 1.5))
                            .frame(width: 38, height: 38)
                            .shadow(color: l.color.opacity(l.level), radius: 10 * l.level)
                        Text(f.name).font(.system(size: 9)).foregroundStyle(Theme.textMuted).lineLimit(1)
                    }
                    .position(pos)
                    .gesture(DragGesture(minimumDistance: 4).onChanged { v in
                        light.move(f.id, x: (v.location.x - w / 2) / w * 8, z: (v.location.y - h / 2) / h * 6)
                    })
                    .onLongPressGesture(minimumDuration: 0.01, pressing: { light.flashFixture(f.id, $0) }, perform: {})
                }
            }
        }
        .frame(minHeight: 300)
    }
}

/// 3D-Visualizer: Buehne mit Lichtkegeln. Farbe und Helligkeit aus dem Ausgabe-Frame, Mover folgen Pan und Tilt.
struct Stage3DView: View {
    let light: LightingModel
    var body: some View { SceneRepresentable(light: light).frame(minHeight: 320) }
}

@MainActor
private final class StageScene {
    let scene = SCNScene()
    var nodes: [UUID: SCNNode] = [:]

    init() {
        scene.background.contents = PlatformColor(red: 0.04, green: 0.045, blue: 0.055, alpha: 1)
        let floor = SCNFloor()
        floor.reflectivity = 0.05
        floor.firstMaterial?.diffuse.contents = PlatformColor(white: 0.08, alpha: 1)
        scene.rootNode.addChildNode(SCNNode(geometry: floor))
        let cam = SCNNode()
        cam.camera = SCNCamera()
        cam.position = SCNVector3(0, 3.5, 11)
        cam.eulerAngles = SCNVector3(-0.15, 0, 0)
        scene.rootNode.addChildNode(cam)
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 120
        scene.rootNode.addChildNode(amb)
    }

    func update(_ light: LightingModel) {
        for f in light.fixtures where nodes[f.id] == nil {
            let holder = SCNNode()
            holder.position = SCNVector3(f.x, f.y, f.z)
            let body = SCNNode(geometry: SCNBox(width: 0.3, height: 0.3, length: 0.3, chamferRadius: 0.04))
            body.geometry?.firstMaterial?.diffuse.contents = PlatformColor(white: 0.25, alpha: 1)
            holder.addChildNode(body)
            let cone = SCNCone(topRadius: 0.05, bottomRadius: 1.1, height: 6)
            let m = SCNMaterial(); m.lightingModel = .constant; m.isDoubleSided = true; m.blendMode = .add
            cone.materials = [m]
            let beam = SCNNode(geometry: cone)
            beam.name = "beam"
            beam.pivot = SCNMatrix4MakeTranslation(0, 3, 0) // Spitze am Geraet
            beam.position = SCNVector3(0, 0, 0)
            holder.addChildNode(beam)
            scene.rootNode.addChildNode(holder)
            nodes[f.id] = holder
        }
        let ids = Set(light.fixtures.map(\.id))
        for (id, n) in nodes where !ids.contains(id) { n.removeFromParentNode(); nodes[id] = nil }
        for f in light.fixtures {
            guard let n = nodes[f.id], let beam = n.childNode(withName: "beam", recursively: false) else { continue }
            n.position = SCNVector3(f.x, f.y, f.z)
            let l = light.look(of: f)
            beam.geometry?.firstMaterial?.diffuse.contents = PlatformColor(l.color).withAlphaComponent(0.04 + 0.4 * l.level)
            beam.isHidden = l.level < 0.01
            let a = light.angles(of: f)
            // Basis zeigt senkrecht nach unten (Kegel-Spitze oben, nach Pivot). Mover kippen um Pan/Tilt.
            beam.eulerAngles = SCNVector3((a.tilt - 0.5) * .pi, (a.pan - 0.5) * 2 * .pi, 0)
        }
    }
}

#if os(macOS)
import AppKit
typealias PlatformColor = NSColor
private extension NSColor { convenience init(_ c: Color) { self.init(cgColor: NSColor(c).cgColor)! } }
private struct SceneRepresentable: NSViewRepresentable {
    let light: LightingModel
    func makeCoordinator() -> Holder { Holder() }
    func makeNSView(context: Context) -> SCNView { let v = SCNView(); v.scene = context.coordinator.stage.scene; v.allowsCameraControl = true; v.backgroundColor = .clear; v.antialiasingMode = .multisampling4X; return v }
    func updateNSView(_ v: SCNView, context: Context) { context.coordinator.stage.update(light) }
}
#else
import UIKit
typealias PlatformColor = UIColor
private extension UIColor { convenience init(_ c: Color) { self.init(cgColor: UIColor(c).cgColor) } }
private struct SceneRepresentable: UIViewRepresentable {
    let light: LightingModel
    func makeCoordinator() -> Holder { Holder() }
    func makeUIView(context: Context) -> SCNView { let v = SCNView(); v.scene = context.coordinator.stage.scene; v.allowsCameraControl = true; v.backgroundColor = .clear; v.antialiasingMode = .multisampling4X; return v }
    func updateUIView(_ v: SCNView, context: Context) { context.coordinator.stage.update(light) }
}
#endif

@MainActor
private final class Holder { let stage = StageScene() }
