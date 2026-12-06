import SwiftUI

struct SheetContent: View {
    let kind: AppModel.Sheet
    var body: some View {
        switch kind {
        case .permission: PermissionSheet()
        case .session: SessionSheet()
        case .rally: RallySheet()
        case .demo: DemoSheet()
        case .text: TextSheet()
        case .flashRequest: FlashRequestSheet()
        }
    }
}

private struct PermissionSheet: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        VStack(spacing: 0) {
            PuffIcon(symbol: "location.fill", color: DS.C.lime, size: 34)
            Px("Share your spot\nwhile you're here", 22).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).padding(.top, DS.S.s24)
            Text("Only people in \(m.group?.name ?? "this group") see it, phone to phone. No internet needed. It stops when you leave.")
                .font(DS.sans(15)).foregroundStyle(DS.C.t2).multilineTextAlignment(.center).padding(.top, DS.S.s12)
            Text("Keep LOST? open in your pocket — iPhone only talks to nearby phones while it's open.")
                .font(DS.sans(13)).foregroundStyle(DS.C.t3).multilineTextAlignment(.center).padding(.top, DS.S.s12)
            VStack(spacing: 4) {
                Button("Allow while using") {
                    m.startSharing(); m.sheet = nil; m.reset(to: .home)
                }
                .buttonStyle(CheckerCTA())
                Button("Not now") {
                    m.sheet = nil; m.reset(to: .home); m.show("They can't see you until you share", warn: true)
                }
                .buttonStyle(GhostBtn())
            }
            .padding(.top, DS.S.s40)
        }
    }
}

private struct SessionSheet: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        @Bindable var b = m
        VStack(spacing: 0) {
            PuffBall(color: m.color, letter: m.me.initial, size: 64)
            Px(m.me.name, 22).padding(.top, DS.S.s16)
            if let g = m.group {
                Text("\(g.name) · \(GroupInfo.pretty(g.code))").font(DS.sans(14)).foregroundStyle(DS.C.t2).padding(.top, DS.S.s4)
            }
            VStack(spacing: 0) {
                Toggle(isOn: $b.me.sharing) { row("Share my location", nil) }
                    .tint(DS.C.lime).padding(.vertical, 12)
                Divider().overlay(Color(hex: 0x2A2A2A))
                Button { m.sheet = .rally } label: {
                    row("Rally point", m.group?.rally.map { "\($0.name)\(m.group?.meetAt.map { " · \($0)" } ?? "")" } ?? "not set")
                }
                .padding(.vertical, 14)
                Divider().overlay(Color(hex: 0x2A2A2A))
                Button { m.sheet = nil; m.go(.lobby) } label: { row("Show group QR", nil) }.padding(.vertical, 14)
                Divider().overlay(Color(hex: 0x2A2A2A))
                row("Ends", m.group.map { DateFormatter.localizedString(from: $0.endsAt, dateStyle: .none, timeStyle: .short) } ?? "—")
                    .padding(.vertical, 14)
            }
            .padding(.horizontal, 16)
            .background(DS.C.card2, in: RoundedRectangle(cornerRadius: DS.R.lg, style: .continuous))
            .padding(.top, DS.S.s24)
            VStack(spacing: 4) {
                Button("Leave group") { m.leave(endForAll: false) }.buttonStyle(SecondaryBtn(danger: true))
                if m.group?.creatorId == m.me.id {
                    Button("End for everyone") { m.leave(endForAll: true) }.buttonStyle(GhostBtn(color: DS.C.err))
                }
            }
            .padding(.top, DS.S.s24)
        }
        .onChange(of: m.me.sharing) { _, _ in m.me.stamp = .now; m.broadcast() }
    }

    private func row(_ title: String, _ value: String?) -> some View {
        HStack {
            Text(title).font(DS.sans(15, .medium)).foregroundStyle(DS.C.t1)
            Spacer()
            if let value { Text(value).font(DS.sans(14)).foregroundStyle(DS.C.t2).lineLimit(1) }
        }
        .contentShape(Rectangle())
    }
}

private struct RallySheet: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        VStack(spacing: 0) {
            RallyPicker()
            Button("Done") { m.sheet = nil; if m.group?.rally != nil { m.show("Everyone in range gets the plan") } }
                .buttonStyle(CheckerCTA(lime: true)).padding(.top, DS.S.s32)
        }
    }
}

private struct TextSheet: View {
    @Environment(AppModel.self) private var m
    @Environment(\.openURL) private var openURL
    var body: some View {
        VStack(spacing: 0) {
            PuffIcon(symbol: "antenna.radiowaves.left.and.right.slash", color: DS.C.warn, size: 30)
            Px("No one in range", 22).padding(.top, DS.S.s24)
            Text("Your spot is queued — it goes the moment a friend's phone is near. Texts sometimes get through when data won't.")
                .font(DS.sans(15)).foregroundStyle(DS.C.t2).multilineTextAlignment(.center).padding(.top, DS.S.s12)
            Text(m.textBody).font(DS.sans(14)).foregroundStyle(.black).fixedSize(horizontal: false, vertical: true)
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: RoundedRectangle(cornerRadius: DS.R.ticket, style: .continuous))
                .padding(.top, DS.S.s24)
            VStack(spacing: 4) {
                Button("Text it") {
                    let body = m.textBody.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    if let u = URL(string: "sms:&body=\(body)") { openURL(u) }
                    m.sheet = nil
                }
                .buttonStyle(CheckerCTA())
                Button("Keep it queued") { m.sheet = nil }.buttonStyle(GhostBtn())
            }
            .padding(.top, DS.S.s32)
        }
    }
}

private struct DemoSheet: View {
    @Environment(AppModel.self) private var m
    private let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("fake the night")
            Text("Try every state alone. Friends are simulated; the mesh range is 55 m per hop.")
                .font(DS.sans(13)).foregroundStyle(DS.C.t2).padding(.top, DS.S.s8)
            LazyVGrid(columns: cols, spacing: 10) {
                chip(m.demo ? "Demo running" : "Start demo", on: m.demo) { m.demo ? m.stopDemo() : m.startDemo(); if !m.demo { m.reset(to: .home) } }
                chip(m.radioOff ? "Radio jammed" : "Jam radio", on: m.radioOff) { m.radioOff.toggle() }
                chip("Turn left", on: false) { m.turn(-45) }
                chip("Turn right", on: false) { m.turn(45) }
                chip("Dev dies / back", on: false) { m.toggleDev() }
                chip("Meher flashes", on: false) { m.meherFlashes(); jump("meher") }
                chip("Skip 5 min", on: false) { m.skip(minutes: 5) }
                chip("Find far · Riya", on: false) { jump("riya") }
                chip("Find close · Meher", on: false) { jump("meher") }
                chip("Find dark · Dev", on: false) { jump("dev") }
                chip("Find off · Zoya", on: false) { jump("zoya") }
                chip("Rally point", on: false) { jump("rally") }
            }
            .padding(.top, DS.S.s24)
            .disabled(!m.demo)
        }
    }

    private func jump(_ id: String) { m.sheet = nil; m.reset(to: .home); m.go(.find(id)) }

    private func chip(_ t: String, on: Bool, _ a: @escaping () -> Void) -> some View {
        Button { a(); Haptic.tap() } label: {
            Text(t.uppercased()).font(DS.px(11)).foregroundStyle(on ? .black : DS.C.t1)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? DS.C.lime : DS.C.card2, in: RoundedRectangle(cornerRadius: DS.R.sm, style: .continuous))
        }
        .buttonStyle(PressScale(scale: 0.96))
    }
}

/// Someone close by asked us to light up. Shows on any screen.
private struct FlashRequestSheet: View {
    @Environment(AppModel.self) private var m
    var body: some View {
        let who = m.flashRequest.flatMap { m.others[$0] }
        VStack(spacing: 0) {
            if let who { PuffBall(color: m.colorOf(who), letter: who.initial, size: 64) }
            Px("\(who?.name ?? "A friend") is\nlooking for you", 22).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.top, DS.S.s24)
            Text("They're close. Hold your phone up and flash it so they can spot your colour in the crowd.")
                .font(DS.sans(15)).foregroundStyle(DS.C.t2).multilineTextAlignment(.center).padding(.top, DS.S.s12)
            VStack(spacing: 4) {
                Button("Flash my screen") { m.startFlashing() }.buttonStyle(CheckerCTA())
                Button("Not now") { m.flashRequest = nil; m.sheet = nil }.buttonStyle(GhostBtn())
            }
            .padding(.top, DS.S.s32)
        }
    }
}
