import SwiftUI
import MapKit
import CoreLocation

/// Apple Maps in 3D (or flat 2D), your people standing on it as 3D tokens you can spin,
/// and a horizontal strip of friends at the bottom: swipe it to fly the camera to someone.
/// Maps need tiles: they load before the gates (or from cache). Arrows and the strip still work without them.
struct MapPlane: View {
    @Environment(AppModel.self) private var m
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("lost.map2d") private var flat = false       // what the switch shows
    @State private var flatGround = false                     // what the map draws (lags so buildings don't pop mid-tilt)
    @State private var cam: MapCameraPosition = .automatic

    private var people: [Member] { m.sortedOthers.filter { $0.fix != nil }.sorted { $0.name < $1.name } }

    private var stripItems: [FriendStrip3D.Item] {
        var items = people.map { p in
            FriendStrip3D.Item(id: p.id, color: m.colorOf(p), letter: p.initial, ghost: p.freshness(m.now) == .dark)
        }
        if m.group?.rally != nil { items.append(.init(id: "rally", color: DS.C.lime, letter: "", flag: true)) }
        return items
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            map
                .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07)], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea(edges: .bottom)

            // keeps the caption and the strip readable over any tile (contrast ≥ 4.5:1 for the grey line)
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.78), location: 0.5), .init(color: .black, location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 420)
                .allowsHitTesting(false)
                .ignoresSafeArea(edges: .bottom)
                .accessibilityHidden(true)

            VStack(spacing: 4) {
                FriendStrip3D(items: stripItems, selected: m.mapSel,
                              onSelect: { id in withAnimation(.smooth) { m.mapSel = id } },
                              onOpen: { id in m.go(.find(id)) })
                    .frame(height: 160)
                caption
            }
            .padding(.bottom, 112)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Friends")
            .accessibilityValue(spokenLine)
            .accessibilityHint("Swipe up or down to pick someone. Double-tap to find them.")
            .accessibilityAdjustableAction { dir in step(dir == .increment ? 1 : -1) }
            .accessibilityAction { if let id = m.mapSel { m.go(.find(id)) } }
        }
        .overlay(alignment: .topTrailing) {
            MapModeSwitch(flat: flat) { setFlat($0) }
                .padding(.top, 20).padding(.trailing, DS.S.margin)
        }
        .onAppear {
            flatGround = flat
            if m.mapSel == nil { m.mapSel = m.sortedOthers.first(where: { $0.freshness(m.now) == .live && $0.fix != nil })?.id ?? stripItems.first?.id }
            fly(to: m.mapSel, animated: false)
        }
        .onChange(of: m.mapSel) { _, id in fly(to: id, animated: true) }
    }

    private func step(_ d: Int) {
        let ids = stripItems.map(\.id)
        guard !ids.isEmpty else { return }
        let i = m.mapSel.flatMap { ids.firstIndex(of: $0) } ?? 0
        let n = min(ids.count - 1, max(0, i + d))
        if n != i { m.mapSel = ids[n]; UISelectionFeedbackGenerator().selectionChanged() }
    }

    // MARK: map

    private var map: some View {
        Map(position: $cam, interactionModes: .all) {
            if let me = m.myCoord {
                Annotation("You", coordinate: me, anchor: .center) {
                    YouPuck(color: m.color, still: reduceMotion).accessibilityLabel("You")
                }
                .annotationTitles(.hidden)
            }
            if let sel = m.mapSel, let me = m.myCoord, let t = target(sel) {
                MapPolyline(coordinates: [me, t.coord])
                    .stroke(t.color, style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [1, 12]))
            }
            if let r = m.group?.rally {
                Annotation(r.name, coordinate: r.coord, anchor: .bottom) {
                    let sel = m.mapSel == "rally"
                    Tag3D(kind: .flag(DS.C.lime), label: "meet · \(r.name)", ink: .black, fill: DS.C.lime, selected: sel) {
                        withAnimation(.smooth) { m.mapSel = "rally" }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Rally point, \(r.name)")
                    .accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
                    .accessibilityAction { withAnimation(.smooth) { m.mapSel = "rally" } }
                }
                .annotationTitles(.hidden)
            }
            ForEach(people) { p in
                if let f = p.fix {
                    Annotation(p.name, coordinate: f.coord, anchor: .bottom) { PersonTag(p: p).environment(m) }   // annotations don't inherit our environment
                        .annotationTitles(.hidden)
                }
            }
        }
        .mapStyle(.standard(elevation: flatGround ? .flat : .realistic, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
        .mapControlVisibility(.hidden)
        .safeAreaPadding(.bottom, 300)      // frame people above the strip, not under it
        .safeAreaPadding(.top, 72)          // ...and below the 2D/3D switch
        .onMapCameraChange(frequency: .onEnd) { ctx in
            // two-finger tilt and the switch agree: tilt up from 2D and you're in 3D, flatten and you're in 2D
            let p = ctx.camera.pitch
            if flat && p > 22 { flat = false; flatGround = false }
            else if !flat && p < 4 { flat = true; flatGround = true }
        }
        .environment(\.colorScheme, .dark)
    }

    private struct Target { var coord: CLLocationCoordinate2D; var color: Color }
    private func target(_ id: String) -> Target? {
        if id == "rally" { return m.group?.rally.map { Target(coord: $0.coord, color: DS.C.lime) } }
        guard let p = m.others[id], let f = p.fix else { return nil }
        return Target(coord: f.coord, color: m.colorOf(p))
    }

    /// 3D tilts first and then rises; 2D lays the camera flat first, then drops the buildings,
    /// so neither direction shows buildings popping in or out mid-move.
    private func setFlat(_ v: Bool) {
        guard v != flat else { return }
        flat = v
        if v {
            fly(to: m.mapSel, animated: true)
            Task { try? await Task.sleep(for: .seconds(reduceMotion ? 0 : 0.85)); if flat { flatGround = true } }
        } else {
            flatGround = false
            fly(to: m.mapSel, animated: true)
        }
    }

    /// Frame you and them, turned so they're ahead of you.
    private func fly(to id: String?, animated: Bool) {
        guard let me = m.myCoord else { return }
        let pitch: Double = flat ? 0 : 64
        let camera: MapCamera
        if let id, let t = target(id), let v = m.vec(to: t.coord) {
            let mid = CLLocationCoordinate2D(latitude: (me.latitude + t.coord.latitude) / 2, longitude: (me.longitude + t.coord.longitude) / 2)
            camera = MapCamera(centerCoordinate: mid, distance: max(flat ? 600 : 320, v.d * (flat ? 7.0 : 3.4)), heading: v.bearing, pitch: pitch)
        } else {
            camera = MapCamera(centerCoordinate: me, distance: 700, heading: m.heading, pitch: flat ? 0 : 60)
        }
        if animated && !reduceMotion { withAnimation(.smooth(duration: 1.1)) { cam = .camera(camera) } } else { cam = .camera(camera) }
    }

    // MARK: caption under the strip

    private var line: String {
        guard let id = m.mapSel else { return "" }
        if id == "rally", let r = m.group?.rally {
            return "\(r.name) · \(m.vec(to: r.coord).map { Words.distance($0.d, accSum: m.myAcc) } ?? "—")"
        }
        guard let p = m.others[id] else { return "" }
        let f = p.freshness(m.now)
        if f == .dark { return "\(p.name) · seen \(Words.age(p.age(m.now)))" }
        return "\(p.name) · \(m.vec(p).map { Words.distance($0.d, accSum: m.myAcc + (p.fix?.acc ?? 0)) } ?? "—")"
    }
    private var spokenLine: String {
        let l = line.replacingOccurrences(of: " · ", with: ", ")
        if m.mapSel == "rally" { return "Rally point, " + l }
        return l
    }

    @ViewBuilder private var caption: some View {
        if m.mapSel != nil {
            VStack(spacing: 6) {
                // blur is the crossfade (INTERACTION_TASTE R1/R4): the old name blurs out as the new one blurs in
                ZStack {
                    Text(line.uppercased()).font(.custom("DepartureMono-Regular", size: 16.5, relativeTo: .body)).foregroundStyle(DS.C.t1)
                        .id(line)
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace))
                }
                Text("tap again to find · swipe for others".uppercased()).font(.custom("DepartureMono-Regular", size: 11, relativeTo: .caption))
                    .tracking(0.5).foregroundStyle(DS.C.t2)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .padding(.horizontal, DS.S.margin)
            .animation(reduceMotion ? .easeInOut(duration: 0.15) : .smooth(duration: 0.28), value: line)
        }
    }
}

// MARK: - 2D / 3D switch

/// Two words, one sliding lime thumb (stiff spring, no overshoot — INTERACTION_TASTE R1).
/// Follows the map too: tilt it with two fingers and the thumb moves with you.
private struct MapModeSwitch: View {
    let flat: Bool
    let set: (Bool) -> Void
    @Namespace private var ns
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            seg("2D", on: flat) { set(true) }
            seg("3D", on: !flat) { set(false) }
        }
        .padding(4)
        .background(DS.C.card.opacity(0.92), in: Capsule())
        .overlay(Capsule().strokeBorder(Color(hex: 0x3A3A3A), lineWidth: 1))
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.88), value: flat)
        .sensoryFeedback(.selection, trigger: flat)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Map view")
        .accessibilityValue(flat ? "2D, flat" : "3D, buildings")
        .accessibilityHint("Double-tap to switch.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { set(!flat) }
    }

    private func seg(_ t: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                tile(t == "3D")
                Text(t).font(DS.px(16.5)).foregroundStyle(on ? .black : DS.C.t2)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background {
                if on { Capsule().fill(DS.C.lime).matchedGeometryEffect(id: "thumb", in: ns) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressScale(scale: 0.94))
    }

    private func tile(_ is3D: Bool) -> some View {
        let on = is3D ? !flat : flat
        return Image(systemName: is3D ? "cube" : "square")
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(on ? .black : DS.C.t2)
            .symbolEffect(.bounce, value: on && !reduceMotion)
    }
}

// MARK: - Tags on the map

private struct PersonTag: View {
    @Environment(AppModel.self) private var m
    let p: Member
    var body: some View {
        let f = p.freshness(m.now), sel = m.mapSel == p.id
        let label: String = {
            switch f {
            case .dark: return "\(p.name) · \(Words.age(p.age(m.now)))"
            case .stale: return "\(p.name) · \(Words.age(p.age(m.now)))"
            default: return sel ? "\(p.name) · \(m.vec(p).map { Words.distance($0.d, accSum: m.myAcc + (p.fix?.acc ?? 0)) } ?? "")" : p.name
            }
        }()
        Tag3D(kind: .token(m.colorOf(p), p.initial, ghost: f == .dark), label: label,
              ink: f == .dark ? DS.C.warn : .black, fill: f == .dark ? Color(hex: 0x222222) : .white, selected: sel) {
            withAnimation(.smooth) { m.mapSel = p.id }
        }
        .opacity(m.mapSel == nil || sel ? 1 : 0.8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(f))
        .accessibilityAddTraits(sel ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { withAnimation(.smooth) { m.mapSel = p.id } }
    }

    private func spoken(_ f: Freshness) -> String {
        let d = m.vec(p).map { Words.distance($0.d, accSum: m.myAcc + (p.fix?.acc ?? 0)) }
        switch f {
        case .dark: return "\(p.name), phone quiet, last seen \(Words.age(p.age(m.now)))"
        case .stale: return "\(p.name), \(d ?? "distance unknown"), spot from \(Words.age(p.age(m.now)))"
        default: return "\(p.name), \(d ?? "distance unknown")"
        }
    }
}

/// Sticker on top, a 3D token you can spin, a little stem down to the spot.
private struct Tag3D: View {
    let kind: Spin3D.Kind
    let label: String
    let ink: Color
    let fill: Color
    let selected: Bool
    let onTap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let size: CGFloat = selected ? 84 : 54
        VStack(spacing: 2) {
            // only the picked one carries a sticker — the rest are just their token, so the map stays readable
            if selected { sticker }
            Spin3D(kind: kind, selected: true, onTap: onTap)
                .frame(width: size, height: size)
            Capsule().fill(LinearGradient(colors: [.white, .white.opacity(0.1)], startPoint: .top, endPoint: .bottom))
                .frame(width: 3, height: 14)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.85), value: selected)
    }

    /// Name in Departure Mono on its 16.5 grid (crisp), detail in Geist — no tilt and no shadow on the
    /// letters themselves: a rotated pixel font and a per-glyph shadow are what made it unreadable.
    private var sticker: some View {
        let parts = label.components(separatedBy: " · ")
        return HStack(spacing: 6) {
            Text(parts[0].uppercased()).font(DS.px(16.5))
            if parts.count > 1 {
                Text(parts.dropFirst().joined(separator: " · ")).font(DS.sans(13, .semibold)).opacity(0.62)
            }
        }
        .foregroundStyle(ink).lineLimit(1).fixedSize()
        .padding(.horizontal, 10).frame(height: 30)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill)
                .shadow(color: .black.opacity(0.45), radius: 0, y: 3)
        }
        .transition(reduceMotion ? .opacity : .scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
    }

}

private struct YouPuck: View {
    let color: Color
    var still = false
    @State private var pulse = false
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.6), lineWidth: 2).frame(width: 30, height: 30)
                .scaleEffect(pulse ? 2.4 : 1).opacity(pulse ? 0 : 1)
                .animation(.easeOut(duration: 2).repeatForever(autoreverses: false), value: pulse)
            Circle().fill(.white).frame(width: 24, height: 24)
            Circle().fill(color).frame(width: 16, height: 16)
        }
        .onAppear { if !still { pulse = true } }
    }
}
