import SwiftUI
import UIKit

// Three moments, each from a saved motion ref (see INTERACTION_TASTE.md in the design repo):
//   BuzzPill    — R1: a pill that grows into a live panel; the stop button buds off like a droplet.
//   ParticleQR  — R3: the code forms out of your colour, snaps into the grid, falls away when someone joins.
//   DitherWave  — R6: a dithered wave rises from a button, covers a card, the card changes underneath.

// MARK: - Buzz: the pill grows into a live panel

struct BuzzPill: View {
    @Environment(AppModel.self) private var m
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let id: String
    let name: String
    let tint: Color

    @State private var open = false
    @State private var done = false
    @State private var dip = false
    @State private var pulses: [Date] = []
    @State private var startedAt = Date()
    @State private var after: String?
    @State private var run = 0

    static let maxPulses = 8
    private let H: CGFloat = 56

    var body: some View {
        GeometryReader { g in
            let W = g.size.width
            let idleW = min(W, 250)
            let pillX = open ? 0 : (W - idleW) / 2, pillW = open ? W - 68 : idleW
            let budX = open ? W - H / 2 : W / 2, budR: CGFloat = open ? H / 2 : 4
            ZStack(alignment: .topLeading) {
                GooBase(pillX: pillX, pillW: pillW, budX: budX, budR: budR, h: H, color: DS.C.card2)
                    .frame(width: W + 32, height: H + 32).offset(x: -16, y: -16)
                    .allowsHitTesting(false)

                // idle: dot + name
                HStack(spacing: 10) {
                    Circle().fill(tint).frame(width: 10, height: 10)
                    Px(after ?? "Buzz \(name)", 16.5)
                        .id(after ?? "idle").transition(AnyTransition(.blurReplace))
                }
                .frame(width: pillW, height: H)
                .contentShape(Capsule())
                .offset(x: pillX)
                .opacity(open ? 0 : 1).blur(radius: open ? 6 : 0)
                .onTapGesture { start() }

                // live: the buzz wave and a rolling timer
                HStack(spacing: 14) {
                    BuzzWave(pulses: pulses, tint: tint).frame(height: 30)
                    TimelineView(.periodic(from: startedAt, by: 1)) { t in
                        let s = max(0, Int(t.date.timeIntervalSince(startedAt)))
                        Text("0:\(String(format: "%02d", s))").font(DS.px(22)).monospacedDigit()
                            .contentTransition(.numericText()).animation(.snappy, value: s)
                    }
                }
                .padding(.horizontal, 20)
                .frame(width: max(0, pillW), height: H)
                .offset(x: pillX)
                .opacity(open ? 1 : 0).blur(radius: open ? 0 : 6)
                .allowsHitTesting(false)

                // the stop button that budded off
                ZStack {
                    Circle().fill(.white)
                    if done {
                        CheckMark().trim(from: 0, to: done ? 1 : 0).stroke(.black, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                            .frame(width: 20, height: 16)
                    } else {
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(.black).frame(width: 17, height: 17)
                    }
                }
                .frame(width: H - 10, height: H - 10)
                .position(x: budX, y: H / 2)
                .scaleEffect(open ? 1 : 0.2)
                .opacity(open ? 1 : 0)
                .onTapGesture { stop() }
            }
            .scaleEffect(dip ? 0.97 : 1)
        }
        .frame(height: H)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(open ? "Buzzing \(name), \(pulses.count) times" : (after ?? "Buzz \(name)"))
        .accessibilityHint(open ? "Double-tap to stop." : "Buzzes their phone until you stop, up to \(Self.maxPulses) times.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open ? stop() : start() }
    }

    private func start() {
        guard !open else { return }
        guard m.reachable(id) else { m.ping(id); return }       // out of range: the model says why
        run += 1
        let me = run
        pulses = []; startedAt = .now; after = nil; done = false
        Haptic.tap()
        withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.88)) { open = true }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            while open && run == me && pulses.count < Self.maxPulses {
                guard m.ping(id, quiet: true) else { stop(); return }
                UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                pulses.append(.now)
                try? await Task.sleep(for: .milliseconds(900))
            }
            if open && run == me { stop() }
        }
    }

    private func stop() {
        guard open else { return }
        let n = pulses.count
        withAnimation(.easeOut(duration: 0.12)) { done = true }
        Haptic.success()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            withAnimation(.easeOut(duration: 0.07)) { dip = true }        // a little dip before it pulls back in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) {
                withAnimation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.22, dampingFraction: 1)) {
                    dip = false; open = false; after = n > 0 ? "Buzzed \(n)×" : nil
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { if !open { withAnimation(.smooth) { after = nil } } }
            }
        }
    }
}

/// The pill and the bud drawn as one gooey shape, so the bud pulls a neck as it leaves.
private struct GooBase: View, Animatable {
    var pillX: CGFloat, pillW: CGFloat, budX: CGFloat, budR: CGFloat
    let h: CGFloat
    let color: Color
    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { .init(.init(pillX, pillW), .init(budX, budR)) }
        set { pillX = newValue.first.first; pillW = newValue.first.second; budX = newValue.second.first; budR = newValue.second.second }
    }
    var body: some View {
        Canvas { ctx, _ in
            ctx.goo(color: color, blur: 7) { g in
                g.fill(Path(roundedRect: CGRect(x: 16 + pillX, y: 16, width: pillW, height: h), cornerRadius: h / 2), with: .color(.black))
                g.fill(Path(ellipseIn: CGRect(x: 16 + budX - budR, y: 16 + h / 2 - budR, width: budR * 2, height: budR * 2)), with: .color(.black))
            }
        }
    }
}

/// Scrolls left like a live ticker: tall spikes are buzzes, the rest is a low hum.
private struct BuzzWave: View {
    let pulses: [Date]
    let tint: Color
    var body: some View {
        TimelineView(.animation) { tl in
            let now = tl.date
            Canvas { ctx, sz in
                let step: CGFloat = 5, n = Int(sz.width / step), speed: Double = 42
                for i in 0..<n {
                    let x = sz.width - CGFloat(i) * step - 3
                    let at = now.addingTimeInterval(-Double(i) * Double(step) / speed)
                    var h = 3 + abs(sin(at.timeIntervalSinceReferenceDate * 11)) * 3
                    for p in pulses { let d = abs(at.timeIntervalSince(p)); if d < 0.13 { h = max(h, sz.height * (1 - d / 0.13)) } }
                    let r = CGRect(x: x, y: (sz.height - h) / 2, width: 2.6, height: h)
                    ctx.fill(Path(roundedRect: r, cornerRadius: 1.3), with: .color(h > 8 ? tint : Color(hex: 0x555555)))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct CheckMark: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + r.height * 0.05))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.36, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        return p
    }
}

// MARK: - The QR that forms out of your colour

final class QRSwarm {
    struct P { var hx, hy, x, y, vx, vy, a, r, w: CGFloat }
    enum State { case cloud, snap, ready, fall }
    var ps: [P] = []
    var state: State = .cloud
    var since = Date()
    var lastT: Date?
    var readyAt: Date?
    var push: CGPoint?
    var n = 0
    var cell: CGFloat = 0

    func build(_ mods: [[Bool]], size: CGFloat, quiet: CGFloat) {
        n = mods.count
        guard n > 0 else { return }
        cell = (size - quiet * 2) / CGFloat(n)
        let c = size / 2
        ps = []
        for y in 0..<n { for x in 0..<n where mods[y][x] {
            let a = CGFloat.random(in: 0...(2 * .pi)), r = CGFloat.random(in: 12...(size * 0.62))
            ps.append(P(hx: quiet + (CGFloat(x) + 0.5) * cell, hy: quiet + (CGFloat(y) + 0.5) * cell,
                        x: c + cos(a) * r, y: c + sin(a) * r * 0.8, vx: 0, vy: 0, a: a, r: r,
                        w: CGFloat.random(in: 0.25...0.7) * (Bool.random() ? 1 : -1)))
        } }
        state = .cloud; since = .now; readyAt = nil
    }

    func fall() {
        state = .fall; since = .now
        for i in ps.indices {
            ps[i].vx = (ps[i].hx - CGFloat(n) * cell / 2) * 0.03 + .random(in: -1.5...1.5)
            ps[i].vy = .random(in: -3.5 ... -1)
        }
    }
    func reform() { state = .snap; since = .now; readyAt = nil }

    /// Steps the springs; returns how locked-in the grid is (0 cloud … 1 sharp).
    func step(_ now: Date, size: CGFloat) -> CGFloat {
        let dt = CGFloat(min(0.05, now.timeIntervalSince(lastT ?? now))) * 60; lastT = now
        guard dt > 0 else { return state == .ready ? 1 : 0 }
        let c = size / 2
        var avg: CGFloat = 0
        for i in ps.indices {
            var p = ps[i]
            switch state {
            case .cloud:
                p.a += p.w * 0.016 * dt
                let tx = c + cos(p.a) * p.r, ty = c + sin(p.a) * p.r * 0.8
                p.vx += (tx - p.x) * 0.02 * dt; p.vy += (ty - p.y) * 0.02 * dt
                p.vx *= pow(0.88, dt); p.vy *= pow(0.88, dt)
            case .snap, .ready:
                p.vx += (p.hx - p.x) * 0.08 * dt; p.vy += (p.hy - p.y) * 0.08 * dt
                p.vx *= pow(0.82, dt); p.vy *= pow(0.82, dt)
            case .fall:
                p.vy += 0.35 * dt
            }
            if let f = push, state != .fall {
                let dx = p.x - f.x, dy = p.y - f.y, d = max(0.1, hypot(dx, dy))
                if d < 44 { let k = (44 - d) / 44 * 3.2 * dt; p.vx += dx / d * k; p.vy += dy / d * k }
            }
            p.x += p.vx * dt; p.y += p.vy * dt
            avg += hypot(p.x - p.hx, p.y - p.hy)
            ps[i] = p
        }
        avg /= CGFloat(max(1, ps.count))
        if state == .cloud && now.timeIntervalSince(since) > 1.4 { state = .snap }
        if state == .ready && avg > 1.2 { state = .snap; readyAt = nil }          // pushed out of shape
        if state == .snap && avg < 0.35 && push == nil { state = .ready; readyAt = now }
        switch state {
        case .cloud: return 0
        case .fall: return max(0, 1 - CGFloat(now.timeIntervalSince(since)) / 0.5)
        default: return min(1, max(0, 1 - avg / 40))
        }
    }
}

struct ParticleQR: View {
    @Environment(AppModel.self) private var m
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    var size: CGFloat = 190
    @State private var swarm = QRSwarm()
    @State private var joined: String?
    @State private var shown = false        // the crisp, scannable code is up
    @State private var knownIds: Set<String> = []
    private let quiet: CGFloat = 16

    var body: some View {
        TimelineView(.animation(paused: shown && joined == nil && swarm.push == nil)) { tl in
            let lock = swarm.step(tl.date, size: size)
            ZStack {
                Puff(size: CGSize(width: size, height: size), depth: 1.6) {
                    RoundedRectangle(cornerRadius: 28, style: .continuous).fill(DS.C.pink)
                }
                .opacity(Double(lock))

                if shown && joined == nil {
                    PuffyQR(text: text, size: size, plate: false).transition(.opacity)
                } else {
                    Canvas { ctx, _ in
                        let me = m.color
                        let fallT = swarm.state == .fall ? tl.date.timeIntervalSince(swarm.since) : 0
                        for p in swarm.ps {
                            let d = hypot(p.x - p.hx, p.y - p.hy)
                            let near = max(0, 1 - d / 40)
                            let s = swarm.state == .fall ? swarm.cell : 2.4 + near * (swarm.cell - 2.4)
                            let col: Color = near > 0.55 || swarm.state == .fall ? .black : me
                            ctx.opacity = swarm.state == .fall ? max(0, 1 - fallT / 1.1) : 0.95
                            ctx.fill(Path(CGRect(x: p.x - s / 2, y: p.y - s / 2, width: s + 0.4, height: s + 0.4)), with: .color(col))
                        }
                    }
                    .frame(width: size, height: size)
                }

                // ready: a ripple runs out from the centre
                if let r = swarm.readyAt, !reduceMotion {
                    let t = tl.date.timeIntervalSince(r)
                    if t < 1.1 {
                        Circle().stroke(m.color.opacity(0.8 * (1 - t / 1.1)), lineWidth: 3)
                            .frame(width: 30 + CGFloat(t) * size * 1.3, height: 30 + CGFloat(t) * size * 1.3)
                            .allowsHitTesting(false)
                    }
                }

                // someone joined: only this stays, then the code re-forms for the next friend
                if let j = joined {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle().fill(DS.C.lime).frame(width: 54, height: 54)
                                .shadow(color: DS.C.lime.opacity(0.7), radius: 18)
                            CheckMark().stroke(.black, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)).frame(width: 22, height: 17)
                        }
                        Px("\(j)'s in", 16.5)
                    }
                    .transition(.blurReplace)
                }
            }
            .frame(width: size, height: size)
            .onChange(of: swarm.state == .ready) { _, ready in
                if ready { Haptic.thud(); withAnimation(.easeOut(duration: 0.2).delay(0.15)) { shown = true } }
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { g in
                guard joined == nil else { return }
                if shown { shown = false; swarm.state = .snap }
                swarm.push = g.location
            }
            .onEnded { _ in swarm.push = nil })
        .onAppear {
            swarm.build(PuffyQR.modules(text), size: size, quiet: quiet)
            knownIds = Set(m.others.keys)
            if reduceMotion { for i in swarm.ps.indices { swarm.ps[i].x = swarm.ps[i].hx; swarm.ps[i].y = swarm.ps[i].hy }; swarm.state = .snap }
        }
        .onChange(of: m.others.count) { _, _ in
            let new = Set(m.others.keys).subtracting(knownIds)
            knownIds = Set(m.others.keys)
            guard let id = new.first, let who = m.others[id] else { return }
            Haptic.success()
            shown = false
            swarm.fall()
            withAnimation(.easeOut(duration: 0.3).delay(0.25)) { joined = who.name }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.easeOut(duration: 0.25)) { joined = nil }
                swarm.build(PuffyQR.modules(text), size: size, quiet: quiet)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(joined.map { "\($0) joined. Group QR code." } ?? "Group QR code")
    }
}

// MARK: - The dither wave

/// Covers its card from `origin` with a dithered front (RGB fringe at the edge), calls `swap` while it's
/// fully covered, then resolves from the top down. ~0.55 s in, ~0.5 s out. (R6)
struct DitherWave: View {
    let trigger: Int
    let origin: UnitPoint
    var color: Color = DS.C.lime
    var swap: () -> Void
    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let cover = 0.55, reveal = 0.5
    private static let bayer: [Double] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map { ($0 + 0.5) / 16 }

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { tl in
            Canvas { ctx, sz in
                guard let s = start else { return }
                let t = tl.date.timeIntervalSince(s)
                guard t < Self.cover + Self.reveal else { return }
                let c: CGFloat = 4
                let o = CGPoint(x: origin.x * sz.width, y: origin.y * sz.height)
                let maxD = hypot(max(o.x, sz.width - o.x), max(o.y, sz.height - o.y)) + 50
                let a = t < Self.cover ? ease(t / Self.cover) * maxD : maxD
                let b: CGFloat = t < Self.cover ? -1 : ease((t - Self.cover) / Self.reveal) * (sz.height + 70) - 35
                var on = Path(), pink = Path(), cyan = Path()
                var j: CGFloat = 0, row = 0
                while j < sz.height {
                    var i: CGFloat = 0, col = 0
                    while i < sz.width {
                        let d = hypot(i - o.x, j - o.y), th = Self.bayer[(row % 4) * 4 + (col % 4)]
                        var cov = smooth(a, a - 70, d)
                        if b > -1 { cov *= smooth(b - 50, b, j) }
                        let r = CGRect(x: i, y: j, width: c - 0.7, height: c - 0.7)
                        if th < Double(cov) { on.addRect(r) }
                        else if b < 0 && abs(d - a) < 9 { if d < a { pink.addRect(r.offsetBy(dx: -1, dy: 0)) } else { cyan.addRect(r.offsetBy(dx: 1, dy: 0)) } }
                        i += c; col += 1
                    }
                    j += c; row += 1
                }
                ctx.fill(on, with: .color(color))
                ctx.fill(pink, with: .color(DS.C.pinkHot.opacity(0.85)))
                ctx.fill(cyan, with: .color(Color(hex: 0x4FE3FF).opacity(0.85)))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) { _, _ in
            if reduceMotion { swap(); return }
            start = .now
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.cover) { swap() }
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.cover + Self.reveal + 0.05) { start = nil }
        }
    }

    private func ease(_ x: Double) -> CGFloat { CGFloat(1 - pow(1 - min(1, max(0, x)), 3)) }
    private func smooth(_ e0: CGFloat, _ e1: CGFloat, _ x: CGFloat) -> CGFloat {
        let t = min(1, max(0, (x - e0) / (e1 - e0))); return t * t * (3 - 2 * t)
    }
}
