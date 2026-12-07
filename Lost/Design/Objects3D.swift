import SwiftUI
import SceneKit
import UIKit

// Real 3D pieces you can grab: friend tokens, the rally flag and the find arrow.
// Everything spins on a drag, coasts, then springs back to a face — with a haptic tick per face.

// MARK: - Shapes, materials, light

enum Obj3D {
    static let font = UIFont(name: "DepartureMono-Regular", size: 12) ?? .monospacedSystemFont(ofSize: 12, weight: .bold)

    /// Soft plastic with a glossy clear coat — the 3D version of our puff shading.
    static func puff(_ c: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = c
        m.roughness.contents = 0.4
        m.metalness.contents = 0.0
        m.clearCoat.contents = 1.0
        m.clearCoatRoughness.contents = 0.1
        return m
    }
    /// Gone-dark friends are wireframe ghosts.
    static func ghost(_ c: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = c.withAlphaComponent(0.9)
        m.fillMode = .lines
        m.isDoubleSided = true
        return m
    }
    static func ink(_ c: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = c
        m.roughness.contents = 0.55
        return m
    }
    static func glow(_ c: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = c
        return m
    }

    /// Round edges for extruded shapes (quarter circle, unit square).
    static let roundProfile: UIBezierPath = {
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 0, y: 1))
        p.addQuadCurve(to: CGPoint(x: 1, y: 0), controlPoint: CGPoint(x: 1, y: 1))
        return p
    }()

    /// A studio sky for reflections: bright top, a soft window for the highlight, dark floor.
    static let environment: UIImage = {
        let size = CGSize(width: 512, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor.white.cgColor, UIColor(white: 0.5, alpha: 1).cgColor, UIColor(white: 0.06, alpha: 1).cgColor, UIColor.black.cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.3, 0.55, 1])!
            ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
            UIColor.white.setFill()
            UIBezierPath(roundedRect: CGRect(x: 150, y: 28, width: 96, height: 40), cornerRadius: 20).fill()
        }
    }()

    static let radial: UIImage = {
        let size = CGSize(width: 256, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor.white.cgColor, UIColor.white.withAlphaComponent(0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawRadialGradient(g, startCenter: CGPoint(x: 128, y: 128), startRadius: 0, endCenter: CGPoint(x: 128, y: 128), endRadius: 128, options: [])
        }
    }()

    static func light(_ scene: SCNScene) {
        scene.lightingEnvironment.contents = environment
        scene.lightingEnvironment.intensity = 1.6
        scene.background.contents = UIColor.clear
        let key = SCNNode()
        key.light = SCNLight()
        key.light!.type = .directional
        key.light!.intensity = 650
        key.eulerAngles = SCNVector3(-0.8, -0.5, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light!.type = .ambient
        fill.light!.intensity = 160
        scene.rootNode.addChildNode(fill)
    }

    @discardableResult
    static func camera(_ scene: SCNScene, at p: SCNVector3, look: SCNVector3, fov: CGFloat) -> SCNNode {
        let c = SCNNode()
        c.camera = SCNCamera()
        c.camera!.fieldOfView = fov
        c.position = p
        scene.rootNode.addChildNode(c)
        c.look(at: look)
        return c
    }

    static func view() -> SCNView {
        let v = SCNView(frame: .zero, options: nil)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.rendersContinuously = true
        v.isPlaying = true
        v.preferredFramesPerSecond = 60
        return v
    }

    static func letter(_ s: String, ink: SCNMaterial, height: Float) -> SCNNode {
        let t = SCNText(string: s, extrusionDepth: 2.4)
        t.font = font
        t.flatness = 0.02
        t.firstMaterial = ink
        let n = SCNNode(geometry: t)
        let (a, b) = n.boundingBox
        n.pivot = SCNMatrix4MakeTranslation((a.x + b.x) / 2, (a.y + b.y) / 2, (a.z + b.z) / 2)
        let k = height / max(0.001, b.y - a.y)
        n.scale = SCNVector3(k, k, k)
        return n
    }

    /// A friend: puffy disc, their initial embossed on both faces so it reads after any spin.
    static func token(_ c: UIColor, _ s: String, ghost: Bool = false) -> SCNNode {
        let root = SCNNode()
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = ghost ? 18 : 72
        sphere.firstMaterial = ghost ? Obj3D.ghost(c) : puff(c)
        let body = SCNNode(geometry: sphere)
        body.scale = SCNVector3(1, 1, 0.55)
        root.addChildNode(body)
        // ghosts: a solid, unlit letter in their colour floating just in front of the wire, so the mesh never crosses it
        let inkM = ghost ? glow(c.withAlphaComponent(1)) : ink(UIColor(white: 0.04, alpha: 1))
        // a ghost is see-through, so a back letter would show mirrored: one letter that always faces you instead
        if ghost {
            let l = letter(String(s.prefix(1)).uppercased(), ink: inkM, height: 0.9)
            let hold = SCNNode()
            hold.addChildNode(l)
            l.position = SCNVector3(0, 0, 0.62)
            let bb = SCNBillboardConstraint(); bb.freeAxes = .Y
            hold.constraints = [bb]
            root.addChildNode(hold)
            return root
        }
        for back in [false, true] {
            let l = letter(String(s.prefix(1)).uppercased(), ink: inkM, height: 0.9)
            let z: Float = ghost ? 0.62 : 0.43                  // solid: sunk in, so edge-on it doesn't stick out
            l.position = SCNVector3(0, 0, back ? -z : z)
            if back { l.eulerAngles.y = .pi }
            root.addChildNode(l)
        }
        return root
    }

    /// The rally point.
    static func flag(_ c: UIColor) -> SCNNode {
        let root = SCNNode()
        let pole = SCNNode(geometry: SCNCapsule(capRadius: 0.1, height: 2.3))
        pole.geometry?.firstMaterial = puff(c)
        pole.position = SCNVector3(-0.55, -0.05, 0)
        root.addChildNode(pole)
        let p = UIBezierPath()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: 1.45, y: 0))
        p.addLine(to: CGPoint(x: 1.0, y: -0.5))
        p.addLine(to: CGPoint(x: 1.45, y: -1.0))
        p.addLine(to: CGPoint(x: 0, y: -1.0))
        p.close()
        let sh = SCNShape(path: p, extrusionDepth: 0.24)
        sh.chamferRadius = 0.08
        sh.chamferProfile = roundProfile
        sh.firstMaterial = puff(c)
        let f = SCNNode(geometry: sh)
        f.position = SCNVector3(-0.5, 1.05, 0)
        root.addChildNode(f)
        return root
    }

    /// The find arrow, tip along +y, centred.
    static func arrow(_ c: UIColor, ghost: Bool = false) -> SCNNode {
        let pts: [(CGFloat, CGFloat)] = [(0, -66), (44, 4), (15, -6), (15, 60), (-15, 60), (-15, -6), (-44, 4)]
        let p = UIBezierPath()
        for (i, q) in pts.enumerated() {
            let pt = CGPoint(x: q.0 / 40, y: -q.1 / 40)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.close()
        p.flatness = 0.01
        let s = SCNShape(path: p, extrusionDepth: 0.55)
        s.chamferRadius = 0.18
        s.chamferProfile = roundProfile
        s.firstMaterial = ghost ? Obj3D.ghost(c) : puff(c)
        let n = SCNNode(geometry: s)
        let (a, b) = n.boundingBox
        n.pivot = SCNMatrix4MakeTranslation((a.x + b.x) / 2, (a.y + b.y) / 2, 0)
        return n
    }
}

// MARK: - Spin physics

/// Angle that coasts after a flick and springs back to the nearest rest (multiples of `step`).
final class Spinner {
    var angle: Float = 0
    var vel: Float = 0
    var dragging = false
    var goal: Float?
    let step: Float
    let stiffness: Float
    var onIndex: ((Int) -> Void)?
    private(set) var index = 0

    init(step: Float, stiffness: Float = 90) { self.step = step; self.stiffness = stiffness }

    var target: Float { goal ?? (angle / step).rounded() * step }
    var resting: Bool { !dragging && abs(vel) < 0.03 * step && abs(angle - target) < 0.01 * step }

    func update(_ dt: Float) {
        if !dragging {
            if goal == nil && abs(vel) > step * 2.5 {
                vel *= powf(0.06, dt)                       // coasting
            } else {
                vel += (target - angle) * stiffness * dt     // spring to a face
                vel *= powf(0.0025, dt)
            }
            angle += vel * dt
        }
        let i = Int((angle / step).rounded())
        if i != index { index = i; onIndex?(i) }
    }
}

// MARK: - One spinnable object (map tags, the close-up ball)

struct Spin3D: UIViewRepresentable {
    enum Kind: Equatable { case token(Color, String, ghost: Bool), flag(Color) }
    var kind: Kind
    var selected = true
    var onTap: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let v = Obj3D.view()
        let scene = SCNScene()
        Obj3D.light(scene)
        Obj3D.camera(scene, at: SCNVector3(0, 0.3, 5.4), look: SCNVector3(0, 0, 0), fov: 28)
        scene.rootNode.addChildNode(context.coordinator.holder)
        v.scene = scene
        v.delegate = context.coordinator
        context.coordinator.build(kind)
        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
        pan.delegate = context.coordinator
        v.addGestureRecognizer(pan)
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap(_:))))
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if c.kind != kind { c.build(kind) }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.35
        let s: Float = selected ? 1 : 0.86
        c.holder.scale = SCNVector3(s, s, s)
        SCNTransaction.commit()
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate, UIGestureRecognizerDelegate {
        var parent: Spin3D
        let holder = SCNNode()
        var obj: SCNNode?
        var kind: Kind?
        let spin = Spinner(step: .pi)
        private var last: TimeInterval = 0
        private var start: Float = 0
        private let phase = Float.random(in: 0...6)
        private let tick = UISelectionFeedbackGenerator()

        init(_ p: Spin3D) {
            parent = p
            super.init()
            spin.onIndex = { [weak self] _ in DispatchQueue.main.async { self?.tick.selectionChanged() } }
        }

        func build(_ k: Kind) {
            obj?.removeFromParentNode()
            let n: SCNNode
            switch k {
            case let .token(c, l, g): n = Obj3D.token(UIColor(c), l, ghost: g)
            case let .flag(c): n = Obj3D.flag(UIColor(c))
            }
            holder.addChildNode(n)
            obj = n
            kind = k
        }

        func renderer(_ r: SCNSceneRenderer, updateAtTime t: TimeInterval) {
            let dt = Float(last == 0 ? 1.0 / 60 : min(0.05, t - last)); last = t
            spin.update(dt)
            let tt = Float(t) + phase, calm: Float = UIAccessibility.isReduceMotionEnabled ? 0 : 1
            obj?.eulerAngles = SCNVector3(-0.14 + 0.05 * calm * sin(tt * 1.3), spin.angle, 0.06 * calm * sin(tt * 0.9))
            obj?.position.y = 0.07 * calm * sin(tt * 2)
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let k = Float.pi * 1.6 / Float(max(40, g.view?.bounds.width ?? 60))
            switch g.state {
            case .began: spin.dragging = true; spin.goal = nil; start = spin.angle
            case .changed: spin.angle = start + Float(g.translation(in: g.view).x) * k
            default: spin.vel = Float(g.velocity(in: g.view).x) * k; spin.dragging = false
            }
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            spin.vel += 16
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            parent.onTap?()
        }

        /// A drag that starts on the token spins it — the map underneath waits.
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            g is UIPanGestureRecognizer
        }
    }
}

// MARK: - The friend strip under the map

/// A horizontal strip of 3D friends. The picked one sits big in the middle; neighbours shrink,
/// turn in toward it and recede. Swiping smears everything sideways with motion blur that follows speed
/// (INTERACTION_TASTE R2: neighbours are lower-fidelity, the swap smears). Tick per friend, thud on rest.
struct FriendStrip3D: UIViewRepresentable {
    struct Item: Equatable { var id: String; var color: Color; var letter: String; var ghost = false; var flag = false }
    var items: [Item]
    var selected: String?
    var onSelect: (String) -> Void
    var onOpen: (String) -> Void

    static let gap: Float = 2.3        // world units between friends
    static let ptPerItem: Float = 82   // finger travel for one friend

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> SCNView {
        let v = Obj3D.view()
        let scene = SCNScene()
        Obj3D.light(scene)
        Obj3D.camera(scene, at: SCNVector3(0, 0.55, 9), look: SCNVector3(0, -0.05, 0), fov: 30)
        scene.rootNode.addChildNode(context.coordinator.strip)
        v.scene = scene
        v.delegate = context.coordinator
        v.isAccessibilityElement = false   // the SwiftUI wrapper speaks for it
        let c = context.coordinator
        c.rebuild(items)
        if let s = selected, let i = items.firstIndex(where: { $0.id == s }) { c.spin.angle = Float(i); c.announced = s }
        v.addGestureRecognizer(UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:))))
        v.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:))))
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        c.parent = self
        if c.items != items { c.rebuild(items) }
        if let s = selected, s != c.announced, let i = items.firstIndex(where: { $0.id == s }) {
            c.announced = s
            c.bring(i)
        }
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        var parent: FriendStrip3D
        let strip = SCNNode()
        var nodes: [SCNNode] = []
        var items: [Item] = []
        var announced: String?
        let spin = Spinner(step: 1, stiffness: 120)
        private var last: TimeInterval = 0
        private var start: Float = 0
        private var prevAngle: Float = 0
        private var speed: Float = 0           // smoothed items / s, drives the blur
        private let tick = UISelectionFeedbackGenerator()

        init(_ p: FriendStrip3D) {
            parent = p
            super.init()
            spin.onIndex = { [weak self] i in
                guard let self, i >= 0, i < self.items.count else { return }
                DispatchQueue.main.async { self.tick.selectionChanged() }
            }
        }

        private var maxIndex: Float { Float(max(0, nodes.count - 1)) }
        var center: Int { Int(min(maxIndex, max(0, spin.target)).rounded()) }
        private var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

        func rebuild(_ new: [Item]) {
            nodes.forEach { $0.removeFromParentNode() }
            nodes = []
            items = new
            for (i, it) in new.enumerated() {
                let h = SCNNode()
                h.name = "item-\(i)"
                let o = it.flag ? Obj3D.flag(UIColor(it.color)) : Obj3D.token(UIColor(it.color), it.letter, ghost: it.ghost)
                o.name = "obj"
                if it.flag { o.scale = SCNVector3(0.72, 0.72, 0.72) }   // the flag is taller than a ball; keep them the same weight
                h.addChildNode(o)
                strip.addChildNode(h)
                nodes.append(h)
            }
            spin.angle = min(spin.angle, maxIndex)
        }

        func bring(_ i: Int) { spin.goal = Float(min(max(0, i), nodes.count - 1)) }

        func renderer(_ r: SCNSceneRenderer, updateAtTime t: TimeInterval) {
            let dt = Float(last == 0 ? 1.0 / 60 : min(0.05, t - last)); last = t
            // the strip has ends: no coasting past them, a rubber band while dragging
            if !spin.dragging, spin.goal == nil {
                let projected = spin.angle + spin.vel * 0.22
                if projected < -0.4 || projected > maxIndex + 0.4 || spin.angle < 0 || spin.angle > maxIndex {
                    spin.goal = min(maxIndex, max(0, projected.rounded()))
                }
            }
            spin.update(dt)
            guard !nodes.isEmpty else { return }

            let v = (spin.angle - prevAngle) / max(dt, 0.001); prevAngle = spin.angle
            speed += (abs(v) - speed) * min(1, dt * 14)
            let blur = reduceMotion ? 0 : CGFloat(min(16, max(0, speed - 0.6) * 4.2))

            for (i, h) in nodes.enumerated() {
                let w = Float(i) - spin.angle                 // 0 = centre
                let f = expf(-w * w * 1.6)                    // 1 at centre, falls fast
                let s = 0.62 + 0.66 * f
                let x = w * FriendStrip3D.gap + (w > 0 ? 1 : -1) * (1 - f) * 0.35   // extra room beside the big one
                h.position = SCNVector3(x, (reduceMotion ? 0 : 0.05 * sin(Float(t) * 2 + Float(i))) - 0.18 * (1 - f), -abs(w) * 0.55)
                h.scale = SCNVector3(s, s, s)
                h.eulerAngles.y = max(-0.9, min(0.9, -w * 0.55))   // neighbours turn in, cover-flow style
                if blur > 0.5 {
                    let mb = (h.filters?.first as? CIFilter) ?? CIFilter(name: "CIMotionBlur")!
                    mb.setValue(blur, forKey: kCIInputRadiusKey)
                    mb.setValue(0, forKey: kCIInputAngleKey)
                    h.filters = [mb]
                } else if h.filters != nil {
                    h.filters = nil
                }
            }

            if spin.resting, items.indices.contains(center) {
                let idx = center, id = items[idx].id
                if id != announced || spin.goal != nil {
                    spin.goal = nil
                    let changed = id != announced
                    announced = id
                    if !reduceMotion {
                        nodes[idx].childNode(withName: "obj", recursively: false)?
                            .runAction(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 0.7), forKey: "flourish")
                    }
                    DispatchQueue.main.async {
                        if changed { UIImpactFeedbackGenerator(style: .medium).impactOccurred(); self.parent.onSelect(id) }
                    }
                }
            }
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            let k = FriendStrip3D.ptPerItem
            switch g.state {
            case .began: spin.dragging = true; spin.goal = nil; start = spin.angle
            case .changed:
                var a = start - Float(g.translation(in: g.view).x) / k
                if a < 0 { a = a * 0.35 } else if a > maxIndex { a = maxIndex + (a - maxIndex) * 0.35 }
                spin.angle = a
            default:
                spin.vel = -Float(g.velocity(in: g.view).x) / k
                spin.dragging = false
            }
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            guard let v = g.view as? SCNView else { return }
            let hits = v.hitTest(g.location(in: v), options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
            for h in hits {
                var n: SCNNode? = h.node
                while let cur = n, !(cur.name?.hasPrefix("item-") ?? false) { n = cur.parent }
                guard let name = n?.name, let i = Int(name.dropFirst(5)), items.indices.contains(i) else { continue }
                if i == center && spin.resting {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    parent.onOpen(items[i].id)
                } else {
                    bring(i)
                }
                return
            }
        }
    }
}

// MARK: - The find arrow, lying on a compass ring

struct Arrow3D: UIViewRepresentable {
    var tint: Color
    var rel: Double          // degrees, + = to the right
    var aligned: Bool
    var ghost = false

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let v = Obj3D.view()
        let c = context.coordinator
        let scene = SCNScene()
        Obj3D.light(scene)
        Obj3D.camera(scene, at: SCNVector3(0, 5.0, 4.6), look: SCNVector3(0, 0.25, 0.1), fov: 40)
        let root = scene.rootNode
        root.addChildNode(c.ringRoot)
        let torus = SCNTorus(ringRadius: 2.15, pipeRadius: 0.035)
        c.ringNode.geometry = torus
        c.ringRoot.addChildNode(c.ringNode)
        for i in 0..<24 {
            let major = i % 6 == 0
            let b = SCNBox(width: major ? 0.06 : 0.035, height: 0.02, length: major ? 0.32 : 0.16, chamferRadius: 0.01)
            let n = SCNNode(geometry: b)
            let a = Float(i) / 24 * 2 * .pi
            let r: Float = 2.15 - (major ? 0.24 : 0.16)
            n.position = SCNVector3(r * sin(a), 0, r * cos(a))
            n.eulerAngles.y = a
            n.opacity = major ? 1 : 0.5
            c.ticks.addChildNode(n)
        }
        c.ringRoot.addChildNode(c.ticks)
        let glow = SCNPlane(width: 4.6, height: 4.6)
        let gm = SCNMaterial()
        gm.lightingModel = .constant
        gm.diffuse.contents = Obj3D.radial
        gm.blendMode = .add
        gm.writesToDepthBuffer = false
        glow.firstMaterial = gm
        c.glow.geometry = glow
        c.glow.eulerAngles.x = -.pi / 2
        c.glow.position.y = -0.02
        c.glow.opacity = 0.32
        c.ringRoot.addChildNode(c.glow)
        root.addChildNode(c.yaw)
        c.yaw.addChildNode(c.bob)
        c.lay.eulerAngles.x = -.pi / 2
        c.bob.addChildNode(c.lay)
        c.lay.addChildNode(c.roll)
        v.scene = scene
        v.delegate = c
        c.apply(tint: tint, aligned: aligned, ghost: ghost)
        c.setRel(rel, snap: true)
        v.addGestureRecognizer(UIPanGestureRecognizer(target: c, action: #selector(Coordinator.pan(_:))))
        v.addGestureRecognizer(UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:))))
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        let c = context.coordinator
        c.apply(tint: tint, aligned: aligned, ghost: ghost)
        c.setRel(rel, snap: false)
    }

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        let ringRoot = SCNNode(), ringNode = SCNNode(), ticks = SCNNode(), glow = SCNNode()
        let yaw = SCNNode(), bob = SCNNode(), lay = SCNNode(), roll = SCNNode()
        let spin = Spinner(step: .pi, stiffness: 70)
        private var yawTarget: Float = 0, yawNow: Float = 0, yawVel: Float = 0
        private var key = "", arrowKey = ""
        private var last: TimeInterval = 0
        private var start: Float = 0
        private let tick = UISelectionFeedbackGenerator()

        override init() {
            super.init()
            spin.onIndex = { [weak self] _ in DispatchQueue.main.async { self?.tick.selectionChanged() } }
        }

        func apply(tint: Color, aligned: Bool, ghost: Bool) {
            let u = UIColor(tint)
            let ak = "\(tint.description)|\(ghost)"
            if ak != arrowKey {
                arrowKey = ak
                roll.childNodes.forEach { $0.removeFromParentNode() }
                roll.addChildNode(Obj3D.arrow(u, ghost: ghost))
                glow.geometry?.firstMaterial?.multiply.contents = ghost ? UIColor(white: 0.3, alpha: 1) : u
            }
            let rk = "\(ak)|\(aligned)"
            guard rk != key else { return }
            key = rk
            let ringColor = aligned && !ghost ? u : UIColor(white: 0.24, alpha: 1)
            ringNode.geometry?.firstMaterial = Obj3D.glow(ringColor)
            ticks.childNodes.forEach { $0.geometry?.firstMaterial = Obj3D.glow(ringColor) }
        }

        func setRel(_ deg: Double, snap: Bool) {
            let t = Float(-deg * .pi / 180)
            var d = (t - yawTarget).truncatingRemainder(dividingBy: 2 * .pi)
            if d > .pi { d -= 2 * .pi }
            if d < -.pi { d += 2 * .pi }
            yawTarget += d
            if snap { yawNow = yawTarget; yawVel = 0 }
        }

        func renderer(_ r: SCNSceneRenderer, updateAtTime t: TimeInterval) {
            let dt = Float(last == 0 ? 1.0 / 60 : min(0.05, t - last)); last = t
            yawVel += (yawTarget - yawNow) * 60 * dt
            yawVel *= powf(0.004, dt)
            yawNow += yawVel * dt
            yaw.eulerAngles.y = yawNow
            bob.position.y = 0.55 + (UIAccessibility.isReduceMotionEnabled ? 0 : 0.14 * sin(Float(t) * 2.6))
            spin.update(dt)
            roll.eulerAngles.y = spin.angle
        }

        /// Drag: barrel-roll the arrow. It keeps pointing the right way while it spins.
        @objc func pan(_ g: UIPanGestureRecognizer) {
            switch g.state {
            case .began: spin.dragging = true; start = spin.angle
            case .changed: spin.angle = start + Float(g.translation(in: g.view).x) * 0.02
            default: spin.vel = Float(g.velocity(in: g.view).x) * 0.02; spin.dragging = false
            }
        }

        @objc func tap(_ g: UITapGestureRecognizer) {
            spin.vel += 20
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}
