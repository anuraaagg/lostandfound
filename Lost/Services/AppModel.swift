import Foundation
import SwiftUI
import CoreLocation
import Observation
import UIKit

/// The whole app's state. Runs on the main thread by convention (mesh + timers hop to main).
@Observable
final class AppModel {
    enum Screen: Equatable { case welcome, name(creating: Bool), lobby, join, home, find(String) }
    enum Sheet: String, Identifiable { case permission, session, rally, demo, text, flashRequest; var id: String { rawValue } }
    enum Tab { case list, map }
    struct Toast: Equatable { var text: String; var warn = false; var id = UUID() }

    // navigation
    var screen: Screen = .welcome
    private var stack: [Screen] = []
    var sheet: Sheet?
    var tab: Tab = .list
    var mapSel: String?
    var toast: Toast?

    // people
    var me: Member
    var group: GroupInfo?
    var others: [String: Member] = [:]
    var realPeers = 0
    var now = Date()
    var queued = 0

    // finding
    var manualHeading: Double?
    var flashingMine = false
    var incomingFlash: String?        // member id flashing for us
    var flashRequest: String?         // member id asking us to flash
    var askedFlash: Set<String> = []

    // demo ("fake the night")
    var demo = false
    var radioOff = false              // jammer that also kills Bluetooth + Wi-Fi
    var walking = false
    private var sims: [Sim] = []
    private var anchor = CLLocationCoordinate2D(latitude: 19.0640, longitude: 72.8655)
    private var meE = 0.0
    private var meN = 0.0

    let loc = LocationService()
    let mesh = MeshService()
    private var timers: [Timer] = []

    init() {
        let id = UserDefaults.standard.string(forKey: "lost.id") ?? String(UUID().uuidString.prefix(8)).lowercased()
        UserDefaults.standard.set(id, forKey: "lost.id")
        me = Member(id: id, name: UserDefaults.standard.string(forKey: "lost.name") ?? "",
                    color: UserDefaults.standard.object(forKey: "lost.color") as? Int ?? Int.random(in: 0...2))
        UIDevice.current.isBatteryMonitoringEnabled = true
        loc.onUpdate = { [weak self] _ in self?.myFixChanged(broadcast: false) }
        mesh.onEnvelope = { [weak self] env in self?.receive(env) }
        mesh.onPeers = { [weak self] n in self?.realPeers = n }
        timers = [
            Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.now = Date() },
            Timer.scheduledTimer(withTimeInterval: Rules.broadcastEvery, repeats: true) { [weak self] _ in self?.broadcast() },
            Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.simTick() },
            Timer.scheduledTimer(withTimeInterval: 1 / 20, repeats: true) { [weak self] _ in self?.walkStep(1 / 20) },
        ]
    }

    // MARK: navigation
    func go(_ s: Screen) { withAnimation(.smooth(duration: 0.32)) { stack.append(screen); screen = s } }
    func back() { withAnimation(.smooth(duration: 0.32)) { screen = stack.popLast() ?? .welcome } }
    func reset(to s: Screen) { withAnimation(.smooth(duration: 0.32)) { stack = s == .welcome ? [] : [.welcome]; screen = s } }
    func show(_ text: String, warn: Bool = false) {
        let t = Toast(text: text, warn: warn); withAnimation(.spring(response: 0.4, dampingFraction: 0.75)) { toast = t }
        warn ? Haptic.warn() : Haptic.tap()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            if self?.toast?.id == t.id { withAnimation(.easeOut(duration: 0.25)) { self?.toast = nil } }
        }
    }

    // MARK: me
    var color: Color { colorOf(me) }
    var myCoord: CLLocationCoordinate2D? { demo ? Geo.offset(anchor, east: meE, north: meN) : loc.location?.coordinate }
    var myAcc: Double { demo ? 9 : (loc.location?.horizontalAccuracy ?? 30) }
    var heading: Double { manualHeading ?? loc.heading ?? 20 }
    var hasCompass: Bool { loc.heading != nil }
    var canShare: Bool { demo || loc.granted }

    func setName(_ n: String) {
        me.name = n; UserDefaults.standard.set(n, forKey: "lost.name"); UserDefaults.standard.set(me.color, forKey: "lost.color")
    }
    func nextColor() { me.color = (me.color + 1) % 3 }

    private func myFixChanged(broadcast b: Bool) {
        guard let c = myCoord else { return }
        let old = me.fix
        me.fix = Fix(lat: c.latitude, lon: c.longitude, acc: myAcc, heading: loc.heading, ts: .now)
        let lvl = UIDevice.current.batteryLevel
        me.battery = lvl >= 0 ? Int(lvl * 100) : nil
        me.stamp = .now
        if b || old.map({ Geo.distance($0.coord, c) > 8 }) ?? true { broadcast() }
    }

    // MARK: group lifecycle
    func createGroup() {
        group = GroupInfo(code: GroupInfo.newCode(), name: "Fred again tonight", meetAt: "11:30 PM", creatorId: me.id)
        startMesh()
    }
    func join(_ g: GroupInfo) { group = g; others = [:] }
    func startMesh() {
        guard let g = group else { return }
        mesh.start(memberId: me.id, group: g)
    }
    func updateGroup(_ edit: (inout GroupInfo) -> Void) {
        guard var g = group else { return }
        edit(&g); g.stamp = .now; group = g; broadcast()
    }
    func pinRally(_ name: String) {
        guard let c = myCoord else { show("Waiting for GPS — step outside the tent for a second", warn: true); return }
        updateGroup { $0.rally = Rally(name: name, lat: c.latitude, lon: c.longitude) }
    }
    func startSharing() {
        loc.request()
        myFixChanged(broadcast: true)
        if mesh.running == false { startMesh() }
    }
    func leave(endForAll: Bool) {
        mesh.stop(); loc.stop(); stopDemo()
        group = nil; others = [:]; sheet = nil
        reset(to: .welcome)
        show(endForAll ? "Group ended. Nothing more is shared." : "You left. Nothing more is sent from this phone.")
    }

    // MARK: mesh in/out
    var neighbours: Int { realPeers + (demo && !radioOff ? others.values.filter { $0.hops == 1 && now.timeIntervalSince($0.heardAt) < 10 }.count : 0) }

    func broadcast() {
        guard let g = group else { return }
        // standing still: GPS stops sending updates, but the spot is still current — re-stamp it so friends
        // don't see "7 min ago" for someone who's just not moving
        if me.fix == nil || (!demo && loc.location != nil) { myFixChanged(broadcast: false) }
        let cutoff = Date().addingTimeInterval(-Rules.forgetSeconds)
        let relay = others.values.filter { $0.hops < Rules.maxHops && $0.stamp > cutoff }
        mesh.send(Envelope(kind: .table, from: me.id, origin: me.id, members: [me] + relay, group: g))
    }

    private func receive(_ env: Envelope) {
        if let g = env.group, var mine = group, g.code == mine.code, g.stamp > mine.stamp {
            mine = g; group = mine
        }
        switch env.kind {
        case .table, .hello:
            for m in env.members ?? [] where m.id != me.id { merge(m, from: env.from) }
        case .flash, .ping:
            if env.target == me.id {
                if env.kind == .flash { flashRequest = env.origin; withAnimation(.smooth) { sheet = .flashRequest }; Haptic.thud() }
                else { show("\(others[env.origin]?.name ?? "Someone") is looking for you"); Haptic.thud() }
            } else if env.ttl > 0 {
                var fwd = env; fwd.ttl -= 1; fwd.from = me.id; mesh.send(fwd, reliable: true)
            }
        case .flashing:
            guard env.origin != me.id else { return }
            incomingFlash = env.origin; Haptic.thud()
            if screen != .find(env.origin), let n = others[env.origin]?.name { show("\(n) is flashing their screen — look around") }
            if env.ttl > 0 { var fwd = env; fwd.ttl -= 1; fwd.from = me.id; mesh.send(fwd, reliable: true) }
        }
    }

    private func merge(_ m: Member, from sender: String) {
        var rec = m
        rec.hops = m.id == sender ? 1 : m.hops + 1
        guard rec.hops <= Rules.maxHops else { return }
        rec.via = rec.hops >= 2 ? sender : nil
        rec.heardAt = .now
        if let old = others[m.id] {
            if m.stamp > old.stamp || (m.stamp == old.stamp && rec.hops <= old.hops) { others[m.id] = rec }
        } else { others[m.id] = rec }
    }

    // MARK: lookups
    func member(_ id: String) -> Member? { id == me.id ? me : others[id] }
    /// Everyone keeps the colour they picked unless someone already has it; clashes resolve by member id,
    /// so every phone in the group lands on the same answer (the flash colour has to match what friends see).
    func colorOf(_ m: Member) -> Color {
        let n = DS.palette.count
        let all = ([me] + Array(others.values)).sorted { $0.id < $1.id }
        guard all.count <= n else { return DS.palette[m.color % n] }
        var taken = Set<Int>()
        for o in all {
            var c = o.color % n
            while taken.contains(c) { c = (c + 1) % n }
            if o.id == m.id { return DS.palette[c] }
            taken.insert(c)
        }
        return DS.palette[m.color % n]
    }

    struct Vec { var d: Double; var bearing: Double; var rel: Double }
    func vec(to c: CLLocationCoordinate2D) -> Vec? {
        guard let mine = myCoord else { return nil }
        let b = Geo.bearing(mine, c)
        return Vec(d: Geo.distance(mine, c), bearing: b, rel: Geo.relative(b, heading: heading))
    }
    func vec(_ m: Member) -> Vec? { m.fix.flatMap { vec(to: $0.coord) } }

    /// "nearby", "via Kabir", "last heard 2 min ago"
    func source(_ m: Member) -> String {
        if now.timeIntervalSince(m.heardAt) > 20 { return "last heard \(Words.age(now.timeIntervalSince(m.heardAt)))" }
        if m.hops <= 1 { return "nearby" }
        return "via \(m.via.flatMap { others[$0]?.name } ?? "a friend")"
    }

    var sortedOthers: [Member] {
        let rank: (Freshness) -> Int = { $0 == .off ? 2 : $0 == .dark ? 1 : 0 }
        return others.values.sorted {
            let a = rank($0.freshness(now)), b = rank($1.freshness(now))
            if a != b { return a < b }
            return (vec($0)?.d ?? 1e9) < (vec($1)?.d ?? 1e9)
        }
    }

    // MARK: actions
    func imHere() {
        guard canShare else { sheet = .permission; return }
        if !demo { loc.refresh() }
        myFixChanged(broadcast: true)
        if neighbours > 0 {
            show("Shared with \(neighbours) phone\(neighbours == 1 ? "" : "s") nearby · they pass it on")
        } else {
            queued += 1
            sheet = .text
        }
    }

    func reachable(_ id: String) -> Bool {
        guard let m = others[id] else { return false }
        return now.timeIntervalSince(m.heardAt) < 20 && !(demo && radioOff)
    }

    /// `quiet` is for the buzz panel: it repeats, so no toast each time.
    @discardableResult
    func ping(_ id: String, quiet: Bool = false) -> Bool {
        guard let m = others[id] else { return false }
        guard reachable(id) else { show("\(m.name) is out of range. It'll go when someone's near them.", warn: true); return false }
        mesh.send(Envelope(kind: .ping, from: me.id, origin: me.id, target: id), reliable: true)
        if !quiet { show("\(m.name) got a buzz to open LOST?") }
        return true
    }

    func askFlash(_ id: String) {
        guard let m = others[id] else { return }
        guard reachable(id) else { show("\(m.name) is out of range right now", warn: true); return }
        askedFlash.insert(id)
        mesh.send(Envelope(kind: .flash, from: me.id, origin: me.id, target: id), reliable: true)
        show("Asked \(m.name) to flash")
        if demo, let s = sims.first(where: { $0.id == id }), !s.dead {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.incomingFlash = id; Haptic.thud() }
        }
    }

    /// Light up my screen and tell the group, so whoever is looking gets "X is flashing".
    func startFlashing() {
        flashRequest = nil
        if sheet == .flashRequest { sheet = nil }
        flashingMine = true; Haptic.thud()
        if group != nil { mesh.send(Envelope(kind: .flashing, from: me.id, origin: me.id), reliable: true) }
    }

    func found(_ id: String) {
        walking = false
        show("Found \(others[id]?.name ?? "them")"); Haptic.success()
        incomingFlash = nil
        back()
    }

    var textBody: String {
        let here = group?.rally.flatMap { r in vec(to: r.coord).map { Words.isClose($0.d, accSum: myAcc) ? "at \(r.name)" : "\(Words.distance($0.d, accSum: 0)) from \(r.name)" } } ?? "here"
        let t = DateFormatter.localizedString(from: .now, dateStyle: .none, timeStyle: .short)
        var s = "LOST? · \(me.name) is \(here) at \(t)."
        if let r = group?.rally { s += " Plan: \(r.name)\(group?.meetAt.map { " at \($0)" } ?? "")." }
        return s
    }

    // MARK: - Demo: a fake night so the app can be tried alone

    private struct Sim {
        var id: String, name: String, color: Int, e: Double, n: Double, battery: Int, acc: Double
        var dead = false, unavailable = false
        var fixAt: Date?
    }

    func startDemo() {
        guard !demo else { return }
        if let c = loc.location?.coordinate { anchor = c }
        meE = 0; meN = 0
        demo = true
        if group == nil { createGroup() }
        if me.name.isEmpty { setName("Sam") }
        if group?.rally == nil { updateGroup { $0.rally = Rally(name: "Sound tent", lat: Geo.offset(anchor, east: 20, north: 90).latitude, lon: Geo.offset(anchor, east: 20, north: 90).longitude) } }
        let t = Date()
        sims = [
            Sim(id: "riya", name: "Riya", color: 3, e: 60, n: 182, battery: 64, acc: 11, fixAt: t.addingTimeInterval(-25)),
            Sim(id: "kabir", name: "Kabir", color: 4, e: 6, n: 62, battery: 41, acc: 14, fixAt: t),
            Sim(id: "meher", name: "Meher", color: 5, e: 11, n: 12, battery: 78, acc: 9, fixAt: t),
            Sim(id: "dev", name: "Dev", color: 6, e: 130, n: -42, battery: 3, acc: 24, dead: true, fixAt: t.addingTimeInterval(-7 * 60)),
            Sim(id: "zoya", name: "Zoya", color: 7, e: 0, n: 0, battery: 50, acc: 0, unavailable: true),
        ]
        for s in sims {
            var m = Member(id: s.id, name: s.name, color: s.color, battery: s.battery, sharing: !s.unavailable)
            if let at = s.fixAt { let c = Geo.offset(anchor, east: s.e, north: s.n); m.fix = Fix(lat: c.latitude, lon: c.longitude, acc: s.acc, ts: at) }
            m.stamp = s.fixAt ?? t; m.hops = 1; m.heardAt = s.fixAt ?? t
            others[s.id] = m
        }
        myFixChanged(broadcast: false)
        simTick()
    }

    /// Demo only: put me at the rally point (for filming the "at rally" screen).
    func demoTeleportToRally() {
        guard demo else { return }
        meE = 18; meN = 86
        myFixChanged(broadcast: false)
    }

    func stopDemo() {
        demo = false; walking = false; radioOff = false
        for s in sims { others[s.id] = nil }
        sims = []
    }

    /// Every 3 s: friends drift, and the fake mesh decides who can hear whom (55 m per hop).
    private func simTick() {
        guard demo else { return }
        for i in sims.indices where !sims[i].dead && !sims[i].unavailable && sims[i].id != "meher" {
            sims[i].e += Double.random(in: -1...1); sims[i].n += Double.random(in: -1.2...0.8)
            sims[i].acc = min(22, max(6, sims[i].acc + Double.random(in: -2...2)))
        }
        guard !radioOff else { return }
        let range = 55.0
        var reach: [String: (hops: Int, via: String?)] = [:]
        var frontier: [(id: String, e: Double, n: Double, hops: Int, via: String?)] = [("me", meE, meN, 0, nil)]
        let alive = sims.filter { !$0.dead }
        while !frontier.isEmpty {
            let f = frontier.removeFirst()
            guard f.hops < Rules.maxHops else { continue }
            for s in alive where reach[s.id] == nil && hypot(s.e - f.e, s.n - f.n) <= range {
                let via = f.hops == 0 ? nil : (f.via ?? f.id)
                reach[s.id] = (f.hops + 1, via)
                frontier.append((s.id, s.e, s.n, f.hops + 1, via))
            }
        }
        let t = Date()
        for s in sims {
            guard let r = reach[s.id], var m = others[s.id] else { continue }
            if !s.unavailable {
                let c = Geo.offset(anchor, east: s.e, north: s.n)
                m.fix = Fix(lat: c.latitude, lon: c.longitude, acc: s.acc, ts: t.addingTimeInterval(-Double(r.hops - 1) * 4))
            }
            m.battery = s.battery; m.hops = r.hops; m.via = r.via; m.heardAt = t; m.stamp = t
            others[s.id] = m
        }
    }

    private func walkStep(_ dt: Double) {
        guard demo, walking, case .find(let id) = screen, let target = targetCoord(id), let mine = myCoord else { if walking && !isFinding { walking = false }; return }
        let d = Geo.distance(mine, target)
        if d < 10 { walking = false; return }
        let b = Geo.bearing(mine, target)
        if !hasCompass {
            let want = b + sin(Date().timeIntervalSince1970 * 1.5) * 14
            let diff = Geo.relative(want, heading: heading)
            manualHeading = (heading + max(-110 * dt, min(110 * dt, diff)) + 360).truncatingRemainder(dividingBy: 360)
        }
        let step = 6 * dt
        meE += sin(b * .pi / 180) * step; meN += cos(b * .pi / 180) * step
        myFixChanged(broadcast: false)
    }
    private var isFinding: Bool { if case .find = screen { return true }; return false }

    func targetCoord(_ id: String) -> CLLocationCoordinate2D? {
        if id == "rally" { return group?.rally?.coord }
        return others[id]?.fix?.coord
    }

    // demo controls
    func toggleDev() {
        guard let i = sims.firstIndex(where: { $0.id == "dev" }) else { return }
        sims[i].dead.toggle()
        if sims[i].dead {
            others["dev"]?.fix?.ts = Date().addingTimeInterval(-7 * 60); others["dev"]?.heardAt = Date().addingTimeInterval(-7 * 60)
            sims[i].battery = 3
        } else {
            sims[i].battery = 12; sims[i].e = 30; sims[i].n = -20
            show("Dev is back · charging 12%")
        }
        others["dev"]?.battery = sims[i].battery
        simTick()
    }
    func skip(minutes: Double) {
        let dt = minutes * 60
        for (k, var m) in others {
            m.fix?.ts.addTimeInterval(-dt); m.heardAt.addTimeInterval(-dt); m.stamp.addTimeInterval(-dt); others[k] = m
        }
        show("Skipped \(Int(minutes)) min")
    }
    func turn(_ deg: Double) { manualHeading = (heading + deg + 360).truncatingRemainder(dividingBy: 360) }
    func meherFlashes() { incomingFlash = "meher"; Haptic.thud() }
}
