import SwiftUI

@main
struct LostApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    guard let g = GroupInfo.parse(url.absoluteString) else { return }
                    model.join(g)
                    model.reset(to: .name(creating: false))
                }
                .onAppear { LaunchArgs.apply(model) }
        }
    }
}

/// Test hooks: `-demo` starts a fake night, `-screen lobby|join|name|map|welcome`, `-find riya|meher|dev|zoya|rally`,
/// `-sheet demo|session|rally|text|permission`, `-demoJoin <name>`, `-atRally`, `-radioOff`, `-host <name>`, `-guest <name> <join link>`.
enum LaunchArgs {
    static func apply(_ m: AppModel) {
        let a = ProcessInfo.processInfo.arguments
        func value(_ k: String) -> String? { a.firstIndex(of: k).flatMap { a.indices.contains($0 + 1) ? a[$0 + 1] : nil } }
        if a.contains("-demo") { m.startDemo(); m.reset(to: .home) }
        if a.contains("-radioOff") { m.radioOff = true }
        // two-simulator mesh test: `-host Sam` makes a group and logs its join link; `-guest Meher <link>` joins it
        if let n = value("-host") {
            m.setName(n); m.createGroup(); m.startSharing(); m.reset(to: .home)
            if let u = m.group?.joinURL { NSLog("LOSTJOIN %@", u.absoluteString) }
        }
        if let n = value("-guest"), let i = a.firstIndex(of: "-guest"), a.indices.contains(i + 2), let g = GroupInfo.parse(a[i + 2]) {
            m.setName(n); m.join(g); m.startSharing(); m.reset(to: .home)
        }
        switch value("-screen") {
        case "lobby": if m.group == nil { m.createGroup() }; if m.me.name.isEmpty { m.setName("Sam") }; m.reset(to: .lobby)
        case "join": m.reset(to: .join)
        case "name": m.reset(to: .name(creating: true))
        case "map": m.tab = .map; m.reset(to: .home)
        case "welcome": m.reset(to: .welcome)
        default: break
        }
        if a.contains("-atRally") { m.demoTeleportToRally() }
        if let f = value("-find") { m.reset(to: .home); m.go(.find(f)) }
        if let s = value("-sheet"), let sh = AppModel.Sheet(rawValue: s) { m.sheet = sh }
        // `-demoJoin Ira`: a friend scans the lobby QR 4.5 s in (for filming the join moment)
        if let j = value("-demoJoin") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) {
                m.others["join-" + j.lowercased()] = Member(id: "join-" + j.lowercased(), name: j, color: 2)
            }
        }
    }
}
