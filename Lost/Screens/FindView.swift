import SwiftUI
import UIKit

/// One friend (or the rally point). Picks the right tool for the distance:
/// far/near → arrow + distance, close → flash screens, dark → last spot + rally, off → nudge.
struct FindView: View {
    @Environment(AppModel.self) private var m
    let targetId: String
    @State private var wasClose = false

    enum Mode { case far, close, dark, off, atRally }

    private var isRally: Bool { targetId == "rally" }
    private var person: Member? { isRally ? nil : m.others[targetId] }
    private var tint: Color { isRally ? DS.C.lime : person.map { m.colorOf($0) } ?? .white }
    private var name: String { isRally ? (m.group?.rally?.name ?? "Rally point") : (person?.name ?? "Friend") }
    private var vec: AppModel.Vec? {
        if isRally { return m.group?.rally.flatMap { m.vec(to: $0.coord) } }
        return person.flatMap { m.vec($0) }
    }
    private var accSum: Double { m.myAcc + (person?.fix?.acc ?? 0) }

    private var mode: Mode {
        if isRally {
            guard let v = vec else { return .off }
            return v.d < 15 ? .atRally : .far
        }
        guard let p = person else { return .off }
        switch p.freshness(m.now) {
        case .off: return .off
        case .dark: return .dark
        default: return vec.map { Words.isClose($0.d, accSum: accSum) } == true ? .close : .far
        }
    }

    var body: some View {
        let mode = mode
        ScreenFrame {
            Header {
                BackButton { m.walking = false; m.back() }
            } middle: {
                VStack(spacing: 4) {
                    Px(name, 16.5)
                    Text(stateLine(mode).uppercased()).font(DS.px(11)).foregroundStyle(stateColor(mode)).lineLimit(1)
                }
            } right: {
                Color.clear.frame(width: 46, height: 46)     // buzz lives in the body now, as a pill that grows
            }
            Group {
                switch mode {
                case .far: FarBody(tint: tint, vec: vec, accSum: accSum, person: person, isRally: isRally, targetId: targetId)
                case .close: CloseBody(tint: tint, person: person!, targetId: targetId)
                case .dark: DarkBody(tint: tint, person: person!)
                case .off: OffBody(tint: tint, name: name, targetId: targetId, isRally: isRally)
                case .atRally: AtRallyBody(name: name)
                }
            }
            .frame(maxHeight: .infinity)
            .animation(.smooth, value: mode)
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false; m.walking = false }
        .onChange(of: mode) { _, new in
            if new == .close && !wasClose { m.show("You're within ~20 m of \(name). Look up."); Haptic.success() }
            wasClose = new == .close
        }
    }

    private func stateLine(_ mode: Mode) -> String {
        if isRally { return mode == .off ? "no rally point yet" : "rally point\(m.group?.meetAt.map { " · \($0)" } ?? "")" }
        guard let p = person else { return "" }
        switch p.freshness(m.now) {
        case .off: return "location off"
        case .dark: return "no update · \(Words.age(p.age(m.now)))"
        case .stale: return "spot from \(Words.age(p.age(m.now)))"
        case .live: return "live · \(m.source(p))"
        }
    }
    private func stateColor(_ mode: Mode) -> Color {
        if isRally { return DS.C.lime }
        switch person?.freshness(m.now) ?? .off {
        case .live: return DS.C.lime
        case .stale, .dark: return DS.C.warn
        case .off: return Color(hex: 0x777777)
        }
    }
}

// MARK: - Far / near: arrow + distance

private struct FarBody: View {
    @Environment(AppModel.self) private var m
    let tint: Color
    let vec: AppModel.Vec?
    let accSum: Double
    let person: Member?
    let isRally: Bool
    let targetId: String

    var body: some View {
        let rel = vec?.rel ?? 0
        let aligned = abs(rel) < 18
        let (n, unit) = Words.distanceParts(vec?.d ?? 0)
        VStack(spacing: 0) {
            Spacer(minLength: DS.S.s24)
            // a real 3D arrow on a compass ring: drag or tap it to spin it, it keeps pointing the right way
            Arrow3D(tint: tint, rel: rel, aligned: aligned)
                .frame(width: 340, height: 280)
            .onChange(of: aligned) { _, a in if a { Haptic.tap() } }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Px(n, 66)
                Px(unit, 22, DS.C.t2)
            }
            .padding(.top, DS.S.s24)
            .contentTransition(.numericText())
            .animation(.smooth, value: n)

            TicketChain { Text(Words.direction(rel)).ticketLabel(0) }
                .padding(.top, DS.S.s12)

            Text(meta.uppercased()).font(DS.px(11)).foregroundStyle(Color(hex: 0x777777)).padding(.top, DS.S.s16)
            if !m.hasCompass {
                Text("no compass here · turn with the demo menu").font(DS.sans(12)).foregroundStyle(DS.C.t3).padding(.top, DS.S.s8)
            }
            Spacer(minLength: DS.S.s24)

            VStack(spacing: DS.S.s12) {
                if !isRally, let p = person {
                    BuzzPill(id: p.id, name: p.name, tint: tint)
                }
                if m.demo {
                    Button(m.walking ? "Stop walking" : isRally ? "Walk there (demo)" : "Walk to them (demo)") { m.walking.toggle() }.buttonStyle(CheckerCTA(lime: isRally))
                }
                Button("See on map") {
                    m.tab = .map; m.mapSel = isRally ? nil : targetId; m.walking = false; m.back()
                }
                .buttonStyle(SecondaryBtn())
            }
            .padding(.bottom, DS.S.s8)
        }
    }

    private var meta: String {
        guard let v = vec else { return "" }
        var parts = ["walk \(Words.walk(v.d))"]
        if let p = person, p.freshness(m.now) == .stale { parts.append("spot from \(Words.age(p.age(m.now)))") }
        else { parts.append("±\(Int(accSum.rounded())) m") }
        return parts.joined(separator: " · ")
    }
}

/// Chunky arrow pointing up.
struct ArrowShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + h * 0.5))
        p.addLine(to: CGPoint(x: r.minX + w * 0.68, y: r.minY + h * 0.5))
        p.addLine(to: CGPoint(x: r.minX + w * 0.68, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + w * 0.32, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + w * 0.32, y: r.minY + h * 0.5))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + h * 0.5))
        p.closeSubpath()
        return p.applying(.identity)
    }
}

// MARK: - Close: GPS can't help, use light

private struct CloseBody: View {
    @Environment(AppModel.self) private var m
    let tint: Color
    let person: Member
    let targetId: String
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: DS.S.s16)
            ZStack {
                ForEach(0..<3) { i in
                    Circle().stroke(tint.opacity(0.5), lineWidth: 2)
                        .frame(width: 120, height: 120)
                        .scaleEffect(pulse ? 2.1 : 1).opacity(pulse ? 0 : 0.8)
                        .animation(.easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 0.8), value: pulse)
                }
                Spin3D(kind: .token(tint, person.initial, ghost: false)).frame(width: 132, height: 132)
            }
            .frame(height: 240)
            .onAppear { pulse = true }

            Px("Look up", 44).padding(.top, DS.S.s16)
            Text("\(person.name) is within ~20 m. GPS can't tell closer than that — flash your screens and look for the colour.")
                .font(DS.sans(15)).foregroundStyle(DS.C.t2).multilineTextAlignment(.center).padding(.top, DS.S.s12).padding(.horizontal, 8)

            if m.incomingFlash == targetId {
                IncomingFlashCard(name: person.name, color: tint).padding(.top, DS.S.s24)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
            Spacer(minLength: DS.S.s24)

            VStack(spacing: DS.S.s12) {
                Button("Flash my screen") { m.startFlashing() }.buttonStyle(CheckerCTA())
                HStack(spacing: DS.S.s12) {
                    Button(m.askedFlash.contains(targetId) ? "Asked ✓" : "Ask \(person.name)") { m.askFlash(targetId) }.buttonStyle(SecondaryBtn())
                    Button("Found ✓") { m.found(targetId) }.buttonStyle(SecondaryBtn())
                }
            }
            .padding(.bottom, DS.S.s8)
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: m.incomingFlash)
    }
}

private struct IncomingFlashCard: View {
    let name: String
    let color: Color
    var body: some View {
        HStack(spacing: 14) {
            TimelineView(.animation) { t in
                let on = blinkOn(t.date.timeIntervalSinceReferenceDate)
                RoundedRectangle(cornerRadius: 8, style: .continuous).fill(on ? color : Color(hex: 0x111111))
                    .frame(width: 40, height: 40)
                    .shadow(color: color.opacity(on ? 0.8 : 0), radius: 12)
            }
            VStack(alignment: .leading, spacing: 4) {
                Px("\(name) is flashing", 16.5)
                Text("Look for this colour, blinking 3 · 3").font(DS.sans(13)).foregroundStyle(DS.C.t2)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(DS.C.card2, in: RoundedRectangle(cornerRadius: DS.R.lg, style: .continuous))
    }
}

/// Blink pattern 3 · 3: three 180 ms flashes, 600 ms rest, repeat.
func blinkOn(_ t: TimeInterval) -> Bool {
    let cycle = 3 * 0.34 + 0.6 + 3 * 0.34 + 0.6
    var x = t.truncatingRemainder(dividingBy: cycle)
    for _ in 0..<2 {
        for _ in 0..<3 { if x < 0.18 { return true }; x -= 0.18; if x < 0.16 { return false }; x -= 0.16 }
        if x < 0.6 { return false }; x -= 0.6
    }
    return false
}

// MARK: - Dark: last spot + battery → go to the plan

private struct DarkBody: View {
    @Environment(AppModel.self) private var m
    let tint: Color
    let person: Member

    var body: some View {
        let v = m.vec(person)
        VStack(spacing: 0) {
            Spacer(minLength: DS.S.s16)
            Arrow3D(tint: tint, rel: v?.rel ?? 0, aligned: false, ghost: true)
                .frame(width: 320, height: 240)

            Px(Words.age(person.age(m.now)), 44).padding(.top, DS.S.s16)
            Text("Their phone has gone quiet.").font(DS.sans(15)).foregroundStyle(DS.C.t2).padding(.top, DS.S.s8)

            TicketChain {
                VStack(spacing: 10) {
                    if let v {
                        let d = Words.distance(v.d, accSum: m.myAcc + (person.fix?.acc ?? 0))
                        Text(d == "close" ? "last spot right by you" : "last spot \(d) away").ticketLabel(0)
                    }
                    if let b = person.battery {
                        Text(b <= 10 ? "battery \(b)% · probably died" : "battery \(b)%")
                            .ticketLabel(1, fill: b <= 10 ? DS.C.err : .white, ink: b <= 10 ? .white : .black)
                    }
                }
            }
            .padding(.top, DS.S.s24)
            Spacer(minLength: DS.S.s24)

            VStack(spacing: 4) {
                if let r = m.group?.rally {
                    Button("Go to \(r.name)") { m.go(.find("rally")) }.buttonStyle(CheckerCTA(lime: true))
                } else {
                    Button("Set a rally point") { m.sheet = .rally }.buttonStyle(CheckerCTA(lime: true))
                }
                Button("Ping anyway") { m.ping(person.id) }.buttonStyle(GhostBtn())
            }
            .padding(.bottom, DS.S.s8)
        }
    }
}

// MARK: - Off / at rally

private struct OffBody: View {
    @Environment(AppModel.self) private var m
    let tint: Color
    let name: String
    let targetId: String
    let isRally: Bool

    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            PuffBall(color: tint, letter: String(name.prefix(1)), size: 110, off: true)
            Px(isRally ? "No rally point" : "No location yet", 33).multilineTextAlignment(.center).padding(.top, DS.S.s24)
            Text(isRally ? "Pick a spot everyone knows. It's the plan when phones die." : "\(name) hasn't turned on location in LOST?.")
                .font(DS.sans(15)).foregroundStyle(DS.C.t2).multilineTextAlignment(.center).padding(.top, DS.S.s12)
            Spacer()
            Group {
                if isRally { Button("Set rally point") { m.sheet = .rally }.buttonStyle(CheckerCTA(lime: true)) }
                else { Button("Nudge \(name)") { m.ping(targetId) }.buttonStyle(CheckerCTA()) }
            }
            .padding(.bottom, DS.S.s8)
        }
    }
}

private struct AtRallyBody: View {
    @Environment(AppModel.self) private var m
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let name: String
    @State private var pulse = false
    @State private var wave = 0
    @State private var told = false
    @State private var glow = false

    /// Who's heading here: everyone with a fix, nearest first.
    private var near: [(Member, Double)] {
        guard let r = m.group?.rally else { return [] }
        return m.others.values.compactMap { o in o.fix.map { (o, Geo.distance($0.coord, r.coord)) } }.sorted { $0.1 < $1.1 }
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: DS.S.s16)
            ZStack {
                ForEach(0..<2) { i in
                    Circle().stroke(DS.C.lime.opacity(0.5), lineWidth: 2).frame(width: 110, height: 110)
                        .scaleEffect(pulse ? 2 : 1).opacity(pulse ? 0 : 0.8)
                        .animation(.easeOut(duration: 2.4).repeatForever(autoreverses: false).delay(Double(i) * 1.2), value: pulse)
                }
                PuffIcon(symbol: "flag.fill", color: DS.C.lime, size: 60)
            }
            .frame(height: 200).onAppear { pulse = !reduceMotion }
            Spacer(minLength: DS.S.s16)

            // the card: a dithered wave rises from the button, covers it, and it comes back changed
            VStack(alignment: .leading, spacing: 0) {
                if told {
                    Eyebrow("Everyone knows", color: DS.C.lime)
                    Px("Meet at \(name)", 26).padding(.top, DS.S.s8)
                    VStack(spacing: 10) {
                        ForEach(near.prefix(4), id: \.0.id) { o, d in
                            HStack(spacing: 10) {
                                Circle().fill(m.colorOf(o)).frame(width: 10, height: 10)
                                Text(o.name).font(DS.sans(15, .semibold))
                                Spacer()
                                Text(Words.distance(d, accSum: o.fix?.acc ?? 0)).font(DS.px(13)).foregroundStyle(DS.C.t2)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(.top, DS.S.s16)
                    Text("They'll see it as soon as a phone near them hears it.")
                        .font(DS.sans(13)).foregroundStyle(DS.C.t2).padding(.top, DS.S.s16)
                } else {
                    Eyebrow("You're here")
                    Px("Stay put", 33).padding(.top, DS.S.s8)
                    Text("Tell the group so they head to \(name) too.")
                        .font(DS.sans(15)).foregroundStyle(DS.C.t2).padding(.top, DS.S.s8)
                    Button("Tell everyone") {
                        Haptic.thud(); wave += 1
                    }
                    .buttonStyle(CheckerCTA(lime: true)).padding(.top, DS.S.s24)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(DS.C.card))
            .overlay {
                DitherWave(trigger: wave, origin: UnitPoint(x: 0.5, y: 1)) {
                    m.imHere(); told = true; Haptic.success()
                    DispatchQueue.main.asyncAfter(deadline: .now() + DitherWave.reveal) {
                        withAnimation(.easeOut(duration: 0.25)) { glow = true }
                        withAnimation(.easeOut(duration: 0.9).delay(0.35)) { glow = false }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(DS.C.lime, lineWidth: 2)
                    .shadow(color: DS.C.lime, radius: 12).opacity(glow ? 1 : 0).allowsHitTesting(false)
            }
            .padding(.bottom, DS.S.s8)
        }
    }
}

// MARK: - Flash my screen

struct FlashView: View {
    @Environment(AppModel.self) private var m
    @State private var saved: CGFloat = 0.5
    var body: some View {
        TimelineView(.animation) { t in
            let on = blinkOn(t.date.timeIntervalSinceReferenceDate)
            ZStack {
                (on ? m.color : .black).ignoresSafeArea()
                VStack {
                    Spacer()
                    Text(m.me.name.uppercased()).font(DS.px(88)).minimumScaleFactor(0.4).lineLimit(1)
                        .foregroundStyle(on ? .black : m.color).padding(.horizontal, 24)
                    Spacer()
                    Text("TAP TO STOP · HOLD IT UP HIGH").font(DS.px(11)).foregroundStyle(on ? .black : DS.C.t2).padding(.bottom, 24)
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { m.flashingMine = false }
        .onAppear { saved = UIScreen.main.brightness; UIScreen.main.brightness = 1 }
        .onDisappear { UIScreen.main.brightness = saved }
        .accessibilityLabel("Flashing your colour. Tap to stop.")
    }
}
