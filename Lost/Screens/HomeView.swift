import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var m
    @State private var lift: CGFloat = 0
    @State private var sent = 0

    var body: some View {
        ZStack(alignment: .bottom) {
            ScreenFrame {
                Header {
                    Button { m.sheet = .demo } label: { PuffCluster() }.buttonStyle(PressScale(scale: 0.9)).accessibilityLabel("Demo")
                } middle: {
                    LostLogo(size: 30)
                } right: {
                    Button { m.sheet = .session } label: { PuffBall(color: m.color, letter: m.me.initial, size: 40).frame(width: 46, height: 46) }
                        .buttonStyle(PressScale(scale: 0.9)).accessibilityLabel("Session")
                }
                VStack(spacing: DS.S.s8) {
                    Px(m.group?.name ?? "LOST?", 16.5)
                    StatusLine()
                }
                .padding(.top, DS.S.s16)
                Banner()
                switch m.tab {
                case .list: FriendList()
                case .map: MapPlane().padding(.horizontal, -DS.S.margin).padding(.top, DS.S.s16)
                }
            }
            NavBar(lift: $lift) { sent += 1 }
        }
        // overlays, so the oversized glow never widens the layout
        .overlay(alignment: .bottom) { LiftGlow(lift: lift).frame(height: 0, alignment: .bottom) }
        .overlay { RimGlow(trigger: sent) }
    }
}

struct StatusLine: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        let (dot, color, main, sub): (Color, Color, String, String) = {
            if !m.canShare { return (DS.C.err, DS.C.err, "location off", "they can't see you") }
            if m.demo && m.radioOff { return (DS.C.warn, DS.C.warn, "no radio · plan mode", "") }
            if m.neighbours > 0 { return (DS.C.lime, DS.C.lime, "mesh · \(m.neighbours) nearby", "no internet needed") }
            return (DS.C.warn, DS.C.warn, "alone", "no one in range")
        }()
        HStack(spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(dot).frame(width: 8, height: 8)
            Text(main.uppercased()).foregroundStyle(color)
            if !sub.isEmpty { Text("· " + sub.uppercased()).foregroundStyle(Color(hex: 0x777777)) }
        }
        .font(DS.px(11))
    }
}

struct Banner: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        if let t = text {
            Text(t).font(DS.sans(13, .medium)).foregroundStyle(DS.C.warn).multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity)
                .background(DS.C.warn.opacity(0.12), in: RoundedRectangle(cornerRadius: DS.R.sm, style: .continuous))
                .padding(.top, DS.S.s16)
        }
    }
    private var text: String? {
        let plan = m.group?.rally.map { "\($0.name)\(m.group?.meetAt.map { " at \($0)" } ?? "")" }
        if m.demo && m.radioOff { return "Nothing's getting through. The plan: \(plan ?? "set a rally point"). Your arrow still works." }
        if m.neighbours == 0 && !m.others.isEmpty { return "No friends in range. These are the last spots we heard — keep LOST? open." }
        return nil
    }
}

// MARK: - List

struct FriendList: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                RallyCloud().padding(.top, DS.S.s24)
                let people = m.sortedOthers
                Eyebrow(people.isEmpty ? "friends" : "\(people.count) \(people.count == 1 ? "friend" : "friends") · \(people.filter { $0.freshness(m.now) == .live }.count) live")
                    .padding(.top, DS.S.s32).padding(.bottom, DS.S.s16)
                if people.isEmpty {
                    VStack(spacing: DS.S.s12) {
                        Text("No one here yet.").font(DS.sans(15, .medium)).foregroundStyle(DS.C.t2)
                        Button("Show them the QR") { m.go(.lobby) }.buttonStyle(SecondaryBtn())
                    }
                } else {
                    TicketChain {
                        VStack(spacing: 14) {
                            ForEach(Array(people.enumerated()), id: \.element.id) { i, p in FriendRow(p: p, order: i) }
                        }
                    }
                }
            }
            .padding(.bottom, 140)
        }
        // soft top edge: rows scroll away under the header instead of being sliced
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04)], startPoint: .top, endPoint: .bottom))
    }
}

struct FriendRow: View {
    @Environment(AppModel.self) private var m
    let p: Member
    let order: Int

    var body: some View {
        let f = p.freshness(m.now)
        let dark = f == .dark || f == .off
        let v = m.vec(p)
        Button { m.go(.find(p.id)) } label: {
            HStack(spacing: 12) {
                PuffBall(color: m.colorOf(p), letter: p.initial, size: 40, ghost: f == .dark, off: f == .off)
                VStack(alignment: .leading, spacing: 5) {
                    Px(p.name, 16.5, dark ? .white : .black)
                    Text(sub(f)).font(DS.sans(12, .medium)).lineLimit(1)
                        .foregroundStyle(f == .dark ? DS.C.warn : f == .stale ? Color(hex: 0xB26A00) : f == .off ? Color(hex: 0x777777) : Color(hex: 0x5A5A5A))
                }
                Spacer(minLength: 8)
                if let v, f != .off {
                    Px(Words.distance(v.d, accSum: m.myAcc + (p.fix?.acc ?? 0)), 22, dark ? .white : .black)
                    Image(systemName: dark ? "location.north" : "location.north.fill")
                        .font(.system(size: 17, weight: .bold)).foregroundStyle(dark ? Color(hex: 0x777777) : .black)
                        .rotationEffect(.degrees(v.rel)).animation(.spring, value: v.rel)
                } else { Px("—", 22, .white) }
            }
            .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 64)
            .ticket(order, fill: dark ? DS.C.ticketDark : .white)
        }
        .buttonStyle(PressScale(scale: 0.98))
        .accessibilityLabel("\(p.name), \(v.map { Words.distance($0.d, accSum: 0) } ?? "no location"), \(sub(f))")
    }

    private func sub(_ f: Freshness) -> String {
        switch f {
        case .off: return "hasn't turned on location"
        case .dark: return "seen \(Words.age(p.age(m.now)))\(p.battery.map { " · \($0)%" } ?? "")"
        case .stale: return "spot from \(Words.age(p.age(m.now)))"
        case .live:
            let src = m.source(p)
            let when = src.hasPrefix("last heard") ? src : "\(src) · \(Words.age(p.age(m.now)))"
            return when + (p.battery.map { $0 <= 20 ? " · \($0)%" : "" } ?? "")
        }
    }
}

struct RallyCloud: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        Button { if m.group?.rally != nil { m.go(.find("rally")) } else { m.sheet = .rally } } label: {
            VStack(spacing: 6) {
                if let r = m.group?.rally {
                    Eyebrow("if lost, meet at")
                    HStack(spacing: 10) {
                        PuffIcon(symbol: "flag.fill", color: DS.C.lime, size: 22)
                        Px(r.name, 22)
                        if let v = m.vec(to: r.coord) { Px(Words.distance(v.d, accSum: m.myAcc), 16.5, DS.C.lime) }
                    }
                    if let t = m.group?.meetAt { Eyebrow("at \(t)", color: DS.C.lime) }
                } else {
                    Px("Set a rally point", 22)
                    Eyebrow("the plan when phones die")
                }
            }
            .frame(maxWidth: .infinity, minHeight: 112).background(CloudBG())
        }
        .buttonStyle(PressScale(scale: 0.985))
    }
}

struct NavBar: View {
    @Environment(AppModel.self) private var m
    @Binding var lift: CGFloat
    var onSent: () -> Void = {}
    var body: some View {
        HStack(spacing: DS.S.s12) {
            tab(.list, "person.2.fill", DS.palette[3])
            tab(.map, "map.fill", DS.C.blue)
            LiftToSend(title: m.queued > 0 && m.neighbours == 0 ? "I'm here (\(m.queued))" : "I'm here",
                       send: { m.imHere(); if m.neighbours > 0 { onSent(); Haptic.success() } }, lift: $lift)
        }
        .padding(.horizontal, DS.S.margin).padding(.top, 48).padding(.bottom, DS.S.s8)
        .background(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.45)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }
    private func tab(_ t: AppModel.Tab, _ sym: String, _ c: Color) -> some View {
        Button { withAnimation(.smooth) { m.tab = t; m.mapSel = nil }; Haptic.tap() } label: {
            PuffIcon(symbol: sym, color: c, size: 22)
                .frame(width: 56, height: 56)
                .background(m.tab == t ? DS.C.card2 : DS.C.card, in: RoundedRectangle(cornerRadius: DS.R.md, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: DS.R.md, style: .continuous).strokeBorder(Color(hex: 0x3A3A3A), lineWidth: m.tab == t ? 1.5 : 0))
        }
        .buttonStyle(PressScale(scale: 0.94))
        .accessibilityLabel(t == .list ? "Friends" : "Map")
        .accessibilityAddTraits(m.tab == t ? .isSelected : [])
    }
}
